import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';

import '../services/navigasi_helper.dart';
import '../services/route_api.dart';
import '../theme/app_theme.dart';
import '../widgets/polyline_penerangan.dart';

/// Halaman navigasi langkah demi langkah untuk rute yang dipilih.
class NavigasiPage extends StatefulWidget {
  const NavigasiPage({
    super.key,
    required this.route,
    required this.originLabel,
    required this.destLabel,
    this.origin,
    this.destination,
  });

  final RouteOption route;
  final String originLabel;
  final String destLabel;
  final LatLng? origin;
  final LatLng? destination;

  @override
  State<NavigasiPage> createState() => _NavigasiPageState();
}

class _NavigasiPageState extends State<NavigasiPage> {
  static final LatLngBounds _batasIndramayu = LatLngBounds(
    const LatLng(-6.66395863, 107.850749454),
    const LatLng(-5.806538058, 108.542602915),
  );

  static const LatLng _indramayu = LatLng(-6.3267, 108.3214);

  final MapController _map = MapController();
  StreamSubscription<Position>? _posSub;

  late final RuteProgres _ruteProgres;
  late final List<LangkahNavigasi> _langkah;

  LatLng? _posisi;
  double _heading = 0;
  bool _gpsDiminta = false;
  bool _siapPeta = false;
  bool _mengikutiPengguna = true;
  bool _pernahPusatkanKePengguna = false;
  bool _modeManual = false;
  bool _diLuarRute = false;
  double _progresMeter = 0;
  String? _infoGps;

  double get _totalJarak {
    if (widget.route.jarakMeter > 0) return widget.route.jarakMeter;
    if (_langkah.isNotEmpty) return _langkah.last.jarakMulaiMeter;
    return 0;
  }

