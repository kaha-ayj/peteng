import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/berita_api.dart' show labelWaktu;
import '../services/notifikasi_store.dart';
import '../theme/app_theme.dart';
import 'article_page.dart';
import 'lapor.dart';

/// Riwayat notifikasi lokal. Dibuka dari ikon lonceng di Home.
class NotifikasiPage extends StatefulWidget {
  const NotifikasiPage({super.key});

  @override
  State<NotifikasiPage> createState() => _NotifikasiPageState();
}

class _NotifikasiPageState extends State<NotifikasiPage> {
  bool _loading = true;
  List<RiwayatNotifikasi> _daftar = [];

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    final daftar = await NotifikasiStore.baca();
    if (!mounted) return;
    setState(() {
      _daftar = daftar;
      _loading = false;
    });
    // Tandai dibaca setelah daftar tampil supaya titik "belum dibaca" tetap
    // terlihat pada kunjungan ini.
    await NotifikasiStore.tandaiSemuaDibaca();
  }

  Future<void> _hapusSemua() async {
    final yakin = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(
          'Hapus riwayat?',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
        content: Text(
          'Semua riwayat notifikasi di perangkat ini akan dihapus.',
          style: GoogleFonts.poppins(color: AppColors.muted, fontSize: 12.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Hapus',
              style: TextStyle(color: Color(0xFFD92745)),
            ),
          ),
        ],
      ),
    );
    if (yakin != true) return;
    await NotifikasiStore.hapusSemua();
    if (!mounted) return;
    setState(() => _daftar = []);
  }

  void _buka(RiwayatNotifikasi item) {
    if (item.artikel) {
      Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const ArticlePage()));
      return;
    }
    if (item.idLaporan.isNotEmpty) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => LaporanTerkirimPage(idLaporan: item.idLaporan),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) =>
      ThemeRebuild(child: _buildPage(context));

  Widget _buildPage(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.card,
      appBar: AppBar(
        backgroundColor: AppColors.card,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new, color: AppColors.brand, size: 19),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          'Riwayat Notifikasi',
          style: GoogleFonts.poppins(
            color: AppColors.brand,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        centerTitle: true,
        actions: [
          if (_daftar.isNotEmpty)
            IconButton(
              tooltip: 'Hapus semua riwayat',
              icon: Icon(Icons.delete_sweep_outlined, color: AppColors.brand),
              onPressed: _hapusSemua,
            ),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? Center(child: CircularProgressIndicator(color: AppColors.brand))
            : RefreshIndicator(
                color: AppColors.brand,
                onRefresh: _muat,
                child: _daftar.isEmpty ? _buildEmpty() : _buildList(),
              ),
      ),
    );
  }

  Widget _buildList() {
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      itemCount: _daftar.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) => _buildItem(_daftar[index]),
    );
  }

  Widget _buildItem(RiwayatNotifikasi item) {
    final unread = !item.dibaca;
    final warna = item.artikel
        ? const Color(0xFF16834A)
        : const Color(0xFF2C6BB3);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: unread
              ? warna.withValues(alpha: .45)
              : AppColors.border,
        ),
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
          borderRadius: BorderRadius.circular(16),
          onTap: () => _buka(item),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: warna.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    item.artikel
                        ? Icons.article_outlined
                        : Icons.notifications_active_outlined,
                    color: warna,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.judul,
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                fontWeight: unread
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                color: AppColors.ink,
                              ),
                            ),
                          ),
                          if (unread)
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: warna,
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                      if (item.isi.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          item.isi,
                          style: GoogleFonts.poppins(
                            fontSize: 11.5,
                            color: AppColors.muted,
                            height: 1.4,
                          ),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      const SizedBox(height: 6),
                      Text(
                        labelWaktu(item.waktu),
                        style: GoogleFonts.poppins(
                          fontSize: 10,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (item.artikel || item.idLaporan.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(left: 4, top: 2),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: AppColors.muted,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 70),
      children: [
        Center(
          child: Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              color: AppColors.brand.withValues(alpha: .08),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.notifications_off_outlined,
              size: 42,
              color: AppColors.brand,
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Belum Ada Notifikasi',
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Info perubahan status laporan dan artikel perbaikan yang terbit '
          'akan muncul di sini.',
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(
            fontSize: 12.5,
            color: AppColors.muted,
            height: 1.45,
          ),
        ),
      ],
    );
  }
}
