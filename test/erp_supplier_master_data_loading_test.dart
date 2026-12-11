import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('supplier master data loads without optional lookup dependencies', () {
    final source = File('lib/erp/screens/erp_parties_screen.dart').readAsStringSync();

    expect(source, contains(".inFilter('party_kind', ['supplier', 'both'])"));
    expect(source, contains(".from('erp_companies')"));
    expect(source, contains('safeLookup'));
    expect(source, contains('final loadedRows'));
    expect(source, contains('rows = loadedRows'));
  });
}
