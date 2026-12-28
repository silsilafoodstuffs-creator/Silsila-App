import 'package:supabase_flutter/supabase_flutter.dart';

class ErpPriceListsRepository {
  ErpPriceListsRepository({SupabaseClient? client}) : _client = client ?? _tryClient();
  final SupabaseClient? _client;
  static SupabaseClient? _tryClient() {
    try { return Supabase.instance.client; } catch (_) { return null; }
  }
  SupabaseClient get _db {
    final db = _client;
    if (db == null) throw StateError('Supabase غير مهيأ؛ تعذر الوصول لقوائم الأسعار.');
    return db;
  }

  Future<List<Map<String, dynamic>>> fetchLists(String companyId, {String kind = 'sale'}) async {
    final rows = await _db.from('erp_price_lists')
      .select('id, price_list_code, price_list_name, price_kind, currency_code, starts_on, ends_on, is_default, is_active, notes')
      .eq('company_id', companyId.trim()).eq('price_kind', kind)
      .order('price_list_code');
    return rows.map((r) => Map<String, dynamic>.from(r)).toList();
  }
  Future<List<Map<String, dynamic>>> fetchCurrencies(String companyId) async {
    try {
      final rows = await _db.from('erp_currencies')
        .select('currency_code,currency_name_ar,currency_symbol')
        .eq('company_id', companyId.trim()).eq('is_active', true).order('currency_code');
      return rows.map((r) => Map<String, dynamic>.from(r)).toList();
    } catch (_) {
      // Keep price-list entry usable with built-in currency choices until the master table is installed.
      return <Map<String, dynamic>>[];
    }
  }
  Future<List<Map<String, dynamic>>> fetchItems(String companyId, {int offset = 0, int pageSize = 1000, String search = ''}) async {
    if (offset < 0 || pageSize < 1 || pageSize > 1000) throw ArgumentError('نطاق صفحة الأصناف غير صالح.');
    var query = _db.from('erp_items')
      .select('id, item_code, item_name, base_unit, sale_price, purchase_price, is_active')
      .eq('company_id', companyId.trim()).eq('is_active', true);
    final term = search.trim();
    if (term.isNotEmpty) query = query.or('item_name.ilike.%$term%,item_code.ilike.%$term%');
    final rows = await query.order('item_code').range(offset, offset + pageSize - 1);
    return rows.map((r) => Map<String, dynamic>.from(r)).toList();
  }
  Future<List<Map<String, dynamic>>> fetchSelectableUnits(String companyId, List<String> itemIds) async {
    if (itemIds.isEmpty) return [];
    final rows = await _db.from('erp_item_units')
      .select('id,item_id,unit_code,unit_name,conversion_factor,is_base_unit,is_selectable')
      .eq('company_id', companyId.trim()).eq('is_active', true).eq('is_selectable', true)
      .inFilter('item_id', itemIds).order('unit_name');
    return rows.map((r) => Map<String, dynamic>.from(r)).toList();
  }
  Future<List<Map<String, dynamic>>> fetchParties(String companyId, String kind, {int offset = 0, int pageSize = 1000, String search = ''}) async {
    if (offset < 0 || pageSize < 1 || pageSize > 1000) throw ArgumentError('نطاق صفحة الأطراف غير صالح.');
    var query = _db.from('erp_parties')
      .select('id, party_code, party_name, party_kind, is_active')
      .eq('company_id', companyId.trim()).eq('is_active', true)
      .inFilter('party_kind', [kind, 'both']);
    final term = search.trim();
    if (term.isNotEmpty) query = query.or('party_name.ilike.%$term%,party_code.ilike.%$term%');
    final rows = await query.order('party_name').range(offset, offset + pageSize - 1);
    return rows.map((r) => Map<String, dynamic>.from(r)).toList();
  }
  Future<List<Map<String, dynamic>>> fetchLines(String companyId, String listId, {int offset = 0, int pageSize = 1000}) async {
    if (offset < 0 || pageSize < 1 || pageSize > 1000) throw ArgumentError('نطاق صفحة تفاصيل قائمة الأسعار غير صالح.');
    final rows = await _db.from('erp_price_list_lines')
      .select('id, item_id, item_unit_id, min_quantity, unit_price, discount_percent, starts_on, ends_on')
      .eq('company_id', companyId.trim()).eq('price_list_id', listId)
      .order('item_id').range(offset, offset + pageSize - 1);
    return rows.map((r) => Map<String, dynamic>.from(r)).toList();
  }
  Future<void> createList({
    required String companyId, String? code, required String name,
    required String kind, bool isDefault = false, String currency = 'EGP', String? notes,
  }) async {
    if (companyId.trim().isEmpty || name.trim().isEmpty) {
      throw ArgumentError('الشركة واسم القائمة حقول مطلوبة.');
    }
    if (!['sale','purchase'].contains(kind)) throw ArgumentError('نوع القائمة غير صحيح.');
    await _db.rpc('erp_create_price_list', params: {
      'p_company_id': companyId.trim(),
      'p_code': '',
      'p_name': name.trim(),
      'p_kind': kind,
      'p_is_default': isDefault,
      'p_currency_code': currency.trim().isEmpty ? 'EGP' : currency.trim().toUpperCase(),
      'p_notes': _blank(notes),
    });
  }
  Future<void> addLine({
    required String companyId, required String listId, required String itemId,
    required double unitPrice, double minQuantity = 1, double discountPercent = 0,
    String? unitId,
  }) async {
    if (unitPrice < 0 || minQuantity <= 0 || discountPercent < 0 || discountPercent > 100) {
      throw ArgumentError('راجع السعر والحد الأدنى ونسبة الخصم.');
    }
    await _db.from('erp_price_list_lines').insert({
      'company_id': companyId.trim(), 'price_list_id': listId, 'item_id': itemId,
      'unit_price': unitPrice, 'min_quantity': minQuantity, 'discount_percent': discountPercent,
      'item_unit_id': unitId,
    });
  }
  Future<void> assignParty({
    required String companyId, required String partyId, required String listId,
  }) async {
    final company = companyId.trim();
    if (company.isEmpty || partyId.trim().isEmpty || listId.trim().isEmpty) {
      throw ArgumentError('الشركة والطرف وقائمة الأسعار بيانات مطلوبة للربط.');
    }

    final list = await _db.from('erp_price_lists')
      .select('price_kind,is_active')
      .eq('company_id', company)
      .eq('id', listId)
      .maybeSingle();
    if (list == null || list['is_active'] != true) {
      throw StateError('قائمة الأسعار غير موجودة أو غير نشطة داخل الشركة.');
    }

    final party = await _db.from('erp_parties')
      .select('is_active,can_be_customer,can_be_supplier')
      .eq('company_id', company)
      .eq('id', partyId)
      .maybeSingle();
    if (party == null || party['is_active'] != true) {
      throw StateError('العميل أو المورد غير موجود أو غير نشط داخل الشركة.');
    }
    final compatible = list['price_kind'] == 'sale'
      ? party['can_be_customer'] == true
      : list['price_kind'] == 'purchase' && party['can_be_supplier'] == true;
    if (!compatible) {
      throw ArgumentError(list['price_kind'] == 'sale'
        ? 'قائمة البيع لا يمكن ربطها إلا بعميل.'
        : 'قائمة الشراء لا يمكن ربطها إلا بمورد.');
    }

    await _db.from('erp_party_price_lists').upsert({
      'company_id': company, 'party_id': partyId, 'price_list_id': listId,
    }, onConflict: 'party_id,price_list_id');
  }

  Future<Map<String, dynamic>?> resolvePrice({
    required String companyId, required String itemId, required String kind,
    required double quantity, String? partyId, DateTime? priceDate, String? unitId,
  }) async {
    final day = (priceDate ?? DateTime.now()).toIso8601String().substring(0, 10);
    final result = await _db.rpc('erp_resolve_item_price', params: {
      'p_company_id': companyId.trim(),
      'p_item_id': itemId,
      'p_price_kind': kind,
      'p_quantity': quantity,
      'p_party_id': partyId,
      'p_price_date': day,
      'p_item_unit_id': unitId,
    });
    if (result is List && result.isNotEmpty) return Map<String, dynamic>.from(result.first as Map);
    if (result is Map) return Map<String, dynamic>.from(result);
    return null;
  }

  Future<void> setListActive(String id, bool active) async {
    await _db.from('erp_price_lists').update({'is_active': active}).eq('id', id);
  }
  static String? _blank(String? value) => value == null || value.trim().isEmpty ? null : value.trim();
}
