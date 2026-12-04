import 'package:excel/excel.dart' as excel;
import '../services/erp_print_support.dart';
import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../widgets/erp_quick_task_button.dart';
import '../widgets/erp_standard_data_table.dart';

class ErpItemUnitsScreen extends StatefulWidget {
  const ErpItemUnitsScreen({super.key, this.companyId});
  final String? companyId;
  @override
  State<ErpItemUnitsScreen> createState() => _ErpItemUnitsScreenState();
}

class _ErpItemUnitsScreenState extends State<ErpItemUnitsScreen> {
  SupabaseClient? _db;
  String? _company, _message, _selectedId;
  String _activityCode = '';
  List<Map<String, dynamic>> _activities = [];
  List<Map<String, dynamic>> _rows = [];
  bool _loading = false, _saving = false, _editMode = false;
  static const _purple = Color(0xFF3E007D);
  static const _orange = Color(0xFFFFA015);

  String _s(dynamic v) => (v ?? '').toString();
  String _cleanUnitName(dynamic value) => _s(value).replaceFirst(RegExp(r'[\\s\\-–—#]*[0-9٠-٩۰-۹]+\\s*

  String _activityName(String code) {
    for (final activity in _activities) {
      if (_s(activity['code']) == code) return _s(activity['name']);
    }
    return code;
  }

  @override
  void initState() {
    super.initState();
    try { _db = Supabase.instance.client; } catch (_) {}
    _load();
  }

  Future<String> _nextUnitCode(String activityCode) async {
    final db = _db;
    final company = _company;
    if (db == null || company == null || activityCode.isEmpty) return '';
    try {
      final result = await db.from('erp_item_unit_catalog').select('unit_code')
          .eq('company_id', company).eq('activity_code', activityCode);
      var maxSerial = 0;
      void inspect(dynamic value) {
        final code = _s(value);
        if (!code.startsWith(activityCode)) return;
        final suffix = code.substring(activityCode.length);
        final serial = int.tryParse(suffix);
        if (serial != null && suffix.length == 4 && serial > maxSerial) {
          maxSerial = serial;
        }
      }
      for (final value in result as List) {
        inspect(value['unit_code']);
      }
      for (final row in _rows) {
        if (_s(row['activity_code']) == activityCode) inspect(row['unit_code']);
      }
      if (maxSerial >= 9999) throw StateError('انتهى تسلسل أكواد وحدات هذا النشاط.');
      return activityCode + (maxSerial + 1).toString().padLeft(4, '0');
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذر معاينة كود الوحدة: ' + e.toString());
      return '';
    }
  }

  Future<void> _load() async {
    final db = _db;
    if (db == null) { if (mounted) setState(() { _loading = false; _message = 'اتصال قاعدة البيانات غير متاح.'; }); return; }
    if (mounted) setState(() { _loading = true; _message = null; });
    try {
      var company = (widget.companyId ?? '').trim();
      final uid = db.auth.currentUser?.id;
      if (uid != null) {
        final memberships = await db.from('erp_company_members').select('company_id')
          .eq('user_id', uid).eq('is_active', true).order('created_at');
        final ids = (memberships as List).map((e) => _s(e['company_id'])).toList();
        if (company.isEmpty || !ids.contains(company)) company = ids.isEmpty ? '' : ids.first;
      }
      if (company.isEmpty) throw StateError('لا توجد شركة نشطة مرتبطة بالمستخدم.');
      final results = await Future.wait([
        db.from('activity_types').select('code,name').eq('is_active', true).order('sort_order'),
        db.from('erp_item_unit_catalog')
          .select('id,company_id,activity_code,unit_code,unit_name_ar,is_active')
          .eq('company_id', company).order('activity_code').order('unit_code'),
      ]);
      if (!mounted) return;
      final activityRows = (results[0] as List).map((e) => Map<String, dynamic>.from(e)).toList();
      setState(() {
        _company = company;
        _activities = activityRows;
        if (_activityCode.isNotEmpty && !_activities.any((a) => _s(a['code']) == _activityCode)) {
          _activityCode = '';
        }
        _rows = (results[1] as List).map((e) {
          final row = Map<String, dynamic>.from(e);
          row['unit_name_ar'] = _cleanUnitName(row['unit_name_ar']);
          row['_filter_activity_code'] = _s(row['activity_code']);
          return row;
        }).toList();
        _selectedId = null;
        _editMode = false;
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() { _loading = false; _message = 'تعذر تحميل وحدات الأصناف: $e'; });
    }
  }

  Future<void> _add() async {
    final activityCode = _activityCode.isNotEmpty ? _activityCode : (_activities.isEmpty ? '' : _s(_activities.first['code']));
    if (activityCode.isEmpty) { setState(() => _message = 'لا توجد أنشطة نشطة لإضافة وحدة.'); return; }
    final previewCode = await _nextUnitCode(activityCode);
    if (!mounted) return;
    if (previewCode.isEmpty) {
      setState(() => _message = 'تعذر توليد كود الوحدة؛ لم تتم إضافة صف غير صالح.');
      return;
    }
    setState(() {
      _editMode = true;
      final row = <String, dynamic>{
        'id': null, 'company_id': _company, 'activity_code': activityCode,
        '_filter_activity_code': _activityCode.isEmpty ? activityCode : _activityCode,
        'unit_code': previewCode, 'unit_name_ar': '',
        'is_active': true, '_draft': true,
      };
      _rows.add(row);
      _selectedId = _s(row['unit_code']);
      _message = 'معاينة الكود القادم: $previewCode. يُعتمد الكود النهائي عند الحفظ من قاعدة البيانات.';
    });
  }

  Future<void> _changeRowActivity(Map<String, dynamic> row, String? activityCode) async {
    if (activityCode == null || activityCode.isEmpty ||
        activityCode == _s(row['activity_code'])) return;
    final nextCode = await _nextUnitCode(activityCode);
    if (!mounted || nextCode.isEmpty) return;
    setState(() {
      row['activity_code'] = activityCode;
      row['unit_code'] = nextCode;
      _message = 'تم تغيير النشاط المرتبط وتوليد كود مشتق منه. احفظ لاعتماد التغيير.';
    });
  }

  Future<void> _save() async {
    final db = _db; final company = _company;
    if (db == null || company == null) return;
    final current = _activityRows;
    for (final row in current) {
      if (_s(row['unit_name_ar']).trim().isEmpty) {
        setState(() => _message = 'الاسم العربي مطلوب لكل وحدة قبل الحفظ.');
        return;
      }
    }
    setState(() { _saving = true; _message = null; });
    try {
      for (final row in current) {
        final payload = <String, dynamic>{
          'company_id': company, 'activity_code': _s(row['activity_code']),
          'unit_code': _s(row['unit_code']),
          'unit_name_ar': _cleanUnitName(row['unit_name_ar']),
          'is_active': row['is_active'] == true,
        };
        if (_s(row['id']).isNotEmpty) {
          await db.from('erp_item_unit_catalog').update(payload).eq('id', row['id']).eq('company_id', company);
        } else {
          await db.from('erp_item_unit_catalog').insert(payload);
        }
      }
      await _load();
      if (mounted) setState(() => _message = 'تم حفظ وحدات النشاط في قاعدة البيانات بنجاح.');
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذر الحفظ: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _removeSelected() async {
    final selected = _activityRows.where((r) =>
      _s(r['id']) == (_selectedId ?? '') || _s(r['unit_code']) == (_selectedId ?? '')).toList();
    if (selected.isEmpty) { setState(() => _message = 'حدد الوحدة المراد حذفها أولاً من الجدول.'); return; }
    final row = selected.first;
    final yes = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('تأكيد حذف الوحدة'),
      content: Text('هل تريد حذف الوحدة «${_s(row['unit_name_ar'])}» — ${_s(row['unit_code'])}؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('لا')),
        FilledButton(style: FilledButton.styleFrom(backgroundColor: Colors.red),
          onPressed: () => Navigator.pop(context, true), child: const Text('نعم، احذف')),
      ],
    ));
    if (yes != true) return;
    try {
      if (_s(row['id']).isNotEmpty) {
        await _db!.from('erp_item_unit_catalog').delete().eq('id', row['id']).eq('company_id', _company!);
      }
      if (mounted) setState(() {
        _rows.remove(row); _selectedId = null;
        _message = 'تم حذف الوحدة.';
      });
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذر حذف الوحدة: $e');
    }
  }

  void _preview() {
    final rows = _activityRows;
    showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('معاينة وحدات الأنشطة'),
      content: SizedBox(width: 760, child: SingleChildScrollView(child: ErpStandardDataTable(
        columns: const [DataColumn(label: Text('النشاط المرتبط')), DataColumn(label: Text('الكود')), DataColumn(label: Text('الوحدة')), DataColumn(label: Text('الحالة'))],
        rows: rows.map((r) => DataRow(cells: [
          DataCell(Text(_activityName(_s(r['activity_code'])))),
          DataCell(Text(_s(r['unit_code']))), DataCell(Text(_cleanUnitName(r['unit_name_ar']))),
          DataCell(Text(r['is_active'] == true ? 'نشط' : 'غير نشط')),
        ])).toList(),
      ))),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق'))],
    ));
  }

  Future<void> _exportExcel() async {
    try {
      final book = excel.Excel.createExcel();
      final sheet = book['وحدات الأصناف'];
      sheet.appendRow([excel.TextCellValue('م'), excel.TextCellValue('النشاط المرتبط'), excel.TextCellValue('كود الوحدة'), excel.TextCellValue('اسم الوحدة عربي'), excel.TextCellValue('الحالة')]);
      final rows = _activityRows;
      for (var i = 0; i < rows.length; i++) {
        final r = rows[i];
        sheet.appendRow([
          excel.IntCellValue(i + 1), excel.TextCellValue(_activityName(_s(r['activity_code']))),
          excel.TextCellValue(_s(r['unit_code'])),
          excel.TextCellValue(_cleanUnitName(r['unit_name_ar'])),
          excel.TextCellValue(r['is_active'] == true ? 'نشط' : 'غير نشط'),
        ]);
      }
      final bytes = book.encode();
      if (bytes == null || bytes.isEmpty) throw StateError('تعذر إنشاء ملف Excel.');
      await FileSaver.instance.saveFile(
        name: 'silsila_item_units_${DateTime.now().millisecondsSinceEpoch}',
        bytes: Uint8List.fromList(bytes), fileExtension: 'xlsx', mimeType: MimeType.microsoftExcel,
      );
      if (mounted) setState(() => _message = 'تم تصدير وحدات النشاط إلى Excel.');
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذر تصدير Excel: $e');
    }
  }

  Future<Uint8List> _pdfBytes() async {
    final font = pw.Font.ttf(await rootBundle.load('assets/fonts/Tajawal.ttf'));
    final doc = pw.Document();
    final rows = _activityRows;
    doc.addPage(pw.MultiPage(header: ErpPrintSupport.header, footer: ErpPrintSupport.footer, textDirection: pw.TextDirection.rtl, 
      theme: pw.ThemeData.withFont(base: font, bold: font),
      pageFormat: PdfPageFormat.a4.landscape,
      build: (_) => [
        ErpPrintSupport.text('وحدات الأصناف', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 10),
        pw.TableHelper.fromTextArray(
          headers: const ['م', 'النشاط المرتبط', 'كود الوحدة', 'اسم الوحدة', 'الحالة'],
          data: ErpPrintSupport.normalizeTable(rows.asMap().entries.map((e) => [
            e.key + 1, _activityName(_s(e.value['activity_code'])),
            _s(e.value['unit_code']), _cleanUnitName(e.value['unit_name_ar']),
            e.value['is_active'] == true ? 'نشط' : 'غير نشط',
          ]).toList()),
        ),
      ],
    ));
    return doc.save();
  }

  Future<void> _printPdf() async {
    try {
      await Printing.layoutPdf(onLayout: (_) => _pdfBytes());
      if (mounted) setState(() => _message = 'تم فتح معاينة الطباعة.');
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذرت الطباعة: $e');
    }
  }

  Future<void> _sharePdf() async {
    try {
      await Printing.sharePdf(bytes: await _pdfBytes(), filename: 'silsila_item_units.pdf');
      if (mounted) setState(() => _message = 'تم تجهيز ملف PDF.');
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذر إنشاء PDF: $e');
    }
  }

  Widget _task(String label, IconData icon, Color color, VoidCallback? action) =>
    ErpQuickTaskButton(label: label, icon: icon, onPressed: action, fallbackColor: color, compact: true);

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Card(color: _purple, child: Padding(padding: const EdgeInsets.all(12), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('وحدات الأصناف', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Align(alignment: AlignmentDirectional.centerStart, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 320), child: SizedBox(height: 40, child: DropdownButtonFormField<String>(
            itemHeight: 40, isExpanded: true, value: _activityCode,
            decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 7), labelText: 'تصفية حسب النشاط', filled: true, fillColor: Colors.white),
            items: [
              const DropdownMenuItem(value: '', child: Text('كل الأنشطة')),
              ..._activities.map((a) => DropdownMenuItem(value: _s(a['code']), child: Text(_s(a['name'])))),
            ],
            onChanged: _loading || _saving ? null : (value) => setState(() { _activityCode = value ?? ''; _selectedId = null; _message = null; }),
          ))),
          const SizedBox(height: 8),
          SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
            _task('تحديث', Icons.refresh, Colors.blue, _loading || _saving ? null : _load),
            _task('إضافة', Icons.add, Colors.green, _saving ? null : _add),
            _task('حفظ', Icons.save, _orange, _saving || !_editMode ? null : _save),
            _task('تعديل', Icons.edit, Colors.orange, _saving || _activityRows.isEmpty ? null : () => setState(() { _editMode = true; _message = 'وضع التعديل مفعل. عدّل البيانات ثم اضغط حفظ.'; })),
            _task('حذف', Icons.delete_outline, Colors.red, _saving ? null : _removeSelected),
            _task('معاينة', Icons.visibility, const Color(0xFF6E2BA6), _preview),
            _task('طباعة', Icons.print, Colors.pink, _printPdf),
            _task('Excel', Icons.file_download, Colors.green, _exportExcel),
            _task('PDF', Icons.picture_as_pdf, Colors.red, _sharePdf),
          ])),
        ],
      ))),
      if (_message != null) Padding(padding: const EdgeInsets.all(8), child: Text(_message!, style: TextStyle(
        color: _message!.contains('تعذر') || _message!.contains('مطلوب') || _message!.contains('مكرر') ? Colors.red : _purple,
        fontWeight: FontWeight.w700,
      ))),
      if (_loading || _saving) const LinearProgressIndicator(),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), child: Text(
        'عدد الوحدات: ${_activityRows.length} • ${_activityCode.isEmpty ? 'كل الأنشطة' : _activityName(_activityCode)} • ${_editMode ? 'وضع التعديل' : 'عرض فقط'} • كود الوحدة يرث كود النشاط',
        style: const TextStyle(fontWeight: FontWeight.w800),
      )),
      Expanded(child: _activityRows.isEmpty
        ? const Center(child: Text('لا توجد وحدات مسجلة لهذا النشاط. اضغط إضافة لإنشاء أول وحدة.'))
        : SingleChildScrollView(scrollDirection: Axis.horizontal, child: SingleChildScrollView(
          child: ErpStandardDataTable(
            headingColor: const Color(0xFFF5EFFB),
            showCheckboxColumn: false,
            columns: const [
              DataColumn(label: Text('م')),
              DataColumn(label: Text('النشاط المرتبط')),
              DataColumn(label: Text('كود الوحدة')),
              DataColumn(label: Text('اسم الوحدة')),
              DataColumn(label: Text('نشط / غير نشط')),
              DataColumn(label: Text('حذف')),
            ],
            rows: _activityRows.asMap().entries.map((entry) {
              final row = entry.value;
              final key = _s(row['id']).isNotEmpty ? _s(row['id']) : _s(row['unit_code']);
              final selected = key == _selectedId;
              return DataRow(
                selected: selected,
                onSelectChanged: (_) => setState(() => _selectedId = key),
                color: selected ? WidgetStateProperty.all(const Color(0xFFF5EFFB)) : null,
                cells: [
                  DataCell(Text('${entry.key + 1}')),
                  DataCell(SizedBox(width: 190, child: DropdownButtonFormField<String>(
                    value: _activities.any((a) => _s(a['code']) == _s(row['activity_code'])) ? _s(row['activity_code']) : null,
                    isExpanded: true,
                    decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8)),
                    items: _activities.map((a) => DropdownMenuItem(value: _s(a['code']), child: Text(_s(a['name']), overflow: TextOverflow.ellipsis))).toList(),
                    onChanged: !_editMode || _saving ? null : (value) => _changeRowActivity(row, value),
                  ))),
                  DataCell(SizedBox(width: 115, child: TextFormField(
      textAlignVertical: TextAlignVertical.center,
                    key: ValueKey('unit-code-$key'), initialValue: _s(row['unit_code']), readOnly: true,
                    decoration: const InputDecoration(isDense: true, filled: true, fillColor: Color(0xFFF7F7F7)),
                  ))),
                  DataCell(SizedBox(width: 180, child: TextFormField(
      textAlignVertical: TextAlignVertical.center,
                    key: ValueKey('unit-ar-$key'), initialValue: _s(row['unit_name_ar']), readOnly: !_editMode,
                    onChanged: (v) => row['unit_name_ar'] = _cleanUnitName(v),
                    decoration: const InputDecoration(isDense: true, hintText: 'اسم الوحدة'),
                  ))),
                  DataCell(Checkbox(
                    shape: const CircleBorder(), visualDensity: VisualDensity.compact, materialTapTargetSize: MaterialTapTargetSize.shrinkWrap, value: row['is_active'] == true,
                    onChanged: !_editMode ? null : (v) => setState(() => row['is_active'] = v ?? false),
                  )),
                  DataCell(IconButton(
                    tooltip: 'حذف الوحدة المحددة', visualDensity: VisualDensity.compact, constraints: const BoxConstraints.tightFor(width: 32, height: 32), padding: EdgeInsets.zero, onPressed: () { setState(() => _selectedId = key); _removeSelected(); },
                    icon: const Icon(Icons.delete_forever, color: Colors.red),
                  )),
                ],
              );
            }).toList(),
          ),
        )),
      ),
    ]),
  );
}
), '').trim();
  int _compareCodes(String a, String b) {
    final x = RegExp(r'^(.*?)([0-9]+)

  String _activityName(String code) {
    for (final activity in _activities) {
      if (_s(activity['code']) == code) return _s(activity['name']);
    }
    return code;
  }

  @override
  void initState() {
    super.initState();
    try { _db = Supabase.instance.client; } catch (_) {}
    _load();
  }

  Future<String> _nextUnitCode(String activityCode) async {
    final db = _db;
    final company = _company;
    if (db == null || company == null || activityCode.isEmpty) return '';
    try {
      final result = await db.from('erp_item_unit_catalog').select('unit_code')
          .eq('company_id', company).eq('activity_code', activityCode);
      var maxSerial = 0;
      void inspect(dynamic value) {
        final code = _s(value);
        if (!code.startsWith(activityCode)) return;
        final suffix = code.substring(activityCode.length);
        final serial = int.tryParse(suffix);
        if (serial != null && suffix.length == 4 && serial > maxSerial) {
          maxSerial = serial;
        }
      }
      for (final value in result as List) {
        inspect(value['unit_code']);
      }
      for (final row in _rows) {
        if (_s(row['activity_code']) == activityCode) inspect(row['unit_code']);
      }
      if (maxSerial >= 9999) throw StateError('انتهى تسلسل أكواد وحدات هذا النشاط.');
      return activityCode + (maxSerial + 1).toString().padLeft(4, '0');
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذر معاينة كود الوحدة: ' + e.toString());
      return '';
    }
  }

  Future<void> _load() async {
    final db = _db;
    if (db == null) { if (mounted) setState(() { _loading = false; _message = 'اتصال قاعدة البيانات غير متاح.'; }); return; }
    if (mounted) setState(() { _loading = true; _message = null; });
    try {
      var company = (widget.companyId ?? '').trim();
      final uid = db.auth.currentUser?.id;
      if (uid != null) {
        final memberships = await db.from('erp_company_members').select('company_id')
          .eq('user_id', uid).eq('is_active', true).order('created_at');
        final ids = (memberships as List).map((e) => _s(e['company_id'])).toList();
        if (company.isEmpty || !ids.contains(company)) company = ids.isEmpty ? '' : ids.first;
      }
      if (company.isEmpty) throw StateError('لا توجد شركة نشطة مرتبطة بالمستخدم.');
      final results = await Future.wait([
        db.from('activity_types').select('code,name').eq('is_active', true).order('sort_order'),
        db.from('erp_item_unit_catalog')
          .select('id,company_id,activity_code,unit_code,unit_name_ar,unit_name_en,is_active')
          .eq('company_id', company).order('activity_code').order('unit_code'),
      ]);
      if (!mounted) return;
      final activityRows = (results[0] as List).map((e) => Map<String, dynamic>.from(e)).toList();
      setState(() {
        _company = company;
        _activities = activityRows;
        if (_activityCode.isNotEmpty && !_activities.any((a) => _s(a['code']) == _activityCode)) {
          _activityCode = '';
        }
        _rows = (results[1] as List).map((e) {
          final row = Map<String, dynamic>.from(e);
          row['_filter_activity_code'] = _s(row['activity_code']);
          return row;
        }).toList();
        _selectedId = null;
        _editMode = false;
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() { _loading = false; _message = 'تعذر تحميل وحدات الأصناف: $e'; });
    }
  }

  Future<void> _add() async {
    final activityCode = _activityCode.isNotEmpty ? _activityCode : (_activities.isEmpty ? '' : _s(_activities.first['code']));
    if (activityCode.isEmpty) { setState(() => _message = 'لا توجد أنشطة نشطة لإضافة وحدة.'); return; }
    final previewCode = await _nextUnitCode(activityCode);
    if (!mounted) return;
    if (previewCode.isEmpty) {
      setState(() => _message = 'تعذر توليد كود الوحدة؛ لم تتم إضافة صف غير صالح.');
      return;
    }
    setState(() {
      _editMode = true;
      final row = <String, dynamic>{
        'id': null, 'company_id': _company, 'activity_code': activityCode,
        '_filter_activity_code': _activityCode.isEmpty ? activityCode : _activityCode,
        'unit_code': previewCode, 'unit_name_ar': '', 'unit_name_en': '',
        'is_active': true, '_draft': true,
      };
      _rows.add(row);
      _selectedId = _s(row['unit_code']);
      _message = 'معاينة الكود القادم: $previewCode. يُعتمد الكود النهائي عند الحفظ من قاعدة البيانات.';
    });
  }

  Future<void> _changeRowActivity(Map<String, dynamic> row, String? activityCode) async {
    if (activityCode == null || activityCode.isEmpty ||
        activityCode == _s(row['activity_code'])) return;
    final nextCode = await _nextUnitCode(activityCode);
    if (!mounted || nextCode.isEmpty) return;
    setState(() {
      row['activity_code'] = activityCode;
      row['unit_code'] = nextCode;
      _message = 'تم تغيير النشاط المرتبط وتوليد كود مشتق منه. احفظ لاعتماد التغيير.';
    });
  }

  Future<void> _save() async {
    final db = _db; final company = _company;
    if (db == null || company == null) return;
    final current = _activityRows;
    for (final row in current) {
      if (_s(row['unit_name_ar']).trim().isEmpty) {
        setState(() => _message = 'الاسم العربي مطلوب لكل وحدة قبل الحفظ.');
        return;
      }
    }
    setState(() { _saving = true; _message = null; });
    try {
      for (final row in current) {
        final payload = <String, dynamic>{
          'company_id': company, 'activity_code': _s(row['activity_code']),
          'unit_code': _s(row['unit_code']),
          'unit_name_ar': _s(row['unit_name_ar']).trim(),
          'unit_name_en': _s(row['unit_name_en']).trim().isEmpty ? null : _s(row['unit_name_en']).trim(),
          'is_active': row['is_active'] == true,
        };
        if (_s(row['id']).isNotEmpty) {
          await db.from('erp_item_unit_catalog').update(payload).eq('id', row['id']).eq('company_id', company);
        } else {
          await db.from('erp_item_unit_catalog').insert(payload);
        }
      }
      await _load();
      if (mounted) setState(() => _message = 'تم حفظ وحدات النشاط في قاعدة البيانات بنجاح.');
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذر الحفظ: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _removeSelected() async {
    final selected = _activityRows.where((r) =>
      _s(r['id']) == (_selectedId ?? '') || _s(r['unit_code']) == (_selectedId ?? '')).toList();
    if (selected.isEmpty) { setState(() => _message = 'حدد الوحدة المراد حذفها أولاً من الجدول.'); return; }
    final row = selected.first;
    final yes = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('تأكيد حذف الوحدة'),
      content: Text('هل تريد حذف الوحدة «${_s(row['unit_name_ar'])}» — ${_s(row['unit_code'])}؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('لا')),
        FilledButton(style: FilledButton.styleFrom(backgroundColor: Colors.red),
          onPressed: () => Navigator.pop(context, true), child: const Text('نعم، احذف')),
      ],
    ));
    if (yes != true) return;
    try {
      if (_s(row['id']).isNotEmpty) {
        await _db!.from('erp_item_unit_catalog').delete().eq('id', row['id']).eq('company_id', _company!);
      }
      if (mounted) setState(() {
        _rows.remove(row); _selectedId = null;
        _message = 'تم حذف الوحدة.';
      });
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذر حذف الوحدة: $e');
    }
  }

  void _preview() {
    final rows = _activityRows;
    showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('معاينة وحدات الأنشطة'),
      content: SizedBox(width: 760, child: SingleChildScrollView(child: ErpStandardDataTable(
        columns: const [DataColumn(label: Text('النشاط المرتبط')), DataColumn(label: Text('الكود')), DataColumn(label: Text('الوحدة عربي')), DataColumn(label: Text('English')), DataColumn(label: Text('الحالة'))],
        rows: rows.map((r) => DataRow(cells: [
          DataCell(Text(_activityName(_s(r['activity_code'])))),
          DataCell(Text(_s(r['unit_code']))), DataCell(Text(_s(r['unit_name_ar']))),
          DataCell(Text(_s(r['unit_name_en']))), DataCell(Text(r['is_active'] == true ? 'نشط' : 'غير نشط')),
        ])).toList(),
      ))),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق'))],
    ));
  }

  Future<void> _exportExcel() async {
    try {
      final book = excel.Excel.createExcel();
      final sheet = book['وحدات الأصناف'];
      sheet.appendRow([excel.TextCellValue('م'), excel.TextCellValue('النشاط المرتبط'), excel.TextCellValue('كود الوحدة'), excel.TextCellValue('اسم الوحدة عربي'), excel.TextCellValue('اسم الوحدة إنجليزي'), excel.TextCellValue('الحالة')]);
      final rows = _activityRows;
      for (var i = 0; i < rows.length; i++) {
        final r = rows[i];
        sheet.appendRow([
          excel.IntCellValue(i + 1), excel.TextCellValue(_activityName(_s(r['activity_code']))),
          excel.TextCellValue(_s(r['unit_code'])),
          excel.TextCellValue(_s(r['unit_name_ar'])), excel.TextCellValue(_s(r['unit_name_en'])),
          excel.TextCellValue(r['is_active'] == true ? 'نشط' : 'غير نشط'),
        ]);
      }
      final bytes = book.encode();
      if (bytes == null || bytes.isEmpty) throw StateError('تعذر إنشاء ملف Excel.');
      await FileSaver.instance.saveFile(
        name: 'silsila_item_units_${DateTime.now().millisecondsSinceEpoch}',
        bytes: Uint8List.fromList(bytes), fileExtension: 'xlsx', mimeType: MimeType.microsoftExcel,
      );
      if (mounted) setState(() => _message = 'تم تصدير وحدات النشاط إلى Excel.');
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذر تصدير Excel: $e');
    }
  }

  Future<Uint8List> _pdfBytes() async {
    final font = pw.Font.ttf(await rootBundle.load('assets/fonts/Tajawal.ttf'));
    final doc = pw.Document();
    final rows = _activityRows;
    doc.addPage(pw.MultiPage(header: ErpPrintSupport.header, footer: ErpPrintSupport.footer, textDirection: pw.TextDirection.rtl, 
      theme: pw.ThemeData.withFont(base: font, bold: font),
      pageFormat: PdfPageFormat.a4.landscape,
      build: (_) => [
        ErpPrintSupport.text('وحدات الأصناف', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 10),
        pw.TableHelper.fromTextArray(
          headers: const ['م', 'النشاط المرتبط', 'كود الوحدة', 'اسم الوحدة عربي', 'اسم الوحدة إنجليزي', 'الحالة'],
          data: ErpPrintSupport.normalizeTable(rows.asMap().entries.map((e) => [
            e.key + 1, _activityName(_s(e.value['activity_code'])),
            _s(e.value['unit_code']), _s(e.value['unit_name_ar']),
            _s(e.value['unit_name_en']), e.value['is_active'] == true ? 'نشط' : 'غير نشط',
          ]).toList()),
        ),
      ],
    ));
    return doc.save();
  }

  Future<void> _printPdf() async {
    try {
      await Printing.layoutPdf(onLayout: (_) => _pdfBytes());
      if (mounted) setState(() => _message = 'تم فتح معاينة الطباعة.');
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذرت الطباعة: $e');
    }
  }

  Future<void> _sharePdf() async {
    try {
      await Printing.sharePdf(bytes: await _pdfBytes(), filename: 'silsila_item_units.pdf');
      if (mounted) setState(() => _message = 'تم تجهيز ملف PDF.');
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذر إنشاء PDF: $e');
    }
  }

  Widget _task(String label, IconData icon, Color color, VoidCallback? action) =>
    ErpQuickTaskButton(label: label, icon: icon, onPressed: action, fallbackColor: color, compact: true);

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Card(color: _purple, child: Padding(padding: const EdgeInsets.all(12), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('وحدات الأصناف', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(itemHeight: 48,
            value: _activityCode,
            decoration: const InputDecoration(labelText: 'تصفية حسب النشاط', filled: true, fillColor: Colors.white),
            items: [
              const DropdownMenuItem(value: '', child: Text('كل الأنشطة')),
              ..._activities.map((a) => DropdownMenuItem(value: _s(a['code']), child: Text(_s(a['name'])))),
            ],
            onChanged: _loading || _saving ? null : (value) => setState(() { _activityCode = value ?? ''; _selectedId = null; _message = null; }),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
            _task('تحديث', Icons.refresh, Colors.blue, _loading || _saving ? null : _load),
            _task('إضافة', Icons.add, Colors.green, _saving ? null : _add),
            _task('حفظ', Icons.save, _orange, _saving || !_editMode ? null : _save),
            _task('تعديل', Icons.edit, Colors.orange, _saving || _activityRows.isEmpty ? null : () => setState(() { _editMode = true; _message = 'وضع التعديل مفعل. عدّل البيانات ثم اضغط حفظ.'; })),
            _task('حذف', Icons.delete_outline, Colors.red, _saving ? null : _removeSelected),
            _task('معاينة', Icons.visibility, const Color(0xFF6E2BA6), _preview),
            _task('طباعة', Icons.print, Colors.pink, _printPdf),
            _task('Excel', Icons.file_download, Colors.green, _exportExcel),
            _task('PDF', Icons.picture_as_pdf, Colors.red, _sharePdf),
          ])),
        ],
      ))),
      if (_message != null) Padding(padding: const EdgeInsets.all(8), child: Text(_message!, style: TextStyle(
        color: _message!.contains('تعذر') || _message!.contains('مطلوب') || _message!.contains('مكرر') ? Colors.red : _purple,
        fontWeight: FontWeight.w700,
      ))),
      if (_loading || _saving) const LinearProgressIndicator(),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), child: Text(
        'عدد الوحدات: ${_activityRows.length} • ${_activityCode.isEmpty ? 'كل الأنشطة' : _activityName(_activityCode)} • ${_editMode ? 'وضع التعديل' : 'عرض فقط'} • كود الوحدة يرث كود النشاط',
        style: const TextStyle(fontWeight: FontWeight.w800),
      )),
      Expanded(child: _activityRows.isEmpty
        ? const Center(child: Text('لا توجد وحدات مسجلة لهذا النشاط. اضغط إضافة لإنشاء أول وحدة.'))
        : SingleChildScrollView(scrollDirection: Axis.horizontal, child: SingleChildScrollView(
          child: ErpStandardDataTable(
            headingColor: const Color(0xFFF5EFFB),
            showCheckboxColumn: false,
            columns: const [
              DataColumn(label: Text('م')),
              DataColumn(label: Text('النشاط المرتبط')),
              DataColumn(label: Text('كود الوحدة')),
              DataColumn(label: Text('اسم الوحدة عربي')),
              DataColumn(label: Text('اسم الوحدة إنجليزي')),
              DataColumn(label: Text('نشط / غير نشط')),
              DataColumn(label: Text('حذف')),
            ],
            rows: _activityRows.asMap().entries.map((entry) {
              final row = entry.value;
              final key = _s(row['id']).isNotEmpty ? _s(row['id']) : _s(row['unit_code']);
              final selected = key == _selectedId;
              return DataRow(
                selected: selected,
                onSelectChanged: (_) => setState(() => _selectedId = key),
                color: selected ? WidgetStateProperty.all(const Color(0xFFF5EFFB)) : null,
                cells: [
                  DataCell(Text('${entry.key + 1}')),
                  DataCell(SizedBox(width: 190, child: DropdownButtonFormField<String>(
                    value: _activities.any((a) => _s(a['code']) == _s(row['activity_code'])) ? _s(row['activity_code']) : null,
                    isExpanded: true,
                    decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8)),
                    items: _activities.map((a) => DropdownMenuItem(value: _s(a['code']), child: Text(_s(a['name']), overflow: TextOverflow.ellipsis))).toList(),
                    onChanged: !_editMode || _saving ? null : (value) => _changeRowActivity(row, value),
                  ))),
                  DataCell(SizedBox(width: 115, child: TextFormField(
      textAlignVertical: TextAlignVertical.center,
                    key: ValueKey('unit-code-$key'), initialValue: _s(row['unit_code']), readOnly: true,
                    decoration: const InputDecoration(isDense: true, filled: true, fillColor: Color(0xFFF7F7F7)),
                  ))),
                  DataCell(SizedBox(width: 180, child: TextFormField(
      textAlignVertical: TextAlignVertical.center,
                    key: ValueKey('unit-ar-$key'), initialValue: _s(row['unit_name_ar']), readOnly: !_editMode,
                    onChanged: (v) => row['unit_name_ar'] = v,
                    decoration: const InputDecoration(isDense: true, hintText: 'اسم الوحدة'),
                  ))),
                  DataCell(SizedBox(width: 180, child: TextFormField(
      textAlignVertical: TextAlignVertical.center,
                    key: ValueKey('unit-en-$key'), initialValue: _s(row['unit_name_en']), readOnly: !_editMode,
                    onChanged: (v) => row['unit_name_en'] = v,
                    decoration: const InputDecoration(isDense: true, hintText: 'Unit name'),
                  ))),
                  DataCell(Checkbox(
                    shape: const CircleBorder(), visualDensity: VisualDensity.compact, materialTapTargetSize: MaterialTapTargetSize.shrinkWrap, value: row['is_active'] == true,
                    onChanged: !_editMode ? null : (v) => setState(() => row['is_active'] = v ?? false),
                  )),
                  DataCell(IconButton(
                    tooltip: 'حذف الوحدة المحددة', visualDensity: VisualDensity.compact, constraints: const BoxConstraints.tightFor(width: 32, height: 32), padding: EdgeInsets.zero, onPressed: () { setState(() => _selectedId = key); _removeSelected(); },
                    icon: const Icon(Icons.delete_forever, color: Colors.red),
                  )),
                ],
              );
            }).toList(),
          ),
        )),
      ),
    ]),
  );
}
).firstMatch(a);
    final y = RegExp(r'^(.*?)([0-9]+)

  String _activityName(String code) {
    for (final activity in _activities) {
      if (_s(activity['code']) == code) return _s(activity['name']);
    }
    return code;
  }

  @override
  void initState() {
    super.initState();
    try { _db = Supabase.instance.client; } catch (_) {}
    _load();
  }

  Future<String> _nextUnitCode(String activityCode) async {
    final db = _db;
    final company = _company;
    if (db == null || company == null || activityCode.isEmpty) return '';
    try {
      final result = await db.from('erp_item_unit_catalog').select('unit_code')
          .eq('company_id', company).eq('activity_code', activityCode);
      var maxSerial = 0;
      void inspect(dynamic value) {
        final code = _s(value);
        if (!code.startsWith(activityCode)) return;
        final suffix = code.substring(activityCode.length);
        final serial = int.tryParse(suffix);
        if (serial != null && suffix.length == 4 && serial > maxSerial) {
          maxSerial = serial;
        }
      }
      for (final value in result as List) {
        inspect(value['unit_code']);
      }
      for (final row in _rows) {
        if (_s(row['activity_code']) == activityCode) inspect(row['unit_code']);
      }
      if (maxSerial >= 9999) throw StateError('انتهى تسلسل أكواد وحدات هذا النشاط.');
      return activityCode + (maxSerial + 1).toString().padLeft(4, '0');
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذر معاينة كود الوحدة: ' + e.toString());
      return '';
    }
  }

  Future<void> _load() async {
    final db = _db;
    if (db == null) { if (mounted) setState(() { _loading = false; _message = 'اتصال قاعدة البيانات غير متاح.'; }); return; }
    if (mounted) setState(() { _loading = true; _message = null; });
    try {
      var company = (widget.companyId ?? '').trim();
      final uid = db.auth.currentUser?.id;
      if (uid != null) {
        final memberships = await db.from('erp_company_members').select('company_id')
          .eq('user_id', uid).eq('is_active', true).order('created_at');
        final ids = (memberships as List).map((e) => _s(e['company_id'])).toList();
        if (company.isEmpty || !ids.contains(company)) company = ids.isEmpty ? '' : ids.first;
      }
      if (company.isEmpty) throw StateError('لا توجد شركة نشطة مرتبطة بالمستخدم.');
      final results = await Future.wait([
        db.from('activity_types').select('code,name').eq('is_active', true).order('sort_order'),
        db.from('erp_item_unit_catalog')
          .select('id,company_id,activity_code,unit_code,unit_name_ar,unit_name_en,is_active')
          .eq('company_id', company).order('activity_code').order('unit_code'),
      ]);
      if (!mounted) return;
      final activityRows = (results[0] as List).map((e) => Map<String, dynamic>.from(e)).toList();
      setState(() {
        _company = company;
        _activities = activityRows;
        if (_activityCode.isNotEmpty && !_activities.any((a) => _s(a['code']) == _activityCode)) {
          _activityCode = '';
        }
        _rows = (results[1] as List).map((e) {
          final row = Map<String, dynamic>.from(e);
          row['_filter_activity_code'] = _s(row['activity_code']);
          return row;
        }).toList();
        _selectedId = null;
        _editMode = false;
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() { _loading = false; _message = 'تعذر تحميل وحدات الأصناف: $e'; });
    }
  }

  Future<void> _add() async {
    final activityCode = _activityCode.isNotEmpty ? _activityCode : (_activities.isEmpty ? '' : _s(_activities.first['code']));
    if (activityCode.isEmpty) { setState(() => _message = 'لا توجد أنشطة نشطة لإضافة وحدة.'); return; }
    final previewCode = await _nextUnitCode(activityCode);
    if (!mounted) return;
    if (previewCode.isEmpty) {
      setState(() => _message = 'تعذر توليد كود الوحدة؛ لم تتم إضافة صف غير صالح.');
      return;
    }
    setState(() {
      _editMode = true;
      final row = <String, dynamic>{
        'id': null, 'company_id': _company, 'activity_code': activityCode,
        '_filter_activity_code': _activityCode.isEmpty ? activityCode : _activityCode,
        'unit_code': previewCode, 'unit_name_ar': '', 'unit_name_en': '',
        'is_active': true, '_draft': true,
      };
      _rows.add(row);
      _selectedId = _s(row['unit_code']);
      _message = 'معاينة الكود القادم: $previewCode. يُعتمد الكود النهائي عند الحفظ من قاعدة البيانات.';
    });
  }

  Future<void> _changeRowActivity(Map<String, dynamic> row, String? activityCode) async {
    if (activityCode == null || activityCode.isEmpty ||
        activityCode == _s(row['activity_code'])) return;
    final nextCode = await _nextUnitCode(activityCode);
    if (!mounted || nextCode.isEmpty) return;
    setState(() {
      row['activity_code'] = activityCode;
      row['unit_code'] = nextCode;
      _message = 'تم تغيير النشاط المرتبط وتوليد كود مشتق منه. احفظ لاعتماد التغيير.';
    });
  }

  Future<void> _save() async {
    final db = _db; final company = _company;
    if (db == null || company == null) return;
    final current = _activityRows;
    for (final row in current) {
      if (_s(row['unit_name_ar']).trim().isEmpty) {
        setState(() => _message = 'الاسم العربي مطلوب لكل وحدة قبل الحفظ.');
        return;
      }
    }
    setState(() { _saving = true; _message = null; });
    try {
      for (final row in current) {
        final payload = <String, dynamic>{
          'company_id': company, 'activity_code': _s(row['activity_code']),
          'unit_code': _s(row['unit_code']),
          'unit_name_ar': _s(row['unit_name_ar']).trim(),
          'unit_name_en': _s(row['unit_name_en']).trim().isEmpty ? null : _s(row['unit_name_en']).trim(),
          'is_active': row['is_active'] == true,
        };
        if (_s(row['id']).isNotEmpty) {
          await db.from('erp_item_unit_catalog').update(payload).eq('id', row['id']).eq('company_id', company);
        } else {
          await db.from('erp_item_unit_catalog').insert(payload);
        }
      }
      await _load();
      if (mounted) setState(() => _message = 'تم حفظ وحدات النشاط في قاعدة البيانات بنجاح.');
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذر الحفظ: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _removeSelected() async {
    final selected = _activityRows.where((r) =>
      _s(r['id']) == (_selectedId ?? '') || _s(r['unit_code']) == (_selectedId ?? '')).toList();
    if (selected.isEmpty) { setState(() => _message = 'حدد الوحدة المراد حذفها أولاً من الجدول.'); return; }
    final row = selected.first;
    final yes = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('تأكيد حذف الوحدة'),
      content: Text('هل تريد حذف الوحدة «${_s(row['unit_name_ar'])}» — ${_s(row['unit_code'])}؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('لا')),
        FilledButton(style: FilledButton.styleFrom(backgroundColor: Colors.red),
          onPressed: () => Navigator.pop(context, true), child: const Text('نعم، احذف')),
      ],
    ));
    if (yes != true) return;
    try {
      if (_s(row['id']).isNotEmpty) {
        await _db!.from('erp_item_unit_catalog').delete().eq('id', row['id']).eq('company_id', _company!);
      }
      if (mounted) setState(() {
        _rows.remove(row); _selectedId = null;
        _message = 'تم حذف الوحدة.';
      });
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذر حذف الوحدة: $e');
    }
  }

  void _preview() {
    final rows = _activityRows;
    showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('معاينة وحدات الأنشطة'),
      content: SizedBox(width: 760, child: SingleChildScrollView(child: ErpStandardDataTable(
        columns: const [DataColumn(label: Text('النشاط المرتبط')), DataColumn(label: Text('الكود')), DataColumn(label: Text('الوحدة عربي')), DataColumn(label: Text('English')), DataColumn(label: Text('الحالة'))],
        rows: rows.map((r) => DataRow(cells: [
          DataCell(Text(_activityName(_s(r['activity_code'])))),
          DataCell(Text(_s(r['unit_code']))), DataCell(Text(_s(r['unit_name_ar']))),
          DataCell(Text(_s(r['unit_name_en']))), DataCell(Text(r['is_active'] == true ? 'نشط' : 'غير نشط')),
        ])).toList(),
      ))),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق'))],
    ));
  }

  Future<void> _exportExcel() async {
    try {
      final book = excel.Excel.createExcel();
      final sheet = book['وحدات الأصناف'];
      sheet.appendRow([excel.TextCellValue('م'), excel.TextCellValue('النشاط المرتبط'), excel.TextCellValue('كود الوحدة'), excel.TextCellValue('اسم الوحدة عربي'), excel.TextCellValue('اسم الوحدة إنجليزي'), excel.TextCellValue('الحالة')]);
      final rows = _activityRows;
      for (var i = 0; i < rows.length; i++) {
        final r = rows[i];
        sheet.appendRow([
          excel.IntCellValue(i + 1), excel.TextCellValue(_activityName(_s(r['activity_code']))),
          excel.TextCellValue(_s(r['unit_code'])),
          excel.TextCellValue(_s(r['unit_name_ar'])), excel.TextCellValue(_s(r['unit_name_en'])),
          excel.TextCellValue(r['is_active'] == true ? 'نشط' : 'غير نشط'),
        ]);
      }
      final bytes = book.encode();
      if (bytes == null || bytes.isEmpty) throw StateError('تعذر إنشاء ملف Excel.');
      await FileSaver.instance.saveFile(
        name: 'silsila_item_units_${DateTime.now().millisecondsSinceEpoch}',
        bytes: Uint8List.fromList(bytes), fileExtension: 'xlsx', mimeType: MimeType.microsoftExcel,
      );
      if (mounted) setState(() => _message = 'تم تصدير وحدات النشاط إلى Excel.');
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذر تصدير Excel: $e');
    }
  }

  Future<Uint8List> _pdfBytes() async {
    final font = pw.Font.ttf(await rootBundle.load('assets/fonts/Tajawal.ttf'));
    final doc = pw.Document();
    final rows = _activityRows;
    doc.addPage(pw.MultiPage(header: ErpPrintSupport.header, footer: ErpPrintSupport.footer, textDirection: pw.TextDirection.rtl, 
      theme: pw.ThemeData.withFont(base: font, bold: font),
      pageFormat: PdfPageFormat.a4.landscape,
      build: (_) => [
        ErpPrintSupport.text('وحدات الأصناف', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 10),
        pw.TableHelper.fromTextArray(
          headers: const ['م', 'النشاط المرتبط', 'كود الوحدة', 'اسم الوحدة عربي', 'اسم الوحدة إنجليزي', 'الحالة'],
          data: ErpPrintSupport.normalizeTable(rows.asMap().entries.map((e) => [
            e.key + 1, _activityName(_s(e.value['activity_code'])),
            _s(e.value['unit_code']), _s(e.value['unit_name_ar']),
            _s(e.value['unit_name_en']), e.value['is_active'] == true ? 'نشط' : 'غير نشط',
          ]).toList()),
        ),
      ],
    ));
    return doc.save();
  }

  Future<void> _printPdf() async {
    try {
      await Printing.layoutPdf(onLayout: (_) => _pdfBytes());
      if (mounted) setState(() => _message = 'تم فتح معاينة الطباعة.');
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذرت الطباعة: $e');
    }
  }

  Future<void> _sharePdf() async {
    try {
      await Printing.sharePdf(bytes: await _pdfBytes(), filename: 'silsila_item_units.pdf');
      if (mounted) setState(() => _message = 'تم تجهيز ملف PDF.');
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذر إنشاء PDF: $e');
    }
  }

  Widget _task(String label, IconData icon, Color color, VoidCallback? action) =>
    ErpQuickTaskButton(label: label, icon: icon, onPressed: action, fallbackColor: color, compact: true);

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Card(color: _purple, child: Padding(padding: const EdgeInsets.all(12), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('وحدات الأصناف', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(itemHeight: 48,
            value: _activityCode,
            decoration: const InputDecoration(labelText: 'تصفية حسب النشاط', filled: true, fillColor: Colors.white),
            items: [
              const DropdownMenuItem(value: '', child: Text('كل الأنشطة')),
              ..._activities.map((a) => DropdownMenuItem(value: _s(a['code']), child: Text(_s(a['name'])))),
            ],
            onChanged: _loading || _saving ? null : (value) => setState(() { _activityCode = value ?? ''; _selectedId = null; _message = null; }),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
            _task('تحديث', Icons.refresh, Colors.blue, _loading || _saving ? null : _load),
            _task('إضافة', Icons.add, Colors.green, _saving ? null : _add),
            _task('حفظ', Icons.save, _orange, _saving || !_editMode ? null : _save),
            _task('تعديل', Icons.edit, Colors.orange, _saving || _activityRows.isEmpty ? null : () => setState(() { _editMode = true; _message = 'وضع التعديل مفعل. عدّل البيانات ثم اضغط حفظ.'; })),
            _task('حذف', Icons.delete_outline, Colors.red, _saving ? null : _removeSelected),
            _task('معاينة', Icons.visibility, const Color(0xFF6E2BA6), _preview),
            _task('طباعة', Icons.print, Colors.pink, _printPdf),
            _task('Excel', Icons.file_download, Colors.green, _exportExcel),
            _task('PDF', Icons.picture_as_pdf, Colors.red, _sharePdf),
          ])),
        ],
      ))),
      if (_message != null) Padding(padding: const EdgeInsets.all(8), child: Text(_message!, style: TextStyle(
        color: _message!.contains('تعذر') || _message!.contains('مطلوب') || _message!.contains('مكرر') ? Colors.red : _purple,
        fontWeight: FontWeight.w700,
      ))),
      if (_loading || _saving) const LinearProgressIndicator(),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), child: Text(
        'عدد الوحدات: ${_activityRows.length} • ${_activityCode.isEmpty ? 'كل الأنشطة' : _activityName(_activityCode)} • ${_editMode ? 'وضع التعديل' : 'عرض فقط'} • كود الوحدة يرث كود النشاط',
        style: const TextStyle(fontWeight: FontWeight.w800),
      )),
      Expanded(child: _activityRows.isEmpty
        ? const Center(child: Text('لا توجد وحدات مسجلة لهذا النشاط. اضغط إضافة لإنشاء أول وحدة.'))
        : SingleChildScrollView(scrollDirection: Axis.horizontal, child: SingleChildScrollView(
          child: ErpStandardDataTable(
            headingColor: const Color(0xFFF5EFFB),
            showCheckboxColumn: false,
            columns: const [
              DataColumn(label: Text('م')),
              DataColumn(label: Text('النشاط المرتبط')),
              DataColumn(label: Text('كود الوحدة')),
              DataColumn(label: Text('اسم الوحدة عربي')),
              DataColumn(label: Text('اسم الوحدة إنجليزي')),
              DataColumn(label: Text('نشط / غير نشط')),
              DataColumn(label: Text('حذف')),
            ],
            rows: _activityRows.asMap().entries.map((entry) {
              final row = entry.value;
              final key = _s(row['id']).isNotEmpty ? _s(row['id']) : _s(row['unit_code']);
              final selected = key == _selectedId;
              return DataRow(
                selected: selected,
                onSelectChanged: (_) => setState(() => _selectedId = key),
                color: selected ? WidgetStateProperty.all(const Color(0xFFF5EFFB)) : null,
                cells: [
                  DataCell(Text('${entry.key + 1}')),
                  DataCell(SizedBox(width: 190, child: DropdownButtonFormField<String>(
                    value: _activities.any((a) => _s(a['code']) == _s(row['activity_code'])) ? _s(row['activity_code']) : null,
                    isExpanded: true,
                    decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8)),
                    items: _activities.map((a) => DropdownMenuItem(value: _s(a['code']), child: Text(_s(a['name']), overflow: TextOverflow.ellipsis))).toList(),
                    onChanged: !_editMode || _saving ? null : (value) => _changeRowActivity(row, value),
                  ))),
                  DataCell(SizedBox(width: 115, child: TextFormField(
      textAlignVertical: TextAlignVertical.center,
                    key: ValueKey('unit-code-$key'), initialValue: _s(row['unit_code']), readOnly: true,
                    decoration: const InputDecoration(isDense: true, filled: true, fillColor: Color(0xFFF7F7F7)),
                  ))),
                  DataCell(SizedBox(width: 180, child: TextFormField(
      textAlignVertical: TextAlignVertical.center,
                    key: ValueKey('unit-ar-$key'), initialValue: _s(row['unit_name_ar']), readOnly: !_editMode,
                    onChanged: (v) => row['unit_name_ar'] = v,
                    decoration: const InputDecoration(isDense: true, hintText: 'اسم الوحدة'),
                  ))),
                  DataCell(SizedBox(width: 180, child: TextFormField(
      textAlignVertical: TextAlignVertical.center,
                    key: ValueKey('unit-en-$key'), initialValue: _s(row['unit_name_en']), readOnly: !_editMode,
                    onChanged: (v) => row['unit_name_en'] = v,
                    decoration: const InputDecoration(isDense: true, hintText: 'Unit name'),
                  ))),
                  DataCell(Checkbox(
                    shape: const CircleBorder(), visualDensity: VisualDensity.compact, materialTapTargetSize: MaterialTapTargetSize.shrinkWrap, value: row['is_active'] == true,
                    onChanged: !_editMode ? null : (v) => setState(() => row['is_active'] = v ?? false),
                  )),
                  DataCell(IconButton(
                    tooltip: 'حذف الوحدة المحددة', visualDensity: VisualDensity.compact, constraints: const BoxConstraints.tightFor(width: 32, height: 32), padding: EdgeInsets.zero, onPressed: () { setState(() => _selectedId = key); _removeSelected(); },
                    icon: const Icon(Icons.delete_forever, color: Colors.red),
                  )),
                ],
              );
            }).toList(),
          ),
        )),
      ),
    ]),
  );
}
).firstMatch(b);
    if (x != null && y != null && x.group(1) == y.group(1)) return int.parse(x.group(2)!).compareTo(int.parse(y.group(2)!));
    return a.compareTo(b);
  }
  List<Map<String, dynamic>> get _activityRows {
    final rows = _rows.where((r) => _activityCode.isEmpty || _s(r['_filter_activity_code'] ?? r['activity_code']) == _activityCode).toList();
    rows.sort((a,b) { final x=_compareCodes(_s(a['activity_code']),_s(b['activity_code'])); return x != 0 ? x : _compareCodes(_s(a['unit_code']),_s(b['unit_code'])); });
    return rows;
  }

  String _activityName(String code) {
    for (final activity in _activities) {
      if (_s(activity['code']) == code) return _s(activity['name']);
    }
    return code;
  }

  @override
  void initState() {
    super.initState();
    try { _db = Supabase.instance.client; } catch (_) {}
    _load();
  }

  Future<String> _nextUnitCode(String activityCode) async {
    final db = _db;
    final company = _company;
    if (db == null || company == null || activityCode.isEmpty) return '';
    try {
      final result = await db.from('erp_item_unit_catalog').select('unit_code')
          .eq('company_id', company).eq('activity_code', activityCode);
      var maxSerial = 0;
      void inspect(dynamic value) {
        final code = _s(value);
        if (!code.startsWith(activityCode)) return;
        final suffix = code.substring(activityCode.length);
        final serial = int.tryParse(suffix);
        if (serial != null && suffix.length == 4 && serial > maxSerial) {
          maxSerial = serial;
        }
      }
      for (final value in result as List) {
        inspect(value['unit_code']);
      }
      for (final row in _rows) {
        if (_s(row['activity_code']) == activityCode) inspect(row['unit_code']);
      }
      if (maxSerial >= 9999) throw StateError('انتهى تسلسل أكواد وحدات هذا النشاط.');
      return activityCode + (maxSerial + 1).toString().padLeft(4, '0');
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذر معاينة كود الوحدة: ' + e.toString());
      return '';
    }
  }

  Future<void> _load() async {
    final db = _db;
    if (db == null) { if (mounted) setState(() { _loading = false; _message = 'اتصال قاعدة البيانات غير متاح.'; }); return; }
    if (mounted) setState(() { _loading = true; _message = null; });
    try {
      var company = (widget.companyId ?? '').trim();
      final uid = db.auth.currentUser?.id;
      if (uid != null) {
        final memberships = await db.from('erp_company_members').select('company_id')
          .eq('user_id', uid).eq('is_active', true).order('created_at');
        final ids = (memberships as List).map((e) => _s(e['company_id'])).toList();
        if (company.isEmpty || !ids.contains(company)) company = ids.isEmpty ? '' : ids.first;
      }
      if (company.isEmpty) throw StateError('لا توجد شركة نشطة مرتبطة بالمستخدم.');
      final results = await Future.wait([
        db.from('activity_types').select('code,name').eq('is_active', true).order('sort_order'),
        db.from('erp_item_unit_catalog')
          .select('id,company_id,activity_code,unit_code,unit_name_ar,unit_name_en,is_active')
          .eq('company_id', company).order('activity_code').order('unit_code'),
      ]);
      if (!mounted) return;
      final activityRows = (results[0] as List).map((e) => Map<String, dynamic>.from(e)).toList();
      setState(() {
        _company = company;
        _activities = activityRows;
        if (_activityCode.isNotEmpty && !_activities.any((a) => _s(a['code']) == _activityCode)) {
          _activityCode = '';
        }
        _rows = (results[1] as List).map((e) {
          final row = Map<String, dynamic>.from(e);
          row['_filter_activity_code'] = _s(row['activity_code']);
          return row;
        }).toList();
        _selectedId = null;
        _editMode = false;
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() { _loading = false; _message = 'تعذر تحميل وحدات الأصناف: $e'; });
    }
  }

  Future<void> _add() async {
    final activityCode = _activityCode.isNotEmpty ? _activityCode : (_activities.isEmpty ? '' : _s(_activities.first['code']));
    if (activityCode.isEmpty) { setState(() => _message = 'لا توجد أنشطة نشطة لإضافة وحدة.'); return; }
    final previewCode = await _nextUnitCode(activityCode);
    if (!mounted) return;
    if (previewCode.isEmpty) {
      setState(() => _message = 'تعذر توليد كود الوحدة؛ لم تتم إضافة صف غير صالح.');
      return;
    }
    setState(() {
      _editMode = true;
      final row = <String, dynamic>{
        'id': null, 'company_id': _company, 'activity_code': activityCode,
        '_filter_activity_code': _activityCode.isEmpty ? activityCode : _activityCode,
        'unit_code': previewCode, 'unit_name_ar': '', 'unit_name_en': '',
        'is_active': true, '_draft': true,
      };
      _rows.add(row);
      _selectedId = _s(row['unit_code']);
      _message = 'معاينة الكود القادم: $previewCode. يُعتمد الكود النهائي عند الحفظ من قاعدة البيانات.';
    });
  }

  Future<void> _changeRowActivity(Map<String, dynamic> row, String? activityCode) async {
    if (activityCode == null || activityCode.isEmpty ||
        activityCode == _s(row['activity_code'])) return;
    final nextCode = await _nextUnitCode(activityCode);
    if (!mounted || nextCode.isEmpty) return;
    setState(() {
      row['activity_code'] = activityCode;
      row['unit_code'] = nextCode;
      _message = 'تم تغيير النشاط المرتبط وتوليد كود مشتق منه. احفظ لاعتماد التغيير.';
    });
  }

  Future<void> _save() async {
    final db = _db; final company = _company;
    if (db == null || company == null) return;
    final current = _activityRows;
    for (final row in current) {
      if (_s(row['unit_name_ar']).trim().isEmpty) {
        setState(() => _message = 'الاسم العربي مطلوب لكل وحدة قبل الحفظ.');
        return;
      }
    }
    setState(() { _saving = true; _message = null; });
    try {
      for (final row in current) {
        final payload = <String, dynamic>{
          'company_id': company, 'activity_code': _s(row['activity_code']),
          'unit_code': _s(row['unit_code']),
          'unit_name_ar': _s(row['unit_name_ar']).trim(),
          'unit_name_en': _s(row['unit_name_en']).trim().isEmpty ? null : _s(row['unit_name_en']).trim(),
          'is_active': row['is_active'] == true,
        };
        if (_s(row['id']).isNotEmpty) {
          await db.from('erp_item_unit_catalog').update(payload).eq('id', row['id']).eq('company_id', company);
        } else {
          await db.from('erp_item_unit_catalog').insert(payload);
        }
      }
      await _load();
      if (mounted) setState(() => _message = 'تم حفظ وحدات النشاط في قاعدة البيانات بنجاح.');
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذر الحفظ: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _removeSelected() async {
    final selected = _activityRows.where((r) =>
      _s(r['id']) == (_selectedId ?? '') || _s(r['unit_code']) == (_selectedId ?? '')).toList();
    if (selected.isEmpty) { setState(() => _message = 'حدد الوحدة المراد حذفها أولاً من الجدول.'); return; }
    final row = selected.first;
    final yes = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('تأكيد حذف الوحدة'),
      content: Text('هل تريد حذف الوحدة «${_s(row['unit_name_ar'])}» — ${_s(row['unit_code'])}؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('لا')),
        FilledButton(style: FilledButton.styleFrom(backgroundColor: Colors.red),
          onPressed: () => Navigator.pop(context, true), child: const Text('نعم، احذف')),
      ],
    ));
    if (yes != true) return;
    try {
      if (_s(row['id']).isNotEmpty) {
        await _db!.from('erp_item_unit_catalog').delete().eq('id', row['id']).eq('company_id', _company!);
      }
      if (mounted) setState(() {
        _rows.remove(row); _selectedId = null;
        _message = 'تم حذف الوحدة.';
      });
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذر حذف الوحدة: $e');
    }
  }

  void _preview() {
    final rows = _activityRows;
    showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('معاينة وحدات الأنشطة'),
      content: SizedBox(width: 760, child: SingleChildScrollView(child: ErpStandardDataTable(
        columns: const [DataColumn(label: Text('النشاط المرتبط')), DataColumn(label: Text('الكود')), DataColumn(label: Text('الوحدة عربي')), DataColumn(label: Text('English')), DataColumn(label: Text('الحالة'))],
        rows: rows.map((r) => DataRow(cells: [
          DataCell(Text(_activityName(_s(r['activity_code'])))),
          DataCell(Text(_s(r['unit_code']))), DataCell(Text(_s(r['unit_name_ar']))),
          DataCell(Text(_s(r['unit_name_en']))), DataCell(Text(r['is_active'] == true ? 'نشط' : 'غير نشط')),
        ])).toList(),
      ))),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق'))],
    ));
  }

  Future<void> _exportExcel() async {
    try {
      final book = excel.Excel.createExcel();
      final sheet = book['وحدات الأصناف'];
      sheet.appendRow([excel.TextCellValue('م'), excel.TextCellValue('النشاط المرتبط'), excel.TextCellValue('كود الوحدة'), excel.TextCellValue('اسم الوحدة عربي'), excel.TextCellValue('اسم الوحدة إنجليزي'), excel.TextCellValue('الحالة')]);
      final rows = _activityRows;
      for (var i = 0; i < rows.length; i++) {
        final r = rows[i];
        sheet.appendRow([
          excel.IntCellValue(i + 1), excel.TextCellValue(_activityName(_s(r['activity_code']))),
          excel.TextCellValue(_s(r['unit_code'])),
          excel.TextCellValue(_s(r['unit_name_ar'])), excel.TextCellValue(_s(r['unit_name_en'])),
          excel.TextCellValue(r['is_active'] == true ? 'نشط' : 'غير نشط'),
        ]);
      }
      final bytes = book.encode();
      if (bytes == null || bytes.isEmpty) throw StateError('تعذر إنشاء ملف Excel.');
      await FileSaver.instance.saveFile(
        name: 'silsila_item_units_${DateTime.now().millisecondsSinceEpoch}',
        bytes: Uint8List.fromList(bytes), fileExtension: 'xlsx', mimeType: MimeType.microsoftExcel,
      );
      if (mounted) setState(() => _message = 'تم تصدير وحدات النشاط إلى Excel.');
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذر تصدير Excel: $e');
    }
  }

  Future<Uint8List> _pdfBytes() async {
    final font = pw.Font.ttf(await rootBundle.load('assets/fonts/Tajawal.ttf'));
    final doc = pw.Document();
    final rows = _activityRows;
    doc.addPage(pw.MultiPage(header: ErpPrintSupport.header, footer: ErpPrintSupport.footer, textDirection: pw.TextDirection.rtl, 
      theme: pw.ThemeData.withFont(base: font, bold: font),
      pageFormat: PdfPageFormat.a4.landscape,
      build: (_) => [
        ErpPrintSupport.text('وحدات الأصناف', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 10),
        pw.TableHelper.fromTextArray(
          headers: const ['م', 'النشاط المرتبط', 'كود الوحدة', 'اسم الوحدة عربي', 'اسم الوحدة إنجليزي', 'الحالة'],
          data: ErpPrintSupport.normalizeTable(rows.asMap().entries.map((e) => [
            e.key + 1, _activityName(_s(e.value['activity_code'])),
            _s(e.value['unit_code']), _s(e.value['unit_name_ar']),
            _s(e.value['unit_name_en']), e.value['is_active'] == true ? 'نشط' : 'غير نشط',
          ]).toList()),
        ),
      ],
    ));
    return doc.save();
  }

  Future<void> _printPdf() async {
    try {
      await Printing.layoutPdf(onLayout: (_) => _pdfBytes());
      if (mounted) setState(() => _message = 'تم فتح معاينة الطباعة.');
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذرت الطباعة: $e');
    }
  }

  Future<void> _sharePdf() async {
    try {
      await Printing.sharePdf(bytes: await _pdfBytes(), filename: 'silsila_item_units.pdf');
      if (mounted) setState(() => _message = 'تم تجهيز ملف PDF.');
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذر إنشاء PDF: $e');
    }
  }

  Widget _task(String label, IconData icon, Color color, VoidCallback? action) =>
    ErpQuickTaskButton(label: label, icon: icon, onPressed: action, fallbackColor: color, compact: true);

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Card(color: _purple, child: Padding(padding: const EdgeInsets.all(12), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('وحدات الأصناف', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(itemHeight: 48,
            value: _activityCode,
            decoration: const InputDecoration(labelText: 'تصفية حسب النشاط', filled: true, fillColor: Colors.white),
            items: [
              const DropdownMenuItem(value: '', child: Text('كل الأنشطة')),
              ..._activities.map((a) => DropdownMenuItem(value: _s(a['code']), child: Text(_s(a['name'])))),
            ],
            onChanged: _loading || _saving ? null : (value) => setState(() { _activityCode = value ?? ''; _selectedId = null; _message = null; }),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
            _task('تحديث', Icons.refresh, Colors.blue, _loading || _saving ? null : _load),
            _task('إضافة', Icons.add, Colors.green, _saving ? null : _add),
            _task('حفظ', Icons.save, _orange, _saving || !_editMode ? null : _save),
            _task('تعديل', Icons.edit, Colors.orange, _saving || _activityRows.isEmpty ? null : () => setState(() { _editMode = true; _message = 'وضع التعديل مفعل. عدّل البيانات ثم اضغط حفظ.'; })),
            _task('حذف', Icons.delete_outline, Colors.red, _saving ? null : _removeSelected),
            _task('معاينة', Icons.visibility, const Color(0xFF6E2BA6), _preview),
            _task('طباعة', Icons.print, Colors.pink, _printPdf),
            _task('Excel', Icons.file_download, Colors.green, _exportExcel),
            _task('PDF', Icons.picture_as_pdf, Colors.red, _sharePdf),
          ])),
        ],
      ))),
      if (_message != null) Padding(padding: const EdgeInsets.all(8), child: Text(_message!, style: TextStyle(
        color: _message!.contains('تعذر') || _message!.contains('مطلوب') || _message!.contains('مكرر') ? Colors.red : _purple,
        fontWeight: FontWeight.w700,
      ))),
      if (_loading || _saving) const LinearProgressIndicator(),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), child: Text(
        'عدد الوحدات: ${_activityRows.length} • ${_activityCode.isEmpty ? 'كل الأنشطة' : _activityName(_activityCode)} • ${_editMode ? 'وضع التعديل' : 'عرض فقط'} • كود الوحدة يرث كود النشاط',
        style: const TextStyle(fontWeight: FontWeight.w800),
      )),
      Expanded(child: _activityRows.isEmpty
        ? const Center(child: Text('لا توجد وحدات مسجلة لهذا النشاط. اضغط إضافة لإنشاء أول وحدة.'))
        : SingleChildScrollView(scrollDirection: Axis.horizontal, child: SingleChildScrollView(
          child: ErpStandardDataTable(
            headingColor: const Color(0xFFF5EFFB),
            showCheckboxColumn: false,
            columns: const [
              DataColumn(label: Text('م')),
              DataColumn(label: Text('النشاط المرتبط')),
              DataColumn(label: Text('كود الوحدة')),
              DataColumn(label: Text('اسم الوحدة عربي')),
              DataColumn(label: Text('اسم الوحدة إنجليزي')),
              DataColumn(label: Text('نشط / غير نشط')),
              DataColumn(label: Text('حذف')),
            ],
            rows: _activityRows.asMap().entries.map((entry) {
              final row = entry.value;
              final key = _s(row['id']).isNotEmpty ? _s(row['id']) : _s(row['unit_code']);
              final selected = key == _selectedId;
              return DataRow(
                selected: selected,
                onSelectChanged: (_) => setState(() => _selectedId = key),
                color: selected ? WidgetStateProperty.all(const Color(0xFFF5EFFB)) : null,
                cells: [
                  DataCell(Text('${entry.key + 1}')),
                  DataCell(SizedBox(width: 190, child: DropdownButtonFormField<String>(
                    value: _activities.any((a) => _s(a['code']) == _s(row['activity_code'])) ? _s(row['activity_code']) : null,
                    isExpanded: true,
                    decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8)),
                    items: _activities.map((a) => DropdownMenuItem(value: _s(a['code']), child: Text(_s(a['name']), overflow: TextOverflow.ellipsis))).toList(),
                    onChanged: !_editMode || _saving ? null : (value) => _changeRowActivity(row, value),
                  ))),
                  DataCell(SizedBox(width: 115, child: TextFormField(
      textAlignVertical: TextAlignVertical.center,
                    key: ValueKey('unit-code-$key'), initialValue: _s(row['unit_code']), readOnly: true,
                    decoration: const InputDecoration(isDense: true, filled: true, fillColor: Color(0xFFF7F7F7)),
                  ))),
                  DataCell(SizedBox(width: 180, child: TextFormField(
      textAlignVertical: TextAlignVertical.center,
                    key: ValueKey('unit-ar-$key'), initialValue: _s(row['unit_name_ar']), readOnly: !_editMode,
                    onChanged: (v) => row['unit_name_ar'] = v,
                    decoration: const InputDecoration(isDense: true, hintText: 'اسم الوحدة'),
                  ))),
                  DataCell(SizedBox(width: 180, child: TextFormField(
      textAlignVertical: TextAlignVertical.center,
                    key: ValueKey('unit-en-$key'), initialValue: _s(row['unit_name_en']), readOnly: !_editMode,
                    onChanged: (v) => row['unit_name_en'] = v,
                    decoration: const InputDecoration(isDense: true, hintText: 'Unit name'),
                  ))),
                  DataCell(Checkbox(
                    shape: const CircleBorder(), visualDensity: VisualDensity.compact, materialTapTargetSize: MaterialTapTargetSize.shrinkWrap, value: row['is_active'] == true,
                    onChanged: !_editMode ? null : (v) => setState(() => row['is_active'] = v ?? false),
                  )),
                  DataCell(IconButton(
                    tooltip: 'حذف الوحدة المحددة', visualDensity: VisualDensity.compact, constraints: const BoxConstraints.tightFor(width: 32, height: 32), padding: EdgeInsets.zero, onPressed: () { setState(() => _selectedId = key); _removeSelected(); },
                    icon: const Icon(Icons.delete_forever, color: Colors.red),
                  )),
                ],
              );
            }).toList(),
          ),
        )),
      ),
    ]),
  );
}
