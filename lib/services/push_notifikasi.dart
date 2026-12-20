import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../pages/api_config.dart';
import '../pages/article_page.dart';
import '../pages/lapor.dart';
import 'notifikasi_store.dart';

/// Notifikasi push status laporan lewat Firebase Cloud Messaging.
///
/// Token perangkat didaftarkan ke backend setelah login
/// (`POST /warga/notifikasi/token`) dan dihapus saat logout.
class PushNotifikasi {
  PushNotifikasi._();

  /// Dipakai MaterialApp agar notifikasi bisa membuka halaman laporan.
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  static const String channelId = 'status_laporan';
  static const String channelName = 'Status Laporan';
  static const String _prefNotif = 'pref_notifikasi_laporan';

  static final FlutterLocalNotificationsPlugin _lokal =
      FlutterLocalNotificationsPlugin();

  static final List<StreamSubscription<dynamic>> _langganan = [];

  static bool _siap = false;
  static int _idNotif = 0;
  static Map<String, String>? _aksiTertunda;

  static bool get siap => _siap;

  /// Panggil sekali di main() sebelum runApp.
  static Future<void> init() async {
    if (_siap) return;

    try {
      await Firebase.initializeApp();
    } catch (e) {
      debugPrint('PushNotifikasi: Firebase belum siap ($e)');
      return;
    }

    await _siapkanLokal();
    await _mintaIzin();
    await NotifikasiStore.muat();

    final messaging = FirebaseMessaging.instance;

    // Token FCM (bukan FID) yang dipakai backend untuk messages:send.
    // API register()/onRegistered baru mengirim FID, jadi sementara tetap
    // memakai API lama yang menghasilkan registration token.
    // ignore: deprecated_member_use
    _langganan.add(messaging.onTokenRefresh.listen(_kirimToken));
    _langganan.add(FirebaseMessaging.onMessage.listen(_tampilkan));
    _langganan.add(FirebaseMessaging.onMessageOpenedApp.listen(_bukaPesan));

    final awal = await messaging.getInitialMessage();
    if (awal != null) {
      _bukaPesan(awal);
    }

    _siap = true;
  }

