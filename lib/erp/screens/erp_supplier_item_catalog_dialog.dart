import 'package:excel/excel.dart' as excel;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ErpSupplierItemCatalogDialog extends StatefulWidget {
  const ErpSupplierItemCatalogDialog({super.key, required this.companyId, required this.supplierId, required this.supplierName});
  final String companyId;
  final String supplierId;
  final String supplierName;

  @override
  State<ErpSupplierItemCatalogDialog> createState() => _ErpSupplierItemCatalogDialogState();
}

class _ErpSupplierItemCatalogDialogState extends State<ErpSupplierItemCatalogDialog> {
  static const purple = Color(0xFF3E007D);
  final db = Supabase.instance.client;
  final search = TextEditingController();
  final endpoint = TextEditingController();
  final secretRef = TextEditingController();
  final Map<String, TextEditingController> supplierCodes = {};
  final Map<String, TextEditingController> offerPrices = {};
  final Map<String, TextEditingController> minimumQuantities = {};
  final Map<String, TextEditingController> maximumQuantities = {};
  final Map<String, List<Map<String, dynamic>>> itemUnitsById = {};
  final Map<String, Set<int>> allowedSaleLevels = {};
  List<Map<String,dynamic>> items = [], categories = [], links = [], rules = [];
  Set<String> selectedItems = {}, selectedCategories = {};
  String mode = 'selected', authType = 'none';
  bool loading = true, saving = false;
  String message = '', error = '';

  String s(dynamic value) => (value ?? '').toString();
  @override
  void initState() { super.initState(); _load(); }
  @override
  void dispose() { search.dispose(); endpoint.dispose(); secretRef.dispose(); for (final map in [supplierCodes, offerPrices, minimumQuantities, maximumQuantities]) {
    for (final c in map.values) { c.dispose(); }
  } super.dispose(); }

