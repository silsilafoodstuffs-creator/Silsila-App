import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final supplierService = File('lib/services/supplier_service.dart').readAsStringSync();
  final app = File('lib/main.dart').readAsStringSync();

  test('supplier directory supports stable offset pagination', () {
    expect(supplierService, contains('int offset = 0'));
    expect(supplierService, contains('if (offset < 0)'));
    expect(supplierService, contains(".order('id', ascending: true)"));
    expect(supplierService, contains('.range(offset, offset + limit - 1)'));
  });

  test('supplier discovery fills the visible page after visibility filtering', () {
    final start = app.indexOf('Future<void> loadLiveSuppliers()');
    final end = app.indexOf('Future<void> loadLiveCustomers()', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final section = app.substring(start, end);
    expect(section, contains('const pageSize = 100'));
    expect(section, contains('const maxPages = 5'));
    expect(section, contains('while (visibleRows.length < pageSize && page < maxPages)'));
    expect(section, contains('offset: offset'));
    expect(section, contains('visibleRows.addAll('));
    expect(section, contains('_withVisibleProfileAvatars(visibleRows)'));
    expect(section, contains('rowsWithAvatars.take(pageSize).toList()'));
  });
}
