import 'dart:convert';

import 'package:flutter/material.dart';

/// Gambar yang menerima URL http(s), data URI, atau string base64 mentah.
/// Kalau sumber tidak valid, tampilkan kotak fallback.
class SafeImage extends StatelessWidget {
  const SafeImage({
    super.key,
    this.src,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.fallback = 'Foto tidak tersedia',
    this.borderRadius,
  });

  final String? src;
  final double? width;
  final double? height;
  final BoxFit fit;
  final String fallback;
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    Widget child = _build(context);
    if (borderRadius != null) {
      child = ClipRRect(borderRadius: borderRadius!, child: child);
    }
    return child;
  }

  Widget _build(BuildContext context) {
    final raw = (src ?? '').trim();
    if (raw.isEmpty) return _fallback(context);

    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      return Image.network(
        raw,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, _, _) => _fallback(context),
      );
    }

    try {
      var b64 = raw;
      if (b64.contains(',')) b64 = b64.substring(b64.indexOf(',') + 1);
      final bytes = base64Decode(b64);
      return Image.memory(
        bytes,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, _, _) => _fallback(context),
      );
    } catch (_) {
      return _fallback(context);
    }
  }

  Widget _fallback(BuildContext context) {
    return Container(
      width: width,
      height: height ?? 100,
      padding: const EdgeInsets.all(12),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFFE9EDF5),
        borderRadius: borderRadius ?? BorderRadius.circular(10),
      ),
      child: Text(
        fallback,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 11, color: Color(0xFF6B7280)),
      ),
    );
  }
}
