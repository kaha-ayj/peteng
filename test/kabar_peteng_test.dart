import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:peteng/services/berita_api.dart';
import 'package:peteng/widgets/artikel_detail_sheet.dart';
import 'package:peteng/widgets/kabar_peteng_section.dart';
import 'package:shared_preferences/shared_preferences.dart';

ArtikelDishub _artikel(
  String judul,
  DateTime? waktu, {
  String? gambar,
  String isi = 'Ringkasan artikel untuk pengujian.',
}) {
  return ArtikelDishub(
    judul: judul,
    isi: isi,
    link: '',
    sumber: 'Dishub Indramayu',
    kategori: 'PJU',
    waktu: waktu,
    gambar: gambar,
  );
}

ArticleModel _model(
  String judul,
  DateTime? waktu, {
  String? gambar,
  String isi = 'Ringkasan artikel untuk pengujian.',
}) {
  return articleModelDariDishub(
    _artikel(judul, waktu, gambar: gambar, isi: isi),
  );
}

void _ukuranMobile(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _bungkus(Widget child) {
  return MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: Padding(padding: const EdgeInsets.all(20), child: child),
      ),
    ),
  );
}

/// Memajukan frame bertahap agar ticker gerak kontinu ikut berdetak.
Future<void> _jalankan(
  WidgetTester tester,
  Duration total, {
  Duration langkah = const Duration(milliseconds: 16),
}) async {
  var sisa = total;
  while (sisa > Duration.zero) {
    final d = sisa < langkah ? sisa : langkah;
    await tester.pump(d);
    sisa -= d;
  }
}

Future<void> _tungguMuat(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await _jalankan(tester, const Duration(milliseconds: 100));
}

ScrollController _pengendaliCarousel(WidgetTester tester) {
  return tester
      .widget<ListView>(
        find.byWidgetPredicate(
          (w) => w is ListView && w.scrollDirection == Axis.horizontal,
        ),
      )
      .controller!;
}

