import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final home = File('lib/main.dart').readAsStringSync();
  final users = File('lib/erp/screens/erp_user_admin_screen.dart').readAsStringSync();
  final activities = File('lib/erp/screens/erp_activity_types_screen.dart').readAsStringSync();
  final migration = File('supabase/migrations/20261202003900_erp_user_activity_scope.sql').readAsStringSync();

  test('activity selector is centered in the purple app header and only admins can change it', () {
    final mainBuildStart = home.indexOf('  Widget build(BuildContext context) {', home.indexOf('class _MainShellState'));
    final headerStart = home.indexOf('appBar: AppBar(', mainBuildStart);
    final headerEnd = home.indexOf('body: IndexedStack', headerStart);
    final header = home.substring(headerStart, headerEnd);
    expect(header, contains('title: const SizedBox.shrink()'));
    expect(header, contains('leadingWidth: (MediaQuery.sizeOf(context).width - 116).clamp(180.0, 300.0).toDouble()'));
    expect(header, contains('SilsilaWhiteLogo(width: 38, height: 28)'));
    expect(header, contains('child: isAdmin'));
    expect(header, contains('DropdownButton<String>('));
    expect(header, contains('onChanged: (next)'));
    expect(header, contains("activity.isEmpty ? 'نوع النشاط' : activity"));
    expect(header, contains('maxLines: 1,'));
    expect(header, isNot(contains('maxLines: 2,')));
    final homePageStart = home.indexOf('Widget homePage()');
    final homePageEnd = home.indexOf('Widget ', homePageStart + 20);
    final homePage = home.substring(homePageStart, homePageEnd < 0 ? home.length : homePageEnd);
    expect(homePage.indexOf('_HomeAdvertisementsCarousel(activityCode: currentActivityCode'),
        lessThan(homePage.indexOf('_HomeTickerAdsStrip(')));
    expect(homePage, isNot(contains('ChoiceChip(')));
  });

  test('contextual full-width search follows browse tabs and filter checkboxes', () {
    final homePageStart = home.indexOf('Widget homePage()');
    final homePageEnd = home.indexOf('Widget ', homePageStart + 20);
    final homePage = home.substring(homePageStart, homePageEnd < 0 ? home.length : homePageEnd);
    final tabs = homePage.indexOf("const entities = <String>['فئات', 'موردين', 'عملاء', 'شركات شحن']");
    final checkboxFilters = homePage.indexOf("_browseModeOption('بدون صور'");
    final searchField = homePage.indexOf('controller: searchController', checkboxFilters);
    expect(tabs, greaterThanOrEqualTo(0));
    expect(checkboxFilters, greaterThan(tabs));
    expect(searchField, greaterThan(checkboxFilters));
    expect(homePage, contains('width: double.infinity'));
    expect(homePage, contains('onChanged: (value) => setState(() => search = value)'));
  });

  test('home text search ignores browse-mode checkboxes and selected category', () {
    final homePageStart = home.indexOf('Widget homePage()');
    final homePageEnd = home.indexOf('Widget ', homePageStart + 20);
    final homePage = home.substring(homePageStart, homePageEnd < 0 ? home.length : homePageEnd);
    expect(homePage, contains('final categoryMatch = q.isNotEmpty ||'));
    expect(homePage, contains("search.trim().isEmpty && browseCategoriesByBrand"));
    expect(homePage, contains("search.trim().isEmpty && browseCategoriesByItem"));
    expect(homePage, contains("if (search.trim().isNotEmpty)"));
    expect(homePage, contains('_brandCatalogMeta.entries'));
    expect(home, contains("final searchable = record.values.map((value) => value?.toString().toLowerCase() ?? '').join(' ')"));
  });

  test('home limits non-admin activity choices to active app-visible user assignments', () {
    expect(home, contains("select('primary_activity_code,allowed_activity_codes')"));
    expect(home, contains("allowedCodes.contains(code)"));
    expect(home, contains(".eq('is_active', true)"));
    expect(home, contains(".eq('show_in_app', true)"));
    expect(home, contains('if (isAdmin)'));
  });

  test('main category images retain the enlarged-image option', () {
    expect(home, contains('enlargeCategoryImages ? 92 : 46'));
    expect(home, contains('bool enlargeCategoryImages = false;'));
  });

  test('user administration supports multiple activities and one primary activity', () {
    expect(users, contains('allowed_activity_codes'));
    expect(users, contains('primary_activity_code'));
    expect(users, contains('_openUserActivities(row)'));
    expect(users, contains('CheckboxListTile'));
    expect(users, contains('Radio<String>'));
    expect(users, contains('if (isAdminUser) ...optionCodes'));
    expect(users, contains('onChanged: isAdminUser ? null'));
    expect(users, contains('SelectableText(_s(row[codeField])'));
  });

  test('activity master already exposes active and app-visible checkboxes', () {
    expect(activities, contains("DataColumn(label: Text('نشط'))"));
    expect(activities, contains("DataColumn(label: Text('يظهر في التطبيق'))"));
    expect(activities, contains("Checkbox(shape: const CircleBorder()"));
  });

  test('user activity scope schema is persisted in Supabase migration', () {
    expect(migration, contains('primary_activity_code text'));
    expect(migration, contains("allowed_activity_codes text[] not null default '{}'::text[]"));
  });
}
