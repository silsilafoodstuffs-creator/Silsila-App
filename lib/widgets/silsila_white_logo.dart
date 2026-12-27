import 'package:flutter/material.dart';

/// Khalf's white wordmark, rendered natively to stay crisp at every size.
class SilsilaWhiteLogo extends StatelessWidget {
  const SilsilaWhiteLogo({super.key, this.width, this.height, this.fit = BoxFit.contain});
  final double? width;
  final double? height;
  final BoxFit fit;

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
          Text('خلف', style: TextStyle(fontFamily: 'Tajawal', color: Colors.white, fontSize: 42, fontWeight: FontWeight.w900, height: 1)),
        ],
      ),
    ),
  );
}
