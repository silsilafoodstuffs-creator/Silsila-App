import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final app = File('lib/main.dart').readAsStringSync();
  final theme = File('lib/core/app_theme.dart').readAsStringSync();

  test('home activity selector is wider and supports complete two-line names', () {
    expect(app, contains('maxWidth: 196'));
    expect(app, contains('AlignmentDirectional.centerEnd'));
    expect(app, contains('maxLines: 2, softWrap: true'));
    expect(app, contains('overflow: TextOverflow.visible'));
  });

  test('application typography uses Tajawal instead of Kufam outside brand artwork', () {
    expect(app, contains("fontFamily: 'Tajawal'"));
    expect(theme, isNot(contains("fontFamily: 'Kufam'")));
    expect(theme, contains("fontFamily: 'Tajawal'"));
  });

  test('checkboxes use compact tap and visual dimensions', () {
    expect(theme, contains('materialTapTargetSize: MaterialTapTargetSize.shrinkWrap'));
    expect(theme, contains('VisualDensity(horizontal: -3, vertical: -3)'));
    expect(theme, contains('splashRadius: 12'));
  });
}
