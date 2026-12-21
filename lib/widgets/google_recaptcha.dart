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
  double? _tinggiAdaptif;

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
        case 'height':
          final tinggi = double.tryParse(data['height']?.toString() ?? '');
          if (tinggi != null && mounted) {
            final batasAtas = MediaQuery.of(context).size.height * 0.8;
            final baru = tinggi.clamp(widget.height, batasAtas).toDouble();
            if (_tinggiAdaptif == null || (baru - _tinggiAdaptif!).abs() > 1) {
              setState(() => _tinggiAdaptif = baru);
            }
          }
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
          if (typeof petengUkur === 'function') {
            setTimeout(petengUkur, 150);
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
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<style>
  html, body {
    margin: 0;
    padding: 0;
    background: transparent;
    width: 100%;
    overflow-x: hidden;
    overflow-y: auto;
    -webkit-overflow-scrolling: touch;
  }
  #captcha-host {
    position: relative;
    width: 100%;
    min-height: 78px;
  }
  .g-recaptcha {
    position: absolute;
    top: 0;
    left: 0;
    transform-origin: top left;
  }
</style>
<script>
  var petengTinggiTerakhir = 0;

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

  // Menyesuaikan lebar iframe reCAPTCHA (checkbox 304px atau tantangan gambar
  // yang lebih lebar) dengan lebar layar, lalu melaporkan tinggi hasil
  // skalanya ke Flutter supaya WebView tidak memotong tantangan.
  function petengUkur() {
    var el = document.querySelector('.g-recaptcha');
    var host = document.getElementById('captcha-host');
    if (!el || !host) return;

    var iframe = el.querySelector('iframe');
    var lebarAsli = (iframe && iframe.offsetWidth) || el.offsetWidth || 0;
    var tinggiAsli = (iframe && iframe.offsetHeight) || el.offsetHeight || 0;
    if (!lebarAsli || !tinggiAsli) return;

    var lebarLayar = document.documentElement.clientWidth || window.innerWidth;
    var skala = Math.min(1, lebarLayar / lebarAsli);
    var tinggiTampil = Math.ceil(tinggiAsli * skala);

    el.style.transform = 'scale(' + skala + ')';
    el.style.left = Math.max(0, (lebarLayar - lebarAsli * skala) / 2) + 'px';
    host.style.height = tinggiTampil + 'px';

    if (tinggiTampil !== petengTinggiTerakhir) {
      petengTinggiTerakhir = tinggiTampil;
      petengSend({ type: 'height', height: tinggiTampil });
    }
  }

  window.addEventListener('resize', petengUkur);
  window.addEventListener('orientationchange', function () {
    setTimeout(petengUkur, 200);
  });
  // Google mengubah ukuran iframe saat tantangan gambar dibuka/ditutup.
  setInterval(petengUkur, 250);
</script>
<script src="https://www.google.com/recaptcha/api.js?hl=id" async defer></script>
</head>
<body>
  <div id="captcha-host">
    <div class="g-recaptcha"
         data-sitekey="$siteKey"
         data-callback="petengRecaptchaSuccess"
         data-expired-callback="petengRecaptchaExpired"
         data-error-callback="petengRecaptchaError"></div>
  </div>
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
      height: _tinggiAdaptif ?? widget.height,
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
