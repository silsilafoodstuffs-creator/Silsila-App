import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:silsila_app/erp/erp_dashboard_screen.dart';
import 'package:silsila_app/erp/screens/erp_data_import_screen.dart';
import 'package:silsila_app/erp/services/erp_menu_catalog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('data import is registered under general settings movements', () {
    expect(
      ErpMenuCatalog.modules['إعدادات عامة']?['حركات'],
      contains('استيراد بيانات'),
    );
  });

  testWidgets('data import workspace shows module navigation and vertical actions', (tester) async {
    await tester.view.setPhysicalSize(const Size(1600, 1200));
    await tester.view.setDevicePixelRatio(1);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: ErpDataImportScreen(companyId: 'test-company'),
      ),
    ));

    expect(find.text('القوائم الرئيسية'), findsOneWidget);
    expect(find.text('إعدادات عامة'), findsWidgets);
    expect(find.text('تنزيل قالب'), findsOneWidget);
    expect(find.text('تحميل بيانات'), findsOneWidget);
    expect(find.text('تنفيذ استيراد'), findsOneWidget);
  });
}
