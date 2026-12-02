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
    expect(categoryScreen, contains("const categoryColumns = 'id,company_id,activity_code,category_code,category_name,category_name_en,parent_id,is_active,show_in_app,image_url,image_mime_type,image_source_url,image_attribution,app_display_order,created_at';"));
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

  test('category code validation follows database-owned activity and hierarchy codes', () {
    expect(categoryScreen, contains("return 'Act\$normalized';"));
    expect(categoryScreen, contains("if (activityChanged && rowLevel == 0 && row['_draft'] != true)"));
    expect(categoryScreen, contains(".select('id,activity_code,category_code')"));
    expect(categoryScreen, contains("RegExp('^Cat"));
    expect(categoryScreen, contains("RegExp('^' + RegExp.escape(parentCode)"));
    expect(categoryScreen, contains('var roots = 0;'));
    expect(categoryScreen, isNot(contains(".update({'category_code': nextCode})")));
  });

  test('changing a root activity saves before descendants and refreshes trigger-generated codes', () {
    expect(categoryScreen, contains('var activityAssignmentChanged = false;'));
    expect(categoryScreen, contains('final rowsToSave = _all.toList()'));
    expect(categoryScreen, contains('..sort((a, b) => _rowLevel(a).compareTo(_rowLevel(b)));'));
    expect(categoryScreen, contains("if (activityAssignmentChanged) _selectedActivityCode = '*';"));
    expect(categoryScreen, contains('final activityChanged = original != null &&'));
    expect(categoryScreen, contains('if (activityChanged && rowLevel == 0 && row[\'_draft\'] != true)'));
    expect(categoryScreen, contains(".select('id,activity_code,category_code')"));
    expect(categoryScreen, contains('final affectedIds = <String>{'));
    expect(categoryScreen, contains('if (!affectedIds.contains(candidateId)) continue;'));
    expect(categoryScreen, contains("originalRow['activity_code'] = code"));
    expect(categoryScreen, contains("originalHierarchy['activity_code'] = code"));
    expect(categoryScreen, contains("return 'Act\$normalized';"));
    expect(categoryScreen, isNot(contains("_hierarchyChanged = true; row['activity_code'] = value")));
  });

}
