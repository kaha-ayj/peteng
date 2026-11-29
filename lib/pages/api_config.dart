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
  defaultValue: 'http://192.168.0.108:8080/api',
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
