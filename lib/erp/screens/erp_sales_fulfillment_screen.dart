import 'package:flutter/material.dart';
import '../widgets/erp_quick_task_button.dart';
import '../widgets/erp_keyboard_navigation.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ErpSalesFulfillmentScreen extends StatefulWidget {
  const ErpSalesFulfillmentScreen({
    super.key,
    required this.companyId,
    required this.kind,
  });

  final String companyId;
  final String kind; // preparation | delivery

  @override
  State<ErpSalesFulfillmentScreen> createState() => _ErpSalesFulfillmentScreenState();
}

class _ErpSalesFulfillmentScreenState extends State<ErpSalesFulfillmentScreen> {
  final _db = Supabase.instance.client;
  final Map<String, TextEditingController> _manualNumbers = {};
  final Map<String, TextEditingController> _weights = {};
  final Map<String, TextEditingController> _loads = {};
  List<Map<String, dynamic>> _invoices = [];
  List<Map<String, dynamic>> _parties = [];
  List<Map<String, dynamic>> _saved = [];
  List<Map<String, dynamic>> _preparations = [];
  final Set<String> _selectedInvoiceIds = {};
  final Set<String> _selectedPreparationIds = {};
  String _sourceMode = 'preparation';
  bool _loading = false;
  bool _saving = false;
  bool _canDirectLoad = false;
  String? _error;
  String? _message;

  bool get _isPreparation => widget.kind == 'preparation';
  String get _title => _isPreparation ? 'إذن التجهيز' : 'إذن التسليم';
  String _s(dynamic value) => (value ?? '').toString();
  double _n(dynamic value) => value is num ? value.toDouble() : double.tryParse(_s(value)) ?? 0;
  String _money(dynamic value) => _n(value).toStringAsFixed(2);

  @override
  void initState() {
    super.initState();
    _sourceMode = _isPreparation ? 'invoice' : 'preparation';
    _load();
  }

