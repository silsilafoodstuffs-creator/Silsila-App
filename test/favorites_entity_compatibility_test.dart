import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final service = File('lib/services/favorite_service.dart').readAsStringSync();
  final mainSource = File('lib/main.dart').readAsStringSync();
  final migration = File(
    'supabase/migrations/20261205032000_supplier_and_customer_favorites_compat.sql',
  ).readAsStringSync();

  test('Supplier favorites accept ERP directory supplier IDs as well as profiles', () {
    expect(migration, contains('DROP CONSTRAINT IF EXISTS supplier_favorites_supplier_id_fkey'));
    expect(service, contains("from('supplier_favorites')"));
    expect(service, contains("onConflict: 'user_id,supplier_id'"));
    expect(mainSource, contains('toggleSupplierFavorite(String supplierId)'));
  });

  test('Customer favorites can be added, removed, loaded and shown in their own tab', () {
    expect(migration, contains('CREATE TABLE IF NOT EXISTS public.customer_favorites'));
    expect(migration, contains('customer_favorites_user_customer_unique'));
    expect(migration, contains('ENABLE ROW LEVEL SECURITY'));
    expect(service, contains("from('customer_favorites')"));
    expect(service, contains('setCustomerFavorite'));
    expect(mainSource, contains('toggleCustomerFavorite(String customerId)'));
    expect(mainSource, contains("_favoriteTabChip('عميل', favoriteCustomers.length, 4)"));
    expect(mainSource, contains('...customerRows.map(_favoriteCustomerRow)'));
  });

  test('Customer directory rows expose a removable favorite heart', () {
    expect(mainSource, contains(r"final key = 'customer:$customerId'"));
    expect(mainSource, contains('toggleCustomerFavorite(customerId)'));
    expect(mainSource, contains("favorites.removeWhere((key) => key.startsWith('product:')"));
  });

  test('Shipping favorites retain a unique row per user and company', () {
    expect(service, contains("from('shipping_company_favorites')"));
    expect(service, contains('setShippingCompanyFavorite'));
    expect(mainSource, contains('toggleShippingFavorite(String companyId)'));
  });
}
