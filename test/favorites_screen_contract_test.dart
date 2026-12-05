import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final mainSource = File('lib/main.dart').readAsStringSync();
  final favoriteService = File('lib/services/favorite_service.dart').readAsStringSync();
  final shippingFavoritesMigration =
      File('supabase/migrations/20261205030000_shipping_company_favorites.sql').readAsStringSync();

  test('Favorites screen separates all, product, supplier and shipping tabs with counts', () {
    expect(mainSource, contains("_favoriteTabChip('الكل', totalCount, 0)"));
    expect(mainSource, contains("_favoriteTabChip('صنف', favoriteProducts.length, 1)"));
    expect(mainSource, contains("_favoriteTabChip('مورد', favoriteSuppliers.length, 2)"));
    expect(mainSource, contains("_favoriteTabChip('شركة شحن', favoriteShipping.length, 3)"));
  });

  test('Favorite product rows use one removable heart and selectable cart unit', () {
    expect(mainSource, contains('Widget _favoriteProductRow(Product product)'));
    expect(mainSource, contains('_favoriteHeart(key, () => toggleProductFavorite(product))'));
    expect(mainSource, contains('DropdownButton<String>('));
    expect(mainSource, contains('addToCart(product.copyWith(unit: validUnit))'));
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

  test('Shipping favorites persist per user with RLS and unique company rows', () {
    expect(favoriteService, contains("from('shipping_company_favorites')"));
    expect(favoriteService, contains('setShippingCompanyFavorite'));
    expect(shippingFavoritesMigration, contains('UNIQUE (user_id, shipping_company_id)'));
    expect(shippingFavoritesMigration, contains('ENABLE ROW LEVEL SECURITY'));
    expect(shippingFavoritesMigration, contains('(SELECT auth.uid()) = user_id'));
  });
}
