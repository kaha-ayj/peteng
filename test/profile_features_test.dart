import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peteng/pages/laporan_saya_page.dart';
import 'package:peteng/pages/ubah_data_diri_page.dart';
import 'package:peteng/pages/ubah_kata_sandi_page.dart';
import 'package:peteng/services/berita_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('halaman Laporan Saya tampil dengan filter chips', (
    tester,
  ) async {
    await LaporanWargaStore.simpan(
      id: 'LPR-TEST-1',
      kategori: 'Lampu Padam',
      deskripsi: 'Jalan gelap gulita',
      lokasi: 'Jl. Ahmad Yani Indramayu',
      tingkat: 3,
      status: 'ditolak',
      alasanPenolakan: 'Foto terlalu buram',
    );

    await tester.pumpWidget(const MaterialApp(home: LaporanSayaPage()));
    await tester.pumpAndSettle();

    expect(find.text('Laporan Saya'), findsOneWidget);
    expect(find.text('Semua'), findsOneWidget);
    expect(find.text('Diterima'), findsOneWidget);
    expect(find.text('Lampu Padam'), findsOneWidget);
    expect(find.text('Ditolak AI'), findsWidgets);
  });

  testWidgets('halaman Laporan Saya menampilkan laporan gagal validasi', (
    tester,
  ) async {
    await LaporanWargaStore.simpan(
      id: 'LPR-TEST-GAGAL',
      kategori: 'PJU Redup',
      deskripsi: 'Lampu redup',
      lokasi: 'Jl. Contoh Indramayu',
      tingkat: 2,
      status: 'gagal_validasi',
      alasanPenolakan: 'Layanan validasi sedang gangguan',
    );

    await tester.pumpWidget(const MaterialApp(home: LaporanSayaPage()));
    await tester.pumpAndSettle();

    expect(find.text('Validasi Gagal'), findsWidgets);
    expect(find.textContaining('Validasi AI gagal'), findsWidgets);
    expect(find.text('Perbaiki Laporan'), findsWidgets);
  });

  testWidgets(
    'halaman Status Laporan menampilkan milestone penanganan Dishub',
    (tester) async {
      await LaporanWargaStore.simpan(
        id: 'LPR-TEST-2',
        kategori: 'Jalan Gelap',
        deskripsi: 'Lampu padam',
        lokasi: 'Jl. Contoh Indramayu',
        tingkat: 2,
        status: 'diterima',
      );
      await LaporanWargaStore.perbaruiStatus(
        id: 'LPR-TEST-2',
        status: 'diproses',
        statusPenanganan: 'dalam_penanganan',
      );

      // Laporan yang ditolak AI tidak boleh masuk roadmap.
      await LaporanWargaStore.simpan(
        id: 'LPR-TEST-3',
        kategori: 'Laporan Tidak Valid',
        deskripsi: 'Foto buram',
        lokasi: 'Jl. Contoh Indramayu',
        tingkat: 1,
        status: 'ditolak',
        alasanPenolakan: 'Foto terlalu buram',
      );

      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(home: LaporanSayaPage(roadmap: true)),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Status Laporan'), findsOneWidget);
      expect(find.text('Menunggu tindak lanjut dari Dishub'), findsOneWidget);
      expect(find.text('Sedang ditangani'), findsOneWidget);
      expect(find.text('Sudah ditangani'), findsOneWidget);
      expect(find.text('Jalan Gelap'), findsOneWidget);
      expect(find.text('Laporan Tidak Valid'), findsNothing);
    },
  );

  testWidgets('halaman Ubah Data Diri tampil form', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: UbahDataDiriPage()));
    await tester.pumpAndSettle();

    expect(find.text('Ubah Data Diri'), findsOneWidget);
    expect(find.text('Nama Lengkap'), findsOneWidget);
    expect(find.text('Nomor Telepon'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Simpan Perubahan'), findsOneWidget);
  });

  testWidgets('halaman Ubah Kata Sandi tampil form dan validasi', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: UbahKataSandiPage()));
    await tester.pumpAndSettle();

    expect(find.text('Ubah Kata Sandi'), findsOneWidget);
    expect(find.text('Kata Sandi Saat Ini'), findsOneWidget);
    expect(find.text('Kata Sandi Baru'), findsOneWidget);
    expect(find.text('Konfirmasi Kata Sandi Baru'), findsOneWidget);

    await tester.tap(find.text('Perbarui Kata Sandi'));
    await tester.pumpAndSettle();

    expect(find.text('Kata sandi saat ini wajib diisi'), findsOneWidget);
  });
}
