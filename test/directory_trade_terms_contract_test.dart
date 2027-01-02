import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final app = File('lib/main.dart').readAsStringSync();
  final supplierService = File('lib/services/supplier_service.dart').readAsStringSync();
  final commercialTerms = File('supabase/migrations/20261221010000_customer_shipping_commercial_terms.sql').readAsStringSync();
  final scopedDirectory = File('supabase/migrations/20261221020000_customer_shipping_directory_terms.sql').readAsStringSync();
  final customerDirectory = File('supabase/migrations/20261221030000_customer_directory_erp_trade_terms.sql').readAsStringSync();
  final supplierDirectory = File('supabase/migrations/20261221040000_supplier_directory_trade_terms.sql').readAsStringSync();

  test('customer directory exposes classification, location, invoice limits, carton limits, and payment preference', () {
    expect(app, contains('_customerDirectoryDetails(customer)'));
    expect(app, contains("customer['customer_credit_preference']"));
    expect(app, contains("customer['minimum_invoice']"));
    expect(app, contains("customer['maximum_cartons']"));
    expect(app, contains('يرغب في الآجل البسيط'));
    expect(app, contains('rating_profile_id'));
  });

  test('shipping directory exposes geographic scope, limits, and pricing method', () {
    expect(app, contains('_shippingDirectoryDetails(company)'));
    expect(app, contains("company['pricing_method']"));
    expect(app, contains("company['minimum_cartons']"));
    expect(app, contains('حسب القيمة'));
    expect(app, contains('قيمة ثابتة للمنطقة'));
  });

  test('catalog shows only the saved major-to-minor unit chain beside the item', () {
    expect(app, contains('final majorUnit = product.unit.trim()'));
    expect(app, contains('_catalogUnitChain(product)'));
    expect(app, contains(r"label += '=$count$nextName'"));
    expect(app, contains(r"'$unitName=$count×$nextName'"));
    expect(app, isNot(contains('وحدة صغرى')));
  });

  test('supplier service requests the added commercial terms', () {
    expect(supplierService, contains('minimum_cartons, maximum_cartons'));
    expect(supplierService, contains('price_policy, accepts_negotiation, rating_profile_id'));
  });

  test('trade-term migrations are additive and preserve existing records', () {
    expect(commercialTerms, contains('add column if not exists minimum_cartons'));
    expect(commercialTerms, contains('admin_save_shipping_company_with_terms'));
    expect(scopedDirectory, contains('supplier_app_customer_directory'));
    expect(customerDirectory, contains('left join lateral'));
    for (final sql in [commercialTerms, scopedDirectory, customerDirectory]) {
      expect(sql.toLowerCase(), isNot(contains('delete from')));
      expect(sql.toLowerCase(), isNot(contains('drop policy')));
      expect(sql.toLowerCase(), isNot(contains('alter table auth.')));
    }
  });
  test('cart offers supplier-specific checkout without clearing other suppliers, plus full-cart checkout', () {
    expect(app, contains("label: const Text('متابعة طلب')"));
    expect(app, contains("child: const Text('متابعة كل الطلبات')"));
    expect(app, contains('cart.remove(entry.key)'));
    expect(app, contains('cart.clear(); cartProducts.clear();'));
  });

  test('supplier commercial terms stay behind the invoker-secured public directory view', () {
    expect(supplierDirectory, contains('with (security_invoker = true)'));
    expect(supplierDirectory, contains('grant select (minimum_invoice, maximum_invoice, minimum_cartons, maximum_cartons)'));
    expect(supplierDirectory, contains('grant select (price_policy)'));
    expect(supplierDirectory, contains('left join public.supplier_details sd'));
    expect(supplierDirectory, contains('sd.is_active is null or sd.is_active = true'));
    expect(supplierDirectory, contains("where p.role = 'supplier'"));
    expect(supplierDirectory, contains("p.account_status = any"));
  });

}
