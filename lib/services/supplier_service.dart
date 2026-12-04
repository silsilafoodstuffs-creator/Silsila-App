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

  /// جلب الموردين أصحاب الحسابات المعتمدة في دليل السوق العام.
  Future<List<Map<String, dynamic>>> getSuppliers({
    String? activityType,
    String? supplierType,
    String? search,
    int limit = 100,
  }) async {
    if (limit < 1 || limit > 200) {
      throw ArgumentError('يجب أن يكون الحد بين 1 و200.');
    }

    var query = _requireClient
        .from('supplier_directory')
        .select(
          'id, full_name, activity_type, supplier_type, '
          'governorate, district, account_status',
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

    final response = await query
        .order('full_name', ascending: true)
        .limit(limit);

    return List<Map<String, dynamic>>.from(response);
  }

  /// جلب موردي الشركة المسجلين في ERP لعرضهم داخل نطاق الشركة فقط.
  /// يعتمد العرض على RLS في erp_parties ولا يعرض بيانات الاتصال أو الأرصدة.
  Future<List<Map<String, dynamic>>> getErpSuppliers({
    required String companyId,
    String? classification,
    String? search,
    int limit = 200,
  }) async {
    final cleanCompanyId = _clean(companyId);
    if (cleanCompanyId == null) {
      throw ArgumentError('معرّف الشركة مطلوب لعرض مورديها.');
    }
    if (limit < 1 || limit > 2000) {
      throw ArgumentError('يجب أن يكون الحد بين 1 و2000.');
    }

    var query = _requireClient
        .from('erp_supplier_marketplace_directory')
        .select(
          'id, company_id, party_code, party_name, business_classification',
        )
        .eq('company_id', cleanCompanyId);

    final cleanClassification = _clean(classification);
    final term = _clean(search);

    if (cleanClassification != null) {
      query = query.eq('business_classification', cleanClassification);
    }
    if (term != null) {
      query = query.ilike('party_name', '%${_escapeLike(term)}%');
    }

    final response = await query
        .order('party_code', ascending: true)
        .limit(limit);

    return List<Map<String, dynamic>>.from(response);
  }

  /// جلب الموردين الذين وافقت الشركة صراحةً على نشر أسمائهم في دليل السوق.
  /// يعرض الاسم والتصنيف والنشاط فقط؛ ولا يتطلب حساب مورد أو يكشف بيانات ERP الخاصة.
  Future<List<Map<String, dynamic>>> getPublicErpSuppliers({
    required String activityCode,
    String? search,
    int limit = 200,
  }) async {
    if (limit < 1 || limit > 500) {
      throw ArgumentError('يجب أن يكون الحد بين 1 و500.');
    }

    var query = _requireClient
        .from('erp_supplier_public_directory')
        .select(
          'id, party_code, party_name, business_classification, '
          'activity_code, activity_name',
        );

    final cleanActivityCode = _clean(activityCode);
    if (cleanActivityCode == null || cleanActivityCode.length > 80) {
      throw ArgumentError('كود النشاط مطلوب وصالح لعرض الموردين.');
    }
    query = query.eq('activity_code', cleanActivityCode);
    final term = _clean(search);
    if (term != null) {
      query = query.ilike('party_name', '%${_escapeLike(term)}%');
    }

    final response = await query
        .order('party_code', ascending: true)
        .limit(limit);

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
          'governorate, district, account_status',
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
        .replaceAll(r'\\', r'\\\\')
        .replaceAll('%', r'\\%')
        .replaceAll('_', r'\\_');
  }
}