  Future<void> _load() async {
    setState(() { loading = true; error = ''; });
    try {
      final results = await Future.wait<dynamic>([
        db.from('erp_items').select('id,item_code,item_name,category_id,is_active').eq('company_id', widget.companyId).eq('is_active', true).order('item_code').limit(5000),
        db.from('erp_item_categories').select('id,category_code,category_name,parent_id,is_active').eq('company_id', widget.companyId).eq('is_active', true).order('category_code').limit(2000),
        db.from('erp_supplier_item_settings').select().eq('company_id', widget.companyId).eq('supplier_id', widget.supplierId).maybeSingle(),
        db.from('erp_supplier_item_links').select('item_id,supplier_item_code,source,is_active,offer_price,min_quantity,max_quantity,sale_unit_level_1_allowed,sale_unit_level_2_allowed,sale_unit_level_3_allowed').eq('company_id', widget.companyId).eq('supplier_id', widget.supplierId),
        db.from('erp_supplier_category_rules').select('category_id,include_future').eq('company_id', widget.companyId).eq('supplier_id', widget.supplierId),
        db.from('erp_supplier_catalog_integrations').select().eq('company_id', widget.companyId).eq('supplier_id', widget.supplierId).maybeSingle(),
      ]);
      items = (results[0] as List).map((e) => Map<String,dynamic>.from(e)).toList();
      final itemIds = items.map((item) => s(item['id'])).where((id) => id.isNotEmpty).toList();
      for (var start = 0; start < itemIds.length; start += 200) {
        final end = start + 200 < itemIds.length ? start + 200 : itemIds.length;
        final unitRows = await db.from('erp_item_units')
            .select('item_id,unit_level,unit_name,is_selectable,is_implicit')
            .eq('company_id', widget.companyId)
            .eq('is_active', true)
            .eq('is_selectable', true)
            .eq('is_implicit', false)
            .inFilter('item_id', itemIds.sublist(start, end));
        for (final raw in unitRows.whereType<Map>()) {
          final unit = Map<String, dynamic>.from(raw);
          final id = s(unit['item_id']);
          (itemUnitsById[id] ??= <Map<String, dynamic>>[]).add(unit);
        }
      }
      for (final rows in itemUnitsById.values) {
        rows.sort((a, b) => (int.tryParse(s(a['unit_level'])) ?? 99)
            .compareTo(int.tryParse(s(b['unit_level'])) ?? 99));
      }
      categories = (results[1] as List).map((e) => Map<String,dynamic>.from(e)).toList();
      final setting = results[2] as Map<String,dynamic>?;
      if (setting == null) {
        await db.from('erp_supplier_item_settings').insert({'company_id': widget.companyId, 'supplier_id': widget.supplierId, 'selection_mode': 'selected'});
        mode = 'selected';
      } else { mode = s(setting['selection_mode']) == 'all' ? 'all' : 'selected'; }
      links = (results[3] as List).map((e) => Map<String,dynamic>.from(e)).toList();
      rules = (results[4] as List).map((e) => Map<String,dynamic>.from(e)).toList();
      selectedItems = links.where((e) => e['is_active'] == true).map((e) => s(e['item_id'])).toSet();
      // In "all" mode keep the selector visible and preselect every active
      // master item. This lets the supplier maintain its own item codes,
      // offer prices and Excel mapping without changing the all-items policy.
      if (mode == 'all') {
        selectedItems.addAll(items.map((item) => s(item['id'])).where((id) => id.isNotEmpty));
      }
      for (final item in items) {
        final id = s(item['id']);
        allowedSaleLevels.putIfAbsent(id, () => <int>{1});
      }
      selectedCategories = rules.map((e) => s(e['category_id'])).toSet();
      for (final row in links) {
        final id = s(row['item_id']);
        supplierCodes[id] = TextEditingController(text: s(row['supplier_item_code']));
        offerPrices[id] = TextEditingController(text: s(row['offer_price']));
        minimumQuantities[id] = TextEditingController(text: s(row['min_quantity']).isEmpty ? '1' : s(row['min_quantity']));
        maximumQuantities[id] = TextEditingController(text: s(row['max_quantity']));
        allowedSaleLevels[id] = <int>{
          if (row['sale_unit_level_1_allowed'] != false) 1,
          if (row['sale_unit_level_2_allowed'] == true) 2,
          if (row['sale_unit_level_3_allowed'] == true) 3,
        };
      }
      final api = results[5] as Map<String,dynamic>?;
      if (api != null) {
        endpoint.text = s(api['endpoint_url']);
        secretRef.text = s(api['credential_secret_ref']);
        authType = s(api['auth_type']).isEmpty ? 'none' : s(api['auth_type']);
      }
      if (mounted) setState(() { loading = false; });
    } catch (e) { if (mounted) setState(() { loading = false; error = 'تعذر تحميل ربط الأصناف: ' + e.toString(); }); }
  }

