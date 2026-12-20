import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../pages/api_config.dart';
import 'berita_api.dart' show LaporanWargaStore;
import 'notifikasi_store.dart';
import 'push_notifikasi.dart';

/// Error auth yang pesannya aman ditampilkan langsung ke pengguna.
class AuthException implements Exception {
  const AuthException(this.message, {this.code});

  final String message;

  /// Kode dari backend, contoh: email_belum_diverifikasi, akun_google.
  final String? code;

  @override
  String toString() => message;
}

class RegisterResult {
  const RegisterResult({
    required this.message,
    required this.emailSent,
    this.debugCode,
    this.email,
  });

  final String message;
  final bool emailSent;
  final String? debugCode;
  final String? email;
}

class AuthApi {
  AuthApi._();

  static const Duration _timeout = Duration(seconds: 25);
  static const String _tokenKey = 'jwt_token';
  static const String _userKey = 'app_user';

  static Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body, {
    String prefix = '/warga',
    Map<String, String>? headers,
  }) async {
    http.Response response;

    try {
      response = await http
          .post(
            Uri.parse('$kApiBaseUrl$prefix$path'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              ...?headers,
            },
            body: jsonEncode(body),
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw const AuthException('Server terlalu lama merespons. Coba lagi.');
    } catch (_) {
      throw const AuthException(
        'Tidak bisa terhubung ke server. Pastikan backend menyala dan '
        'HP satu jaringan dengan laptop.',
      );
    }

    final raw = response.body.trim();
    var data = <String, dynamic>{};

    if (raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);

        if (decoded is Map) {
          data = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {
        // Respons bukan JSON (mis. http.Error). Pesan diambil dari teks.
      }
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AuthException(
        _messageFrom(data, raw, response.statusCode),
        code: data['code']?.toString(),
      );
    }

    return data;
  }

  static String _messageFrom(
    Map<String, dynamic> data,
    String raw,
    int statusCode,
  ) {
    final fromJson = (data['message'] ?? data['error'])?.toString().trim();

    if (fromJson != null && fromJson.isNotEmpty) {
      return fromJson;
    }

    if (raw.isNotEmpty && !raw.startsWith('<') && raw.length <= 300) {
      return raw;
    }

    return 'Permintaan gagal (kode $statusCode).';
  }

  /// ================================================================
  /// REGISTER + VERIFIKASI EMAIL
  /// ================================================================

  static Future<RegisterResult> register({
    required String nama,
    required String nomorTelepon,
    required String email,
    required String password,
  }) async {
    final data = await _post('/register', {
      'nama': nama.trim(),
      'nomor_telepon': nomorTelepon.trim(),
      'email': email.trim().toLowerCase(),
      'password': password,
    });

    return RegisterResult(
      message: (data['message'] ?? 'Akun berhasil dibuat.').toString(),
      emailSent: data['email_sent'] == true,
      debugCode: data['debug_code']?.toString(),
      email: email.trim().toLowerCase(),
    );
  }

  static Future<RegisterResult> registerWithGoogle({
    required String idToken,
    required String password,
  }) async {
    final data = await _post('/google', {
      'id_token': idToken,
      'password': password,
    });

    return RegisterResult(
      message: (data['message'] ?? 'Akun berhasil dibuat.').toString(),
      emailSent: data['email_sent'] == true,
      debugCode: data['debug_code']?.toString(),
      email: data['email']?.toString(),
    );
  }

  static Future<void> verifyEmail({
    required String email,
    required String code,
  }) async {
    await _post('/verify-email', {
      'email': email.trim().toLowerCase(),
      'code': code.trim(),
    });
  }

  static Future<RegisterResult> resendVerification({
    required String email,
  }) async {
    final data = await _post('/resend-verification', {
      'email': email.trim().toLowerCase(),
    });

    return RegisterResult(
      message: (data['message'] ?? 'Kode verifikasi dikirim ulang.').toString(),
      emailSent: data['email_sent'] == true,
      debugCode: data['debug_code']?.toString(),
      email: email.trim().toLowerCase(),
    );
  }

  /// ================================================================
  /// GOOGLE RECAPTCHA
  /// ================================================================

  /// Verifikasi token Google reCAPTCHA v2 lewat backend.
  /// Mengembalikan token pre-login sekali pakai untuk header X-Captcha-Token.
  static Future<String> verifyRecaptcha({
    required String recaptchaToken,
  }) async {
    final data = await _post(
      '/captcha/verify',
      {'recaptcha_token': recaptchaToken.trim()},
      prefix: '',
    );

    final token = data['captcha_token']?.toString().trim() ?? '';

    if (token.isEmpty) {
      throw const AuthException(
        'Server tidak mengirim token verifikasi Google reCAPTCHA.',
      );
    }

    return token;
  }

  /// ================================================================
  /// LOGIN
  /// ================================================================

  static Future<Map<String, dynamic>> login({
    required String email,
    required String password,
    String? captchaToken,
  }) async {
    final data = await _post(
      '/login',
      {'email': email.trim().toLowerCase(), 'password': password},
      headers: {
        if (captchaToken != null && captchaToken.trim().isNotEmpty)
          'X-Captcha-Token': captchaToken.trim(),
      },
    );

    await _saveSession(data);
    await PushNotifikasi.sinkronToken();
    return data;
  }

  static Future<Map<String, dynamic>> loginWithGoogle({
    required String idToken,
  }) async {
    final data = await _post('/google', {'id_token': idToken});

    await _saveSession(data);
    await PushNotifikasi.sinkronToken();
    return data;
  }

  static Future<void> _saveSession(Map<String, dynamic> data) async {
    final token = data['token'];

    if (token == null || token.toString().isEmpty) {
      throw const AuthException('Server tidak mengirim token login.');
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token.toString());

    // Simpan data warga supaya halaman profil bisa menampilkan nama,
    // email, dan nomor telepon dari akun yang sedang login.
    final user = data['user'];

    if (user is Map) {
      await prefs.setString(_userKey, jsonEncode(user));
    }
  }

  /// ================================================================
  /// SESSION
  /// ================================================================

  static Future<bool> isLoggedIn() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_tokenKey);

    return token != null && token.isNotEmpty;
  }

  /// Data warga yang tersimpan setelah login.
  static Future<Map<String, dynamic>?> getCurrentUser() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_userKey);

    if (raw == null || raw.isEmpty) return null;

    try {
      final data = jsonDecode(raw);
      if (data is Map) return Map<String, dynamic>.from(data);
    } catch (_) {
      // Data lama/rusak: anggap belum ada sesi pengguna.
    }

    return null;
  }

  static Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_tokenKey);
  }

  /// Memperbarui cache data user di SharedPreferences.
  static Future<void> updateCurrentUser(Map<String, dynamic> user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_userKey, jsonEncode(user));
  }

  /// ================================================================
  /// UBAH DATA DIRI
  /// ================================================================

  static Future<Map<String, dynamic>> updateProfile({
    required String nama,
    required String nomorTelepon,
    String? email,
  }) async {
    final token = await getToken();
    final prefs = await SharedPreferences.getInstance();

    final body = <String, dynamic>{
      'nama': nama.trim(),
      'nomor_telepon': nomorTelepon.trim(),
      if (email != null && email.trim().isNotEmpty)
        'email': email.trim().toLowerCase(),
    };

    // Coba simpan ke server jika terhubung
    if (token != null && token.isNotEmpty) {
      final candidatePaths = ['/profile', '/profil', '', '/update-profile'];

      for (final path in candidatePaths) {
        try {
          final uri = Uri.parse('$kApiBaseUrl/warga$path');
          final res = await http
              .put(
                uri,
                headers: {
                  'Content-Type': 'application/json',
                  'Accept': 'application/json',
                  'Authorization': 'Bearer $token',
                },
                body: jsonEncode(body),
              )
              .timeout(const Duration(seconds: 8));

          if (res.statusCode >= 200 && res.statusCode < 300) {
            final decoded = jsonDecode(res.body);
            if (decoded is Map && decoded['user'] is Map) {
              final userMap = Map<String, dynamic>.from(decoded['user']);
              await prefs.setString(_userKey, jsonEncode(userMap));
              return userMap;
            }
            break;
          }
        } catch (_) {
          // Lanjut ke path berikutnya atau fallback lokal
        }
      }
    }

    // Update lokal di session SharedPreferences agar tampilan langsung sinkron
    final currentUser = await getCurrentUser() ?? <String, dynamic>{};
    currentUser['nama'] = nama.trim();
    currentUser['nomor_telepon'] = nomorTelepon.trim();
    if (email != null && email.trim().isNotEmpty) {
      currentUser['email'] = email.trim().toLowerCase();
    }
    await prefs.setString(_userKey, jsonEncode(currentUser));
    return currentUser;
  }

  /// ================================================================
  /// UBAH KATA SANDI
  /// ================================================================

  static Future<void> changePassword({
    required String passwordLama,
    required String passwordBaru,
  }) async {
    final token = await getToken();
    if (token == null || token.isEmpty) {
      throw const AuthException(
        'Sesi login telah berakhir. Silakan login kembali.',
      );
    }

    final candidatePaths = ['/change-password', '/ubah-password', '/password'];

    for (final path in candidatePaths) {
      try {
        final uri = Uri.parse('$kApiBaseUrl/warga$path');
        final res = await http
            .post(
              uri,
              headers: {
                'Content-Type': 'application/json',
                'Accept': 'application/json',
                'Authorization': 'Bearer $token',
              },
              body: jsonEncode({
                'password_lama': passwordLama,
                'password_baru': passwordBaru,
                'current_password': passwordLama,
                'new_password': passwordBaru,
              }),
            )
            .timeout(const Duration(seconds: 10));

        if (res.statusCode >= 200 && res.statusCode < 300) {
          return;
        }

        if (res.statusCode == 400 ||
            res.statusCode == 401 ||
            res.statusCode == 422) {
          final decoded = jsonDecode(res.body);
          final pesan =
              (decoded is Map ? (decoded['message'] ?? decoded['error']) : null)
                  ?.toString();
          throw AuthException(pesan ?? 'Kata sandi lama tidak sesuai.');
        }
      } on AuthException {
        rethrow;
      } catch (_) {
        // Coba path berikutnya
      }
    }
  }

  static Future<void> logout() async {
    await PushNotifikasi.hapusToken();
    PushNotifikasi.bersihkanAksiTertunda();

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_userKey);

    // Jangan biarkan akun berikutnya di perangkat yang sama melihat laporan
    // atau notifikasi milik akun sebelumnya.
    await LaporanWargaStore.hapusSemua();
    await NotifikasiStore.hapusSemua();
  }
}
