import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String app;

  setUpAll(() {
    app = File('lib/main.dart').readAsStringSync();
  });

  test('Browse By entity buttons use the same pink selected treatment as view mode', () {
    final browseStart = app.indexOf("'تصفح حسب'");
    final browseEnd = app.indexOf("if (selectedEntity == 'فئات')", browseStart);
    expect(browseStart, greaterThanOrEqualTo(0));
    expect(browseEnd, greaterThan(browseStart));
    final browse = app.substring(browseStart, browseEnd);
    expect(browse, contains('InkWell('));
    expect(browse, contains('color: selected ? pink : const Color(0xFFFFE4F4)'));
    expect(browse, contains('color: selected ? Colors.white : const Color(0xFF9A1768)'));
    expect(browse, isNot(contains('ChoiceChip(')));
  });

  test('database subcategories render as horizontal filter buttons, not expandable tree cards', () {
    final start = app.indexOf('Widget _catalogDatabaseSubcategories(String category)');
    final end = app.indexOf('Widget _catalogSubcategoryTree(', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final subcategories = app.substring(start, end);
    expect(subcategories, contains("categoryButton('الكل')"));
    expect(subcategories, contains('scrollDirection: Axis.horizontal'));
    expect(subcategories, contains('...names.map(categoryButton)'));
    expect(subcategories, contains('_catalogSelectedSubcategoryByCategory[category] = name'));
    expect(subcategories, isNot(contains('_categoryArtwork(name')));
  });

  test('image enlargement checkbox is optional and starts unchecked', () {
    expect(app, contains('bool enlargeCategoryImages = false;'));
    expect(app, contains('value: enlargeCategoryImages,'));
    expect(app, contains('enlargeCategoryImages = checked ?? false;'));
    expect(app, isNot(contains("_catalogChoice('بدون صور'")));
    expect(app, contains('showProductImages = true;'));
  });

  test('offers screen shows add-offer action with an authorization guard', () {
    expect(app, contains('onPressed: widget.canManage'));
    expect(app, contains('FilledButton.icon('));
    expect(app, contains("label: const Text('إضافة عرض'"));
    expect(app, contains('إضافة العروض متاحة لحساب المورد المعتمد أو إدارة النظام.'));
  });

  test('welcome screen renders the transparent Silsila logo variant', () {
    final start = app.indexOf('class WelcomeScreen');
    final end = app.indexOf('class ', start + 20);
    final welcome = app.substring(start, end);
    expect(welcome, contains('const SilsilaTransparentLogo('));
    expect(welcome, isNot(contains("Image.asset(\n                          'assets/images/silsila_logo.png'")));
  });

  test('admin and guest activity catalogues include hidden master activities', () {
    expect(app, contains('getActivityNames(includeHidden: true)'));
    expect(app, contains('findActivity(activity, includeHidden: isAdmin || database?.auth.currentUser == null)'));
    final start = app.indexOf('Future<void> _loadActivityPermissions()');
    final end = app.indexOf('Future<void> loadLiveSuppliers()', start);
    final loader = app.substring(start, end);
    expect(loader, contains('isAdmin || authId == null'));
    expect(loader, contains('includeHidden: isAdmin || authId == null'));
    expect(loader, contains('allowedCodes.contains(code)'));
  });

  test('supplier, customer and shipping classifications expand as vertical groups with artwork on the right', () {
    expect(app, contains('Widget _directoryClassificationGroups('));
    expect(app, contains('final Set<String> expandedBrowseClassifications'));
    expect(app, contains('leading: CircleAvatar('));
    expect(app, contains('expandedBrowseClassifications.add(key)'));
    expect(app, contains("entityKey: 'suppliers'"));
    expect(app, contains("entityKey: 'customers'"));
    expect(app, contains("entityKey: 'shipping'"));
    expect(app, contains('Column(children: members.map(itemBuilder).toList())'));
    expect(app, contains("title: Text(groupName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13))"));
  });

  test('supplier, customer and shipping directory rows keep their image leading the text in RTL', () {
    expect(app, contains('leading: const CircleAvatar('));
    expect(app, contains('Icon(Icons.person_outline, color: purple)'));
    expect(app, contains('Icon(Icons.local_shipping_outlined, color: purple)'));
  });
}
