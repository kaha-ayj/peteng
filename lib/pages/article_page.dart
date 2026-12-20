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

class ArticlePage extends StatefulWidget {
  const ArticlePage({super.key, this.ambilArtikel});

  /// Opsional untuk pengujian; default memakai [ArtikelApi.ambil].
  final Future<List<ArtikelDishub>> Function()? ambilArtikel;

  @override
  State<ArticlePage> createState() => _ArticlePageState();
}

class _ArticlePageState extends State<ArticlePage> {
  final int _navIndex = 3;
  String _selectedCategory = 'Semua';
  String _searchQuery = '';
  final TextEditingController _searchC = TextEditingController();
  late Future<List<ArticleModel>> _futureArtikel;

  List<String> _categories = const ['Semua'];

  @override
  void initState() {
    super.initState();
    _futureArtikel = _muatArtikel();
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
    final artikel = _muatArtikel();
    setState(() => _futureArtikel = artikel);
    await artikel;
  }

  Future<List<ArticleModel>> _muatArtikel() async {
    // Satu-satunya sumber halaman Artikel: artikel yang dipublikasikan admin
    // Dishub melalui Web DISHUB.
    final ambil = widget.ambilArtikel ?? ArtikelApi.ambil;
    final artikel = await ambil().timeout(
      const Duration(seconds: 10),
      onTimeout: () => const <ArtikelDishub>[],
    );

    final model = artikel.map(articleModelDariDishub).toList();

    if (mounted) {
      final kategori = _susunKategori(model);
      setState(() {
        _categories = kategori;
        if (!kategori.contains(_selectedCategory)) {
          _selectedCategory = 'Semua';
        }
      });
    }

    return model;
  }

  /// Kategori filter mengikuti tag artikel yang benar-benar dikembalikan
  /// backend supaya filter tetap relevan.
  List<String> _susunKategori(List<ArticleModel> artikel) {
    final tag = <String>{
      for (final a in artikel)
        if (a.tag.trim().isNotEmpty) a.tag,
    };
    final urut = tag.toList()..sort();
    return ['Semua', ...urut];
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
                'Artikel yang dipublikasikan Dishub Indramayu.',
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
          hintText: 'Cari artikel...',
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
          final active = _categories[i] == _selectedCategory;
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
              onSelected: (_) =>
                  setState(() => _selectedCategory = _categories[i]),
            ),
          );
        }),
      ),
    );
  }

  bool _cocok(ArticleModel a, String query) {
    final kategoriCocok =
        _selectedCategory == 'Semua' || a.tag == _selectedCategory;
    if (!kategoriCocok) return false;
    if (query.isEmpty) return true;
    return a.title.toLowerCase().contains(query) ||
        a.description.toLowerCase().contains(query) ||
        a.source.toLowerCase().contains(query) ||
        a.tag.toLowerCase().contains(query);
  }

  Widget _buildFeed() {
    return FutureBuilder<List<ArticleModel>>(
      future: _futureArtikel,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(40),
              child: CircularProgressIndicator(color: AppColors.brand),
            ),
          );
        }

        final artikel = snapshot.data;
        if (artikel == null) {
          return _pesanKosong(
            'Gagal memuat artikel.',
            aksi: TextButton(
              onPressed: _muatUlang,
              child: const Text('Coba lagi'),
            ),
          );
        }

        final query = _searchQuery.trim().toLowerCase();
        // Semua artikel yang dipublikasikan backend Dishub ditampilkan,
        // bukan hanya artikel bertag Perbaikan.
        final hasil = artikel.where((a) => _cocok(a, query)).toList();

        if (hasil.isEmpty) {
          return _pesanKosong(
            query.isNotEmpty
                ? 'Tidak ada artikel dengan kata kunci "$_searchQuery".'
                : _selectedCategory != 'Semua'
                ? 'Belum ada artikel untuk kategori $_selectedCategory.'
                : 'Belum ada artikel yang dipublikasikan Dishub.',
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionHeader(
              icon: Icons.verified_outlined,
              title: 'Artikel Dishub',
              subtitle: 'Artikel yang dipublikasikan Dishub Indramayu',
              jumlah: hasil.length,
            ),
            const SizedBox(height: 10),
            for (final a in hasil) _buildArticleCard(a),
          ],
        );
      },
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
