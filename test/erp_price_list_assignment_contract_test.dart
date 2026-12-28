import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String repository;
  late String screen;

  setUpAll(() {
    repository = File('lib/erp/services/erp_price_lists_repository.dart')
        .readAsStringSync();
    screen = File('lib/erp/screens/erp_price_lists_screen.dart')
        .readAsStringSync();
  });

  test('party assignment validates company, active list, and active party', () {
    final start = repository.indexOf('Future<void> assignParty({');
    final end = repository.indexOf('Future<Map<String, dynamic>?> resolvePrice', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final method = repository.substring(start, end);

    expect(method, contains(".eq('company_id', company)"));
    expect(method, contains("list['is_active'] != true"));
    expect(method, contains("party['is_active'] != true"));
    expect(method, contains("party['can_be_customer'] == true"));
    expect(method, contains("party['can_be_supplier'] == true"));
    expect(method, contains("onConflict: 'party_id,price_list_id'"));
  });

  test('sale and purchase price lists can only be assigned to matching party capabilities', () {
    expect(repository, contains("list['price_kind'] == 'sale'"));
    expect(repository, contains("party['can_be_customer'] == true"));
    expect(repository, contains("party['can_be_supplier'] == true"));
  });

  test('price list preview reads the same database fields as the repository', () {
    expect(repository, contains('price_list_code, price_list_name'));
    expect(screen, contains("_s(r['price_list_code'])"));
    expect(screen, contains("_s(r['price_list_name'])"));
    expect(screen, isNot(contains("_s(r['list_code'])")));
  });
}
