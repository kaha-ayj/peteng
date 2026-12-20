import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../pages/api_config.dart';
import '../pages/laporan_api.dart' show kLaporanPath, LaporanApi;

/// Satu berita wilayah Indramayu hasil tarikan dari web (Google News RSS).
class BeritaItem {
  BeritaItem({
    required this.judul,
    required this.sumber,
    required this.url,
    required this.waktu,
    required this.kategori,
  });

  final String judul;
  final String sumber;
  final String url;
  final DateTime? waktu;
  final String kategori;
}

/// Satu laporan warga (dari server kalau tersedia, atau simpanan lokal).
class LaporanWargaItem {
  LaporanWargaItem({
    required this.id,
    required this.kategori,
    required this.deskripsi,
    required this.lokasi,
    required this.tingkat,
    required this.waktu,
    this.status = 'diajukan',
    this.statusPenanganan = '',
    this.alasanPenolakan,
    this.catatanAi,
    this.fotoBase64,
    this.latitude,
    this.longitude,
    this.catatanPenanganan = '',
    this.kondisiPenerangan = '',
    this.fotoBukti,
    this.idArtikel = '',
    this.sudahDipublikasikan = false,
  });

  final String id;
  final String kategori;
  final String deskripsi;
  final String lokasi;
  final int tingkat;
  final DateTime waktu;
  final String status;
  final String statusPenanganan;
  final String? alasanPenolakan;
  final String? catatanAi;
  final String? fotoBase64;
  final double? latitude;
  final double? longitude;
  final String catatanPenanganan;
  final String kondisiPenerangan;
  final String? fotoBukti;
  final String idArtikel;
  final bool sudahDipublikasikan;

  bool get isDitolak => status.toLowerCase() == 'ditolak';

  bool get isGagalValidasi => status.toLowerCase() == 'gagal_validasi';

  /// Laporan yang gagal di tahap validasi AI, baik ditolak maupun gangguan
  /// teknis. Keduanya bisa diperbaiki dengan mengirim laporan baru.
  bool get isGagalValidasiAi => isDitolak || isGagalValidasi;

  bool get isDiterima =>
      status.toLowerCase() == 'diterima' ||
      status.toLowerCase() == 'diproses' ||
      status.toLowerCase() == 'selesai';

  bool get isMenunggu =>
      status.toLowerCase() == 'diajukan' ||
      status.toLowerCase() == 'diproses_ai';

  bool get selesaiDitangani =>
      statusPenanganan.toLowerCase() == 'selesai_ditangani' ||
      status.toLowerCase() == 'selesai';

  String get labelStatus {
    switch (statusPenanganan.toLowerCase()) {
      case 'dalam_penanganan':
        return 'Dalam Penanganan';
      case 'menunggu_verifikasi':
        return 'Menunggu Validasi Bukti';
      case 'selesai_ditangani':
        return 'Selesai Ditangani';
      case 'perlu_penanganan':
        return 'Perlu Penanganan';
    }
    return switch (status.toLowerCase()) {
      'diterima' => 'Diterima AI',
      'ditolak' => 'Ditolak AI',
      'diproses_ai' => 'Validasi AI',
      'diproses' => 'Diproses Dishub',
      'selesai' => 'Selesai',
      'gagal_validasi' => 'Validasi Gagal',
      _ => 'Menunggu Validasi',
    };
  }

