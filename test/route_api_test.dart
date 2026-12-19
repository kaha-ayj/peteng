import 'package:flutter_test/flutter_test.dart';
import 'package:peteng/services/route_api.dart';

void main() {
  test('RouteOption mem-parse segmen penerangan dengan koordinat tunggal', () {
    final route = RouteOption.fromJson({
      'nomor_rute': 1,
      'jarak_meter': 20,
      'durasi_detik': 5,
      'geometry': {
        'coordinates': [
          [108.440516, -6.463431],
          [108.440594, -6.463422],
        ],
      },
      'penerangan': {
        'skor_penerangan': 97,
        'status_data': 'simulasi',
        'status_penilaian': 'cakupan_data_memadai',
      },
      'direkomendasikan': true,
      'segmen_penerangan': [
        {
          'koordinat_awal': [108.440516, -6.463431],
          'koordinat_akhir': [108.440594, -6.463422],
          'panjang_meter': 9.1,
          'status': 'terang',
          'sumber_data': 'simulasi_pengujian',
        },
      ],
    });

    expect(route.segmenPenerangan, hasLength(1));
    expect(route.segmenPenerangan.first.status, 'terang');
    expect(
      route.segmenPenerangan.first.awal.latitude,
      closeTo(-6.463431, 1e-6),
    );
    expect(
      route.segmenPenerangan.first.awal.longitude,
      closeTo(108.440516, 1e-6),
    );
  });

  test('RouteOption mem-parse langkah_navigasi dari backend', () {
    final route = RouteOption.fromJson({
      'nomor_rute': 1,
      'jarak_meter': 350,
      'durasi_detik': 45,
      'geometry': {
        'coordinates': [
          [108.440516, -6.463431],
          [108.441369, -6.463245],
        ],
      },
      'langkah_navigasi': [
        {
          'urutan': 1,
          'jenis_manuver': 'turn',
          'modifier': 'right',
          'nama_jalan': 'Jalan Jatibarang - Karangampel',
          'jarak_meter': 100,
          'durasi_detik': 15,
          'jarak_mulai_meter': 0,
          'koordinat': [108.441369, -6.463245],
        },
        {
          'urutan': 2,
          'jenis_manuver': 'roundabout',
          'modifier': 'right',
          'nama_jalan': '',
          'jarak_meter': 250,
          'durasi_detik': 30,
          'jarak_mulai_meter': 100,
          'nomor_keluar': 2,
        },
      ],
    });

    expect(route.langkahNavigasi, hasLength(2));
    final pertama = route.langkahNavigasi.first;
    expect(pertama.jenisManuver, 'turn');
    expect(pertama.modifier, 'right');
    expect(pertama.namaJalan, 'Jalan Jatibarang - Karangampel');
    expect(pertama.jarakMulaiMeter, 0);
    expect(pertama.koordinat, isNotNull);
    expect(pertama.koordinat!.latitude, closeTo(-6.463245, 1e-6));
    expect(pertama.koordinat!.longitude, closeTo(108.441369, 1e-6));

    final kedua = route.langkahNavigasi[1];
    expect(kedua.jenisManuver, 'roundabout');
    expect(kedua.jarakMulaiMeter, 100);
    expect(kedua.nomorKeluar, 2);
    expect(kedua.koordinat, isNull);
  });
}
