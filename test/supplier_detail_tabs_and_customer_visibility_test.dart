import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String mainSource;
  late String erpPartiesSource;

  setUpAll(() {
    mainSource = File('lib/main.dart').readAsStringSync();
    erpPartiesSource = File('lib/erp/screens/erp_parties_screen.dart').readAsStringSync();
  });

  test('supplier details are separated into data, items and customers tabs', () {
    final start = mainSource.indexOf('class _SupplierDetailScreenState');
    final end = mainSource.indexOf('class SupplierProductsScreen', start);
    final section = mainSource.substring(start, end);
    expect(section, contains('DefaultTabController('));
    expect(section, contains("text: 'بياناته'"));
    expect(section, contains("text: 'أصنافه'"));
    expect(section, contains("text: 'عملاؤه'"));
    expect(section, contains("from('supplier_app_customer_directory')"));
    expect(section, contains("from('erp_supplier_marketplace_offers')"));
  });

  test('supplier account customer directory is scoped by supplier and registered customer profile', () {
    final start = mainSource.indexOf('Future<void> loadLiveCustomers()');
    final end = mainSource.indexOf('Future<void> loadLiveShippingCompanies()', start);
    final section = mainSource.substring(start, end);
    expect(section, contains("currentProfile?['role'] == 'supplier'"));
    expect(section, contains("from('supplier_app_customer_directory')"));
    expect(section, contains(".eq('supplier_id', userId!)"));
    expect(section, contains("from('customer_directory')"));
  });

  test('ERP customer editor links registered profiles and distinguishes general customers', () {
    expect(erpPartiesSource, contains("'linked_profile_id'"));
    expect(erpPartiesSource, contains('حساب العميل المسجل في التطبيق'));
    expect(erpPartiesSource, contains('مسجل في التطبيق'));
    expect(erpPartiesSource, contains('غير مسجل في التطبيق'));
    expect(erpPartiesSource, contains('supplier_profile_id'));
    expect(erpPartiesSource, contains('عميل عام'));
    expect(erpPartiesSource, contains('تحديد الموردين'));
  });

  test('active bottom navigation marker is a fixed circle rather than an elongated capsule', () {
    final start = mainSource.indexOf('Widget _quickTask(');
    final end = mainSource.indexOf('Widget _browseModeOption', start);
    final section = mainSource.substring(start, end);
    expect(section, contains('width: 44'));
    expect(section, contains('height: 44'));
    expect(section, contains('shape: BoxShape.circle'));
    expect(section, isNot(contains('borderRadius: BorderRadius.circular(30),\n                    gradient:')));
  });
}
