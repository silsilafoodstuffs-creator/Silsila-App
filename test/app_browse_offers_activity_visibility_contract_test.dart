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

  test('expanded database categories provide All/subcategory and All/brand filters', () {
    final start = app.indexOf('Widget _catalogDatabaseSubcategories(String category)');
    final end = app.indexOf('Widget _catalogSubcategoryTree(', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final section = app.substring(start, end);
    expect(section, contains('_catalogFilterButton('));
    expect(section, contains('selectedCatalogSubcategories[category]'));
    expect(section, contains('selectedCatalogBrands[category]'));
    expect(section, contains('filteredProducts'));
  });

  test('no-images control hides category and product artwork', () {
    expect(app, contains("_browseModeOption('بدون صور'"));
    expect(app, contains('final next = !hideCategoryImages;'));
    expect(app, contains('showProductImages = !next'));
    expect(app, contains('if (hideCategoryImages) return const SizedBox.shrink();'));
  });

  test('offers screen exposes a real create-offer action for managers', () {
    expect(app, contains('if (widget.canManage)'));
    expect(app, contains('FilledButton.icon('));
    expect(app, contains('onPressed: createOffer'));
    expect(app, contains("label: const Text('إنشاء عرض'"));
  });

  test('welcome screen renders the blended white Silsila logo variant', () {
    final start = app.indexOf('class WelcomeScreen');
    final end = app.indexOf('class ', start + 20);
    final welcome = app.substring(start, end);
    expect(welcome, contains('SilsilaTransparentLogo('));
    expect(welcome, isNot(contains("Image.asset(\n                          'assets/images/silsila_logo.png'")));
  });

  test('administrators and guests see all active app-published activities', () {
    expect(app, contains('findActivity(activity, includeHidden: isAdmin)'));
    final start = app.indexOf('Future<void> _loadActivityPermissions()');
    final end = app.indexOf('Future<void> loadLiveSuppliers()', start);
    final loader = app.substring(start, end);
    expect(loader, contains('includeHidden: isAdmin'));
    expect(loader, contains('if (isAdmin || authId == null)'));
    expect(loader, contains('allowedCodes.contains(code)'));

    final activityService = File('lib/services/activity_service.dart').readAsStringSync();
    expect(activityService, contains("query = query.eq('is_active', true).eq('show_in_app', true);"));
    expect(activityService, contains('if (!includeHidden)'));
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
    expect(app, contains('_directoryLeading(Icons.store, label: name'));
    expect(app, contains('_directoryLeading(icon, label: imageLabel'));
    expect(app, contains('icon: Icons.person_outline'));
    expect(app, contains('icon: Icons.local_shipping_outlined'));
  });
}