  LaporanWargaItem copyWith({
    String? status,
    String? statusPenanganan,
    String? alasanPenolakan,
    String? catatanAi,
    String? catatanPenanganan,
    String? kondisiPenerangan,
    String? fotoBukti,
    String? idArtikel,
    bool? sudahDipublikasikan,
  }) {
    return LaporanWargaItem(
      id: id,
      kategori: kategori,
      deskripsi: deskripsi,
      lokasi: lokasi,
      tingkat: tingkat,
      waktu: waktu,
      status: status ?? this.status,
      statusPenanganan: statusPenanganan ?? this.statusPenanganan,
      alasanPenolakan: alasanPenolakan ?? this.alasanPenolakan,
      catatanAi: catatanAi ?? this.catatanAi,
      fotoBase64: fotoBase64,
      latitude: latitude,
      longitude: longitude,
      catatanPenanganan: catatanPenanganan ?? this.catatanPenanganan,
      kondisiPenerangan: kondisiPenerangan ?? this.kondisiPenerangan,
      fotoBukti: fotoBukti ?? this.fotoBukti,
      idArtikel: idArtikel ?? this.idArtikel,
      sudahDipublikasikan: sudahDipublikasikan ?? this.sudahDipublikasikan,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'kategori': kategori,
    'deskripsi': deskripsi,
    'lokasi': lokasi,
    'tingkat': tingkat,
    'waktu': waktu.toIso8601String(),
    'status': status,
    if (statusPenanganan.isNotEmpty) 'status_penanganan': statusPenanganan,
    if (alasanPenolakan != null) 'alasan_penolakan': alasanPenolakan,
    if (catatanAi != null) 'catatan_ai': catatanAi,
    if (fotoBase64 != null) 'foto_base64': fotoBase64,
    if (latitude != null) 'latitude': latitude,
    if (longitude != null) 'longitude': longitude,
    if (catatanPenanganan.isNotEmpty) 'catatan_penanganan': catatanPenanganan,
    if (kondisiPenerangan.isNotEmpty) 'kondisi_penerangan': kondisiPenerangan,
    if (fotoBukti != null && fotoBukti!.isNotEmpty) 'foto_bukti': fotoBukti,
    if (idArtikel.isNotEmpty) 'id_artikel': idArtikel,
    if (sudahDipublikasikan) 'sudah_dipublikasikan': true,
  };

  factory LaporanWargaItem.fromJson(Map<String, dynamic> json) {
    final waktuRaw =
        json['waktu'] ??
        json['created_at'] ??
        json['createdAt'] ??
        json['tanggal_laporan'] ??
        '';
    final lap = json['laporan'] is Map ? json['laporan'] as Map : json;
    final validasi = json['hasil_validasi_ai'] is Map
        ? json['hasil_validasi_ai'] as Map
        : (json['validasi_ai'] is Map ? json['validasi_ai'] as Map : null);
    final analisis = validasi?['analisis_ai'] is Map
        ? validasi!['analisis_ai'] as Map
        : (json['analisis_ai'] is Map ? json['analisis_ai'] as Map : null);

    final statusRaw = (lap['status'] ?? json['status'] ?? 'diajukan')
        .toString()
        .toLowerCase();
    final statusPenangananRaw =
        (lap['status_penanganan'] ?? json['status_penanganan'] ?? '')
            .toString()
            .toLowerCase();

    final alasan =
        (analisis?['alasan'] ??
                analisis?['catatan'] ??
                validasi?['alasan_penolakan'] ??
                json['alasan_penolakan'] ??
                json['alasan'] ??
                json['catatan'])
            ?.toString();

    final catatan =
        (analisis?['rekomendasi'] ??
                analisis?['ringkasan'] ??
                validasi?['catatan'] ??
                json['catatan_ai'])
            ?.toString();

    final idArtikel = (lap['id_artikel'] ?? json['id_artikel'] ?? '')
        .toString();
    final sudahRaw =
        lap['sudah_dipublikasikan'] ?? json['sudah_dipublikasikan'];
    final sudahDipublikasikan =
        sudahRaw == true ||
        sudahRaw?.toString().toLowerCase() == 'true' ||
        idArtikel.isNotEmpty;

    return LaporanWargaItem(
      id:
          (lap['id'] ??
                  lap['id_laporan'] ??
                  json['id'] ??
                  json['id_laporan'] ??
                  '')
              .toString(),
      kategori: (lap['kategori'] ?? json['kategori'] ?? 'Laporan Warga')
          .toString(),
      deskripsi:
          (lap['deskripsi'] ??
                  lap['keterangan'] ??
                  json['deskripsi'] ??
                  json['keterangan'] ??
                  '')
              .toString(),
      lokasi:
          (lap['lokasi'] ??
                  lap['keterangan_lokasi'] ??
                  json['lokasi'] ??
                  json['keterangan_lokasi'] ??
                  '')
              .toString(),
      tingkat:
          int.tryParse(
            '${lap['tingkat'] ?? lap['tingkat_kegelapan'] ?? json['tingkat'] ?? json['tingkat_kegelapan'] ?? 0}',
          ) ??
          0,
      waktu: DateTime.tryParse(waktuRaw.toString()) ?? DateTime.now(),
      status: statusRaw,
      statusPenanganan: statusPenangananRaw,
      alasanPenolakan: alasan,
      catatanAi: catatan,
      fotoBase64: (json['foto_base64'] ?? lap['foto'] ?? json['foto'])
          ?.toString(),
      latitude: double.tryParse('${lap['latitude'] ?? json['latitude'] ?? ''}'),
      longitude: double.tryParse(
        '${lap['longitude'] ?? json['longitude'] ?? ''}',
      ),
      catatanPenanganan:
          (lap['catatan_penanganan'] ?? json['catatan_penanganan'] ?? '')
              .toString(),
      kondisiPenerangan:
          (lap['kondisi_penerangan'] ?? json['kondisi_penerangan'] ?? '')
              .toString(),
      fotoBukti:
          (lap['foto_bukti_url'] ??
                  lap['foto_bukti'] ??
                  json['foto_bukti_url'] ??
                  json['foto_bukti'])
              ?.toString(),
      idArtikel: idArtikel,
      sudahDipublikasikan: sudahDipublikasikan,
    );
  }
}

/// Label waktu relatif sederhana dalam bahasa Indonesia.
String labelWaktu(DateTime? waktu) {
  if (waktu == null) return '';

  final selisih = DateTime.now().difference(waktu.toLocal());
  if (selisih.isNegative || selisih.inMinutes < 1) return 'Baru saja';
  if (selisih.inMinutes < 60) return '${selisih.inMinutes} menit lalu';
  if (selisih.inHours < 24) return '${selisih.inHours} jam lalu';
  if (selisih.inDays < 7) return '${selisih.inDays} hari lalu';

  const bulan = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  final lokal = waktu.toLocal();
  return '${lokal.day} ${bulan[lokal.month - 1]} ${lokal.year}';
}

/// Format tanggal publikasi absolut, misalnya `7 Des 2026`.
String formatTanggalArtikel(DateTime? waktu) {
  if (waktu == null) return '';
  const bulan = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  final lokal = waktu.toLocal();
  return '${lokal.day} ${bulan[lokal.month - 1]} ${lokal.year}';
}

/// Berita seputar Indramayu: kriminalitas jalanan (begal, curanmor, dsb.)
/// dan kondisi penerangan jalan. Diambil dari Google News RSS sehingga
/// sumbernya bisa dari Kompas.com, Detik, Tribun, dan media lain.
class BeritaApi {
  BeritaApi._();

