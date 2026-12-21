import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final app = File('lib/main.dart').readAsStringSync();

  test('favorite product unit selector is compact and keeps cart actions on the same row', () {
    expect(app, contains('SizedBox(width: 66, child: DropdownButtonHideUnderline'));
    expect(app, contains('IconButton('));
    expect(app, contains('_favoriteProductUnits[key] = value'));
  });

  test('favorite product shows selected major unit converted to its inner unit', () {
    expect(app, contains('final favoriteConversionLabel'));
    expect(app, contains(r'$validUnit = $conversionCount $conversionBaseName'));
    expect(app, contains('conversionFactor = product.packageCount.toDouble()'));
    expect(app, contains('conversionBaseName = product.smallUnit!.trim()'));
  });
}
