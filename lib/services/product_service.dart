import 'package:supabase_flutter/supabase_flutter.dart';

class ProductService {
  ProductService({SupabaseClient? client}) : _client = client;

  final SupabaseClient? _client;

  SupabaseClient get _requireClient {
    final client = _client;

    if (client != null) {
      return client;
    }

    try {
      return Supabase.instance.client;
    } catch (_) {
      throw StateError(
        'اتصال Supabase غير متاح. يرجى المحاولة لاحقًا.',
      );
    }
  }

  static const String _productCatalogColumns =
      'id, supplier_id, name, category, category_id, '
      'description, price, unit, min_quantity, minimum_quantity, max_quantity, '
      'activity_type, is_active, image_url, subcategory, brand, '
      'package_count, small_unit, offer_price, created_at';

  static const String _productColumns =
      'id, supplier_id, name, category, category_id, '
      'description, price, unit, min_quantity, minimum_quantity, max_quantity, '
      'activity_type, is_active, image_url, subcategory, brand, '
      'package_count, small_unit, offer_price, image_data, image_mime_type, created_at';

  /// جلب المنتجات النشطة مع إمكانية التصفية.
  Future<List<Map<String, dynamic>>> getProducts({
    String? activityType,
    String? category,
    int? categoryId,
    String? supplierId,
    String? search,
    int limit = 100,
    int offset = 0,
  }) async {
    _validateLimit(limit);
    if (offset < 0 || offset > 1000000) {
      throw ArgumentError('موضع بداية الصفحة غير صالح.');
    }
    final targetCount = offset + limit;
    if (targetCount > 10000) {
      throw ArgumentError('نطاق صفحة الكتالوج أكبر من الحد الآمن (10000 سجل).');
    }
    const catalogFetchPageSize = 500;

    if (categoryId != null && categoryId <= 0) {
      throw ArgumentError('رقم القسم غير صالح.');
    }

    final cleanActivityType = _clean(activityType);
    final cleanCategory = _clean(category);
    final cleanSupplierId = _clean(supplierId);
    final cleanSearch = _clean(search);

    if (cleanActivityType != null && cleanActivityType.length > 100) {
      throw ArgumentError('نوع النشاط طويل أكثر من اللازم.');
    }

    if (cleanCategory != null && cleanCategory.length > 150) {
      throw ArgumentError('اسم القسم طويل أكثر من اللازم.');
    }

    if (cleanSupplierId != null && cleanSupplierId.length > 200) {
      throw ArgumentError('معرّف المورد طويل أكثر من اللازم.');
    }

    if (cleanSearch != null && cleanSearch.length > 150) {
      throw ArgumentError('عبارة البحث طويلة أكثر من اللازم.');
    }

    var query = _requireClient
        .from('products')
        .select(_productCatalogColumns)
        .eq('is_active', true);

    // Apply filters before ordering and limiting so matching products are not
    // accidentally omitted when earlier rows do not match the selected filters.
    if (cleanActivityType != null) {
      query = query.eq('activity_type', cleanActivityType);
    }
    if (cleanCategory != null) {
      query = query.eq('category', cleanCategory);
    }
    if (categoryId != null) {
      query = query.eq('category_id', categoryId);
    }
    if (cleanSupplierId != null) {
      query = query.eq('supplier_id', cleanSupplierId);
    }
    if (cleanSearch != null) {
      query = query.ilike('name', '%${_escapeLike(cleanSearch)}%');
    }

    // PostgREST may cap each response below the requested UI limit. Read
    // stable 500-row chunks from the beginning so the merged catalog can apply
    // one global offset after both sources have been combined.
    final marketplacePrefix = <Map<String, dynamic>>[];
    for (var pageOffset = 0; pageOffset < targetCount; pageOffset += catalogFetchPageSize) {
      final remaining = targetCount - pageOffset;
      final pageLength = remaining < catalogFetchPageSize ? remaining : catalogFetchPageSize;
      final pageEnd = pageOffset + pageLength - 1;
      final response = await query
          .order('name', ascending: true)
          .order('brand')
          .order('unit')
          .order('id')
          .range(pageOffset, pageEnd);
      final page = _mapRows(response);
      marketplacePrefix.addAll(page);
      if (page.length < pageLength) break;
    }
    if (supplierId != null || categoryId != null) {
      return marketplacePrefix.skip(offset).take(limit).toList(growable: true);
    }
    try {
      final masterPrefix = await _getErpMasterProducts(
        activityType: cleanActivityType,
        category: cleanCategory,
        search: cleanSearch,
        enabled: true,
        limit: targetCount,
        offset: 0,
      );
      final mergedPrefix = _mergeMasterCatalog(marketplacePrefix, masterPrefix);
      final visiblePage = mergedPrefix.skip(offset).take(limit).toList(growable: true);
      final pageMasterIds = visiblePage
          .map((row) => (row['_erp_master_item_id'] ?? '').toString())
          .where((id) => id.isNotEmpty)
          .toSet();
      final pageMasterRows = masterPrefix.where((row) =>
          pageMasterIds.contains((row['_erp_master_item_id'] ?? '').toString())).toList();
      final supplierRows = await _getErpSupplierVisibleProducts(pageMasterRows);
      return <Map<String, dynamic>>[...visiblePage, ...supplierRows];
    } catch (_) {
      return marketplacePrefix.skip(offset).take(limit).toList(growable: true);
    }
  }

