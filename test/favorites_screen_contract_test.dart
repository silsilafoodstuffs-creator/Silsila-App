import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final mainSource = File('lib/main.dart').readAsStringSync();
  final favoriteService = File('lib/services/favorite_service.dart').readAsStringSync();
  final shippingFavoritesMigration =
      File('supabase/migrations/20261205030000_shipping_company_favorites.sql').readAsStringSync();
  final shippingClassificationMigration =
      File('supabase/migrations/20261205031000_shipping_company_classification.sql').readAsStringSync();
  final shippingAdminScreen =
      File('lib/erp/screens/erp_shipping_companies_screen.dart').readAsStringSync();

  test('Favorites screen exposes only the four role tabs', () {
    expect(mainSource, isNot(contains("_favoriteTabChip('الكل'")));
    expect(mainSource, contains("_favoriteTabChip('صنف', favoriteProducts.length, 0)"));
    expect(mainSource, contains("_favoriteTabChip('مورد', favoriteSuppliers.length, 1)"));
    expect(mainSource, contains("_favoriteTabChip('شركة شحن', favoriteShipping.length, 2)"));
    expect(mainSource, contains("_favoriteTabChip('عميل', favoriteCustomers.length, 3)"));
  });

  test('Favorite product rows use one removable heart and selectable cart unit', () {
    expect(mainSource, contains('Widget _favoriteProductRow(Product product)'));
    expect(mainSource, contains('_favoriteHeart(key, () => toggleProductFavorite(product))'));
    expect(mainSource, contains('DropdownButton<String>('));
    expect(mainSource, contains('minQuantity: 1,'));
    expect(mainSource, contains('product.price / product.packageCount'));
    expect(mainSource, contains('unitOptions: unitOptionsByItem['));
    expect(mainSource, contains("from('erp_item_units')"));
    expect(mainSource, contains('favorites.remove(product.name)'));
    expect(mainSource, contains('final Set<String> _favoriteUpdatingKeys = <String>{}'));
  });

  test('Supplier and shipping favorites open their own destination pages', () {
    expect(mainSource, contains('Widget _favoriteSupplierRow(Map<String, dynamic> supplier)'));
    expect(mainSource, contains('SupplierDetailScreen('));
    expect(mainSource, contains('Widget _favoriteShippingRow(Map<String, dynamic> company)'));
    expect(mainSource, contains('toggleShippingFavorite(companyId)'));
    expect(mainSource, contains('SimpleListPage('));
  });

  test('Shipping company classifications are editable in ERP and available to app filters', () {
    expect(shippingClassificationMigration, contains('ADD COLUMN IF NOT EXISTS classification'));
    expect(shippingClassificationMigration, contains('admin_list_shipping_companies_with_classification'));
    expect(shippingClassificationMigration, contains('admin_set_shipping_company_classification'));
    expect(shippingAdminScreen, contains('controller: classification'));
    expect(shippingAdminScreen, contains("'p_classification': classification.text.trim()"));
  });

  test('Shipping favorites persist per user with RLS and unique company rows', () {
    expect(favoriteService, contains("from('shipping_company_favorites')"));
    expect(favoriteService, contains('setShippingCompanyFavorite'));
    expect(shippingFavoritesMigration, contains('UNIQUE (user_id, shipping_company_id)'));
    expect(shippingFavoritesMigration, contains('ENABLE ROW LEVEL SECURITY'));
    expect(shippingFavoritesMigration, contains('(SELECT auth.uid()) = user_id'));
  });
}
