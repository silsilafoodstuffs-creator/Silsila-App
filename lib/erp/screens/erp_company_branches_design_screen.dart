import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/erp_excel_export_service.dart';
import '../services/erp_geographic_data_repository.dart';
import '../widgets/erp_quick_task_button.dart';

const _purple = Color(0xFF3E007D);
const _orange = Color(0xFFFFA015);

class ErpCompanyBranchesDesignScreen extends StatefulWidget {
  const ErpCompanyBranchesDesignScreen({super.key, required this.companyId, this.embedded = false});
  final String? companyId;
  final bool embedded;
  @override
  State<ErpCompanyBranchesDesignScreen> createState() => _ErpCompanyBranchesDesignScreenState();
}

class _ErpCompanyBranchesDesignScreenState extends State<ErpCompanyBranchesDesignScreen> {
  SupabaseClient? _db;
  List<Map<String, dynamic>> _rows = [], _geo = [], _warehouses = [], _companies = [];
  String? _companyId, _editingId, _governorateId, _districtId, _areaId;
  String _companyName = 'سلسلة';
  final Map<String, TextEditingController> _fields = {};
  final Map<String, String> _initial = {};
  bool _loading = true, _saving = false, _dirty = false;
  String? _error, _message;
  int _page = 0;
  static const _pageSize = 100;
  String _s(dynamic v) => (v ?? '').toString();

  @override
  void initState() {
    super.initState();
    try { _db = Supabase.instance.client; } catch (_) {}
    _companyId = widget.companyId?.trim();
    _load();
  }