  Future<List<Map<String, dynamic>>> _getErpMasterProducts({
    required String? activityType,
    required String? category,
    required String? search,
    required bool enabled,
    required int limit,
    required int offset,
  }) async {
    if (!enabled) return const <Map<String, dynamic>>[];
    const itemPageSize = 500;
    final targetCount = offset + limit;
    final db = _requireClient;
    String? activityCode;
    if (activityType != null) {
      final activityRow = await db.from('activity_types')
          .select('code')
          .eq('name', activityType)
          .eq('is_active', true)
          .maybeSingle();
      activityCode = _normalizeActivityCode(
        activityRow?['code']?.toString() ?? activityType,
      );
    }

    var categoryQuery = db.from('erp_item_categories')
        .select('id,parent_id,category_name:category_name,category_name_en:category_name_en,activity_code')
        .eq('is_active', true)
        .eq('show_in_app', true);
    if (activityCode != null && activityCode.isNotEmpty) {
      categoryQuery = categoryQuery.eq('activity_code', activityCode);
    }
    // Category metadata is helpful for grouping, but it must never be a
    // prerequisite for displaying the shared item master. PostgREST category
    // reads can time out independently while erp_items remains readable.
    var categories = <Map<String, dynamic>>[];
    try {
      final categoryRows = await categoryQuery.order('category_name').limit(3000);
      categories = (categoryRows as List)
          .map((raw) => Map<String, dynamic>.from(raw as Map))
          .toList(growable: false);
    } catch (_) {
      // Continue with the item master and display rows as "غير مصنف".
    }
    // An empty category response is a metadata outage, not an empty catalog.
    final categoriesById = <String, Map<String, dynamic>>{
      for (final category in categories) (category['id'] ?? '').toString(): category,
    };

    List<Map<String, dynamic>> categoryPath(Map<String, dynamic> leaf) {
      final path = <Map<String, dynamic>>[leaf];
      var current = leaf;
      var parentId = current['parent_id']?.toString();
      var guard = 0;
      while (parentId != null && parentId.isNotEmpty && guard++ < 4) {
        final parent = categoriesById[parentId];
        if (parent == null) break;
        path.insert(0, parent);
        current = parent;
        parentId = current['parent_id']?.toString();
      }
      return path;
    }
    Set<String>? allowedCategoryIds;
    final needsCategoryScope =
        (activityCode != null && activityCode.isNotEmpty) || category != null;
    if (categoriesById.isNotEmpty && needsCategoryScope) {
      allowedCategoryIds = categoriesById.keys.toSet();
      if (category != null) {
        allowedCategoryIds = categories.where((node) {
          final path = categoryPath(node);
          final leafName = (node['category_name'] ?? '').toString();
          final rootName = path.isEmpty
              ? leafName
              : (path.first['category_name'] ?? leafName).toString();
          return category == rootName ||
              path.any((part) => (part['category_name'] ?? '').toString() == category);
        }).map((node) => (node['id'] ?? '').toString()).where((id) => id.isNotEmpty).toSet();
      }
    }

    // The database's public-catalog RLS policy already restricts rows to active,
    // app-visible items in active, app-visible categories. Do not add a client-side
    // IN filter based on the category query: category visibility and pagination can
    // differ, and that filter silently drops otherwise valid item rows.
    var itemQuery = db.from('erp_items')
        .select('id,company_id,category_id:category_id,item_code,item_name,base_unit,sale_price,is_active,show_in_app,brand_name,package_description')
        .eq('is_active', true)
        .eq('show_in_app', true);
    if (allowedCategoryIds != null) {
      if (allowedCategoryIds.isEmpty) return const <Map<String, dynamic>>[];
      itemQuery = itemQuery.inFilter('category_id', allowedCategoryIds.toList(growable: false));
    }
    // Fetch the requested prefix in bounded chunks. This avoids PostgREST row
    // caps silently truncating the 1,500+ item master catalog. Unit metadata,
    // images and supplier offers are not prerequisites for reading item rows.
    if (search != null) itemQuery = itemQuery.ilike('item_name', '%${_escapeLike(search)}%');
    final rawItems = <Map<String, dynamic>>[];
    for (var pageOffset = 0; pageOffset < targetCount; pageOffset += itemPageSize) {
      final remaining = targetCount - pageOffset;
      final pageLength = remaining < itemPageSize ? remaining : itemPageSize;
      final pageEnd = pageOffset + pageLength - 1;
      final itemRows = await itemQuery
          .order('item_name')
          .order('brand_name')
          .order('base_unit')
          .order('id')
          .order('item_code')
          .range(pageOffset, pageEnd);
      final page = (itemRows as List)
          .map((raw) => Map<String, dynamic>.from(raw as Map))
          .toList(growable: false);
      rawItems.addAll(page);
      if (page.length < pageLength) break;
    }
    // Activity and category visibility filters were applied before the page range.
    // If category metadata was unavailable, the master catalog remains readable.
    // A product remains purchasable if at least one active warehouse in its own company permits sale.
    // It is hidden only when every active warehouse belonging to that company is stopped.
    if (rawItems.isNotEmpty) {
      try {
        final companyIds = rawItems.map((row) => (row['company_id'] ?? '').toString())
            .where((id) => id.isNotEmpty).toSet().toList(growable: false);
        final warehouseRows = await db.from('erp_warehouses')
            .select('id,company_id').inFilter('company_id', companyIds)
            .eq('is_active', true).limit(3000);
        final warehousesByCompany = <String, Set<String>>{};
        for (final raw in (warehouseRows as List)) {
          final row = Map<String, dynamic>.from(raw as Map);
          (warehousesByCompany[(row['company_id'] ?? '').toString()] ??= <String>{})
              .add((row['id'] ?? '').toString());
        }
        final itemIds = rawItems.map((row) => (row['id'] ?? '').toString())
            .where((id) => id.isNotEmpty).toList(growable: false);
        final allWarehouseIds = warehousesByCompany.values.expand((ids) => ids).toSet().toList(growable: false);
        if (allWarehouseIds.isNotEmpty) {
          // Keep an item visible when at least one active company warehouse still permits sale.
          final stopRows = <dynamic>[];
          // Warehouse settings can exceed PostgREST's response row cap
          // (1,500+ items × several warehouses). Fetch only stopped rows in
          // small item batches and page each batch completely.
          for (var itemOffset = 0; itemOffset < itemIds.length; itemOffset += 100) {
            final itemBatch = itemIds.skip(itemOffset).take(100).toList(growable: false);
            for (var stopOffset = 0;; stopOffset += 500) {
              final stopPage = await db.from('erp_item_warehouse_settings')
                  .select('item_id,warehouse_id,stop_sale')
                  .inFilter('item_id', itemBatch)
                  .inFilter('warehouse_id', allWarehouseIds)
                  .eq('stop_sale', true)
                  .range(stopOffset, stopOffset + 499);
              stopRows.addAll(stopPage as List);
              if ((stopPage as List).length < 500) break;
            }
          }
          final stoppedByItem = <String, Set<String>>{};
          for (final raw in (stopRows as List)) {
            final row = Map<String, dynamic>.from(raw as Map);
            if (row['stop_sale'] == true) {
              final id = (row['item_id'] ?? '').toString();
              (stoppedByItem[id] ??= <String>{}).add((row['warehouse_id'] ?? '').toString());
            }
          }
          rawItems.removeWhere((row) {
            final itemId = (row['id'] ?? '').toString();
            final companyId = (row['company_id'] ?? '').toString();
            final companyWarehouses = warehousesByCompany[companyId] ?? <String>{};
            return companyWarehouses.isNotEmpty &&
                (stoppedByItem[itemId]?.intersection(companyWarehouses).length ?? 0) >= companyWarehouses.length;
          });
        }
      } catch (_) {
        // Warehouse visibility is supplementary metadata. Some public/guest
        // sessions cannot read erp_warehouses; that must not erase the public
        // catalog, whose rows are already restricted to active app-visible items.
      }
    }
    final results = <Map<String, dynamic>>[];
    for (final item in rawItems) {
      final itemCategory = categoriesById[(item['category_id'] ?? '').toString()];
      // Keep the item visible even if its category row is temporarily hidden or
      // missing from the category response. Missing category metadata must never
      // make the product (and its stored image) disappear from the catalog.
      final path = itemCategory == null ? <Map<String, dynamic>>[] : categoryPath(itemCategory);
      final categoryName = (itemCategory?['category_name'] ?? 'غير مصنف').toString();
      final rootName = path.isEmpty ? categoryName : (path.first['category_name'] ?? categoryName).toString();
      if (category != null && categoriesById.isNotEmpty &&
          (itemCategory == null || (category != rootName && category != categoryName &&
          !path.any((node) => (node['category_name'] ?? '').toString() == category)))) {
        continue;
      }
      final subcategoryName = path.length > 1 ? (path[1]['category_name'] ?? '').toString() : '';
      results.add(<String, dynamic>{
        'id': item['id'],
        'item_code': item['item_code'],
        'supplier_id': null,
        'name': item['item_name'],
        'category': rootName,
        'category_id': null,
        'description': item['package_description'],
        'price': item['sale_price'],
        'unit': item['base_unit'] ?? 'وحدة',
        'min_quantity': 1,
        'minimum_quantity': 1,
        'activity_type': activityType,
        'is_active': item['is_active'],
        'image_url': null,
        'subcategory': subcategoryName.isEmpty ? null : subcategoryName,
        'brand': item['brand_name'],
        'package_count': 1,
        'small_unit': null,
        'offer_price': null,
        'image_data': null,
        'image_mime_type': null,
        // Binary image data is fetched only for the final, visible result page.
        '_erp_master_item_id': item['id'],
      });
    }
    return results.skip(offset).take(limit).toList(growable: true);
  }

