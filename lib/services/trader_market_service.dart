import 'package:supabase_flutter/supabase_flutter.dart';

class TraderMarketService {
  TraderMarketService({SupabaseClient? client}) : _client = client;

  final SupabaseClient? _client;

  SupabaseClient get _requireClient {
    if (_client != null) {
      return _client;
    }

    try {
      return Supabase.instance.client;
    } catch (_) {
      throw StateError(
        'اتصال Supabase غير متاح. يرجى المحاولة لاحقًا.',
      );
    }
  }

  String get _userId {
    final user = _requireClient.auth.currentUser;

    if (user == null) {
      throw StateError('يجب تسجيل الدخول أولاً.');
    }

    return user.id;
  }

  /// جلب منشورات سوق التجار الأحدث.
  Future<List<Map<String, dynamic>>> getPosts({
    String? activityType,
    String? postType,
    int limit = 100,
  }) async {
    if (limit < 1 || limit > 200) {
      throw ArgumentError('يجب أن يكون الحد بين 1 و200.');
    }

    var query = _requireClient
        .from('trader_market_posts')
        .select()
        .eq('is_active', true)
        .eq('status', 'active')
        .gt('expires_at', DateTime.now().toUtc().toIso8601String());

    final activity = _clean(activityType);
    if (activity != null) {
      query = query.eq('activity_type', activity);
    }

    final type = _clean(postType);
    if (type != null) {
      query = query.eq('post_type', type);
    }

    final response = await query
        .order('created_at', ascending: false)
        .limit(limit);

    return _mapRows(response);
  }

  /// جلب منشورات المستخدم الحالي.
  Future<List<Map<String, dynamic>>> getMyPosts() async {
    final response = await _requireClient
        .from('trader_market_posts')
        .select()
        .eq('user_id', _userId)
        .order('created_at', ascending: false);

    return _mapRows(response);
  }

  Future<int> _maximumDurationHoursForUser({
    required String ownerId,
    required String postType,
  }) async {
    try {
      final member = await _requireClient.from('erp_company_members')
          .select('company_id').eq('user_id', ownerId).eq('is_active', true)
          .limit(1).maybeSingle();
      final erpUser = await _requireClient.from('erp_users')
          .select('id,company_id').eq('auth_user_id', ownerId).eq('is_active', true)
          .limit(1).maybeSingle();
      final companyId = (member?['company_id'] ?? erpUser?['company_id'])?.toString();
      if (companyId == null || companyId.isEmpty) return 24;
      final policyKey = postType == 'sell'
          ? 'trader_market.sell_duration_hours'
          : postType == 'transfer'
              ? 'trader_market.transfer_duration_hours'
              : 'trader_market.buy_duration_hours';
      final policy = await _requireClient.from('erp_program_policies')
          .select('policy_value,is_enabled,apply_to_all,user_ids')
          .eq('company_id', companyId).eq('policy_key', policyKey).maybeSingle();
      final selectedUsers = (policy?['user_ids'] as List?)
              ?.map((value) => value.toString()).toSet() ??
          <String>{};
      final appliesToUser = policy?['apply_to_all'] == true ||
          selectedUsers.contains((erpUser?['id'] ?? '').toString());
      final configured = int.tryParse((policy?['policy_value'] ?? '24').toString());
      if (policy?['is_enabled'] == true && appliesToUser &&
          configured != null && configured > 0) {
        return configured.clamp(1, 720).toInt();
      }
    } catch (_) {
      // Keep the documented 24-hour default when company policy is unavailable.
    }
    return 24;
  }

  Future<int> getMaximumDurationHours({
    required String postType,
    String? ownerId,
  }) {
    return _maximumDurationHoursForUser(
      ownerId: ownerId ?? _userId,
      postType: postType,
    );
  }

