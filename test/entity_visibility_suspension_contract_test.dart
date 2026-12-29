import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final app = File('lib/main.dart').readAsStringSync();
  final delivery = File('lib/services/delivery_service.dart').readAsStringSync();
  final products = File('lib/services/product_service.dart').readAsStringSync();
  final migration = File('supabase/migrations/20261221140000_party_app_visibility_and_suspension.sql').readAsStringSync();

  test('supplier and customer profiles require approval, app visibility, and no active suspension', () {
    expect(app, contains("Future<Set<String>> _visibleAppProfileIds"));
    expect(app, contains(".inFilter('account_status'"));
    expect(app, contains(".eq('show_in_app', true)"));
    expect(app, contains("is_suspended.eq.false,suspension_ends_at.lte."));
    expect(app, contains('liveSuppliers = rowsWithAvatars.take(pageSize).toList()'));
    expect(app, contains('final visibleProfileIds = await _visibleAppProfileIds(profileIds)'));
    expect(app, contains('if (profileIds.contains(supplierId))'));
    expect(app, contains('if (database!.auth.currentUser == null)'));
    expect(app, isNot(contains('displayedSupplierIds.contains(supplierId)')));
    final supplierLoaderStart = app.indexOf('Future<void> loadLiveSuppliers()');
    final supplierLoaderEnd = app.indexOf('Future<void> loadLiveCustomers()', supplierLoaderStart);
    final supplierLoader = app.substring(supplierLoaderStart, supplierLoaderEnd);
    expect(supplierLoader, isNot(contains('activityType: activity')));
    expect(app, contains("if (!_productsLoaded)"));
    expect(app, contains('_withVisibleProfileAvatars(visibleRows)'));
    expect(app, contains('liveCustomers = loadedRows'));
    expect(app, contains('Legacy profiles may store activity_type as ACT001'));
    expect(app, contains('.range(offset, offset + pageSize - 1)'));
    final customerLoaderStart = app.indexOf('Future<void> loadLiveCustomers()');
    final customerLoaderEnd = app.indexOf('Future<void> loadLiveShippingCompanies()', customerLoaderStart);
    final customerLoader = app.substring(customerLoaderStart, customerLoaderEnd);
    expect(customerLoader, isNot(contains(".eq('activity_type', activity)")));
  });

  test('shipping companies require active status, app visibility, and no active suspension', () {
    expect(delivery, contains(".eq('is_active', true)"));
    expect(delivery, contains(".eq('show_in_app', true)"));
    expect(delivery, contains("is_suspended.eq.false,suspension_ends_at.lte."));
  });

  test('items remain available when at least one active company warehouse permits sale', () {
    expect(products, contains("from('erp_item_warehouse_settings')"));
    expect(products, contains("'stop_sale'"));
    expect(products, contains('stoppedByItem[itemId]?.intersection(companyWarehouses)'));
    expect(products, contains('companyWarehouses.length'));
    expect(products, contains('rawItems.removeWhere'));
    expect(products, contains('Warehouse visibility is supplementary metadata.'));
  });

  test('availability migration is additive and leaves RLS and Auth unchanged', () {
    expect(migration, contains('ADD COLUMN IF NOT EXISTS show_in_app'));
    expect(migration, contains('ADD COLUMN IF NOT EXISTS is_suspended'));
    expect(migration, contains('ADD COLUMN IF NOT EXISTS suspension_ends_at'));
    expect(migration.toLowerCase(), isNot(contains('drop policy')));
    expect(migration.toLowerCase(), isNot(contains('alter table auth.')));
    expect(migration.toLowerCase(), isNot(contains('delete from')));
  });
}