  @override
  void didUpdateWidget(covariant ErpCompanyBranchesDesignScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.companyId != widget.companyId && _editingId == null) {
      _companyId = widget.companyId?.trim();
      _load();
    }
  }

  @override
  void dispose() {
    _disposeEditor();
    super.dispose();
  }

  void _disposeEditor() {
    for (final c in _fields.values) { c.dispose(); }
    _fields.clear();
    _initial.clear();
  }

  Future<void> _load() async {
    final id = (_companyId ?? '').trim();
    if (_db == null || id.isEmpty) {
      if (mounted) setState(() { _loading = false; _error = _db == null ? 'سجّل الدخول إلى Supabase أولًا.' : 'لا توجد شركة نشطة مرتبطة بالمستخدم.'; });
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      final db = _db!;
      final companies = <Map<String, dynamic>>[];
      final userId = db.auth.currentUser?.id;
      if (userId != null) {
        try {
          final memberships = await db.from('erp_company_members').select('company_id').eq('user_id', userId).eq('is_active', true);
          final ids = (memberships as List).map((e) => _s((e as Map)['company_id'])).where((v) => v.isNotEmpty).toSet();
          for (final companyId in ids) {
            final c = await db.from('erp_companies').select('id,legal_name,trade_name').eq('id', companyId).maybeSingle();
            if (c != null) companies.add(Map<String, dynamic>.from(c));
          }
        } catch (_) {}
      }
      if (companies.isEmpty) {
        final c = await db.from('erp_companies').select('id,legal_name,trade_name').eq('id', id).maybeSingle();
        if (c != null) companies.add(Map<String, dynamic>.from(c));
      }
      final selected = companies.any((c) => _s(c['id']) == id) ? id : (companies.isNotEmpty ? _s(companies.first['id']) : id);
      Map<String, dynamic>? company;
      for (final c in companies) { if (_s(c['id']) == selected) company = c; }
      final branches = await db.from('erp_branches')
          .select('id,branch_code,branch_name,email,phone,phone2,landline1,landline2,location,address,governorate_id,district_id,area_id,latitude,longitude,is_main,is_active')
          .eq('company_id', selected).order('branch_code');
      List<Map<String, dynamic>> geo = [], warehouses = [];
      try { geo = await ErpGeographicDataRepository.fetchActive(db, selected); } catch (_) {}
      try {
        final data = await db.from('erp_warehouses').select('id,branch_id,warehouse_code,warehouse_name,is_active').eq('company_id', selected);
        warehouses = (data as List).map((e) => Map<String, dynamic>.from(e)).toList();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _companyId = selected;
        _companies = companies;
        _companyName = _s(company?['trade_name']).trim().isNotEmpty ? _s(company?['trade_name']) : (_s(company?['legal_name']).trim().isNotEmpty ? _s(company?['legal_name']) : 'سلسلة');
        _rows = (branches as List).map((e) => Map<String, dynamic>.from(e)).toList();
        _geo = geo;
        _warehouses = warehouses;
        _page = 0;
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() { _loading = false; _error = 'تعذر تحميل فروع الشركة: ' + e.toString(); });
    }
  }

  String _geoName(dynamic id) {
    for (final row in _geo) { if (_s(row['id']) == _s(id)) return _s(row['name_ar']); }
    return '';
  }

  int _warehouseCount(String id) => _warehouses.where((w) => _s(w['branch_id']) == id).length;

  void _openEditor(Map<String, dynamic> row) {
    _disposeEditor();
    _editingId = _s(row['id']);
    final values = <String, String>{
      'branch_code': _s(row['branch_code']), 'branch_name': _s(row['branch_name']),
      'phone': _s(row['phone']), 'phone2': _s(row['phone2']), 'landline1': _s(row['landline1']),
      'landline2': _s(row['landline2']), 'email': _s(row['email']), 'address': _s(row['address']),
      'location': _s(row['location']), 'latitude': _s(row['latitude']), 'longitude': _s(row['longitude']),
    };
    for (final entry in values.entries) {
      _initial[entry.key] = entry.value;
      _fields[entry.key] = TextEditingController(text: entry.value)..addListener(_dirtyCheck);
    }
    _governorateId = _s(row['governorate_id']).isEmpty ? null : _s(row['governorate_id']);
    _districtId = _s(row['district_id']).isEmpty ? null : _s(row['district_id']);
    _areaId = _s(row['area_id']).isEmpty ? null : _s(row['area_id']);
    setState(() { _dirty = false; _error = null; });
  }

  void _dirtyCheck() {
    final changed = _fields.entries.any((e) => e.value.text != (_initial[e.key] ?? ''));
    if (mounted && changed != _dirty) setState(() => _dirty = changed);
  }

  void _geoChanged(String level, String? value) {
    setState(() {
      if (level == 'governorate') { _governorateId = value; _districtId = null; _areaId = null; }
      if (level == 'district') { _districtId = value; _areaId = null; }
      if (level == 'area') _areaId = value;
      _dirty = true;
    });
  }

  Future<bool> _confirmDiscard() async {
    if (!_dirty) return true;
    final answer = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('تغييرات غير محفوظة'),
      content: const Text('بدأت تعديل بيانات الفرع ولم تحفظها. هل تريد إغلاق لوحة التعديل وفقد التغييرات؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('متابعة التعديل')),
        FilledButton(style: FilledButton.styleFrom(backgroundColor: Colors.red), onPressed: () => Navigator.pop(ctx, true), child: const Text('إغلاق دون حفظ')),
      ],
    ));
    return answer == true;
  }

  Future<void> _closeEditor() async {
    if (!await _confirmDiscard()) return;
    _disposeEditor();
    if (mounted) setState(() { _editingId = null; _dirty = false; });
  }

  String? _value(String key) {
    final v = _fields[key]!.text.trim();
    return v.isEmpty ? null : v;
  }

  Future<void> _saveEditor() async {
    if (_saving || _editingId == null) return;
    if (_fields['branch_name']!.text.trim().isEmpty) { setState(() => _error = 'اسم الفرع مطلوب.'); return; }
    final latText = _fields['latitude']!.text.trim(), lngText = _fields['longitude']!.text.trim();
    final lat = latText.isEmpty ? null : double.tryParse(latText);
    final lng = lngText.isEmpty ? null : double.tryParse(lngText);
    if ((latText.isNotEmpty && (lat == null || lat < -90 || lat > 90)) || (lngText.isNotEmpty && (lng == null || lng < -180 || lng > 180))) {
      setState(() => _error = 'إحداثيات الموقع غير صحيحة؛ خط العرض من -90 إلى 90 وخط الطول من -180 إلى 180.');
      return;
    }
    setState(() { _saving = true; _error = null; });
    try {
      await _db!.from('erp_branches').update({
        'branch_name': _value('branch_name'), 'phone': _value('phone'), 'phone2': _value('phone2'),
        'landline1': _value('landline1'), 'landline2': _value('landline2'), 'email': _value('email'),
        'address': _value('address'), 'location': _value('location'), 'latitude': lat, 'longitude': lng,
        'governorate_id': _governorateId, 'district_id': _districtId, 'area_id': _areaId,
      }).eq('id', _editingId!).eq('company_id', _companyId!);
      _disposeEditor();
      if (mounted) setState(() { _editingId = null; _dirty = false; _message = 'تم حفظ بيانات الفرع بنجاح.'; });
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر حفظ بيانات الفرع: ' + e.toString());
    } finally { if (mounted) setState(() => _saving = false); }
  }

  Future<void> _addBranch() async {
    final code = TextEditingController(), name = TextEditingController();
    try {
      final generated = await _db!.rpc('erp_preview_next_central_code', params: {'p_company_id': _companyId, 'p_entity_key': 'branch'});
      code.text = _s(generated).trim();
      if (code.text.isEmpty) throw StateError('تعذر توليد كود الفرع.');
      final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('إضافة فرع'),
        content: SizedBox(width: 380, child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: code, readOnly: true, decoration: const InputDecoration(labelText: 'كود الفرع (تلقائي)', border: OutlineInputBorder())),
          const SizedBox(height: 10),
          TextField(controller: name, autofocus: true, decoration: const InputDecoration(labelText: 'اسم الفرع *', border: OutlineInputBorder())),
        ])),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إضافة'))],
      ));
      if (ok != true) return;
      if (name.text.trim().isEmpty) throw ArgumentError('اسم الفرع مطلوب.');
      await _db!.from('erp_branches').insert({'company_id': _companyId, 'branch_code': code.text.trim(), 'branch_name': name.text.trim(), 'is_main': false, 'is_active': true});
      if (mounted) setState(() => _message = 'تمت إضافة الفرع.');
      await _load();
    } catch (e) { if (mounted) setState(() => _error = 'تعذر إضافة الفرع: ' + e.toString()); }
    finally { code.dispose(); name.dispose(); }
  }

  Future<void> _delete(Map<String, dynamic> row) async {
    if (row['is_main'] == true) { setState(() => _error = 'لا يمكن حذف الفرع الرئيسي.'); return; }
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('حذف الفرع'), content: Text('هل تريد حذف «' + _s(row['branch_name']) + '»؟ لن يسمح النظام بحذف فرع مرتبط بمخازن أو حركات.'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')), FilledButton(style: FilledButton.styleFrom(backgroundColor: Colors.red), onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف'))],
    ));
    if (yes != true) return;
    try {
      await _db!.from('erp_branches').delete().eq('id', row['id']).eq('company_id', _companyId!);
      await _load();
    } catch (e) { if (mounted) setState(() => _error = 'تعذر حذف الفرع لارتباطه ببيانات أخرى: ' + e.toString()); }
  }

  Future<void> _toggle(Map<String, dynamic> row) async {
    final next = row['is_active'] != true;
    if (!next && row['is_main'] == true) { setState(() => _error = 'لا يمكن إيقاف الفرع الرئيسي قبل تعيين بديل.'); return; }
    try { await _db!.from('erp_branches').update({'is_active': next}).eq('id', row['id']).eq('company_id', _companyId!); await _load(); }
    catch (e) { if (mounted) setState(() => _error = 'تعذر تغيير الحالة: ' + e.toString()); }
  }

  Future<void> _setMain(Map<String, dynamic> row) async {
    try {
      await _db!.from('erp_branches').update({'is_main': false}).eq('company_id', _companyId!);
      await _db!.from('erp_branches').update({'is_main': true}).eq('id', row['id']).eq('company_id', _companyId!);
      await _load();
    } catch (e) { if (mounted) setState(() => _error = 'تعذر تعيين الفرع الرئيسي: ' + e.toString()); }
  }

  Future<void> _openMap(Map<String, dynamic> row) async {
    final lat = _s(row['latitude']), lng = _s(row['longitude']);
    final query = lat.isNotEmpty && lng.isNotEmpty ? lat + ',' + lng : [_s(row['branch_name']), _s(row['address']), _geoName(row['governorate_id'])].where((v) => v.isNotEmpty).join('، ');
    final uri = Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': query});
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && mounted) setState(() => _error = 'تعذر فتح خرائط Google.');
  }

  Future<void> _exportExcel() async {
    try {
      final data = _rows.map((r) => <String, dynamic>{
        'كود الفرع': r['branch_code'], 'اسم الفرع': r['branch_name'], 'البريد الإلكتروني': r['email'],
        'الهاتف': r['phone'], 'هاتف إضافي': r['phone2'], 'العنوان': r['address'], 'الموقع': r['location'],
        'المحافظة': _geoName(r['governorate_id']), 'المركز': _geoName(r['district_id']), 'المنطقة': _geoName(r['area_id']),
        'فرع رئيسي': r['is_main'] == true ? 'نعم' : 'لا', 'نشط': r['is_active'] == true ? 'نعم' : 'لا',
        'خط العرض': r['latitude'], 'خط الطول': r['longitude'],
      }).toList();
      const cols = ['كود الفرع','اسم الفرع','البريد الإلكتروني','الهاتف','هاتف إضافي','العنوان','الموقع','المحافظة','المركز','المنطقة','فرع رئيسي','نشط','خط العرض','خط الطول'];
      await exportErpExcel(fileName: 'silsila_company_branches', sheets: {'فروع الشركة': data}, columns: {'فروع الشركة': {for (final c in cols) c: c}});
      if (mounted) setState(() => _message = 'تم تصدير ' + data.length.toString() + ' فرعًا.');
    } catch (e) { if (mounted) setState(() => _error = 'تعذر تصدير الفروع: ' + e.toString()); }
  }

  Widget _notice(String message, Color color) => Container(
    margin: const EdgeInsets.only(bottom: 7), padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(color: color.withValues(alpha: .08), borderRadius: BorderRadius.circular(8), border: Border.all(color: color.withValues(alpha: .25))),
    child: Text(message, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
  );

  Widget _quick(String label, IconData icon, Color color, VoidCallback? onTap) =>
      ErpQuickTaskButton(label: label, icon: icon, onPressed: onTap, fallbackColor: color);

  Widget _editorField(String key, String label, {TextInputType? keyboard, int lines = 1, bool readOnly = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: TextField(controller: _fields[key], keyboardType: keyboard, maxLines: lines, readOnly: readOnly, textAlignVertical: TextAlignVertical.center,
      decoration: InputDecoration(labelText: label, isDense: true, border: const OutlineInputBorder(), contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 12))),
  );

  Widget _geoField(String label, String? value, String level, {String? parent}) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: DropdownButtonFormField<String>(
      value: value, isExpanded: true, decoration: InputDecoration(labelText: label, isDense: true, border: const OutlineInputBorder()),
      items: _geo.where((g) => g['level'] == level && (parent == null || _s(g['parent_id']) == parent))
          .map((g) => DropdownMenuItem<String>(value: _s(g['id']), child: Text(_s(g['name_ar'])))).toList(),
      onChanged: _saving ? null : (v) => _geoChanged(level, v),
    ),
  );

  Widget _editor() => Align(
    alignment: Alignment.centerLeft,
    child: Material(
      color: Colors.white, elevation: 20,
      child: SizedBox(
        width: MediaQuery.sizeOf(context).width < 560 ? MediaQuery.sizeOf(context).width * .94 : 470,
        height: double.infinity,
        child: Column(children: [
          Container(color: _purple, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), child: Row(children: [
            const Icon(Icons.edit_note, color: _orange), const SizedBox(width: 8),
            const Expanded(child: Text('تعديل بيانات الفرع', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17))),
            IconButton(onPressed: _saving ? null : _closeEditor, icon: const Icon(Icons.close, color: Colors.white)),
          ])),
          Expanded(child: ListView(padding: const EdgeInsets.all(15), children: [
            _editorField('branch_code', 'كود الفرع', keyboard: TextInputType.text, readOnly: true),
            _editorField('branch_name', 'اسم الفرع *'),
            const Divider(),
            const Text('بيانات الاتصال', style: TextStyle(color: _purple, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            _editorField('phone', 'الموبايل', keyboard: TextInputType.phone),
            _editorField('phone2', 'موبايل إضافي', keyboard: TextInputType.phone),
            _editorField('landline1', 'تليفون أرضي'),
            _editorField('landline2', 'تليفون أرضي إضافي'),
            _editorField('email', 'البريد الإلكتروني', keyboard: TextInputType.emailAddress),
            const Divider(),
            const Text('الموقع الجغرافي', style: TextStyle(color: _purple, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            _geoField('المحافظة', _governorateId, 'governorate'),
            _geoField('الحي / المركز', _districtId, 'district', parent: _governorateId),
            _geoField('المنطقة / القرية', _areaId, 'area', parent: _districtId),
            _editorField('address', 'العنوان', lines: 2),
            _editorField('location', 'علامة مميزة / وصف الموقع'),
            Row(children: [
              Expanded(child: _editorField('latitude', 'خط العرض', keyboard: const TextInputType.numberWithOptions(decimal: true, signed: true))),
              const SizedBox(width: 7),
              Expanded(child: _editorField('longitude', 'خط الطول', keyboard: const TextInputType.numberWithOptions(decimal: true, signed: true))),
            ]),
            if (_error != null) _notice(_error!, Colors.red),
          ])),
          const Divider(height: 1),
          Padding(padding: const EdgeInsets.all(12), child: Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: _saving ? null : _closeEditor, icon: const Icon(Icons.close), label: const Text('إلغاء'))),
            const SizedBox(width: 9),
            Expanded(child: FilledButton.icon(onPressed: _saving ? null : _saveEditor, icon: _saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.save), label: const Text('حفظ'), style: FilledButton.styleFrom(backgroundColor: _purple))),
          ])),
        ]),
      ),
    ),
  );

  Widget _grid() {
    final pages = (_rows.length / _pageSize).ceil().clamp(1, 999999);
    final start = _page * _pageSize;
    final visible = _rows.skip(start).take(_pageSize).toList();
    return Column(children: [
      Expanded(child: LayoutBuilder(builder: (context, box) => SingleChildScrollView(
        child: ConstrainedBox(constraints: BoxConstraints(minWidth: box.maxWidth), child: DataTable(
          headingRowColor: WidgetStateProperty.all(_purple),
          headingTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
          dataRowMinHeight: 43, dataRowMaxHeight: 52, columnSpacing: 20,
          columns: const [
            DataColumn(label: Text('م')), DataColumn(label: Text('كود الفرع')), DataColumn(label: Text('اسم الفرع')),
            DataColumn(label: Text('الموبايل')), DataColumn(label: Text('البريد الإلكتروني')), DataColumn(label: Text('المحافظة')),
            DataColumn(label: Text('المخازن')), DataColumn(label: Text('النوع')), DataColumn(label: Text('الحالة')), DataColumn(label: Text('إجراءات')),
          ],
          rows: [for (var i = 0; i < visible.length; i++) DataRow(
            color: WidgetStateProperty.all(i.isEven ? Colors.white : const Color(0xFFFAF8FC)),
            onSelectChanged: (_) => _openEditor(visible[i]),
            cells: [
              DataCell(Text((start + i + 1).toString())),
              DataCell(Text(_s(visible[i]['branch_code']))),
              DataCell(Text(_s(visible[i]['branch_name']), style: const TextStyle(color: _purple, fontWeight: FontWeight.w800))),
              DataCell(Text(_s(visible[i]['phone']).isEmpty ? '—' : _s(visible[i]['phone']))),
              DataCell(Text(_s(visible[i]['email']).isEmpty ? '—' : _s(visible[i]['email']))),
              DataCell(Text(_geoName(visible[i]['governorate_id']).isEmpty ? '—' : _geoName(visible[i]['governorate_id']))),
              DataCell(Text(_warehouseCount(_s(visible[i]['id'])).toString())),
              DataCell(Text(visible[i]['is_main'] == true ? 'رئيسي' : 'فرعي')),
              DataCell(Text(visible[i]['is_active'] == true ? 'نشط' : 'موقوف', style: TextStyle(color: visible[i]['is_active'] == true ? Colors.green : Colors.red))),
              DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(tooltip: 'تعديل', onPressed: () => _openEditor(visible[i]), icon: const Icon(Icons.edit_outlined, color: _purple, size: 19)),
                IconButton(tooltip: 'الموقع', onPressed: () => _openMap(visible[i]), icon: const Icon(Icons.map_outlined, size: 19)),
                IconButton(tooltip: 'تعيين رئيسي', onPressed: visible[i]['is_main'] == true ? null : () => _setMain(visible[i]), icon: const Icon(Icons.star_outline, size: 19)),
                IconButton(tooltip: 'تفعيل / إيقاف', onPressed: () => _toggle(visible[i]), icon: const Icon(Icons.power_settings_new, size: 19)),
                IconButton(tooltip: 'حذف', onPressed: () => _delete(visible[i]), icon: const Icon(Icons.delete_outline, color: Colors.red, size: 19)),
              ])),
            ],
          )],
        )),
      ))),
      Container(color: const Color(0xFFF5EFFB), padding: const EdgeInsets.symmetric(vertical: 6), child: Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
        IconButton(tooltip: 'السابق', onPressed: _page > 0 ? () => setState(() => _page--) : null, icon: const Icon(Icons.chevron_left)),
        Text('صفحة ' + (_page + 1).toString() + ' من ' + pages.toString() + '  •  ' + _rows.length.toString() + ' فرع', style: const TextStyle(color: _purple, fontWeight: FontWeight.w800)),
        IconButton(tooltip: 'التالي', onPressed: _page + 1 < pages ? () => setState(() => _page++) : null, icon: const Icon(Icons.chevron_right)),
      ])),
    ]);
  }

  @override
  Widget build(BuildContext context) => Directionality(textDirection: TextDirection.rtl, child: Stack(children: [
    Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Card(color: _purple, margin: const EdgeInsets.only(bottom: 8), child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 10, runSpacing: 8, children: [
          const Icon(Icons.account_tree_outlined, color: _orange, size: 24),
          const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('فروع الشركة', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18)), Text('إدارة بيانات الفروع الفعلية ومواقعها ووسائل الاتصال والمخازن التابعة', style: TextStyle(color: Colors.white70, fontSize: 11))]),
          SizedBox(width: 230, child: DropdownButtonFormField<String>(
            value: _companies.any((c) => _s(c['id']) == _companyId) ? _companyId : null,
            isExpanded: true, dropdownColor: Colors.white,
            decoration: InputDecoration(labelText: 'الشركة', labelStyle: const TextStyle(color: Colors.white70), filled: true, fillColor: Colors.white.withValues(alpha: .12), contentPadding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7), border: const OutlineInputBorder()),
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
            items: _companies.map((c) => DropdownMenuItem<String>(value: _s(c['id']), child: Text(_s(c['trade_name']).isNotEmpty ? _s(c['trade_name']) : (_s(c['legal_name']).isNotEmpty ? _s(c['legal_name']) : 'سلسلة')))).toList(),
            onChanged: _companies.length < 2 ? null : (id) async {
              if (id == null || id == _companyId) return;
              if (_editingId != null && !await _confirmDiscard()) return;
              _disposeEditor();
              setState(() { _editingId = null; _companyId = id; _dirty = false; });
              await _load();
            },
          )),
          FilledButton.icon(onPressed: _loading || _saving ? null : _addBranch, icon: const Icon(Icons.add, size: 18), label: const Text('إضافة فرع'), style: FilledButton.styleFrom(backgroundColor: _orange, foregroundColor: Colors.black87)),
        ]),
      )),
      SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
        _quick('تحديث', Icons.refresh, Colors.blue, _loading ? null : _load),
        _quick('إضافة', Icons.add_circle_outline, Colors.green, _loading ? null : _addBranch),
        _quick('Excel', Icons.file_download_outlined, Colors.green, _loading ? null : _exportExcel),
      ])),
      if (_error != null && _editingId == null) _notice(_error!, Colors.red),
      if (_message != null) _notice(_message!, Colors.green),
      Expanded(child: _loading ? const Center(child: CircularProgressIndicator()) : _rows.isEmpty ? const Center(child: Text('لا توجد فروع مسجلة للشركة المحددة.')) : _grid()),
    ]),
    if (_editingId != null) ...[
      Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _closeEditor, child: ColoredBox(color: Colors.black.withValues(alpha: .30)))),
      Positioned.fill(child: _editor()),
    ],
  ]));
}