  /// نشر طلب شراء أو عرض بيع في سوق التجار.
  Future<Map<String, dynamic>> createPost({
    required String title,
    required String description,
    required String postType,
    String? activityType,
    String? category,
    double? quantity,
    String? unit,
    double? targetPrice,
    String? governorate,
    String? contactPhone,
    DateTime? expiryDate,
    bool isNegotiable = false,
    List<Map<String, dynamic>> itemsData = const [],
    String qualityPreference = 'any',
    DateTime? expiryConditionDate,
    String? sellerBuyerRole,
    String? freightPayer,
    String? freightCollectionPoint,
    String? pickupLocation,
    String? deliveryLocation,
    int durationHours = 24,
    DateTime? requestedAt,
  }) async {
    final cleanTitle = _requiredText(
      title,
      'عنوان المنشور مطلوب.',
      maxLength: 200,
    );

    final cleanDescription = _requiredText(
      description,
      'وصف المنشور مطلوب.',
      maxLength: 10000,
    );

    final cleanType = _requiredText(
      postType,
      'نوع المنشور مطلوب.',
      maxLength: 80,
    );

    _validateQuantity(quantity);
    _validateTargetPrice(targetPrice);

    _validateOptionalText(
      activityType,
      'نوع النشاط',
      120,
    );
    _validateOptionalText(category, 'القسم', 120);
    _validateOptionalText(unit, 'الوحدة', 60);
    _validateOptionalText(governorate, 'المحافظة', 100);
    _validateOptionalText(contactPhone, 'رقم التواصل', 40);
    _validateContactPhone(contactPhone);

    if (durationHours < 1 || durationHours > 720) throw ArgumentError('مدة الطلب يجب أن تكون بين ساعة و720 ساعة.');
    if (!const {'buy','sell','transfer'}.contains(cleanType)) throw ArgumentError('نوع الطلب غير صالح.');
    final maximumDurationHours = await _maximumDurationHoursForUser(
      ownerId: _userId,
      postType: cleanType,
    );
    final effectiveDurationHours = durationHours.clamp(1, maximumDurationHours).toInt();
    final now = DateTime.now().toUtc();
    final profile = await _requireClient.from('profiles').select('full_name,phone,address,governorate,district,area').eq('id', _userId).maybeSingle();
    final profileAddress = [profile?['governorate'], profile?['district'], profile?['area'], profile?['address']].where((v) => v != null && v.toString().trim().isNotEmpty).join(' - ');
    final data = <String, dynamic>{
      'user_id': _userId,
      'title': cleanTitle,
      'description': cleanDescription,
      'post_type': cleanType,
      'is_active': true,
      'status': 'active',
      'published_at': now.toIso8601String(),
      'duration_hours': effectiveDurationHours,
      'expires_at': now.add(Duration(hours: effectiveDurationHours)).toIso8601String(),
      'owner_display_name': profile?['full_name']?.toString(),
      'owner_phone': (contactPhone ?? profile?['phone'])?.toString(),
      'owner_address': profileAddress,
      'items_data': itemsData,
      'quality_preference': qualityPreference,
      'moderation_status': 'published',
      if (requestedAt != null) 'requested_at': requestedAt.toUtc().toIso8601String(),
    };

    _addIfNotEmpty(data, 'activity_type', activityType);
    _addIfNotEmpty(data, 'category', category);
    _addIfNotEmpty(data, 'unit', unit);
    _addIfNotEmpty(data, 'governorate', governorate);
    _addIfNotEmpty(data, 'contact_phone', contactPhone);
    data['is_negotiable'] = isNegotiable;
    if (expiryConditionDate != null) data['expiry_condition_date'] = expiryConditionDate.toIso8601String().split('T').first;
    if (sellerBuyerRole != null) data['seller_buyer_role'] = sellerBuyerRole;
    if (freightPayer != null) data['freight_payer'] = freightPayer;
    if (freightCollectionPoint != null) data['freight_collection_point'] = freightCollectionPoint;
    _addIfNotEmpty(data, 'pickup_location', pickupLocation);
    _addIfNotEmpty(data, 'delivery_location', deliveryLocation);

    if (quantity != null) {
      data['quantity'] = quantity;
    }

    if (targetPrice != null) {
      data['target_price'] = targetPrice;
    }

    final response = await _requireClient
        .from('trader_market_posts')
        .insert(data)
        .select()
        .single();

    return Map<String, dynamic>.from(response);
  }

