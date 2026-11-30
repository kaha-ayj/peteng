import 'package:flutter/material.dart';

import 'pages/splash_screen.dart';
import 'services/push_notifikasi.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppThemeController.instance.load();
  await PushNotifikasi.init();
  runApp(const PetengApp());
  WidgetsBinding.instance.addPostFrameCallback(
    (_) => PushNotifikasi.bukaTertunda(),
  );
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