  Future<List<Map<String, dynamic>>> _getErpSupplierVisibleProducts(
    List<Map<String, dynamic>> masterRows,
  ) async {
    final itemIds = masterRows
        .map((row) => (row['_erp_master_item_id'] ?? row['id'] ?? '').toString())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (itemIds.isEmpty) return const <Map<String, dynamic>>[];

    final masterById = <String, Map<String, dynamic>>{
      for (final row in masterRows)
        (row['_erp_master_item_id'] ?? row['id'] ?? '').toString(): row,
    };
    try {
      final result = <Map<String, dynamic>>[];
      const supplierPageSize = 500;
      const supplierItemBatchSize = 100;
      for (var itemOffset = 0; itemOffset < itemIds.length; itemOffset += supplierItemBatchSize) {
        final itemIdBatch = itemIds
            .skip(itemOffset)
            .take(supplierItemBatchSize)
            .toList(growable: false);
        for (var offset = 0;; offset += supplierPageSize) {
          final response = await _requireClient
              .from('erp_supplier_marketplace_offers')
              .select('supplier_id,item_id,item_name,base_unit,sale_price,offer_price,min_quantity,max_quantity,supplier_name,minimum_invoice,maximum_invoice,price_policy,supplier_logo_url,item_is_active,sale_unit_level_1_allowed,sale_unit_level_2_allowed,sale_unit_level_3_allowed')
              .inFilter('item_id', itemIdBatch)
              .eq('item_is_active', true)
              .order('item_name')
              .order('item_id')
              .order('supplier_id')
              .range(offset, offset + supplierPageSize - 1);
          final page = response as List;
          for (final raw in page) {
            if (raw is! Map) continue;
            final row = Map<String, dynamic>.from(raw);
            final itemId = (row['item_id'] ?? '').toString();
            final master = masterById[itemId];
            final supplierId = (row['supplier_id'] ?? '').toString();
            if (master == null || itemId.isEmpty || supplierId.isEmpty) continue;
            final priceValue = row['sale_price'] ?? master['price'];
            result.add(<String, dynamic>{
              ...master,
              'id': itemId,
              'supplier_id': supplierId,
              'name': row['item_name'] ?? master['name'],
              'price': priceValue,
              'unit': row['base_unit'] ?? master['unit'],
              'min_quantity': row['min_quantity'] ?? 1,
              'minimum_quantity': row['min_quantity'] ?? 1,
              'max_quantity': row['max_quantity'],
              'offer_price': row['offer_price'],
              'supplier_name': row['supplier_name'],
              'minimum_invoice': row['minimum_invoice'],
              'maximum_invoice': row['maximum_invoice'],
              'price_policy': row['price_policy'],
              'sale_unit_level_1_allowed': row['sale_unit_level_1_allowed'] ?? true,
              'sale_unit_level_2_allowed': row['sale_unit_level_2_allowed'] ?? false,
              'sale_unit_level_3_allowed': row['sale_unit_level_3_allowed'] ?? false,
              'supplier_logo_url': row['supplier_logo_url'],
              '_erp_master_item_id': itemId,
            });
          }
          if (page.length < supplierPageSize) break;
        }
      }
      // Silsila's public supplier profile is linked to an ERP supplier party.
      // Keep the virtual all-master-items policy, but use the real ERP offer when
      // that party already has an active link so the same supplier is not counted twice.
      try {
        // supplier_directory is a security-scoped view: it already returns
        // approved supplier profiles, and intentionally does not expose profile
        // columns such as role or avatar_url.
        final silsilaRows = await _requireClient
            .from('supplier_directory')
            .select('id,full_name')
            .eq('full_name', 'سلسلة')
            .limit(1);
        if (silsilaRows is List && silsilaRows.isNotEmpty) {
          final silsila = Map<String, dynamic>.from(silsilaRows.first as Map);
          final silsilaId = (silsila['id'] ?? '').toString().trim();
          final silsilaName = (silsila['full_name'] ?? 'سلسلة').toString().trim();
          String? silsilaLogoUrl;
          if (silsilaId.isNotEmpty) {
            try {
              final details = await _requireClient
                  .from('supplier_public_details')
                  .select('logo_url')
                  .eq('supplier_id', silsilaId)
                  .maybeSingle();
              silsilaLogoUrl = details?['logo_url']?.toString();
            } catch (_) {
              // The supplier remains visible with its generated fallback artwork.
            }
            for (final master in masterRows) {
              final itemId = (master['_erp_master_item_id'] ?? master['id'] ?? '').toString();
              if (itemId.isEmpty) continue;
              final alreadyLinked = result.any((offer) {
                final sameItem = (offer['item_id'] ?? offer['_erp_master_item_id'] ?? '').toString() == itemId;
                final offerSupplierId = (offer['supplier_id'] ?? '').toString();
                final offerSupplierName = (offer['supplier_name'] ?? '').toString().trim();
                return sameItem &&
                    (offerSupplierId == silsilaId ||
                        (silsilaName.isNotEmpty && offerSupplierName.contains(silsilaName)));
              });
              if (alreadyLinked) continue;
              result.add(<String, dynamic>{
                ...master,
                'id': itemId,
                'supplier_id': silsilaId,
                'name': master['name'],
                'price': master['price'],
                'unit': master['unit'],
                'min_quantity': 1,
                'minimum_quantity': 1,
                'supplier_name': silsila['full_name'] ?? 'سلسلة',
                'supplier_logo_url': silsilaLogoUrl,
                '_erp_master_item_id': itemId,
              });
            }
          }
        }
      } catch (_) {
        // Keep other suppliers' real assignments if the directory is unavailable.
      }
      return result;
    } catch (_) {
      // A supplier directory issue must not hide the shared product catalog.
      return const <Map<String, dynamic>>[];
    }
  }