  /// حالات القراءة والحذف الخاصة بالمستخدم الحالي لمنشورات السوق.
  Future<Map<String, Set<String>>> getMyPostStatuses(List<String> postIds) async {
    final ids = postIds.map((value) => int.tryParse(value)).whereType<int>().toSet().toList();
    if (ids.isEmpty) return <String, Set<String>>{};
    final rows = await _requireClient.from('trader_market_post_interactions')
        .select('post_id,interaction_type')
        .eq('user_id', _userId)
        .inFilter('post_id', ids)
        .inFilter('interaction_type', const ['view', 'delete']);
    final result = <String, Set<String>>{};
    for (final row in rows.whereType<Map>()) {
      final id = (row['post_id'] ?? '').toString();
      final type = (row['interaction_type'] ?? '').toString();
      (result[id] ??= <String>{}).add(type);
    }
    return result;
  }

  /// نقل المنشور بين القائمة النشطة وسلة المحذوفات للمستخدم الحالي فقط.
  Future<void> setPostDeleted({required String postId, required bool deleted}) async {
    final id = int.tryParse(postId.trim());
    if (id == null || id <= 0) throw ArgumentError('معرّف المنشور غير صالح.');
    final client = _requireClient;
    final userId = _userId;
    if (deleted) {
      await client.from('trader_market_post_interactions').upsert({
        'post_id': id, 'user_id': userId, 'interaction_type': 'delete',
      }, onConflict: 'post_id,user_id,interaction_type', ignoreDuplicates: true);
    } else {
      await client.from('trader_market_post_interactions').delete()
          .eq('post_id', id).eq('user_id', userId).eq('interaction_type', 'delete');
    }
  }

  /// تسجيل مشاهدة أو قبول أو رفض منشور سوق التجار.
  Future<void> recordInteraction({
    required String postId,
    required String interactionType,
  }) async {
    final id = int.tryParse(postId.trim());
    if (id == null || id <= 0) {
      throw ArgumentError('معرّف المنشور غير صالح.');
    }
    if (!const {'view', 'accept', 'reject', 'delete'}.contains(interactionType)) {
      throw ArgumentError('نوع التفاعل غير صالح.');
    }
    final client = _requireClient;
    final userId = _userId;
    if (interactionType == 'accept' || interactionType == 'reject') {
      await client
          .from('trader_market_post_interactions')
          .delete()
          .eq('post_id', id)
          .eq('user_id', userId)
          .inFilter('interaction_type', const ['accept', 'reject']);
    }
    await client.from('trader_market_post_interactions').upsert(
      {
        'post_id': id,
        'user_id': userId,
        'interaction_type': interactionType,
      },
      onConflict: 'post_id,user_id,interaction_type',
      ignoreDuplicates: true,
    );
  }


  /// جلب عروض التفاوض المرتبطة بطلب سوق التجار.
  Future<List<Map<String, dynamic>>> getNegotiations(String postId) async {
    final id = int.tryParse(postId.trim());
    if (id == null || id <= 0) throw ArgumentError('معرّف المنشور غير صالح.');
    final rows = await _requireClient
        .from('trader_market_negotiations')
        .select()
        .eq('post_id', id)
        .order('created_at', ascending: true);
    return _mapRows(rows);
  }

