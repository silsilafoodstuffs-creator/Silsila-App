import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('category codes inherit activity digits and show the Cat-prefixed example', () {
    final source = File('lib/erp/screens/erp_program_policies_screen.dart').readAsStringSync();

    expect(source, contains("key:ValueKey('geo-prefix-' + policy['key'].toString())"));
    expect(source, isNot(contains(r"key:ValueKey('geo-prefix-${policy['key']}-$prefix')")));
    expect(RegExp(r'void dispose\(\)').allMatches(source).length, 1);
    expect(source, contains("for (final controller in _geoCodePrefixControllers.values) { controller.dispose(); }"));
    expect(source, contains("'category_code.main': {'prefix': 'Cat'"));
    expect(source, contains("_codeParentSelector(config,update"));\n    expect(source, contains("_codeInheritanceToggle(config,update"));
    expect(source, contains("'value':'country','label':'دولة'"));
    expect(source, contains("'value':'governorate','label':'محافظة'"));
    expect(source, contains("'value':'district','label':'حي/مركز'"));
    expect(source, contains("'value':'area','label':'منطقة/قرية'"));
    expect(source, contains("'value':'activity','label':'نشاط'"));
    expect(source, contains("'inherit_parent_digits'"));
    expect(source, contains("update('parent_level'"));
    expect(source, contains("update('inherit_parent_digits'"));
    expect(source, contains("'ar':'تكويد فئات أصناف رئيسية (ترث كود النشاط)'"));
    expect(source, contains("if (key == 'category_code.main') return 'يرث رقمَي كود النشاط + رقمَي تسلسل للفئة الرئيسية';"));
    expect(source, contains(r"return '${config['prefix'] ?? 'Cat'}${segments.join()}';"));
    expect(source, contains("readOnly:!_isEditing || key.startsWith('category_code.'),"));
    expect(source, contains("'category_code.sub': {'prefix': 'Cat'"));
    expect(source, contains("'category_code.secondary': {'prefix': 'Cat'"));
    expect(source, contains("config['prefix'] = 'Cat';"));
    expect(source, contains("onChanged:(v)=>update('prefix',v),"));
  });
}
