import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String app;

  setUpAll(() {
    app = File('lib/main.dart').readAsStringSync();
  });

  test('directory records are collapsed until the explicit details action is pressed', () {
    expect(app, contains("final Set<String> expandedDirectoryRecords = <String>{};"));
    expect(app, contains("final expanded = expandedDirectoryRecords.contains(key);"));
    expect(app, contains("label: Text(expanded ? 'إخفاء البيانات' : 'عرض البيانات'"));
    expect(app, contains("if (expanded)"));
    expect(app, contains("_directoryDetailsToggle('customer-record:"));
    expect(app, contains("_directoryDetailsToggle('supplier-record:"));
    expect(app, contains("_directoryDetailsToggle('shipping-record:"));
  });

  test('customer details are structured into labeled information rows', () {
    expect(app, contains("_directoryInfoRow(Icons.location_on_outlined, 'الموقع'"));
    expect(app, contains("_directoryInfoRow(Icons.payments_outlined, 'قيمة الفاتورة'"));
    expect(app, contains("_directoryInfoRow(Icons.inventory_2_outlined, 'عدد الكراتين'"));
    expect(app, contains("_directoryInfoRow(Icons.account_balance_wallet_outlined, 'السداد'"));
  });

  test('supplier and shipping cards show structured details and their own images', () {
    expect(app, contains("_directoryInfoRow(Icons.price_change_outlined, 'سياسة السعر'"));
    expect(app, contains("_directoryInfoRow(Icons.payments_outlined, 'احتساب الشحن'"));
    expect(app, contains("_directoryLeading(Icons.store, label: name"));
    expect(app, contains("_directoryLeading(Icons.local_shipping_outlined,"));
  });

  test('customer supplier and shipping record artwork is physically left-aligned in RTL lists', () {
    expect(app.split("textDirection: TextDirection.ltr").length - 1, greaterThanOrEqualTo(6));
    expect(app, contains("_directoryLeading(Icons.person_outline,"));
    expect(app, contains("_directoryLeading(Icons.store, label: name"));
    expect(app, contains("_directoryLeading(Icons.local_shipping_outlined,"));
  });

  test('shipping directory shows contact and per-carton price', () {
    expect(app, contains("_directoryInfoRow(Icons.phone_outlined, 'الهاتف'"));
    expect(app, contains("company['price_per_carton']"));
    expect(app, contains("'سعر الكرتونة'"));
    expect(app, contains('return profileId.isEmpty || visibleIds.contains(profileId);'));
  });

  test('classification counters appear before the corresponding category artwork', () {
    final rowStart = app.indexOf("trailing: Row(\n                  textDirection: TextDirection.ltr");
    final artwork = app.indexOf("_directoryLeading(icon)", rowStart);
    final counter = app.indexOf(r"Text('${members.length} $countLabel'", rowStart);
    expect(rowStart, greaterThan(0));
    expect(artwork, greaterThan(rowStart));
    expect(counter, greaterThan(artwork));
  });
}
