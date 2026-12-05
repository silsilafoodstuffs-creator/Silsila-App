import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final source = File('lib/main.dart').readAsStringSync();
  final mainShell = source.split('class _MainShellState').last.split('class ').first;
  final market = source.split('class _MarketPostScreenState').last.split('class MyMarketPostsScreen').first;
  final savePost = market.split('Future<void> savePost() async {').last.split('  @override\n  Widget build').first;
  final build = market.split('  @override\n  Widget build(BuildContext context)').last;

  test('Home catalog allows direct quantity entry and keeps +/- controls', () {
    expect(mainShell, contains('_catalogQuantityControllers'));
    expect(mainShell, contains('Widget _catalogQuantityEditor(Product product, int quantity)'));
    expect(mainShell, contains('onSubmitted:commit'));
    expect(mainShell, contains('CartService.maxQuantityPerProduct'));
    expect(mainShell, contains('_catalogQuantityEditor(product, quantity)'));
    expect(mainShell, contains('_catalogQuantityEditor(offerProduct, quantity)'));
    expect(mainShell, contains('_quantityControl(Icons.add'));
    expect(mainShell, contains('_quantityControl(Icons.remove'));
  });

  test('Trader Market filters products by main, sub, secondary category and brand tabs', () {
    expect(market, contains('_selectedMarketMainCategory'));
    expect(market, contains('_selectedMarketSubCategory'));
    expect(market, isNot(contains("label: 'الفئة الثانوية'")));
    expect(market, contains('_selectedMarketBrand'));
    expect(market, contains("label: 'الفئة الرئيسية'"));
    expect(market, contains("label: 'الفئة الفرعية'"));
    expect(market, contains("label: 'البراند'"));
    expect(market, contains('_marketBrandGroups(_marketVisibleProducts()).entries.map'));
  });

  test('Each selected market item has quantity, unit, price, negotiation and quality fields', () {
    expect(market, contains('TextField(\n            controller:quantityController'));
    expect(market, contains('tooltip:\'زيادة الكمية\''));
    expect(market, contains('tooltip:\'تقليل الكمية\''));
    expect(market, contains("labelText:'الوحدة'"));
    expect(market, contains("labelText:'السعر المطلوب'"));
    expect(market, contains('Icons.handshake_outlined'));
    expect(market, contains('مسموح بالتفاوض البسيط في سعر هذا الصنف.'));
    expect(market, contains("? 'تفاوض' : 'بلا تفاوض'"));
    expect(market, contains("FilterChip(label:const Text('صلاحية جيدة')"));
    expect(market, contains("FilterChip(label:const Text('صلاحية قريبة')"));
    expect(market, contains("label:Text(_productExpiryDates[key]?.toIso8601String().split('T').first??'تاريخ انتهاء الصلاحية')"));
    expect(market, contains('_marketBrandGroups(_marketVisibleProducts()).entries.map'));
  });

  test('Market request has one description field, retains simple negotiation and transport data', () {
    expect(build, contains("labelText: 'وصف الطلب'"));
    expect(build, isNot(contains("labelText: 'عنوان الطلب'")));
    expect(build, isNot(contains("labelText: 'الملاحظات أو التفاصيل'")));
    expect(build, isNot(contains("labelText: 'الكمية (اختياري)'")));
    expect(build, isNot(contains("labelText: 'وحدة القياس")));
    expect(build, isNot(contains("labelText: 'القسم أو الصنف (اختياري)'")));
    expect(build, isNot(contains("labelText: 'المحافظة (اختياري)'")));
    expect(build, contains('السعر قابل للتفاوض البسيط'));
    expect(build, contains("if (type == 'transfer')"));
    expect(build, contains('pickupLocationController'));
    expect(build, contains('deliveryLocationController'));
    expect(build, contains('SafeArea('));
    expect(build, contains('معاينة وإتمام الطلب'));
    expect(savePost, contains("title: type == 'buy' ? 'طلب شراء'"));
    expect(savePost, contains('detailsController.text.trim()'));
    expect(savePost, contains('itemsData'));
  });
}