  Widget _saleUnitControls(String itemId) {
    final units = itemUnitsById[itemId] ?? const <Map<String, dynamic>>[];
    final byLevel = <int, Map<String, dynamic>>{
      for (final unit in units)
        if (int.tryParse(s(unit['unit_level'])) != null)
          int.parse(s(unit['unit_level'])): unit,
    };
    final selected = allowedSaleLevels.putIfAbsent(itemId, () => <int>{1});
    return SizedBox(
      width: 122,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('وحدات البيع', style: TextStyle(fontSize: 9, color: purple, fontWeight: FontWeight.w800)),
        Row(mainAxisSize: MainAxisSize.min, children: [
          for (final level in [1, 2, 3]) ...[
            SizedBox(
              width: 39,
              child: byLevel[level] == null
                  ? const SizedBox(height: 39)
                  : Tooltip(
                      message: s(byLevel[level]!['unit_name']),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(s(byLevel[level]!['unit_name']), maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 8, color: purple, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 1),
                        SizedBox(
                          width: 22, height: 22,
                          child: Checkbox(
                            value: level == 1 || selected.contains(level),
                            visualDensity: const VisualDensity(horizontal: -4, vertical: -4),
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            activeColor: purple,
                            onChanged: level == 1 ? null : (value) {
                              setState(() {
                                if (value == true) {
                                  selected.add(level);
                                } else {
                                  selected.remove(level);
                                }
                              });
                            },
                          ),
                        ),
                      ]),
                    ),
            ),
            if (level < 3) const SizedBox(width: 2),
          ],
        ]),
      ]),
    );
  }

  Future<void> _save() async {
    setState(() { saving = true; error = ''; message = ''; });
    try {
      // Validate every selected row before changing any persisted supplier links.
      // This prevents a bad value late in the list from leaving all old links disabled.
      final preparedLinks = <Map<String, dynamic>>[];
      for (final id in selectedItems) {
        final code = supplierCodes[id]?.text.trim() ?? '';
        final minRaw = minimumQuantities.putIfAbsent(id, () => TextEditingController(text: '1')).text.trim();
        final maxRaw = maximumQuantities.putIfAbsent(id, () => TextEditingController()).text.trim();
        final offerRaw = offerPrices.putIfAbsent(id, () => TextEditingController()).text.trim();
        final minQuantity = minRaw.isEmpty ? 1.0 : double.tryParse(minRaw);
        final maxQuantity = maxRaw.isEmpty ? null : double.tryParse(maxRaw);
        final offerPrice = offerRaw.isEmpty ? null : double.tryParse(offerRaw);
        if (minQuantity == null || !minQuantity.isFinite || minQuantity <= 0 ||
            (maxRaw.isNotEmpty && (maxQuantity == null || !maxQuantity.isFinite || maxQuantity < minQuantity)) ||
            (offerRaw.isNotEmpty && (offerPrice == null || !offerPrice.isFinite || offerPrice < 0))) {
          throw StateError('راجع سعر العرض والحد الأدنى والأقصى للكميات للصنف: $id');
        }
        preparedLinks.add({
          'company_id': widget.companyId, 'supplier_id': widget.supplierId, 'item_id': id,
          'supplier_item_code': code.isEmpty ? null : code,
          'offer_price': offerPrice,
          'min_quantity': minQuantity,
          'max_quantity': maxQuantity,
          'sale_unit_level_1_allowed': true,
          'sale_unit_level_2_allowed': allowedSaleLevels[id]?.contains(2) ?? false,
          'sale_unit_level_3_allowed': allowedSaleLevels[id]?.contains(3) ?? false,
          'source': 'manual', 'is_active': true,
          'updated_at': DateTime.now().toIso8601String(),
        });
      }
      await db.from('erp_supplier_item_settings').upsert({
        'company_id': widget.companyId, 'supplier_id': widget.supplierId, 'selection_mode': mode,
        'default_source': 'manual', 'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'company_id,supplier_id');
      // Activate/update the chosen links first. Only after all upserts succeed
      // are previously linked, now-unselected items marked inactive.
      for (final link in preparedLinks) {
        await db.from('erp_supplier_item_links').upsert(link, onConflict: 'company_id,supplier_id,item_id');
      }
      for (final existing in links) {
        final existingId = s(existing['item_id']);
        if (existingId.isEmpty || selectedItems.contains(existingId)) continue;
        await db.from('erp_supplier_item_links')
            .update({'is_active': false})
            .eq('company_id', widget.companyId)
            .eq('supplier_id', widget.supplierId)
            .eq('item_id', existingId);
      }
      await db.from('erp_supplier_category_rules').delete().eq('company_id', widget.companyId).eq('supplier_id', widget.supplierId);
      for (final id in selectedCategories) {
        await db.from('erp_supplier_category_rules').insert({
          'company_id': widget.companyId, 'supplier_id': widget.supplierId, 'category_id': id,
          'include_future': true, 'source': 'manual',
        });
      }
      await db.from('erp_supplier_catalog_integrations').upsert({
        'company_id': widget.companyId, 'supplier_id': widget.supplierId,
        'integration_name': 'ربط كتالوج ' + widget.supplierName,
        'endpoint_url': endpoint.text.trim().isEmpty ? null : endpoint.text.trim(),
        'auth_type': authType, 'credential_secret_ref': secretRef.text.trim().isEmpty ? null : secretRef.text.trim(),
        'sync_enabled': false, 'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'company_id,supplier_id');
      if (mounted) setState(() { saving = false; message = 'تم حفظ سياسة عرض الأصناف وربط أكواد المورد.'; });
    } catch (e) { if (mounted) setState(() { saving = false; error = 'تعذر الحفظ: ' + e.toString(); }); }
  }

  Future<void> _importExcel() async {
    try {
      final picked = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: const ['xlsx'], withData: true);
      if (picked == null || picked.files.isEmpty) return;
      final bytes = picked.files.single.bytes;
      if (bytes == null || bytes.isEmpty) throw StateError('ملف Excel غير قابل للقراءة.');
      final book = excel.Excel.decodeBytes(bytes);
      final sheet = book.tables.values.firstWhere((e) => e.rows.isNotEmpty, orElse: () => throw StateError('الملف فارغ.'));
      final headers = sheet.rows.first.map((e) => (e?.value?.toString() ?? '').trim()).toList();
      int col(List<String> names) => headers.indexWhere((h) => names.contains(h));
      final codeCol = col(['كود الصنف في سلسلة','كود سلسلة','كود الصنف']);
      final nameCol = col(['اسم الصنف','الاسم']);
      final supplierCodeCol = col(['كود الصنف لدى المورد','كود المورد','Supplier Item Code']);
      if (supplierCodeCol < 0 || (codeCol < 0 && nameCol < 0)) {
        throw StateError('يلزم عمود كود الصنف لدى المورد، ومعه كود الصنف في سلسلة أو اسم الصنف.');
      }
      final byCode = {for (final item in items) s(item['item_code']).toLowerCase(): item};
      final byName = {for (final item in items) s(item['item_name']).toLowerCase(): item};
      var matched = 0, unmatched = 0;
      for (final row in sheet.rows.skip(1)) {
        String cell(int index) => index >= 0 && index < row.length ? (row[index]?.value?.toString().trim() ?? '') : '';
        final supplierCode = cell(supplierCodeCol);
        if (supplierCode.isEmpty) continue;
        final localCode = cell(codeCol);
        final name = cell(nameCol);
        final item = (localCode.isNotEmpty ? byCode[localCode.toLowerCase()] : null) ?? (name.isNotEmpty ? byName[name.toLowerCase()] : null);
        if (item == null) { unmatched++; continue; }
        final id = s(item['id']);
        selectedItems.add(id);
        supplierCodes.putIfAbsent(id, () => TextEditingController()).text = supplierCode;
        matched++;
      }
      if (mounted) setState(() => message = 'تمت مطابقة ' + matched.toString() + ' صنف، وغير المطابق: ' + unmatched.toString() + '. راجع النتائج ثم اضغط حفظ.');
    } catch (e) { if (mounted) setState(() => error = 'فشل استيراد Excel: ' + e.toString()); }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = items.where((item) => (s(item['item_code']) + ' ' + s(item['item_name'])).toLowerCase().contains(search.text.toLowerCase())).toList();
    return Directionality(textDirection: TextDirection.rtl, child: AlertDialog(
      title: Text('أصناف المورد: ' + widget.supplierName, style: const TextStyle(color: purple, fontWeight: FontWeight.w900)),
      content: SizedBox(width: 1120, height: 680, child: loading ? const Center(child: CircularProgressIndicator()) : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (error.isNotEmpty) Text(error, style: const TextStyle(color: Colors.red)),
        if (message.isNotEmpty) Text(message, style: const TextStyle(color: Colors.green)),
        CheckboxListTile(value: mode == 'all', onChanged: saving ? null : (v) => setState(() { mode = v == true ? 'all' : 'selected'; if (mode == 'all') selectedItems.addAll(items.map((item) => s(item['id'])).where((id) => id.isNotEmpty)); }), title: const Text('عرض كل الأصناف'), subtitle: const Text('عند التفعيل تظهر الأصناف الحالية والجديدة للمورد.')),
        TextField(controller: search, onChanged: (_) => setState(() {}), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), labelText: 'بحث باسم الصنف أو الكود')),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 4, children: [
            OutlinedButton.icon(onPressed: _importExcel, icon: const Icon(Icons.upload_file), label: const Text('استيراد Excel')),
            Text('الأصناف المحددة: ' + selectedItems.length.toString() + ' • الفئات: ' + selectedCategories.length.toString()),
          ]),
        const SizedBox(height: 6),
        Expanded(child: Row(children: [
            SizedBox(width: 245, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('اختيار حسب الفئة', style: TextStyle(fontWeight: FontWeight.bold, color: purple)),
              Expanded(child: ListView(children: categories.map((cat) => CheckboxListTile(dense: true, contentPadding: EdgeInsets.zero,
                value: selectedCategories.contains(s(cat['id'])),
                title: Text(s(cat['category_name']), maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(s(cat['category_code'])),
                onChanged: (v) => setState(() { if (v == true) selectedCategories.add(s(cat['id'])); else selectedCategories.remove(s(cat['id'])); }),
              )).toList())),
            ])),
            const VerticalDivider(),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('اختيار أصناف محددة', style: TextStyle(fontWeight: FontWeight.bold, color: purple)),
              Expanded(child: ListView.builder(itemCount: filtered.length, itemBuilder: (context,index) {
                final item = filtered[index];
                final id = s(item['id']);
                final checked = selectedItems.contains(id);
                return ListTile(dense: true, leading: Checkbox(value: checked, onChanged: mode == 'all' ? null : (v) => setState(() { if (v == true) selectedItems.add(id); else selectedItems.remove(id); })),
                  title: Text(s(item['item_name'])), subtitle: Text(s(item['item_code']) + ' • ' + s(item['category_id'])),
                  trailing: SizedBox(
                    width: 560,
                    child: Row(children: [
                      Expanded(child: TextField(
                        controller: supplierCodes.putIfAbsent(id, () => TextEditingController()),
                        decoration: const InputDecoration(isDense: true, labelText: 'كود المورد'),
                      )),
                      const SizedBox(width: 5),
                      Expanded(child: TextField(
                        controller: offerPrices.putIfAbsent(id, () => TextEditingController()),
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(isDense: true, labelText: 'سعر العرض'),
                      )),
                      const SizedBox(width: 5),
                      SizedBox(width: 66, child: TextField(
                        controller: minimumQuantities.putIfAbsent(id, () => TextEditingController(text: '1')),
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(isDense: true, labelText: 'أقل كمية'),
                      )),
                      const SizedBox(width: 5),
                      SizedBox(width: 66, child: TextField(
                        controller: maximumQuantities.putIfAbsent(id, () => TextEditingController()),
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(isDense: true, labelText: 'أقصى كمية'),
                      )),
                      const SizedBox(width: 2),
                      _saleUnitControls(id),
                    ]),
                  ),
                  onTap: () => setState(() { if (checked) selectedItems.remove(id); else selectedItems.add(id); }),
                );
              })),
            ])),
          ])),
        const Divider(),
        ExpansionTile(title: const Text('إعداد الربط API'), subtitle: const Text('إعداد الاتصال آمنًا عبر مرجع سر محفوظ خارج قاعدة البيانات'), children: [
          const ListTile(leading: Icon(Icons.info_outline), title: Text('إعداد API متاح للتجهيز'), subtitle: Text('لن تبدأ المزامنة الفعلية قبل ربط خدمة تكامل آمنة ومخطط API الخاص بالمورد.')),
          TextField(controller: endpoint, decoration: const InputDecoration(labelText: 'رابط API')),
          DropdownButtonFormField<String>(value: authType, decoration: const InputDecoration(labelText: 'نوع المصادقة'), items: const [
            DropdownMenuItem(value: 'none', child: Text('بدون مصادقة')),
            DropdownMenuItem(value: 'api_key', child: Text('مفتاح API')),
            DropdownMenuItem(value: 'bearer', child: Text('Bearer Token')),
            DropdownMenuItem(value: 'basic', child: Text('Basic')),
            DropdownMenuItem(value: 'oauth2', child: Text('OAuth 2.0')),
          ], onChanged: (v) => setState(() => authType = v ?? 'none')),
          TextField(controller: secretRef, decoration: const InputDecoration(labelText: 'مرجع السر في مخزن الأسرار (لا تضع المفتاح نفسه هنا)')),
          const Padding(padding: EdgeInsets.all(8), child: Text('إعداد الاتصال محفوظ فقط. المزامنة الفعلية لا تبدأ حتى تجهيز خدمة تكامل آمنة ومخطط API الخاص بالمورد.', style: TextStyle(color: Colors.deepOrange))),
        ]),
      ])),
      actions: [
        TextButton(onPressed: saving ? null : () => Navigator.pop(context), child: const Text('إغلاق')),
        FilledButton.icon(onPressed: saving || loading ? null : _save, icon: const Icon(Icons.save), label: Text(saving ? 'جارٍ الحفظ...' : 'حفظ الربط')),
      ],
    ));
  }
}