  static const String _query =
      'Indramayu begal OR kejahatan OR kriminal OR curanmor OR '
      'penerangan jalan OR lampu jalan';

  static Future<List<BeritaItem>> ambilBeritaIndramayu({
    http.Client? client,
  }) async {
    try {
      return await _ambilBerita(client: client);
    } on Exception {
      return const [];
    }
  }

  /// Seperti [ambilBeritaIndramayu], tetapi melempar exception bila server
  /// tidak bisa dihubungi atau merespons dengan status gagal.
  static Future<List<BeritaItem>> ambilBeritaIndramayuKetat({
    http.Client? client,
  }) {
    return _ambilBerita(client: client);
  }

  static Future<List<BeritaItem>> _ambilBerita({http.Client? client}) async {
    final uri = Uri.https('news.google.com', '/rss/search', {
      'q': _query,
      'hl': 'id',
      'gl': 'ID',
      'ceid': 'ID:id',
    });

    final pemilik = client == null;
    final c = client ?? http.Client();

    try {
      final res = await c
          .get(
            uri,
            headers: {
              'Accept': 'application/rss+xml, application/xml, text/xml',
              'User-Agent': 'PETENG-App/1.0 (+Indramayu)',
            },
          )
          .timeout(const Duration(seconds: 15));

      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('Gagal memuat berita (${res.statusCode})');
      }

      final xml = res.body;
      final items = RegExp(r'<item>(.*?)</item>', dotAll: true).allMatches(xml);

      final hasil = <BeritaItem>[];
      for (final m in items) {
        final blok = m.group(1) ?? '';
        final judul = _tag(blok, 'title');
        if (judul.isEmpty) continue;

        final sumberTag = RegExp(
          r'<source[^>]*>(.*?)</source>',
          dotAll: true,
        ).firstMatch(blok);
        var sumber = sumberTag == null ? '' : _bersih(sumberTag.group(1) ?? '');

        var judulBersih = judul;
        if (sumber.isNotEmpty && judulBersih.endsWith(' - $sumber')) {
          judulBersih = judulBersih.substring(
            0,
            judulBersih.length - sumber.length - 3,
          );
        } else if (sumber.isEmpty && judulBersih.contains(' - ')) {
          final pisah = judulBersih.lastIndexOf(' - ');
          sumber = judulBersih.substring(pisah + 3).trim();
          judulBersih = judulBersih.substring(0, pisah).trim();
        }

        final waktu = _parseTanggal(_tag(blok, 'pubDate'));

        hasil.add(
          BeritaItem(
            judul: judulBersih,
            sumber: sumber.isEmpty ? 'Google News' : sumber,
            url: _tag(blok, 'link'),
            waktu: waktu,
            kategori: _kategori(judulBersih),
          ),
        );
      }

      return hasil.take(18).toList();
    } finally {
      if (pemilik) c.close();
    }
  }

