import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

import 'home.dart' show AppColors, AppBottomNav;
import '../theme/app_theme.dart';
import '../services/berita_api.dart';
import 'laporan_api.dart';
import 'peta_rute.dart';
import 'article_page.dart';
import 'place_search.dart';
import '../widgets/profile_button.dart';

const Color _cRedup = Color(0xFFC27605);
const Color _cGelap = Color(0xFFBE003D);
const Color _cGulita = Color(0xFF7A0026);
const Color _cTerang = Color(0xFF026343);

const List<({String value, String label})> kKategoriLaporan = [
  (value: 'pju_mati_total', label: 'PJU Mati Total'),
  (value: 'pju_redup_kedip', label: 'PJU Redup / Kedip'),
  (value: 'tiang_roboh_rusak', label: 'Tiang Roboh / Rusak'),
  (value: 'belum_ada_jaringan', label: 'Belum Ada Jaringan PJU'),
  (value: 'lainnya', label: 'Lainnya'),
];

class _Tingkat {
  const _Tingkat(
    this.nilai,
    this.judul,
    this.deskripsi,
    this.icon,
    this.warna, {
    this.kritis = false,
  });

  final int nilai;
  final String judul;
  final String deskripsi;
  final IconData icon;
  final Color warna;
  final bool kritis;
}

/// Nilai 1..3 dikirim ke backend sebagai `tingkat_kegelapan`.
/// Proposal menyebut bintang 1-5, sedangkan desain terbaru memakai 3 tingkat;
/// di sini mengikuti desain. Pastikan usecase backend menerima rentang 1-3.
const List<_Tingkat> _tingkat = [
  _Tingkat(
    1,
    'Tingkat 1 • Terang',
    'Tampak siluet aspal & pohon',
    Icons.wb_twighlight,
    _cRedup,
  ),
  _Tingkat(
    2,
    'Tingkat 2 • Remang',
    'Jarak pandang mata bebas < 10 meter',
    Icons.nightlight_round,
    _cGelap,
  ),
  _Tingkat(
    3,
    'Tingkat 3 • Gelap Gulita',
    'Sangat berbahaya bagi pesepeda motor & pejalan kaki di Indramayu',
    Icons.dark_mode,
    _cGulita,
    kritis: true,
  ),
];

enum _GpsState { loading, ok, error }

class LaporPage extends StatefulWidget {
  const LaporPage({super.key});

  @override
  State<LaporPage> createState() => _LaporPageState();
}

class _LaporPageState extends State<LaporPage> {
  final TextEditingController _keteranganC = TextEditingController();

  _GpsState _gps = _GpsState.loading;
  String? _gpsError;
  LatLng? _pos;
  double? _akurasi;
  String? _alamat;

  Uint8List? _fotoBytes;
  String _fotoSumber = 'kamera';
  DateTime? _fotoWaktu;

  LatLng? _awal;
  String? _awalLabel;
  LatLng? _akhir;
  String? _akhirLabel;
  double?
  _jarakLurus; // panjang ruas gelap (meter), terisi otomatis dari dua titik
  final MapController _segMap = MapController();
  DateTime? _geoTerakhir; // pembatas 1 permintaan/detik ke Nominatim

