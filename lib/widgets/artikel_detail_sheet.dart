import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/berita_api.dart';
import '../theme/app_theme.dart';
import 'safe_image.dart';

/// Model tampilan satu artikel/berita yang dipakai bersama oleh halaman
/// Artikel dan section Kabar PETENG di Home.
class ArticleModel {
  const ArticleModel({
    required this.title,
    required this.description,
    required this.tag,
    required this.source,
    required this.time,
    required this.tagColor,
    this.url,
    this.gambar,
    this.gambarSebelum,
    this.waktu,
  });

  final String title;
  final String description;
  final String tag;
  final String source;
  final String time;
  final Color tagColor;
  final String? url;
  final String? gambar;
  final String? gambarSebelum;

  /// Tanggal publikasi asli (dipakai untuk format tanggal di kartu).
  final DateTime? waktu;
}

/// Warna label kategori artikel, menyesuaikan tema gelap.
Color warnaTagArtikel(String tag) {
  final base = switch (tag) {
    'Perbaikan' => const Color(0xFF1E8E6B),
    'Artikel' => const Color(0xFF2C6BB3),
    'Laporan Warga' => const Color(0xFF6B4FBB),
    'Kriminalitas' => const Color(0xFFD92745),
    'Keselamatan' => const Color(0xFFC27605),
    'Penerangan' => const Color(0xFF2C6BB3),
    'Infrastruktur' => const Color(0xFF16834A),
    _ => const Color(0xFF46507A),
  };
  return AppColors.isDark ? Color.lerp(base, Colors.white, .35)! : base;
}

/// Mengubah artikel backend Dishub menjadi model tampilan.
ArticleModel articleModelDariDishub(ArtikelDishub a) {
  // Artikel hasil publikasi perbaikan ditandai backend lewat `perbaikan`.
  // Artikel biasa memakai kategori aslinya, atau `Artikel` bila kosong.
  final tag = a.perbaikan
      ? 'Perbaikan'
      : (a.kategori.trim().isEmpty ? 'Artikel' : a.kategori);

  return ArticleModel(
    title: a.judul,
    description: a.isi,
    tag: tag,
    source: a.sumber,
    time: labelWaktu(a.waktu),
    tagColor: warnaTagArtikel(tag),
    url: a.link.isEmpty ? null : a.link,
    gambar: a.gambar,
    gambarSebelum: a.gambarSebelum,
    waktu: a.waktu,
  );
}

/// Mengubah berita Google News menjadi model tampilan.
ArticleModel articleModelDariBerita(BeritaItem b) {
  final deskripsi = switch (b.kategori) {
    'Kriminalitas' =>
      'Kejahatan jalanan di wilayah Indramayu. Waspadai ruas jalan gelap, '
          'terutama saat melintas malam hari.',
    'Penerangan' =>
      'Kabar penerangan jalan (PJU) di Indramayu dan upaya membuat ruas '
          'jalan lebih terang.',
    'Keselamatan' =>
      'Informasi keselamatan berkendara dan kondisi jalan di Indramayu.',
    _ => 'Kabar terbaru seputar wilayah Indramayu.',
  };

  return ArticleModel(
    title: b.judul,
    description: deskripsi,
    tag: b.kategori,
    source: b.sumber,
    time: labelWaktu(b.waktu),
    tagColor: warnaTagArtikel(b.kategori),
    url: b.url,
    waktu: b.waktu,
  );
}

/// Merapikan teks artikel (menghapus baris baru berlebih) untuk ringkasan.
String ringkasTeksArtikel(String teks) {
  return teks.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Menampilkan detail artikel dalam bottom sheet yang sama seperti di halaman
/// Artikel.
Future<void> tampilkanDetailArtikel(
  BuildContext context,
  ArticleModel article,
) async {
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
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: article.tagColor.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      article.tag,
                      style: GoogleFonts.poppins(
                        color: article.tagColor,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    article.title,
                    style: GoogleFonts.poppins(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${article.source} • ${article.time}',
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      color: AppColors.muted,
                    ),
                  ),
                  if (article.gambarSebelum != null ||
                      article.gambar != null) ...[
                    const SizedBox(height: 14),
                    if (article.gambarSebelum != null && article.gambar != null)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _fotoArtikel(
                              article.gambarSebelum!,
                              'Sebelum',
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _fotoArtikel(article.gambar!, 'Sesudah'),
                          ),
                        ],
                      )
                    else
                      _fotoArtikel(
                        article.gambarSebelum ?? article.gambar!,
                        article.gambarSebelum != null ? 'Sebelum' : 'Sesudah',
                      ),
                  ],
                  const SizedBox(height: 14),
                  Text(
                    article.description,
                    style: GoogleFonts.poppins(
                      fontSize: 12.5,
                      color: AppColors.ink,
                      height: 1.55,
                    ),
                  ),
                  if (article.url != null && article.url!.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          final ok = await launchUrl(
                            Uri.parse(article.url!),
                            mode: LaunchMode.externalApplication,
                          );
                          if (!ok && ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Tidak bisa membuka tautan berita.',
                                ),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: Text(
                          article.source.trim().isEmpty
                              ? 'Buka tautan'
                              : 'Baca di ${article.source}',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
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
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Widget _fotoArtikel(String src, String label) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: GoogleFonts.poppins(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: AppColors.muted,
        ),
      ),
      const SizedBox(height: 4),
      SafeImage(
        src: src,
        width: double.infinity,
        height: 150,
        fit: BoxFit.cover,
        borderRadius: BorderRadius.circular(12),
      ),
    ],
  );
}
