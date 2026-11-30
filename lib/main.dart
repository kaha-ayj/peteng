import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import 'pages/splash_screen.dart';
import 'services/push_notifikasi.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppThemeController.instance.load();
  await PushNotifikasi.init();

  // Handler background harus didaftarkan sebelum runApp. Notifikasi dengan
  // payload `notification` tetap tampil otomatis; handler hanya menyimpan
  // riwayat agar lonceng di Home punya data.
  try {
    FirebaseMessaging.onBackgroundMessage(PushNotifikasi.pesanLatarBelakang);
  } catch (e) {
    debugPrint('PushNotifikasi: gagal mendaftarkan handler background ($e)');
  }

  runApp(const PetengApp());
}

class PetengApp extends StatelessWidget {
  const PetengApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppThemeController.instance,
      builder: (context, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          navigatorKey: PushNotifikasi.navigatorKey,
          theme: buildAppTheme(Brightness.light),
          darkTheme: buildAppTheme(Brightness.dark),
          themeMode: AppThemeController.instance.mode,
          home: const SplashScreen(),
        );
      },
    );
  }
}