  static Future<void> _siapkanLokal() async {
    const pengaturanAndroid = AndroidInitializationSettings('ic_stat_peteng');
    const pengaturan = InitializationSettings(android: pengaturanAndroid);

    await _lokal.initialize(
      settings: pengaturan,
      onDidReceiveNotificationResponse: (respon) {
        _tanganiPayload(respon.payload);
      },
    );

    final android = _lokal
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        channelId,
        channelName,
        description: 'Info perubahan status laporan warga',
        importance: Importance.high,
      ),
    );
  }

  static Future<void> _mintaIzin() async {
    try {
      await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      await _lokal
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
    } catch (e) {
      debugPrint('PushNotifikasi: izin notifikasi gagal ($e)');
    }
  }

  /// Daftarkan token perangkat ke backend. Panggil setelah login berhasil.
  static Future<void> sinkronToken() async {
    if (!_siap) return;

    try {
      // ignore: deprecated_member_use
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        await _kirimToken(token);
      }
    } catch (e) {
      debugPrint('PushNotifikasi: gagal mengambil token ($e)');
    }
  }

  static Future<void> _kirimToken(String token) async {
    if (token.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    final aktif = prefs.getBool(_prefNotif) ?? true;
    if (!aktif) return;

    final jwt = await bacaToken();
    if (jwt == null || jwt.isEmpty) return;

    try {
      await http
          .post(
            Uri.parse('$kApiBaseUrl/warga/notifikasi/token'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'Authorization': 'Bearer $jwt',
            },
            body: jsonEncode({'token': token, 'platform': 'android'}),
          )
          .timeout(const Duration(seconds: 15));
    } catch (e) {
      debugPrint('PushNotifikasi: gagal mendaftarkan token ($e)');
    }
  }

  /// Hapus token dari backend dan perangkat (logout / notifikasi dimatikan).
  static Future<void> hapusToken() async {
    if (!_siap) return;

    try {
      final jwt = await bacaToken();
      if (jwt != null && jwt.isNotEmpty) {
        await http
            .delete(
              Uri.parse('$kApiBaseUrl/warga/notifikasi/token'),
              headers: {
                'Accept': 'application/json',
                'Authorization': 'Bearer $jwt',
              },
            )
            .timeout(const Duration(seconds: 15));
      }
    } catch (e) {
      debugPrint('PushNotifikasi: gagal menghapus token ($e)');
    }

    try {
      // ignore: deprecated_member_use
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {
      // Abaikan: token akan tetap diganti saat login berikutnya.
    }
  }

  /// Dipanggil dari halaman profil saat toggle notifikasi diubah.
  static Future<void> setAktif(bool aktif) async {
    if (aktif) {
      await sinkronToken();
    } else {
      await hapusToken();
    }
  }

  static Future<void> _tampilkan(RemoteMessage pesan) async {
    final judul = pesan.notification?.title ?? 'Informasi PETENG';
    final isi = pesan.notification?.body ?? 'Ada informasi baru untukmu.';

    unawaited(_catatRiwayat(pesan, dibaca: false));

    await _lokal.show(
      id: _idNotif++,
      title: judul,
      body: isi,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription:
              'Info perubahan status laporan dan informasi jalan',
          icon: 'ic_stat_peteng',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      payload: _payloadDariData(pesan),
    );
  }

  /// Entry point FCM saat aplikasi di background/terminated.
  ///
  /// Notifikasi dengan payload `notification` sudah ditampilkan otomatis oleh
  /// Android. Handler ini hanya menyimpan riwayat supaya lonceng Home punya
  /// data saat aplikasi dibuka kembali.
  @pragma('vm:entry-point')
  static Future<void> pesanLatarBelakang(RemoteMessage pesan) async {
    try {
      await Firebase.initializeApp();
      await _catatRiwayat(pesan, dibaca: false, tunggu: true);
    } catch (e) {
      debugPrint('PushNotifikasi: gagal menyimpan riwayat background ($e)');
    }
  }

  static Future<void> _catatRiwayat(
    RemoteMessage pesan, {
    required bool dibaca,
    bool tunggu = false,
  }) async {
    final data = pesan.data;
    final tipe = data['tipe']?.toString() ?? 'status_laporan';
    final idLaporan = data['id_laporan']?.toString() ?? '';
    final idArtikel = data['id_artikel']?.toString() ?? '';
    final judul = pesan.notification?.title ?? 'Informasi PETENG';
    final isi = pesan.notification?.body ?? 'Ada informasi baru untukmu.';

    final proses = NotifikasiStore.tambah(
      id: pesan.messageId ?? '',
      judul: judul,
      isi: isi,
      tipe: tipe,
      waktu: pesan.sentTime ?? DateTime.now(),
      idLaporan: idLaporan,
      idArtikel: idArtikel,
      dibaca: dibaca,
    );

    if (tunggu) {
      await proses;
    } else {
      unawaited(proses);
    }
  }

  static String _payloadDariData(RemoteMessage pesan) {
    final data = pesan.data;
    return jsonEncode({
      'tipe': data['tipe']?.toString() ?? 'status_laporan',
      'id_laporan': data['id_laporan']?.toString() ?? '',
      'id_artikel': data['id_artikel']?.toString() ?? '',
      'message_id': pesan.messageId ?? '',
    });
  }

  static void _bukaPesan(RemoteMessage pesan) {
    unawaited(_catatRiwayat(pesan, dibaca: true));
    unawaited(
      _tanganiAksi(
        tipe: pesan.data['tipe']?.toString() ?? 'status_laporan',
        idLaporan: pesan.data['id_laporan']?.toString() ?? '',
        idArtikel: pesan.data['id_artikel']?.toString() ?? '',
      ),
    );
  }

  static void _tanganiPayload(String? payload) {
    if (payload == null || payload.trim().isEmpty) return;
    final teks = payload.trim();

    // Payload lama hanya berisi ID laporan.
    if (!teks.startsWith('{')) {
      unawaited(NotifikasiStore.tandaiSemuaDibaca());
      unawaited(_tanganiAksi(tipe: 'status_laporan', idLaporan: teks));
      return;
    }

    try {
      final data = jsonDecode(teks);
      if (data is Map) {
        final messageId = data['message_id']?.toString() ?? '';
        if (messageId.isNotEmpty) {
          unawaited(NotifikasiStore.tandaiDibaca(messageId));
        } else {
          unawaited(NotifikasiStore.tandaiSemuaDibaca());
        }
        unawaited(
          _tanganiAksi(
            tipe: data['tipe']?.toString() ?? 'status_laporan',
            idLaporan: data['id_laporan']?.toString() ?? '',
            idArtikel: data['id_artikel']?.toString() ?? '',
          ),
        );
      }
    } catch (_) {
      unawaited(NotifikasiStore.tandaiSemuaDibaca());
      unawaited(_tanganiAksi(tipe: 'status_laporan', idLaporan: teks));
    }
  }

  static Future<void> _tanganiAksi({
    required String tipe,
    String idLaporan = '',
    String idArtikel = '',
  }) async {
    final aksi = <String, String>{
      'tipe': tipe,
      'id_laporan': idLaporan,
      'id_artikel': idArtikel,
    };

    // Jangan buka halaman apa pun sebelum pengguna login. Aksi disimpan dan
    // dikonsumsi setelah Home siap (lihat bukaTertunda).
    final jwt = await bacaToken();
    if (jwt == null || jwt.isEmpty) {
      _aksiTertunda = aksi;
      return;
    }

    final navigator = navigatorKey.currentState;
    if (navigator == null) {
      _aksiTertunda = aksi;
      return;
    }

    _aksiTertunda = null;

    if (tipe == 'artikel' || tipe == 'perbaikan' || idArtikel.isNotEmpty) {
      // Notifikasi perbaikan bisa diterima warga lain yang bukan pemilik
      // laporan, jadi jangan buka halaman status milik pelapor.
      navigator.push(MaterialPageRoute(builder: (_) => const ArticlePage()));
      return;
    }
    if (idLaporan.isNotEmpty) {
      navigator.push(
        MaterialPageRoute(
          builder: (_) => LaporanTerkirimPage(idLaporan: idLaporan),
        ),
      );
    }
  }

  /// Buka tindakan yang tertunda kalau notifikasi di-tap saat app masih start.
  /// Panggil setelah login/Home siap, bukan saat Splash atau Landing.
  static Future<void> bukaTertunda() async {
    final aksi = _aksiTertunda;
    if (aksi == null) return;

    final jwt = await bacaToken();
    if (jwt == null || jwt.isEmpty) return;

    _aksiTertunda = null;
    await _tanganiAksi(
      tipe: aksi['tipe'] ?? 'status_laporan',
      idLaporan: aksi['id_laporan'] ?? '',
      idArtikel: aksi['id_artikel'] ?? '',
    );
  }

  /// Buang deep-link tertunda saat logout supaya tidak terbuka di akun lain.
  static void bersihkanAksiTertunda() {
    _aksiTertunda = null;
  }
}
