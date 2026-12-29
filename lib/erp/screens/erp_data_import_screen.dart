import 'dart:convert';
import 'dart:typed_data';

import 'package:excel/excel.dart' as xls;
import 'package:file_picker/file_picker.dart';
import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';

import '../services/erp_master_data_service.dart';
import '../services/erp_menu_catalog.dart';

const _importPurple = Color(0xFF3E007D);
const _importOrange = Color(0xFFFFA015);

class ErpDataImportScreen extends StatefulWidget {
  const ErpDataImportScreen({super.key, required this.companyId});
  final String? companyId;

  @override
  State<ErpDataImportScreen> createState() => _ErpDataImportScreenState();
}

class _ErpDataImportScreenState extends State<ErpDataImportScreen> {
  final _service = ErpMasterDataService();
  String _module = 'الكل';
  String? _screen;
  bool _busy = false;
  String _status = 'اختر القائمة الرئيسية ثم شاشة البيانات الأساسية.';
  String? _fileName;
  List<List<String>> _rows = [];
  int _successCount = 0;
  int _errorCount = 0;

  static const Map<String, List<String>> _fields = {
    'بيانات الموردين': ['اسم المورد', 'رقم الهاتف', 'واتساب', 'البريد الإلكتروني', 'العنوان', 'المحافظة', 'المركز أو الحي', 'حد الائتمان', 'الرصيد الافتتاحي', 'نشط'],
    'بيانات العملاء': ['اسم العميل', 'رقم الهاتف', 'واتساب', 'البريد الإلكتروني', 'العنوان', 'المحافظة', 'المركز أو الحي', 'حد الائتمان', 'الرصيد الافتتاحي', 'نشط'],
    'دليل الأصناف': ['اسم الصنف', 'كود الفئة', 'الباركود', 'الوحدة الكبرى', 'سعر الشراء', 'سعر البيع', 'حد إعادة الطلب', 'تتبع الصلاحية', 'نشط', 'العدد داخل الوحدة الكبرى', 'الوحدة الوسطى', 'العدد داخل الوحدة الوسطى', 'الوحدة الصغرى'],
    'فئات الأصناف': ['اسم الفئة', 'معرف الفئة الرئيسية', 'نشط'],
  };

  Map<String, List<String>> get _modules {
    final result = <String, List<String>>{};
    for (final entry in ErpMenuCatalog.modules.entries) {
      final screens = entry.value['بيانات أساسية'] ?? const <String>[];
      if (screens.isNotEmpty) result[entry.key] = screens;
    }
    return result;
  }

  List<String> get _availableScreens {
    if (_module == 'الكل') {
      return _modules.values.expand((items) => items).toSet().toList();
    }
    return _modules[_module] ?? const [];
  }

  List<String> get _columns => _fields[_screen] ?? const ['الكود', 'الاسم', 'الوصف', 'نشط'];

  @override
  void initState() {
    super.initState();
    _screen = _availableScreens.isEmpty ? null : _availableScreens.first;
  }

  void _chooseModule(String value) {
    setState(() {
      _module = value;
      final screens = _availableScreens;
      _screen = screens.isEmpty ? null : screens.first;
      _rows = [];
      _fileName = null;
      _status = 'تم اختيار $value. اختر شاشة البيانات المطلوبة.';
    });
  }

  void _chooseScreen(String value) {
    setState(() {
      _screen = value;
      _rows = [];
      _fileName = null;
      _status = 'الشاشة المحددة: $value. يمكنك تنزيل قالبها أو تحميل ملف بيانات.';
    });
  }