  /// إرسال اقتراح سعر إلى صاحب الطلب.
  Future<Map<String, dynamic>> proposeNegotiation({
    required String postId,
    required double proposedPrice,
    List<Map<String, dynamic>> itemsData = const [],
  }) async {
    if (!proposedPrice.isFinite || proposedPrice <= 0) {
      throw ArgumentError('سعر التفاوض يجب أن يكون أكبر من صفر.');
    }
    final id = int.tryParse(postId.trim());
    if (id == null || id <= 0) throw ArgumentError('معرّف المنشور غير صالح.');
    final client = _requireClient;
    final userId = _userId;
    final post = await client.from('trader_market_posts')
        .select('user_id,is_negotiable,is_active,items_data')
        .eq('id', id).maybeSingle();
    if (post == null || post['is_active'] == false) {
      throw StateError('الطلب غير موجود أو تم إغلاقه.');
    }
    if (post['is_negotiable'] != true) {
      throw StateError('صاحب الطلب لم يسمح بالتفاوض على السعر.');
    }
    final ownerId = (post['user_id'] ?? '').toString();
    if (ownerId.isEmpty || ownerId == userId) {
      throw StateError('لا يمكن إرسال تفاوض إلى نفس حسابك.');
    }
    if (itemsData.isNotEmpty) {
      final postedItems = (post['items_data'] as List?)?.whereType<Map>()
          .map((value) => Map<String, dynamic>.from(value)).toList() ?? <Map<String, dynamic>>[];
      if (postedItems.isEmpty) throw StateError('تفاصيل الأصناف غير متاحة لهذا الطلب.');
      for (final offered in itemsData) {
        final offeredId = (offered['product_id'] ?? '').toString();
        final offeredName = (offered['product_name'] ?? '').toString();
        final matches = postedItems.where((item) {
          final itemId = (item['product_id'] ?? '').toString();
          final itemName = (item['product_name'] ?? '').toString();
          return offeredId.isNotEmpty ? itemId == offeredId : itemName == offeredName;
        }).toList();
        if (matches.isEmpty) throw StateError('أحد الأصناف غير موجود في الطلب الأصلي.');
        final original = matches.first;
        if (original.containsKey('is_negotiable') && original['is_negotiable'] != true) {
          throw StateError('التفاوض غير متاح للصنف $offeredName.');
        }
        final offeredQty = (offered['quantity'] as num?)?.toDouble() ?? 0;
        final maximumQty = (original['quantity'] as num?)?.toDouble() ?? 0;
        final offeredPrice = (offered['price'] as num?)?.toDouble() ?? 0;
        if (!offeredQty.isFinite || offeredQty <= 0 || offeredQty > maximumQty) {
          throw StateError('الكمية المطلوبة تتجاوز الكمية المعروضة للصنف $offeredName.');
        }
        if (!offeredPrice.isFinite || offeredPrice <= 0) {
          throw StateError('أدخل سعرًا صحيحًا للصنف $offeredName.');
        }
        final minimumPrice = (original['negotiation_min_price'] as num?)?.toDouble();
        if (minimumPrice != null && offeredPrice < minimumPrice) {
          throw StateError('السعر خارج حدود التفاوض للصنف $offeredName. أقل سعر مقبول ${minimumPrice.toStringAsFixed(2)} جنيه.');
        }
      }
    }
    final row = await client.from('trader_market_negotiations').insert({
      'post_id': id,
      'proposer_id': userId,
      'recipient_id': ownerId,
      'proposed_price': proposedPrice,
      'items_data': itemsData,
      'status': 'pending',
    }).select().single();
    return Map<String, dynamic>.from(row);
  }

  /// قبول أو رفض اقتراح، أو إرسال سعر مقابل للطرف الآخر.
  Future<void> respondToNegotiation({
    required String negotiationId,
    required String action,
    double? counterPrice,
  }) async {
    if (!const {'accept','reject','counter'}.contains(action)) {
      throw ArgumentError('الإجراء غير صالح.');
    }
    if (action == 'counter' &&
        (counterPrice == null || !counterPrice.isFinite || counterPrice <= 0)) {
      throw ArgumentError('أدخل سعرًا مقابلًا صحيحًا.');
    }
    final client = _requireClient;
    final userId = _userId;
    final id = int.tryParse(negotiationId.trim());
    if (id == null || id <= 0) throw ArgumentError('معرّف التفاوض غير صالح.');
    final current = await client.from('trader_market_negotiations')
        .select().eq('id', id).maybeSingle();
    if (current == null) throw StateError('اقتراح التفاوض غير موجود.');
    if ((current['recipient_id'] ?? '').toString() != userId ||
        (current['status'] ?? '').toString() != 'pending') {
      throw StateError('هذا الاقتراح ليس بانتظار ردك.');
    }
    await client.from('trader_market_negotiations').update({
      'status': action == 'counter' ? 'countered' : action == 'accept' ? 'accepted' : 'rejected',
    }).eq('id', id);
    if (action == 'counter') {
      await client.from('trader_market_negotiations').insert({
        'post_id': current['post_id'],
        'parent_id': id,
        'proposer_id': userId,
        'recipient_id': current['proposer_id'],
        'proposed_price': counterPrice,
        'status': 'pending',
      });
    }
  }

  Future<bool> hasInteraction(String postId, String interactionType) async {
    final id = int.tryParse(postId.trim());
    if (id == null || id <= 0) return false;
    if (!const {'view', 'accept', 'reject', 'delete'}.contains(interactionType)) return false;
    final rows = await _requireClient
        .from('trader_market_post_interactions')
        .select('interaction_type')
        .eq('post_id', id)
        .eq('user_id', _userId)
        .eq('interaction_type', interactionType)
        .limit(1);
    return rows.isNotEmpty;
  }