  List<Map<String, dynamic>> _mergeMasterCatalog(
    List<Map<String, dynamic>> marketplaceRows,
    List<Map<String, dynamic>> masterRows,
  ) {
    final merged = <Map<String, dynamic>>[];
    final marketplaceByIdentity = <String, int>{};
    String normalize(dynamic value) => (value ?? '').toString().trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    String identity(Map<String, dynamic> row) => [
      normalize(row['name']),
      normalize(row['brand']),
      normalize(row['unit']),
    ].join('|');
    for (final row in marketplaceRows) {
      final copy = Map<String, dynamic>.from(row);
      final key = identity(copy);
      if (key != '||') marketplaceByIdentity[key] = merged.length;
      merged.add(copy);
    }
    final matchedMarketplaceKeys = <String>{};
    for (final master in masterRows) {
      final key = identity(master);
      if (key == '||') {
        merged.add(Map<String, dynamic>.from(master));
        continue;
      }
      final existingIndex = marketplaceByIdentity[key];
      if (existingIndex != null && matchedMarketplaceKeys.add(key)) {
        final existing = merged[existingIndex];
        existing['_erp_master_item_id'] = master['_erp_master_item_id'];
        if ((master['category'] ?? '').toString().isNotEmpty) existing['category'] = master['category'];
        if ((master['subcategory'] ?? '').toString().isNotEmpty) existing['subcategory'] = master['subcategory'];
        continue;
      }
      // Never collapse two distinct ERP master records just because their
      // visible name, brand and unit happen to be identical.
      merged.add(Map<String, dynamic>.from(master));
    }
    int compareField(dynamic left, dynamic right) {
      if (left == null && right == null) return 0;
      if (left == null) return 1;
      if (right == null) return -1;
      return left.toString().compareTo(right.toString());
    }
    merged.sort((a, b) {
      final byName = compareField(a['name'], b['name']);
      if (byName != 0) return byName;
      final byBrand = compareField(a['brand'], b['brand']);
      if (byBrand != 0) return byBrand;
      final byUnit = compareField(a['unit'], b['unit']);
      if (byUnit != 0) return byUnit;
      return compareField(a['id'], b['id']);
    });
    return merged;
  }