  static String _tag(String blok, String nama) {
    final m = RegExp(
      '<$nama[^>]*>(.*?)</$nama>',
      dotAll: true,
    ).firstMatch(blok);
    return m == null ? '' : _bersih(m.group(1) ?? '');
  }

  static String _bersih(String teks) {
    var s = teks.trim();
    if (s.startsWith('<![CDATA[')) {
      s = s.substring(9);
      if (s.endsWith(']]>')) s = s.substring(0, s.length - 3);
    }
    s = s
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&nbsp;', ' ')
        .replaceAllMapped(
          RegExp(r'&#(\d+);'),
          (m) => String.fromCharCode(int.tryParse(m.group(1) ?? '') ?? 32),
        )
        .replaceAllMapped(
          RegExp(r'&#x([0-9a-fA-F]+);'),
          (m) => String.fromCharCode(
            int.tryParse(m.group(1) ?? '', radix: 16) ?? 32,
          ),
        );
    return s.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Format tanggal RSS: `Sat, 22 Aug 2026 07:00:00 GMT` (RFC 822).
  /// `DateTime.parse` Dart tidak menerima format ini, jadi diurai manual.
  static DateTime? _parseTanggal(String raw) {
    final teks = raw.trim();
    if (teks.isEmpty) return null;

    final iso = DateTime.tryParse(teks);
    if (iso != null) return iso;

    final m = RegExp(
      r'(\d{1,2})\s+([A-Za-z]{3,})\s+(\d{4})\s+(\d{2}):(\d{2})(?::(\d{2}))?'
      r'\s*(GMT|UTC|([+-])(\d{2})(\d{2}))?',
    ).firstMatch(teks);
    if (m == null) return null;

    const bulan = {
      'jan': 1,
      'feb': 2,
      'mar': 3,
      'apr': 4,
      'may': 5,
      'mei': 5,
      'jun': 6,
      'jul': 7,
      'aug': 8,
      'agu': 8,
      'ags': 8,
      'sep': 9,
      'oct': 10,
      'okt': 10,
      'nov': 11,
      'dec': 12,
      'des': 12,
    };

    final hari = int.tryParse(m.group(1) ?? '');
    final bulanKe = bulan[(m.group(2) ?? '').toLowerCase()];
    final tahun = int.tryParse(m.group(3) ?? '');
    final jam = int.tryParse(m.group(4) ?? '');
    final menit = int.tryParse(m.group(5) ?? '');
    final detik = int.tryParse(m.group(6) ?? '0');
    if (hari == null ||
        bulanKe == null ||
        tahun == null ||
        jam == null ||
        menit == null) {
      return null;
    }

    var waktu = DateTime.utc(tahun, bulanKe, hari, jam, menit, detik ?? 0);

    final tanda = m.group(8);
    if (tanda != null) {
      final offsetJam = int.tryParse(m.group(9) ?? '0') ?? 0;
      final offsetMenit = int.tryParse(m.group(10) ?? '0') ?? 0;
      final offset = Duration(hours: offsetJam, minutes: offsetMenit);
      waktu = tanda == '-' ? waktu.add(offset) : waktu.subtract(offset);
    }

    return waktu;
  }

  static String _kategori(String judul) {
    final t = judul.toLowerCase();
    const kriminal = [
      'begal',
      'curanmor',
      'curat',
      'curas',
      'perampok',
      'rampok',
      'pencuri',
      'maling',
      'jambret',
      'kejahatan',
      'kriminal',
      'pembunuhan',
      'tawuran',
      'geng motor',
      'narkoba',
      'santet',
      'hipnotis',
      'preman',
    ];
    const penerangan = [
      'penerangan',
      'pju',
      'lampu jalan',
      'lampu',
      'gelap',
      'peteng',
      'listrik',
    ];
    const keselamatan = [
      'kecelakaan',
      'tabrak',
      'lakalantas',
      'laka',
      'terserempet',
      'keselamatan',
      'bahaya',
      'rawan',
    ];

    if (kriminal.any(t.contains)) return 'Kriminalitas';
    if (penerangan.any(t.contains)) return 'Penerangan';
    if (keselamatan.any(t.contains)) return 'Keselamatan';
    return 'Indramayu';
  }

  /// Dipakai juga oleh [ArtikelApi] untuk tanggal bergaya RSS.
  static DateTime? parseTanggal(String raw) => _parseTanggal(raw);
}

/// Artikel yang dibuat lewat web Dishub: bisa berupa tautan berita dari media
/// lain, atau artikel hasil laporan perbaikan warga yang sudah diproses.
class ArtikelDishub {
  ArtikelDishub({
    required this.judul,
    required this.isi,
    required this.link,
    required this.sumber,
    required this.kategori,
    required this.waktu,
    this.gambar,
    this.gambarSebelum,
    this.idLaporan = '',
    this.perbaikan = false,
  });

