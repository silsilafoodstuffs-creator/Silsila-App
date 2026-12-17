import 'package:flutter/material.dart';
import '../widgets/erp_status_badge.dart';
import '../services/erp_excel_export_service.dart';
import '../widgets/erp_quick_task_button.dart';
import '../widgets/erp_keyboard_navigation.dart';
import '../services/erp_cash_vouchers_repository.dart';

class ErpCashVouchersScreen extends StatefulWidget {
  const ErpCashVouchersScreen({super.key, this.initialCompanyId, this.initialType = 'receipt'});
  final String? initialCompanyId;
  final String initialType;
  @override
  State<ErpCashVouchersScreen> createState() => _ErpCashVouchersScreenState();
}

class _ErpCashVouchersScreenState extends State<ErpCashVouchersScreen> {
  final _repo = ErpCashVouchersRepository();
  final _company = TextEditingController();
  final _number = TextEditingController();
  final _numberFocus = FocusNode();
  final _amount = TextEditingController();
  final _description = TextEditingController();
  List<Map<String, dynamic>> _cashboxes = [];
  List<Map<String, dynamic>> _accounts = [];
  List<Map<String, dynamic>> _parties = [];
  List<Map<String, dynamic>> _vouchers = [];
  String _type = 'receipt';
  String? _sourceId;
  String? _destinationId;
  String? _accountId;
  String? _partyId;
  bool _loading = false;
  bool _saving = false;
  String? _error;
  String? _message;

  @override
  void initState() {
    super.initState();
    _company.text = widget.initialCompanyId ?? '';
    _type = widget.initialType;
    if (_company.text.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
  }
  @override
  void dispose() {
    _company.dispose(); _numberFocus.dispose(); _number.dispose(); _amount.dispose(); _description.dispose(); super.dispose();
  }
  String _s(dynamic v) => (v ?? '').toString();
  double _n(dynamic v) => v is num ? v.toDouble() : double.tryParse(_s(v)) ?? 0;
  String _money(dynamic v) => _n(v).toStringAsFixed(2);
  String _typeLabel(String v) => v == 'receipt' ? 'قبض' : v == 'payment' ? 'صرف' : 'تحويل';

  Future<void> _exportExcel() async { try { await exportErpRawRowsExcel(fileName: 'silsila_cash_vouchers', sheets: {'السندات': _vouchers}); if (mounted) setState(() => _message = 'تم تصدير ${_vouchers.length} سندًا من سجل السندات الفعلي.'); } catch (e) { if (mounted) setState(() => _error = 'تعذر تصدير السندات: $e'); } }

  Future<void> _load() async {
    if (_company.text.trim().isEmpty) { setState(() => _error = 'أدخل معرّف الشركة أولًا.'); return; }
    setState(() { _loading = true; _error = null; _message = null; });
    try {
      final results = await Future.wait([
        _repo.fetchCashboxes(_company.text),
        _repo.fetchAccounts(_company.text),
        _repo.fetchParties(_company.text),
        _repo.fetchVouchers(_company.text),
      ]);
      if (!mounted) return;
      setState(() {
        _cashboxes = results[0]; _accounts = results[1]; _parties = results[2]; _vouchers = results[3];
        if (!_cashboxes.any((r) => _s(r['id']) == _sourceId)) _sourceId = _cashboxes.isEmpty ? null : _s(_cashboxes.first['id']);
        if (!_cashboxes.any((r) => _s(r['id']) == _destinationId)) _destinationId = _cashboxes.length > 1 ? _s(_cashboxes[1]['id']) : null;
        if (!_accounts.any((r) => _s(r['id']) == _accountId)) _accountId = _accounts.isEmpty ? null : _s(_accounts.first['id']);
        if (!_parties.any((r) => _s(r['id']) == _partyId)) _partyId = _parties.isEmpty ? null : _s(_parties.first['id']);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _loading = false; _error = 'تعذر تحميل سندات الخزائن: $e'; });
    }
  }

  void _newVoucher() {
    if (_saving || _loading) return;
    final hasUnsavedInput = [_number.text, _amount.text, _description.text]
        .any((value) => value.trim().isNotEmpty);
    if (hasUnsavedInput) {
      setState(() {
        _error = 'احفظ مسودة السند الحالية باستخدام F8 قبل بدء سند جديد؛ لم يتم مسح أي بيانات.';
        _message = null;
      });
      return;
    }
    setState(() {
      _error = null;
      _message = 'نموذج سند جديد جاهز. أدخل البيانات ثم اضغط F8 للحفظ.';
    });
    _numberFocus.requestFocus();
  }

  Future<void> _createDraft() async {
    final amount = double.tryParse(_amount.text.trim());
    if (_sourceId == null || amount == null || amount <= 0 || _description.text.trim().isEmpty) {
      setState(() => _error = 'أكمل الخزينة والقيمة والبيان.');
      return;
    }
    if (_type == 'transfer' && (_destinationId == null || _destinationId == _sourceId)) {
      setState(() => _error = 'اختر خزينة استلام مختلفة عن خزينة المصدر.');
      return;
    }
    if (_type != 'transfer' && _accountId == null) {
      setState(() => _error = 'اختر الحساب المقابل.');
      return;
    }
    setState(() { _saving = true; _error = null; _message = null; });
    try {
      await _repo.createDraft(
        companyId: _company.text, voucherNumber: _number.text, voucherType: _type,
        sourceCashboxId: _sourceId!, destinationCashboxId: _destinationId,
        counterAccountId: _accountId, partyId: _partyId, amount: amount,
        description: _description.text,
      );
      if (!mounted) return;
      _number.clear(); _amount.clear(); _description.clear();
      setState(() { _saving = false; _message = 'تم حفظ مسودة السند.'; });
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() { _saving = false; _error = 'تعذر حفظ المسودة: $e'; });
    }
  }

