import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final source = File('lib/main.dart').readAsStringSync();
  final stories = source.split('class _StoriesScreenState').last.split('class _StoryRingPainter').first;
  final painter = source.split('class _StoryRingPainter').last.split('class MyStoryHistoryScreen').first;

  test('Story owner ring keeps one independent segment per story read state', () {
    expect(stories, contains('_StoryRingPainter(viewedSegments: items.map'));
    expect(stories, contains("viewedStoryIds.contains((story['id'] ?? '').toString())"));
    expect(painter, contains('final List<bool> viewedSegments'));
    expect(painter, contains('viewedSegments[i] ? Colors.grey.shade400 : orange'));
    expect(painter, contains('oldDelegate.viewedSegments'));
  });

  test('Trader market removes secondary category preview and groups products under brands', () {
    final market = source.split('class _MarketPostScreenState').last.split('class MyMarketPostsScreen').first;
    expect(market, isNot(contains("label: 'الفئة الثانوية'")));
    expect(market, contains('_marketBrandGroups(_marketVisibleProducts()).entries.map'));
    expect(market, contains('_selectedMarketSubCategory != ' + "'الكل'"));
  });

  test('Trader market exposes per-item negotiation state with hand icon and aligned expiry date control', () {
    final market = source.split('class _MarketPostScreenState').last.split('class MyMarketPostsScreen').first;
    expect(market, contains('Icons.handshake_outlined'));
    expect(market, contains('مسموح بالتفاوض البسيط في سعر هذا الصنف.'));
    expect(market, contains('? \'تفاوض\' : \'بلا تفاوض\''));
    expect(market, contains("label:Text(_productExpiryDates[key]?.toIso8601String().split('T').first??'تاريخ انتهاء الصلاحية')"));
    expect(market, contains('Wrap(spacing:8,runSpacing:4,crossAxisAlignment:WrapCrossAlignment.center,children:['));
  });
  test('Favorites use role tabs with cascading category, subcategory and brand filters', () {
    final favorites = source.split('Widget favoritesPage()').last.split('Widget productCard(').first;
    expect(favorites, contains("_favoriteTabChip('صنف'"));
    expect(favorites, contains("_favoriteTabChip('مورد'"));
    expect(favorites, contains("_favoriteTabChip('شركة شحن'"));
    expect(favorites, contains("_favoriteTabChip('عميل'"));
    expect(favorites, isNot(contains("_favoriteTabChip('الكل'")));
    expect(favorites, contains('selectedFavoriteSubcategory'));
    expect(favorites, contains('subcategoriesForCategory'));
    expect(favorites, contains('brandsForCategory'));
    expect(favorites, contains("selectedFavoriteCategory != 'الكل'"));
    expect(favorites, contains("selectedFavoriteSubcategory != 'الكل'"));
    expect(favorites, isNot(contains('_favoriteTypeBadge')));
    expect(favorites, contains('SizedBox(width: double.infinity, child: Text(product.name'));
    expect(favorites, contains('Icons.add_shopping_cart'));
    expect(favorites, contains('_favoriteHeart(key, () => toggleProductFavorite(product))'));
    expect(favorites, isNot(contains("Text('تصنيف المورد'")));
    expect(favorites, isNot(contains("Text('تصنيف العميل'")));
  });

}
