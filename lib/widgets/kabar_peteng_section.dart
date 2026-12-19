import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:google_fonts/google_fonts.dart';

import '../pages/article_page.dart';
import '../services/berita_api.dart';
import '../theme/app_theme.dart';
import 'artikel_detail_sheet.dart';
import 'safe_image.dart';

/// Mengurutkan artikel tampilan dari tanggal publikasi terbaru lalu mengambil
/// [batas] artikel teratas. Artikel tanpa tanggal diletakkan paling akhir.
List<ArticleModel> urutkanArtikelModelTerbaru(
  Iterable<ArticleModel> artikel, {
  int batas = 3,
}) {
  final daftar = artikel.toList();
  daftar.sort((a, b) {
    final wa = a.waktu;
    final wb = b.waktu;
    if (wa == null && wb == null) return 0;
    if (wa == null) return 1;
    if (wb == null) return -1;
    return wb.compareTo(wa);
  });
  if (batas > 0 && daftar.length > batas) {
    return daftar.sublist(0, batas);
  }
  return daftar;
}

/// Section "Kabar PETENG" di Home: menampilkan artikel terbaru dari backend
/// PETENG dan Kabar Indramayu (Google News RSS) dalam carousel horizontal yang
/// bergerak pelan terus-menerus (looping mulus) dan berhenti saat artikel
/// ditahan untuk dibaca.
class KabarPetengSection extends StatefulWidget {
  const KabarPetengSection({
    super.key,
    this.ambilArtikel,
    this.intervalRefresh = const Duration(seconds: 60),
  });

  /// Opsional untuk pengujian; default mengambil gabungan artikel Dishub dan
  /// Kabar Indramayu (Google News RSS).
  final Future<List<ArticleModel>> Function()? ambilArtikel;

  /// Interval pengecekan artikel baru saat Home aktif.
  final Duration intervalRefresh;

  @override
  State<KabarPetengSection> createState() => _KabarPetengSectionState();
}

