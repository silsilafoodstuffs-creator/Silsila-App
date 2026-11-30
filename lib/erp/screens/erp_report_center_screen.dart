import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:excel/excel.dart' as excel;
import 'package:file_saver/file_saver.dart';
import '../widgets/erp_center_toast.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Read-only report viewer for ERP reports that do not yet have a dedicated
/// calculation-specific report implementation. It reads tenant-scoped source
/// records and never writes to operational tables.
class ErpReportCenterScreen extends StatefulWidget {
  const ErpReportCenterScreen({
    super.key,
    required this.companyId,
    required this.reportName,
  });

  final String? companyId;
  final String reportName;

  @override
  State<ErpReportCenterScreen> createState() => _ErpReportCenterScreenState();
}

class _ErpReportCenterScreenState extends State<ErpReportCenterScreen> {
  bool _loading = false;
  bool _loadingMore = false;
  bool _hasMore = false;
  static const int _pageSize = 100;
  int _pageIndex = 0;
  final TextEditingController _pageJumpController = TextEditingController();
  String? _error;
  String? _warning;
  String? _sourceTable;
  List<String> _activeSourceTables = <String>[];
  final Map<String, int> _sourceOffsets = <String, int>{};
  final Set<String> _sourceHasMore = <String>{};
  List<Map<String, dynamic>> _rows = <Map<String, dynamic>>[];
  String _search = '';

  // Only real, company-scoped tables are listed here. Reports without a
  // trustworthy source stay explicitly unavailable instead of querying
  // guessed legacy table names and appearing as empty/valid reports.
  static const Map<String, List<String>> _sources = <String, List<String>>{
    'تقرير المستخدمين': <String>['erp_users'],
    'تقرير نشاط النظام': <String>['erp_app_activity_log'],
    'تقرير التطبيقات': <String>['erp_managed_apps'],
    'تقرير الصلاحيات': <String>['erp_user_permissions', 'erp_user_permission_matrix'],
    'تقرير تغييرات الإعدادات': <String>['erp_app_activity_log'],
    'ميزان المراجعة': <String>['erp_journal_entries'],
    'الأستاذ العام': <String>['erp_journal_entries'],
    'قائمة الدخل': <String>['erp_journal_entries'],
    'الميزانية العمومية': <String>['erp_journal_entries'],
    'حركة حساب': <String>['erp_journal_entries'],
    'أرصدة الخزائن': <String>['erp_cashboxes'],
    'كشف حساب خزينة': <String>['erp_cash_vouchers'],
    'كشف حساب بنك': <String>['erp_cash_vouchers'],
    'مؤشرات الأداء الرئيسية': <String>['erp_sales_documents', 'erp_purchase_documents'],
    'التدفقات النقدية': <String>['erp_cash_vouchers'],
    'تحليل الربحية': <String>['erp_sales_documents'],
    'حركة المبيعات والمخزون': <String>['erp_inventory_movements'],
    'أداء الفروع': <String>['erp_branches'],
    'أرباح وخسائر الفروع': <String>['erp_sales_documents'],
    'حركة التحويلات': <String>['erp_inventory_movements'],
    'الأصناف الراكدة': <String>['erp_v_inventory_slow_moving_items'],
    'الأصناف قاربت على النفاد': <String>['erp_v_inventory_low_stock_items'],
    'تنبيهات إعادة الطلب': <String>['erp_v_inventory_low_stock_items'],
    'كارت الصنف': <String>['erp_inventory_movements'],
    'الجرد والفروق': <String>['erp_stocktakes', 'erp_stocktake_lines'],
    'تواريخ الصلاحية': <String>['erp_inventory_movements'],
    'تنبيهات قرب انتهاء الصلاحية': <String>['erp_inventory_movements'],
    'أرصدة التشغيلات': <String>['erp_inventory_movements'],
    'تحليل المشتريات': <String>['erp_purchase_documents'],
    
    'أعمار ديون الموردين': <String>['erp_purchase_documents'],
    'أرصدة الموردين': <String>['erp_purchase_documents'],
    'أداء الموردين': <String>['erp_purchase_documents'],
    'الموردون حسب النشاط': <String>['erp_parties'],
    'المبيعات اليومية': <String>['erp_sales_documents'],
    'ربحية المبيعات': <String>['erp_sales_documents'],
    'مبيعات حسب الفرع': <String>['erp_sales_documents'],
    'أداء المندوبين': <String>['erp_sales_documents', 'erp_sales_representatives'],
    'الطلبات المتأخرة': <String>['erp_sales_documents'],
    'أرصدة العملاء': <String>['erp_sales_documents'],
    'أعمار الديون': <String>['erp_sales_documents'],
    'أفضل العملاء': <String>['erp_sales_documents'],
    'العملاء المتوقفون': <String>['erp_parties'],
    'تحصيلات يومية': <String>['erp_cash_vouchers'],
    'تصفية المندوبين': <String>['erp_cash_vouchers', 'erp_sales_documents'],
    'تحقيق أهداف العملاء': <String>['erp_customer_monthly_goals'],
    'تقرير العمولات المستحقة': <String>['erp_commission_runs', 'erp_commission_plans'],
    'كشف العاملين': <String>['erp_employees'],
    'الحضور والغياب': <String>['erp_attendance_records'],
    'رصيد الإجازات': <String>['erp_leave_requests'],
    'انتهاء العقود': <String>['erp_hr_employee_contracts'],
    'توزيع القوى العاملة': <String>['erp_employees'],
    'تكلفة العمالة حسب الإدارة': <String>['erp_payroll_lines'],
    'تحليل الرواتب': <String>['erp_payroll_runs', 'erp_payroll_lines'],
    'تحليل دوران العمالة': <String>['erp_hr_employee_movements'],
    'ملخص الرواتب': <String>['erp_payroll_runs'],
    'مفردات المرتب': <String>['erp_payroll_lines'],
    'عمولات المندوبين': <String>['erp_commission_runs', 'erp_commission_plans'],
    'أداء العروض': <String>['erp_sales_campaigns', 'erp_sales_campaign_items'],
    'تقارير الفاتورة الإلكترونية': <String>['erp_einvoice_operations'],
  };

