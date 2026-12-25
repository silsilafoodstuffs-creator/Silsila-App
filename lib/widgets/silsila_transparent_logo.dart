import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Displays the original Silsila artwork without its square purple source
/// canvas. The visible logo is cropped, then encoded as PNG before Image.memory
/// receives it (Image.memory cannot decode raw RGBA pixel buffers).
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
      final width = sourceImage.width;
      final height = sourceImage.height;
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
      var minX = width;
      var minY = height;
      var maxX = -1;
      var maxY = -1;

      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          final i = (y * width + x) * 4;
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

          if (pixels[i + 3] > 12) {
            if (x < minX) minX = x;
            if (x > maxX) maxX = x;
            if (y < minY) minY = y;
            if (y > maxY) maxY = y;
          }
        }
      }

      if (maxX < minX || maxY < minY) return original;

      // The source artwork is a square canvas with the actual logo occupying
      // only its center. Crop transparent margins so it appears large and
      // legible in the intro instead of becoming a tiny mark.
      final padding = math.max(8, (math.min(width, height) * 0.018).round()).toInt();
      final left = math.max(0, minX - padding).toInt();
      final top = math.max(0, minY - padding).toInt();
      final right = math.min(width - 1, maxX + padding).toInt();
      final bottom = math.min(height - 1, maxY + padding).toInt();
      final croppedWidth = right - left + 1;
      final croppedHeight = bottom - top + 1;
      final cropped = Uint8List(croppedWidth * croppedHeight * 4);

      for (var y = 0; y < croppedHeight; y++) {
        final sourceStart = ((top + y) * width + left) * 4;
        final targetStart = y * croppedWidth * 4;
        cropped.setRange(
          targetStart,
          targetStart + croppedWidth * 4,
          pixels,
          sourceStart,
        );
      }

      // Re-encode to PNG: raw RGBA is not a valid Image.memory payload.
      transparentImage = await _decodeRgba(
        cropped,
        croppedWidth,
        croppedHeight,
      );
      final png = await transparentImage.toByteData(
        format: ui.ImageByteFormat.png,
      );
      if (png == null) return original;
      return Uint8List.fromList(
        png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
      );
    } catch (_) {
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