class _KabarPetengSectionState extends State<KabarPetengSection>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  static const int _maksArtikel = 3;
  static const double _tinggiCard = 252;
  static const double _fraksiLebarCard = 0.82;
  static const double _jarakCard = 12;
  static const double _kecepatanGeser = 30; // piksel per detik

  final List<ArticleModel> _items = [];

  final ScrollController _scrollController = ScrollController();
  Ticker? _ticker;
  Duration? _terakhirTick;
  Timer? _timerRefresh;

  double _lebarSiklus = 0;
  int _pointerAktif = 0;
  bool _memuat = true;
  bool _galat = false;
  bool _sedangMemuat = false;
  bool _aplikasiAktif = true;
  bool _menahanSentuhan = false;
  bool _detailTerbuka = false;
  bool _halamanArtikelTerbuka = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_onTick);
    _mulaiTimerRefresh();
    _muat();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _aplikasiAktif = true;
      _mulaiTimerRefresh();
      _perbaruiGerak();
      _muat(tampilkanLoading: false);
    } else {
      _aplikasiAktif = false;
      _timerRefresh?.cancel();
      _timerRefresh = null;
      _perbaruiGerak();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timerRefresh?.cancel();
    _ticker?.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _mulaiTimerRefresh() {
    _timerRefresh?.cancel();
    if (widget.intervalRefresh.inMilliseconds <= 0) return;
    _timerRefresh = Timer.periodic(widget.intervalRefresh, (_) {
      _muat(tampilkanLoading: false);
    });
  }

  Future<List<T>?> _cobaAmbil<T>(Future<List<T>> Function() ambil) async {
    try {
      return await ambil();
    } catch (_) {
      return null;
    }
  }

  Future<List<ArticleModel>> _ambilGabungan() async {
    final dishubFuture = _cobaAmbil<ArtikelDishub>(
      () => ArtikelApi.ambilKetat(),
    );
    final beritaFuture = _cobaAmbil<BeritaItem>(
      () => BeritaApi.ambilBeritaIndramayuKetat(),
    );

    final dishub = await dishubFuture;
    final berita = await beritaFuture;

    if (dishub == null && berita == null) {
      throw Exception('Gagal memuat kabar');
    }

    final model = <ArticleModel>[
      if (dishub != null) ...dishub.map(articleModelDariDishub),
      if (berita != null) ...berita.map(articleModelDariBerita),
    ];
    return urutkanArtikelModelTerbaru(model, batas: _maksArtikel);
  }

  Future<void> _muat({bool tampilkanLoading = true}) async {
    if (_sedangMemuat) return;
    _sedangMemuat = true;

    if (tampilkanLoading && !_memuat && mounted) {
      setState(() {
        _memuat = true;
        _galat = false;
      });
    }

    try {
      final ambil = widget.ambilArtikel ?? _ambilGabungan;
      final hasil = await ambil();
      final terbaru = urutkanArtikelModelTerbaru(hasil, batas: _maksArtikel);

      if (!mounted) return;

      final sama = _daftarSama(_items, terbaru);
      if (sama && !_galat && !_memuat) {
        // Tidak ada artikel baru: biarkan tampilan & carousel berjalan.
        return;
      }

      setState(() {
        _items
          ..clear()
          ..addAll(terbaru);
        _memuat = false;
        _galat = false;
      });
      if (!sama) {
        _perbaruiGerak();
        if (terbaru.length >= 2) _kembaliKeArtikelTerbaru();
      }
    } catch (_) {
      if (!mounted) return;

      // Refresh latar gagal saat data lama masih ada: pertahankan data lama.
      if (_items.isNotEmpty) return;

      if (!_galat || _memuat) {
        setState(() {
          _memuat = false;
          _galat = true;
        });
      }
    } finally {
      _sedangMemuat = false;
    }
  }

  bool _daftarSama(List<ArticleModel> a, List<ArticleModel> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (_tandaArtikel(a[i]) != _tandaArtikel(b[i])) return false;
    }
    return true;
  }

  String _tandaArtikel(ArticleModel a) {
    return '${a.title}|${a.waktu?.microsecondsSinceEpoch ?? ''}|'
        '${a.url ?? ''}|${a.gambar ?? ''}|${a.source}';
  }

  void _kembaliKeArtikelTerbaru() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_scrollController.hasClients) return;
      _scrollController.jumpTo(0);
    });
  }

  bool get _bolehAutoScroll =>
      mounted &&
      _aplikasiAktif &&
      !_menahanSentuhan &&
      !_detailTerbuka &&
      !_halamanArtikelTerbuka &&
      _items.length >= 2;

  void _perbaruiGerak() {
    final ticker = _ticker;
    if (ticker == null) return;

    if (_bolehAutoScroll) {
      if (!ticker.isActive) {
        _terakhirTick = null;
        ticker.start();
      }
    } else {
      if (ticker.isActive) ticker.stop();
      _terakhirTick = null;
    }
  }

  void _onTick(Duration elapsed) {
    if (!_bolehAutoScroll) return;

    final controller = _scrollController;
    if (!controller.hasClients) return;

    final terakhir = _terakhirTick;
    _terakhirTick = elapsed;
    if (terakhir == null) return;

    final dt = (elapsed - terakhir).inMicroseconds / 1000000;
    // Abaikan lompatan waktu yang terlalu besar (mis. setelah jeda panjang).
    if (dt <= 0 || dt > 0.25) return;

    final siklus = _lebarSiklus;
    if (siklus <= 0) return;

    var posisi = controller.offset + _kecepatanGeser * dt;
    if (posisi >= siklus) posisi %= siklus;
    controller.jumpTo(posisi);
  }

  void _onPointerDown(PointerDownEvent _) {
    _pointerAktif++;
    if (_menahanSentuhan) return;

    // Jeda gerakan tepat di posisi saat ini agar card mudah dibaca/di-tap.
    _menahanSentuhan = true;
    _perbaruiGerak();
  }

  void _onPointerUp(PointerUpEvent _) => _lepasPointer();

  void _onPointerCancel(PointerCancelEvent _) => _lepasPointer();

  void _lepasPointer() {
    if (_pointerAktif > 0) _pointerAktif--;
    if (_pointerAktif > 0) return;

    _menahanSentuhan = false;
    _perbaruiGerak();
  }

  Future<void> _bukaDetail(ArticleModel artikel) async {
    if (_detailTerbuka) return;
    _detailTerbuka = true;
    _perbaruiGerak();
    try {
      await tampilkanDetailArtikel(context, artikel);
    } finally {
      _detailTerbuka = false;
      _perbaruiGerak();
    }
  }

  Future<void> _bukaSemuaArtikel() async {
    _halamanArtikelTerbuka = true;
    _perbaruiGerak();
    try {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const ArticlePage()));
    } finally {
      _halamanArtikelTerbuka = false;
      if (mounted) {
        _muat(tampilkanLoading: false);
        _perbaruiGerak();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [_buildHeader(), const SizedBox(height: 10), _buildIsi()],
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Icon(Icons.article_outlined, size: 18, color: AppColors.brand),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            'Kabar PETENG',
            style: GoogleFonts.poppins(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.brand,
            ),
          ),
        ),
        TextButton(
          onPressed: _bukaSemuaArtikel,
          style: TextButton.styleFrom(
            foregroundColor: AppColors.brand,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            minimumSize: const Size(0, 30),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Lihat Lengkap',
                style: GoogleFonts.poppins(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.brand,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.chevron_right_rounded,
                size: 17,
                color: AppColors.brand,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildIsi() {
    if (_memuat) return _buildLoading();
    if (_galat) return _buildError();
    if (_items.isEmpty) return _buildEmpty();

    if (_items.length == 1) {
      final artikel = _items.first;
      return SizedBox(
        height: _tinggiCard,
        child: _KabarCard(article: artikel, onTap: () => _bukaDetail(artikel)),
      );
    }

    return Listener(
      onPointerDown: _onPointerDown,
      onPointerUp: _onPointerUp,
      onPointerCancel: _onPointerCancel,
      child: SizedBox(
        height: _tinggiCard,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final lebarCard = constraints.maxWidth * _fraksiLebarCard;
            final lebarItem = lebarCard + _jarakCard;
            _lebarSiklus = lebarItem * _items.length;

            return ListView.builder(
              controller: _scrollController,
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              // Tanpa itemCount: daftar card berulang tanpa batas sehingga
              // reset offset satu siklus terlihat mulus tanpa patah.
              itemBuilder: (context, index) {
                final artikel = _items[index % _items.length];
                return SizedBox(
                  width: lebarItem,
                  child: Padding(
                    padding: const EdgeInsets.only(right: _jarakCard),
                    child: _KabarCard(
                      article: artikel,
                      onTap: () => _bukaDetail(artikel),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildLoading() {
    return Container(
      width: double.infinity,
      height: _tinggiCard,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: AppColors.brand,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'Memuat kabar terbaru...',
              style: GoogleFonts.poppins(
                fontSize: 11.5,
                color: AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return _kotakInfo(
      icon: Icons.article_outlined,
      pesan: 'Belum ada kabar terbaru.',
    );
  }

  Widget _buildError() {
    return _kotakInfo(
      icon: Icons.wifi_off_rounded,
      pesan: 'Gagal memuat Kabar PETENG. Periksa koneksi lalu coba lagi.',
      aksi: TextButton(
        onPressed: _muat,
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          minimumSize: const Size(0, 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Text(
          'Coba lagi',
          style: GoogleFonts.poppins(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _kotakInfo({
    required IconData icon,
    required String pesan,
    Widget? aksi,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppColors.muted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              pesan,
              style: GoogleFonts.poppins(
                fontSize: 11.5,
                color: AppColors.muted,
                height: 1.4,
              ),
            ),
          ),
          ?aksi,
        ],
      ),
    );
  }
}

class _KabarCard extends StatelessWidget {
  const _KabarCard({required this.article, required this.onTap});

  final ArticleModel article;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tanggal = formatTanggalArtikel(article.waktu);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(18),
                ),
                child: _buildThumbnail(),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: article.tagColor.withValues(alpha: .12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              article.tag,
                              style: GoogleFonts.poppins(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: article.tagColor,
                              ),
                            ),
                          ),
                          const Spacer(),
                          if (tanggal.isNotEmpty) ...[
                            Icon(
                              Icons.calendar_today_outlined,
                              size: 10,
                              color: AppColors.muted,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              tanggal,
                              style: GoogleFonts.poppins(
                                fontSize: 9.5,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        article.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                          height: 1.28,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Expanded(
                        child: Text(
                          ringkasTeksArtikel(article.description),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            color: AppColors.muted,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildThumbnail() {
    final gambar = (article.gambar ?? '').trim();
    if (gambar.isEmpty) {
      return Container(
        width: double.infinity,
        height: 118,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              article.tagColor.withValues(alpha: .88),
              article.tagColor.withValues(alpha: .55),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        alignment: Alignment.center,
        child: const Icon(
          Icons.newspaper_rounded,
          color: Colors.white,
          size: 34,
        ),
      );
    }

    return SafeImage(
      src: gambar,
      width: double.infinity,
      height: 118,
      fit: BoxFit.cover,
      fallback: 'Foto tidak tersedia',
    );
  }
}
