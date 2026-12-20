import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'package:peteng/theme/app_theme.dart';

/// Widget Google reCAPTCHA v2 ("I'm not a robot") yang dirender di WebView.
///
/// Halaman HTML dimuat dengan [baseUrl] milik domain yang sudah terdaftar di
/// Google reCAPTCHA dan diizinkan backend (`RECAPTCHA_ALLOWED_HOSTNAMES`).
/// Token dikirim balik ke Flutter lewat JavaScript channel `CaptchaChannel`.
class GoogleRecaptchaView extends StatefulWidget {
  const GoogleRecaptchaView({
    super.key,
    required this.siteKey,
    required this.baseUrl,
    required this.onToken,
    required this.onExpired,
    required this.onError,
    this.height = 78,
  });

  final String siteKey;
  final String baseUrl;
  final ValueChanged<String> onToken;
  final VoidCallback onExpired;
  final ValueChanged<String> onError;
  final double height;

  @override
  State<GoogleRecaptchaView> createState() => GoogleRecaptchaState();
}

class GoogleRecaptchaState extends State<GoogleRecaptchaView> {
  WebViewController? _controller;
  bool _unsupported = false;

  bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();

    if (!_supported) {
      _unsupported = true;

      // Jangan panggil callback induk saat build masih berjalan.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        widget.onError(
          'Google reCAPTCHA hanya tersedia di Android/iOS. '
          'Jalankan aplikasi di HP atau emulator Android.',
        );
      });
      return;
    }

    _setup();
  }

  Future<void> _setup() async {
    try {
      final controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.transparent)
        ..addJavaScriptChannel(
          'CaptchaChannel',
          onMessageReceived: _handleMessage,
        )
        ..setNavigationDelegate(
          NavigationDelegate(
            onWebResourceError: (error) {
              if (error.isForMainFrame == false) return;
              if (!mounted) return;
              widget.onError(
                'Gagal memuat Google reCAPTCHA. Periksa koneksi internet.',
              );
            },
          ),
        );

      await controller.loadHtmlString(_buildHtml(), baseUrl: widget.baseUrl);

      if (!mounted) return;
      setState(() => _controller = controller);
    } catch (_) {
      if (!mounted) return;
      widget.onError('Gagal memuat Google reCAPTCHA. Coba lagi.');
    }
  }

  void _handleMessage(JavaScriptMessage message) {
    try {
      final data = jsonDecode(message.message);

      if (data is! Map) return;

      switch (data['type']) {
        case 'token':
          final token = data['token']?.toString().trim() ?? '';
          if (token.isNotEmpty) widget.onToken(token);
        case 'expired':
          widget.onExpired();
        case 'error':
          widget.onError(
            'Terjadi kesalahan pada widget Google reCAPTCHA. Silakan coba lagi.',
          );
      }
    } catch (_) {
      // Abaikan pesan yang bukan JSON dari halaman captcha.
    }
  }

  /// Reset widget supaya pengguna bisa mencentang ulang setelah percobaan.
  Future<void> reset() async {
    final controller = _controller;

    if (controller == null) return;

    try {
      await controller.runJavaScript('''
        try {
          if (window.grecaptcha && typeof grecaptcha.reset === 'function') {
            grecaptcha.reset();
          }
        } catch (e) {}
      ''');
    } catch (_) {
      // Abaikan bila widget belum selesai dirender.
    }
  }

  String _buildHtml() {
    final siteKey = const HtmlEscape().convert(widget.siteKey);

    return '''
<!DOCTYPE html>
<html lang="id">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
<style>
  html, body {
    margin: 0;
    padding: 0;
    background: transparent;
    height: 100%;
  }
  body {
    display: flex;
    align-items: center;
    justify-content: center;
    overflow: hidden;
  }
  .g-recaptcha {
    transform: scale(0.92);
    transform-origin: center;
  }
</style>
<script>
  function petengSend(payload) {
    try { CaptchaChannel.postMessage(JSON.stringify(payload)); } catch (e) {}
  }
  function petengRecaptchaSuccess(token) {
    petengSend({ type: 'token', token: token || '' });
  }
  function petengRecaptchaExpired() {
    petengSend({ type: 'expired' });
  }
  function petengRecaptchaError() {
    petengSend({ type: 'error' });
  }
</script>
<script src="https://www.google.com/recaptcha/api.js?hl=id" async defer></script>
</head>
<body>
  <div class="g-recaptcha"
       data-sitekey="$siteKey"
       data-callback="petengRecaptchaSuccess"
       data-expired-callback="petengRecaptchaExpired"
       data-error-callback="petengRecaptchaError"></div>
</body>
</html>
''';
  }

  @override
  Widget build(BuildContext context) {
    if (_unsupported) {
      return SizedBox(
        height: widget.height,
        child: Center(
          child: Text(
            'Google reCAPTCHA tidak tersedia di perangkat ini.',
            style: GoogleFonts.poppins(fontSize: 11, color: AppColors.muted),
          ),
        ),
      );
    }

    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: _controller == null
          ? Center(
              child: Text(
                'Memuat Google reCAPTCHA…',
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  color: AppColors.muted,
                ),
              ),
            )
          : ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: WebViewWidget(controller: _controller!),
            ),
    );
  }
}
