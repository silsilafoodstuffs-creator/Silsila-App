import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String source;

  setUpAll(() {
    source = File('lib/erp/screens/erp_sales_fulfillment_screen.dart')
        .readAsStringSync();
  });

  test('fulfillment edit changes operational fields, not the central document number', () {
    final start = source.indexOf('Future<void> _quickEdit() async');
    final end = source.indexOf('Future<void> _quickDelete() async', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final edit = source.substring(start, end);

    expect(edit, contains("_s(r['status']) == 'draft'"));
    expect(edit, contains("'weight_kg': parsedWeight"));
    expect(edit, contains("'load_kg': parsedLoad"));
    expect(edit, contains("'notes':"));
    expect(edit, contains(".eq('status', 'draft')"));
    expect(edit, isNot(contains("'manual_number':")));
    expect(edit, contains(".maybeSingle()"));
  });

  test('fulfillment deletion is restricted to draft documents and verifies affected rows', () {
    final start = source.indexOf('Future<void> _quickDelete() async');
    final end = source.indexOf('Widget _quickTask(', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final deletion = source.substring(start, end);

    expect(deletion, contains("_s(r['status']) == 'draft'"));
    expect(deletion, contains(".eq('status', 'draft')"));
    expect(deletion, contains(".select('id')"));
    expect(deletion, contains('deleted.isEmpty'));
    expect(deletion, contains('لم يتم حذف أي إذن مكتمل'));
  });
}
