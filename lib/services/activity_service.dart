import 'package:supabase_flutter/supabase_flutter.dart';

class ActivityService {
  ActivityService({SupabaseClient? client})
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

  /// قائمة الأنشطة الاحتياطية عند تعذر الاتصال بقاعدة البيانات.
  // Keep the offline fallback in the same order and with the same labels
  // as supabase/02_activity_classifications.sql and the app activity catalog.
  static const List<Map<String, String>> fallbackActivities = [
    {'code':'Act01','name':'مواد غذائية ومنظفات'},
    {'code':'Act02','name':'ملابس واكسسوارات'},
    {'code':'Act03','name':'أجهزة وإلكترونيات'},
    {'code':'Act04','name':'عقارات ولوازم بناء'},
    {'code':'Act05','name':'سيارات ومعدات'},
    {'code':'Act06','name':'خدمات شحن ونقل'},
    {'code':'Act07','name':'أثاث وديكورات'},
    {'code':'Act08','name':'كتب ومطبوعات'},
    {'code':'Act09','name':'أنشطة أخرى'},
  ];

  /// تحميل الأنشطة المفعّلة والمصرّح بعرضها في التطبيق من المصدر الموحد.
  /// لا نعرض قائمة ثابتة عند فشل الاتصال أو عندما تكون القائمة فارغة؛
  /// لأن ذلك قد يُظهر نشاطًا أخفاه مسؤول النظام.
  Future<List<Map<String, dynamic>>> getActivities({bool includeHidden = false}) async {
    try {
      var query = _requireClient
          .from('activity_types')
          .select('id,code,name,name_en,sort_order,is_active,show_in_app');
      // Keep non-admin and guest reads server-filtered. Only administrators
      // receive the complete master list, including hidden/inactive entries.
      if (!includeHidden) {
        query = query.eq('is_active', true).eq('show_in_app', true);
      }
      final response = await query.order('sort_order', ascending: true);
      return List<Map<String, dynamic>>.from(response);
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  /// البحث عن نشاط بالاسم أو الرمز أو المعرّف.
  Future<Map<String, dynamic>?> findActivity(
    String value, {bool includeHidden = false}
  ) async {
    final searchValue = value.trim();

    if (searchValue.isEmpty) {
      return null;
    }

    final activities = await getActivities(includeHidden: includeHidden);

    for (final activity in activities) {
      final name = activity['name']?.toString().trim() ?? '';
      final code = activity['code']?.toString().trim() ?? '';
      final id = activity['id']?.toString().trim() ?? '';

      if (name == searchValue ||
          code == searchValue ||
          id == searchValue) {
        return Map<String, dynamic>.from(activity);
      }
    }

    return null;
  }

  /// التحقق من وجود نشاط محدد.
  Future<bool> isValidActivity(String value) async {
    final activity = await findActivity(value);
    return activity != null;
  }

  /// جلب أسماء الأنشطة فقط لعرضها في القوائم.
  Future<List<String>> getActivityNames({bool includeHidden = false}) async {
    final activities = await getActivities(includeHidden: includeHidden);

    return activities
        .map((activity) => activity['name']?.toString().trim() ?? '')
        .where((name) => name.isNotEmpty)
        .toList(growable: false);
  }
}