  Future<void> _downloadTemplate() async {
    final screen = _screen;
    if (screen == null) return;
    setState(() => _busy = true);
    try {
      final book = xls.Excel.createExcel();
      final sheet = book['قالب الاستيراد'];
      sheet.appendRow(_columns.map((v) => xls.TextCellValue(v)).toList());
      sheet.appendRow(_columns.map((_) => xls.TextCellValue('')).toList());
      for (var i = 0; i < _columns.length; i++) {
        sheet.setColumnWidth(i, 22);
      }
      final bytes = book.encode();
      if (bytes == null) throw Exception('تعذر إنشاء ملف القالب.');
      await FileSaver.instance.saveFile(
        name: 'قالب_${screen.replaceAll(' ', '_')}',
        bytes: Uint8List.fromList(bytes),
        fileExtension: 'xlsx',
        mimeType: MimeType.microsoftExcel,
      );
      if (mounted) setState(() => _status = 'تم تنزيل قالب $screen. املأ البيانات دون تغيير ترتيب الأعمدة.');
    } catch (e) {
      if (mounted) setState(() => _status = 'تعذر تنزيل القالب: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadFile() async {
    final screen = _screen;
    if (screen == null) return;
    setState(() => _busy = true);
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx', 'csv'],
        withData: true,
      );
      if (picked == null || picked.files.single.bytes == null) return;
      final file = picked.files.single;
      final bytes = file.bytes!;
      List<List<String>> parsed;
      if (file.extension?.toLowerCase() == 'csv') {
        final raw = utf8.decode(bytes, allowMalformed: true);
        parsed = raw.split(RegExp(r'\r?\n')).where((line) => line.trim().isNotEmpty)
            .map((line) => line.split(',').map((cell) => cell.trim().replaceAll('"', '')).toList())
            .toList();
      } else {
        final book = xls.Excel.decodeBytes(bytes);
        final sheet = book.tables.values.firstOrNull;
        if (sheet == null) throw Exception('الملف لا يحتوي على ورقة بيانات.');
        parsed = sheet.rows.map((row) => row.map((cell) => cell?.value?.toString() ?? '').toList()).toList();
      }
      if (parsed.length < 2) throw Exception('يجب أن يحتوي الملف على صف عناوين وصف بيانات واحد على الأقل.');
      final minimumColumns = screen == 'دليل الأصناف' ? 9 : _columns.length;
      if (parsed.first.length < minimumColumns) throw Exception('عدد الأعمدة أقل من عدد أعمدة قالب هذه الشاشة.');
      setState(() {
        _rows = parsed.skip(1).where((row) => row.any((v) => v.trim().isNotEmpty)).toList();
        _fileName = file.name;
        _status = 'تم تحميل ${_rows.length} صف من الملف. راجع المعاينة قبل تنفيذ الاستيراد.';
      });
    } catch (e) {
      if (mounted) setState(() => _status = 'تعذر قراءة الملف: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _cell(List<String> row, int index) =>
      index < row.length ? row[index].trim() : '';

  bool _yes(String value, {bool fallback = true}) {
    final v = value.trim().toLowerCase();
    if (const ['0', 'false', 'no', 'لا', 'غير نشط'].contains(v)) return false;
    if (const ['1', 'true', 'yes', 'نعم', 'نشط'].contains(v)) return true;
    return fallback;
  }

  Future<void> _executeImport() async {
    final company = (widget.companyId ?? '').trim();
    final screen = _screen;
    if (company.isEmpty) {
      setState(() => _status = 'لا يمكن الاستيراد قبل تحديد الشركة الحالية.');
      return;
    }
    if (screen == null || _rows.isEmpty) {
      setState(() => _status = 'حمّل ملفًا يحتوي على بيانات قبل تنفيذ الاستيراد.');
      return;
    }
    if (!_fields.containsKey(screen)) {
      setState(() => _status = 'قالب هذه الشاشة متاح، لكن ربط الاستيراد الفعلي بجدولها لم يُعتمد بعد. لم يتم تعديل أي بيانات.');
      return;
    }
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تأكيد تنفيذ الاستيراد'),
        content: Text('سيتم استيراد ${_rows.length} صف إلى شاشة $screen داخل الشركة الحالية. سيتم تجاوز الصفوف غير الصالحة مع تسجيل عددها.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('رجوع')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('تنفيذ الاستيراد')),
        ],
      ),
    );
    if (confirm != true) return;
    setState(() { _busy = true; _successCount = 0; _errorCount = 0; });
    try {
      final errorDetails = <String>[];
      for (var rowIndex = 0; rowIndex < _rows.length; rowIndex++) {
        final row = _rows[rowIndex];
        try {
          if (screen == 'بيانات الموردين' || screen == 'بيانات العملاء') {
            final name = _cell(row, 0);
            if (name.isEmpty) throw Exception('اسم الطرف مطلوب');
            await _service.saveParty(
              companyId: company,
              name: name,
              kind: screen == 'بيانات الموردين' ? 'supplier' : 'customer',
              phone: _cell(row, 1),
              whatsapp: _cell(row, 2),
              email: _cell(row, 3),
              address: _cell(row, 4),
              governorate: _cell(row, 5),
              district: _cell(row, 6),
              creditLimit: num.tryParse(_cell(row, 7)) ?? 0,
              openingBalance: num.tryParse(_cell(row, 8)) ?? 0,
              isActive: _yes(_cell(row, 9)),
            );
          } else if (screen == 'دليل الأصناف') {
            final name = _cell(row, 0);
            if (name.isEmpty) throw Exception('اسم الصنف مطلوب');
            final majorCountText = _cell(row, 9);
            final middleCountText = _cell(row, 11);
            final majorCount = majorCountText.isEmpty ? null : num.tryParse(majorCountText);
            final middleCount = middleCountText.isEmpty ? null : num.tryParse(middleCountText);
            if (majorCountText.isNotEmpty && majorCount == null) throw Exception('العدد داخل الوحدة الكبرى ليس رقمًا صالحًا.');
            if (middleCountText.isNotEmpty && middleCount == null) throw Exception('العدد داخل الوحدة الوسطى ليس رقمًا صالحًا.');
            await _service.saveItem(
              companyId: company,
              name: name,
              categoryId: _cell(row, 1),
              barcode: _cell(row, 2),
              baseUnit: _cell(row, 3),
              purchasePrice: num.tryParse(_cell(row, 4)) ?? 0,
              salePrice: num.tryParse(_cell(row, 5)) ?? 0,
              reorderLevel: num.tryParse(_cell(row, 6)) ?? 0,
              expiryTracking: _yes(_cell(row, 7), fallback: false),
              isActive: _yes(_cell(row, 8)),
              majorInnerQuantity: majorCount,
              middleUnit: _cell(row, 10),
              middleInnerQuantity: middleCount,
              minorUnit: _cell(row, 12),
            );
          } else if (screen == 'فئات الأصناف') {
            final name = _cell(row, 0);
            if (name.isEmpty) throw Exception('اسم الفئة مطلوب');
            await _service.saveItemCategory(
              companyId: company,
              name: name,
              parentId: _cell(row, 1).isEmpty ? null : _cell(row, 1),
              isActive: _yes(_cell(row, 2)),
            );
          }
          _successCount++;
        } catch (error) {
          _errorCount++;
          if (errorDetails.length < 8) {
            errorDetails.add('صف ${rowIndex + 2}: ${error.toString().replaceFirst('Exception: ', '')}');
          }
        }
      }
      final details = errorDetails.isEmpty ? '' : '\\nأول الأخطاء:\\n${errorDetails.join('\\n')}';
      if (mounted) setState(() => _status = 'انتهى الاستيراد: تم حفظ $_successCount صف، وتعذر حفظ $_errorCount صف. لم تُحذف أو تُعدّل سجلات سابقة.' + details);
    } catch (e) {
      if (mounted) setState(() => _status = 'توقف الاستيراد بسبب خطأ: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _actionButton(String label, IconData icon, VoidCallback? action, {bool primary = false}) {
    return SizedBox(
      width: 190,
      child: primary
          ? FilledButton.icon(onPressed: _busy ? null : action, icon: Icon(icon, size: 18), label: Text(label))
          : OutlinedButton.icon(onPressed: _busy ? null : action, icon: Icon(icon, size: 18), label: Text(label)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final modules = ['الكل', ..._modules.keys];
    final screens = _availableScreens;
    final active = _screen != null && screens.contains(_screen) ? _screen! : (screens.isEmpty ? '' : screens.first);
    final supported = _fields.containsKey(active);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Column(
        children: [
          Container(
            color: _importPurple,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: const Row(children: [
              Icon(Icons.file_upload_outlined, color: Colors.white, size: 25),
              SizedBox(width: 10),
              Expanded(child: Text('استيراد بيانات', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800))),
            ]),
          ),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 190,
                  color: const Color(0xFFF4EFF9),
                  padding: const EdgeInsets.all(8),
                  child: ListView(
                    children: [
                      const Padding(
                        padding: EdgeInsets.all(8),
                        child: Text('القوائم الرئيسية', style: TextStyle(color: _importPurple, fontWeight: FontWeight.w900)),
                      ),
                      for (final module in modules)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: ListTile(
                            dense: true,
                            selected: _module == module,
                            selectedTileColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            leading: Icon(module == 'الكل' ? Icons.apps : Icons.folder_outlined, color: _module == module ? _importOrange : _importPurple, size: 19),
                            title: Text(module, style: TextStyle(fontSize: 12, fontWeight: _module == module ? FontWeight.w900 : FontWeight.w600)),
                            onTap: () => _chooseModule(module),
                          ),
                        ),
                    ],
                  ),
                ),
                const VerticalDivider(width: 1),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        color: Colors.white,
                        padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
                        child: SizedBox(
                          height: 112,
                          child: SingleChildScrollView(
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final screen in screens)
                                  ChoiceChip(
                                    label: Text(screen, style: const TextStyle(fontSize: 11)),
                                    selected: active == screen,
                                    selectedColor: const Color(0xFFEDE2F7),
                                    onSelected: (_) => _chooseScreen(screen),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Expanded(child: Text(active.isEmpty ? 'اختر شاشة بيانات' : active, style: const TextStyle(fontSize: 17, color: _importPurple, fontWeight: FontWeight.w900))),
                            if (_fileName != null) Flexible(child: Text(_fileName!, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11))),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _actionButton('تنزيل قالب', Icons.download, _screen == null ? null : _downloadTemplate),
                            const SizedBox(height: 6),
                            _actionButton('تحميل بيانات', Icons.upload_file, _screen == null ? null : _loadFile),
                            const SizedBox(height: 6),
                            _actionButton('تنفيذ استيراد', Icons.play_arrow, _rows.isEmpty ? null : _executeImport, primary: true),
                          ],
                        ),
                      ),
                      if (_busy) const Padding(padding: EdgeInsets.all(10), child: LinearProgressIndicator()),
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(_status, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      ),
                      if (!supported && active.isNotEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 12),
                          child: Text('يمكن تنزيل القالب وتحميل الملف لهذه الشاشة. تنفيذ الاستيراد الفعلي يحتاج تعريف حقول وربط هذه الشاشة بجدولها قبل السماح بالكتابة.', style: TextStyle(color: Colors.deepOrange, fontSize: 12)),
                        ),
                      Expanded(
                        child: _rows.isEmpty
                            ? const Center(child: Text('معاينة البيانات المحمّلة ستظهر هنا.'))
                            : SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: SingleChildScrollView(
                                  child: DataTable(
                                    headingRowColor: WidgetStateProperty.all(const Color(0xFFF4EFF9)),
                                    columns: [
                                      const DataColumn(label: Text('م')),
                                      for (final column in _columns) DataColumn(label: Text(column)),
                                    ],
                                    rows: [
                                      for (var i = 0; i < _rows.length && i < 300; i++)
                                        DataRow(cells: [
                                          DataCell(Text('${i + 1}')),
                                          for (var j = 0; j < _columns.length; j++) DataCell(Text(_cell(_rows[i], j))),
                                        ]),
                                    ],
                                  ),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