  final String judul;
  final String isi;
  final String link;
  final String sumber;
  final String kategori;
  final DateTime? waktu;
  final String? gambar;
  final String? gambarSebelum;
  final String idLaporan;
  final bool perbaikan;
}

/// Mengurutkan artikel dari tanggal publikasi terbaru lalu mengambil [batas]
/// artikel teratas. Artikel tanpa tanggal diletakkan paling akhir.
List<ArtikelDishub> urutkanArtikelTerbaru(
  Iterable<ArtikelDishub> artikel, {
  int batas = 4,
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

/// Mengambil artikel dari backend PETENG (dibuat lewat dashboard Dishub).
///
/// Endpoint default: `GET {API_BASE_URL}/artikel`. Kalau backend memakai path
/// lain, ubah [kArtikelPaths] di bawah.
class ArtikelApi {
  ArtikelApi._();

  /// Dicoba berurutan sampai ada yang mengembalikan data.
  static const List<String> kArtikelPaths = [
    '/artikel',
    '/berita',
    '/warga/artikel',
  ];

  static Future<List<ArtikelDishub>> ambil({http.Client? client}) async {
    final token = await bacaToken();
    final pemilik = client == null;
    final c = client ?? http.Client();

    try {
      for (final path in kArtikelPaths) {
        try {
          final hasil = await _cobaDetail(
            c,
            Uri.parse('$kApiBaseUrl$path'),
            token: token,
          );
          if (hasil.items.isNotEmpty) return hasil.items;
        } on Exception {
          // Server tidak terjangkau / timeout: hentikan percobaan path lain
          // supaya halaman tidak menunggu lama.
          break;
        }
      }
      return const [];
    } finally {
      if (pemilik) c.close();
    }
  }

  /// Seperti [ambil], tetapi melempar exception jika seluruh endpoint gagal
  /// (jaringan, timeout, status non-2xx, atau respons bukan JSON). Daftar
  /// kosong hanya dikembalikan bila server merespons sukses tanpa artikel.
  static Future<List<ArtikelDishub>> ambilKetat({http.Client? client}) async {
    final token = await bacaToken();
    final pemilik = client == null;
    final c = client ?? http.Client();
    var adaResponsSukses = false;

    try {
      for (final path in kArtikelPaths) {
        try {
          final hasil = await _cobaDetail(
            c,
            Uri.parse('$kApiBaseUrl$path'),
            token: token,
          );
          if (hasil.items.isNotEmpty) return hasil.items;
          if (hasil.sukses) adaResponsSukses = true;
        } on Exception {
          // Server tidak terjangkau / timeout: hentikan percobaan path lain.
          break;
        }
      }
      if (adaResponsSukses) return const [];
      throw Exception('Gagal memuat artikel');
    } finally {
      if (pemilik) c.close();
    }
  }

  static Future<({bool sukses, List<ArtikelDishub> items})> _cobaDetail(
    http.Client c,
    Uri uri, {
    String? token,
  }) async {
    final res = await c
        .get(
          uri,
          headers: {
            'Accept': 'application/json',
            if (token != null && token.isNotEmpty)
              'Authorization': 'Bearer $token',
          },
        )
        .timeout(const Duration(seconds: 8));

    if (res.statusCode < 200 || res.statusCode >= 300) {
      return (sukses: false, items: const <ArtikelDishub>[]);
    }
    if (res.body.trim().isEmpty) {
      return (sukses: true, items: const <ArtikelDishub>[]);
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(res.body);
    } on FormatException {
      // Bukan JSON (mis. halaman HTML dashboard): anggap tidak ada data.
      return (sukses: false, items: const <ArtikelDishub>[]);
    }

    final raw = decoded is List
        ? decoded
        : decoded is Map
        ? (decoded['data'] ??
              decoded['artikel'] ??
              decoded['berita'] ??
              decoded['items'])
        : null;
    if (raw is! List) {
      return (sukses: false, items: const <ArtikelDishub>[]);
    }

    final hasil = <ArtikelDishub>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final artikel = _dariJson(Map<String, dynamic>.from(item));
      if (artikel != null) hasil.add(artikel);
    }
    return (sukses: true, items: hasil);
  }

  static ArtikelDishub? _dariJson(Map<String, dynamic> m) {
    final judul = _ambil(m, ['judul', 'title', 'nama', 'nama_artikel']);
    final isi = _ambil(m, [
      'isi',
      'konten',
      'content',
      'deskripsi',
      'description',
      'ringkasan',
      'body',
    ]);
    if (judul.isEmpty && isi.isEmpty) return null;

    final link = _lengkapkanLink(
      _ambil(m, [
        'link',
        'url',
        'tautan',
        'link_artikel',
        'sumber_url',
        'source_url',
      ]),
    );
    final sumber = _ambil(m, [
      'sumber',
      'source',
      'penulis',
      'author',
      'media',
      'penerbit',
    ]);
    final kategori = _ambil(m, [
      'kategori',
      'category',
      'jenis',
      'tag',
      'tipe',
    ]);
    final gambar = _ambil(m, [
      'gambar',
      'image',
      'foto',
      'thumbnail',
      'cover',
      'gambar_url',
    ]);
    final gambarSebelum = _ambil(m, [
      'gambar_sebelum',
      'foto_sebelum',
      'before',
      'sebelum',
    ]);
    final idLaporan = _ambil(m, ['id_laporan', 'idlaporan']);
    final waktuRaw = _ambil(m, [
      'created_at',
      'createdAt',
      'tanggal_terbit',
      'tanggal',
      'waktu',
      'published_at',
      'updated_at',
      'tgl',
    ]);

    final teksKategori = '$kategori $judul'.toLowerCase();
    final perbaikan =
        idLaporan.isNotEmpty ||
        teksKategori.contains('perbaikan') ||
        teksKategori.contains('laporan warga') ||
        m['perbaikan'] == true ||
        m['is_perbaikan'] == true;

    return ArtikelDishub(
      judul: judul.isEmpty ? _potong(isi, 90) : judul,
      isi: isi,
      link: link,
      sumber: sumber,
      kategori: kategori,
      waktu: BeritaApi.parseTanggal(waktuRaw),
      gambar: gambar.isEmpty ? null : _lengkapkanLink(gambar),
      gambarSebelum: gambarSebelum.isEmpty
          ? null
          : _lengkapkanLink(gambarSebelum),
      idLaporan: idLaporan,
      perbaikan: perbaikan,
    );
  }

  static String _ambil(Map<String, dynamic> m, List<String> kunci) {
    for (final k in kunci) {
      final v = m[k];
      if (v == null) continue;
      final teks = v.toString().trim();
      if (teks.isNotEmpty && teks.toLowerCase() != 'null') return teks;
    }
    return '';
  }

  static String _lengkapkanLink(String link) {
    if (link.isEmpty) return '';
    final uri = Uri.tryParse(link);
    if (uri != null && uri.hasScheme) return link;

    final base = Uri.parse(kApiBaseUrl);
    if (link.startsWith('/')) {
      return '${base.scheme}://${base.authority}$link';
    }
    return '${base.origin}/$link';
  }

  static String _potong(String teks, int maks) {
    if (teks.length <= maks) return teks;
    return '${teks.substring(0, maks - 3)}...';
  }
}

/// Menyimpan laporan warga yang dikirim dari perangkat ini, lalu
/// menampilkannya lagi di halaman Artikel. Kalau backend menyediakan
/// endpoint daftar laporan, data server dipakai lebih dulu.
class LaporanWargaStore {
  LaporanWargaStore._();

  static const String _prefKey = 'laporan_warga_lokal';
  static const int _maks = 30;

  static Future<void> simpan({
    required String id,
    required String kategori,
    required String deskripsi,
    required String lokasi,
    required int tingkat,
    String status = 'diajukan',
    String? alasanPenolakan,
    String? catatanAi,
    String? fotoBase64,
    double? latitude,
    double? longitude,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final daftar = prefs.getStringList(_prefKey) ?? <String>[];
      final item = LaporanWargaItem(
        id: id.isNotEmpty ? id : 'LPR-${DateTime.now().millisecondsSinceEpoch}',
        kategori: kategori,
        deskripsi: deskripsi,
        lokasi: lokasi,
        tingkat: tingkat,
        waktu: DateTime.now(),
        status: status,
        alasanPenolakan: alasanPenolakan,
        catatanAi: catatanAi,
        fotoBase64: fotoBase64,
        latitude: latitude,
        longitude: longitude,
      );

      final idx = daftar.indexWhere((raw) {
        try {
          final m = jsonDecode(raw);
          return m is Map && m['id']?.toString() == item.id;
        } catch (_) {
          return false;
        }
      });

      if (idx >= 0) {
        daftar[idx] = jsonEncode(item.toJson());
      } else {
        daftar.insert(0, jsonEncode(item.toJson()));
      }

      if (daftar.length > _maks) {
        daftar.removeRange(_maks, daftar.length);
      }
      await prefs.setStringList(_prefKey, daftar);
    } on Exception {
      // Riwayat lokal hanya pelengkap; kegagalan menyimpan tidak fatal.
    }
  }

  static Future<void> perbaruiStatus({
    required String id,
    required String status,
    String? statusPenanganan,
    String? alasan,
    String? catatan,
    String? catatanPenanganan,
    String? kondisiPenerangan,
    String? fotoBukti,
    String? idArtikel,
    bool? sudahDipublikasikan,
  }) async {
    if (id.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final daftar = prefs.getStringList(_prefKey) ?? <String>[];
      var diubah = false;

      for (var i = 0; i < daftar.length; i++) {
        try {
          final m = jsonDecode(daftar[i]);
          if (m is Map &&
              (m['id']?.toString() == id ||
                  m['id_laporan']?.toString() == id)) {
            m['status'] = status;
            if (statusPenanganan != null && statusPenanganan.isNotEmpty) {
              m['status_penanganan'] = statusPenanganan;
            }
            if (alasan != null && alasan.isNotEmpty) {
              m['alasan_penolakan'] = alasan;
            }
            if (catatan != null && catatan.isNotEmpty) {
              m['catatan_ai'] = catatan;
            }
            if (catatanPenanganan != null && catatanPenanganan.isNotEmpty) {
              m['catatan_penanganan'] = catatanPenanganan;
            }
            if (kondisiPenerangan != null && kondisiPenerangan.isNotEmpty) {
              m['kondisi_penerangan'] = kondisiPenerangan;
            }
            if (fotoBukti != null && fotoBukti.isNotEmpty) {
              m['foto_bukti'] = fotoBukti;
            }
            if (idArtikel != null && idArtikel.isNotEmpty) {
              m['id_artikel'] = idArtikel;
            }
            if (sudahDipublikasikan != null) {
              m['sudah_dipublikasikan'] = sudahDipublikasikan;
            }
            daftar[i] = jsonEncode(m);
            diubah = true;
            break;
          }
        } catch (_) {}
      }

      if (diubah) {
        await prefs.setStringList(_prefKey, daftar);
      }
    } catch (_) {}
  }

  static Future<List<LaporanWargaItem>> bacaLokal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final daftar = prefs.getStringList(_prefKey) ?? <String>[];
      final hasil = <LaporanWargaItem>[];
      for (final raw in daftar) {
        try {
          final json = jsonDecode(raw);
          if (json is Map) {
            hasil.add(
              LaporanWargaItem.fromJson(Map<String, dynamic>.from(json)),
            );
          }
        } on FormatException {
          // Lewati entri rusak.
        }
      }
      return hasil;
    } on Exception {
      return const [];
    }
  }

