import 'package:supabase_flutter/supabase_flutter.dart';

import 'erp_item_unit_conversion.dart';

/// Data access for ERP master records. Every query is company-scoped in the
/// client and must also be enforced by restrictive Supabase RLS policies.
class ErpMasterDataService {
  ErpMasterDataService({SupabaseClient? client})
      : _client = client ?? _defaultClient;

  final SupabaseClient? _client;

  static SupabaseClient? get _defaultClient {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  SupabaseClient get _db {
    final client = _client;
    if (client == null) {
      throw StateError('Supabase غير مهيأ. قم بتهيئته قبل استخدام بيانات ERP.');
    }
    return client;
  }

  Future<List<Map<String, dynamic>>> listBranches({
    required String companyId,
    bool activeOnly = true,
  }) async {
    _require(companyId, 'معرّف الشركة مطلوب.');
    var query = _db.from('erp_branches').select().eq('company_id', companyId);
    if (activeOnly) query = query.eq('is_active', true);
    final rows = await query.order('branch_code');
    return _maps(rows);
  }

  Future<void> saveBranch({
    String? id,
    required String companyId,
    String? code,
    required String name,
    String? phone,
    String? address,
    bool isMain = false,
    bool isActive = true,
  }) async {
    _require(companyId, 'معرّف الشركة مطلوب.');
    _require(name, 'اسم الفرع مطلوب.');
    final payload = <String, Object?>{
      'company_id': companyId,
      'branch_name': name.trim(),
      'phone': _nullable(phone),
      'address': _nullable(address),
      'is_main': isMain,
      'is_active': isActive,
    };
    if (id == null || id.trim().isEmpty) {
      payload['branch_code'] = '';
      await _db.from('erp_branches').insert(payload);
    } else {
      await _db.from('erp_branches').update(payload)
          .eq('id', id).eq('company_id', companyId);
    }
  }

  Future<List<Map<String, dynamic>>> listItemCategories({
    required String companyId,
    bool activeOnly = true,
  }) async {
    _require(companyId, 'معرّف الشركة مطلوب.');
    var query = _db.from('erp_item_categories').select('*,category_code:category_code,category_name:category_name,category_name_en:category_name_en').eq('company_id', companyId);
    if (activeOnly) query = query.eq('is_active', true);
    final rows = await query.order('category_name');
    return _maps(rows);
  }

  Future<void> saveItemCategory({
    String? id,
    required String companyId,
    String? parentId,
    String? code,
    required String name,
    bool isActive = true,
  }) async {
    _require(companyId, 'معرّف الشركة مطلوب.');

    _require(name, 'اسم الفئة مطلوب.');
    final payload = <String, Object?>{
      'company_id': companyId,
      'parent_id': _nullable(parentId),
      'category_name': name.trim(),
      'is_active': isActive,
    };
    if (id == null || id.trim().isEmpty) {
      payload['category_code'] = '';
      await _db.from('erp_item_categories').insert(payload);
    } else {
      await _db.from('erp_item_categories').update(payload)
          .eq('id', id).eq('company_id', companyId);
    }
  }

  Future<List<Map<String, dynamic>>> listItems({
    required String companyId,
    String? categoryId,
    String? search,
    bool activeOnly = true,
    int limit = 100,
  }) async {
    _require(companyId, 'معرّف الشركة مطلوب.');
    var query = _db.from('erp_items').select().eq('company_id', companyId);
    if (activeOnly) query = query.eq('is_active', true);
    if (categoryId != null && categoryId.trim().isNotEmpty) {
      query = query.eq('category_id', categoryId);
    }
    if (search != null && search.trim().isNotEmpty) {
      final term = _escapeLike(search.trim());
      query = query.or('item_name.ilike.%$term%,item_code.ilike.%$term%,barcode.ilike.%$term%');
    }
    final rows = await query.order('item_name').limit(limit.clamp(1, 500));
    return _maps(rows);
  }

  Future<void> saveItem({
    String? id,
    required String companyId,
    String? categoryId,
    String? code,
    String? barcode,
    required String name,
    String baseUnit = 'وحدة',
    String? middleUnit,
    String? minorUnit,
    num? majorInnerQuantity,
    num? middleInnerQuantity,
    num purchasePrice = 0,
    num salePrice = 0,
    num reorderLevel = 0,
    num taxRate = 0,
    bool expiryTracking = false,
    bool isActive = true,
  }) async {
    _require(companyId, 'معرّف الشركة مطلوب.');
    _require(name, 'اسم الصنف مطلوب.');
    final major = baseUnit.trim();
    if (major.isEmpty) throw ArgumentError('الوحدة الكبرى مطلوبة.');
    if (!purchasePrice.toDouble().isFinite || !salePrice.toDouble().isFinite ||
        !reorderLevel.toDouble().isFinite || !taxRate.toDouble().isFinite ||
        purchasePrice < 0 || salePrice < 0 || reorderLevel < 0 || taxRate < 0 || taxRate > 100) {
      throw ArgumentError('الأسعار وحد إعادة الطلب يجب أن تكون أرقامًا صالحة غير سالبة، والضريبة من 0 إلى 100.');
    }
    final middle = _nullable(middleUnit) ?? '';
    final minor = _nullable(minorUnit) ?? '';
    final hasMiddle = middle.isNotEmpty;
    final hasMinor = minor.isNotEmpty;
    if ((hasMiddle || hasMinor) && majorInnerQuantity == null) {
      throw ArgumentError('أدخل العدد الداخلي للوحدة الكبرى عند إضافة مستوى أصغر.');
    }
    if (!hasMiddle && !hasMinor && majorInnerQuantity != null) {
      throw ArgumentError('لا تدخل عددًا داخليًا دون تعريف وحدة أصغر.');
    }
    if (hasMiddle && hasMinor && middleInnerQuantity == null) {
      throw ArgumentError('أدخل العدد الداخلي للوحدة الوسطى قبل حفظ الصنف.');
    }
    if ((!hasMiddle && middleInnerQuantity != null) || (hasMiddle && !hasMinor && middleInnerQuantity != null)) {
      throw ArgumentError('العدد الداخلي للوحدة الوسطى لا يُستخدم إلا عند وجود وحدة صغرى بعدها.');
    }
    if (id != null && id.trim().isNotEmpty) {
      if (hasMiddle || hasMinor || majorInnerQuantity != null || middleInnerQuantity != null) {
        throw ArgumentError('تعديل وحدات صنف موجود يحتاج مسار تعديل يحافظ على وحدة أساس المخزون؛ لم نغيّر وحداته من الاستيراد العام.');
      }
      final payload = <String, Object?>{
        'company_id': companyId,
        'barcode': _nullable(barcode),
        'item_name': name.trim(),
        'purchase_price': purchasePrice,
        'sale_price': salePrice,
        'tax_rate': taxRate,
        'reorder_level': reorderLevel,
        'expiry_tracking': expiryTracking,
        'is_active': isActive,
      };
      final resolvedUpdateCategory = _nullable(categoryId) == null
          ? null
          : await _resolveCategoryId(companyId, categoryId);
      if (resolvedUpdateCategory != null) payload['category_id'] = resolvedUpdateCategory;
      await _db.from('erp_items').update(payload).eq('id', id).eq('company_id', companyId);
      return;
    }
    final resolvedCategoryId = await _resolveCategoryId(companyId, categoryId);
    final units = ErpItemUnitConversion.buildUnits(
      majorName: major,
      middleName: hasMiddle ? middle : null,
      minorName: hasMinor ? minor : null,
      majorInnerQuantity: (majorInnerQuantity ?? 1).toDouble(),
      middleInnerQuantity: (middleInnerQuantity ?? 1).toDouble(),
    );
    ErpItemUnitConversion.validateUnits(units);
    final resolvedBaseUnit = hasMinor ? minor : hasMiddle ? middle : major;
    final created = await _db.rpc('erp_create_item_with_units', params: {
      'p_item': {
        'company_id': companyId.trim(),
        'item_name': name.trim(),
        'item_name_en': '',
        'category_id': resolvedCategoryId,
        'barcode': _nullable(barcode),
        'base_unit': resolvedBaseUnit,
        'purchase_price': purchasePrice,
        'sale_price': salePrice,
        'tax_rate': taxRate,
        'reorder_level': reorderLevel,
        'expiry_tracking': expiryTracking,
      },
      'p_units': units,
    });
    if (created is! List || created.isEmpty || created.first is! Map) {
      throw StateError('لم يرجع الخادم بيانات الصنف بعد إنشاء الصنف ووحداته.');
    }
    final createdRow = Map<String, dynamic>.from(created.first as Map);
    final createdId = (createdRow['id'] ?? '').toString();
    if (createdId.isEmpty) throw StateError('تم إنشاء الصنف دون إرجاع معرّفه.');
    if (!isActive) {
      await _db.from('erp_items').update({'is_active': false})
          .eq('id', createdId).eq('company_id', companyId);
    }
  }

  Future<String> _resolveCategoryId(String companyId, String? categoryCodeOrId) async {
    final value = _nullable(categoryCodeOrId);
    if (value == null) throw ArgumentError('كود فئة الصنف مطلوب.');
    final byId = await _db.from('erp_item_categories').select('id')
        .eq('company_id', companyId).eq('id', value).eq('is_active', true).maybeSingle();
    if (byId != null) return (byId['id'] ?? '').toString();
    final byCode = await _db.from('erp_item_categories').select('id')
        .eq('company_id', companyId).eq('category_code', value).eq('is_active', true).maybeSingle();
    if (byCode == null) throw ArgumentError('كود الفئة غير موجود أو الفئة غير نشطة داخل الشركة الحالية.');
    return (byCode['id'] ?? '').toString();
  }
  Future<List<Map<String, dynamic>>> listParties({
    required String companyId,
    String? kind,
    String? search,
    bool activeOnly = true,
    int limit = 100,
  }) async {
    _require(companyId, 'معرّف الشركة مطلوب.');
    if (kind != null && !const {'supplier', 'customer', 'both'}.contains(kind)) {
      throw ArgumentError('نوع الطرف غير صالح.');
    }
    var query = _db.from('erp_parties').select().eq('company_id', companyId);
    if (activeOnly) query = query.eq('is_active', true);
    if (kind != null) query = query.eq('party_kind', kind);
    if (search != null && search.trim().isNotEmpty) {
      final term = _escapeLike(search.trim());
      query = query.or('party_name.ilike.%$term%,party_code.ilike.%$term%,phone.ilike.%$term%');
    }
    final rows = await query.order('party_name').limit(limit.clamp(1, 500));
    return _maps(rows);
  }

  Future<void> saveParty({
    String? id,
    required String companyId,
    String? code,
    required String name,
    required String kind,
    String? phone,
    String? whatsapp,
    String? email,
    String? taxNumber,
    String? address,
    String? governorate,
    String? district,
    num creditLimit = 0,
    num openingBalance = 0,
    bool isActive = true,
  }) async {
    _require(companyId, 'معرّف الشركة مطلوب.');
    _require(name, 'اسم الطرف مطلوب.');
    if (!const {'supplier', 'customer', 'both'}.contains(kind)) {
      throw ArgumentError('نوع الطرف يجب أن يكون supplier أو customer أو both.');
    }
    if (creditLimit < 0) throw ArgumentError('حد الائتمان لا يمكن أن يكون سالبًا.');
    final payload = <String, Object?>{
      'company_id': companyId,
      'party_name': name.trim(),
      'party_kind': kind,
      'phone': _nullable(phone),
      'whatsapp': _nullable(whatsapp),
      'email': _nullable(email),
      'tax_number': _nullable(taxNumber),
      'address': _nullable(address),
      'governorate': _nullable(governorate),
      'district': _nullable(district),
      'credit_limit': creditLimit,
      'opening_balance': openingBalance,
      'is_active': isActive,
    };
    if (id == null || id.trim().isEmpty) {
      payload['party_code'] = '';
      await _db.from('erp_parties').insert(payload);
    } else {
      await _db.from('erp_parties').update(payload)
          .eq('id', id).eq('company_id', companyId);
    }
  }

  static List<Map<String, dynamic>> _maps(dynamic rows) =>
      (rows as List)
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList(growable: false);

  static String? _nullable(String? value) {
    final clean = value?.trim();
    return clean == null || clean.isEmpty ? null : clean;
  }

  static String _escapeLike(String value) =>
      value.replaceAll(',', r'\,').replaceAll('%', r'\%').replaceAll('_', r'\_');

  static void _require(String value, String message) {
    if (value.trim().isEmpty) throw ArgumentError(message);
  }
}
