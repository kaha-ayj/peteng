import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:peteng/services/navigasi_helper.dart';
import 'package:peteng/services/route_api.dart';

LangkahNavigasi _langkah({
  required int urutan,
  required String jenis,
  required String modifier,
  required double jarak,
  required double durasi,
  required double mulai,
  String nama = '',
  int? keluar,
}) {
  return LangkahNavigasi(
    urutan: urutan,
    jenisManuver: jenis,
    modifier: modifier,
    namaJalan: nama,
    jarakMeter: jarak,
    durasiDetik: durasi,
    jarakMulaiMeter: mulai,
    nomorKeluar: keluar,
  );
}

void main() {
  final langkah = [
    _langkah(
      urutan: 1,
      jenis: 'depart',
      modifier: 'straight',
      jarak: 100,
      durasi: 20,
      mulai: 0,
    ),
    _langkah(
      urutan: 2,
      jenis: 'turn',
      modifier: 'right',
      jarak: 300,
      durasi: 60,
      mulai: 100,
      nama: 'Jalan Kedua',
    ),
    _langkah(
      urutan: 3,
      jenis: 'arrive',
      modifier: 'straight',
      jarak: 0,
      durasi: 0,
      mulai: 400,
    ),
  ];

  test('teksInstruksi menerjemahkan manuver ke bahasa Indonesia', () {
    expect(teksInstruksi(langkah[0]), 'Mulai perjalanan');
    expect(teksInstruksi(langkah[1]), 'Belok kanan ke Jalan Kedua');
    expect(teksInstruksi(langkah[2]), 'Sampai di tujuan');

    expect(
      teksInstruksi(
        _langkah(
          urutan: 1,
          jenis: 'roundabout',
          modifier: 'right',
          jarak: 50,
          durasi: 5,
          mulai: 0,
          keluar: 2,
        ),
      ),
      'Masuk bundaran, ambil jalan keluar ke-2',
    );
  });

  test('hitungStatusLangkah menentukan manuver berikutnya', () {
    final awal = hitungStatusLangkah(langkah, 0, 400);
    expect(awal.indeksSekarang, 0);
    expect(awal.indeksBerikutnya, 1);
    expect(awal.sudahSampai, isFalse);
    expect(awal.jarakKeManuverMeter, 100);

    final tengah = hitungStatusLangkah(langkah, 150, 400);
    expect(tengah.indeksSekarang, 1);
    expect(tengah.indeksBerikutnya, 2);
    expect(tengah.jarakKeManuverMeter, 250);

    final akhir = hitungStatusLangkah(langkah, 400, 400);
    expect(akhir.sudahSampai, isTrue);
    expect(akhir.indeksBerikutnya, 2);
  });

  test('hitungSisaDurasiDetik menghitung sisa waktu perjalanan', () {
    // Di tengah langkah pertama (50 dari 100 m, 20 detik).
    final sisa = hitungSisaDurasiDetik(langkah, 50, 80);
    expect(sisa, closeTo(10 + 60, 0.01));

    // Di tengah langkah kedua (150 dari 300 m, 60 detik).
    final sisaKedua = hitungSisaDurasiDetik(langkah, 250, 80);
    expect(sisaKedua, closeTo(30, 0.01));

    expect(hitungSisaDurasiDetik(langkah, 400, 80), 0);
  });

  test('RuteProgres memproyeksikan posisi ke polyline', () {
    // Dua titik berjarak sekitar 111 m ke arah timur laut.
    final rute = RuteProgres(
      titik: const [LatLng(0, 0), LatLng(0, 0.001)],
      totalJarakMeter: 111.2,
    );

    final awal = rute.hitung(const LatLng(0, 0));
    expect(awal.jarakDariAwalMeter, closeTo(0, 1));
    expect(awal.jarakKeRuteMeter, closeTo(0, 1));

    final tengah = rute.hitung(const LatLng(0, 0.0005));
    expect(tengah.jarakDariAwalMeter, closeTo(55.6, 1));
    expect(tengah.jarakKeRuteMeter, closeTo(0, 1));

    final luar = rute.hitung(const LatLng(0.0005, 0.0005));
    expect(luar.jarakDariAwalMeter, closeTo(55.6, 1));
    expect(luar.jarakKeRuteMeter, greaterThan(40));
  });

  test('format jarak dan durasi navigasi', () {
    expect(formatJarakNavigasi(150), '150 m');
    expect(formatJarakNavigasi(1250), '1.3 km');
    expect(formatDurasiNavigasi(30), '1 mnt');
    expect(formatDurasiNavigasi(3900), '1 j 5 mnt');
  });
}