  /// Menggabungkan laporan server + lokal. Bila [sinkronkanStatus] true,
  /// status SEMUA laporan dicek ulang ke API (bukan hanya yang menunggu)
  /// supaya status penanganan dan artikel terbit ikut terbarui.
  static Future<List<LaporanWargaItem>> ambil({
    bool sinkronkanStatus = false,
  }) async {
    final server = await _ambilServer();
    final lokal = await bacaLokal();

    final gabungan = <String, LaporanWargaItem>{};
    for (final item in lokal) {
      final kunci = item.id.isNotEmpty
          ? item.id
          : 'lokal-${item.waktu.microsecondsSinceEpoch}';
      gabungan[kunci] = item;
    }
    for (final item in server) {
      final kunci = item.id.isNotEmpty
          ? item.id
          : 'server-${item.waktu.microsecondsSinceEpoch}';
      gabungan[kunci] = item;
    }

    var hasil = gabungan.values.toList()
      ..sort((a, b) => b.waktu.compareTo(a.waktu));

    if (sinkronkanStatus && hasil.isNotEmpty) {
      final diperbarui = <LaporanWargaItem>[];
      for (final item in hasil) {
        if (item.id.isEmpty) {
          diperbarui.add(item);
          continue;
        }
        final s = await LaporanApi.ambilStatus(item.id);
        if (s == null) {
          diperbarui.add(item);
          continue;
        }
        diperbarui.add(
          item.copyWith(
            status: s.status,
            statusPenanganan: s.statusPenanganan,
            alasanPenolakan:
                s.analisisAi?['alasan']?.toString() ??
                s.analisisAi?['catatan']?.toString() ??
                s.hasilValidasi?['alasan_penolakan']?.toString(),
            catatanAi:
                s.analisisAi?['rekomendasi']?.toString() ??
                s.analisisAi?['ringkasan']?.toString(),
            catatanPenanganan: s.catatanPenanganan,
            kondisiPenerangan: s.kondisiPenerangan,
            fotoBukti: s.fotoBukti,
            idArtikel: s.idArtikel,
            sudahDipublikasikan: s.sudahDipublikasikan,
          ),
        );
      }
      hasil = diperbarui..sort((a, b) => b.waktu.compareTo(a.waktu));
      await _tulis(hasil);
    }

    return hasil;
  }

