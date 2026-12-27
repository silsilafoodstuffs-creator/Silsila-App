import 'package:flutter/material.dart';

/// Khalf's transparent wordmark for light surfaces.
class SilsilaTransparentLogo extends StatelessWidget {
  const SilsilaTransparentLogo({super.key, this.width, this.height, this.fit = BoxFit.contain, this.errorBuilder});
  final double? width;
  final double? height;
  final BoxFit fit;
  final ImageErrorWidgetBuilder? errorBuilder;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: height,
    child: FittedBox(
      fit: fit,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: const [
          Icon(Icons.shopping_cart_rounded, color: Color(0xFFFF9F0A), size: 34),
          SizedBox(width: 5),
          Text('خلف', style: TextStyle(fontFamily: 'Tajawal', color: Color(0xFF4B078B), fontSize: 42, fontWeight: FontWeight.w900, height: 1)),
        ],
      ),
    ),
  );
}
