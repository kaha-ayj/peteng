import 'package:google_sign_in/google_sign_in.dart';

import 'auth_api.dart';

class GoogleAuth {
  GoogleAuth._();

  static const String _serverClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue:
        '693709928153-dbk9il0pb2avmn2lugte0kl49mcjhni8.apps.googleusercontent.com',
  );

  static bool _initialized = false;

  static bool get isConfigured => _serverClientId.isNotEmpty;

  static Future<String> signInAndGetIdToken() async {
    if (_serverClientId.isEmpty) {
      throw const AuthException(
        'GOOGLE_SERVER_CLIENT_ID belum diisi.',
        code: 'google_belum_dikonfigurasi',
      );
    }

    final googleSignIn = GoogleSignIn.instance;

    if (!_initialized) {
      await googleSignIn.initialize(serverClientId: _serverClientId);
      _initialized = true;
    }

    try {
      final account = await googleSignIn.authenticate();
      final idToken = account.authentication.idToken;

      if (idToken == null || idToken.isEmpty) {
        throw const AuthException(
          'Gagal memverifikasi akun Google. Coba lagi.',
          code: 'google_token_kosong',
        );
      }

      return idToken;
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) {
        throw const AuthException('Dibatalkan', code: 'google_dibatalkan');
      }

      throw const AuthException(
        'Login dengan Google gagal. Coba lagi.',
        code: 'google_gagal',
      );
    }
  }

  static Future<void> signOut() async {
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // Abaikan: sesi lokal tetap dihapus oleh AuthApi.logout().
    }
  }
}