  /// جلب صور المنتجات المطلوبة فقط، على دفعات صغيرة لتقليل نقل البيانات.
  /// تُقرأ صور كتالوج الموردين أولاً، ثم صور أصناف ERP للمعرّفات غير الموجودة.
  Future<Map<String, dynamic>> getProductImageRowsByIds(
    List<String> productIds,
  ) async {
    final ids = productIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (ids.isEmpty) return <String, dynamic>{};

    final result = <String, dynamic>{};

    Future<void> readImages(String table, List<String> requestedIds) async {
      for (var offset = 0; offset < requestedIds.length; offset += 100) {
        final batch = requestedIds.skip(offset).take(100).toList(growable: false);
        try {
          final rows = await _requireClient
              .from(table)
              .select('id,image_data')
              .inFilter('id', batch);
          for (final raw in (rows as List)) {
            if (raw is! Map) continue;
            final row = Map<String, dynamic>.from(raw);
            final id = row['id']?.toString();
            final image = row['image_data'];
            if (id != null && image != null) result[id] = image;
          }
        } catch (_) {
          // A missing/denied source must not prevent loading the other source.
        }
      }
    }

    await readImages('products', ids);
    final missing = ids.where((id) => !result.containsKey(id)).toList(growable: false);
    if (missing.isNotEmpty) {
      await readImages('erp_items', missing);
    }
    return result;
  }

