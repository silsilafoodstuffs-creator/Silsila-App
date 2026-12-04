import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final mainSource = File('lib/main.dart').readAsStringSync();
  final supplierService = File('lib/services/supplier_service.dart').readAsStringSync();
  final migration = File('supabase/migrations/20261204032947_publish_approved_erp_suppliers_to_marketplace.sql').readAsStringSync();
  final partiesScreen = File('lib/erp/screens/erp_parties_screen.dart').readAsStringSync();

  test('Marketplace merges only explicitly published ERP suppliers into the selected activity', () {
    expect(supplierService, contains("from('erp_supplier_public_directory')"));
    expect(supplierService, contains("required String activityCode"));
    expect(supplierService, contains("query = query.eq('activity_code', cleanActivityCode)"));
    expect(mainSource, contains('getPublicErpSuppliers('));
    expect(mainSource, contains("'source': 'erp'"));
    expect(mainSource, contains("if (supplier['source'] == 'erp')"));
    expect(mainSource, contains('Load activity-scoped suppliers only after the new activity code is ready.'));
    expect(mainSource, contains('supplier[\'party_code\']'));
  });

  test('ERP supplier master data controls explicit app visibility and activity', () {
    expect(partiesScreen, contains('show_in_app,activity_code'));
    expect(partiesScreen, contains("payload['show_in_app'] = showInApp"));
    expect(partiesScreen, contains("payload['activity_code'] = showInApp ? selectedActivityCode : null"));
    expect(partiesScreen, contains('عرض المورد في التطبيق'));
    expect(partiesScreen, contains('نشاط الظهور في التطبيق'));
    expect(partiesScreen, contains("'business_classification':kind=='supplier'"));
    expect(partiesScreen, isNot(contains('party_name_en')));
    expect(partiesScreen, contains("'business_classification':kind=='supplier'"));
    expect(partiesScreen, isNot(contains('party_name_en')));
  });

  test('Public ERP supplier view publishes minimal fields behind explicit approval', () {
    expect(migration, contains('show_in_app boolean not null default false'));
    expect(migration, contains('p.show_in_app = true'));
    expect(migration, contains('p.is_active = true'));
    expect(migration, contains('p.is_demo_data = false'));
    expect(migration, contains("p.party_kind in ('supplier','both')"));
    expect(migration, isNot(contains('p.phone')));
    expect(migration, isNot(contains('p.address')));
    expect(migration, contains('grant select on public.erp_supplier_public_directory to anon, authenticated'));
  });
}
