import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('bottom navigation uses accessible touch targets and readable labels', () {
    final source = File('lib/main.dart').readAsStringSync();
    final start = source.indexOf('Widget _quickTask(');
    final end = source.indexOf('\n  void _loadFavoritesScreenData()', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final navigation = source.substring(start, end);

    expect(navigation, contains('BoxConstraints(minHeight: 64)'));
    expect(navigation, contains('width: 44'));
    expect(navigation, contains('height: 44'));
    expect(navigation, contains('fontSize: 11'));
    expect(navigation, contains('fontSize: 9'));
  });

  test('bottom navigation keeps all six existing destinations in their order', () {
    final source = File('lib/main.dart').readAsStringSync();
    final start = source.indexOf('bottomNavigationBar: SafeArea(');
    final end = source.indexOf('void _loadFavoritesScreenData()', start);
    final navigation = source.substring(start, end);

    final labels = <String>[
      "'العروض'",
      "'سوق التجار'",
      "'القصص'",
      "'الرئيسية'",
      "'السلة'",
      "'المفضلة'",
    ];
    var previous = -1;
    for (final label in labels) {
      final index = navigation.indexOf(label);
      expect(index, greaterThan(previous), reason: '$label must retain its position');
      previous = index;
    }
  });
}