  String? _kategori;
  int _tingkatDipilih = 0;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _ambilGps();
  }

  @override
  void dispose() {
    _keteranganC.dispose();
    _segMap.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  // ------------------------------------------------------------------
  // Navigasi bawah
  // ------------------------------------------------------------------

  void _onNavTap(int i) {
    if (_sending) return;
    switch (i) {
      case 0:
        Navigator.of(context).popUntil((r) => r.isFirst);
        break;
      case 1:
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const PetaRutePage()),
        );
        break;
      case 2: // Lapor: sudah di halaman ini
        break;
      case 3: // Artikel
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const ArticlePage()),
        );
        break;
    }
  }

  // ------------------------------------------------------------------
  // GPS + alamat
  // ------------------------------------------------------------------

  void _gpsGagal(String pesan) {
    if (!mounted) return;
    setState(() {
      _gps = _GpsState.error;
      _gpsError = pesan;
    });
  }

  Future<void> _ambilGps() async {
    setState(() {
      _gps = _GpsState.loading;
      _gpsError = null;
    });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _gpsGagal('GPS/Layanan lokasi mati. Aktifkan dulu di pengaturan HP.');
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied) {
        _gpsGagal('Izin lokasi ditolak, lokasi laporan tidak bisa diambil.');
        return;
      }
      if (perm == LocationPermission.deniedForever) {
        _gpsGagal(
          'Izin lokasi diblokir. Aktifkan lewat Pengaturan > Aplikasi > peteng > Izin.',
        );
        return;
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      if (!mounted) return;
      final ll = LatLng(p.latitude, p.longitude);
      setState(() {
        _pos = ll;
        _akurasi = p.accuracy;
        _gps = _GpsState.ok;
        _alamat = null;
      });
      if (_awal == null && _akhir == null) {
        try {
          _segMap.move(ll, 16);
        } catch (_) {}
      }
      final alamat = await _reverseGeocode(ll);
      if (mounted && _pos == ll) setState(() => _alamat = alamat);
    } catch (e) {
      debugPrint('GPS ERROR: $e');
      _gpsGagal('Gagal mengambil lokasi. Coba lagi.');
    }
  }

  // ------------------------------------------------------------------
  // Foto
  // ------------------------------------------------------------------

  Future<void> _pilihFoto(ImageSource sumber) async {
    try {
      final x = await ImagePicker().pickImage(
        source: sumber,
        imageQuality: 80,
        maxWidth: 1920,
      );
      if (x == null) return;
      final bytes = await x.readAsBytes();
      DateTime waktu = DateTime.now();
      if (sumber == ImageSource.gallery) {
        try {
          waktu = await x.lastModified();
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _fotoBytes = bytes;
        _fotoSumber = sumber == ImageSource.camera ? 'kamera' : 'galeri';
        _fotoWaktu = waktu;
      });
    } catch (e) {
      debugPrint('FOTO ERROR: $e');
      _snack(
        'Tidak bisa mengambil foto. Pastikan izin kamera/galeri diberikan.',
      );
    }
  }

  void _zoomFoto() {
    final b = _fotoBytes;
    if (b == null) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          children: [
            InteractiveViewer(child: Center(child: Image.memory(b))),
            Positioned(
              top: 4,
              right: 4,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------------
  // Segmen jalur gelap
  // ------------------------------------------------------------------

  Future<void> _cariTitik({required bool awal}) async {
    final r = await showModalBottomSheet<PlaceResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => PlaceSearchSheet(
        title: awal ? 'Cari titik awal gelap' : 'Cari titik akhir gelap',
      ),
    );
    if (r == null || !mounted) return;
    setState(() {
      if (awal) {
        _awal = r.point;
        _awalLabel = r.name;
      } else {
        _akhir = r.point;
        _akhirLabel = r.name;
      }
    });
    _hitungPanjang();
  }

  void _pakaiGps({required bool awal}) {
    final p = _pos;
    if (p == null) {
      _snack('Lokasi GPS belum tersedia.');
      return;
    }
    setState(() {
      if (awal) {
        _awal = p;
        _awalLabel = _alamat ?? 'Lokasi saya';
      } else {
        _akhir = p;
        _akhirLabel = _alamat ?? 'Lokasi saya';
      }
    });
    _hitungPanjang();
  }

  /// Panjang ruas gelap dihitung otomatis begitu titik awal & akhir terisi.
  /// Ini jarak garis lurus antar dua titik (BUKAN panjang jalan sebenarnya).
  void _hitungPanjang({bool fit = true}) {
    final a = _awal;
    final b = _akhir;
    if (a == null || b == null) {
      setState(() => _jarakLurus = null);
      if (fit) _fitSegmen();
      return;
    }
    final m = const Distance().as(LengthUnit.Meter, a, b);
    setState(() => _jarakLurus = m);
    if (fit) _fitSegmen();
  }

  /// Geser/zoom peta segmen supaya titik yang dipilih kelihatan.
  void _fitSegmen() {
    final a = _awal;
    final b = _akhir;
    try {
      if (a != null && b != null && a != b) {
        _segMap.fitCamera(
          CameraFit.coordinates(
            coordinates: [a, b],
            padding: const EdgeInsets.all(48),
          ),
        );
      } else if (a != null || b != null) {
        _segMap.move((a ?? b)!, 16);
      }
    } catch (e) {
      debugPrint('FIT SEGMEN ERROR: $e');
    }
  }

  /// Peta diketuk. Tanpa tombol pilihan: ketukan pertama = titik awal,
  /// kedua = titik akhir, berikutnya menggeser titik yang paling dekat
  /// dengan ketukan.
  Future<void> _setTitikDariPeta(LatLng p) async {
    final bool untukAwal;
    if (_awal == null) {
      untukAwal = true;
    } else if (_akhir == null) {
      untukAwal = false;
    } else {
      const jarak = Distance();
      untukAwal =
          jarak.as(LengthUnit.Meter, p, _awal!) <=
          jarak.as(LengthUnit.Meter, p, _akhir!);
    }
    setState(() {
      if (untukAwal) {
        _awal = p;
        _awalLabel = _formatKoordinat(p);
      } else {
        _akhir = p;
        _akhirLabel = _formatKoordinat(p);
      }
    });
    _hitungPanjang(fit: false); // jangan geser peta di bawah jari pengguna

    // Nama jalan: maks 1 permintaan/detik (kebijakan Nominatim).
    final sekarang = DateTime.now();
    final terakhir = _geoTerakhir;
    if (terakhir != null &&
        sekarang.difference(terakhir) < const Duration(milliseconds: 1100)) {
      return;
    }
    _geoTerakhir = sekarang;
    final label = await _reverseGeocode(p);
    if (!mounted || label == null) return;
    setState(() {
      if (untukAwal && _awal == p) _awalLabel = label;
      if (!untukAwal && _akhir == p) _akhirLabel = label;
    });
  }

  // ------------------------------------------------------------------
  // Kirim
  // ------------------------------------------------------------------

  Future<void> _kirim() async {
    if (_sending) return;

    final kurang = <String>[];
    if (_fotoBytes == null) kurang.add('foto');
    if (_pos == null) kurang.add('lokasi GPS');
    if (_kategori == null) kurang.add('kategori kendala');
    if (_tingkatDipilih == 0) kurang.add('tingkat kegelapan');
    if ((_awal == null) != (_akhir == null)) {
      kurang.add('titik awal & akhir (isi keduanya atau kosongkan keduanya)');
    }
    if (kurang.isNotEmpty) {
      _snack('Lengkapi dulu: ${kurang.join(', ')}.');
      return;
    }

    setState(() => _sending = true);
    final hasil = await LaporanApi.kirim(
      LaporanDraft(
        fotoBytes: _fotoBytes!,
        lokasi: _pos!,
        kategori: _kategori!,
        tingkatKegelapan: _tingkatDipilih,
        deskripsi: _keteranganC.text.trim(),
        alamat: _alamat,
        awalLabel: _awalLabel,
        akhirLabel: _akhirLabel,
        panjangM: (_awal != null && _akhir != null) ? _jarakLurus : null,
      ),
    );
    if (!mounted) return;
    setState(() => _sending = false);

    switch (hasil.hasil) {
      case LaporanHasil.tersimpan:
        await LaporanWargaStore.simpan(
          id: hasil.idLaporan ?? '',
          kategori: _kategori ?? 'Lainnya',
          deskripsi: _keteranganC.text.trim(),
          lokasi: _alamat ?? '',
          tingkat: _tingkatDipilih,
          fotoBase64: _fotoBytes != null ? base64Encode(_fotoBytes!) : null,
          latitude: _pos?.latitude,
          longitude: _pos?.longitude,
        );
        if (!mounted) return;
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => LaporanTerkirimPage(idLaporan: hasil.idLaporan),
          ),
        );
        break;
      case LaporanHasil.gagal:
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => LaporanGagalPage(
              judul: 'Laporan Gagal Terkirim',
              pesan: hasil.pesan,
              appBarTitle: 'Kirim Laporan',
            ),
          ),
        );
        break;
    }
  }

  // ------------------------------------------------------------------
  // UI
  // ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) =>
      ThemeRebuild(child: _buildPage(context));

  Widget _buildPage(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: AppThemeController.instance.isDark
            ? Brightness.light
            : Brightness.dark,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: AppThemeController.instance.isDark
            ? Brightness.light
            : Brightness.dark,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Scaffold(
        backgroundColor: AppColors.card,
        bottomNavigationBar: AppBottomNav(index: 2, onTap: _onNavTap),
        body: SafeArea(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _header(),
                const SizedBox(height: 14),
                _lokasiCard(),
                const SizedBox(height: 14),
                _fotoCard(),
                const SizedBox(height: 14),
                _segmenCard(),
                const SizedBox(height: 14),
                _kategoriCard(),
                const SizedBox(height: 14),
                _tingkatCard(),
                const SizedBox(height: 14),
                _keteranganCard(),
                const SizedBox(height: 18),
                _kirimBagian(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Row(
      children: [
        Material(
          color: AppColors.surface,
          elevation: 2,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => Navigator.of(context).maybePop(),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Icon(Icons.arrow_back, size: 20, color: AppColors.brand),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            'Buat Laporan',
            style: GoogleFonts.poppins(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: AppColors.brand,
            ),
          ),
        ),
        const SizedBox(width: 8),
        const ProfileButton(),
      ],
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _sectionHeader(IconData icon, String title, {Widget? trailing}) {
    return Row(
      children: [
        Icon(icon, size: 20, color: AppColors.brand),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: GoogleFonts.poppins(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: AppColors.brand,
            ),
          ),
        ),
        if (trailing != null) trailing,
      ],
    );
  }

  Widget _lokasiCard() {
    late final String chipText;
    late final Color chipColor;
    late final String judul;
    switch (_gps) {
      case _GpsState.loading:
        chipText = 'MENCARI GPS…';
        chipColor = AppColors.muted;
        judul = 'Mencari lokasi kamu…';
        break;
      case _GpsState.error:
        chipText = 'GPS BERMASALAH';
        chipColor = _cGelap;
        judul = _gpsError ?? 'Lokasi tidak tersedia.';
        break;
      case _GpsState.ok:
        final acc = (_akurasi ?? 0).round();
        final bagus = acc <= 50;
        chipText = bagus
            ? 'GPS TERKUNCI • AKURASI ${acc}M'
            : 'AKURASI RENDAH • ${acc}M';
        chipColor = bagus ? _cTerang : _cRedup;
        judul =
            _alamat ??
            '${_pos!.latitude.toStringAsFixed(5)}, ${_pos!.longitude.toStringAsFixed(5)}';
        break;
    }

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: _MiniChip(text: chipText, fg: chipColor, dot: true),
              ),
              const Spacer(),
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: _gps == _GpsState.loading ? null : _ambilGps,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.brandFill,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.my_location,
                        size: 13,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Perbarui',
                        style: GoogleFonts.poppins(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.location_on_outlined,
                size: 22,
                color: AppColors.brand,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  judul,
                  style: GoogleFonts.poppins(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.brand,
                    height: 1.25,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Bantu warga & Dishub Indramayu memetakan titik gelap demi keselamatan bersama.',
            style: GoogleFonts.poppins(
              fontSize: 11.5,
              color: AppColors.muted,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _fotoCard() {
    final bytes = _fotoBytes;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            Icons.photo_camera_outlined,
            'Bukti Visual Lapangan',
            trailing: _MiniChip(text: 'WAJIB • 1 FOTO', fg: AppColors.brand),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 200,
              width: double.infinity,
              child: bytes == null
                  ? Container(
                      color: AppColors.surfaceAlt,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.add_a_photo_outlined,
                            size: 36,
                            color: AppColors.brand.withOpacity(.45),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Belum ada foto',
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    )
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.memory(bytes, fit: BoxFit.cover),
                        const Positioned(
                          top: 10,
                          left: 10,
                          child: _OverlayChip(
                            icon: Icons.hourglass_bottom,
                            text: 'Divalidasi setelah dikirim',
                          ),
                        ),
                        Positioned(
                          left: 10,
                          bottom: 10,
                          child: _OverlayChip(
                            icon: _fotoSumber == 'kamera'
                                ? Icons.photo_camera_outlined
                                : Icons.photo_library_outlined,
                            text:
                                '${_fotoSumber == 'kamera' ? 'Kamera' : 'Galeri'}'
                                '${_fotoWaktu != null ? ' • ${_jam(_fotoWaktu!)}' : ''}',
                          ),
                        ),
                        Positioned(
                          right: 10,
                          bottom: 10,
                          child: Material(
                            color: Colors.black54,
                            shape: const CircleBorder(),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: _zoomFoto,
                              child: const Padding(
                                padding: EdgeInsets.all(8),
                                child: Icon(
                                  Icons.zoom_in,
                                  size: 20,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: ElevatedButton.icon(
                    onPressed: () => _pilihFoto(ImageSource.camera),
                    icon: const Icon(Icons.photo_camera_outlined, size: 18),
                    label: Text(
                      'Ambil Foto Langsung',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.brandFill,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: OutlinedButton.icon(
                    onPressed: () => _pilihFoto(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: Text(
                      'Dari Galeri',
                      maxLines: 1,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.brand,
                      side: BorderSide(color: AppColors.brand),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _segmenCard() {
    final jarak = _jarakLurus;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            Icons.alt_route,
            'Segmen Jalur Gelap',
            trailing: _MiniChip(text: 'OPSIONAL', fg: AppColors.muted),
          ),
          const SizedBox(height: 12),
          _SegmentField(
            label: 'Dari Titik (Awal Gelap)',
            value: _awalLabel ?? 'Pilih titik awal',
            filled: _awalLabel != null,
            icon: Icons.trip_origin,
            iconColor: _cGelap,
            onTap: () => _cariTitik(awal: true),
            onGps: () => _pakaiGps(awal: true),
          ),
          const SizedBox(height: 10),
          _SegmentField(
            label: 'Hingga Titik (Akhir Gelap)',
            value: _akhirLabel ?? 'Pilih titik akhir',
            filled: _akhirLabel != null,
            icon: Icons.location_on,
            iconColor: AppColors.brand,
            onTap: () => _cariTitik(awal: false),
            onGps: () => _pakaiGps(awal: false),
          ),
          const SizedBox(height: 14),
          _SegmenMap(
            controller: _segMap,
            awal: _awal,
            akhir: _akhir,
            pusat: _pos,
            petunjuk: _awal == null
                ? 'Ketuk peta: titik awal'
                : _akhir == null
                ? 'Ketuk peta: titik akhir'
                : 'Ketuk peta: geser titik terdekat',
            onTap: _setTitikDariPeta,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Estimasi Panjang Ruas Gelap',
                  style: GoogleFonts.poppins(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.brand,
                  ),
                ),
              ),
              _MiniChip(
                text: jarak != null ? '${_fmtM(jarak)} Meter' : '— Meter',
                fg: AppColors.brand,
              ),
            ],
          ),
          const SizedBox(height: 10),
          _BatangRuas(meter: jarak),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final t in const ['50m', '1.500m', '3.000m'])
                Text(
                  t,
                  style: GoogleFonts.poppins(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (jarak == null)
            Text(
              'Pilih titik awal & akhir (lewat pencarian, GPS, atau ketuk peta) '
              'untuk mengisi panjang ruas otomatis.',
              style: GoogleFonts.poppins(
                fontSize: 10.5,
                color: AppColors.muted,
                height: 1.4,
              ),
            )
          else if (jarak < 5)
            Text(
              'Titik awal dan akhir hampir sama. Pilih titik akhir yang berbeda.',
              style: GoogleFonts.poppins(
                fontSize: 10.5,
                color: _cRedup,
                height: 1.4,
              ),
            )
          else ...[
            Text(
              'Terisi otomatis dari jarak garis lurus antar dua titik.',
              style: GoogleFonts.poppins(
                fontSize: 10.5,
                color: AppColors.muted,
              ),
            ),
            if (jarak > 3000)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Lebih dari 3.000 m, sebaiknya dipecah menjadi beberapa laporan.',
                  style: GoogleFonts.poppins(
                    fontSize: 10.5,
                    color: _cRedup,
                    height: 1.4,
                  ),
                ),
              ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _cGelap,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    size: 20,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        style: GoogleFonts.poppins(
                          fontSize: 11.5,
                          color: Colors.white,
                          height: 1.4,
                        ),
                        children: [
                          const TextSpan(text: 'Ruas '),
                          TextSpan(
                            text: '±${_fmtM(jarak)} m',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const TextSpan(
                            text:
                                ' tanpa penerangan aktif rawan kecelakaan di malam hari & minim saksi mata.',
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _kategoriCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(Icons.lightbulb_outline, 'Kategori Kendala PJU'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in kKategoriLaporan)
                ChoiceChip(
                  label: Text(
                    k.label,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _kategori == k.value
                          ? Colors.white
                          : AppColors.brand,
                    ),
                  ),
                  selected: _kategori == k.value,
                  selectedColor: AppColors.brandFill,
                  backgroundColor: AppColors.surfaceAlt,
                  showCheckmark: false,
                  side: BorderSide.none,
                  onSelected: (_) => setState(() => _kategori = k.value),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _tingkatCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(Icons.visibility_off_outlined, 'Tingkat Kegelapan'),
          const SizedBox(height: 12),
          for (final t in _tingkat)
            _TingkatTile(
              data: t,
              selected: _tingkatDipilih == t.nilai,
              onTap: () => setState(() => _tingkatDipilih = t.nilai),
            ),
        ],
      ),
    );
  }

  Widget _keteranganCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            Icons.notes,
            'Keterangan Tambahan',
            trailing: Text(
              'Konteks Lokasi',
              style: GoogleFonts.poppins(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: AppColors.brand,
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _keteranganC,
            maxLines: 4,
            maxLength: 300,
            style: GoogleFonts.poppins(fontSize: 13, color: AppColors.ink),
            decoration: InputDecoration(
              hintText:
                  'Contoh: lampu di dekat persawahan mati sejak beberapa hari, jalur ramai dilewati warga malam hari. (opsional)',
              hintStyle: GoogleFonts.poppins(
                fontSize: 12,
                color: AppColors.muted,
              ),
              filled: true,
              fillColor: AppColors.surfaceAlt,
              contentPadding: const EdgeInsets.all(14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _kirimBagian() {
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton.icon(
            onPressed: _sending ? null : _kirim,
            icon: _sending
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.send_rounded, size: 20),
            label: Text(
              _sending ? 'Mengirim…' : 'Kirim Laporan & Verifikasi AI',
              style: GoogleFonts.poppins(
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.brandFill,
              disabledBackgroundColor: AppColors.brandFill.withOpacity(.6),
              foregroundColor: Colors.white,
              disabledForegroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Foto diperiksa otomatis setelah dikirim. Laporan yang tidak sesuai akan dikembalikan agar foto bisa diganti.',
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(
            fontSize: 10.5,
            color: AppColors.muted,
            height: 1.4,
          ),
        ),
      ],
    );
  }
}

// ----------------------------------------------------------------------
// Fungsi bantu
// ----------------------------------------------------------------------

String _formatKoordinat(LatLng p) =>
    '${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}';

/// 1240 -> "1.240" (pemisah ribuan titik, gaya Indonesia).
String _fmtM(num m) {
  final s = m.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}

String _jam(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')} ${d.timeZoneName}';

/// Nama jalan/desa dari koordinat, lewat Nominatim (kebijakan: maks 1
/// request/detik, jadi hanya dipanggil sekali per pengambilan GPS).
Future<String?> _reverseGeocode(LatLng p) async {
  try {
    final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
      'lat': p.latitude.toStringAsFixed(6),
      'lon': p.longitude.toStringAsFixed(6),
      'format': 'jsonv2',
      'zoom': '17',
    });
    final res = await http
        .get(uri, headers: {'User-Agent': 'id.peteng.app'})
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return null;
    final m = jsonDecode(res.body);
    if (m is! Map) return null;
    final a = m['address'];
    if (a is Map) {
      final jalan = a['road'];
      final area =
          a['suburb'] ?? a['village'] ?? a['neighbourhood'] ?? a['town'];
      final bagian = [
        jalan,
        area,
      ].whereType<String>().where((s) => s.isNotEmpty).toList();
      if (bagian.isNotEmpty) return bagian.join(', ');
    }
    final dn = m['display_name'];
    return dn is String && dn.isNotEmpty ? dn : null;
  } catch (e) {
    debugPrint('REVERSE GEOCODE ERROR: $e');
    return null;
  }
}

// ----------------------------------------------------------------------
// Widget kecil
// ----------------------------------------------------------------------

class _MiniChip extends StatelessWidget {
  const _MiniChip({required this.text, required this.fg, this.dot = false});
  final String text;
  final Color fg;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: fg.withOpacity(.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OverlayChip extends StatelessWidget {
  const _OverlayChip({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(.6),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: Colors.white),
          const SizedBox(width: 5),
          Text(
            text,
            style: GoogleFonts.poppins(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

/// Batang panjang ruas (skala 50 m - 3.000 m). Hanya penunjuk, tidak bisa
/// digeser: nilainya otomatis dari jarak antar titik awal & akhir.
class _BatangRuas extends StatelessWidget {
  const _BatangRuas({required this.meter});

  final double? meter;

  static const double _min = 50;
  static const double _max = 3000;
  static const double _tinggi = 12;
  static const double _thumb = 20;

  @override
  Widget build(BuildContext context) {
    final m = meter;
    final fraksi = m == null
        ? 0.0
        : ((m - _min) / (_max - _min)).clamp(0.0, 1.0).toDouble();

    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final isi = m == null
            ? 0.0
            : (w * fraksi < _tinggi ? _tinggi : w * fraksi);
        final thumbKiri = (w * fraksi - _thumb / 2)
            .clamp(0.0, w - _thumb)
            .toDouble();
        return SizedBox(
          height: _thumb,
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              Container(
                height: _tinggi,
                decoration: BoxDecoration(
                  color: AppColors.brand.withOpacity(.12),
                  borderRadius: BorderRadius.circular(_tinggi),
                ),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOut,
                width: isi,
                height: _tinggi,
                decoration: BoxDecoration(
                  color: AppColors.brandFill,
                  borderRadius: BorderRadius.circular(_tinggi),
                ),
              ),
              if (m != null)
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 350),
                  curve: Curves.easeOut,
                  left: thumbKiri,
                  child: Container(
                    width: _thumb,
                    height: _thumb,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.brand, width: 3),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Peta kecil untuk menandai awal & akhir ruas gelap. Diketuk = mengatur
/// titik yang sedang dipilih (awal/akhir), garis menghubungkan keduanya.
class _SegmenMap extends StatelessWidget {
  const _SegmenMap({
    required this.controller,
    required this.awal,
    required this.akhir,
    required this.pusat,
    required this.petunjuk,
    required this.onTap,
  });

  final MapController controller;
  final LatLng? awal;
  final LatLng? akhir;
  final LatLng? pusat; // posisi GPS pengguna (kalau sudah ada)
  final String petunjuk; // teks petunjuk di pojok peta
  final ValueChanged<LatLng> onTap;

  static const LatLng _indramayu = LatLng(-6.3267, 108.3214);

  @override
  Widget build(BuildContext context) {
    final adaTitik = awal != null || akhir != null || pusat != null;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: 210,
        width: double.infinity,
        child: Stack(
          children: [
            FlutterMap(
              mapController: controller,
              options: MapOptions(
                initialCenter: awal ?? akhir ?? pusat ?? _indramayu,
                initialZoom: adaTitik ? 16 : 13,
                onTap: (_, p) => onTap(p),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'id.peteng.app',
                ),
                if (awal != null && akhir != null)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: [awal!, akhir!],
                        strokeWidth: 4,
                        color: _cGelap,
                      ),
                    ],
                  ),
                MarkerLayer(
                  markers: [
                    if (awal != null)
                      Marker(
                        point: awal!,
                        width: 36,
                        height: 36,
                        child: const Icon(
                          Icons.trip_origin,
                          color: _cGelap,
                          size: 28,
                        ),
                      ),
                    if (akhir != null)
                      Marker(
                        point: akhir!,
                        width: 40,
                        height: 40,
                        alignment: Alignment.topCenter,
                        child: Icon(
                          Icons.location_on,
                          color: AppColors.brand,
                          size: 38,
                        ),
                      ),
                  ],
                ),
              ],
            ),
            Positioned(
              top: 8,
              left: 8,
              child: _OverlayChip(
                icon: Icons.touch_app_outlined,
                text: petunjuk,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SegmentField extends StatelessWidget {
  const _SegmentField({
    required this.label,
    required this.value,
    required this.filled,
    required this.icon,
    required this.iconColor,
    required this.onTap,
    required this.onGps,
  });

  final String label;
  final String value;
  final bool filled;
  final IconData icon;
  final Color iconColor;
  final VoidCallback onTap;
  final VoidCallback onGps;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppColors.brand,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: onTap,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 13,
                    ),
                    child: Row(
                      children: [
                        Icon(icon, size: 18, color: iconColor),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            value,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              fontSize: 12.5,
                              color: filled ? AppColors.brand : AppColors.muted,
                              fontWeight: filled
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Pakai lokasi saya',
                icon: Icon(Icons.my_location, size: 20, color: AppColors.brand),
                onPressed: onGps,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TingkatTile extends StatelessWidget {
  const _TingkatTile({
    required this.data,
    required this.selected,
    required this.onTap,
  });

  final _Tingkat data;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = data.warna;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: selected ? c.withOpacity(.08) : AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? c : AppColors.border,
                width: selected ? 1.6 : 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: c.withOpacity(.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(data.icon, size: 22, color: c),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              data.judul,
                              style: GoogleFonts.poppins(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.brand,
                              ),
                            ),
                          ),
                          if (data.kritis) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: c,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'Kritis',
                                style: GoogleFonts.poppins(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        data.deskripsi,
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          color: AppColors.muted,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: 22,
                  color: selected ? c : const Color(0xFFB8BDCC),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------------
// Halaman kegagalan laporan (gagal kirim / ditolak AI / validasi gagal)
// ----------------------------------------------------------------------

class LaporanGagalPage extends StatelessWidget {
  const LaporanGagalPage({
    super.key,
    required this.judul,
    required this.pesan,
    this.warna = const Color(0xFFC27605),
    this.ikon = Icons.warning_amber_rounded,
    this.appBarTitle = 'Validasi Laporan',
  });

  final String judul;
  final String pesan;
  final Color warna;
  final IconData ikon;
  final String appBarTitle;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.card,
      appBar: AppBar(
        backgroundColor: AppColors.card,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: AppColors.ink),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          appBarTitle,
          style: GoogleFonts.poppins(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: _IsiLaporanGagal(
          judul: judul,
          pesan: pesan,
          warna: warna,
          ikon: ikon,
          onPerbaiki: () {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (_) => const LaporPage()),
            );
          },
        ),
      ),
    );
  }
}

class _IsiLaporanGagal extends StatelessWidget {
  const _IsiLaporanGagal({
    required this.judul,
    required this.pesan,
    required this.warna,
    required this.ikon,
    required this.onPerbaiki,
  });

  final String judul;
  final String pesan;
  final Color warna;
  final IconData ikon;
  final VoidCallback onPerbaiki;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 92,
              height: 92,
              decoration: BoxDecoration(
                color: warna.withValues(alpha: .1),
                shape: BoxShape.circle,
              ),
              child: Icon(ikon, size: 52, color: warna),
            ),
            const SizedBox(height: 20),
            Text(
              judul,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: warna,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              pesan,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 12.5,
                color: AppColors.muted,
                height: 1.55,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Silakan isi ulang form laporan dan ambil foto yang benar, '
              'lalu kirim ulang laporanmu.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: AppColors.muted,
                height: 1.55,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                onPressed: onPerbaiki,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: Text(
                  'Perbaiki Laporan',
                  style: GoogleFonts.poppins(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.brandFill,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------------
// Halaman setelah laporan berhasil dikirim
// ----------------------------------------------------------------------

class LaporanTerkirimPage extends StatefulWidget {
  const LaporanTerkirimPage({super.key, this.idLaporan});

  final String? idLaporan;

  @override
  State<LaporanTerkirimPage> createState() => _LaporanTerkirimPageState();
}

enum _FaseLaporan { memvalidasi, berhasil, ditolak, gagal, status }

class _LaporanTerkirimPageState extends State<LaporanTerkirimPage>
    with WidgetsBindingObserver {
  StatusLaporan? _status;
  Timer? _pollTimer;
  _FaseLaporan _fase = _FaseLaporan.memvalidasi;
  bool _muatPertama = true;
  DateTime? _mulaiValidasi;
  bool _transisi = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _mulaiValidasi = DateTime.now();
    _refresh();
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) => _refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final id = widget.idLaporan;
    if (id == null || id.isEmpty) {
      if (mounted) setState(() => _muatPertama = false);
      return;
    }

    final status = await LaporanApi.ambilStatus(id);
    if (!mounted) return;
    if (status == null) {
      setState(() => _muatPertama = false);
      return;
    }

    final pertama = _muatPertama;
    setState(() {
      _status = status;
      _muatPertama = false;

      if (pertama) {
        if (status.menungguAI) {
          _fase = _FaseLaporan.memvalidasi;
        } else if (status.ditolak) {
          _fase = _FaseLaporan.ditolak;
          _pollTimer?.cancel();
        } else if (status.gagal) {
          _fase = _FaseLaporan.gagal;
          _pollTimer?.cancel();
        } else {
          _fase = _FaseLaporan.status;
        }
      } else if (_fase == _FaseLaporan.memvalidasi) {
        if (status.ditolak) {
          _fase = _FaseLaporan.ditolak;
          _pollTimer?.cancel();
        } else if (status.gagal) {
          _fase = _FaseLaporan.gagal;
          _pollTimer?.cancel();
        } else if (!status.menungguAI) {
          _fase = _FaseLaporan.berhasil;
          _jadwalkanMasukStatus();
        }
      }

      if (_fase == _FaseLaporan.status &&
          (status.ditolak ||
              status.gagal ||
              (status.selesai && status.sudahDipublikasikan))) {
        _pollTimer?.cancel();
      }
    });

    await LaporanWargaStore.perbaruiStatus(
      id: id,
      status: status.status,
      statusPenanganan: status.statusPenanganan,
      alasan:
          status.analisisAi?['alasan']?.toString() ??
          status.analisisAi?['catatan']?.toString() ??
          status.hasilValidasi?['alasan_penolakan']?.toString(),
      catatan:
          status.analisisAi?['rekomendasi']?.toString() ??
          status.analisisAi?['ringkasan']?.toString(),
      catatanPenanganan: status.catatanPenanganan,
      kondisiPenerangan: status.kondisiPenerangan,
      fotoBukti: status.fotoBukti,
      idArtikel: status.idArtikel,
      sudahDipublikasikan: status.sudahDipublikasikan,
    );
  }

  void _jadwalkanMasukStatus() {
    if (_transisi) return;
    _transisi = true;
    Future<void>.delayed(const Duration(milliseconds: 1700), () {
      if (!mounted) return;
      setState(() => _fase = _FaseLaporan.status);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    super.dispose();
  }

  String get _alasanPenolakan {
    final s = _status;
    if (s == null) return 'Foto laporan belum memenuhi kriteria validasi AI.';
    return s.analisisAi?['alasan']?.toString() ??
        s.analisisAi?['catatan']?.toString() ??
        s.hasilValidasi?['alasan_penolakan']?.toString() ??
        s.hasilValidasi?['catatan']?.toString() ??
        'Foto laporan belum memenuhi kriteria validasi AI. Silakan kirim ulang dengan foto yang lebih jelas.';
  }

  String get _alasanGagalValidasi {
    final s = _status;
    if (s == null) {
      return 'Validasi AI gagal karena kendala teknis. Laporan belum masuk ke Dishub.';
    }
    return s.analisisAi?['alasan']?.toString() ??
        s.analisisAi?['catatan']?.toString() ??
        s.hasilValidasi?['alasan_penolakan']?.toString() ??
        s.hasilValidasi?['catatan']?.toString() ??
        'Validasi AI gagal karena kendala teknis. Laporan belum masuk ke Dishub.';
  }

  void _perbaikiLaporan() {
    _pollTimer?.cancel();
    Navigator.of(
      context,
    ).pushReplacement(MaterialPageRoute(builder: (_) => const LaporPage()));
  }

  @override
  Widget build(BuildContext context) {
    final body = switch (_fase) {
      _FaseLaporan.memvalidasi => _buildMemvalidasi(),
      _FaseLaporan.berhasil => _buildBerhasil(),
      _FaseLaporan.ditolak => _buildDitolak(),
      _FaseLaporan.gagal => _buildGagal(),
      _FaseLaporan.status => _buildStatus(),
    };

    return Scaffold(
      backgroundColor: AppColors.card,
      appBar: AppBar(
        backgroundColor: AppColors.card,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: AppColors.ink),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          _fase == _FaseLaporan.status ? 'Status Laporan' : 'Validasi Laporan',
          style: GoogleFonts.poppins(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(child: body),
    );
  }

  // ---------------------------------------------------------------
  // Fase validasi AI
  // ---------------------------------------------------------------

  Widget _buildMemvalidasi() {
    final lewat = DateTime.now().difference(_mulaiValidasi ?? DateTime.now());
    final lama = lewat.inSeconds > 45;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: AppColors.brand.withValues(alpha: .09),
                shape: BoxShape.circle,
              ),
              child: const Center(
                child: SizedBox(
                  width: 46,
                  height: 46,
                  child: CircularProgressIndicator(strokeWidth: 3.5),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'AI sedang mendeteksi foto laporan',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: AppColors.brand,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              lama
                  ? 'Validasi membutuhkan waktu lebih lama dari biasanya. '
                        'Halaman ini akan terus memperbarui status secara otomatis.'
                  : 'Mohon tunggu sebentar. Foto laporanmu sedang diperiksa '
                        'untuk memastikan kondisi penerangan jalan.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 12.5,
                color: AppColors.muted,
                height: 1.55,
              ),
            ),
            const SizedBox(height: 26),
            _kartuInfo(
              icon: Icons.photo_camera_outlined,
              judul: 'Laporan sudah tersimpan',
              isi: 'ID laporan: ${widget.idLaporan ?? '-'}',
            ),
            const SizedBox(height: 12),
            _kartuInfo(
              icon: Icons.auto_awesome_outlined,
              judul: 'Validasi otomatis',
              isi:
                  'Hasil AI akan muncul di sini dan dikirim sebagai notifikasi.',
            ),
            if (lama) ...[
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: OutlinedButton.icon(
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(
                    'Periksa lagi',
                    style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.brand,
                    side: BorderSide(color: AppColors.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBerhasil() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: const BoxDecoration(
                color: Color(0x1A1E8E6B),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.verified_rounded,
                size: 54,
                color: Color(0xFF1E8E6B),
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'Laporan berhasil tervalidasi',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AppColors.brand,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Foto laporanmu lolos validasi AI. Kamu akan diarahkan ke halaman '
              'status untuk melihat progres penanganan dari Dishub.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 12.5,
                color: AppColors.muted,
                height: 1.55,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: 150,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: const LinearProgressIndicator(
                  minHeight: 5,
                  backgroundColor: Color(0x1A1E8E6B),
                  color: Color(0xFF1E8E6B),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDitolak() {
    return _IsiLaporanGagal(
      judul: 'Laporan Ditolak AI',
      pesan: _alasanPenolakan,
      warna: const Color(0xFFD92745),
      ikon: Icons.cancel_rounded,
      onPerbaiki: _perbaikiLaporan,
    );
  }

  Widget _buildGagal() {
    return _IsiLaporanGagal(
      judul: 'Validasi AI Gagal',
      pesan: _alasanGagalValidasi,
      warna: const Color(0xFFC27605),
      ikon: Icons.warning_amber_rounded,
      onPerbaiki: _perbaikiLaporan,
    );
  }

  // ---------------------------------------------------------------
  // Halaman status dengan progres asli dari backend
  // ---------------------------------------------------------------

  Widget _buildStatus() {
    final s = _status;
    if (s == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final warna = _warnaStatus(s);
    final progres = s.progres.whereType<Map>().toList();

    return RefreshIndicator(
      onRefresh: _refresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [warna.withValues(alpha: .14), AppColors.surface],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: warna.withValues(alpha: .25)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: warna.withValues(alpha: .15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(_ikonStatus(s), color: warna, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _labelStatus(s),
                              style: GoogleFonts.poppins(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: warna,
                              ),
                            ),
                            Text(
                              s.idLaporan.isEmpty ? '-' : s.idLaporan,
                              style: GoogleFonts.poppins(
                                fontSize: 10.5,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!s.selesai && !s.ditolak && !s.gagal)
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: warna,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _deskripsiStatus(s),
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: AppColors.ink,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Progres penanganan',
              style: GoogleFonts.poppins(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 10),
            if (progres.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  'Belum ada riwayat progres. Status akan diperbarui otomatis.',
                  style: GoogleFonts.poppins(
                    fontSize: 11.5,
                    color: AppColors.muted,
                  ),
                ),
              )
            else
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < progres.length; i++)
                      _itemProgres(
                        progres[i].cast<String, dynamic>(),
                        terakhir: i == progres.length - 1,
                      ),
                  ],
                ),
              ),
            if (s.fotoBukti.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text(
                'Foto bukti perbaikan',
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: _fotoDariBase64(s.fotoBukti),
              ),
            ],
            const SizedBox(height: 18),
            _kartuInfo(
              icon: Icons.location_on_outlined,
              judul: 'Lokasi',
              isi: s.keteranganLokasi.isEmpty
                  ? 'Lokasi tidak tersedia'
                  : s.keteranganLokasi,
            ),
            if (s.kategori.isNotEmpty) ...[
              const SizedBox(height: 10),
              _kartuInfo(
                icon: Icons.category_outlined,
                judul: 'Kategori laporan',
                isi: _labelKategori(s.kategori),
              ),
            ],
            if (s.catatanPenanganan.isNotEmpty) ...[
              const SizedBox(height: 10),
              _kartuInfo(
                icon: Icons.notes_outlined,
                judul: 'Catatan perbaikan Dishub',
                isi: s.catatanPenanganan,
              ),
            ],
            if (s.kondisiPenerangan.isNotEmpty) ...[
              const SizedBox(height: 10),
              _kartuInfo(
                icon: Icons.lightbulb_outline,
                judul: 'Kondisi penerangan setelah perbaikan',
                isi: _labelKondisi(s.kondisiPenerangan),
              ),
            ],
            if (s.sudahDipublikasikan) ...[
              const SizedBox(height: 18),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E8E6B).withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFF1E8E6B).withValues(alpha: .25),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.article_outlined,
                      size: 18,
                      color: Color(0xFF1E8E6B),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Artikel perbaikan sudah terbit',
                            style: GoogleFonts.poppins(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF1E8E6B),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Semua warga bisa membaca artikel perbaikan '
                            'laporan ini di tab Artikel.',
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              color: AppColors.ink,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const ArticlePage()),
                    );
                  },
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: Text(
                    'Lihat artikel perbaikan',
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1E8E6B),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ] else if (s.selesai) ...[
              const SizedBox(height: 18),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFC27605).withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFFC27605).withValues(alpha: .25),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.publish_outlined,
                      size: 18,
                      color: Color(0xFFC27605),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Perbaikan selesai. Menunggu Dishub menerbitkan '
                        'artikel perbaikan. Setelah terbit, artikel muncul di '
                        'tab Artikel dan semua warga mendapat notifikasi.',
                        style: GoogleFonts.poppins(
                          fontSize: 11.5,
                          color: const Color(0xFFC27605),
                          height: 1.45,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).maybePop(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.brandFill,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  'Kembali',
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _itemProgres(Map<String, dynamic> item, {required bool terakhir}) {
    final judul = (item['judul'] ?? 'Progres laporan').toString();
    final deskripsi = (item['deskripsi'] ?? '').toString();
    final waktu = DateTime.tryParse(
      (item['tanggal_progres'] ?? item['created_at'] ?? '').toString(),
    );
    final warna = terakhir ? AppColors.brandFill : const Color(0xFF1E8E6B);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(color: warna, shape: BoxShape.circle),
              child: Icon(
                terakhir ? Icons.radio_button_checked : Icons.check,
                size: 12,
                color: Colors.white,
              ),
            ),
            if (!terakhir)
              Container(
                width: 2,
                height: 40,
                color: const Color(0xFF1E8E6B).withValues(alpha: .25),
              ),
          ],
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: terakhir ? 10 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  judul,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
                if (deskripsi.isNotEmpty)
                  Text(
                    deskripsi,
                    style: GoogleFonts.poppins(
                      fontSize: 10.5,
                      color: AppColors.muted,
                      height: 1.35,
                    ),
                  ),
                if (waktu != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      labelWaktu(waktu),
                      style: GoogleFonts.poppins(
                        fontSize: 9.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _kartuInfo({
    required IconData icon,
    required String judul,
    required String isi,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppColors.brand),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  judul,
                  style: GoogleFonts.poppins(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isi,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: AppColors.ink,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _fotoDariBase64(String raw) {
    try {
      var b64 = raw;
      if (b64.contains(',')) b64 = b64.substring(b64.indexOf(',') + 1);
      final bytes = base64Decode(b64.trim());
      return Image.memory(
        bytes,
        width: double.infinity,
        height: 190,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      );
    } catch (_) {
      if (raw.startsWith('http')) {
        return Image.network(
          raw,
          width: double.infinity,
          height: 190,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        );
      }
      return const SizedBox.shrink();
    }
  }

  String _labelStatus(StatusLaporan s) {
    if (s.status == 'diajukan' || s.status == 'diproses_ai') {
      return 'Laporan sedang divalidasi';
    }
    if (s.status == 'ditolak') return 'Laporan ditolak AI';
    if (s.status == 'gagal_validasi') return 'Validasi AI gagal';
    switch (s.statusPenanganan) {
      case 'dalam_penanganan':
        return 'Dalam penanganan';
      case 'menunggu_verifikasi':
        return 'Menunggu validasi bukti';
      case 'selesai_ditangani':
        return 'Selesai ditangani';
      case 'perlu_penanganan':
        return 'Perlu penanganan';
    }
    return switch (s.status) {
      'diterima' => 'Diterima AI',
      'diproses' => 'Diproses Dishub',
      'selesai' => 'Selesai ditangani',
      _ => 'Menunggu validasi',
    };
  }

  String _deskripsiStatus(StatusLaporan s) {
    if (s.status == 'ditolak') return _alasanPenolakan;
    if (s.status == 'gagal_validasi') {
      return 'Validasi teknis gagal. Laporan tetap tersimpan dan akan dicoba ulang.';
    }
    switch (s.statusPenanganan) {
      case 'dalam_penanganan':
        return 'Petugas Dishub sedang menangani laporan ini. Progres terbaru akan muncul di bawah.';
      case 'menunggu_verifikasi':
        return 'Bukti perbaikan sudah diunggah dan sedang divalidasi AI sebelum laporan ditutup.';
      case 'selesai_ditangani':
        return s.sudahDipublikasikan
            ? 'Perbaikan sudah selesai dan artikel perbaikannya sudah terbit. Semua warga bisa membacanya di tab Artikel.'
            : 'Perbaikan telah selesai ditangani. Menunggu Dishub menerbitkan artikel perbaikan. Terima kasih sudah membantu warga Indramayu.';
      case 'perlu_penanganan':
        return 'Laporan sudah diterima dan menunggu dijadwalkan untuk penanganan Dishub.';
    }
    return switch (s.status) {
      'diajukan' || 'diproses_ai' =>
        'Foto laporan sedang diperiksa oleh AI. Status akan diperbarui otomatis.',
      'diterima' =>
        'Laporan lolos validasi AI dan siap ditindaklanjuti Dishub.',
      'diproses' => 'Dishub sedang menindaklanjuti laporanmu.',
      'selesai' =>
        'Tindak lanjut laporanmu telah selesai. Terima kasih sudah membantu!',
      _ => 'Status laporan sedang diperbarui.',
    };
  }

  Color _warnaStatus(StatusLaporan s) {
    if (s.status == 'ditolak') return const Color(0xFFD92745);
    if (s.status == 'gagal_validasi') return const Color(0xFFC27605);
    if (s.selesai) return const Color(0xFF1E8E6B);
    if (s.statusPenanganan == 'dalam_penanganan' || s.status == 'diproses') {
      return const Color(0xFF2C6BB3);
    }
    return const Color(0xFF1E8E6B);
  }

  IconData _ikonStatus(StatusLaporan s) {
    if (s.status == 'ditolak') return Icons.cancel_rounded;
    if (s.status == 'gagal_validasi') return Icons.warning_amber_rounded;
    if (s.selesai) return Icons.task_alt_rounded;
    if (s.statusPenanganan == 'dalam_penanganan' || s.status == 'diproses') {
      return Icons.engineering_rounded;
    }
    if (s.menungguAI) return Icons.auto_awesome;
    return Icons.verified_rounded;
  }

  String _labelKategori(String kategori) {
    return switch (kategori) {
      'pju_mati_total' => 'PJU mati total',
      'pju_redup_kedip' => 'PJU redup / kedip',
      'tiang_roboh_rusak' => 'Tiang roboh / rusak',
      'belum_ada_jaringan' => 'Belum ada jaringan PJU',
      'lainnya' => 'Lainnya',
      _ => kategori,
    };
  }

  String _labelKondisi(String kondisi) {
    return switch (kondisi) {
      'gelap' => 'Gelap / bermasalah',
      'redup' => 'Redup',
      'baik' || 'terang' => 'Baik / terang',
      _ => kondisi,
    };
  }
}