  static const Map<String, String> _searchColumns = <String, String>{
    'erp_parties': 'party_name',
    'erp_sales_documents': 'document_number',
    'erp_purchase_documents': 'document_number',
    'erp_inventory_movements': 'notes',
    'erp_branches': 'branch_name',
    'erp_workspace_records': 'record_key',
    'erp_sales_representatives': 'rep_name',
    'erp_cash_vouchers': 'voucher_number',
    'erp_items': 'item_name',
    'erp_v_inventory_slow_moving_items': 'item_name',
    'erp_v_inventory_low_stock_items': 'item_name',
  };

  @override
  void dispose() { _pageJumpController.dispose(); super.dispose(); }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didUpdateWidget(covariant ErpReportCenterScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.companyId != widget.companyId ||
        oldWidget.reportName != widget.reportName) {
      _search = '';
      _load();
    }
  }

  Future<void> _load() async {
    final company = (widget.companyId ?? '').trim();
    if (company.isEmpty) {
      setState(() {
        _loading = false;
        _error = 'لا توجد شركة محددة. افتح بيانات الشركة وسجّل الدخول بحساب لديه عضوية نشطة ثم أعد المحاولة.';
        _warning = null;
        _rows = <Map<String, dynamic>>[];
        _hasMore = false;
        _sourceTable = null;
      });
      return;
    }
    setState(() {
      _loading = true;
      _pageIndex = 0;
      _pageJumpController.clear();
      _error = null;
      _warning = null;
      _rows = <Map<String, dynamic>>[];
      _hasMore = false;
      _sourceTable = null;
      _activeSourceTables = <String>[];
      _sourceOffsets.clear();
      _sourceHasMore.clear();
    });
    final candidates = _sources[widget.reportName] ?? <String>[];
    if (candidates.isEmpty) {
      setState(() {
        _loading = false;
        _error = 'لم يُربط مصدر البيانات الفعلي لهذا التقرير بعد.';
      });
      return;
    }
    Object? lastError;
    final merged = <Map<String, dynamic>>[];
    final loadedTables = <String>[];
    for (final table in candidates) {
      try {
        var query = Supabase.instance.client
            .from(table)
            .select('*')
            .eq('company_id', company);
        final searchColumn = _searchColumns[table];
        final searchTerm = _search.trim();
        if (searchTerm.isNotEmpty && searchColumn != null) {
          query = query.ilike(searchColumn, '%$searchTerm%');
        }
        final raw = await query.range(0, _pageSize - 1);
        final batch = (raw as List)
            .whereType<Map<String, dynamic>>()
            .map((row) => <String, dynamic>{...Map<String, dynamic>.from(row), '_source_table': table})
            .toList();
        loadedTables.add(table);
        _sourceOffsets[table] = batch.length;
        if (batch.length == _pageSize) {
          _sourceHasMore.add(table);
        }
        merged.addAll(batch);
      } catch (error) {
        lastError = error;
      }
    }
    if (!mounted) return;
    if (loadedTables.isEmpty) {
      setState(() {
        _loading = false;
        _rows = <Map<String, dynamic>>[];
        _error = 'تعذر قراءة مصادر التقرير. المصادر التي جرى فحصها: ${candidates.join('، ')}. التفاصيل: $lastError';
      });
      return;
    }
    setState(() {
      _rows = merged;
      _activeSourceTables = loadedTables;
      _hasMore = _sourceHasMore.isNotEmpty;
      _sourceTable = loadedTables.join(' + ');
      _loading = false;
      _error = null;
      _warning = loadedTables.length < candidates.length
          ? 'تم تحميل التقرير جزئيًا فقط. نجح: ${loadedTables.join('، ')}. تعذر تحميل: ${candidates.where((table) => !loadedTables.contains(table)).join('، ')}. راجع صلاحية المصدر أو اتصاله قبل الاعتماد على الأرقام.'
          : null;
    });
  }

  Future<void> _loadMore() async {
    final company = (widget.companyId ?? '').trim();
    if (company.isEmpty || _activeSourceTables.isEmpty || _loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final merged = <Map<String, dynamic>>[];
      final failed = <String>[];
      for (final table in _activeSourceTables.where(_sourceHasMore.contains)) {
        try {
          var query = Supabase.instance.client
              .from(table)
              .select('*')
              .eq('company_id', company);
          final searchColumn = _searchColumns[table];
          final searchTerm = _search.trim();
          if (searchTerm.isNotEmpty && searchColumn != null) {
            query = query.ilike(searchColumn, '%$searchTerm%');
          }
          final offset = _sourceOffsets[table] ?? 0;
          final raw = await query.range(offset, offset + _pageSize - 1);
          final batch = (raw as List)
              .whereType<Map<String, dynamic>>()
              .map((row) => <String, dynamic>{...Map<String, dynamic>.from(row), '_source_table': table})
              .toList();
          merged.addAll(batch);
          _sourceOffsets[table] = offset + batch.length;
          if (batch.length < _pageSize) _sourceHasMore.remove(table);
        } catch (_) {
          failed.add(table);
        }
      }
      if (!mounted) return;
      setState(() {
        _rows = <Map<String, dynamic>>[..._rows, ...merged];
        _hasMore = _sourceHasMore.isNotEmpty;
        _loadingMore = false;
      });
      if (failed.isNotEmpty) {
        ErpCenterToast.show(context, 'تعذر تحميل دفعة من بعض المصادر: ${failed.join('، ')}', isError: true, duration: const Duration(seconds: 3));
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      ErpCenterToast.show(context, 'تعذر تحميل الدفعة التالية: $error', isError: true, duration: const Duration(seconds: 3));
    }
  }

  List<Map<String, dynamic>> get _visibleRows {
    final q = _search.trim().toLowerCase();
    if (q.isEmpty) return _rows;
    return _rows.where((row) => row.values.any((value) =>
        (value ?? '').toString().toLowerCase().contains(q))).toList();
  }

  List<Map<String, dynamic>> get _pageRows {
    final rows = _visibleRows;
    final start = (_pageIndex * _pageSize).clamp(0, rows.length);
    return rows.skip(start).take(_pageSize).toList(growable: false);
  }

  int get _pageCount => (_visibleRows.length / _pageSize).ceil().clamp(1, 999999).toInt();

  Future<void> _nextPage() async {
    if (_pageIndex + 1 < _pageCount) {
      setState(() => _pageIndex++);
      return;
    }
    if (_hasMore && !_loadingMore) {
      final oldCount = _visibleRows.length;
      await _loadMore();
      if (mounted && _visibleRows.length > oldCount) setState(() => _pageIndex++);
    }
  }

  void _goToPage(int requested) {
    if (requested < 1 || requested > _pageCount) {
      ErpCenterToast.show(context, 'رقم الصفحة يجب أن يكون من 1 إلى $_pageCount.', isError: true);
      return;
    }
    setState(() => _pageIndex = requested - 1);
  }

  List<String> get _columns {
    final keys = <String>[];
    for (final row in _visibleRows) {
      for (final key in row.keys) {
        if (key != '_source_table' && !keys.contains(key)) keys.add(key);
      }
    }
    return keys;
  }

  String _csvCell(dynamic value) {
    final text = (value ?? '').toString().replaceAll('"', '""');
    return '"$text"';
  }

  Future<void> _exportExcel() async {
    final rows = _visibleRows;
    final columns = _columns;
    if (rows.isEmpty || columns.isEmpty) {
      ErpCenterToast.show(context, 'لا توجد بيانات تقرير فعلية للتصدير.');
      return;
    }
    try {
      final workbook = excel.Excel.createExcel();
      final sheet = workbook['بيانات التقرير'];
      sheet.appendRow(columns.map((key) => excel.TextCellValue(key)).toList());
      for (final row in rows) {
        sheet.appendRow(columns.map((key) => excel.TextCellValue((row[key] ?? '').toString())).toList());
      }
      final bytes = workbook.encode();
      if (bytes == null || bytes.isEmpty) throw StateError('تعذر إنشاء ملف Excel.');
      await FileSaver.instance.saveFile(
        name: 'silsila_report_${DateTime.now().millisecondsSinceEpoch}',
        bytes: Uint8List.fromList(bytes),
        fileExtension: 'xlsx',
        mimeType: MimeType.microsoftExcel,
      );
      if (mounted) ErpCenterToast.show(context, 'تم تصدير ${rows.length} سجلًا من التقرير إلى Excel.');
    } catch (error) {
      if (mounted) ErpCenterToast.show(context, 'تعذر تصدير التقرير: $error', isError: true);
    }
  }

  Future<void> _copyCsv() async {
    final rows = _visibleRows;
    final cols = _columns;
    if (rows.isEmpty || cols.isEmpty) return;
    final csv = <String>[
      cols.map(_csvCell).join(','),
      ...rows.map((row) => cols.map((col) => _csvCell(row[col])).join(',')),
    ].join('\r\n');
    await Clipboard.setData(ClipboardData(text: csv));
    if (!mounted) return;
    ErpCenterToast.show(context, 'تم نسخ بيانات التقرير بصيغة CSV؛ يمكنك لصقها في Excel.');
  }

  @override
  Widget build(BuildContext context) {
    final rows = _visibleRows;
    final columns = _columns;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  const Icon(Icons.analytics_outlined, color: Color(0xFF3E007D), size: 28),
                  const SizedBox(width: 10),
                  Expanded(child: Text(widget.reportName,
                      style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: Color(0xFF3E007D)))),
                  IconButton(tooltip: 'تحديث', onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh)),
                  IconButton(tooltip: 'نسخ CSV إلى Excel', onPressed: rows.isEmpty ? null : _copyCsv, icon: const Icon(Icons.content_copy_outlined)),
                  FilledButton.icon(onPressed: _loading || rows.isEmpty ? null : _exportExcel, icon: const Icon(Icons.file_download_outlined, size: 17), label: const Text('تصدير Excel')),
                ]),
                const SizedBox(height: 6),
                Text(_sourceTable == null ? 'تقرير مرتبط ببيانات قاعدة البيانات' : 'مصدر البيانات: $_sourceTable • المحمّل: ${_rows.length}${_hasMore ? ' • توجد دفعات أخرى' : ''}',
                    style: const TextStyle(color: Colors.black54, fontSize: 12)),
                const SizedBox(height: 8),
                const Text('ملاحظة: هذه شاشة قراءة للبيانات المصدرية. لا تعرض نتائج محاسبية محسوبة أو أرصدة معتمدة ما لم تكن تلك الحسابات مفعّلة في مصدرها المتخصص.',
                    style: TextStyle(color: Color(0xFF7A4A00), fontSize: 12, height: 1.4)),
                const SizedBox(height: 10),
                TextField(
      textAlignVertical: TextAlignVertical.center,
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.search), labelText: 'بحث في البيانات (اضغط Enter للبحث على الخادم)', border: OutlineInputBorder(), isDense: true),
                  onChanged: (value) => setState(() { _search = value; _pageIndex = 0; }),
                  onSubmitted: (_) => _load(),
                ),
              ]),
            ),
          ),
          if (_loading) const LinearProgressIndicator(),
          if (_warning != null) Card(
            color: const Color(0xFFFFF5E6),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_warning!, style: const TextStyle(color: Color(0xFF805000))),
            ),
          ),
          if (_error != null) Card(
            color: const Color(0xFFFFF4F2),
            child: Padding(padding: const EdgeInsets.all(12), child: Text(_error!, style: const TextStyle(color: Colors.red))),
          ),
          if (!_loading && _error == null && rows.isEmpty)
            const Expanded(child: Center(child: Text('لا توجد سجلات في مصدر التقرير المحدد.'))),
          if (!_loading && _error == null && rows.isNotEmpty)
            Expanded(
              child: Column(children: [
                Expanded(child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    headingRowColor: WidgetStateProperty.all(const Color(0xFFF5EFFB)),
                    columns: columns.map((key) => DataColumn(label: Text(key, style: const TextStyle(fontWeight: FontWeight.w800)))).toList(),
                    rows: _pageRows.map((row) => DataRow(
                      cells: columns.map((key) => DataCell(
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 260),
                          child: Text((row[key] ?? '—').toString(), maxLines: 2, overflow: TextOverflow.ellipsis),
                        ),
                      )).toList(),
                    )).toList(),
                  ),
                ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      Text('صفحة ${_pageIndex + 1} من $_pageCount • ${_visibleRows.length} سجل محمّل', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                      IconButton(tooltip: 'الصفحة السابقة', onPressed: _pageIndex > 0 ? () => setState(() => _pageIndex--) : null, icon: const Icon(Icons.chevron_right)),
                      for (var page = 0; page < _pageCount; page++)
                        ChoiceChip(label: Text('${page + 1}'), selected: _pageIndex == page, onSelected: (_) => setState(() => _pageIndex = page), visualDensity: VisualDensity.compact),
                      IconButton(tooltip: 'الصفحة التالية', onPressed: _loadingMore ? null : _nextPage, icon: const Icon(Icons.chevron_left)),
                      SizedBox(width: 76, child: TextField(
      textAlignVertical: TextAlignVertical.center,
                        controller: _pageJumpController,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        decoration: const InputDecoration(hintText: 'رقم الصفحة', isDense: true, border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 5, vertical: 7)),
                        onSubmitted: (value) { final page = int.tryParse(value); if (page != null) _goToPage(page); },
                      )),
                      if (_hasMore || _loadingMore)
                        TextButton(onPressed: _loadingMore ? null : _loadMore, child: Text(_loadingMore ? 'جارٍ التحميل...' : 'تحميل 100 سجلًا')),
                    ],
                  ),
                ),
              ]),
            ),
        ],
      ),
    );
  }
}
