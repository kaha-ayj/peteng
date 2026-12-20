import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'route_api.dart';

/// Hasil pencocokan posisi pengguna terhadap garis rute.
class ProgresRute {
  const ProgresRute({
    required this.jarakDariAwalMeter,
    required this.jarakKeRuteMeter,
    required this.titikTerdekat,
  });

  final double jarakDariAwalMeter;
  final double jarakKeRuteMeter;
  final LatLng titikTerdekat;
}

/// Menghitung jarak tempuh pengguna di sepanjang polyline rute.
class RuteProgres {
  RuteProgres({required List<LatLng> titik, required double totalJarakMeter})
    : _titik = List<LatLng>.unmodifiable(titik),
      _totalJarakMeter = totalJarakMeter {
    _kumulatif = List<double>.filled(_titik.length, 0);
    for (var i = 1; i < _titik.length; i++) {
      _kumulatif[i] =
          _kumulatif[i - 1] +
          _distance.as(LengthUnit.Meter, _titik[i - 1], _titik[i]);
    }
    _panjangPolyline = _titik.isEmpty ? 0 : _kumulatif.last;
  }

  static const Distance _distance = Distance();

  final List<LatLng> _titik;
  final double _totalJarakMeter;
  late final List<double> _kumulatif;
  late final double _panjangPolyline;

  ProgresRute hitung(LatLng posisi) {
    if (_titik.isEmpty) {
      return ProgresRute(
        jarakDariAwalMeter: 0,
        jarakKeRuteMeter: 0,
        titikTerdekat: posisi,
      );
    }

    if (_titik.length == 1) {
      return ProgresRute(
        jarakDariAwalMeter: 0,
        jarakKeRuteMeter: _distance.as(LengthUnit.Meter, posisi, _titik.first),
        titikTerdekat: _titik.first,
      );
    }

    // Proyeksikan posisi ke tiap segmen memakai pendekatan bidang datar
    // di sekitar posisi pengguna (cukup akurat untuk skala rute kota).
    const meterPerDerajatLat = 111320.0;
    final meterPerDerajatLon =
        meterPerDerajatLat *
        math.max(0.01, math.cos(posisi.latitude * math.pi / 180));

    var jarakTerdekat = double.infinity;
    var segmenTerdekat = 0;
    var tTerdekat = 0.0;
    var titikTerdekat = _titik.first;

    for (var i = 0; i < _titik.length - 1; i++) {
      final a = _titik[i];
      final b = _titik[i + 1];

      final ax = (a.longitude - posisi.longitude) * meterPerDerajatLon;
      final ay = (a.latitude - posisi.latitude) * meterPerDerajatLat;
      final bx = (b.longitude - posisi.longitude) * meterPerDerajatLon;
      final by = (b.latitude - posisi.latitude) * meterPerDerajatLat;

      final dx = bx - ax;
      final dy = by - ay;
      final panjangKuadrat = dx * dx + dy * dy;

      final t = panjangKuadrat <= 0
          ? 0.0
          : (-(ax * dx + ay * dy) / panjangKuadrat).clamp(0.0, 1.0);

      final cx = ax + t * dx;
      final cy = ay + t * dy;
      final jarak = math.sqrt(cx * cx + cy * cy);

      if (jarak < jarakTerdekat) {
        jarakTerdekat = jarak;
        segmenTerdekat = i;
        tTerdekat = t;
        titikTerdekat = LatLng(
          a.latitude + (b.latitude - a.latitude) * t,
          a.longitude + (b.longitude - a.longitude) * t,
        );
      }
    }

    final progressMentah =
        _kumulatif[segmenTerdekat] +
        tTerdekat *
            (_kumulatif[segmenTerdekat + 1] - _kumulatif[segmenTerdekat]);

    var progressMeter = progressMentah;
    if (_totalJarakMeter > 0 && _panjangPolyline > 0) {
      progressMeter = progressMentah / _panjangPolyline * _totalJarakMeter;
    }

    final batasAtas = _totalJarakMeter > 0
        ? _totalJarakMeter
        : _panjangPolyline;
    progressMeter = progressMeter.clamp(0.0, batasAtas).toDouble();

    return ProgresRute(
      jarakDariAwalMeter: progressMeter,
      jarakKeRuteMeter: jarakTerdekat,
      titikTerdekat: titikTerdekat,
    );
  }
}

/// Status langkah navigasi pada posisi progres tertentu.
class StatusLangkah {
  const StatusLangkah({
    required this.indeksSekarang,
    required this.indeksBerikutnya,
    required this.sudahSampai,
    required this.jarakKeManuverMeter,
  });

  final int indeksSekarang;
  final int indeksBerikutnya;
  final bool sudahSampai;
  final double jarakKeManuverMeter;
}

int indeksLangkahAktif(List<LangkahNavigasi> langkah, double progressMeter) {
  if (langkah.isEmpty) return 0;

  var indeks = 0;
  for (var i = 0; i < langkah.length; i++) {
    if (langkah[i].jarakMulaiMeter <= progressMeter + 0.5) {
      indeks = i;
    } else {
      break;
    }
  }
  return indeks;
}

