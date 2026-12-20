import 'package:shared_preferences/shared_preferences.dart';

/// Alamat backend Go.
///
/// Bisa dioverride saat menjalankan aplikasi tanpa mengubah kode:
/// flutter run --dart-define=API_BASE_URL=http://192.168.1.10:8080/api
///
/// Nilai default harus IP LAN laptop, bukan 127.0.0.1/localhost, karena
/// aplikasi berjalan di HP. Emulator Android memakai 10.0.2.2.
/// Cek IP laptop dengan `ipconfig` kalau koneksi tiba-tiba gagal.
const String kApiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://20.244.1.78:8080/api',
);

/// Site key Google reCAPTCHA v2 (sama dengan web DISHUB, sifatnya publik).
const String kRecaptchaSiteKey = String.fromEnvironment(
  'RECAPTCHA_SITE_KEY',
  defaultValue: '6LfzE0IuAAAAAJhAA7Yiaz8Q5zNwof1Kz5Yx6Jee',
);

/// Domain yang terdaftar di Google reCAPTCHA dan diizinkan backend
/// (RECAPTCHA_ALLOWED_HOSTNAMES). Dipakai sebagai baseUrl WebView captcha.
const String kRecaptchaBaseUrl = String.fromEnvironment(
  'RECAPTCHA_BASE_URL',
  defaultValue: 'http://20.244.1.78',
);

/// Token JWT yang disimpan auth_api.dart saat login (kunci 'jwt_token').
Future<String?> bacaToken() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('jwt_token');
  } catch (_) {
    return null;
  }
}