  Future<void> _post(Map<String, dynamic> voucher) async {
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('ترحيل سند الخزينة'),
      content: Text('سيُنشأ قيد يومية متوازن مرتبط بالسند رقم ${_s(voucher['voucher_number'])}.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ترحيل')),
      ],
    ));
    if (yes != true || !mounted) return;
    setState(() { _saving = true; _error = null; _message = null; });
    try {
      await _repo.postVoucher(_s(voucher['id']));
      if (!mounted) return;
      setState(() { _saving = false; _message = 'تم ترحيل السند والقيد المحاسبي معًا.'; });
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() { _saving = false; _error = 'تعذر ترحيل السند: $e'; });
    }
  }

  String _cashboxName(String? id) {
    final r = _cashboxes.where((x) => _s(x['id']) == id);
    return r.isEmpty ? 'غير محدد' : '${_s(r.first['cashbox_code'])} — ${_s(r.first['cashbox_name'])}';
  }
  String _accountName(String? id) {
    final r = _accounts.where((x) => _s(x['id']) == id);
    return r.isEmpty ? 'غير محدد' : '${_s(r.first['account_code'])} — ${_s(r.first['account_name'])}';
  }

  Widget _quickTask(String label, IconData icon, Color color, VoidCallback? action) =>
      ErpQuickTaskButton(label: label, icon: icon, onPressed: action, fallbackColor: color);

  Future<void> _previewVouchers() async {
    await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('معاينة سندات الخزائن والبنوك'),
      content: SizedBox(width: 760, child: _vouchers.isEmpty ? const Text('لا توجد سندات محمّلة.')
        : SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: _vouchers.take(100).map((v) => ListTile(
          dense: true, leading: const Icon(Icons.receipt_long_outlined, color: Color(0xFF3E007D)),
          title: Text('سند ${_s(v['voucher_number'])} • ${_typeLabel(_s(v['voucher_type']))} • ${_money(v['amount'])} ج.م'),
          subtitle: Text('${_s(v['description'])} • ${_s(v['status'])}'),
        )).toList()))),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق'))],
    ));
  }

  @override
  Widget build(BuildContext context) => ErpKeyboardActionRegistrar(add: _newVoucher, save: _createDraft, child: Directionality(textDirection: TextDirection.rtl, child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Card(color: const Color(0xFF3E007D), child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('سندات الخزائن والبنوك', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900)),
          const Text('مسودات القبض والصرف والتحويل وترحيلها محاسبيًا.', style: TextStyle(color: Colors.white70, height: 1.5)),
          const SizedBox(height: 8),
          SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
            _quickTask('تحديث', Icons.refresh, Colors.blue, _loading ? null : _load),
            _quickTask('إضافة', Icons.add_circle_outline, const Color(0xFF168447), _saving || _loading ? null : _newVoucher),
            _quickTask('حفظ', Icons.save_outlined, const Color(0xFF168447), _saving || _loading ? null : _createDraft),
            _quickTask('معاينة', Icons.visibility_outlined, const Color(0xFF6841A5), _previewVouchers),
            _quickTask('طباعة', Icons.print_outlined, const Color(0xFF4056A1), _previewVouchers),
            _quickTask('استيراد Excel', Icons.file_upload_outlined, const Color(0xFF137C8B), () => setState(() => _message = 'استيراد سندات Excel غير مفعّل؛ أنشئ المسودة من النموذج لضمان التحقق المحاسبي.')),
            _quickTask('تصدير Excel', Icons.file_download_outlined, const Color(0xFF16834A), _loading || _saving ? null : _exportExcel),
            _quickTask('طباعة PDF', Icons.picture_as_pdf_outlined, const Color(0xFFB3261E), _previewVouchers),
          ])),
        ]),
      )),
      const SizedBox(height: 10),
      TextField(
      textAlignVertical: TextAlignVertical.center,controller: _company, decoration: const InputDecoration(labelText: 'معرّف الشركة (UUID)', border: OutlineInputBorder())),
      const SizedBox(height: 8),
      if (_loading || _saving) const LinearProgressIndicator(),
      if (_error != null) _notice(_error!, Colors.red),
      if (_message != null) _notice(_message!, Colors.green),
      const SizedBox(height: 12),
      Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('إنشاء مسودة سند', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(itemHeight: 48, 
            value: _type,
            decoration: const InputDecoration(labelText: 'نوع السند', border: OutlineInputBorder()),
            items: const [
              DropdownMenuItem(value: 'receipt', child: Text('سند قبض')),
              DropdownMenuItem(value: 'payment', child: Text('سند صرف')),
              DropdownMenuItem(value: 'transfer', child: Text('تحويل بين الخزائن')),
            ],
            onChanged: (v) => setState(() => _type = v ?? _type),
          ),
          const SizedBox(height: 8),
          TextField(
      textAlignVertical: TextAlignVertical.center,controller: _number, readOnly: true, decoration: const InputDecoration(labelText: 'رقم السند (تلقائي)', helperText: 'يُنشأ عند الحفظ وفق سياسات التكويد', border: OutlineInputBorder(), prefixIcon: Icon(Icons.auto_awesome))),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(itemHeight: 48, 
            value: _sourceId, isExpanded: true,
            decoration: const InputDecoration(labelText: 'خزينة المصدر', border: OutlineInputBorder()),
            items: _cashboxes.map((r) => DropdownMenuItem(value: _s(r['id']), child: Text(_cashboxName(_s(r['id'])), overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) => setState(() => _sourceId = v),
          ),
          if (_type == 'transfer') ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(itemHeight: 48, 
              value: _destinationId, isExpanded: true,
              decoration: const InputDecoration(labelText: 'خزينة الاستلام', border: OutlineInputBorder()),
              items: _cashboxes.where((r) => _s(r['id']) != _sourceId).map((r) => DropdownMenuItem(value: _s(r['id']), child: Text(_cashboxName(_s(r['id'])), overflow: TextOverflow.ellipsis))).toList(),
              onChanged: (v) => setState(() => _destinationId = v),
            ),
          ],
          if (_type != 'transfer') ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(itemHeight: 48, 
              value: _accountId, isExpanded: true,
              decoration: const InputDecoration(labelText: 'الحساب المقابل', border: OutlineInputBorder()),
              items: _accounts.map((r) => DropdownMenuItem(value: _s(r['id']), child: Text(_accountName(_s(r['id'])), overflow: TextOverflow.ellipsis))).toList(),
              onChanged: (v) => setState(() => _accountId = v),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(itemHeight: 48, 
              value: _partyId, isExpanded: true,
              decoration: const InputDecoration(labelText: 'الطرف (اختياري)', border: OutlineInputBorder()),
              items: [const DropdownMenuItem<String>(value: null, child: Text('بدون طرف')), ..._parties.map((r) => DropdownMenuItem<String>(value: _s(r['id']), child: Text('${_s(r['party_code'])} — ${_s(r['party_name'])}', overflow: TextOverflow.ellipsis)))],
              onChanged: (v) => setState(() => _partyId = v),
            ),
          ],
          const SizedBox(height: 8),
          TextField(
      textAlignVertical: TextAlignVertical.center,controller: _amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'القيمة بالجنيه *', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(
      textAlignVertical: TextAlignVertical.center,controller: _description, maxLines: 2, decoration: const InputDecoration(labelText: 'البيان *', border: OutlineInputBorder())),
          const SizedBox(height: 10),
          FilledButton.icon(onPressed: _saving ? null : _createDraft, icon: const Icon(Icons.save), label: const Text('حفظ المسودة')),
        ],
      ))),
      const SizedBox(height: 12),
      Text('السندات • ${_vouchers.length}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
      if (_vouchers.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('لا توجد سندات محملة.')),
      ..._vouchers.map((v) {
        final status = _s(v['status']);
        return Card(child: ListTile(
          leading: Icon(_s(v['voucher_type']) == 'receipt' ? Icons.call_received : _s(v['voucher_type']) == 'payment' ? Icons.call_made : Icons.swap_horiz, color: const Color(0xFF3E007D)),
          title: Text('${_typeLabel(_s(v['voucher_type']))} رقم ${_s(v['voucher_number'])}'),
          subtitle: Text('${_money(v['amount'])} ج.م • ${_s(v['voucher_date'])}\n${_s(v['description'])}\n${_cashboxName(_s(v['source_cashbox_id']))}'),
          isThreeLine: true,
          trailing: status == 'draft' ? FilledButton(onPressed: _saving ? null : () => _post(v), child: const Text('ترحيل')) : ErpStatusBadge(value: status),
        ));
      }),
    ],
  )));

  Widget _notice(String text, Color color) => Container(
    margin: const EdgeInsets.only(top: 8), padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(color: color.withValues(alpha: .09), borderRadius: BorderRadius.circular(10)),
    child: Text(text, style: TextStyle(color: color)),
  );
}
