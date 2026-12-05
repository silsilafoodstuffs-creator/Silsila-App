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
}
