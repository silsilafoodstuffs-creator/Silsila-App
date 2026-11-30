import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('category coding prefixes remain editable while typing and default to Cat', () {
    final source = File('lib/erp/screens/erp_program_policies_screen.dart').readAsStringSync();

    expect(source, contains(r"key:ValueKey('geo-prefix-${policy['key']}'),controller:_geoCodePrefixController(policy),"));
    expect(source, isNot(contains(r"key:ValueKey('geo-prefix-${policy['key']}-$prefix')")));
    expect(RegExp(r'void dispose\(\)').allMatches(source).length, 1);
    expect(source, contains("for (final controller in _geoCodePrefixControllers.values) { controller.dispose(); }"));
    expect(source, contains("'category_code.main': {'prefix':'Cat','digits':2,'parent_digits':2}"));
    expect(source, contains("'category_code.sub': {'prefix':'Cat','digits':2,'parent_digits':4}"));
    expect(source, contains("'category_code.secondary': {'prefix':'Cat','digits':2,'parent_digits':6}"));
    expect(source, contains("config['prefix'] = 'Cat';"));
    expect(source, contains("onChanged:(v)=>update('prefix',v.toUpperCase()),"));
  });
}