  @override
  void dispose() {
    for (final c in [..._manualNumbers.values, ..._weights.values, ..._loads.values]) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _controller(Map<String, TextEditingController> map, String key, [String initial = '']) {
    return map.putIfAbsent(key, () => TextEditingController(text: initial));
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; _message = null; });
    try {
      final result = await _db.from('erp_sales_documents')
          .select('id, auto_number, document_number, document_date, customer_id, grand_total, status')
          .eq('company_id', widget.companyId)
          .eq('document_type', 'invoice')
          .inFilter('status', ['draft', 'approved', 'posted'])
          .order('document_date', ascending: false)
          .limit(1000);
      final parties = await _db.from('erp_parties')
          .select('id, party_name, area, district, governorate')
          .eq('company_id', widget.companyId)
          .eq('is_active', true)
          .limit(3000);
      final saved = await _db.from('erp_sales_fulfillment_documents')
          .select('*')
          .eq('company_id', widget.companyId)
          .eq('kind', widget.kind)
          .order('created_at', ascending: false)
          .limit(1000);
      final prep = _isPreparation ? <Map<String, dynamic>>[] : (await _db
          .from('erp_sales_fulfillment_documents')
          .select('id, invoice_id, manual_number, customer_name, invoice_amount, weight_kg, load_kg, status')
          .eq('company_id', widget.companyId)
          .eq('kind', 'preparation')
          .inFilter('status', ['draft', 'completed'])
          .order('created_at', ascending: false)
          .limit(1000)).map((e) => Map<String, dynamic>.from(e)).toList();
      final userId = _db.auth.currentUser?.id;
      var canDirect = false;
      if (userId != null) {
        final member = await _db.from('erp_company_members')
            .select('member_role')
            .eq('company_id', widget.companyId)
            .eq('user_id', userId)
            .eq('is_active', true)
            .maybeSingle();
        final role = _s(member?['member_role']).toLowerCase();
        canDirect = role == 'owner' || role == 'admin';
        if (!canDirect) {
          final permission = await _db.from('erp_user_permissions')
              .select('allow_access,can_edit')
              .eq('company_id', widget.companyId)
              .eq('user_id', userId)
              .inFilter('menu_key', ['مبيعات::حركات::إذن التسليم', 'المبيعات والعملاء::حركات::إذن التسليم'])
              .maybeSingle();
          canDirect = permission?['allow_access'] == true && permission?['can_edit'] == true;
        }
      }
      if (!mounted) return;
      setState(() {
        _invoices = result.map((e) => Map<String, dynamic>.from(e)).toList();
        _parties = parties.map((e) => Map<String, dynamic>.from(e)).toList();
        _saved = saved.map((e) => Map<String, dynamic>.from(e)).toList();
        _preparations = prep;
        _canDirectLoad = canDirect;
        _loading = false;
      });
      for (final row in saved) {
        final id = _s(row['invoice_id']);
        if (id.isNotEmpty) _controller(_manualNumbers, id).text = _s(row['manual_number']);
      }
    } catch (e) {
      if (mounted) setState(() { _loading = false; _error = 'تعذر تحميل مستندات البيع: $e'; });
    }
  }

  String _customer(String? id) {
    final rows = _parties.where((p) => _s(p['id']) == id);
    return rows.isEmpty ? 'عميل غير محدد' : _s(rows.first['party_name']);
  }

  String _invoiceSerial(String? id) {
    final rows = _invoices.where((invoice) => _s(invoice['id']) == id);
    if (rows.isEmpty) return id ?? '—';
    final invoice = rows.first;
    return _s(invoice['auto_number']).isNotEmpty
        ? _s(invoice['auto_number'])
        : _s(invoice['document_number']);
  }

  String _area(String? id) {
    final rows = _parties.where((p) => _s(p['id']) == id);
    if (rows.isEmpty) return '—';
    final p = rows.first;
    return [_s(p['area']), _s(p['district']), _s(p['governorate'])]
        .where((v) => v.trim().isNotEmpty).join(' / ').ifEmpty('—');
  }

  Future<void> _pickInvoices() async {
    final chosen = <String>{..._selectedInvoiceIds};
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
        title: const Text('جلب فواتير البيع — F1'),
        content: SizedBox(width: 700, height: 420, child: Column(children: [
          Row(children: [
            Text('المحدد: ${chosen.length}'),
            const Spacer(),
            TextButton(onPressed: () => setDialogState(() => chosen.addAll(_invoices.map((r) => _s(r['id'])))), child: const Text('تحديد الكل')),
            TextButton(onPressed: () => setDialogState(chosen.clear), child: const Text('مسح التحديد')),
          ]),
          Expanded(child: ListView.builder(
            itemCount: _invoices.length,
            itemBuilder: (context, index) {
              final row = _invoices[index];
              final id = _s(row['id']);
              return CheckboxListTile(
                value: chosen.contains(id),
                title: Text('مسلسل ${_s(row['auto_number'])} • فاتورة ${_s(row['document_number'])}'),
                subtitle: Text('${_customer(_s(row['customer_id']))} • ${_area(_s(row['customer_id']))} • ${_money(row['grand_total'])} ج.م'),
                onChanged: (v) => setDialogState(() { if (v == true) chosen.add(id); else chosen.remove(id); }),
              );
            },
          )),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
          FilledButton(onPressed: () {
            setState(() {
              _selectedInvoiceIds
                ..clear()
                ..addAll(chosen);
              for (final id in chosen) {
                _controller(_manualNumbers, id);
                _controller(_weights, id, '0');
                _controller(_loads, id, '0');
              }
            });
            Navigator.pop(dialogContext);
          }, child: const Text('اعتماد الاختيار')),
        ],
      )),
    );
  }

  Future<void> _pickPreparations() async {
    final chosen = <String>{..._selectedPreparationIds};
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
        title: const Text('جلب أذون التجهيز — F1'),
        content: SizedBox(width: 650, height: 400, child: ListView.builder(
          itemCount: _preparations.length,
          itemBuilder: (context, index) {
            final row = _preparations[index];
            final id = _s(row['id']);
            final invoice = _invoices.where((i) => _s(i['id']) == _s(row['invoice_id']));
            final invoiceText = invoice.isEmpty ? _s(row['invoice_id']) : 'فاتورة ${_s(invoice.first['document_number'])}';
            return CheckboxListTile(
              value: chosen.contains(id),
              title: Text('إذن تجهيز ${_s(row['manual_number'])} • $invoiceText'),
              subtitle: Text('${_s(row['customer_name'])} • ${_money(row['invoice_amount'])} ج.م • وزن ${_money(row['weight_kg'])} كجم'),
              onChanged: (v) => setDialogState(() { if (v == true) chosen.add(id); else chosen.remove(id); }),
            );
          },
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
          FilledButton(onPressed: () {
            setState(() {
              _selectedPreparationIds..clear()..addAll(chosen);
              _selectedInvoiceIds
                ..clear()
                ..addAll(_preparations.where((p) => chosen.contains(_s(p['id']))).map((p) => _s(p['invoice_id'])));
              for (final id in _selectedInvoiceIds) {
                _controller(_manualNumbers, id);
                final sourcePrep = _preparations.where((p) =>
                    chosen.contains(_s(p['id'])) && _s(p['invoice_id']) == id);
                final prep = sourcePrep.isEmpty ? <String, dynamic>{} : sourcePrep.first;
                _controller(_weights, id).text = _s(prep['weight_kg']).isEmpty ? '0' : _s(prep['weight_kg']);
                _controller(_loads, id).text = _s(prep['load_kg']).isEmpty ? '0' : _s(prep['load_kg']);
              }
            });
            Navigator.pop(dialogContext);
          }, child: const Text('اعتماد الاختيار')),
        ],
      )),
    );
  }

  Future<void> _save() async {
    if (_selectedInvoiceIds.isEmpty) {
      setState(() => _error = 'استخدم F1 لاختيار فاتورة أو أكثر.');
      return;
    }
    if (!_isPreparation && _sourceMode == 'direct' && !_canDirectLoad) {
      setState(() => _error = 'التحميل بدون تجهيز يحتاج صلاحية خاصة من شاشة صلاحيات المستخدمين.');
      return;
    }
    setState(() { _saving = true; _error = null; _message = null; });
    try {
      final rows = <Map<String, dynamic>>[];
      for (final invoiceId in _selectedInvoiceIds) {
        final invoice = _invoices.where((r) => _s(r['id']) == invoiceId);
        if (invoice.isEmpty) {
          throw StateError('إحدى فواتير البيع المختارة لم تعد متاحة؛ أعد تحميل القائمة.');
        }
        final prepIds = _isPreparation
            ? <String>[]
            : _preparations
                .where((p) => _selectedPreparationIds.contains(_s(p['id'])) && _s(p['invoice_id']) == invoiceId)
                .map((p) => _s(p['id']))
                .where((id) => id.isNotEmpty)
                .toSet()
                .toList();
        final weight = double.tryParse(_controller(_weights, invoiceId).text) ?? 0;
        final load = double.tryParse(_controller(_loads, invoiceId).text) ?? 0;
        if (!weight.isFinite || !load.isFinite || weight < 0 || load < 0) {
          throw ArgumentError('الوزن والحمولة يجب أن يكونا رقمين صالحين غير سالبين.');
        }
        rows.add({
          'invoice_id': invoiceId,
          'source_fulfillment_ids': prepIds,
          'source_mode': _isPreparation ? 'invoice' : _sourceMode,
          'weight_kg': weight,
          'load_kg': load,
        });
      }
      final result = await _db.rpc('erp_save_sales_fulfillment_batch', params: {
        'p_company_id': widget.companyId,
        'p_kind': widget.kind,
        'p_rows': rows,
      });
      final summary = Map<String, dynamic>.from(result as Map);
      final savedCount = (summary['saved_count'] as num?)?.toInt() ?? 0;
      if (mounted) setState(() {
        _saving = false;
        _message = 'تم حفظ $savedCount إذن دفعة واحدة. تم الاحتفاظ بأرقام الأذون المركزية الحالية.';
      });
      await _load();
    } catch (e) {
      if (mounted) setState(() {
        _saving = false;
        _error = 'تعذر حفظ دفعة الأذون؛ لم يتم اعتماد أي إذن جزئي: $e';
      });
    }
  }

  Future<void> _quickPreview() async {
    await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: Text('معاينة $_title'),
      content: SizedBox(width: 720, child: _saved.isEmpty
        ? const Text('لا توجد أذون محفوظة للمعاينة.')
        : SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: _saved.map((r) => ListTile(
            dense: true,
            title: Text('إذن ${_s(r['manual_number'])} • فاتورة ${_invoiceSerial(_s(r['invoice_id']))}'),
            subtitle: Text('${_s(r['customer_name'])} • ${_money(r['invoice_amount'])} ج.م'),
          )).toList()))),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق'))],
    ));
  }

  Future<void> _quickEdit() async {
    final editable = _saved.where((r) => _s(r['status']) == 'draft').toList();
    if (editable.isEmpty) {
      setState(() => _message = 'لا توجد أذون مسودة قابلة للتعديل؛ الأذون المكتملة أو الملغاة محمية.');
      return;
    }

    String selected = _s(editable.first['id']);
    final weight = TextEditingController(text: _s(editable.first['weight_kg']));
    final load = TextEditingController(text: _s(editable.first['load_kg']));
    final notes = TextEditingController(text: _s(editable.first['notes']));
    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialog) => AlertDialog(
            title: Text('تعديل بيانات $_title'),
            content: SizedBox(
              width: 520,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    itemHeight: 48,
                    value: selected,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'الإذن المسودة'),
                    items: editable.map((r) => DropdownMenuItem(
                      value: _s(r['id']),
                      child: Text('${_s(r['manual_number'])} • ${_s(r['customer_name'])}'),
                    )).toList(),
                    onChanged: (v) {
                      if (v == null) return;
                      final row = editable.firstWhere((r) => _s(r['id']) == v);
                      setDialog(() {
                        selected = v;
                        weight.text = _s(row['weight_kg']);
                        load.text = _s(row['load_kg']);
                        notes.text = _s(row['notes']);
                      });
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: weight,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'الوزن (كجم)', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: load,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'الحمولة (كجم)', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: notes,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'ملاحظات', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 6),
                  const Align(
                    alignment: Alignment.centerRight,
                    child: Text('رقم الإذن المركزي لا يمكن تغييره.', style: TextStyle(color: Colors.black54, fontSize: 12)),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
              FilledButton(
                onPressed: _saving ? null : () async {
                  final parsedWeight = double.tryParse(weight.text.trim());
                  final parsedLoad = double.tryParse(load.text.trim());
                  if (parsedWeight == null || parsedLoad == null ||
                      !parsedWeight.isFinite || !parsedLoad.isFinite ||
                      parsedWeight < 0 || parsedLoad < 0) {
                    setState(() => _error = 'الوزن والحمولة يجب أن يكونا رقمين صالحين غير سالبين.');
                    return;
                  }
                  setState(() { _saving = true; _error = null; _message = null; });
                  try {
                    final updated = await _db.from('erp_sales_fulfillment_documents')
                      .update({
                        'weight_kg': parsedWeight,
                        'load_kg': parsedLoad,
                        'notes': notes.text.trim().isEmpty ? null : notes.text.trim(),
                      })
                      .eq('id', selected)
                      .eq('company_id', widget.companyId)
                      .eq('status', 'draft')
                      .select('id')
                      .maybeSingle();
                    if (updated == null) {
                      throw StateError('الإذن لم يعد مسودة قابلة للتعديل؛ حدّث القائمة وحاول مجددًا.');
                    }
                    if (!mounted) return;
                    setState(() { _saving = false; _message = 'تم تحديث بيانات الإذن المسودة.'; });
                    if (ctx.mounted) Navigator.pop(ctx);
                    await _load();
                  } catch (e) {
                    if (mounted) setState(() { _saving = false; _error = 'تعذر تعديل الإذن: $e'; });
                  }
                },
                child: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ التعديل'),
              ),
            ],
          ),
        ),
      );
    } finally {
      weight.dispose();
      load.dispose();
      notes.dispose();
    }
  }

  Future<void> _quickDelete() async {
    final deletable = _saved.where((r) => _s(r['status']) == 'draft').toList();
    if (deletable.isEmpty) {
      setState(() => _message = 'لا توجد أذون مسودة قابلة للحذف؛ الأذون المكتملة أو الملغاة محمية.');
      return;
    }
    String selected = _s(deletable.first['id']);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: Text('حذف مسودة $_title'),
          content: SizedBox(
            width: 500,
            child: DropdownButtonFormField<String>(
              itemHeight: 48,
              value: selected,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'اختر الإذن المسودة'),
              items: deletable.map((r) => DropdownMenuItem(
                value: _s(r['id']),
                child: Text('${_s(r['manual_number'])} • ${_s(r['customer_name'])}'),
              )).toList(),
              onChanged: (v) { if (v != null) setDialog(() => selected = v); },
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لا')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('نعم، احذف المسودة'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    try {
      final deleted = await _db.from('erp_sales_fulfillment_documents')
        .delete()
        .eq('id', selected)
        .eq('company_id', widget.companyId)
        .eq('status', 'draft')
        .select('id');
      if (deleted.isEmpty) {
        throw StateError('الإذن لم يعد مسودة قابلة للحذف؛ لم يتم حذف أي إذن مكتمل.');
      }
      if (mounted) setState(() => _message = 'تم حذف المسودة المحددة فقط.');
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر حذف المسودة: $e');
    }
  }

  Widget _quickTask(String label, IconData icon, Color color, VoidCallback? action) =>
      ErpQuickTaskButton(label: label, icon: icon, onPressed: action, fallbackColor: color);

  @override
  Widget build(BuildContext context) {
    ErpKeyboardNavigation.registerActions(save: _save);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Focus(
        autofocus: true,
        onKeyEvent: (_, event) {
          if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.f1) {
            if (!_isPreparation && _sourceMode == 'preparation') { _pickPreparations(); }
            else { _pickInvoices(); }
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: ListView(padding: const EdgeInsets.all(12), children: [
          Card(color: const Color(0xFF3E007D), child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                const Icon(Icons.local_shipping_outlined, color: Color(0xFFFFA015), size: 30),
                const SizedBox(width: 10),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_title, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900)),
                  const Text('سلسلة • بنربط السوق ببعضه', style: TextStyle(color: Colors.white70)),
                ])),
              ]),
              const SizedBox(height: 8),
              SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
                _quickTask('تحديث', Icons.refresh, Colors.blue, _loading ? null : _load),
                _quickTask('إضافة', Icons.add_circle_outline, const Color(0xFF168447), _loading || _saving ? null : () {
                  if (_selectedInvoiceIds.isNotEmpty || _selectedPreparationIds.isNotEmpty) {
                    setState(() {
                      _error = 'تم الاحتفاظ بالفواتير وأذون التجهيز المحددة. احفظ الإذن الحالي أولًا قبل إنشاء إذن جديد.';
                      _message = null;
                    });
                    return;
                  }
                  setState(() { _message = 'اختر الفواتير أو أذون التجهيز لإضافة إذن جديد.'; _error = null; });
                  if (!_isPreparation && _sourceMode == 'preparation') { _pickPreparations(); } else { _pickInvoices(); }
                }),
                _quickTask('حفظ', Icons.save_outlined, const Color(0xFF168447), _saving || _loading ? null : _save),
                _quickTask('تعديل', Icons.edit_outlined, const Color(0xFFEF9B13), _loading ? null : _quickEdit),
                _quickTask('حذف', Icons.delete_outline, Colors.red, _loading ? null : _quickDelete),
                _quickTask('معاينة', Icons.visibility_outlined, const Color(0xFF6841A5), _quickPreview),
                _quickTask('طباعة', Icons.print_outlined, const Color(0xFF4056A1), _quickPreview),
                _quickTask('استيراد Excel', Icons.file_upload_outlined, const Color(0xFF137C8B), () => setState(() => _message = 'لاستيراد بيانات الإذن، استخدم اختيار الفواتير F1؛ استيراد البنود غير متاح في شاشة أذون التجهيز والتسليم.')),
                _quickTask('طباعة PDF', Icons.picture_as_pdf_outlined, const Color(0xFFB3261E), _quickPreview),
              ])),
            ]),
          )),
          if (_loading) const LinearProgressIndicator(),
          if (_error != null) Card(color: Colors.red.shade50, child: Padding(padding: const EdgeInsets.all(10), child: Text(_error!, style: const TextStyle(color: Colors.red)))),
          if (_message != null) Card(color: Colors.green.shade50, child: Padding(padding: const EdgeInsets.all(10), child: Text(_message!))),
          if (!_isPreparation) ...[
            Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('مصدر إذن التسليم', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF3E007D))),
              RadioListTile<String>(value: 'preparation', groupValue: _sourceMode, title: const Text('إذن تجهيز أو أكثر'), onChanged: (v) => setState(() { _sourceMode = v!; _selectedInvoiceIds.clear(); _selectedPreparationIds.clear(); })),
              RadioListTile<String>(value: 'direct', groupValue: _sourceMode, title: const Text('تحميل بدون تجهيز'), subtitle: Text(_canDirectLoad ? 'متاح بصلاحيتك' : 'مقيد بصلاحية خاصة'), onChanged: _canDirectLoad ? (v) => setState(() { _sourceMode = v!; _selectedInvoiceIds.clear(); _selectedPreparationIds.clear(); }) : null),
              OutlinedButton.icon(onPressed: _loading ? null : (_sourceMode == 'preparation' ? _pickPreparations : _pickInvoices), icon: const Icon(Icons.file_open_outlined), label: Text(_sourceMode == 'preparation' ? 'جلب أذون التجهيز المرتبطة بالفواتير F1' : 'جلب فواتير البيع F1')),
            ]))),
          ],
          Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text(_isPreparation ? 'الفواتير المطلوب تجهيزها' : 'الفواتير المطلوب تسليمها', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17))),
              FilledButton.tonalIcon(onPressed: _loading ? null : (!_isPreparation && _sourceMode == 'preparation' ? _pickPreparations : _pickInvoices), icon: const Icon(Icons.search), label: const Text('جلب فواتير F1')),
            ]),
            const SizedBox(height: 8),
            if (_selectedInvoiceIds.isEmpty) const Padding(padding: EdgeInsets.all(18), child: Text('لم يتم اختيار فواتير. اضغط F1 لجلب الفواتير أو أذون التجهيز.', textAlign: TextAlign.center)),
            if (_selectedInvoiceIds.isNotEmpty) SingleChildScrollView(scrollDirection: Axis.horizontal, child: DataTable(
              columns: const [
                DataColumn(label: Text('مسلسل الفاتورة')),
                DataColumn(label: Text('اسم العميل')),
                DataColumn(label: Text('المنطقة')),
                DataColumn(label: Text('قيمة الفاتورة')),
                DataColumn(label: Text('الوزن كجم')),
                DataColumn(label: Text('الحمولة كجم')),
                DataColumn(label: Text('رقم الإذن (تلقائي)')),
              ],
              rows: _selectedInvoiceIds.map((id) {
                final invoice = _invoices.firstWhere((r) => _s(r['id']) == id);
                return DataRow(cells: [
                  DataCell(Text(_s(invoice['auto_number']).isEmpty ? _s(invoice['document_number']) : _s(invoice['auto_number']))),
                  DataCell(SizedBox(width: 180, child: Text(_customer(_s(invoice['customer_id'])), overflow: TextOverflow.ellipsis))),
                  DataCell(SizedBox(width: 150, child: Text(_area(_s(invoice['customer_id'])), overflow: TextOverflow.ellipsis))),
                  DataCell(Text('${_money(invoice['grand_total'])} ج.م')),
                  DataCell(SizedBox(width: 95, child: TextField(
      textAlignVertical: TextAlignVertical.center,controller: _controller(_weights, id, '0'), keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(isDense: true, border: OutlineInputBorder())))),
                  DataCell(SizedBox(width: 95, child: TextField(
      textAlignVertical: TextAlignVertical.center,controller: _controller(_loads, id, '0'), keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(isDense: true, border: OutlineInputBorder())))),
                  DataCell(SizedBox(width: 145, child: TextField(
      textAlignVertical: TextAlignVertical.center,controller: _controller(_manualNumbers, id), readOnly: true, decoration: const InputDecoration(isDense: true, hintText: 'يُنشأ تلقائيًا', border: OutlineInputBorder())))),
                ]);
              }).toList(),
            )),
            const SizedBox(height: 10),
            FilledButton.icon(onPressed: _saving || _loading ? null : _save, icon: const Icon(Icons.save_outlined), label: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ $_title')),
          ]))),
          const SizedBox(height: 8),
          const Text('الأذون المحفوظة', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
          ..._saved.map((row) => Card(child: ListTile(
            leading: Icon(_isPreparation ? Icons.inventory_2_outlined : Icons.local_shipping_outlined, color: const Color(0xFF3E007D)),
            title: Text('${_title} رقم ${_s(row['manual_number'])} • مسلسل فاتورة ${_invoiceSerial(_s(row['invoice_id']))}'),
            subtitle: Text('${_s(row['customer_name'])} • ${_s(row['area_name'])} • ${_money(row['invoice_amount'])} ج.م • وزن ${_money(row['weight_kg'])} كجم • حمولة ${_money(row['load_kg'])} كجم'),
          ))),
        ]),
      ),
    );
  }
}

extension _StringIfEmpty on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}
