import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Displays the original Silsila logo with its purple source canvas removed.
/// The processed pixels are re-encoded as PNG before being passed to
/// Image.memory (which requires an encoded image, not raw RGBA pixel bytes).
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

  static Future<Uint8List?>? _transparentPng;

  static Future<ui.Image> _decodeRgba(
    Uint8List pixels,
    int width,
    int height,
  ) {
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      width,
      height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }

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
    ui.Image? sourceImage;
    ui.Image? transparentImage;
    try {
      codec = await ui.instantiateImageCodec(original);
      sourceImage = (await codec.getNextFrame()).image;
      final data = await sourceImage.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (data == null) return original;

      final pixels = Uint8List.fromList(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );

      // Remove the exact #3E007D source canvas and recover antialiased edges.
      const bgR = 62.0;
      const bgG = 0.0;
      const bgB = 125.0;
      const maxR = 193.0;
      const maxG = 255.0;
      const maxB = 130.0;

      for (var i = 0; i + 3 < pixels.length; i += 4) {
        final r = pixels[i].toDouble();
        final g = pixels[i + 1].toDouble();
        final b = pixels[i + 2].toDouble();
        final coverage = math.max(
          (r - bgR).abs() / maxR,
          math.max(g / maxG, (b - bgB).abs() / maxB),
        ).clamp(0.0, 1.0);

        if (coverage < 0.035) {
          pixels[i + 3] = 0;
          continue;
        }

        pixels[i] = ((r - bgR * (1 - coverage)) / coverage)
            .round()
            .clamp(0, 255)
            .toInt();
        pixels[i + 1] = (g / coverage).round().clamp(0, 255).toInt();
        pixels[i + 2] = ((b - bgB * (1 - coverage)) / coverage)
            .round()
            .clamp(0, 255)
            .toInt();
        pixels[i + 3] = (pixels[i + 3] * coverage)
            .round()
            .clamp(0, 255)
            .toInt();
      }

      // Image.memory cannot decode raw RGBA bytes. Convert them back into a
      // valid PNG so the logo reliably renders on Android and Flutter Web.
      transparentImage = await _decodeRgba(
        pixels,
        sourceImage.width,
        sourceImage.height,
      );
      final png = await transparentImage.toByteData(
        format: ui.ImageByteFormat.png,
      );
      if (png == null) return original;
      return Uint8List.fromList(
        png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
      );
    } catch (_) {
      // Keep the original valid PNG as a safe fallback if pixel conversion
      // is unavailable on a particular platform.
      return original;
    } finally {
      transparentImage?.dispose();
      sourceImage?.dispose();
      codec?.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    _transparentPng ??= _loadTransparentVariant();
    return FutureBuilder<Uint8List?>(
      future: _transparentPng,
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
        return Image.memory(
          bytes,
          width: width,
          height: height,
          fit: fit,
          errorBuilder: errorBuilder,
        );
      },
    );
  }
}
