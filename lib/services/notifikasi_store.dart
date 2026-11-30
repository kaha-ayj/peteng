import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Satu entri riwayat notifikasi yang disimpan di perangkat.
class RiwayatNotifikasi {
  const RiwayatNotifikasi({
    required this.id,
    required this.judul,
    required this.isi,
    required this.tipe,
    required this.waktu,
    this.idLaporan = '',
    this.idArtikel = '',
    this.dibaca = false,
  });

  final String id;
  final String judul;
  final String isi;
  final String tipe;
  final String idLaporan;
  final String idArtikel;
  final DateTime waktu;
  final bool dibaca;

  bool get artikel => tipe == 'artikel' || tipe == 'perbaikan';

  RiwayatNotifikasi copyWith({bool? dibaca}) => RiwayatNotifikasi(
    id: id,
    judul: judul,
    isi: isi,
    tipe: tipe,
    idLaporan: idLaporan,
    idArtikel: idArtikel,
    waktu: waktu,
    dibaca: dibaca ?? this.dibaca,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'judul': judul,
    'isi': isi,
    'tipe': tipe,
    'id_laporan': idLaporan,
    'id_artikel': idArtikel,
    'waktu': waktu.toIso8601String(),
    'dibaca': dibaca,
  };

  factory RiwayatNotifikasi.fromJson(Map<String, dynamic> json) {
    return RiwayatNotifikasi(
      id: (json['id'] ?? '').toString(),
      judul: (json['judul'] ?? 'Informasi PETENG').toString(),
      isi: (json['isi'] ?? '').toString(),
      tipe: (json['tipe'] ?? 'status_laporan').toString(),
      idLaporan: (json['id_laporan'] ?? '').toString(),
      idArtikel: (json['id_artikel'] ?? '').toString(),
      waktu:
          DateTime.tryParse((json['waktu'] ?? '').toString()) ?? DateTime.now(),
      dibaca: json['dibaca'] == true,
    );
  }
}

/// Riwayat notifikasi lokal + jumlah yang belum dibaca.
///
/// Dipakai bersama oleh handler FCM (foreground/background), badge lonceng di
/// Home, dan halaman riwayat notifikasi.
class NotifikasiStore {
  NotifikasiStore._();

  static const String _prefKey = 'riwayat_notifikasi_lokal';
  static const int _maks = 100;

  /// Jumlah notifikasi yang belum dibaca. Home mendengarkan nilai ini.
  static final ValueNotifier<int> belumDibaca = ValueNotifier<int>(0);

  static Future<void> muat() async {
    final daftar = await baca();
    belumDibaca.value = daftar.where((e) => !e.dibaca).length;
  }

  static Future<List<RiwayatNotifikasi>> baca() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final mentah = prefs.getStringList(_prefKey) ?? <String>[];
      final hasil = <RiwayatNotifikasi>[];
      for (final raw in mentah) {
        try {
          final json = jsonDecode(raw);
          if (json is Map) {
            hasil.add(
              RiwayatNotifikasi.fromJson(Map<String, dynamic>.from(json)),
            );
          }
        } on FormatException {
          // Lewati entri rusak.
        }
      }
      return hasil;
    } catch (_) {
      return const [];
    }
  }

  /// Menyimpan notifikasi baru. [id] sebaiknya messageId FCM supaya handler
  /// background dan tap notifikasi tidak menyimpan entri ganda.
  static Future<void> tambah({
    required String id,
    required String judul,
    required String isi,
    required String tipe,
    required DateTime waktu,
    String idLaporan = '',
    String idArtikel = '',
    bool dibaca = false,
  }) async {
    try {
      final daftar = await baca();
      final kunci = id.isNotEmpty
          ? id
          : '${tipe}_${idLaporan}_${idArtikel}_${waktu.millisecondsSinceEpoch}';
      final index = daftar.indexWhere((e) => e.id == kunci);

      if (index >= 0) {
        if (dibaca && !daftar[index].dibaca) {
          daftar[index] = daftar[index].copyWith(dibaca: true);
          await _tulis(daftar);
          belumDibaca.value = daftar.where((e) => !e.dibaca).length;
        }
        return;
      }

      final item = RiwayatNotifikasi(
        id: kunci,
        judul: judul.trim().isEmpty ? 'Informasi PETENG' : judul.trim(),
        isi: isi.trim(),
        tipe: tipe,
        idLaporan: idLaporan,
        idArtikel: idArtikel,
        waktu: waktu,
        dibaca: dibaca,
      );
      daftar.insert(0, item);
      if (daftar.length > _maks) {
        daftar.removeRange(_maks, daftar.length);
      }
      await _tulis(daftar);
      belumDibaca.value = daftar.where((e) => !e.dibaca).length;
    } catch (_) {
      // Riwayat hanya pelengkap; kegagalan menyimpan tidak fatal.
    }
  }

  static Future<void> tandaiDibaca(String id) async {
    if (id.isEmpty) return;
    try {
      final daftar = await baca();
      final index = daftar.indexWhere((e) => e.id == id);
      if (index < 0 || daftar[index].dibaca) return;
      daftar[index] = daftar[index].copyWith(dibaca: true);
      await _tulis(daftar);
      belumDibaca.value = daftar.where((e) => !e.dibaca).length;
    } catch (_) {}
  }

  static Future<void> tandaiSemuaDibaca() async {
    try {
      final daftar = await baca();
      if (daftar.every((e) => e.dibaca)) {
        belumDibaca.value = 0;
        return;
      }
      for (var i = 0; i < daftar.length; i++) {
        if (!daftar[i].dibaca) daftar[i] = daftar[i].copyWith(dibaca: true);
      }
      await _tulis(daftar);
      belumDibaca.value = 0;
    } catch (_) {}
  }

  static Future<void> hapusSemua() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefKey);
      belumDibaca.value = 0;
    } catch (_) {}
  }

  static Future<void> _tulis(List<RiwayatNotifikasi> daftar) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _prefKey,
      daftar.map((e) => jsonEncode(e.toJson())).toList(),
    );
  }
}