  @override
  void initState() {
    super.initState();
    _ruteProgres = RuteProgres(
      titik: widget.route.titik,
      totalJarakMeter: widget.route.jarakMeter,
    );

    if (widget.route.langkahNavigasi.isNotEmpty) {
      _langkah = widget.route.langkahNavigasi;
    } else {
      // Fallback untuk respons backend lama yang belum mengirim langkah_navigasi.
      final titikAwal = widget.route.titik.isNotEmpty
          ? widget.route.titik.first
          : null;
      final titikAkhir = widget.route.titik.isNotEmpty
          ? widget.route.titik.last
          : null;
      _langkah = [
        LangkahNavigasi(
          urutan: 1,
          jenisManuver: 'depart',
          modifier: 'straight',
          namaJalan: '',
          jarakMeter: widget.route.jarakMeter,
          durasiDetik: widget.route.durasiDetik,
          jarakMulaiMeter: 0,
          koordinat: titikAwal,
        ),
        LangkahNavigasi(
          urutan: 2,
          jenisManuver: 'arrive',
          modifier: 'straight',
          namaJalan: '',
          jarakMeter: 0,
          durasiDetik: 0,
          jarakMulaiMeter: widget.route.jarakMeter,
          koordinat: titikAkhir,
        ),
      ];
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _mulaiLokasi();
    });
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _map.dispose();
    super.dispose();
  }

  Future<void> _mulaiLokasi() async {
    if (_gpsDiminta) return;
    _gpsDiminta = true;

    try {
      final layananAktif = await Geolocator.isLocationServiceEnabled();
      if (!layananAktif) {
        if (mounted) {
          setState(() {
            _infoGps = 'GPS tidak aktif — gunakan tombol langkah manual.';
          });
        }
        return;
      }

      var izin = await Geolocator.checkPermission();
      if (izin == LocationPermission.denied) {
        izin = await Geolocator.requestPermission();
      }

      if (izin == LocationPermission.denied) {
        if (mounted) {
          setState(() {
            _infoGps = 'Izin lokasi ditolak — gunakan tombol langkah manual.';
          });
        }
        return;
      }

      if (izin == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() {
            _infoGps =
                'Izin lokasi diblokir — aktifkan di Pengaturan atau gunakan langkah manual.';
          });
        }
        return;
      }

      if (!mounted) return;
      setState(() {
        _infoGps = null;
      });

      _posSub =
          Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 3,
            ),
          ).listen(
            _onPosisi,
            onError: (Object e) {
              debugPrint('NAV LOCATION STREAM ERROR: $e');
            },
          );

      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 12),
          ),
        );
        _onPosisi(pos);
      } catch (_) {
        // Stream tetap berjalan; posisi pertama mungkin datang sedikit lebih lambat.
      }
    } catch (e) {
      debugPrint('NAV LOCATION ERROR: $e');
      if (mounted) {
        setState(() {
          _infoGps = 'Lokasi tidak tersedia — gunakan tombol langkah manual.';
        });
      }
    }
  }

  void _onPosisi(Position p) {
    if (!mounted) return;

    final pos = LatLng(p.latitude, p.longitude);
    final progres = _ruteProgres.hitung(pos);
    final diLuar = progres.jarakKeRuteMeter > 70;

    var progresBaru = _progresMeter;
    var modeManualBaru = _modeManual;
    var luarBaru = _diLuarRute;

    if (diLuar) {
      luarBaru = true;
    } else {
      luarBaru = false;
      if (_modeManual) {
        // Keluar dari mode manual kalau pengguna sudah benar-benar bergerak
        // melewati progres manual.
        if (progres.jarakDariAwalMeter > _progresMeter + 5) {
          modeManualBaru = false;
          progresBaru = progres.jarakDariAwalMeter;
        }
      } else {
        progresBaru = progres.jarakDariAwalMeter;
      }
    }

    progresBaru = progresBaru.clamp(0.0, _totalJarak).toDouble();
    final posisiLama = _posisi;

    setState(() {
      _posisi = pos;
      _heading = p.heading.isFinite && p.heading >= 0 ? p.heading : _heading;
      _progresMeter = progresBaru;
      _modeManual = modeManualBaru;
      _diLuarRute = luarBaru;
    });

    if (_mengikutiPengguna && _siapPeta) {
      final pindah =
          posisiLama == null ||
          const Distance().as(LengthUnit.Meter, posisiLama, pos) > 2;
      if (!_pernahPusatkanKePengguna || pindah) {
        _pernahPusatkanKePengguna = true;
        _map.move(pos, 16.8);
      }
    }
  }

  void _onMapReady() {
    _siapPeta = true;
    if (_posisi != null && _mengikutiPengguna) {
      _pernahPusatkanKePengguna = true;
      _map.move(_posisi!, 16.8);
      return;
    }

    final titik = widget.route.titik;
    if (titik.length >= 2) {
      _map.fitCamera(
        CameraFit.coordinates(
          coordinates: titik,
          padding: const EdgeInsets.fromLTRB(32, 190, 32, 260),
        ),
      );
    } else if (titik.isNotEmpty) {
      _map.move(titik.first, 16);
    } else if (widget.origin != null) {
      _map.move(widget.origin!, 16);
    }
  }

  void _pusatkanKePengguna() {
    final pos = _posisi;
    if (pos == null || !_siapPeta) return;
    setState(() {
      _mengikutiPengguna = true;
      _pernahPusatkanKePengguna = true;
    });
    _map.move(pos, 16.8);
  }

  void _langkahBerikutnya() {
    final status = hitungStatusLangkah(_langkah, _progresMeter, _totalJarak);
    if (status.sudahSampai) return;

    final indeks = status.indeksBerikutnya.clamp(0, _langkah.length - 1);
    final langkah = _langkah[indeks];

    setState(() {
      _modeManual = true;
      _progresMeter = langkah.jarakMulaiMeter
          .clamp(0.0, _totalJarak)
          .toDouble();
    });

    final koordinat = langkah.koordinat;
    if (koordinat != null && _siapPeta && _mengikutiPengguna) {
      _pernahPusatkanKePengguna = true;
      _map.move(koordinat, 16.8);
    }
  }

  void _pakaiGpsLagi() {
    final pos = _posisi;
    if (pos == null) return;
    final progres = _ruteProgres.hitung(pos);

    setState(() {
      _modeManual = false;
      _progresMeter = progres.jarakDariAwalMeter
          .clamp(0.0, _totalJarak)
          .toDouble();
      _diLuarRute = progres.jarakKeRuteMeter > 70;
    });

    if (_siapPeta && _mengikutiPengguna) {
      _pernahPusatkanKePengguna = true;
      _map.move(pos, 16.8);
    }
  }

  double _sisaDurasiDetik() {
    final sisaJarak = (_totalJarak - _progresMeter)
        .clamp(0.0, _totalJarak)
        .toDouble();
    if (sisaJarak <= 0) return 0;

    final dariLangkah = hitungSisaDurasiDetik(
      _langkah,
      _progresMeter,
      widget.route.durasiDetik,
    );
    if (dariLangkah > 0) return dariLangkah;

    if (_totalJarak > 0 && widget.route.durasiDetik > 0) {
      return widget.route.durasiDetik * (sisaJarak / _totalJarak);
    }
    return 0;
  }

  IconData _ikonLangkah(LangkahNavigasi langkah) {
    final jenis = langkah.jenisManuver.toLowerCase().trim();
    final modifier = langkah.modifier.toLowerCase().trim();

    if (jenis == 'depart') return Icons.navigation;
    if (jenis == 'arrive') return Icons.flag;
    if (jenis == 'roundabout' || jenis == 'rotary') {
      return Icons.rotate_left;
    }
    if (jenis == 'merge' || jenis == 'fork') {
      return Icons.call_split;
    }

    if (modifier.contains('uturn')) return Icons.u_turn_left;
    if (modifier.contains('left')) return Icons.turn_left;
    if (modifier.contains('right')) return Icons.turn_right;
    return Icons.straight;
  }

  void _bukaDaftarLangkah(StatusLangkah status) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final tinggi = MediaQuery.of(ctx).size.height;
        return SafeArea(
          child: SizedBox(
            height: tinggi * 0.7,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Langkah Navigasi',
                              style: GoogleFonts.poppins(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: AppColors.brand,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Rute ${widget.route.nomorRute} • '
                              '${widget.originLabel} → ${widget.destLabel}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.poppins(
                                fontSize: 11.5,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Tutup',
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: Icon(Icons.close, color: AppColors.brand),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: AppColors.border),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 20),
                    itemCount: _langkah.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, color: AppColors.border),
                    itemBuilder: (context, i) {
                      final langkah = _langkah[i];
                      final aktif = status.sudahSampai
                          ? i == _langkah.length - 1
                          : i == status.indeksBerikutnya;
                      final sudahLewat =
                          !status.sudahSampai && i < status.indeksBerikutnya;

                      final warna = aktif
                          ? AppColors.brandFill
                          : sudahLewat
                          ? AppColors.muted
                          : AppColors.surfaceAlt;

                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: warna,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                _ikonLangkah(langkah),
                                size: 20,
                                color: aktif ? Colors.white : AppColors.brand,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    teksInstruksi(langkah),
                                    style: GoogleFonts.poppins(
                                      fontSize: 13,
                                      fontWeight: aktif
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                  if (langkah.jarakMeter > 0) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      '${formatJarakNavigasi(langkah.jarakMeter)}'
                                      ' • ${formatDurasiNavigasi(langkah.durasiDetik)}',
                                      style: GoogleFonts.poppins(
                                        fontSize: 10.5,
                                        color: AppColors.muted,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ThemeRebuild(child: _buildPage(context));
  }

  Widget _buildPage(BuildContext context) {
    final status = hitungStatusLangkah(_langkah, _progresMeter, _totalJarak);
    final sisaJarak = (_totalJarak - _progresMeter)
        .clamp(0.0, _totalJarak)
        .toDouble();
    final sisaDurasi = _sisaDurasiDetik();

    final titikAwal =
        widget.origin ??
        (widget.route.titik.isNotEmpty ? widget.route.titik.first : null);
    final titikTujuan =
        widget.destination ??
        (widget.route.titik.isNotEmpty ? widget.route.titik.last : null);
    final pusatAwal = _posisi ?? titikAwal ?? _indramayu;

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
        body: Stack(
          children: [
            FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter: pusatAwal,
                initialZoom: 15.5,
                minZoom: 9,
                maxZoom: 18,
                cameraConstraint: CameraConstraint.contain(
                  bounds: _batasIndramayu,
                ),
                onMapReady: _onMapReady,
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'id.peteng.app',
                ),
                PolylineLayer(
                  polylines: buatPolylinePenerangan(
                    widget.route,
                    strokeWidth: 7,
                  ),
                ),
                MarkerLayer(
                  markers: [
                    if (titikAwal != null)
                      Marker(
                        point: titikAwal,
                        width: 30,
                        height: 30,
                        child: Icon(
                          Icons.trip_origin,
                          color: AppColors.brand,
                          size: 22,
                        ),
                      ),
                    if (titikTujuan != null)
                      Marker(
                        point: titikTujuan,
                        width: 40,
                        height: 40,
                        alignment: Alignment.topCenter,
                        child: const Icon(
                          Icons.location_on,
                          color: Color(0xFFD32F2F),
                          size: 38,
                        ),
                      ),
                    if (_posisi != null)
                      Marker(
                        point: _posisi!,
                        width: 44,
                        height: 44,
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x33000000),
                                blurRadius: 6,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          padding: const EdgeInsets.all(4),
                          child: Transform.rotate(
                            angle: _heading * math.pi / 180,
                            child: const Icon(
                              Icons.navigation,
                              color: Color(0xFF1565C0),
                              size: 24,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                child: Column(
                  children: [
                    _barisAtas(status),
                    if (_diLuarRute) ...[
                      const SizedBox(height: 8),
                      _peringatanLuarRute(),
                    ],
                    const Spacer(),
                    if (_posisi != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Material(
                            color: AppColors.surface,
                            elevation: 3,
                            shape: const CircleBorder(),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: _pusatkanKePengguna,
                              child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: Icon(
                                  Icons.my_location,
                                  size: 21,
                                  color: AppColors.brand,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    _panelBawah(status, sisaJarak, sisaDurasi),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _barisAtas(StatusLangkah status) {
    final langkahTampil = status.sudahSampai
        ? _langkah.last
        : _langkah[status.indeksBerikutnya.clamp(0, _langkah.length - 1)];
    final indeksSekarang = status.indeksSekarang.clamp(0, _langkah.length - 1);
    final langkahSekarang = _langkah[indeksSekarang];

    final teks = status.sudahSampai
        ? 'Sampai di tujuan'
        : teksInstruksi(langkahTampil);
    final jarakLabel = status.sudahSampai
        ? widget.destLabel
        : '${formatJarakNavigasi(status.jarakKeManuverMeter)} lagi';
    final namaJalanSekarang = langkahSekarang.namaJalan.trim();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Material(
          color: AppColors.surface,
          elevation: 3,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => Navigator.of(context).maybePop(),
            child: Padding(
              padding: const EdgeInsets.all(11),
              child: Icon(Icons.arrow_back, size: 20, color: AppColors.brand),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: AppColors.surface.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(20),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x22000000),
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: status.sudahSampai
                        ? warnaTerang
                        : AppColors.brandFill,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    _ikonLangkah(langkahTampil),
                    color: Colors.white,
                    size: 27,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        jarakLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: status.sudahSampai
                              ? warnaTerang
                              : AppColors.brand,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        teks,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                          color: AppColors.ink,
                        ),
                      ),
                      if (!status.sudahSampai) ...[
                        const SizedBox(height: 3),
                        Text(
                          namaJalanSekarang.isEmpty
                              ? 'Menuju ${widget.destLabel}'
                              : 'Sekarang: $namaJalanSekarang',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            fontSize: 10.5,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _peringatanLuarRute() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: warnaGelap.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: Colors.white,
            size: 19,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Anda berada di luar rute. Kembali ke garis rute berwarna.',
              style: GoogleFonts.poppins(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statistik(String label, String nilai) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(fontSize: 10, color: AppColors.muted),
        ),
        const SizedBox(height: 1),
        Text(
          nilai,
          style: GoogleFonts.poppins(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.brand,
          ),
        ),
      ],
    );
  }

  Widget _panelBawah(
    StatusLangkah status,
    double sisaJarak,
    double sisaDurasi,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.97),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x26000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: _statistik('Sisa jarak', formatJarakNavigasi(sisaJarak)),
              ),
              Expanded(
                child: _statistik(
                  'Sisa waktu',
                  formatDurasiNavigasi(sisaDurasi),
                ),
              ),
              OutlinedButton(
                onPressed: () => Navigator.of(context).maybePop(),
                style: OutlinedButton.styleFrom(
                  foregroundColor: warnaGelap,
                  side: BorderSide(color: warnaGelap.withValues(alpha: 0.6)),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  'Akhiri',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                _infoGps != null
                    ? Icons.location_off_outlined
                    : _modeManual
                    ? Icons.touch_app_outlined
                    : Icons.gps_fixed,
                size: 15,
                color: _infoGps != null ? warnaGelap : AppColors.muted,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _infoGps ??
                      (_modeManual
                          ? 'Mode langkah manual aktif'
                          : 'Navigasi aktif • GPS mengikuti posisi'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 10.5,
                    color: _infoGps != null ? warnaGelap : AppColors.muted,
                  ),
                ),
              ),
              if (_modeManual && _posisi != null)
                TextButton(
                  onPressed: _pakaiGpsLagi,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    'Ikuti GPS',
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _bukaDaftarLangkah(status),
                  icon: const Icon(Icons.format_list_numbered, size: 17),
                  label: Text(
                    'Semua langkah',
                    style: GoogleFonts.poppins(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.brand,
                    side: BorderSide(color: AppColors.border),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: status.sudahSampai ? null : _langkahBerikutnya,
                  icon: Icon(
                    status.sudahSampai ? Icons.flag : Icons.skip_next,
                    size: 17,
                  ),
                  label: Text(
                    status.sudahSampai ? 'Sampai tujuan' : 'Langkah berikutnya',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.brandFill,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: warnaTerang.withValues(
                      alpha: 0.65,
                    ),
                    disabledForegroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