StatusLangkah hitungStatusLangkah(
  List<LangkahNavigasi> langkah,
  double progressMeter,
  double totalJarakMeter,
) {
  if (langkah.isEmpty) {
    return const StatusLangkah(
      indeksSekarang: 0,
      indeksBerikutnya: 0,
      sudahSampai: true,
      jarakKeManuverMeter: 0,
    );
  }

  final terakhir = langkah.length - 1;
  final sekarang = indeksLangkahAktif(langkah, progressMeter);
  final sudahSampai =
      sekarang >= terakhir ||
      (totalJarakMeter > 0 && progressMeter >= totalJarakMeter - 2);

  if (sudahSampai) {
    return StatusLangkah(
      indeksSekarang: terakhir,
      indeksBerikutnya: terakhir,
      sudahSampai: true,
      jarakKeManuverMeter: 0,
    );
  }

  final berikutnya = (sekarang + 1).clamp(0, terakhir);
  final jarak = (langkah[berikutnya].jarakMulaiMeter - progressMeter)
      .clamp(0.0, double.infinity)
      .toDouble();

  return StatusLangkah(
    indeksSekarang: sekarang,
    indeksBerikutnya: berikutnya,
    sudahSampai: false,
    jarakKeManuverMeter: jarak,
  );
}

double hitungSisaDurasiDetik(
  List<LangkahNavigasi> langkah,
  double progressMeter,
  double totalDurasiDetik,
) {
  if (langkah.isEmpty) return totalDurasiDetik;

  final indeks = indeksLangkahAktif(langkah, progressMeter);
  final sekarang = langkah[indeks];

  var sisa = 0.0;
  if (sekarang.jarakMeter > 0) {
    final akhirLangkah = sekarang.jarakMulaiMeter + sekarang.jarakMeter;
    final sisaBagian = (akhirLangkah - progressMeter)
        .clamp(0.0, sekarang.jarakMeter)
        .toDouble();
    sisa += sekarang.durasiDetik * (sisaBagian / sekarang.jarakMeter);
  }

  for (var i = indeks + 1; i < langkah.length; i++) {
    sisa += langkah[i].durasiDetik;
  }

  return sisa < 0 ? 0 : sisa;
}

String teksInstruksi(LangkahNavigasi langkah) {
  final jenis = langkah.jenisManuver.toLowerCase().trim();
  final modifier = langkah.modifier.toLowerCase().trim();
  final namaJalan = langkah.namaJalan.trim();

  String aksi;

  switch (jenis) {
    case 'depart':
      return namaJalan.isEmpty
          ? 'Mulai perjalanan'
          : 'Mulai perjalanan di $namaJalan';
    case 'arrive':
      return 'Sampai di tujuan';
    case 'roundabout':
    case 'rotary':
      final keluar = langkah.nomorKeluar;
      aksi = keluar != null && keluar > 0
          ? 'Masuk bundaran, ambil jalan keluar ke-$keluar'
          : 'Masuk bundaran';
      break;
    case 'merge':
      if (modifier.contains('left')) {
        aksi = 'Gabung ke kiri';
      } else if (modifier.contains('right')) {
        aksi = 'Gabung ke kanan';
      } else {
        aksi = 'Gabung ke jalan utama';
      }
      break;
    case 'fork':
      if (modifier.contains('left')) {
        aksi = 'Ambil cabang kiri';
      } else if (modifier.contains('right')) {
        aksi = 'Ambil cabang kanan';
      } else {
        aksi = 'Ambil cabang jalan';
      }
      break;
    case 'end of road':
      aksi = 'Di ujung jalan, ${_aksiArah(modifier).toLowerCase()}';
      break;
    case 'continue':
      if (modifier == 'uturn') {
        aksi = 'Putar balik';
      } else if (modifier == 'straight' || modifier.isEmpty) {
        aksi = 'Lurus terus';
      } else {
        aksi = _aksiArah(modifier);
      }
      break;
    default:
      aksi = _aksiArah(modifier);
      break;
  }

  if (namaJalan.isNotEmpty) {
    return '$aksi ke $namaJalan';
  }
  return aksi;
}

String _aksiArah(String modifier) {
  switch (modifier) {
    case 'left':
      return 'Belok kiri';
    case 'right':
      return 'Belok kanan';
    case 'slight left':
      return 'Belok sedikit ke kiri';
    case 'slight right':
      return 'Belok sedikit ke kanan';
    case 'sharp left':
      return 'Belok tajam ke kiri';
    case 'sharp right':
      return 'Belok tajam ke kanan';
    case 'uturn':
      return 'Putar balik';
    case 'straight':
      return 'Lurus terus';
    default:
      return 'Ikuti jalan';
  }
}

String formatJarakNavigasi(double meter) {
  final nilai = meter < 0 ? 0.0 : meter;
  if (nilai < 1000) {
    return '${nilai.round()} m';
  }
  return '${(nilai / 1000).toStringAsFixed(1)} km';
}

String formatDurasiNavigasi(double detik) {
  if (detik <= 0) return '0 mnt';

  final menit = (detik / 60).ceil();
  if (menit < 1) return '< 1 mnt';
  if (menit < 60) return '$menit mnt';

  final jam = menit ~/ 60;
  final sisa = menit % 60;
  return sisa == 0 ? '$jam j' : '$jam j $sisa mnt';
}
