import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String source;

  setUpAll(() {
    source = File('lib/erp/screens/erp_customer_shortages_screen.dart')
        .readAsStringSync();
  });

  test('closed and cancelled customer shortages cannot be deleted', () {
    final start = source.indexOf('Future<void> _delete(Map<String, dynamic> row)');
    final end = source.indexOf('Future<void> _exportCsv()', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final deletion = source.substring(start, end);

    expect(deletion, contains("!['open', 'partial'].contains(status)"));
    expect(deletion, contains(".inFilter('status', ['open', 'partial'])"));
    expect(deletion, contains(".select('id')"));
    expect(deletion, contains('deleted.isEmpty'));
    expect(deletion, contains('السجلات المغلقة والملغاة محفوظة'));
  });
}
