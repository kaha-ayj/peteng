import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/berita_api.dart';
import '../theme/app_theme.dart';
import '../widgets/safe_image.dart';
import 'article_page.dart';
import 'lapor.dart';
import 'laporan_api.dart';

class LaporanSayaPage extends StatefulWidget {
  const LaporanSayaPage({super.key, this.roadmap = false});

  /// Mode roadmap menampilkan milestone penanganan Dishub pada tiap kartu.
  /// Hanya laporan yang sudah lolos validasi AI dan masuk ke Dishub yang
  /// ditampilkan. Dipakai oleh ikon checklist di Home.
  final bool roadmap;

  @override
  State<LaporanSayaPage> createState() => _LaporanSayaPageState();
}

class _LaporanSayaPageState extends State<LaporanSayaPage>
    with WidgetsBindingObserver {
  bool _loading = true;
  List<LaporanWargaItem> _daftar = [];
  int _filterIndex = 0;

  final List<String> _filters = [
    'Semua',
    'Diterima',
    'Ditolak AI',
    'Menunggu Validasi',
    'Diproses Dishub',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _muatLaporan(sinkronkan: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_loading) {
      _muatLaporan(sinkronkan: true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _muatLaporan({bool sinkronkan = false}) async {
    setState(() => _loading = true);
    final hasil = await LaporanWargaStore.ambil(sinkronkanStatus: sinkronkan);
    if (!mounted) return;
    setState(() {
      _daftar = hasil;
      _loading = false;
    });
  }

  List<LaporanWargaItem> get _filteredList {
    var daftar = _daftar;
    if (widget.roadmap) {
      daftar = daftar.where(_sudahMasukDishub).toList();
    }
    if (_filterIndex == 0) return daftar;
    return daftar.where((item) {
      switch (_filterIndex) {
        case 1: // Diterima
          return item.isDiterima &&
              (item.status == 'diterima' || item.status == 'selesai');
        case 2: // Ditolak AI
          return item.isGagalValidasiAi;
        case 3: // Menunggu Validasi
          return item.isMenunggu;
        case 4: // Diproses Dishub
          return item.status == 'diproses';
        default:
          return true;
      }
    }).toList();
  }

  /// Laporan dianggap sudah masuk penanganan Dishub setelah lolos validasi AI.
  /// Laporan yang ditolak / masih divalidasi tidak masuk roadmap.
  bool _sudahMasukDishub(LaporanWargaItem item) {
    final status = item.status.toLowerCase();
    final penanganan = item.statusPenanganan.toLowerCase();

    return penanganan == 'perlu_penanganan' ||
        penanganan == 'dalam_penanganan' ||
        penanganan == 'menunggu_verifikasi' ||
        penanganan == 'selesai_ditangani' ||
        status == 'diterima' ||
        status == 'diproses' ||
        status == 'selesai';
  }

  /// 0 = Menunggu tindak lanjut dari Dishub,
  /// 1 = Sedang ditangani,
  /// 2 = Sudah ditangani.
  int _milestoneIndex(LaporanWargaItem item) {
    final status = item.status.toLowerCase();
    final penanganan = item.statusPenanganan.toLowerCase();

    if (penanganan == 'selesai_ditangani' || status == 'selesai') return 2;
    if (penanganan == 'menunggu_verifikasi') return 2;
    if (penanganan == 'dalam_penanganan' || status == 'diproses') return 1;
    return 0;
  }

  bool _milestoneSelesai(LaporanWargaItem item) {
    final status = item.status.toLowerCase();
    final penanganan = item.statusPenanganan.toLowerCase();
    return penanganan == 'selesai_ditangani' || status == 'selesai';
  }

  @override
  Widget build(BuildContext context) =>
      ThemeRebuild(child: _buildPage(context));

  Widget _buildPage(BuildContext context) {
    final filtered = _filteredList;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: AppThemeController.instance.isDark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppColors.card,
        appBar: AppBar(
          backgroundColor: AppColors.card,
          elevation: 0,
          leading: IconButton(
            icon: Icon(
              Icons.arrow_back_ios_new,
              color: AppColors.brand,
              size: 19,
            ),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          title: Text(
            widget.roadmap ? 'Status Laporan' : 'Laporan Saya',
            style: GoogleFonts.poppins(
              color: AppColors.brand,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          centerTitle: true,
          actions: [
            IconButton(
              icon: Icon(Icons.refresh_rounded, color: AppColors.brand),
              tooltip: 'Perbarui Status',
              onPressed: () => _muatLaporan(sinkronkan: true),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.roadmap)
                _buildRoadmapHeader(filtered.length)
              else
                _buildFilterChips(),
              const SizedBox(height: 8),
              Expanded(
                child: _loading
                    ? Center(
                        child: CircularProgressIndicator(
                          color: AppColors.brand,
                        ),
                      )
                    : RefreshIndicator(
                        color: AppColors.brand,
                        onRefresh: () => _muatLaporan(sinkronkan: true),
                        child: filtered.isEmpty
                            ? _buildEmptyState()
                            : ListView.separated(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.fromLTRB(
                                  20,
                                  8,
                                  20,
                                  24,
                                ),
                                itemCount: filtered.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 12),
                                itemBuilder: (ctx, i) =>
                                    _buildReportCard(filtered[i]),
                              ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilterChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Row(
        children: List.generate(_filters.length, (i) {
          final active = i == _filterIndex;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(
                _filters[i],
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: active ? Colors.white : AppColors.brand,
                ),
              ),
              selected: active,
              selectedColor: AppColors.brandFill,
              backgroundColor: AppColors.surface,
              showCheckmark: false,
              side: active
                  ? BorderSide.none
                  : BorderSide(color: AppColors.border),
              onSelected: (_) => setState(() => _filterIndex = i),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildRoadmapHeader(int jumlah) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.brand.withValues(alpha: .1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.route_outlined, size: 18, color: AppColors.brand),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Penanganan Dishub',
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                Text(
                  jumlah == 0
                      ? 'Belum ada laporan yang masuk penanganan.'
                      : '$jumlah laporan sudah masuk penanganan Dishub.',
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: AppColors.muted,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    final kosongRoadmap = widget.roadmap;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 60),
      children: [
        Center(
          child: Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: AppColors.brand.withValues(alpha: .08),
              shape: BoxShape.circle,
            ),
            child: Icon(
              kosongRoadmap ? Icons.route_outlined : Icons.assignment_outlined,
              size: 40,
              color: AppColors.brand,
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          kosongRoadmap
              ? 'Belum Ada Laporan di Penanganan Dishub'
              : (_filterIndex == 0
                    ? 'Belum Ada Laporan'
                    : 'Tidak Ada Laporan di Kategori Ini'),
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          kosongRoadmap
              ? 'Laporan yang sudah lolos validasi AI dan masuk ke Dishub '
                    'akan muncul di sini beserta progres penanganannya.'
              : (_filterIndex == 0
                    ? 'Laporan ruas jalan gelap yang kamu kirim akan tersimpan di sini beserta status validasi AI.'
                    : 'Belum ada laporan dengan filter status yang kamu pilih.'),
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(
            fontSize: 12.5,
            color: AppColors.muted,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 24),
        if (kosongRoadmap || _filterIndex == 0)
          Center(
            child: SizedBox(
              height: 44,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.of(
                    context,
                  ).push(MaterialPageRoute(builder: (_) => const LaporPage()));
                },
                icon: const Icon(Icons.campaign_outlined, size: 18),
                label: Text(
                  'Buat Laporan Sekarang',
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.brandFill,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _perbaikiLaporan() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const LaporPage()));
    if (!mounted) return;
    await _muatLaporan(sinkronkan: true);
  }

  void _tutupDanPerbaikiLaporan(BuildContext sheetCtx) {
    Navigator.of(sheetCtx).pop();
    _perbaikiLaporan();
  }

  Widget _buildReportCard(LaporanWargaItem item) {
    final statusColor = _statusColor(item.status);
    final statusIcon = _statusIcon(item.status);
    final statusText = item.labelStatus;

    final tingkatLabel = switch (item.tingkat) {
      1 => 'Redup',
      2 => 'Gelap',
      3 => 'Sangat Gelap',
      _ => '',
    };

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _showDetailSheet(item),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: .12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    statusIcon,
                                    size: 13,
                                    color: statusColor,
                                  ),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      statusText,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.poppins(
                                        color: statusColor,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (item.sudahDipublikasikan) ...[
                            const SizedBox(width: 6),
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(
                                    0xFF1E8E6B,
                                  ).withValues(alpha: .12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.article_outlined,
                                      size: 12,
                                      color: Color(0xFF1E8E6B),
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        'Artikel terbit',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.poppins(
                                          color: const Color(0xFF1E8E6B),
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      labelWaktu(item.waktu),
                      maxLines: 1,
                      style: GoogleFonts.poppins(
                        fontSize: 10.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  item.kategori.isEmpty ? 'Laporan Warga' : item.kategori,
                  style: GoogleFonts.poppins(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                if (item.lokasi.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(
                          Icons.location_on_outlined,
                          size: 14,
                          color: AppColors.brand,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          item.lokasi,
                          style: GoogleFonts.poppins(
                            fontSize: 11.5,
                            color: AppColors.muted,
                            height: 1.35,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
                if (tingkatLabel.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(
                        Icons.brightness_medium_outlined,
                        size: 13,
                        color: AppColors.muted,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Kondisi: $tingkatLabel',
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                if (widget.roadmap)
                  _buildMilestoneRoadmap(item)
                else
                  _buildAiStatusBanner(item),
                if (item.isGagalValidasiAi && !widget.roadmap) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 38,
                    child: OutlinedButton.icon(
                      onPressed: _perbaikiLaporan,
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: Text(
                        'Perbaiki Laporan',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.brand,
                        side: BorderSide(color: AppColors.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      'Lihat detail',
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.brand,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: AppColors.brand,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMilestoneRoadmap(LaporanWargaItem item) {
    final activeIndex = _milestoneIndex(item);
    final selesai = _milestoneSelesai(item);

    const labels = <String>[
      'Menunggu tindak lanjut dari Dishub',
      'Sedang ditangani',
      'Sudah ditangani',
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final stepWidth = constraints.maxWidth / 3;

              return SizedBox(
                height: 24,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned(
                      left: stepWidth / 2,
                      right: stepWidth / 2,
                      top: 11,
                      child: Row(
                        children: [
                          for (var i = 0; i < 2; i++)
                            Expanded(
                              child: Container(
                                height: 2,
                                color: _milestoneLineColor(
                                  i,
                                  activeIndex,
                                  selesai,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Row(
                      children: [
                        for (var i = 0; i < 3; i++)
                          SizedBox(
                            width: stepWidth,
                            child: Center(
                              child: _milestoneDot(
                                index: i,
                                activeIndex: activeIndex,
                                selesai: selesai,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < 3; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Text(
                      labels[i],
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                        fontSize: 9,
                        height: 1.25,
                        fontWeight: i == activeIndex
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: _milestoneTextColor(i, activeIndex, selesai),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (item.statusPenanganan.toLowerCase() == 'menunggu_verifikasi') ...[
            const SizedBox(height: 8),
            Text(
              'Bukti perbaikan sedang divalidasi AI.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 9.5,
                color: const Color(0xFFC27605),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Color _milestoneLineColor(int segment, int activeIndex, bool selesai) {
    const hijau = Color(0xFF1E8E6B);
    const biru = Color(0xFF2C6BB3);
    if (selesai) return hijau;
    if (segment < activeIndex) return hijau;
    if (segment == activeIndex) return biru.withValues(alpha: .45);
    return AppColors.border;
  }

  Color _milestoneTextColor(int index, int activeIndex, bool selesai) {
    const hijau = Color(0xFF1E8E6B);
    const biru = Color(0xFF2C6BB3);
    if (index < activeIndex || (index == activeIndex && selesai)) return hijau;
    if (index == activeIndex) return biru;
    return AppColors.muted;
  }

  Widget _milestoneDot({
    required int index,
    required int activeIndex,
    required bool selesai,
  }) {
    const hijau = Color(0xFF1E8E6B);
    const biru = Color(0xFF2C6BB3);
    final done = index < activeIndex || (index == activeIndex && selesai);
    final active = index == activeIndex && !selesai;
    final color = done ? hijau : (active ? biru : AppColors.muted);

    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: done || active ? color : AppColors.surfaceAlt,
        shape: BoxShape.circle,
        border: done || active
            ? null
            : Border.all(color: color.withValues(alpha: .6), width: 1.5),
        boxShadow: active
            ? [
                BoxShadow(
                  color: color.withValues(alpha: .28),
                  blurRadius: 6,
                  spreadRadius: 2,
                ),
              ]
            : null,
      ),
      child: Icon(
        done ? Icons.check : Icons.circle,
        size: done ? 13 : (active ? 8 : 7),
        color: done || active ? Colors.white : color,
      ),
    );
  }

  Widget _buildAiStatusBanner(LaporanWargaItem item) {
    if (item.sudahDipublikasikan) {
      return _statusBanner(
        color: const Color(0xFF1E8E6B),
        icon: Icons.article_outlined,
        text:
            'Perbaikan selesai dan artikel perbaikannya sudah terbit. '
            'Semua warga bisa membacanya di tab Artikel.',
      );
    }

    if (item.selesaiDitangani) {
      return _statusBanner(
        color: const Color(0xFFC27605),
        icon: Icons.schedule_outlined,
        text:
            'Perbaikan selesai ditangani. Menunggu Dishub menerbitkan '
            'artikel perbaikan.',
      );
    }

    if (item.statusPenanganan == 'menunggu_verifikasi') {
      return _statusBanner(
        color: const Color(0xFFC27605),
        icon: Icons.fact_check_outlined,
        text:
            'Foto bukti perbaikan sedang divalidasi AI. Status selesai '
            'diperbarui otomatis bila bukti dinilai sudah terang.',
      );
    }

    if (item.statusPenanganan == 'dalam_penanganan') {
      return _statusBanner(
        color: const Color(0xFF2C6BB3),
        icon: Icons.engineering_outlined,
        text: 'Petugas Dishub sedang menangani laporan ini.',
      );
    }

    if (item.isDitolak) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFD92745).withValues(alpha: .08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: const Color(0xFFD92745).withValues(alpha: .2),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.cancel_outlined,
              size: 16,
              color: Color(0xFFD92745),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                item.alasanPenolakan != null && item.alasanPenolakan!.isNotEmpty
                    ? 'Ditolak AI: ${item.alasanPenolakan}'
                    : 'Laporan ditolak AI: foto tidak memenuhi kriteria penerangan jalan.',
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  color: const Color(0xFFD92745),
                  height: 1.35,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (item.isGagalValidasi) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFC27605).withValues(alpha: .08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: const Color(0xFFC27605).withValues(alpha: .2),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              size: 16,
              color: Color(0xFFC27605),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                item.alasanPenolakan != null && item.alasanPenolakan!.isNotEmpty
                    ? 'Validasi AI gagal: ${item.alasanPenolakan}'
                    : 'Validasi AI gagal karena kendala teknis. Silakan perbaiki laporan dan kirim ulang.',
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  color: const Color(0xFFC27605),
                  height: 1.35,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (item.isDiterima) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFF1E8E6B).withValues(alpha: .08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: const Color(0xFF1E8E6B).withValues(alpha: .2),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.check_circle_outline,
              size: 16,
              color: Color(0xFF1E8E6B),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                item.catatanAi != null && item.catatanAi!.isNotEmpty
                    ? 'Diterima AI: ${item.catatanAi}'
                    : 'Foto tervalidasi AI. Laporan telah masuk ke sistem Dishub untuk ditindaklanjuti.',
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  color: const Color(0xFF1E8E6B),
                  height: 1.35,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Sedang menunggu / diproses AI
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFC27605).withValues(alpha: .08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: const Color(0xFFC27605).withValues(alpha: .2),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.auto_awesome_outlined,
            size: 16,
            color: Color(0xFFC27605),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Laporan tersimpan. Sedang menunggu antrean validasi otomatis oleh AI.',
              style: GoogleFonts.poppins(
                fontSize: 11,
                color: const Color(0xFFC27605),
                height: 1.35,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusBanner({
    required Color color,
    required IconData icon,
    required String text,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: .2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.poppins(
                fontSize: 11,
                color: color,
                height: 1.35,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _statusColor(String status) {
    return switch (status.toLowerCase()) {
      'diterima' => const Color(0xFF1E8E6B),
      'ditolak' => const Color(0xFFD92745),
      'gagal_validasi' => const Color(0xFFC27605),
      'diproses_ai' => const Color(0xFFC27605),
      'diproses' => const Color(0xFF2C6BB3),
      'selesai' => const Color(0xFF16834A),
      _ => const Color(0xFFC27605),
    };
  }

  IconData _statusIcon(String status) {
    return switch (status.toLowerCase()) {
      'diterima' => Icons.check_circle_rounded,
      'ditolak' => Icons.cancel_rounded,
      'gagal_validasi' => Icons.warning_amber_rounded,
      'diproses_ai' => Icons.auto_awesome,
      'diproses' => Icons.engineering_rounded,
      'selesai' => Icons.task_alt_rounded,
      _ => Icons.hourglass_top_rounded,
    };
  }

  Future<void> _showDetailSheet(LaporanWargaItem item) async {
    final statusFuture = item.id.isEmpty
        ? Future<StatusLaporan?>.value(null)
        : LaporanApi.ambilStatus(item.id);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ThemeRebuild(
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.border,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: _statusColor(
                              item.status,
                            ).withValues(alpha: .12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _statusIcon(item.status),
                                size: 14,
                                color: _statusColor(item.status),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                item.labelStatus,
                                style: GoogleFonts.poppins(
                                  color: _statusColor(item.status),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        Text(
                          labelWaktu(item.waktu),
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      item.kategori.isEmpty ? 'Laporan Warga' : item.kategori,
                      style: GoogleFonts.poppins(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    if (item.id.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'ID Laporan: ${item.id}',
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                    if (item.fotoBase64 != null &&
                        item.fotoBase64!.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: _buildFotoPreview(item.fotoBase64!),
                      ),
                    ],
                    if (item.fotoBukti != null &&
                        item.fotoBukti!.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(
                        'Foto Bukti Perbaikan',
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 6),
                      SafeImage(
                        src: item.fotoBukti,
                        width: double.infinity,
                        height: 180,
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FutureBuilder<StatusLaporan?>(
                      future: statusFuture,
                      builder: (context, snapshot) {
                        final status = snapshot.data;
                        if (status != null && status.progres.isNotEmpty) {
                          return _buildProgresTimeline(status.progres);
                        }
                        return _buildTimeline(item);
                      },
                    ),
                    if (item.isGagalValidasiAi && !widget.roadmap) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: ElevatedButton.icon(
                          onPressed: () => _tutupDanPerbaikiLaporan(ctx),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: Text(
                            'Perbaiki Laporan',
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.brandFill,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    if (item.lokasi.isNotEmpty) ...[
                      _detailRow(
                        icon: Icons.location_on_outlined,
                        label: 'Lokasi',
                        value: item.lokasi,
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (item.deskripsi.isNotEmpty) ...[
                      _detailRow(
                        icon: Icons.notes_outlined,
                        label: 'Keterangan Tambahan',
                        value: item.deskripsi,
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (item.alasanPenolakan != null &&
                        item.alasanPenolakan!.isNotEmpty) ...[
                      _detailRow(
                        icon: Icons.info_outline,
                        label: 'Catatan Penolakan AI',
                        value: item.alasanPenolakan!,
                        color: const Color(0xFFD92745),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (item.catatanAi != null &&
                        item.catatanAi!.isNotEmpty) ...[
                      _detailRow(
                        icon: Icons.auto_awesome_outlined,
                        label: 'Catatan Analisis AI',
                        value: item.catatanAi!,
                        color: const Color(0xFF1E8E6B),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (item.statusPenanganan == 'dalam_penanganan') ...[
                      _buildAiStatusBanner(item),
                      const SizedBox(height: 14),
                    ],
                    if (item.catatanPenanganan.isNotEmpty) ...[
                      _detailRow(
                        icon: Icons.engineering_outlined,
                        label: 'Catatan Penanganan Dishub',
                        value: item.catatanPenanganan,
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (item.kondisiPenerangan.isNotEmpty) ...[
                      _detailRow(
                        icon: Icons.lightbulb_outline,
                        label: 'Kondisi Penerangan Setelah Perbaikan',
                        value: _labelKondisiPenerangan(item.kondisiPenerangan),
                        color: const Color(0xFF1E8E6B),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (item.sudahDipublikasikan) ...[
                      _detailRow(
                        icon: Icons.article_outlined,
                        label: 'Status Publikasi',
                        value:
                            'Artikel perbaikan sudah terbit dan bisa dibaca '
                            'semua warga di tab Artikel.',
                        color: const Color(0xFF1E8E6B),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const ArticlePage(),
                              ),
                            );
                          },
                          icon: const Icon(Icons.open_in_new_rounded, size: 18),
                          label: Text(
                            'Lihat Artikel Perbaikan',
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF1E8E6B),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ] else if (item.selesaiDitangani) ...[
                      _statusBanner(
                        color: const Color(0xFFC27605),
                        icon: Icons.publish_outlined,
                        text:
                            'Perbaikan sudah selesai. Menunggu Dishub '
                            'menerbitkan artikel perbaikan. Setelah terbit, '
                            'artikel muncul di tab Artikel dan semua warga '
                            'mendapat notifikasi.',
                      ),
                      const SizedBox(height: 10),
                    ],
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          Navigator.of(ctx).pop();
                          if (item.id.isNotEmpty) {
                            final s = await LaporanApi.ambilStatus(item.id);
                            if (s != null) {
                              await LaporanWargaStore.perbaruiStatus(
                                id: item.id,
                                status: s.status,
                                statusPenanganan: s.statusPenanganan,
                                alasan:
                                    s.analisisAi?['alasan']?.toString() ??
                                    s.analisisAi?['catatan']?.toString() ??
                                    s.hasilValidasi?['alasan_penolakan']
                                        ?.toString(),
                                catatan:
                                    s.analisisAi?['rekomendasi']?.toString() ??
                                    s.analisisAi?['ringkasan']?.toString(),
                                catatanPenanganan: s.catatanPenanganan,
                                kondisiPenerangan: s.kondisiPenerangan,
                                fotoBukti: s.fotoBukti,
                                idArtikel: s.idArtikel,
                                sudahDipublikasikan: s.sudahDipublikasikan,
                              );
                              if (mounted) {
                                await _muatLaporan(sinkronkan: true);
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Status diperbarui: ${s.status}',
                                    ),
                                  ),
                                );
                              }
                            }
                          }
                        },
                        icon: const Icon(Icons.sync_rounded, size: 18),
                        label: Text(
                          'Cek Status Terbaru',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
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
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProgresTimeline(List<dynamic> progres) {
    final items = progres.whereType<Map>().toList();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Progres Laporan',
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < items.length; i++)
            _timelineStep(
              title: (items[i]['judul'] ?? 'Progres laporan').toString(),
              desc: () {
                final deskripsi = (items[i]['deskripsi'] ?? '').toString();
                final waktu = DateTime.tryParse(
                  (items[i]['tanggal_progres'] ?? items[i]['created_at'] ?? '')
                      .toString(),
                );
                final bagian = <String>[
                  if (deskripsi.isNotEmpty) deskripsi,
                  if (waktu != null) labelWaktu(waktu),
                ];
                return bagian.join(' · ');
              }(),
              done: true,
              isLast: i == items.length - 1,
            ),
        ],
      ),
    );
  }

  Widget _buildTimeline(LaporanWargaItem item) {
    final diajukanDone = true;
    final validasiDone = !item.isMenunggu;
    final isDitolak = item.isDitolak;
    final isGagal = item.isGagalValidasi;
    final penanganan = item.statusPenanganan.toLowerCase();
    final dalamPenanganan =
        penanganan == 'dalam_penanganan' || item.status == 'diproses';
    final menungguBukti = penanganan == 'menunggu_verifikasi';
    final selesai = item.selesaiDitangani;
    final terbit = item.sudahDipublikasikan;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Progres Laporan',
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 12),
          _timelineStep(
            title: 'Laporan Diajukan',
            desc: 'Laporan warga tersimpan di sistem.',
            done: diajukanDone,
            isLast: false,
          ),
          _timelineStep(
            title: isDitolak
                ? 'Validasi AI: Ditolak'
                : (isGagal
                      ? 'Validasi AI: Gagal'
                      : (validasiDone
                            ? 'Validasi AI: Diterima'
                            : 'Validasi AI: Menunggu')),
            desc: isDitolak
                ? 'Foto tidak memenuhi syarat kondisi penerangan jalan.'
                : (isGagal
                      ? 'Validasi AI mengalami gangguan teknis. Silakan perbaiki laporan dan kirim ulang.'
                      : (validasiDone
                            ? 'Kondisi kegelapan jalan terverifikasi.'
                            : 'Sedang dianalisis oleh AI.')),
            done: validasiDone,
            isError: isDitolak || isGagal,
            errorColor: isGagal ? const Color(0xFFC27605) : null,
            errorIcon: isGagal ? Icons.warning_amber_rounded : null,
            isLast: false,
          ),
          if (!isDitolak && !isGagal) ...[
            _timelineStep(
              title: 'Penanganan Dishub',
              desc: menungguBukti
                  ? 'Bukti perbaikan dikirim dan sedang divalidasi AI.'
                  : (dalamPenanganan
                        ? 'Petugas Dishub sedang menindaklanjuti laporan.'
                        : (selesai
                              ? 'Laporan sudah ditangani petugas Dishub.'
                              : 'Menunggu jadwal perbaikan dari Dishub.')),
              done: dalamPenanganan || menungguBukti || selesai,
              isLast: false,
            ),
            _timelineStep(
              title: 'Perbaikan Selesai',
              desc: selesai
                  ? 'Penerangan jalan telah diperbaiki.'
                  : 'Laporan selesai setelah lampu diperbaiki.',
              done: selesai,
              isLast: !selesai,
            ),
            if (selesai)
              _timelineStep(
                title: terbit
                    ? 'Artikel Perbaikan Terbit'
                    : 'Publikasi Artikel',
                desc: terbit
                    ? 'Artikel perbaikan sudah terbit dan bisa dibaca semua warga.'
                    : 'Menunggu Dishub menerbitkan artikel perbaikan.',
                done: terbit,
                isLast: true,
              ),
          ],
        ],
      ),
    );
  }

  String _labelKondisiPenerangan(String kode) {
    return switch (kode.toLowerCase()) {
      'terang' => 'Terang',
      'baik' => 'Baik / terang',
      'redup' => 'Redup',
      'gelap' => 'Gelap',
      _ => kode,
    };
  }

  Widget _timelineStep({
    required String title,
    required String desc,
    required bool done,
    bool isError = false,
    Color? errorColor,
    IconData? errorIcon,
    bool isLast = false,
  }) {
    final color = isError
        ? (errorColor ?? const Color(0xFFD92745))
        : (done ? const Color(0xFF1E8E6B) : AppColors.muted);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: color.withValues(alpha: done ? 1.0 : .2),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isError
                    ? (errorIcon ?? Icons.close)
                    : (done ? Icons.check : Icons.circle_outlined),
                size: 11,
                color: done ? Colors.white : color,
              ),
            ),
            if (!isLast)
              Container(
                width: 2,
                height: 28,
                color: color.withValues(alpha: .3),
              ),
          ],
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
                Text(
                  desc,
                  style: GoogleFonts.poppins(
                    fontSize: 10.5,
                    color: AppColors.muted,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _detailRow({
    required IconData icon,
    required String label,
    required String value,
    Color? color,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color ?? AppColors.brand),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.poppins(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: color ?? AppColors.ink,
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

  Widget _buildFotoPreview(String raw) {
    try {
      var b64 = raw;
      if (b64.contains(',')) {
        b64 = b64.substring(b64.indexOf(',') + 1);
      }
      final bytes = base64Decode(b64.trim());
      return Image.memory(
        bytes,
        width: double.infinity,
        height: 180,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      );
    } catch (_) {
      if (raw.startsWith('http')) {
        return Image.network(
          raw,
          width: double.infinity,
          height: 180,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        );
      }
      return const SizedBox.shrink();
    }
  }
}