  /// جلب تفاصيل منتج نشط باستخدام رقمه.
  Future<Map<String, dynamic>?> getProductById(
    String productId,
  ) async {
    final cleanProductId = productId.trim();
    if (cleanProductId.isEmpty) {
      throw ArgumentError('معرّف المنتج غير صالح.');
    }

    final response = await _requireClient
        .from('products')
        .select(_productColumns)
        .eq('id', cleanProductId)
        .eq('is_active', true)
        .maybeSingle();

    if (response == null) {
      return null;
    }

    return Map<String, dynamic>.from(response);
  }

  /// جلب المنتجات النشطة التابعة لمورد محدد.
  Future<List<Map<String, dynamic>>> getSupplierProducts(
    String supplierId, {
    String? activityType,
    int limit = 100,
    int offset = 0,
  }) async {
    final cleanSupplierId = _clean(supplierId);

    if (cleanSupplierId == null) {
      throw ArgumentError('معرّف المورد مطلوب.');
    }

    if (cleanSupplierId.length > 200) {
      throw ArgumentError('معرّف المورد طويل أكثر من اللازم.');
    }

    return getProducts(
      supplierId: cleanSupplierId,
      activityType: activityType,
      limit: limit,
      offset: offset,
    );
  }

  void _validateLimit(int limit) {
    if (limit < 1 || limit > 5000) {
      throw ArgumentError('يجب أن يكون الحد بين 1 و5000.');
    }
  }

