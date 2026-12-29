class ErpItemUnitConversion {
  static const double _factorMax = 99999999.999999;
  static const double _factorMin = 0.000001;

  static List<Map<String, dynamic>> buildUnits({
    required String majorName,
    String? middleName,
    String? minorName,
    required double majorInnerQuantity,
    double middleInnerQuantity = 1,
  }) {
    final major = majorName.trim();
    final middle = middleName?.trim() ?? '';
    final minor = minorName?.trim() ?? '';
    final hasMiddle = middle.isNotEmpty;
    final hasMinor = minor.isNotEmpty;
    if (major.isEmpty) throw ArgumentError('الوحدة الكبرى مطلوبة.');
    if ((hasMiddle || hasMinor) && (!majorInnerQuantity.isFinite || majorInnerQuantity < 1 || majorInnerQuantity != majorInnerQuantity.roundToDouble())) {
      throw ArgumentError('عدد الوحدات داخل الوحدة الكبرى يجب أن يكون عددًا صحيحًا موجبًا.');
    }
    if (hasMiddle && hasMinor && (!middleInnerQuantity.isFinite || middleInnerQuantity < 1 || middleInnerQuantity != middleInnerQuantity.roundToDouble())) {
      throw ArgumentError('عدد الوحدات الصغرى داخل الوحدة الوسطى يجب أن يكون عددًا صحيحًا موجبًا.');
    }
    final names = <String>[major, if (hasMiddle) middle, if (hasMinor) minor];
    final normalizedNames = names.map(_key).toList(growable: false);
    if (normalizedNames.toSet().length != normalizedNames.length) {
      throw ArgumentError('أسماء الوحدات الكبرى والوسطى والصغرى يجب أن تكون مختلفة. إذا كانت العبوة مستوى واحدًا، أدخل وحدة واحدة فقط.');
    }
    final rows = <Map<String, dynamic>>[];
    if (hasMiddle && hasMinor) {
      final middleFactor = _factor(middleInnerQuantity);
      final majorFactor = _factor(majorInnerQuantity * middleInnerQuantity);
      rows.add(_row(1, major, majorFactor, false, majorInnerQuantity));
      rows.add(_row(2, middle, middleFactor, false, middleInnerQuantity));
      rows.add(_row(3, minor, 1, true, null));
    } else if (hasMiddle) {
      rows.add(_row(1, major, _factor(majorInnerQuantity), false, majorInnerQuantity));
      rows.add(_row(2, middle, 1, true, null));
    } else if (hasMinor) {
      rows.add(_row(1, major, _factor(majorInnerQuantity), false, majorInnerQuantity));
      rows.add({..._row(2, major, 1, false, 1), 'is_implicit': true, 'is_selectable': false});
      rows.add(_row(3, minor, 1, true, null));
    } else {
      rows.add(_row(1, major, 1, true, null));
    }
    // Distinctly named 1:1 packaging units remain selectable. The database
    // selectability trigger hides only duplicate names and implicit placeholders.
    validateUnits(rows);
    return rows;
  }

  /// Builds units for historical items whose stock base is the major unit.
  /// This preserves existing base_quantity semantics while editing old records.
  static List<Map<String, dynamic>> buildLegacyUnits({
    required String majorName,
    String? middleName,
    String? minorName,
    required double majorInnerQuantity,
    double middleInnerQuantity = 1,
  }) {
    final major = majorName.trim();
    final middle = middleName?.trim() ?? '';
    final minor = minorName?.trim() ?? '';
    final hasMiddle = middle.isNotEmpty;
    final hasMinor = minor.isNotEmpty;
    if (major.isEmpty) throw ArgumentError('الوحدة الكبرى مطلوبة.');
    if ((hasMiddle || hasMinor) &&
        (!majorInnerQuantity.isFinite || majorInnerQuantity < 1)) {
      throw ArgumentError('عدد الوحدات داخل الوحدة الكبرى يجب أن يكون رقمًا صالحًا لا يقل عن 1.');
    }
    if (hasMiddle && hasMinor &&
        (!middleInnerQuantity.isFinite || middleInnerQuantity < 1)) {
      throw ArgumentError('عدد الوحدات داخل الوحدة الوسطى يجب أن يكون رقمًا صالحًا لا يقل عن 1.');
    }
    final names = <String>[major, if (hasMiddle) middle, if (hasMinor) minor];
    if (names.map(_key).toSet().length != names.length) {
      throw ArgumentError('أسماء مستويات الوحدة يجب أن تكون مختلفة.');
    }

    final rows = <Map<String, dynamic>>[];
    if (hasMiddle && hasMinor) {
      rows.add(_row(1, major, 1, true, majorInnerQuantity));
      rows.add(_row(2, middle, _factor(1 / majorInnerQuantity), false, middleInnerQuantity));
      rows.add(_row(3, minor, _factor(1 / (majorInnerQuantity * middleInnerQuantity)), false, null));
    } else if (hasMiddle) {
      rows.add(_row(1, major, 1, true, majorInnerQuantity));
      rows.add(_row(2, middle, _factor(1 / majorInnerQuantity), false, null));
    } else if (hasMinor) {
      rows.add(_row(1, major, 1, true, majorInnerQuantity));
      rows.add(_row(2, minor, _factor(1 / majorInnerQuantity), false, null));
    } else {
      rows.add(_row(1, major, 1, true, null));
    }

    // Keep distinctly named 1:1 packaging levels selectable, matching the
    // database trigger; duplicate manual names are rejected above.
    validateLegacyUnits(rows);
    return rows;
  }

  static void validateLegacyUnits(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty || rows.length > 3) {
      throw ArgumentError('يجب تعريف مستوى واحد إلى ثلاثة مستويات للوحدة.');
    }
    final sorted = [...rows]
      ..sort((a, b) => (a['unit_level'] as num).compareTo(b['unit_level'] as num));
    final names = <String>{};
    for (var index = 0; index < sorted.length; index++) {
      final row = sorted[index];
      final level = row['unit_level'];
      if (level is! num || level.toInt() != index + 1) {
        throw ArgumentError('مستويات الوحدات القديمة يجب أن تكون متتابعة من الكبرى إلى الصغرى.');
      }
      final name = (row['unit_name'] ?? '').toString().trim();
      if (name.isEmpty || !names.add(_key(name))) {
        throw ArgumentError('اسم كل وحدة مطلوب ويجب ألا يتكرر.');
      }
      final factor = row['conversion_factor'];
      if (factor is! num || !factor.toDouble().isFinite ||
          factor <= 0 || factor > 1 || factor < _factorMin) {
        throw ArgumentError('معامل الوحدة التاريخية يجب أن يكون بين صفر و1.');
      }
      if (index == 0) {
        if (row['is_base_unit'] != true ||
            (factor.toDouble() - 1).abs() > 0.000001 ||
            row['is_selectable'] != true) {
          throw ArgumentError('يجب الحفاظ على الوحدة الكبرى التاريخية كوحدة أساس بمعامل 1.');
        }
      } else {
        if (row['is_base_unit'] == true) {
          throw ArgumentError('لا يجوز تغيير الوحدة الأساسية التاريخية عند تعديل وحدات الصنف.');
        }
      }
      if (index < sorted.length - 1) {
        final innerValue = row['inner_quantity'];
        if (innerValue is! num || !innerValue.toDouble().isFinite || innerValue < 1 || innerValue.toDouble() != innerValue.toDouble().roundToDouble()) {
          throw ArgumentError('العدد الداخلي بين مستويات الوحدة يجب أن يكون عددًا صحيحًا موجبًا.');
        }
        final childFactor = (sorted[index + 1]['conversion_factor'] as num).toDouble();
        final expectedParent = childFactor * innerValue.toDouble();
        final tolerance = 0.000001 * (innerValue.toDouble() + 1) + 0.000000001;
        if ((factor.toDouble() - expectedParent).abs() > tolerance) {
          throw ArgumentError('معامل التحويل لا يطابق العدد الداخلي بين مستويات الوحدة التاريخية.');
        }
      } else {
        final terminalValue = row['inner_quantity'];
        if (terminalValue != null &&
            (terminalValue is! num ||
                !terminalValue.toDouble().isFinite ||
                terminalValue < 1 ||
                terminalValue.toDouble() != terminalValue.toDouble().roundToDouble())) {
          throw ArgumentError('قيمة الوحدة النهائية يجب أن تكون فارغة أو عددًا صحيحًا موجبًا.');
        }
      }
    }
  }

  static void validateUnits(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty || rows.length > 3) throw ArgumentError('يجب تعريف مستوى واحد إلى ثلاثة مستويات للوحدة.');
    final sorted = [...rows]..sort((a, b) => (a['unit_level'] as num).compareTo(b['unit_level'] as num));
    final names = <String>{};
    var baseCount = 0;
    for (var index = 0; index < sorted.length; index++) {
      final row = sorted[index];
      final level = row['unit_level'];
      if (level is! num || level.toInt() != index + 1) throw ArgumentError('مستويات الوحدات يجب أن تكون متتابعة من الكبرى إلى الصغرى دون فجوات.');
      final name = (row['unit_name'] ?? '').toString().trim();
      final isImplicit = row['is_implicit'] == true;
      if (name.isEmpty || (!isImplicit && !names.add(_key(name)))) throw ArgumentError('اسم كل مستوى وحدة مطلوب ويجب ألا يتكرر داخل الصنف.');
      final factorValue = row['conversion_factor'];
      if (factorValue is! num || !factorValue.toDouble().isFinite || factorValue <= 0 || factorValue > _factorMax || factorValue < _factorMin) {
        throw ArgumentError('معامل التحويل يجب أن يكون موجبًا وقابلًا للتخزين بدقة 6 منازل عشرية.');
      }
      final isBase = row['is_base_unit'] == true;
      final isSelectable = row['is_selectable'] == true;
      if (isBase) {
        baseCount++;
        if (index != sorted.length - 1 || (factorValue.toDouble() - 1).abs() > 0.000001 || row['inner_quantity'] != null || !isSelectable || isImplicit) {
          throw ArgumentError('الوحدة الصغرى وحدها يجب أن تكون وحدة الأساس بمعامل 1 وقابلة للاختيار.');
        }
      } else {
        if (index == sorted.length - 1) throw ArgumentError('آخر مستوى في التسلسل يجب أن يكون وحدة الأساس.');
        final innerValue = row['inner_quantity'];
        if (innerValue is! num || !innerValue.toDouble().isFinite || innerValue < 1 || innerValue.toDouble() != innerValue.toDouble().roundToDouble()) {
          throw ArgumentError('العدد الداخلي لكل وحدة غير أساسية يجب أن يكون عددًا صحيحًا موجبًا.');
        }
        if (isImplicit && isSelectable) throw ArgumentError('الوحدة الضمنية يجب أن تكون مخفية وغير قابلة للاختيار.');
        final child = sorted[index + 1];
        final childFactor = (child['conversion_factor'] as num).toDouble();
        final inner = innerValue.toDouble();
        final expectedParentFactor = childFactor * inner;
        final precisionTolerance = 0.000001 * (inner + 1) + 0.000000001;
        if ((factorValue.toDouble() - expectedParentFactor).abs() > precisionTolerance) {
          throw ArgumentError('معامل التحويل لا يطابق العدد الداخلي بين ' + name + ' والوحدة الأصغر التالية.');
        }
      }
    }
    if (baseCount != 1) throw ArgumentError('يجب تحديد وحدة أساس واحدة فقط لكل صنف.');
  }

  static double _factor(double value) {
    if (!value.isFinite || value <= 0) throw ArgumentError('معامل التحويل يجب أن يكون رقمًا موجبًا صالحًا.');
    final rounded = double.parse(value.toStringAsFixed(6));
    if (rounded < _factorMin || rounded > _factorMax) throw ArgumentError('معامل التحويل خارج النطاق المسموح به في قاعدة البيانات.');
    return rounded;
  }

  static Map<String, dynamic> _row(int level, String name, double factor, bool base, double? inner) => {
    'unit_code': 'LEVEL_$level', 'unit_name': name, 'conversion_factor': factor,
    'is_base_unit': base, 'unit_level': level, 'inner_quantity': inner,
    'is_implicit': false, 'is_selectable': true,
  };
  static String _key(dynamic value) => value.toString().trim().toLowerCase();

  static double priceForUnit({required double majorUnitPrice, required double selectedConversionFactor, required double largestConversionFactor}) {
    if (!majorUnitPrice.isFinite || !selectedConversionFactor.isFinite || !largestConversionFactor.isFinite || majorUnitPrice < 0 || selectedConversionFactor <= 0 || largestConversionFactor <= 0) {
      throw ArgumentError('السعر ومعاملات التحويل يجب أن تكون أرقامًا صالحة.');
    }
    return majorUnitPrice * selectedConversionFactor / largestConversionFactor;
  }
}