import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'home.dart' show AppColors, AppBottomNav;
import '../theme/app_theme.dart';
import '../services/berita_api.dart';
import '../widgets/artikel_detail_sheet.dart';
import 'peta_rute.dart';
import 'lapor.dart';
import '../widgets/profile_button.dart';

class _Feed {
  const _Feed({
    required this.dishub,
    required this.berita,
    required this.beritaOffline,
  });

  final List<ArticleModel> dishub;
  final List<ArticleModel> berita;
  final bool beritaOffline;
}

class ArticlePage extends StatefulWidget {
  const ArticlePage({super.key});

  @override
  State<ArticlePage> createState() => _ArticlePageState();
}

class _ArticlePageState extends State<ArticlePage> {
  final int _navIndex = 3;
  int _selectedCategory = 0;
  String _searchQuery = '';
  final TextEditingController _searchC = TextEditingController();
  late Future<_Feed> _futureFeed;

  final List<String> _categories = [
    'Semua',
    'Perbaikan',
    'Kriminalitas',
    'Keselamatan',
    'Penerangan',
  ];

  @override
  void initState() {
    super.initState();
    _futureFeed = _muatFeed();
  }

  @override
  void dispose() {
    _searchC.dispose();
    super.dispose();
  }

  void _onNavTap(int i) {
    if (i == 3) return;

    switch (i) {
      case 0:
        Navigator.of(context).popUntil((r) => r.isFirst);
        break;
      case 1:
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const PetaRutePage()),
        );
        break;
      case 2:
        Navigator.of(
          context,
        ).pushReplacement(MaterialPageRoute(builder: (_) => const LaporPage()));
        break;
    }
  }

  Future<void> _muatUlang() async {
    final feed = _muatFeed();
    setState(() => _futureFeed = feed);
    await feed;
  }

  Future<_Feed> _muatFeed() async {
    // Dua sumber saja: artikel perbaikan Dishub dan berita web/Google News.
    // Laporan warga mentah tidak lagi ditampilkan di tab Artikel.
    const batas = Duration(seconds: 10);

    final dishubFuture = ArtikelApi.ambil().timeout(
      batas,
      onTimeout: () => const <ArtikelDishub>[],
    );
    final beritaFuture = BeritaApi.ambilBeritaIndramayu();

    final dishub = await dishubFuture;
    var berita = await beritaFuture;

    final offline = berita.isEmpty;
    if (offline) berita = _beritaContoh();

    return _Feed(
      dishub: dishub.map(articleModelDariDishub).toList(),
      berita: berita.map(articleModelDariBerita).toList(),
      beritaOffline: offline,
    );
  }

  /// Dipakai kalau perangkat sedang offline / Google News tidak bisa diakses.
  List<BeritaItem> _beritaContoh() {
    final sekarang = DateTime.now();
    return [
      BeritaItem(
        judul: 'Waspada Begal di Ruas Jalan Minim Penerangan Indramayu',
        sumber: 'Contoh Berita',
        url: '',
        waktu: sekarang.subtract(const Duration(hours: 2)),
        kategori: 'Kriminalitas',
      ),
      BeritaItem(
        judul: 'Pemkab Indramayu Perbaiki Lampu Penerangan Jalan',
        sumber: 'Contoh Berita',
        url: '',
        waktu: sekarang.subtract(const Duration(hours: 6)),
        kategori: 'Penerangan',
      ),
      BeritaItem(
        judul: 'Tips Aman Berkendara Malam Hari di Jalan Minim Lampu',
        sumber: 'Contoh Berita',
        url: '',
        waktu: sekarang.subtract(const Duration(days: 1)),
        kategori: 'Keselamatan',
      ),
    ];
  }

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
        bottomNavigationBar: AppBottomNav(index: _navIndex, onTap: _onNavTap),
        body: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            color: AppColors.brand,
            onRefresh: _muatUlang,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeader(),
                  const SizedBox(height: 20),
                  _buildSearchBar(),
                  const SizedBox(height: 16),
                  _buildCategoryChips(),
                  const SizedBox(height: 20),
                  _buildFeed(),
                  const SizedBox(height: 20),
                  _buildCTACard(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'PORTAL INFORMASI',
                style: GoogleFonts.poppins(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: .8,
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Artikel & Kabar Indramayu',
                style: GoogleFonts.poppins(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: AppColors.brand,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Artikel perbaikan dari Dishub dan kabar penerangan jalan '
                'di sekitar Indramayu.',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  color: AppColors.muted,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        const ProfileButton(),
      ],
    );
  }

  Widget _buildSearchBar() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: TextField(
        controller: _searchC,
        onChanged: (value) => setState(() => _searchQuery = value),
        textInputAction: TextInputAction.search,
        style: GoogleFonts.poppins(fontSize: 13, color: AppColors.ink),
        decoration: InputDecoration(
          hintText: 'Cari artikel atau berita...',
          hintStyle: GoogleFonts.poppins(fontSize: 13, color: AppColors.muted),
          prefixIcon: Icon(Icons.search, color: AppColors.brand, size: 22),
          suffixIcon: _searchQuery.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Hapus pencarian',
                  icon: const Icon(Icons.close, size: 19),
                  color: AppColors.muted,
                  onPressed: () {
                    _searchC.clear();
                    setState(() => _searchQuery = '');
                  },
                ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
        ),
      ),
    );
  }

  Widget _buildCategoryChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: List.generate(_categories.length, (i) {
          final active = i == _selectedCategory;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(
                _categories[i],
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
              onSelected: (_) => setState(() => _selectedCategory = i),
            ),
          );
        }),
      ),
    );
  }

  bool _cocok(ArticleModel a, String query) {
    final kategoriCocok =
        _selectedCategory == 0 || a.tag == _categories[_selectedCategory];
    if (!kategoriCocok) return false;
    if (query.isEmpty) return true;
    return a.title.toLowerCase().contains(query) ||
        a.description.toLowerCase().contains(query) ||
        a.source.toLowerCase().contains(query) ||
        a.tag.toLowerCase().contains(query);
  }

  Widget _buildFeed() {
    return FutureBuilder<_Feed>(
      future: _futureFeed,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(40),
              child: CircularProgressIndicator(color: AppColors.brand),
            ),
          );
        }

        final feed = snapshot.data;
        if (feed == null) {
          return _pesanKosong(
            'Gagal memuat berita.',
            aksi: TextButton(
              onPressed: _muatUlang,
              child: const Text('Coba lagi'),
            ),
          );
        }

        final query = _searchQuery.trim().toLowerCase();
        // Tab Artikel hanya memuat artikel perbaikan dari Dishub dan berita
        // web/Google News. Artikel manual dan laporan warga mentah disaring.
        final dishub = feed.dishub
            .where((a) => a.tag == 'Perbaikan')
            .where((a) => _cocok(a, query))
            .toList();
        final berita = feed.berita.where((a) => _cocok(a, query)).toList();

        if (dishub.isEmpty && berita.isEmpty) {
          return _pesanKosong(
            query.isNotEmpty
                ? 'Tidak ada berita dengan kata kunci "$_searchQuery".'
                : 'Belum ada berita untuk kategori ini.',
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (feed.beritaOffline) ...[
              _infoOffline(),
              const SizedBox(height: 14),
            ],
            if (dishub.isNotEmpty) ...[
              _sectionHeader(
                icon: Icons.verified_outlined,
                title: 'Artikel Perbaikan Dishub',
                subtitle:
                    'Hasil perbaikan dari laporan warga yang sudah selesai',
                jumlah: dishub.length,
              ),
              const SizedBox(height: 10),
              for (final a in dishub) _buildArticleCard(a),
              const SizedBox(height: 10),
            ],
            if (berita.isNotEmpty) ...[
              _sectionHeader(
                icon: Icons.public_outlined,
                title: 'Kabar Indramayu',
                subtitle: 'Kriminalitas & penerangan jalan dari media',
                jumlah: berita.length,
              ),
              const SizedBox(height: 10),
              for (final a in berita) _buildArticleCard(a),
            ],
          ],
        );
      },
    );
  }

  Widget _infoOffline() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Icon(Icons.wifi_off_rounded, size: 18, color: AppColors.muted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Berita terbaru belum bisa dimuat. Menampilkan contoh berita.',
              style: GoogleFonts.poppins(
                fontSize: 11,
                color: AppColors.muted,
                height: 1.35,
              ),
            ),
          ),
          TextButton(
            onPressed: _muatUlang,
            child: Text(
              'Muat ulang',
              style: GoogleFonts.poppins(
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader({
    required IconData icon,
    required String title,
    required String subtitle,
    required int jumlah,
  }) {
    return Row(
      children: [
        Icon(icon, size: 17, color: AppColors.brand),
        const SizedBox(width: 7),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.poppins(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.brand,
                ),
              ),
              Text(
                subtitle,
                style: GoogleFonts.poppins(
                  fontSize: 10,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
        ),
        Text(
          '$jumlah item',
          style: GoogleFonts.poppins(fontSize: 10.5, color: AppColors.muted),
        ),
      ],
    );
  }

  Widget _pesanKosong(String pesan, {Widget? aksi}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          children: [
            Icon(
              Icons.article_outlined,
              size: 42,
              color: AppColors.brand.withValues(alpha: .3),
            ),
            const SizedBox(height: 10),
            Text(
              pesan,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 12.5,
                color: AppColors.muted,
              ),
            ),
            ?aksi,
          ],
        ),
      ),
    );
  }

  Widget _buildArticleCard(ArticleModel article) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => tampilkanDetailArtikel(context, article),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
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
                    const Spacer(),
                    Text(
                      article.time,
                      style: GoogleFonts.poppins(
                        fontSize: 10,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  article.title,
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: AppColors.ink,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  article.description,
                  style: GoogleFonts.poppins(
                    color: AppColors.muted,
                    fontSize: 12,
                    height: 1.4,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      Icons.newspaper_outlined,
                      size: 14,
                      color: AppColors.brand.withValues(alpha: .6),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        article.source,
                        style: GoogleFonts.poppins(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w500,
                          color: AppColors.muted,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (article.url != null && article.url!.isNotEmpty)
                      Icon(
                        Icons.open_in_new_rounded,
                        size: 14,
                        color: AppColors.brand.withValues(alpha: .6),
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

  Widget _buildCTACard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.brandFill, AppColors.brandSoft],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.brandFill.withValues(alpha: .22),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.lightbulb_outline,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Ruas Jalan Gelap di Sekitarmu?',
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Bantu warga Indramayu dengan melaporkan kondisi penerangan jalan.',
            style: GoogleFonts.poppins(
              color: Colors.white.withValues(alpha: .75),
              fontSize: 11.5,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton.icon(
              onPressed: () => _onNavTap(2),
              icon: const Icon(Icons.campaign_outlined, size: 18),
              label: Text(
                'Lapor Sekarang',
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00C4FF),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