  String _escapeLike(String value) {
    // Escape PostgreSQL LIKE metacharacters as single-character escapes.
    // Backslash must be escaped first so later replacements remain literal.
    return value
        .replaceAll('\\', '\\\\')
        .replaceAll('%', '\\%')
        .replaceAll('_', '\\_');
  }

  String? _normalizeActivityCode(String? value) {
    final clean = value?.trim();
    if (clean == null || clean.isEmpty) return null;

    // Database activity_types.code values are stored as ActNN.
    final canonical = RegExp(r'^Act([0-9]{1,3})$', caseSensitive: false)
        .firstMatch(clean);
    if (canonical != null) {
      final number = int.tryParse(canonical.group(1)!);
      return number == null ? clean : 'Act${number.toString().padLeft(2, '0')}';
    }
    if (RegExp(r'^[0-9]{1,2}$').hasMatch(clean)) {
      return 'Act${int.parse(clean).toString().padLeft(2, '0')}';
    }

    const aliases = <String, String>{
      'FOOD': 'Act01', 'مواد غذائية': 'Act01', 'FOODSTUFFS': 'Act01',
      'BUILDING': 'Act02', 'لوازم بناء': 'Act02',
      'CLOTHING': 'Act03', 'ملابس واكسسوارات': 'Act03',
      'ELECTRONICS': 'Act04', 'أجهزة وإلكترونيات': 'Act04',
      'VEHICLES': 'Act05', 'سيارات ومعدات': 'Act05',
      'SHIPPING': 'Act06', 'خدمات شحن ونقل': 'Act06',
      'FURNITURE': 'Act07', 'أثاث وديكورات': 'Act07',
    };
    return aliases[clean.toUpperCase()] ?? clean;
  }

  String? _clean(String? value) {
    final result = value?.trim();

    if (result == null || result.isEmpty) {
      return null;
    }

    return result;
  }

  List<Map<String, dynamic>> _mapRows(dynamic response) {
    if (response is! List) {
      throw StateError('تعذر قراءة قائمة المنتجات.');
    }

    return response
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }
}