  static Future<void> _tulis(List<LaporanWargaItem> daftar) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _prefKey,
        daftar.take(_maks).map((e) => jsonEncode(e.toJson())).toList(),
      );
    } catch (_) {}
  }

  /// Hapus cache laporan di perangkat. Dipanggil saat logout supaya akun
  /// berikutnya tidak melihat laporan milik akun sebelumnya.
  static Future<void> hapusSemua() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefKey);
    } catch (_) {}
  }

  static Future<List<LaporanWargaItem>> _ambilServer() async {
    try {
      final token = await bacaToken();
      if (token == null || token.isEmpty) return const [];

      final candidatePaths = [
        kLaporanPath,
        '$kLaporanPath/riwayat',
        '$kLaporanPath/saya',
      ];

      for (final path in candidatePaths) {
        try {
          final res = await http
              .get(
                Uri.parse('$kApiBaseUrl$path'),
                headers: {
                  'Accept': 'application/json',
                  'Authorization': 'Bearer $token',
                },
              )
              .timeout(const Duration(seconds: 10));

          if (res.statusCode < 200 || res.statusCode >= 300) continue;

          final decoded = jsonDecode(res.body);
          final raw = decoded is List
              ? decoded
              : decoded is Map
              ? (decoded['data'] ?? decoded['laporan'])
              : null;
          if (raw is! List || raw.isEmpty) continue;

          return raw
              .whereType<Map>()
              .map(
                (m) => LaporanWargaItem.fromJson(Map<String, dynamic>.from(m)),
              )
              .toList();
        } catch (_) {
          continue;
        }
      }
      return const [];
    } on Exception {
      return const [];
    }
  }
}
