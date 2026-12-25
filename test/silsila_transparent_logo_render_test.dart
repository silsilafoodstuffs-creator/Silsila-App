import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:silsila_app/widgets/silsila_transparent_logo.dart';

void main() {
  testWidgets('transparent brand logo decodes and renders without image errors', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          backgroundColor: Color(0xFF3E007D),
          body: Center(
            child: SilsilaTransparentLogo(width: 260, height: 180),
          ),
        ),
      ),
    );

    // Allow the asset read, pixel conversion and PNG image decode to finish.
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(tester.takeException(), isNull);
    expect(find.byType(SilsilaTransparentLogo), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
  });
}
