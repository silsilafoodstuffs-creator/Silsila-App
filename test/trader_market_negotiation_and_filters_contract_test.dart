import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final mainSource = File('lib/main.dart').readAsStringSync();
  final service = File('lib/services/trader_market_service.dart').readAsStringSync();
  final migration = File('supabase/migrations/20261205025903_trader_market_negotiation_limits_and_status.sql').readAsStringSync();

  test('Trader market separates buy, sell and transfer with read-state sub-tabs', () {
    expect(mainSource, contains("_selectedPostType = 'buy'"));
    expect(mainSource, contains("_marketSectionChip('عايز أشتري', 'buy'"));
    expect(mainSource, contains("_marketSectionChip('عايز أبيع', 'sell'"));
    expect(mainSource, contains("_marketSectionChip('عايز أنقل', 'transfer'"));
    expect(mainSource, contains("_marketStatusFilter('الكل', 'all'"));
    expect(mainSource, contains("_marketStatusFilter('مقروء', 'read'"));
    expect(mainSource, contains("_marketStatusFilter('غير مقروء', 'unread'"));
    expect(mainSource, contains("_marketStatusFilter('محذوف', 'deleted'"));
    expect(mainSource, contains("selectedColor: orange"));
    expect(mainSource, contains("backgroundColor: purple,"));
    expect(mainSource, contains("label: 'عايز أبيع'"));
    expect(mainSource, contains("label: 'عايز أشتري'"));
    expect(mainSource, contains("label: 'عايز أنقل'"));
    expect(mainSource, contains("طلبات شراء وعروض بيع بين التجار."));
    expect(service, contains('getMyPostStatuses'));
    expect(service, contains('setPostDeleted'));
    expect(migration, contains("interaction_type in ('view','accept','reject','delete')"));
  });

  test('Market request description and simple negotiation status are shown below the header', () {
    expect(mainSource, contains("description: details"));
    expect(mainSource, contains("Text(widget.description.trim().isEmpty ? widget.title : widget.description.trim()"));
    expect(mainSource, contains("'التفاوض البسيط مسموح'"));
    expect(mainSource, contains("'التفاوض البسيط غير مسموح'"));
    expect(mainSource, contains("description: detailsController.text.trim()"));
  });

  test('Market item details are structured and negotiation is a fourth purple action', () {
    expect(mainSource, contains('widget.itemsData.asMap().entries.map'));
    expect(mainSource, contains("Text('تفاوض')"));
    expect(mainSource, contains('backgroundColor: purple, foregroundColor: Colors.white'));
    expect(mainSource, contains('backgroundColor: orange,'));
    expect(mainSource, contains('foregroundColor: Colors.white,'));
    expect(mainSource, contains('MarketNegotiationScreen(postId: widget.postId, items: eligibleItems)'));
  });

  test('Request creation stores an optional per-item minimum negotiation price', () {
    expect(mainSource, contains("labelText: 'حد التفاوض الأدنى'"));
    expect(mainSource, contains("'negotiation_min_price':floorPrice"));
    expect(mainSource, contains('حد التفاوض يجب أن يكون أكبر من صفر وألا يتجاوز السعر المطلوب للصنف.'));
    expect(service, contains('أقل سعر مقبول'));
    expect(service, contains("offeredPrice < minimumPrice"));
    expect(migration, contains('validate_trader_market_negotiation_items'));
    expect(migration, contains('trader_market_negotiation_items_limits'));
    expect(migration, contains('items_data jsonb not null'));
  });
}
