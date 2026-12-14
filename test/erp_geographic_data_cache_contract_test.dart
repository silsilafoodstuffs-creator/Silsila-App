import 'dart:io';

import 'package:silsila_app/erp/services/erp_geographic_data_repository.dart';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('geographic codes use numeric ordering across prefixed and unprefixed levels', () {
    expect(ErpGeographicDataRepository.compareCodes('2', '10'), lessThan(0));
    expect(ErpGeographicDataRepository.compareCodes('Gov02', 'Gov10'), lessThan(0));
    expect(ErpGeographicDataRepository.compareCodes('Con01', 'Con02'), lessThan(0));
    expect(ErpGeographicDataRepository.compareCodes('0101', '0102'), lessThan(0));
  });

  test('geographic hierarchy pages are fetched concurrently and cached briefly', () {
    final repository = File('lib/erp/services/erp_geographic_data_repository.dart')
        .readAsStringSync();

    expect(repository, contains('Duration(minutes: 3)'));
    expect(repository, contains('static const int _pageSize = 1000'));
    expect(repository, contains('static const int _parallelPages = 4'));
    expect(repository, contains('Future.wait<List<dynamic>>'));
    expect(repository, contains("from('erp_geographic_data')"));
    expect(repository, contains("const fields = 'id,country_id,parent_id,geo_code,name_ar,name_en,level,is_active,show_in_app,admin_type,short_ar,short_en'"));
    expect(repository, isNot(contains('latitude,longitude')));
    expect(repository, contains("eq('is_active', true)"));
    expect(repository, contains("eq('show_in_app', true)"));
    expect(repository, contains('static void invalidate(String companyId)'));
  });

  test('party, employee, inventory, and branch screens share geographic data', () {
    for (final path in [
      'lib/erp/screens/erp_parties_screen.dart',
      'lib/erp/screens/erp_employee_master_screen.dart',
      'lib/erp/screens/erp_inventory_master_screen.dart',
      'lib/erp/screens/erp_company_branches_design_screen.dart',
    ]) {
      final source = File(path).readAsStringSync();
      expect(source, contains('ErpGeographicDataRepository.fetchActive'));
    }
  });

  test('geographic master changes invalidate shared cached rows', () {
    final source = File('lib/erp/screens/erp_geographic_data_screen.dart')
        .readAsStringSync();

    expect(source, contains('ErpGeographicDataRepository.invalidate(writeCompanyId)'));
    expect(source, contains('ErpGeographicDataRepository.invalidate(companyId)'));
  });
  test('geographic display prefixes are fixed per level and never inherited', () {
    final screen = File('lib/erp/screens/erp_geographic_data_screen.dart')
        .readAsStringSync();
    final policies = File('lib/erp/screens/erp_program_policies_screen.dart')
        .readAsStringSync();

    expect(screen, contains("case 'governorate': return 'Gov'"));
    expect(screen, contains("case 'district': return 'Dis'"));
    expect(screen, contains("case 'area': return 'Rig'"));
    expect(screen, contains("_displayGeoCode(level, row['geo_code'])"));
    expect(screen, contains("'الكود الجغرافي': 'geo_code_display'"));
    expect(policies, contains("'geo_code.country'"));
    expect(policies, contains(r'"prefix":"Con"'));
    expect(policies, contains(r'"prefix":"Gov"'));
    expect(policies, contains(r'"prefix":"Dis"'));
    expect(policies, contains(r'"prefix":"Rig"'));
    expect(screen, isNot(contains("'Dst'")));
    expect(screen, isNot(contains("'Are'")));
  });

  test('geographic data grids use 100-row pages with sticky headers and first columns', () {
    final screen = File('lib/erp/screens/erp_geographic_data_screen.dart')
        .readAsStringSync();
    final countries = File('lib/erp/screens/erp_country_master_grid.dart')
        .readAsStringSync();

    expect(screen, contains('static const int _rowsPerPage = 100'));
    expect(screen, contains('DataTable2('));
    expect(screen, contains('fixedTopRows: 1'));
    expect(screen, contains('fixedLeftColumns: 2'));
    expect(screen, contains('final pageRows = rows.skip(firstRow).take(_rowsPerPage).toList()'));
    expect(screen, contains('ErpCountryMasterGrid(companyId:'));
    expect(screen, contains("scope: 'geo_\$level'"));
    expect(screen, contains("scope: 'all_geo'"));
    expect(screen, contains("Text('انتقال')"));
    expect(screen, contains("'معرّف الدولة': 'country_id'"));
    expect(screen, contains("'معرّف المستوى الأعلى': 'parent_id'"));
    expect(countries, contains('DataTable2('));
    expect(countries, contains('fixedTopRows:1'));
    expect(countries, contains('fixedLeftColumns:2'));
    expect(countries, contains('take(100).toList()'));
    expect(countries, contains("_filters['country_display_code']"));
    expect(countries, contains('_pageController'));
    expect(countries, contains("Text('انتقال')"));
    expect(countries, contains('onSubmitted:'));
    expect(countries, contains("Text('صفحة '+(_page+1).toString()"));
  });


  test('legacy outlying-area classification is presented as no center', () {
    final screen = File('lib/erp/screens/erp_geographic_data_screen.dart')
        .readAsStringSync();
    expect(screen, contains("case 'outlying_area':"));
    expect(screen, contains("return 'بدون حي أو مركز';"));
    expect(screen, isNot(contains("return 'خارج الزمام';")));
  });

  test('country master includes persisted Arabic nationality names after country name', () {
    final countries = File('lib/erp/screens/erp_country_master_grid.dart')
        .readAsStringSync();

    expect(countries, contains("'full_name_ar','اسم الدولة'"));
    expect(countries, contains("'nationality_ar','اسم الجنسية'"));
    expect(countries, contains("'nationality_ar':'اسم الجنسية'"));
    expect(countries, contains("'nationality_ar'"));
    expect(countries, contains('full_name_ar,nationality_ar'));
  });

}