void main() {
  test('urutkanArtikelTerbaru mengurutkan tanggal terbaru', () {
    final daftar = [
      _artikel('Terlama', DateTime(2026, 11, 1)),
      _artikel('Tanpa tanggal', null),
      _artikel('Terbaru', DateTime(2026, 12, 7)),
      _artikel('Kedua', DateTime(2026, 12, 5)),
      _artikel('Ketiga', DateTime(2026, 12, 3)),
      _artikel('Keempat', DateTime(2026, 12, 2)),
    ];

    final hasil = urutkanArtikelTerbaru(daftar);

    expect(hasil, hasLength(4));
    expect(hasil.map((a) => a.judul).toList(), [
      'Terbaru',
      'Kedua',
      'Ketiga',
      'Keempat',
    ]);
  });

  test('urutkanArtikelModelTerbaru mengambil 3 artikel terbaru', () {
    final daftar = [
      _model('Terlama', DateTime(2026, 11, 1)),
      _model('Tanpa tanggal', null),
      _model('Terbaru', DateTime(2026, 12, 7)),
      _model('Kedua', DateTime(2026, 12, 5)),
      _model('Ketiga', DateTime(2026, 12, 3)),
      _model('Keempat', DateTime(2026, 12, 2)),
    ];

    final hasil = urutkanArtikelModelTerbaru(daftar);

    expect(hasil, hasLength(3));
    expect(hasil.map((a) => a.title).toList(), ['Terbaru', 'Kedua', 'Ketiga']);
  });

  test('articleModelDariDishub memetakan data artikel dengan benar', () {
    final waktu = DateTime(2026, 12, 7, 10);
    final model = articleModelDariDishub(
      _artikel(
        'Perbaikan PJU Lohbener',
        waktu,
        gambar: 'https://contoh.test/foto.jpg',
        isi: 'Lampu jalan sudah dipasang.',
      ),
    );

    expect(model.title, 'Perbaikan PJU Lohbener');
    expect(model.description, 'Lampu jalan sudah dipasang.');
    expect(model.tag, 'PJU');
    expect(model.source, 'Dishub Indramayu');
    expect(model.gambar, 'https://contoh.test/foto.jpg');
    expect(model.waktu, waktu);
    expect(formatTanggalArtikel(waktu), '7 Des 2026');
    expect(
      ringkasTeksArtikel('Baris satu\n\n  baris dua'),
      'Baris satu baris dua',
    );
  });

  test('articleModelDariDishub memakai perbaikan dan kategori asli', () {
    ArtikelDishub artikel({
      required String kategori,
      bool perbaikan = false,
      String isi = 'Isi artikel dari backend.',
    }) {
      return ArtikelDishub(
        judul: 'Judul Artikel',
        isi: isi,
        link: '',
        sumber: 'Dishub Indramayu',
        kategori: kategori,
        waktu: DateTime(2026, 12, 7),
        perbaikan: perbaikan,
      );
    }

    // Artikel hasil publikasi perbaikan selalu bertag Perbaikan.
    expect(
      articleModelDariDishub(artikel(kategori: 'PJU', perbaikan: true)).tag,
      'Perbaikan',
    );

    // Artikel biasa memakai kategori asli dari backend.
    expect(
      articleModelDariDishub(artikel(kategori: 'KRIMINALITAS')).tag,
      'KRIMINALITAS',
    );

    // Kategori kosong memakai label umum Artikel.
    expect(articleModelDariDishub(artikel(kategori: '')).tag, 'Artikel');

    // Isi artikel tidak dikarang saat backend tidak mengirim isi.
    expect(
      articleModelDariDishub(artikel(kategori: '', isi: '')).description,
      '',
    );
  });

  test('ArtikelApi.ambilKetat membedakan sukses kosong dan gagal', () async {
    SharedPreferences.setMockInitialValues({});

    final sukses = MockClient((request) async {
      if (request.url.path.endsWith('/artikel')) {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'judul': 'Artikel Baru',
                'isi': 'Isi artikel',
                'tanggal_terbit': '2026-12-07T04:20:17Z',
              },
            ],
          }),
          200,
        );
      }
      return http.Response('[]', 404);
    });
    final hasil = await ArtikelApi.ambilKetat(client: sukses);
    expect(hasil, hasLength(1));
    expect(hasil.first.judul, 'Artikel Baru');

    final kosong = MockClient((request) async {
      return http.Response(jsonEncode({'data': []}), 200);
    });
    expect(await ArtikelApi.ambilKetat(client: kosong), isEmpty);

    final gagal = MockClient((request) async {
      return http.Response('error', 500);
    });
    await expectLater(ArtikelApi.ambilKetat(client: gagal), throwsException);
  });

  test(
    'BeritaApi.ambilBeritaIndramayuKetat mem-parse RSS dan melempar jika gagal',
    () async {
      const rss = '''
    <rss><channel><item>
      <title>Judul Berita - Media</title>
      <link>https://contoh.test/berita</link>
      <pubDate>Sat, 28 Nov 2026 08:00:00 GMT</pubDate>
      <source url="https://media.test">Media</source>
    </item></channel></rss>
    ''';

      final sukses = MockClient((request) async {
        return http.Response(rss, 200);
      });
      final hasil = await BeritaApi.ambilBeritaIndramayuKetat(client: sukses);
      expect(hasil, hasLength(1));
      expect(hasil.first.judul, 'Judul Berita');
      expect(hasil.first.sumber, 'Media');
      expect(hasil.first.waktu, DateTime.utc(2026, 11, 28, 8));

      final gagal = MockClient((request) async {
        return http.Response('error', 500);
      });
      await expectLater(
        BeritaApi.ambilBeritaIndramayuKetat(client: gagal),
        throwsException,
      );
      expect(await BeritaApi.ambilBeritaIndramayu(client: gagal), isEmpty);
    },
  );

  testWidgets('Kabar PETENG menampilkan artikel terbaru dan membuka detail', (
    tester,
  ) async {
    _ukuranMobile(tester);

    final data = [
      _model('Artikel Terlama', DateTime(2026, 11, 1)),
      _model('Artikel Ketiga', DateTime(2026, 12, 3)),
      _model('Artikel Kedua', DateTime(2026, 12, 5)),
      _model(
        'Artikel Terbaru',
        DateTime(2026, 12, 7),
        gambar:
            'data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw==',
      ),
    ];

    await tester.pumpWidget(
      _bungkus(KabarPetengSection(ambilArtikel: () async => data)),
    );
    await _tungguMuat(tester);

    expect(find.text('Kabar PETENG'), findsOneWidget);
    expect(find.text('Lihat Lengkap'), findsOneWidget);
    expect(find.text('Artikel Terbaru'), findsOneWidget);
    expect(find.text('7 Des 2026'), findsOneWidget);
    // Artikel terlama (urutan ke-4) tidak ikut ditampilkan.
    expect(find.text('Artikel Terlama'), findsNothing);
    // Carousel tidak bisa digeser manual; hanya bergerak otomatis.
    final listView = tester.widget<ListView>(
      find.byWidgetPredicate(
        (w) => w is ListView && w.scrollDirection == Axis.horizontal,
      ),
    );
    expect(listView.physics, isA<NeverScrollableScrollPhysics>());

    await tester.tap(find.text('Artikel Terbaru'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Dishub Indramayu •'), findsOneWidget);

    Navigator.of(
      tester.element(find.textContaining('Dishub Indramayu •')),
    ).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Pastikan ticker berhenti saat widget di-dispose.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Kabar PETENG bergerak kontinu halus dan update saat ada artikel baru',
    (tester) async {
      _ukuranMobile(tester);

      final data = [
        _model('Artikel A', DateTime(2026, 12, 7)),
        _model('Artikel B', DateTime(2026, 12, 5)),
        _model('Artikel C', DateTime(2026, 12, 3)),
      ];

      await tester.pumpWidget(
        _bungkus(
          KabarPetengSection(
            ambilArtikel: () async => List<ArticleModel>.of(data),
            intervalRefresh: const Duration(milliseconds: 300),
          ),
        ),
      );
      await _tungguMuat(tester);

      final controller = _pengendaliCarousel(tester);
      final awal = controller.offset;

      // Dalam 1 detik card bergeser pelan (kecil-kecil), bukan lompat card.
      await _jalankan(tester, const Duration(seconds: 1));
      final bergeser = controller.offset - awal;
      expect(bergeser, greaterThan(15));
      expect(bergeser, lessThan(60));

      // Artikel baru masuk saat refresh berkala.
      data.add(_model('Artikel Baru', DateTime(2026, 12, 10)));
      await _jalankan(tester, const Duration(milliseconds: 400));
      await _jalankan(tester, const Duration(milliseconds: 100));

      expect(find.text('Artikel Baru'), findsOneWidget);
      expect(find.text('Artikel C'), findsNothing);
      // Tampilan mulai lagi dari artikel terbaru di urutan pertama.
      expect(controller.offset, lessThan(20));

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Kabar PETENG berhenti saat artikel ditahan lalu lanjut lagi', (
    tester,
  ) async {
    _ukuranMobile(tester);

    final data = [
      _model('Artikel A', DateTime(2026, 12, 7)),
      _model('Artikel B', DateTime(2026, 12, 5)),
      _model('Artikel C', DateTime(2026, 12, 3)),
    ];

    await tester.pumpWidget(
      _bungkus(KabarPetengSection(ambilArtikel: () async => data)),
    );
    await _tungguMuat(tester);
    await _jalankan(tester, const Duration(milliseconds: 500));

    final controller = _pengendaliCarousel(tester);
    expect(controller.offset, greaterThan(0));

    // Tahan card: gerakan berhenti di posisi saat itu.
    final gestur = await tester.startGesture(
      tester.getCenter(find.byType(ListView)),
    );
    await tester.pump();
    final saatDitahan = controller.offset;

    await _jalankan(tester, const Duration(seconds: 1));
    expect(controller.offset, closeTo(saatDitahan, 0.001));

    // Lepas tahanan: gerakan lanjut pelan dari posisi tersebut.
    await gestur.cancel();
    await tester.pump();
    final setelahLepas = controller.offset;
    expect(setelahLepas, closeTo(saatDitahan, 0.001));

    await _jalankan(tester, const Duration(milliseconds: 500));
    expect(controller.offset, greaterThan(setelahLepas + 5));

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Kabar PETENG loop mulus tanpa lompatan saat mencapai ujung', (
    tester,
  ) async {
    _ukuranMobile(tester);

    final data = [
      _model('Artikel A', DateTime(2026, 12, 7)),
      _model('Artikel B', DateTime(2026, 12, 5)),
      _model('Artikel C', DateTime(2026, 12, 3)),
    ];

    await tester.pumpWidget(
      _bungkus(KabarPetengSection(ambilArtikel: () async => data)),
    );
    await _tungguMuat(tester);

    final controller = _pengendaliCarousel(tester);
    var sebelumnya = controller.offset;
    var pernahMelingkar = false;

    // Satu siklus = 3 x (0.82 * 350 + 12) = 897 px; pada 30 px/dtk
    // butuh ±30 detik. Cek tidak ada lompatan besar antar-frame.
    for (var i = 0; i < 170; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      final sekarang = controller.offset;
      final selisih = sekarang - sebelumnya;
      if (selisih < -100) {
        // Reset satu siklus penuh: mundur ke awal secara tak terlihat.
        expect(sebelumnya, greaterThan(800));
        expect(sekarang, lessThan(100));
        pernahMelingkar = true;
      } else {
        expect(selisih, greaterThan(0));
        expect(selisih, lessThan(10));
      }
      sebelumnya = sekarang;
    }

    expect(pernahMelingkar, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Kabar PETENG menangani keadaan gagal lalu kosong', (
    tester,
  ) async {
    _ukuranMobile(tester);

    var gagal = true;
    await tester.pumpWidget(
      _bungkus(
        KabarPetengSection(
          ambilArtikel: () async {
            if (gagal) throw Exception('offline');
            return const <ArticleModel>[];
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Gagal memuat Kabar PETENG'), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);

    gagal = false;
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();

    expect(find.text('Belum ada kabar terbaru.'), findsOneWidget);
    expect(find.text('Lihat Lengkap'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });
}
