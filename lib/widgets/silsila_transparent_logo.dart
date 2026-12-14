import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Shows the original Silsila artwork without its solid purple image canvas.
/// The purple pixels become transparent and their antialiased edge colors are
/// reconstructed, so the welcome-screen gradient remains continuous behind it.
class SilsilaTransparentLogo extends StatelessWidget {
  const SilsilaTransparentLogo({
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.errorBuilder,
  });

  final double? width;
  final double? height;
  final BoxFit fit;
  final ImageErrorWidgetBuilder? errorBuilder;

  static Future<Uint8List?>? _transparentBytes;

  static Future<Uint8List?> _loadTransparentVariant() async {
    ByteData source;
    try {
      source = await rootBundle.load('assets/images/silsila_logo.png');
    } catch (_) {
      return null;
    }

    final original = Uint8List.fromList(
      source.buffer.asUint8List(source.offsetInBytes, source.lengthInBytes),
    );
    ui.Codec? codec;
    ui.Image? image;
    try {
      codec = await ui.instantiateImageCodec(original);
      image = (await codec.getNextFrame()).image;
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) return original;

      final bytes = Uint8List.fromList(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );

      // Exact source-canvas color: #3E007D. Normalize each channel by its
      // maximum possible distance from this background to estimate coverage.
      const bgR = 62.0;
      const bgG = 0.0;
      const bgB = 125.0;
      const maxR = 193.0;
      const maxG = 255.0;
      const maxB = 130.0;
      for (var i = 0; i + 3 < bytes.length; i += 4) {
        final r = bytes[i].toDouble();
        final g = bytes[i + 1].toDouble();
        final b = bytes[i + 2].toDouble();
        final coverage = math.max(
          (r - bgR).abs() / maxR,
          math.max(g / maxG, (b - bgB).abs() / maxB),
        ).clamp(0.0, 1.0);

        if (coverage < 0.035) {
          bytes[i + 3] = 0;
          continue;
        }

        // Remove the purple matte from partially covered edge pixels.
        bytes[i] = ((r - bgR * (1 - coverage)) / coverage)
            .round().clamp(0, 255).toInt();
        bytes[i + 1] = (g / coverage).round().clamp(0, 255).toInt();
        bytes[i + 2] = ((b - bgB * (1 - coverage)) / coverage)
            .round().clamp(0, 255).toInt();
        bytes[i + 3] = (bytes[i + 3] * coverage).round().clamp(0, 255).toInt();
      }
      return bytes;
    } catch (_) {
      return original;
    } finally {
      image?.dispose();
      codec?.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    _transparentBytes ??= _loadTransparentVariant();
    return FutureBuilder<Uint8List?>(
      future: _transparentBytes,
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (bytes == null) {
          return Image.asset(
            'assets/images/silsila_logo.png',
            width: width,
            height: height,
            fit: fit,
            errorBuilder: errorBuilder,
          );
        }
        return Image.memory(bytes, width: width, height: height, fit: fit, errorBuilder: errorBuilder);
      },
    );
  }
}
