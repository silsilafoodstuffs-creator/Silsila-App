import 'package:flutter_test/flutter_test.dart';
import '../lib/erp/services/erp_item_unit_conversion.dart';

void main() {
  group('ErpItemUnitConversion', () {
    test('calculates cumulative carton, inner and sachet factors', () {
      final rows = ErpItemUnitConversion.buildUnits(
        majorName: 'كرتونة',
        middleName: 'علبة',
        minorName: 'ظرف',
        majorInnerQuantity: 24,
        middleInnerQuantity: 12,
      );
      expect(rows.map((r) => r['conversion_factor']).toList(), [288, 12, 1]);
      expect(rows.map((r) => r['unit_level']).toList(), [1, 2, 3]);
      expect(24 * 12, 288);
      expect(2 * 288, 576);
    });

    test('supports two levels without inventing a third level', () {
      final rows = ErpItemUnitConversion.buildUnits(
        majorName: 'كرتونة',
        middleName: 'علبة',
        majorInnerQuantity: 24,
      );
      expect(rows.length, 2);
      expect(rows.map((r) => r['conversion_factor']).toList(), [24, 1]);
    });

    test('creates hidden implicit middle level when it is skipped', () {
      final rows = ErpItemUnitConversion.buildUnits(
        majorName: 'كرتونة',
        minorName: 'ظرف',
        majorInnerQuantity: 288,
      );
      expect(rows.length, 3);
      expect(rows[1]['unit_name'], 'كرتونة');
      expect(rows[1]['conversion_factor'], 1);
      expect(rows[1]['is_implicit'], isTrue);
      expect(rows[1]['is_selectable'], isFalse);
      expect(rows[0]['is_selectable'], isTrue);
    });

    test('keeps distinct 1:1 packaging names selectable', () {
      final rows = ErpItemUnitConversion.buildUnits(
        majorName: 'عبوة 1 كجم',
        minorName: 'كجم',
        majorInnerQuantity: 1,
      );
      expect(rows.length, 3);
      expect(rows[0]['conversion_factor'], 1);
      expect(rows[0]['is_base_unit'], isFalse);
      expect(rows[0]['is_selectable'], isTrue);
      expect(rows[2]['is_base_unit'], isTrue);
      expect(rows[2]['is_selectable'], isTrue);
    });

    test('supports one-unit items as 1:1', () {
      final rows = ErpItemUnitConversion.buildUnits(
        majorName: 'قطعة',
        majorInnerQuantity: 1,
      );
      expect(rows.length, 1);
      expect(rows.single['conversion_factor'], 1);
      expect(rows.single['is_base_unit'], isTrue);
    });

    test('rejects duplicate unit names instead of silently hiding every level', () {
      expect(
        () => ErpItemUnitConversion.buildUnits(
          majorName: 'وحدة',
          middleName: 'وحدة',
          minorName: 'وحدة',
          majorInnerQuantity: 1,
          middleInnerQuantity: 1,
        ),
        throwsArgumentError,
      );
    });

    test('keeps the true base selectable when a larger level has factor one', () {
      final rows = ErpItemUnitConversion.buildUnits(
        majorName: 'عبوة',
        middleName: 'قطعة',
        majorInnerQuantity: 1,
      );
      expect(rows[0]['conversion_factor'], 1);
      expect(rows[0]['is_selectable'], isTrue);
      expect(rows[1]['is_base_unit'], isTrue);
      expect(rows[1]['is_selectable'], isTrue);
    });

    test('rejects repeated names when a conversion would be ambiguous', () {
      expect(
        () => ErpItemUnitConversion.buildUnits(
          majorName: 'كرتونة',
          middleName: 'كرتونة',
          minorName: 'ظرف',
          majorInnerQuantity: 24,
          middleInnerQuantity: 12,
        ),
        throwsArgumentError,
      );
    });

    test('validates contiguous levels, one base, and inner-to-factor consistency', () {
      final valid = ErpItemUnitConversion.buildUnits(
        majorName: 'كرتونة',
        middleName: 'علبة',
        minorName: 'كيس',
        majorInnerQuantity: 24,
        middleInnerQuantity: 10,
      );
      expect(() => ErpItemUnitConversion.validateUnits(valid), returnsNormally);

      final invalid = valid.map((row) => Map<String, dynamic>.from(row)).toList();
      invalid[1]['inner_quantity'] = 12;
      expect(() => ErpItemUnitConversion.validateUnits(invalid), throwsArgumentError);
    });

    test('rejects fractional package counts', () {
      expect(
        () => ErpItemUnitConversion.buildUnits(
          majorName: 'كرتونة',
          middleName: 'علبة',
          majorInnerQuantity: 1.5,
        ),
        throwsArgumentError,
      );
      expect(
        () => ErpItemUnitConversion.buildUnits(
          majorName: 'كرتونة',
          middleName: 'علبة',
          minorName: 'قطعة',
          majorInnerQuantity: 12,
          middleInnerQuantity: 2.5,
        ),
        throwsArgumentError,
      );
    });

    test('rejects non-finite or unrepresentable conversion counts', () {
      expect(
        () => ErpItemUnitConversion.buildUnits(
          majorName: 'كرتونة',
          middleName: 'علبة',
          majorInnerQuantity: double.infinity,
        ),
        throwsArgumentError,
      );
      expect(
        () => ErpItemUnitConversion.buildUnits(
          majorName: 'كرتونة',
          middleName: 'علبة',
          majorInnerQuantity: 0.0000001,
        ),
        throwsArgumentError,
      );
    });

    test('preserves the historical major-unit stock base when editing old items', () {
      final rows = ErpItemUnitConversion.buildLegacyUnits(
        majorName: 'كرتونة',
        middleName: 'علبة',
        minorName: 'ظرف',
        majorInnerQuantity: 24,
        middleInnerQuantity: 12,
      );
      expect(rows.map((r) => r['conversion_factor']).toList(), [1, 0.041667, 0.003472]);
      expect(rows.map((r) => r['is_base_unit']).toList(), [true, false, false]);
      expect(rows.map((r) => r['inner_quantity']).toList(), [24, 12, null]);
      expect(() => ErpItemUnitConversion.validateLegacyUnits(rows), returnsNormally);
    });

    test('allows existing terminal legacy metadata to be preserved without using it as a ratio', () {
      final rows = ErpItemUnitConversion.buildLegacyUnits(
        majorName: 'كرتونة',
        middleName: 'شوال',
        minorName: 'كيلوجرام',
        majorInnerQuantity: 20,
        middleInnerQuantity: 25,
      );
      rows.last['inner_quantity'] = 500;
      expect(() => ErpItemUnitConversion.validateLegacyUnits(rows), returnsNormally);
    });

    test('preserves a two-level legacy unit without inventing a middle level', () {
      final rows = ErpItemUnitConversion.buildLegacyUnits(
        majorName: 'باكو',
        minorName: 'قطعة',
        majorInnerQuantity: 80,
      );
      expect(rows.length, 2);
      expect(rows.map((r) => r['conversion_factor']).toList(), [1, 0.0125]);
      expect(rows.first['is_base_unit'], isTrue);
      expect(rows.last['is_base_unit'], isFalse);
    });

    test('rejects non-positive inner quantities', () {
      expect(
        () => ErpItemUnitConversion.buildUnits(
          majorName: 'كرتونة',
          middleName: 'علبة',
          minorName: 'ظرف',
          majorInnerQuantity: 0,
          middleInnerQuantity: 12,
        ),
        throwsArgumentError,
      );
    });

    test('prices each level proportionally to its cumulative factor', () {
      expect(ErpItemUnitConversion.priceForUnit(
        majorUnitPrice: 288,
        selectedConversionFactor: 12,
        largestConversionFactor: 288,
      ), 12);
      expect(ErpItemUnitConversion.priceForUnit(
        majorUnitPrice: 288,
        selectedConversionFactor: 1,
        largestConversionFactor: 288,
      ), 1);
    });
  });
}