  /// إحصاءات المشاهدة والقبول والرفض لمنشور واحد.
  Future<Map<String, int>> getInteractionCounts(String postId) async {
    final id = int.tryParse(postId.trim());
    if (id == null || id <= 0) {
      throw ArgumentError('معرّف المنشور غير صالح.');
    }
    final rows = await _requireClient
        .from('trader_market_post_interactions')
        .select('interaction_type')
        .eq('post_id', id);
    final counts = <String, int>{'view': 0, 'accept': 0, 'reject': 0};
    for (final row in rows.whereType<Map>()) {
      final type = row['interaction_type']?.toString();
      if (type != null && counts.containsKey(type)) {
        counts[type] = counts[type]! + 1;
      }
    }
    return counts;
  }

  /// تعديل منشور يملكه المستخدم الحالي.
  Future<Map<String, dynamic>> updatePost({
    required String postId,
    required String title,
    required String description,
    String? category,
    double? quantity,
    String? unit,
    double? targetPrice,
    String? governorate,
    bool? isActive,
    List<Map<String, dynamic>>? itemsData,
    String? qualityPreference,
    DateTime? expiryConditionDate,
  }) async {
    final cleanPostId = _requiredText(
      postId,
      'معرّف المنشور مطلوب.',
      maxLength: 200,
    );

    final cleanTitle = _requiredText(
      title,
      'عنوان المنشور مطلوب.',
      maxLength: 200,
    );

    final cleanDescription = _requiredText(
      description,
      'وصف المنشور مطلوب.',
      maxLength: 10000,
    );

    _validateQuantity(quantity);
    _validateTargetPrice(targetPrice);

    _validateOptionalText(category, 'القسم', 120);
    _validateOptionalText(unit, 'الوحدة', 60);
    _validateOptionalText(governorate, 'المحافظة', 100);

    final data = <String, dynamic>{
      'title': cleanTitle,
      'description': cleanDescription,
      'category': _clean(category),
      'quantity': quantity,
      'unit': _clean(unit),
      'target_price': targetPrice,
      'governorate': _clean(governorate),
    };

    if (isActive != null) data['is_active'] = isActive;
    if (itemsData != null) data['items_data'] = itemsData;
    if (qualityPreference != null) data['quality_preference'] = qualityPreference;
    if (expiryConditionDate != null) data['expiry_condition_date'] = expiryConditionDate.toIso8601String().split('T').first;

    final response = await _requireClient
        .from('trader_market_posts')
        .update(data)
        .eq('id', cleanPostId)
        .eq('user_id', _userId)
        .select()
        .maybeSingle();

    if (response == null) {
      throw StateError(
        'المنشور غير موجود أو لا تملك صلاحية تعديله.',
      );
    }

    return Map<String, dynamic>.from(response);
  }

  /// حذف منشور يملكه المستخدم الحالي.
  Future<void> deletePost(String postId) async {
    final cleanPostId = _requiredText(
      postId,
      'معرّف المنشور مطلوب.',
      maxLength: 200,
    );

    await _requireClient
        .from('trader_market_posts')
        .delete()
        .eq('id', cleanPostId)
        .eq('user_id', _userId);
  }


  Future<List<Map<String, dynamic>>> getAllPostsForModeration() async {
    final rows = await _requireClient.from('trader_market_posts').select().order('created_at', ascending: false).limit(500);
    return _mapRows(rows);
  }

  Future<List<Map<String, dynamic>>> getMyPostHistory() async {
    final rows = await _requireClient.from('trader_market_posts').select()
      .eq('user_id', _userId).order('created_at', ascending: false).limit(200);
    return _mapRows(rows);
  }

