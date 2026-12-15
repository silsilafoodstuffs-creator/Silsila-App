import 'package:supabase_flutter/supabase_flutter.dart';

class ReviewService {
  ReviewService({SupabaseClient? client}) : _client = client;

  final SupabaseClient? _client;

  SupabaseClient get _requireClient {
    final client = _client;
    if (client != null) return client;
    try {
      return Supabase.instance.client;
    } catch (_) {
      throw StateError('اتصال Supabase غير متاح. يرجى المحاولة لاحقًا.');
    }
  }

  String get _userId {
    final user = _requireClient.auth.currentUser;
    if (user == null) throw StateError('يجب تسجيل الدخول أولاً.');
    return user.id;
  }

  /// Fetch actual review summaries for a set of profile IDs in one query.
  Future<Map<String, Map<String, dynamic>>> getRatings(List<String> reviewedUserIds) async {
    final ids = reviewedUserIds.map((id) => id.trim()).where((id) => id.isNotEmpty).toSet().toList();
    if (ids.isEmpty) return <String, Map<String, dynamic>>{};
    final response = await _requireClient.from('reviews')
        .select('reviewed_user_id,rating').inFilter('reviewed_user_id', ids);
    final grouped = <String, List<double>>{};
    for (final row in _mapRows(response)) {
      final id = (row['reviewed_user_id'] ?? '').toString();
      final value = row['rating'];
      final rating = value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '');
      if (id.isEmpty || rating == null || !rating.isFinite || rating < 1 || rating > 5) continue;
      (grouped[id] ??= <double>[]).add(rating);
    }
    return {
      for (final entry in grouped.entries)
        entry.key: {
          'average': double.parse((entry.value.reduce((a, b) => a + b) / entry.value.length).toStringAsFixed(1)),
          'count': entry.value.length,
        },
    };
  }

  /// Actual aggregate for any account type: supplier, customer, or shipping company.
  Future<Map<String, dynamic>> getRating(String reviewedUserId) async {
    final target = _requiredText(reviewedUserId, 'معرّف الحساب مطلوب.');
    final response = await _requireClient.from('reviews').select('rating').eq('reviewed_user_id', target);
    final rows = _mapRows(response);
    var total = 0.0;
    var count = 0;
    for (final row in rows) {
      final value = row['rating'];
      final rating = value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '');
      if (rating == null || !rating.isFinite || rating < 1 || rating > 5) continue;
      total += rating;
      count++;
    }
    return {'average': count == 0 ? null : double.parse((total / count).toStringAsFixed(1)), 'count': count};
  }

  Future<Map<String, dynamic>> getSupplierRating(String supplierId) => getRating(supplierId);

  Future<List<Map<String, dynamic>>> getReviews(String reviewedUserId, {int limit = 100}) async {
    _validateLimit(limit);
    final target = _requiredText(reviewedUserId, 'معرّف الحساب مطلوب.');
    final response = await _requireClient.from('reviews')
        .select('id,reviewer_id,reviewed_user_id,order_id,delivery_id,rating,comment,created_at')
        .eq('reviewed_user_id', target).order('created_at', ascending: false).limit(limit);
    return _mapRows(response);
  }

  Future<List<Map<String, dynamic>>> getSupplierReviews(String supplierId, {int limit = 100}) =>
      getReviews(supplierId, limit: limit);

  /// A verified rating between two participants in a completed order/delivery.
  /// Database RLS validates the participant relationship and completion status.
  Future<Map<String, dynamic>> addParticipantReview({
    required String reviewedUserId,
    required String orderId,
    String? deliveryId,
    required int rating,
    String? comment,
  }) async {
    _validateRating(rating);
    final target = _requiredText(reviewedUserId, 'الحساب المراد تقييمه مطلوب.');
    final parsedOrderId = int.tryParse(_requiredText(orderId, 'رقم الطلب مطلوب.'));
    if (parsedOrderId == null || parsedOrderId <= 0) throw ArgumentError('رقم الطلب المرتبط بالتقييم غير صحيح.');
    final reviewerId = _userId;
    if (target == reviewerId) throw ArgumentError('لا يمكنك تقييم حسابك الشخصي.');
    final cleanDeliveryId = deliveryId == null || deliveryId.trim().isEmpty
        ? null : _requiredText(deliveryId, 'معرّف عملية التوصيل غير صحيح.');
    final response = await _requireClient.from('reviews').insert({
      'reviewer_id': reviewerId,
      'reviewed_user_id': target,
      'order_id': parsedOrderId,
      'delivery_id': cleanDeliveryId,
      'rating': rating,
      'comment': _cleanComment(comment),
    }).select().single();
    return Map<String, dynamic>.from(response);
  }

  Future<Map<String, dynamic>> addReview({
    required String supplierId,
    required String orderId,
    required int rating,
    String? comment,
  }) => addParticipantReview(reviewedUserId: supplierId, orderId: orderId, rating: rating, comment: comment);

  Future<Map<String, dynamic>> updateReview({required String reviewId, required int rating, String? comment}) async {
    _validateRating(rating);
    final cleanReviewId = _requiredText(reviewId, 'معرّف التقييم مطلوب.');
    final response = await _requireClient.from('reviews').update({
      'rating': rating, 'comment': _cleanComment(comment),
    }).eq('id', cleanReviewId).eq('reviewer_id', _userId).select().maybeSingle();
    if (response == null) throw StateError('لم يتم العثور على التقييم أو لا تملك صلاحية تعديله.');
    return Map<String, dynamic>.from(response);
  }

  Future<void> deleteReview(String reviewId) async {
    final cleanReviewId = _requiredText(reviewId, 'معرّف التقييم مطلوب.');
    await _requireClient.from('reviews').delete().eq('id', cleanReviewId).eq('reviewer_id', _userId);
  }

  void _validateRating(int rating) {
    if (rating < 1 || rating > 5) throw ArgumentError('التقييم يجب أن يكون من نجمة إلى خمس نجوم.');
  }

  void _validateLimit(int limit) {
    if (limit < 1 || limit > 200) throw ArgumentError('يجب أن يكون الحد بين 1 و200.');
  }

  String _requiredText(String value, String errorMessage) {
    final cleaned = value.trim();
    if (cleaned.isEmpty) throw ArgumentError(errorMessage);
    if (cleaned.length > 200 || cleaned.contains(r'\n') || cleaned.contains(r'\r')) throw ArgumentError('معرّف البيانات غير صالح.');
    return cleaned;
  }

  String? _cleanComment(String? value) {
    final cleaned = value?.trim();
    if (cleaned == null || cleaned.isEmpty) return null;
    if (cleaned.length > 3000) throw ArgumentError('تعليق التقييم يجب ألا يتجاوز 3000 حرف.');
    return cleaned;
  }

  List<Map<String, dynamic>> _mapRows(dynamic response) {
    if (response is! List) throw StateError('تعذر قراءة بيانات التقييمات.');
    return response.whereType<Map>().map((row) => Map<String, dynamic>.from(row)).toList(growable: false);
  }
}
