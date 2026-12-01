import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String categoryScreen;

  setUpAll(() {
    categoryScreen = File('lib/erp/screens/erp_item_categories_screen.dart')
        .readAsStringSync();
  });

  test('activity code normalization and food default remain present', () {
    expect(categoryScreen, contains('normalizeActivity'));
    expect(categoryScreen, contains('ACT0*'));
    expect(categoryScreen, contains("const defaultActivity = '01';"));
    expect(categoryScreen, contains("'01': 'مواد غذائية'"));
  });

  test('company category catalog is fetched once in bounded pages without duplicate activity requests', () {
    expect(categoryScreen, contains("const categoryColumns = 'id,company_id,activity_code,category_code,category_name,category_name_en,parent_id,is_active,show_in_app,image_url,image_mime_type,image_source_url,image_attribution,created_at';"));
    expect(categoryScreen, contains(".eq('company_id', company)"));
    expect(categoryScreen, contains(".range(offset, offset + catalogPageSize - 1)"));
    expect(categoryScreen, contains("final completeCatalog = catalog;"));
    expect(categoryScreen, contains("_all = completeCatalog.where((row)"));
    expect(categoryScreen, isNot(contains("final selectedCode = normalizeActivity(_selectedActivityCode);")));
    expect(categoryScreen, isNot(contains(".eq('activity_code', selectedCode)")));
  });

  test('category source rows retain names, status, visibility and hierarchy metadata', () {
    expect(categoryScreen, contains("Map<String, dynamic>.from(row)"));
    expect(categoryScreen, contains("_selectedActivityCode = _selectedActivityCode == '*'"));
    expect(categoryScreen, contains("if (_selectedActivityCode == '*') return true;"));
    expect(categoryScreen, contains("value: '*',"));
    expect(categoryScreen, contains("final parent = parentId == null ? null : _categoriesById[parentId];"));
    expect(categoryScreen, contains("_normalizeActivityCode(_s(parent['activity_code']))"));
  });
  test('main, sub and secondary category tabs share the compact activity grid contract', () {
    expect(categoryScreen, contains("String _viewMode = 'grid';"));
    expect(categoryScreen, contains("MediaQuery.sizeOf(context).width * 0.25"));
    expect(categoryScreen, contains(".toDouble() * (2 / 3);"));
    expect(categoryScreen, contains(r"DataColumn(label: Text('كود فئة $levelName'))"));
    expect(categoryScreen, contains("DataColumn(label: Text('اسم الفئة'))"));
    expect(categoryScreen, contains("DataColumn(label: Text('معاينة'))"));
    expect(categoryScreen, contains("DataColumn(label: Text('صورة الفئة'))"));
    expect(categoryScreen, contains("DataColumn(label: Text('نشط'))"));
    expect(categoryScreen, contains("DataColumn(label: Text('يظهر في التطبيق'))"));
    expect(categoryScreen, contains("DataColumn(label: Text('حذف'))"));
    expect(categoryScreen, contains('rowHeight: 40'));
    expect(categoryScreen, contains('showCheckboxColumn: false'));
    expect(categoryScreen, contains("DataColumn(label: Text('نوع النشاط'))"));
    expect(categoryScreen, contains("value: _activities.any((a) => a['code'] == _normalizeActivityCode(_s(row['activity_code'])))"));
    expect(categoryScreen, contains("DataColumn(label: Text('فئة رئيسية'))"));
    expect(categoryScreen, contains("DataColumn(label: Text('فئة فرعية'))"));
    expect(categoryScreen, contains('_mainCategoryFilter'));
    expect(categoryScreen, contains('_subCategoryFilter'));
    expect(categoryScreen, contains('_isDescendantOf'));
  });

  test('category recoding follows policy segments and keeps stable UUID relationships', () {
    expect(categoryScreen, contains("eq('policy_key', 'code_generation_registry')"));
    expect(categoryScreen, contains("segments['main']"));
    expect(categoryScreen, contains("segments['sub']"));
    expect(categoryScreen, contains("segments['secondary']"));
    expect(categoryScreen, isNot(contains("update({'category_code': ''})")));
    expect(categoryScreen, contains("final usedCodes = <String>{"));
    expect(categoryScreen, contains(".update({'category_code': nextCode})"));
    expect(categoryScreen, contains("_normalizeActivityCode(_s(row['activity_code']))"));
    expect(categoryScreen, contains("required String parentDigits"));
    expect(categoryScreen, contains('bool _categoryNeedsCodeRegeneration(Map<String, dynamic> row)'));
    expect(categoryScreen, contains('_originalCategoryHierarchy[id]'));
    expect(categoryScreen, contains("'category_code':_categoryNeedsCodeRegeneration(row) ? '' : _s(row['category_code'])"));
    expect(categoryScreen, contains(".eq('id', _s(row['id']))"));
    expect(categoryScreen, contains("final roots = ordered(rows.where((row) => row['parent_id'] == null).toList());"));
    expect(categoryScreen, contains("final subs = ordered(rows.where((row) => _s(row['parent_id']) == rootId).toList());"));
    expect(categoryScreen, contains("final secondary = ordered(rows.where((row) => _s(row['parent_id']) == subId).toList());"));
  });

  test('changing a root activity saves before descendants and refreshes trigger-generated codes', () {
    expect(categoryScreen, contains('final rowsToSave = _all.toList()'));
    expect(categoryScreen, contains('..sort((a, b) => _rowLevel(a).compareTo(_rowLevel(b)));'));
    expect(categoryScreen, contains('final activityChanged = original != null &&'));
    expect(categoryScreen, contains('if (activityChanged && rowLevel == 0 && row[\'_draft\'] != true)'));
    expect(categoryScreen, contains(".select('id,activity_code,category_code')"));
    expect(categoryScreen, contains("originalRow['activity_code'] = code"));
    expect(categoryScreen, contains("originalHierarchy['activity_code'] = code"));
    expect(categoryScreen, contains("return 'Act\$normalized';"));
    expect(categoryScreen, isNot(contains("_hierarchyChanged = true; row['activity_code'] = value")));
  });

}