  Future<Map<String, dynamic>> extendPost(String postId, int extraHours) async {
    if (extraHours < 1 || extraHours > 720) throw ArgumentError('أدخل مدة إضافية من ساعة إلى 720 ساعة.');
    final id = int.tryParse(postId);
    if (id == null) throw ArgumentError('معرّف الطلب غير صالح.');
    final current = await _requireClient.from('trader_market_posts').select('expires_at,extended_hours,post_type')
      .eq('id', id).eq('user_id', _userId).maybeSingle();
    if (current == null) throw StateError('الطلب غير موجود أو لا تملك صلاحية تمديده.');
    final maximumHours = await _maximumDurationHoursForUser(
      ownerId: _userId,
      postType: (current['post_type'] ?? 'buy').toString(),
    );
    if (extraHours > maximumHours) {
      throw ArgumentError('الحد الأقصى للتمديد وفق سياسة الشركة هو $maximumHours ساعة.');
    }
    final oldExpiry = DateTime.tryParse((current['expires_at'] ?? '').toString())?.toUtc();
    final base = oldExpiry != null && oldExpiry.isAfter(DateTime.now().toUtc()) ? oldExpiry : DateTime.now().toUtc();
    final row = await _requireClient.from('trader_market_posts').update({
      'expires_at': base.add(Duration(hours: extraHours)).toIso8601String(),
      'extended_hours': ((current['extended_hours'] as num?)?.toInt() ?? 0) + extraHours,
      'is_active': true, 'status': 'active', 'moderation_status': 'published',
      'published_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', id).eq('user_id', _userId).select().single();
    return Map<String,dynamic>.from(row);
  }

  Future<Map<String, dynamic>> extendPostForModeration(String postId, int extraHours) async {
    if (extraHours < 1 || extraHours > 720) throw ArgumentError('أدخل مدة إضافية من ساعة إلى 720 ساعة.');
    final id = int.tryParse(postId);
    if (id == null) throw ArgumentError('معرّف الطلب غير صالح.');
    final current = await _requireClient.from('trader_market_posts').select('expires_at,extended_hours,post_type,user_id')
      .eq('id', id).maybeSingle();
    if (current == null) throw StateError('الطلب غير موجود.');
    final maximumHours = await _maximumDurationHoursForUser(
      ownerId: (current['user_id'] ?? '').toString(),
      postType: (current['post_type'] ?? 'buy').toString(),
    );
    if (extraHours > maximumHours) {
      throw ArgumentError('الحد الأقصى للتمديد وفق سياسة الشركة هو $maximumHours ساعة.');
    }
    final oldExpiry = DateTime.tryParse((current['expires_at'] ?? '').toString())?.toUtc();
    final base = oldExpiry != null && oldExpiry.isAfter(DateTime.now().toUtc()) ? oldExpiry : DateTime.now().toUtc();
    final row = await _requireClient.from('trader_market_posts').update({
      'expires_at': base.add(Duration(hours: extraHours)).toIso8601String(),
      'extended_hours': ((current['extended_hours'] as num?)?.toInt() ?? 0) + extraHours,
      'is_active': true, 'status': 'active', 'moderation_status': 'published',
      'published_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', id).select().single();
    return Map<String, dynamic>.from(row);
  }

  Future<Map<String, dynamic>> republishPost(
    String postId, {int? durationHours}
  ) async {
    final id = int.tryParse(postId);
    if (id == null) throw ArgumentError('معرّف الطلب غير صالح.');
    final current = await _requireClient.from('trader_market_posts')
        .select('post_type').eq('id', id).eq('user_id', _userId).maybeSingle();
    if (current == null) throw StateError('الطلب غير موجود أو لا تملك صلاحية إعادة نشره.');
    final maximumHours = await _maximumDurationHoursForUser(
      ownerId: _userId,
      postType: (current['post_type'] ?? 'buy').toString(),
    );
    return extendPost(postId, durationHours ?? maximumHours);
  }

  Future<Map<String,dynamic>> updatePostDetails({required String postId,required String title,required String description,List<Map<String,dynamic>>? itemsData}) async {
    final id=int.tryParse(postId); if(id==null) throw ArgumentError('معرّف الطلب غير صالح.');
    final data=<String,dynamic>{'title':_requiredText(title,'العنوان مطلوب.',maxLength:200),'description':_requiredText(description,'التفاصيل مطلوبة.',maxLength:10000),'updated_at':DateTime.now().toUtc().toIso8601String()};
    if(itemsData!=null)data['items_data']=itemsData;
    final row=await _requireClient.from('trader_market_posts').update(data).eq('id',id).eq('user_id',_userId).select().maybeSingle();
    if(row==null) throw StateError('الطلب غير موجود أو لا تملك صلاحية تعديله.');
    return Map<String,dynamic>.from(row);
  }

  Future<void> deletePostForModeration(String postId) async {
    final id=int.tryParse(postId); if(id==null) throw ArgumentError('معرّف الطلب غير صالح.');
    await _requireClient.from('trader_market_posts').delete().eq('id',id);
  }

  Future<Map<String,dynamic>> updatePostForModeration({required String postId,required String title,required String description,List<Map<String,dynamic>>? itemsData}) async {
    final id=int.tryParse(postId); if(id==null) throw ArgumentError('معرّف الطلب غير صالح.');
    final data=<String,dynamic>{'title':_requiredText(title,'العنوان مطلوب.',maxLength:200),'description':_requiredText(description,'التفاصيل مطلوبة.',maxLength:10000),'updated_at':DateTime.now().toUtc().toIso8601String()};
    if(itemsData!=null)data['items_data']=itemsData;
    final row=await _requireClient.from('trader_market_posts').update(data).eq('id',id).select().maybeSingle();
    if(row==null) throw StateError('الطلب غير موجود أو لا تملك صلاحية تعديله.');
    return Map<String,dynamic>.from(row);
  }

  Future<void> moderatePost(String postId, {required bool publish}) async {
    final id = int.tryParse(postId);
    if (id == null) throw ArgumentError('معرّف الطلب غير صالح.');
    final current = await _requireClient.from('trader_market_posts')
        .select('post_type,user_id').eq('id', id).maybeSingle();
    if (current == null) throw StateError('الطلب غير موجود.');
    final now = DateTime.now().toUtc();
    final data = <String, dynamic>{
      'is_active': publish,
      'status': publish ? 'active' : 'archived',
      'moderation_status': publish ? 'published' : 'archived',
      if (publish) 'published_at': now.toIso8601String(),
    };
    if (publish) {
      final maximumHours = await _maximumDurationHoursForUser(
        ownerId: (current['user_id'] ?? '').toString(),
        postType: (current['post_type'] ?? 'buy').toString(),
      );
      data['expires_at'] = now.add(Duration(hours: maximumHours)).toIso8601String();
      data['duration_hours'] = maximumHours;
    }
    await _requireClient.from('trader_market_posts').update(data).eq('id', id);
  }

  void _validateContactPhone(String? value) {
    final phone = _clean(value);
    if (phone == null) return;

    if (!RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(phone)) {
      throw ArgumentError(
        'رقم التواصل يجب أن يكون بصيغة دولية صحيحة، مثل +201012345678.',
      );
    }
  }

  void _validateQuantity(double? quantity) {
    if (quantity != null &&
        (!quantity.isFinite || quantity <= 0)) {
      throw ArgumentError(
        'الكمية يجب أن تكون رقمًا أكبر من صفر.',
      );
    }
  }

  void _validateTargetPrice(double? price) {
    if (price != null && (!price.isFinite || price < 0)) {
      throw ArgumentError(
        'السعر يجب أن يكون رقمًا صالحًا وغير سالب.',
      );
    }
  }

  void _validateOptionalText(
    String? value,
    String fieldName,
    int maxLength,
  ) {
    final cleaned = _clean(value);

    if (cleaned != null && cleaned.length > maxLength) {
      throw ArgumentError(
        '$fieldName يجب ألا يتجاوز $maxLength حرفًا.',
      );
    }
  }

  String _requiredText(
    String value,
    String message, {
    required int maxLength,
  }) {
    final cleaned = value.trim();

    if (cleaned.isEmpty || cleaned.length > maxLength) {
      throw ArgumentError(message);
    }

    return cleaned;
  }

  void _addIfNotEmpty(
    Map<String, dynamic> data,
    String key,
    String? value,
  ) {
    final cleaned = _clean(value);

    if (cleaned != null) {
      data[key] = cleaned;
    }
  }

  String? _clean(String? value) {
    final cleaned = value?.trim();

    if (cleaned == null || cleaned.isEmpty) {
      return null;
    }

    return cleaned;
  }

  List<Map<String, dynamic>> _mapRows(dynamic response) {
    if (response is! List) {
      throw StateError('تعذر قراءة منشورات سوق التجار.');
    }

    return response
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }
}
