import 'package:supabase_flutter/supabase_flutter.dart';

class SupplierService {
  SupplierService({SupabaseClient? client})
      : _client = client ?? _defaultClient;

  final SupabaseClient? _client;

  static SupabaseClient? get _defaultClient {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  SupabaseClient get _requireClient {
    final client = _client;

    if (client == null) {
      throw StateError('اتصال Supabase غير متاح.');
    }

    return client;
  }

  /// جلب الموردين مع تطبيق المرشحات داخل قاعدة البيانات قبل الحد.
  Future<List<Map<String, dynamic>>> getSuppliers({
    String? activityType,
    String? supplierType,
    String? search,
    int limit = 100,
    int offset = 0,
  }) async {
    if (limit < 1 || limit > 200) {
      throw ArgumentError('يجب أن يكون الحد بين 1 و200.');
    }
    if (offset < 0) {
      throw ArgumentError('بداية صفحة الموردين غير صالحة.');
    }

    var query = _requireClient
        .from('supplier_directory')
        .select(
          'id, full_name, activity_type, supplier_type, '
          'governorate, district, account_status, minimum_invoice, maximum_invoice, '
          'minimum_cartons, maximum_cartons, price_policy, accepts_negotiation, rating_profile_id',
        );

    final activity = _clean(activityType);
    final type = _clean(supplierType);
    final term = _clean(search);

    if (activity != null) {
      query = query.eq('activity_type', activity);
    }

    if (type != null) {
      query = query.eq('supplier_type', type);
    }

    if (term != null) {
      query = query.ilike('full_name', '%${_escapeLike(term)}%');
    }

    // Stable ordering is required when the caller requests consecutive pages.
    final response = await query
        .order('full_name', ascending: true)
        .order('id', ascending: true)
        .range(offset, offset + limit - 1);

    return List<Map<String, dynamic>>.from(response);
  }

  /// جلب بيانات مورد واحد باستخدام معرّف حسابه.
  Future<Map<String, dynamic>?> getSupplierById(
    String supplierId,
  ) async {
    final cleanId = _clean(supplierId);

    if (cleanId == null) {
      throw ArgumentError('معرّف المورد مطلوب.');
    }

    if (cleanId.length > 200) {
      throw ArgumentError('معرّف المورد طويل أكثر من اللازم.');
    }

    final response = await _requireClient
        .from('supplier_directory')
        .select(
          'id, full_name, activity_type, supplier_type, '
          'governorate, district, account_status, minimum_invoice, maximum_invoice, '
          'minimum_cartons, maximum_cartons, price_policy, accepts_negotiation, rating_profile_id',
        )
        .eq('id', cleanId)
        .maybeSingle();

    if (response == null) return null;

    return Map<String, dynamic>.from(response);
  }

  /// جلب التفاصيل العامة لمورد واحد.
  Future<Map<String, dynamic>?> getSupplierDetails(
    String supplierId,
  ) async {
    final cleanId = _clean(supplierId);

    if (cleanId == null) {
      throw ArgumentError('معرّف المورد مطلوب.');
    }

    if (cleanId.length > 200) {
      throw ArgumentError('معرّف المورد طويل أكثر من اللازم.');
    }

    final response = await _requireClient
        .from('supplier_public_details')
        .select()
        .eq('supplier_id', cleanId)
        .maybeSingle();

    if (response == null) return null;

    return Map<String, dynamic>.from(response);
  }

  /// جلب شعارات وبيانات الموردين العامة دفعة واحدة لقائمة عروض الأصناف.
  Future<List<Map<String, dynamic>>> getSupplierDetailsByIds(
    Iterable<String> supplierIds,
  ) async {
    final ids = supplierIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (ids.isEmpty) return <Map<String, dynamic>>[];
    final response = await _requireClient
        .from('supplier_public_details')
        .select('supplier_id, business_name, logo_url, minimum_invoice, maximum_invoice, minimum_items, accepts_negotiation, price_policy')
        .inFilter('supplier_id', ids);
    return List<Map<String, dynamic>>.from(response);
  }

  /// تنظيف النصوص وتحويل الفارغ إلى null.
  String? _clean(String? value) {
    final result = value?.trim();

    if (result == null || result.isEmpty) {
      return null;
    }

    return result;
  }

  /// تهريب الرموز الخاصة بأنماط البحث.
  String _escapeLike(String value) {
    return value
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
  }
}
