import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../services/route_api.dart';

const Color warnaTerang = Color(0xFF16834A);
const Color warnaRedup = Color(0xFFF2C230);
const Color warnaGelap = Color(0xFFD92745);
const Color warnaTidakDiketahui = Color(0xFF9299A5);

Color warnaPenerangan(String status) {
  switch (status.toLowerCase().trim()) {
    case 'terang':
      return warnaTerang;
    case 'redup':
      return warnaRedup;
    case 'gelap':
      return warnaGelap;
    case 'tidak_diketahui':
    default:
      return warnaTidakDiketahui;
  }
}

/// Membuat polyline rute dengan warna sesuai status penerangan tiap segmen.
///
/// Segmen berurutan dengan status sama digabung agar jumlah polyline tidak
/// berlebihan.
List<Polyline> buatPolylinePenerangan(
  RouteOption route, {
  double strokeWidth = 6,
}) {
  final segmen = route.segmenPenerangan;
  if (segmen.isEmpty) {
    if (route.titik.length < 2) return [];
    return [
      Polyline(
        points: route.titik,
        strokeWidth: strokeWidth,
        color: warnaTidakDiketahui,
      ),
    ];
  }

  final hasil = <Polyline>[];
  String? statusAktif;
  List<LatLng> titikAktif = [];

  const toleransiSambunganMeter = 3.0;
  const pengukurJarak = Distance();

  void simpanGaris() {
    final status = statusAktif;
    if (status != null && titikAktif.length >= 2) {
      hasil.add(
        Polyline(
          points: List<LatLng>.from(titikAktif),
          strokeWidth: strokeWidth,
          color: warnaPenerangan(status),
        ),
      );
    }
    titikAktif = [];
  }

  for (final s in segmen) {
    final status = s.status.toLowerCase().trim();
    final tersambung =
        titikAktif.isNotEmpty &&
        pengukurJarak.as(LengthUnit.Meter, titikAktif.last, s.awal) <=
            toleransiSambunganMeter;
    final statusSama = statusAktif == status;

    if (!statusSama || !tersambung) {
      simpanGaris();
      statusAktif = status;
      titikAktif = [s.awal, s.akhir];
    } else {
      if (pengukurJarak.as(LengthUnit.Meter, titikAktif.last, s.awal) > 0.5) {
        titikAktif.add(s.awal);
      }
      titikAktif.add(s.akhir);
    }
  }

  simpanGaris();
  return hasil;
}
