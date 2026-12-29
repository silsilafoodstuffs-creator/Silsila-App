import '../widgets/erp_keyboard_navigation.dart';
import '../services/erp_print_support.dart';
import '../services/erp_excel_export_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:excel/excel.dart' as excel;
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../widgets/erp_status_badge.dart';
import '../services/erp_operational_documents_repository.dart';
import '../services/erp_item_unit_conversion.dart';
import '../services/erp_operational_accounting_repository.dart';
import 'erp_operational_account_mappings_screen.dart';
import '../widgets/erp_screen_frame.dart';
import '../services/erp_inventory_master_repository.dart';

class ErpOperationalDocumentsScreen extends StatefulWidget {
  const ErpOperationalDocumentsScreen({
    super.key,
    this.initialCompanyId,
    this.kind = ErpOperationalKind.purchase,
    this.initialDocumentType,
    this.initialDocumentId,
    this.previewOnly = false,
    this.initialTab = 0,
  });
  final String? initialCompanyId;
  final ErpOperationalKind kind;
  final String? initialDocumentType;
  final String? initialDocumentId;
  final bool previewOnly;
  final int initialTab;

  @override
  State<ErpOperationalDocumentsScreen> createState() => _ErpOperationalDocumentsScreenState();
}

Widget _invoiceTotalPill(String label,String value) => Container(
  padding: const EdgeInsets.symmetric(horizontal:10,vertical:7),
  decoration: BoxDecoration(color:const Color(0xFFF8F3FC),border:Border.all(color:const Color(0xFFE5D9EF)),borderRadius:BorderRadius.circular(8)),
  child: Row(mainAxisSize:MainAxisSize.min,children:[
    Text('$label: ',style:const TextStyle(fontSize:11,color:Color(0xFF6B5A78),fontWeight:FontWeight.w700)),
    Text(value,style:const TextStyle(fontSize:12,color:Color(0xFF3E007D),fontWeight:FontWeight.w900)),
  ]),
);

class _ErpOperationalDocumentsScreenState extends State<ErpOperationalDocumentsScreen> {
  final _repo = ErpOperationalDocumentsRepository();
  final _accountingRepo = ErpOperationalAccountingRepository();
  final _inventoryImageRepo = ErpInventoryMasterRepository();
  final Map<String, Future<Uint8List?>> _invoiceImageFutures = <String, Future<Uint8List?>>{};
  final _company = TextEditingController();
  final _documentNumber = TextEditingController();
  final _fiscalYear = TextEditingController(text: DateTime.now().year.toString());
  final _partyCode = TextEditingController();
  final _notes = TextEditingController();
  final _quantity = TextEditingController(text: '1');
  final _unitPrice = TextEditingController(text: '0');
  final _discount = TextEditingController(text: '0');
  final _tax = TextEditingController(text: '0');
  final _invoiceDiscountAmount = TextEditingController(text: '0');
  final _invoiceDiscountPercent = TextEditingController(text: '0');
  final _invoiceExpenses = TextEditingController(text: '0');
  DateTime _documentDate = DateTime.now();
  bool _isTaxInvoice = false;
  bool _canChangeDocumentDate = false;
  double _customerCurrentBalance = 0;
  List<Map<String,dynamic>> _deliveryPeriods = <Map<String,dynamic>>[];
  String? _deliveryPeriodId;
  DateTime _deliveryDate = DateTime.now();
  Map<String,int> _salesInvoiceSourceCounts = <String,int>{'customer_magazine':0,'promotion':0,'slow_moving':0,'stock_today':0,'shortages':0};
  List<Map<String,dynamic>> _customerOfferRows = <Map<String,dynamic>>[];
  bool _salesOfferPriority = true;
  List<Map<String, dynamic>> _representatives = [];
  String? _salesRepId;
  bool _canChangeSalesRep = false;
  List<Map<String, dynamic>> _rows = [];
  List<Map<String, dynamic>> _parties = [];
  List<Map<String, dynamic>> _warehouses = [];
  List<Map<String, dynamic>> _allWarehouses = [];
  Map<String, Map<String, dynamic>> _branchById = {};
  List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>> _lines = [];
  // Rows chosen in the item picker remain a local invoice preview until the user confirms saving them.
  List<Map<String, dynamic>> _pendingLines = [];
  Map<String, List<Map<String, dynamic>>> _unitsByItem = {};
  String? _partyId;
  String? _warehouseId;
  String? _itemId;
  String? _selectedDocumentId;
  String _documentType = 'invoice';
  String _sourceChannel = 'manual';
  String _paymentType = 'آجل';
  List<Map<String, dynamic>> _fiscalPeriods = [];
  String? _fiscalPeriodId;
  bool _canChangeWarehouse = false;
  bool _canChangePaymentType = false;
  List<String> _sourceDocumentIds = <String>[];
  bool _saving = false;
  bool _loading = false;
  String? _error;
  String? _message;
  int _invoiceSelectedTab = 0;
  final List<GlobalKey> _invoiceSectionKeys = List<GlobalKey>.generate(5, (_) => GlobalKey());

  String get _title {
    if (widget.kind == ErpOperationalKind.purchase) return 'مستندات المشتريات';
    return _salesDocumentTitle(_documentType);
  }

  String _salesDocumentTitle(String type) => const <String, String>{
    'quotation': 'عرض سعر',
    'order': 'أمر بيع',
    'invoice': 'فاتورة بيع',
    'return': 'مرتجع البيع',
    'delivery': 'إذن التسليم',
  }[type] ?? 'مستندات المبيعات';

  Future<void> _pickSourceDocuments() async {
    if (!['invoice', 'order'].contains(_documentType) ||
        _company.text.trim().isEmpty || _partyId == null) return;
    final isSales = widget.kind == ErpOperationalKind.sales;
    final sourceType = _documentType == 'invoice'
        ? 'order'
        : (isSales ? 'quotation' : 'receipt');
    final sourceLabel = isSales
        ? (sourceType == 'order' ? 'أوامر البيع' : 'عروض الأسعار')
        : (sourceType == 'order' ? 'أوامر الشراء' : 'أوامر التوريد');
    final table = isSales ? 'erp_sales_documents' : 'erp_purchase_documents';
    final partyColumn = isSales ? 'customer_id' : 'supplier_id';
    try {
      final raw = await Supabase.instance.client
          .from(table)
          .select('id, document_number, document_date, $partyColumn, grand_total, status')
          .eq('company_id', _company.text.trim())
          .eq('document_type', sourceType)
          .eq(partyColumn, _partyId!)
          .inFilter('status', ['draft', 'approved', 'posted'])
          .order('document_date', ascending: false)
          .limit(500);
      final docs = raw.map((r) => Map<String, dynamic>.from(r)).toList();
      final chosen = <String>{..._sourceDocumentIds};
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text('جلب $sourceLabel — F1'),
            content: SizedBox(
              width: 620,
              height: 420,
              child: docs.isEmpty
                  ? const Center(child: Text('لا توجد مستندات مصدر متاحة لنفس الطرف.'))
                  : Column(children: [
                      Align(
                        alignment: Alignment.centerRight,
                        child: Wrap(spacing: 8, children: [
                          TextButton(onPressed: () => setDialogState(() => chosen.addAll(docs.map((d) => _s(d['id'])))), child: const Text('تحديد الكل')),
                          TextButton(onPressed: () => setDialogState(chosen.clear), child: const Text('مسح التحديد')),
                          Text('المحدد: ${chosen.length}'),
                        ]),
                      ),
                      Expanded(child: ListView.builder(
                        itemCount: docs.length,
                        itemBuilder: (context, index) {
                          final d = docs[index];
                          final id = _s(d['id']);
                          return CheckboxListTile(
                            dense: true,
                            value: chosen.contains(id),
                            title: Text(_s(d['document_number'])),
                            subtitle: Text('${_s(d['document_date'])} • ${_money(d['grand_total'])} ج.م • ${_s(d['status'])}'),
                            onChanged: (v) => setDialogState(() {
                              if (v == true) chosen.add(id); else chosen.remove(id);
                            }),
                          );
                        },
                      )),
                    ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
              FilledButton(onPressed: () {
                setState(() {
                  _sourceDocumentIds = chosen.toList();
                  _sourceChannel = chosen.isEmpty ? 'manual' : 'documents';
                });
                Navigator.pop(dialogContext);
              }, child: const Text('اعتماد المصادر')),
            ],
          ),
        ),
      );
    } catch (error) {
      if (mounted) setState(() => _error = 'تعذر جلب $sourceLabel: $error');
    }
  }

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleGlobalKey);
    _company.text = widget.initialCompanyId ?? '';
    _documentType = widget.initialDocumentType ?? 'invoice';
    _selectedDocumentId = widget.initialDocumentId;
    _paymentType = 'آجل';
    _invoiceSelectedTab = widget.initialTab.clamp(0, 4).toInt();
    if (widget.previewOnly) {
      _company.text = '';
      _documentType = 'invoice';
      _selectedDocumentId = 'preview-invoice';
      _isTaxInvoice = true;
      _partyId = 'preview-customer';
      _warehouseId = 'preview-warehouse';
      _documentNumber.text = 'INV-PREVIEW-001';
      _partyCode.text = 'CUS-001';
      _notes.text = 'معاينة تصميم فقط — لا يتم حفظ أي بيانات';
      _rows = <Map<String,dynamic>>[{'id':'preview-invoice','status':'draft','document_type':'invoice','document_number':'INV-PREVIEW-001','auto_number':'INV-PREVIEW-001','grand_total':286.00,'paid_total':0.0,'document_date':DateTime.now().toIso8601String(),'notes':'معاينة تصميم فقط'}];
      _pendingLines = <Map<String,dynamic>>[
        {'item_id':'preview-item-1','item_code':'ITM-001','item_name':'أرز مصري فاخر 1 كجم','quantity':12.0,'unit_id':'preview-unit-1','unit_name':'كرتونة','unit_code':'CTN','conversion_factor':12.0,'base_price':18.0,'policy_price':20.0,'adjusted_price':19.0,'unit_price':19.0,'discount':12.0,'discount_percent':5.26,'tax_rate':14.0,'tax':31.92},
        {'item_id':'preview-item-2','item_code':'ITM-002','item_name':'زيت خليط 1 لتر','quantity':6.0,'unit_id':'preview-unit-2','unit_name':'كرتونة','unit_code':'CTN','conversion_factor':6.0,'base_price':32.0,'policy_price':34.0,'adjusted_price':33.0,'unit_price':33.0,'discount':6.0,'discount_percent':3.03,'tax_rate':14.0,'tax':27.72},
      ];
      _unitsByItem = {
        'preview-item-1':[{'id':'preview-unit-1','unit_name':'كرتونة','unit_code':'CTN','conversion_factor':12.0}],
        'preview-item-2':[{'id':'preview-unit-2','unit_name':'كرتونة','unit_code':'CTN','conversion_factor':6.0}],
      };
      _invoiceDiscountAmount.text = '12';
      _invoiceDiscountPercent.text = '2.0';
    } else if (widget.initialDocumentId != null) {
      // Load once when opening a specific document; scheduling a second load
      // here can race the initial company load and overwrite selected state.
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await _load(clearMessage: false);
        if (!mounted || _selectedDocumentId == null) return;
        final selected = _rows.where((r) => _s(r['id']) == _selectedDocumentId);
        if (selected.isNotEmpty) {
          setState(() => _documentType = _s(selected.first['document_type']));
          await _loadLines(_selectedDocumentId!);
        }
      });
    } else if (_company.text.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
    if (_invoiceSelectedTab > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final target = _invoiceSectionKeys[_invoiceSelectedTab].currentContext;
        if (target != null) Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 280), alignment: .04);
      });
    }
  }
  @override
  void didUpdateWidget(covariant ErpOperationalDocumentsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final documentContextChanged =
        oldWidget.kind != widget.kind ||
        oldWidget.initialDocumentType != widget.initialDocumentType ||
        oldWidget.initialDocumentId != widget.initialDocumentId ||
        oldWidget.initialCompanyId != widget.initialCompanyId;
    if (!documentContextChanged) return;
    _company.text = widget.initialCompanyId ?? '';
    _selectedDocumentId = widget.initialDocumentId;
    _documentType = widget.initialDocumentType ?? 'invoice';
    _sourceDocumentIds = <String>[];
    _rows = <Map<String, dynamic>>[];
    _lines = <Map<String, dynamic>>[];
    _pendingLines = <Map<String, dynamic>>[];
    _partyId = null;
    _warehouseId = null;
    _fiscalPeriodId = null;
    _error = null;
    _message = null;
    if (mounted) setState(() {});
    if (_company.text.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    }
  }

  bool _handleGlobalKey(KeyEvent event) {
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.f11 && widget.kind == ErpOperationalKind.sales && _documentType == 'invoice') {
      _openItemPicker();
      return true;
    }
    return false;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleGlobalKey);
    _company.dispose(); _documentNumber.dispose(); _fiscalYear.dispose(); _partyCode.dispose(); _notes.dispose(); _quantity.dispose();
    _unitPrice.dispose(); _discount.dispose(); _tax.dispose(); _invoiceDiscountAmount.dispose(); _invoiceDiscountPercent.dispose(); _invoiceExpenses.dispose(); super.dispose();
  }

  String _s(dynamic v) => (v ?? '').toString();
  String _firstOrEmpty(Iterable<String> values) => values.isEmpty ? '' : values.first;
  double _n(dynamic v) => v is num ? v.toDouble() : double.tryParse(_s(v)) ?? 0;
  String _money(dynamic v) => _n(v).toStringAsFixed(2);
  Map<String,dynamic> get _selectedPartyData { for (final party in _parties) { if (_s(party['id']) == _partyId) return party; } return <String,dynamic>{}; }

  double get _pendingGross => _pendingLines.fold<double>(
    0, (sum, line) => sum + _n(line['quantity']) * _n(line['unit_price']),
  );
  double get _pendingLineDiscounts => _pendingLines.fold<double>(
    0, (sum, line) => sum + _n(line['discount']),
  );
  double get _invoiceDiscountValue => double.tryParse(_invoiceDiscountAmount.text.trim()) ?? 0;

  double _invoiceDiscountForLine(int index) {
    if (index < 0 || index >= _pendingLines.length || _pendingGross <= 0) return 0;
    final gross = _n(_pendingLines[index]['quantity']) * _n(_pendingLines[index]['unit_price']);
    if (index == _pendingLines.length - 1) {
      final allocated = _pendingLines.take(index).fold<double>(0, (sum, line) {
        final lineGross = _n(line['quantity']) * _n(line['unit_price']);
        return sum + (_invoiceDiscountValue * lineGross / _pendingGross * 100).roundToDouble() / 100;
      });
      return (_invoiceDiscountValue - allocated).clamp(0, double.infinity);
    }
    return (_invoiceDiscountValue * gross / _pendingGross * 100).roundToDouble() / 100;
  }

  void _recalculatePendingTax() {
    for (var index = 0; index < _pendingLines.length; index++) {
      final line = _pendingLines[index];
      final gross = _n(line['quantity']) * _n(line['unit_price']);
      final invoiceDiscount = _invoiceDiscountForLine(index);
      final taxable = (gross - _n(line['discount']) - invoiceDiscount).clamp(0, double.infinity);
      final rate = _isTaxInvoice ? _n(line['tax_rate']) : 0.0;
      line['tax'] = (taxable * rate / 100 * 100).roundToDouble() / 100;
    }
  }

  void _updatePendingLine(
    int index, {
    double? quantity,
    double? discountAmount,
    double? discountPercent,
    double? adjustedPrice,
    String? unitId,
  }) {
    if (index < 0 || index >= _pendingLines.length) return;
    setState(() {
      final line = Map<String, dynamic>.from(_pendingLines[index]);
      final oldGross = _n(line['quantity']) * _n(line['unit_price']);
      if (quantity != null) line['quantity'] = quantity < 0 ? 0.0 : quantity;
      if (unitId != null) {
        final options = _unitsByItem[_s(line['item_id'])] ?? [];
        if (options.isNotEmpty) {
          final unit = options.firstWhere((row) => _s(row['id']) == unitId, orElse: () => options.first);
          final oldFactor = _n(line['conversion_factor']) <= 0 ? 1.0 : _n(line['conversion_factor']);
          final newFactor = _n(unit['conversion_factor']) <= 0 ? 1.0 : _n(unit['conversion_factor']);
          final usesThreeLevels = options.any((row) => row['unit_level'] != null);
          final ratio = usesThreeLevels ? (newFactor / oldFactor) : (oldFactor / newFactor);
          line['base_price'] = _n(line['base_price']) * ratio;
          line['policy_price'] = _n(line['policy_price']) * ratio;
          line['adjusted_price'] = _n(line['adjusted_price']) * ratio;
          line['unit_price'] = _n(line['unit_price']) * ratio;
          line['conversion_factor'] = newFactor;
          line['unit_id'] = unitId.isEmpty ? null : unitId;
          line['unit_name'] = _s(unit['unit_name']).isEmpty ? _s(unit['unit_code']) : _s(unit['unit_name']);
        }
      }
      final gross = _n(line['quantity']) * _n(line['unit_price']);
      if (discountAmount != null) {
        line['discount'] = discountAmount.clamp(0, gross);
        line['discount_percent'] = gross <= 0 ? 0.0 : _n(line['discount']) * 100 / gross;
      } else if (discountPercent != null) {
        final percent = discountPercent.clamp(0, 100);
        line['discount_percent'] = percent;
        line['discount'] = gross * percent / 100;
      } else if (quantity != null || unitId != null) {
        final percent = _n(line['discount_percent']);
        line['discount'] = gross * percent / 100;
      }
      if (adjustedPrice != null) {
        final policyPrice = _n(line['policy_price']);
        final pricingLimit = _n(line['discount_limit']);
        final minimumAllowed = (policyPrice - pricingLimit).clamp(0, double.infinity);
        final finalPrice = adjustedPrice < minimumAllowed ? minimumAllowed : (adjustedPrice > policyPrice ? policyPrice : adjustedPrice);
        line['adjusted_price'] = finalPrice;
        final qty = _n(line['quantity']);
        line['discount'] = qty <= 0 ? 0.0 : ((policyPrice - finalPrice).clamp(0, double.infinity) * qty);
        line['discount_percent'] = policyPrice <= 0 ? 0.0 : ((policyPrice - finalPrice).clamp(0, double.infinity) * 100 / policyPrice);
      } else {
        line['adjusted_price'] = _n(line['unit_price']) - (_n(line['quantity']) <= 0 ? 0 : _n(line['discount']) / _n(line['quantity']));
      }
      _pendingLines[index] = line;
      final subtotal = _pendingGross;
      final currentPercent = double.tryParse(_invoiceDiscountPercent.text.trim()) ?? 0;
      if (currentPercent > 0 && subtotal >= 0) {
        _invoiceDiscountAmount.text = (subtotal * currentPercent / 100).toStringAsFixed(2);
      } else if (oldGross != gross && _invoiceDiscountValue > subtotal) {
        _invoiceDiscountAmount.text = _money(subtotal);
        _invoiceDiscountPercent.text = subtotal <= 0 ? '0' : '100';
      }
      _recalculatePendingTax();
    });
  }

  Future<void> _load({bool clearMessage = true}) async {
    if (widget.previewOnly) return;
    if (_company.text.trim().isEmpty) {
      setState(() => _error = 'أدخل معرّف الشركة أولًا.');
      return;
    }
    setState(() { _loading = true; _error = null; if (clearMessage) _message = null; });
    final loadIssues = <String>[];
    Future<List<Map<String, dynamic>>> safeLoad(
      String label,
      Future<List<Map<String, dynamic>>> Function() action,
    ) async {
      try {
        return await action();
      } catch (error) {
        loadIssues.add('$label: $error');
        return <Map<String, dynamic>>[];
      }
    }
    final results = await Future.wait<List<Map<String, dynamic>>>([
      safeLoad('المستندات', () => _repo.fetchDocuments(companyId: _company.text, kind: widget.kind)),
      safeLoad('العملاء/الموردون', () => _repo.fetchParties(_company.text, widget.kind)),
      safeLoad('المخازن', () => _repo.fetchWarehouses(_company.text)),
      safeLoad('الأصناف', () => _repo.fetchItems(_company.text)),
    ]);
    var warehouseRows = results[2];
    try {
      final rawBranches = await Supabase.instance.client.from('erp_branches')
          .select('id,branch_code,branch_name,branch_name_en')
          .eq('company_id', _company.text.trim()).eq('is_active', true);
      _branchById = {
        for (final branch in rawBranches.map((row) => Map<String, dynamic>.from(row)))
          _s(branch['id']): branch,
      };
      warehouseRows = results[2].map((warehouse) {
        final branch = _branchById[_s(warehouse['branch_id'])] ?? <String, dynamic>{};
        return <String, dynamic>{
          ...warehouse,
          'branch_name': _s(branch['branch_name']),
          'branch_name_en': _s(branch['branch_name_en']),
          'branch_code': _s(branch['branch_code']),
        };
      }).toList();
    } catch (_) {
      warehouseRows = results[2];
    }
    if (!mounted) return;
    setState(() {
      _rows = widget.kind == ErpOperationalKind.sales
          ? results[0].where((r) => _s(r['document_type']) == (widget.initialDocumentType ?? _documentType)).toList()
          : results[0];
      _parties = results[1];
      _allWarehouses = warehouseRows;
      _warehouses = warehouseRows;
      _items = results[3];
      if (!_parties.any((r) => _s(r['id']) == _partyId)) {
        _partyId = _parties.isEmpty ? null : _s(_parties.first['id']);
      }
      final selectedParty = _parties.where((r) => _s(r['id']) == _partyId);
      _partyCode.text = selectedParty.isEmpty ? '' : _s(selectedParty.first['party_code']);
      if (!_warehouses.any((r) => _s(r['id']) == _warehouseId)) {
        _warehouseId = _warehouses.isEmpty ? null : _s(_warehouses.first['id']);
      }
      if (!_items.any((r) => _s(r['id']) == _itemId)) _itemId = _items.isEmpty ? null : _s(_items.first['id']);
      if (_selectedDocumentId != null && !_rows.any((r) => _s(r['id']) == _selectedDocumentId)) _selectedDocumentId = null;
      if (_selectedDocumentId != null) {
        final current = _rows.where((r) => _s(r['id']) == _selectedDocumentId);
        if (current.isNotEmpty) {
          if (widget.kind == ErpOperationalKind.sales) {
            _documentNumber.text = _s(current.first['document_number']);
            final savedDate = DateTime.tryParse(_s(current.first['document_date']));
            if (savedDate != null) _documentDate = savedDate;
            _fiscalYear.text = _s(current.first['fiscal_year']).isEmpty ? _documentDate.year.toString() : _s(current.first['fiscal_year']);
            _fiscalPeriodId = _s(current.first['fiscal_period_id']).isEmpty ? null : _s(current.first['fiscal_period_id']);
            _paymentType = _s(current.first['payment_type']).isEmpty ? 'آجل' : _s(current.first['payment_type']);
            _deliveryPeriodId = _s(current.first['delivery_period_id']).isEmpty ? null : _s(current.first['delivery_period_id']);
            _deliveryDate = DateTime.tryParse(_s(current.first['delivery_date'])) ?? _deliveryDate;
            _invoiceExpenses.text = _money(current.first['invoice_expenses']);
            _invoiceDiscountAmount.text = _money(current.first['invoice_discount_amount']);
            _invoiceDiscountPercent.text = _money(current.first['invoice_discount_percent']);
          }
          final documentPartyId = _s(widget.kind == ErpOperationalKind.purchase
              ? current.first['supplier_id']
              : current.first['customer_id']);
          final documentWarehouseId = _s(current.first['warehouse_id']);
          _partyId = _parties.any((r) => _s(r['id']) == documentPartyId) ? documentPartyId : null;
          _warehouseId = _warehouses.any((r) => _s(r['id']) == documentWarehouseId) ? documentWarehouseId : null;
          final currentParty = _parties.where((r) => _s(r['id']) == _partyId);
          _partyCode.text = currentParty.isEmpty ? '' : _s(currentParty.first['party_code']);
        }
      }
      _loading = false;
      _error = loadIssues.isEmpty ? null : 'تعذر تحميل بعض البيانات: ${loadIssues.join(' • ')}';
    });
    if (widget.kind == ErpOperationalKind.sales) {
      try {
        final fiscal = await Supabase.instance.client.from('erp_fiscal_periods')
            .select('id,period_name,starts_on,ends_on,status')
            .eq('company_id', _company.text.trim())
            .order('starts_on', ascending: false);
        final periods = List<Map<String, dynamic>>.from(fiscal);
        if (mounted) setState(() {
          _fiscalPeriods = periods;
          final date = _documentDate.toIso8601String().substring(0,10);
          final current = periods.where((p) => date.compareTo(_s(p['starts_on'])) >= 0 && date.compareTo(_s(p['ends_on'])) <= 0);
          _fiscalPeriodId = current.isEmpty ? null : _s(current.first['id']);
          _fiscalYear.text = current.isEmpty ? _documentDate.year.toString() : _s(current.first['period_name']);
        });
      } catch (_) {
        if (mounted) setState(() { _fiscalPeriods = []; _fiscalPeriodId = null; _fiscalYear.text = _documentDate.year.toString(); });
      }
      try {
        final deliveryRows = await Supabase.instance.client.from('erp_delivery_periods')
            .select('id,period_code,period_name,starts_at,ends_at')
            .eq('company_id', _company.text.trim()).eq('is_active', true).order('starts_at');
        if (mounted) setState(() => _deliveryPeriods = List<Map<String,dynamic>>.from(deliveryRows));
      } catch (_) { if (mounted) setState(() => _deliveryPeriods = <Map<String,dynamic>>[]); }
      try {
        final reps = await _repo.fetchRepresentatives(_company.text.trim());
        final canChangeRep = await _resolveSalesRepChangePermission(_company.text.trim());
        final canChangeInvoiceDate = await _resolveInvoiceDatePermission(_company.text.trim());
        if (mounted) setState(() {
          _canChangeSalesRep = canChangeRep;
          _canChangeWarehouse = canChangeRep;
          _canChangePaymentType = canChangeRep;
          _canChangeDocumentDate = canChangeInvoiceDate;
          _representatives = reps;
          final selectedParty = _parties.where((party) => _s(party['id']) == _partyId);
          if (selectedParty.isNotEmpty) {
            final defaultRep = _s(selectedParty.first['sales_rep_id']);
            _salesRepId = reps.any((rep) => _s(rep['id']) == defaultRep) ? defaultRep : null;
          }
        });
      } catch (error) {
        if (mounted) setState(() {
          _representatives = [];
          _error = '${_error == null ? '' : '$_error • '}تعذر تحميل مندوبي المبيعات: $error';
        });
      }
      if (_partyId != null) {
        try {
          final balance = await Supabase.instance.client.rpc('erp_get_customer_current_balance',params:{
            'p_company_id':_company.text.trim(),'p_customer_id':_partyId!,
          });
          if (mounted) setState(() => _customerCurrentBalance = _n(balance));
        } catch (_) { if (mounted) setState(() => _customerCurrentBalance = 0); }
      }
      try {
        final todayStart = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day).toUtc().toIso8601String();
        final campaigns = await Future.wait([
          _repo.fetchSalesCampaigns(companyId:_company.text.trim(),campaignType:'customer_magazine'),
          _repo.fetchSalesCampaigns(companyId:_company.text.trim(),campaignType:'promotion'),
          _repo.fetchSalesCampaigns(companyId:_company.text.trim(),campaignType:'slow_moving'),
        ]);
        final incoming = await Supabase.instance.client.from('erp_inventory_movements')
            .select('id').eq('company_id',_company.text.trim()).gte('movement_date',todayStart).gt('quantity_in',0);
        final campaignIds = campaigns.expand((rows)=>rows).map((row)=>_s(row['id'])).where((id)=>id.isNotEmpty).toList();
        final campaignItems = campaignIds.isEmpty ? <dynamic>[] : await Supabase.instance.client
            .from('erp_sales_campaign_items').select('id,campaign_id,item_id,offer_price,min_quantity,max_quantity,discount_value,discount_kind').inFilter('campaign_id',campaignIds).eq('is_active',true);
        final campaignItemCounts = <String,int>{};
        for(final row in campaignItems as List){final id=_s(row['campaign_id']);campaignItemCounts[id]=(campaignItemCounts[id]??0)+1;}
        int activeItemCount(List<Map<String,dynamic>> rows)=>rows.fold<int>(0,(sum,row)=>sum+(campaignItemCounts[_s(row['id'])]??0));
        var shortages = <Map<String,dynamic>>[];
        if (_partyId != null) {
          shortages = await _repo.fetchCustomerShortages(companyId:_company.text.trim(),customerId:_partyId!,from:DateTime(DateTime.now().year,1,1),to:DateTime.now());
        }
        final campaignById = <String,Map<String,dynamic>>{
          for (final campaign in campaigns.expand((rows)=>rows)) _s(campaign['id']):campaign,
        };
        final customerOfferRows = (campaignItems as List).map((row)=>Map<String,dynamic>.from(row as Map)).map((row)=>({...row,'campaign':campaignById[_s(row['campaign_id'])]})).where((row)=>_s((row['campaign'] as Map?)?['campaign_type'])=='customer_magazine').toList();
        final priorityResult = await Supabase.instance.client.from('erp_program_policies')
            .select('is_enabled,policy_value').eq('company_id',_company.text.trim())
            .eq('policy_key','sales_offer_priority_over_price_policy').maybeSingle();
        if (mounted) setState(() {
          _salesInvoiceSourceCounts = {
            'customer_magazine':activeItemCount(campaigns[0]),'promotion':activeItemCount(campaigns[1]),'slow_moving':activeItemCount(campaigns[2]),
            'stock_today':(incoming as List).length,'shortages':shortages.length,
          };
          _customerOfferRows = customerOfferRows;
          _salesOfferPriority = priorityResult == null ? true : priorityResult['is_enabled'] == true && _s(priorityResult['policy_value']).toLowerCase() != 'false';
        });
      } catch (_) { if (mounted) setState(() => _salesInvoiceSourceCounts = {'customer_magazine':0,'promotion':0,'slow_moving':0,'stock_today':0,'shortages':0}); }
      if (_selectedDocumentId == null && mounted) await _applyCustomerWarehouseRules(_partyId);
    }
  }


  String _partyLabel(String? id) {
    final matches = _parties.where((r) => _s(r['id']) == id);
    return matches.isEmpty ? 'اختر الطرف' : _s(matches.first['party_code']) + ' — ' + _s(matches.first['party_name']);
  }
  String _warehouseLabel(String? id) {
    final matches = _warehouses.where((r) => _s(r['id']) == id);
    return matches.isEmpty ? 'اختر المخزن' : _s(matches.first['warehouse_code']) + ' — ' + _s(matches.first['warehouse_name']);
  }
  String _itemLabel(String? id) {
    final matches = _items.where((r) => _s(r['id']) == id);
    return matches.isEmpty ? 'اختر الصنف' : _s(matches.first['item_code']) + ' — ' + _s(matches.first['item_name']);
  }

  Future<void> _applyCustomerWarehouseRules(String? partyId) async {
    if (widget.kind != ErpOperationalKind.sales) return;
    if (partyId == null || partyId.isEmpty) {
      if (mounted) setState(() {
        _warehouses = List<Map<String, dynamic>>.from(_allWarehouses);
        _warehouseId = _warehouses.isEmpty ? null : _s(_warehouses.first['id']);
      });
      return;
    }
    try {
      final allowedIds = await _repo.fetchPartyWarehouseIds(
        companyId: _company.text.trim(),
        partyId: partyId,
      );
      final party = _parties.firstWhere(
        (row) => _s(row['id']) == partyId,
        orElse: () => <String, dynamic>{},
      );
      final defaultId = _s(party['default_warehouse_id']);
      if (!mounted || _partyId != partyId) return;
      setState(() {
        // An empty permission list means no warehouse restrictions have been
        // configured for this customer yet; retain all active warehouses.
        _warehouses = allowedIds.isEmpty
            ? List<Map<String, dynamic>>.from(_allWarehouses)
            : _allWarehouses.where((warehouse) => allowedIds.contains(_s(warehouse['id']))).toList();
        if (defaultId.isNotEmpty && _warehouses.any((row) => _s(row['id']) == defaultId)) {
          _warehouseId = defaultId;
        } else if (!_warehouses.any((row) => _s(row['id']) == _warehouseId)) {
          _warehouseId = _warehouses.isEmpty ? null : _s(_warehouses.first['id']);
        }
      });
    } catch (error) {
      if (!mounted || _partyId != partyId) return;
      setState(() {
        // Fail closed: if access rules cannot be read, do not expose selectable warehouses.
        _warehouses = [];
        _warehouseId = null;
        _error = 'تعذر قراءة مخازن العميل المسموح بها؛ أوقف النظام اختيار المخزن حتى يمكن التحقق من الصلاحيات: $error';
      });
    }
  }

  Future<void> _onPartyChanged(String? value) async {
    setState(() {
      _partyId = value;
      final matches = _parties.where((party) => _s(party['id']) == value);
      _partyCode.text = matches.isEmpty ? '' : _s(matches.first['party_code']);
      final defaultRep = matches.isEmpty ? '' : _s(matches.first['sales_rep_id']);
      _salesRepId = defaultRep.isNotEmpty && _representatives.any((rep) => _s(rep['id']) == defaultRep)
          ? defaultRep
          : null;
      _warehouses = [];
      _warehouseId = null;
    });
    await _applyCustomerWarehouseRules(value);
  }

  Future<bool> _isPolicyEnabledForCurrentUser(String key, {bool defaultEnabled = false}) async {
    final db = Supabase.instance.client;
    final rows = await db.from('erp_program_policies')
        .select('is_enabled,apply_to_all,user_ids')
        .eq('company_id', _company.text.trim())
        .eq('policy_key', key)
        .limit(1);
    if ((rows as List).isEmpty) return defaultEnabled;
    final policy = Map<String,dynamic>.from(rows.first as Map);
    if (policy['is_enabled'] != true) return false;
    if (policy['apply_to_all'] == true) return true;
    final authId = db.auth.currentUser?.id;
    if (authId == null) return false;
    final erpUsers = await db.from('erp_users').select('id')
        .eq('company_id', _company.text.trim())
        .eq('auth_user_id', authId).limit(1);
    if ((erpUsers as List).isEmpty) return false;
    final erpUserId = (erpUsers.first as Map)['id'].toString();
    final assigned = (policy['user_ids'] as List?)?.map((v)=>v.toString()).toSet() ?? <String>{};
    return assigned.contains(erpUserId);
  }

  Future<void> _createDraft() async {
    if (widget.previewOnly) return;
    if (_partyId == null || _warehouseId == null) {
      setState(() => _error = 'أكمل الطرف والمخزن.');
      return;
    }
    final requiredSourcePolicy = widget.kind == ErpOperationalKind.sales
        ? (_documentType == 'order' ? 'skip_quotation' : _documentType == 'invoice' ? 'skip_sales_order' : null)
        : (_documentType == 'order' ? 'skip_supply_order' : _documentType == 'invoice' ? 'skip_purchase_order' : null);
    if (requiredSourcePolicy != null && _sourceDocumentIds.isEmpty) {
      try {
        final maySkip = await _isPolicyEnabledForCurrentUser(requiredSourcePolicy,
            defaultEnabled: requiredSourcePolicy == 'skip_quotation');
        if (!maySkip) {
          setState(() => _error = widget.kind == ErpOperationalKind.sales
              ? (_documentType == 'order' ? 'لا يمكن إنشاء أمر البيع دون ربط عرض سعر؛ سياسة تخطي عرض الأسعار غير مفعلة لهذا المستخدم.' : 'لا يمكن إنشاء فاتورة البيع دون ربط أمر بيع؛ سياسة تخطي أمر البيع غير مفعلة لهذا المستخدم.')
              : (_documentType == 'order' ? 'لا يمكن إنشاء أمر الشراء دون ربط أمر توريد؛ سياسة تخطي أمر التوريد غير مفعلة لهذا المستخدم.' : 'لا يمكن إنشاء فاتورة الشراء دون ربط أمر شراء؛ سياسة تخطي أمر الشراء غير مفعلة لهذا المستخدم.'));
          return;
        }
      } catch (e) {
        setState(() => _error = 'تعذر التحقق من سياسة تخطي المستند السابق؛ أوقف الإنشاء حتى لا يتم تجاوز السياسة: $e');
        return;
      }
    }
    setState(() { _saving = true; _error = null; _message = null; });
    try {
      final id = await _repo.createDraft(
        companyId: _company.text, kind: widget.kind, documentNumber: _documentNumber.text,
        documentType: _documentType, partyId: _partyId!, warehouseId: _warehouseId!, notes: _notes.text,
        documentDate: _documentDate, salesRepId: _salesRepId, isTaxInvoice: _isTaxInvoice,
        fiscalYear: _fiscalYear.text.trim(), fiscalPeriodId: _fiscalPeriodId, paymentType: _s(_selectedPartyData['transaction_type']).isEmpty ? _paymentType : _s(_selectedPartyData['transaction_type']),
        sourceChannel: _sourceChannel, sourceDocumentIds: _sourceDocumentIds,
      );
      if (widget.kind == ErpOperationalKind.sales && _documentType == 'invoice') {
        await Supabase.instance.client.from('erp_sales_documents').update({
          'document_date': _documentDate.toIso8601String().substring(0,10),
          'delivery_period_id': _deliveryPeriodId,
          'delivery_date': _deliveryDate.toIso8601String().substring(0,10),
          'invoice_expenses': _n(_invoiceExpenses.text),
        }).eq('id', id).eq('company_id', _company.text.trim()).eq('status', 'draft');
      }
      if (!mounted) return;
      _documentNumber.clear(); _notes.clear();
      setState(() { _saving = false; _selectedDocumentId = id; _lines = []; _pendingLines = []; _message = 'تم إنشاء مسودة المستند. أضف البنود ثم رحّلها.'; });
      await _load(clearMessage: false);
      if (mounted) setState(() => _selectedDocumentId = id);
    } catch (e) {
      if (!mounted) return;
      setState(() { _saving = false; _error = 'تعذر إنشاء المسودة: $e'; });
    }
  }

  Future<bool> _resolveInvoiceDatePermission(String companyId) async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return false;
    final member = await Supabase.instance.client.from('erp_company_members')
        .select('member_role').eq('company_id',companyId).eq('user_id',userId).eq('is_active',true).maybeSingle();
    final role = _s(member?['member_role']).toLowerCase();
    if (role == 'owner' || role == 'admin') return true;
    final permission = await Supabase.instance.client.from('erp_user_permissions')
        .select('allow_access,can_edit').eq('company_id',companyId).eq('user_id',userId)
        .inFilter('menu_key',['مبيعات::حركات::فاتورة بيع','المبيعات والعملاء::حركات::فاتورة بيع']).maybeSingle();
    return permission?['allow_access'] == true && permission?['can_edit'] == true;
  }

  Future<bool> _resolveSalesRepChangePermission(String companyId) async {
    try {
      final db = Supabase.instance.client;
      final userId = db.auth.currentUser?.id;
      if (userId == null) return false;
      final membership = await db.from('erp_company_members')
          .select('member_role')
          .eq('company_id', companyId)
          .eq('user_id', userId)
          .eq('is_active', true)
          .maybeSingle();      if (membership == null) return false;      final role = _s(membership['member_role']).toLowerCase();      if (role == 'owner' || role == 'admin') return true;
      final permission = await db.from('erp_user_permissions')
          .select('allow_access,can_edit')
          .eq('company_id', companyId)
          .eq('user_id', userId)
          .inFilter('menu_key', ['مبيعات::حركات::فاتورة بيع', 'المبيعات والعملاء::حركات::فاتورة مبيعات'])
          .maybeSingle();
      return permission != null &&
          permission['allow_access'] == true &&
          permission['can_edit'] == true;
    } catch (_) {
      // Fail closed: when permissions cannot be verified, do not permit changing the rep.
      return false;
    }
  }

  Future<void> _applyPriceList() async {
    if (widget.previewOnly) return;
    final quantity = double.tryParse(_quantity.text.trim()) ?? 0;
    final selected = _rows.where((r) => _s(r['id']) == _selectedDocumentId);
    final partyId = selected.isNotEmpty
      ? _s(widget.kind == ErpOperationalKind.purchase ? selected.first['supplier_id'] : selected.first['customer_id'])
      : (_partyId ?? '');
    if (_itemId == null || partyId.isEmpty || quantity <= 0) {
      setState(() => _error = 'اختر مستندًا وطرفًا وصنفًا، وأدخل كمية صحيحة قبل جلب السعر.');
      return;
    }
    var itemUnits = _unitsByItem[_itemId!];
    if (itemUnits == null) {
      itemUnits = await _repo.fetchUnits(
        companyId: _company.text.trim(),
        itemIds: [_itemId!],
      );
      if (mounted) setState(() => _unitsByItem[_itemId!] = itemUnits!);
    }
    final currentItem = _items.firstWhere(
      (item) => _s(item['id']) == _itemId,
      orElse: () => <String, dynamic>{},
    );
    final preferredUnit = ErpItemUnitConversion.preferredSelectableUnit(
      itemBaseUnit: _s(currentItem['base_unit']),
      units: itemUnits,
    );
    final baseUnitId = preferredUnit == null ? null : _s(preferredUnit['id']);
    setState(() { _saving = true; _error = null; _message = null; });
    try {
      final price = await _repo.resolvePrice(
        companyId: _company.text,
        itemId: _itemId!,
        kind: widget.kind == ErpOperationalKind.purchase ? 'purchase' : 'sale',
        quantity: quantity,
        partyId: partyId,
        unitId: baseUnitId,
      );
      if (!mounted) return;
      if (price == null) {
        setState(() { _saving = false; _error = 'لم ترجع قاعدة البيانات سعرًا للصنف المحدد.'; });
        return;
      }
      final unit = _n(price['base_unit_price']);
      final percent = _n(price['discount_percent']);
      final amountDiscount = quantity * unit * percent / 100;
      setState(() {
        _unitPrice.text = unit.toStringAsFixed(4);
        _discount.text = amountDiscount.toStringAsFixed(2);
        _saving = false;
        _message = 'تم تطبيق سعر الوحدة والخصم من ' + _s(price['price_source']) +
          (_s(price['price_list_name']).isEmpty ? '' : ' • ' + _s(price['price_list_name']));
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _saving = false; _error = 'تعذر جلب سعر القائمة: $e'; });
    }
  }

  Future<void> _openCampaignPicker(String campaignType) async {
    if (widget.previewOnly) return;
    if (widget.kind != ErpOperationalKind.sales || _company.text.trim().isEmpty || _partyId == null) {
      setState(() => _error = 'اختر العميل وحمّل بيانات الشركة قبل جلب العروض.');
      return;
    }
    setState(() { _loading = true; _error = null; _message = null; });
    try {
      final fetchedCampaigns = await _repo.fetchSalesCampaigns(companyId: _company.text.trim(), campaignType: campaignType);
      final partyRows = _parties.where((p) => _s(p['id']) == _partyId);
      final party = partyRows.isEmpty ? <String,dynamic>{} : partyRows.first;
      final warehouseRows = _allWarehouses.where((w) => _s(w['id']) == _warehouseId);
      final warehouse = warehouseRows.isEmpty ? <String,dynamic>{} : warehouseRows.first;
      bool targetMatches(dynamic raw, String actual) {
        final values = raw is List ? raw.map((e) => e.toString()).where((e) => e.isNotEmpty).toList() : <String>[];
        return values.isEmpty || (actual.isNotEmpty && values.contains(actual));
      }
      final campaigns = fetchedCampaigns.where((campaign) {
        final owner = _s(campaign['owner_party_id']);
        if (owner.isNotEmpty && owner != _partyId) return false;
        if (!targetMatches(campaign['target_customer_ids'], _s(_partyId))) return false;
        if (!targetMatches(campaign['target_warehouse_ids'], _s(_warehouseId))) return false;
        if (!targetMatches(campaign['target_branch_ids'], _s(warehouse['branch_id']))) return false;
        if (!targetMatches(campaign['target_governorates'], _s(party['governorate']))) return false;
        if (!targetMatches(campaign['target_districts'], _s(party['district']))) return false;
        if (!targetMatches(campaign['target_areas'], _s(party['area']))) return false;
        if (!targetMatches(campaign['target_centers'], _s(party['center']))) return false;
        if (!targetMatches(campaign['target_customer_types'], _s(party['customer_type']))) return false;
        return true;
      }).toList();
      if (!mounted) return;
      setState(() => _loading = false);
      if (campaigns.isEmpty) {
        setState(() => _message = 'لا توجد عروض متاحة حاليًا من هذا النوع.');
        return;
      }
      final heading = campaignType == 'customer_magazine' ? 'مجلات عروض العملاء المتاحة'
          : campaignType == 'promotion' ? 'عروض الترويج المتاحة' : 'عروض الرواكد المتاحة';
      final selected = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (dialogContext) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: Text(heading, style: const TextStyle(color: Color(0xFF3E007D), fontWeight: FontWeight.w900)),
            content: SizedBox(width: 680, child: ListView.separated(
              shrinkWrap: true, itemCount: campaigns.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final c = campaigns[index];
                final owner = _s(c['owner_label']);
                return ListTile(
                  leading: const Icon(Icons.local_offer_outlined, color: Color(0xFF3E007D)),
                  title: Text(_s(c['title']), style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('الفترة: ' + _s(c['start_date']) + ' إلى ' + _s(c['end_date']) +
                    (owner.isEmpty || campaignType == 'customer_magazine' ? '' : '\\n' + (campaignType == 'promotion' ? 'المورد: ' : 'مسؤول الشراء: ') + owner)),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => Navigator.pop(dialogContext, c),
                );
              },
            )),
            actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء'))],
          ),
        ),
      );
      if (selected == null || !mounted) return;
      setState(() { _loading = true; _error = null; });
      final lines = await _repo.fetchSalesCampaignItems(companyId: _company.text.trim(), campaignId: _s(selected['id']));
      final sourceItems = <Map<String, dynamic>>[];
      for (final line in lines) {
        final base = _items.where((item) => _s(item['id']) == _s(line['item_id']));
        final remaining = line['remaining_quantity'];
        final configuredMax = line['max_quantity'];
        final maxAllowed = remaining == null ? configuredMax : (configuredMax == null ? remaining : (_n(remaining) < _n(configuredMax) ? remaining : configuredMax));
        if (base.isNotEmpty && (remaining == null || _n(remaining) > 0)) {
          sourceItems.add({...base.first, ...line, 'id': _s(base.first['id']), 'campaign_item_id': _s(line['id']), 'max_quantity': maxAllowed, 'offer_title': _s(selected['title']), 'offer_type': campaignType});
        }
      }
      if (!mounted) return;
      setState(() => _loading = false);
      if (sourceItems.isEmpty) {
        setState(() => _error = 'العرض المحدد لا يحتوي على أصناف نشطة مرتبطة بقاعدة بيانات الأصناف.');
        return;
      }
      await _openItemPicker(sourceItems: sourceItems, sourceTitle: _s(selected['title']));
    } catch (error) {
      if (!mounted) return;
      setState(() { _loading = false; _error = 'تعذر تحميل العروض وأصنافها: ' + error.toString(); });
    }
  }

  Future<void> _openCustomerShortages() async {
    if (widget.previewOnly) return;
    if (widget.kind != ErpOperationalKind.sales || _company.text.trim().isEmpty || _partyId == null) {
      setState(() => _error = 'اختر العميل وحمّل بيانات الشركة قبل جلب نواقص العميل.');
      return;
    }
    try {
      final allowed = await _isPolicyEnabledForCurrentUser('customer_shortages_to_invoice');
      if (!allowed) {
        if (mounted) setState(() => _error = 'سياسة إضافة نواقص العملاء إلى فاتورة البيع غير مفعّلة لهذا المستخدم.');
        return;
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر التحقق من سياسة نواقص العملاء؛ أوقف الجلب احتياطيًا: $e');
      return;
    }
    final shortageLayout = const <String, dynamic>{};
    final shortageGridStyle = shortageLayout['gridStyle'] as String? ?? 'compact';
    final shortagePrimary = Theme.of(context).colorScheme.primary;
    DateTime from = DateTime(DateTime.now().year, DateTime.now().month, 1);
    DateTime to = DateTime.now();
    var loading = false;
    var didInitialLoad = false;
    String? loadError;
    var shortages = <Map<String, dynamic>>[];
    Future<void> reload(void Function(void Function()) refresh) async {
      refresh(() { loading = true; loadError = null; });
      try {
        final rows = await _repo.fetchCustomerShortages(companyId: _company.text.trim(), customerId: _partyId!, from: from, to: to);
        final result = <Map<String, dynamic>>[];
        for (final row in rows) {
          final item = _items.where((v) => _s(v['id']) == _s(row['item_id']));
          if (item.isNotEmpty) result.add({...row, ...item.first});
        }
        refresh(() { shortages = result; loading = false; });
      } catch (e) {
        refresh(() { loading = false; loadError = 'تعذر تحميل النواقص: ' + e.toString(); });
      }
    }
    await showDialog<void>(
      context: context, barrierDismissible: false,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(builder: (context, refresh) {
          Future<void> pickDate(bool isFrom) async {
            final d = await showDatePicker(context: dialogContext, initialDate: isFrom ? from : to, firstDate: DateTime(2000), lastDate: DateTime(2100));
            if (d == null) return;
            if (isFrom) { from = d; if (from.isAfter(to)) to = from; }
            else { to = d; if (to.isBefore(from)) from = to; }
            await reload(refresh);
          }
          if (!didInitialLoad && !loading && shortages.isEmpty && loadError == null) {
            didInitialLoad = true;
            WidgetsBinding.instance.addPostFrameCallback((_) { if (dialogContext.mounted) reload(refresh); });
          }
          return AlertDialog(
            title: const Text('نواقص العميل المفتوحة', style: TextStyle(color: Color(0xFF3E007D), fontWeight: FontWeight.w900)),
            content: SizedBox(width: 1050, height: 560, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Wrap(spacing: 8, children: [
                OutlinedButton.icon(onPressed: () => pickDate(true), icon: const Icon(Icons.date_range), label: Text('من: ' + from.toIso8601String().substring(0, 10))),
                OutlinedButton.icon(onPressed: () => pickDate(false), icon: const Icon(Icons.event), label: Text('إلى: ' + to.toIso8601String().substring(0, 10))),
                FilledButton.tonalIcon(onPressed: () => reload(refresh), icon: const Icon(Icons.refresh), label: const Text('تحديث')),
              ]),
              const SizedBox(height: 8),
              if (loadError != null) Text(loadError!, style: const TextStyle(color: Colors.red)),
              if (loading) const LinearProgressIndicator(),
              if (!loading) Expanded(child: shortages.isEmpty ? const Center(child: Text('لا توجد نواقص مفتوحة في الفترة المحددة.')) :
                SingleChildScrollView(child: DataTable(
                  headingRowColor: WidgetStateProperty.all(const Color(0xFFF5EFFB)),
                  columns: const [DataColumn(label: Text('م. تنازلي')), DataColumn(label: Text('تاريخ')), DataColumn(label: Text('رقم الفاتورة')), DataColumn(label: Text('كود الصنف')), DataColumn(label: Text('الصنف')), DataColumn(label: Text('مطلوب')), DataColumn(label: Text('منفذ')), DataColumn(label: Text('متبقي')), DataColumn(label: Text('إجراءات'))],
                  rows: List<DataRow>.generate(shortages.length, (index) {
                    final row = shortages[index];
                    final remaining = (_n(row['requested_quantity']) - _n(row['fulfilled_quantity'])).clamp(0, double.infinity);
                    return DataRow(color: shortageGridStyle == 'striped' && index.isOdd ? WidgetStateProperty.all(shortagePrimary.withValues(alpha: .045)) : null, cells: [
                      DataCell(Text((shortages.length - index).toString())),
                      DataCell(Text(_s(row['source_date']))),
                      DataCell(Text(_s(row['source_document_number']))),
                      DataCell(Text(_s(row['item_code']))),
                      DataCell(Text(_s(row['item_name']))),
                      DataCell(Text(_money(row['requested_quantity']))),
                      DataCell(Text(_money(row['fulfilled_quantity']))),
                      DataCell(Text(_money(remaining))),
                      DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(tooltip: 'جلب الصنف', onPressed: remaining <= 0 ? null : () async {
                          Navigator.pop(dialogContext);
                          await _openItemPicker(sourceItems: [{...row, 'id': _s(row['item_id']), 'shortage_id': _s(row['id']), 'offer_price': _n(row['sale_price']), 'min_quantity': 0.0001, 'max_quantity': remaining, 'offer_title': 'نواقص العميل'}], sourceTitle: 'نواقص العميل');
                        }, icon: const Icon(Icons.playlist_add, color: Color(0xFF3E007D))),
                        IconButton(tooltip: 'حذف النقص', onPressed: () async {
                          final yes = await showDialog<bool>(context: dialogContext, builder: (c) => AlertDialog(
                            title: const Text('تأكيد حذف النقص'),
                            content: Text('هل تريد حذف نقص الصنف «' + _s(row['item_name']) + '»؟ لا يمكن التراجع عن الحذف.'),
                            actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('No / لا')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Yes / نعم، احذف'))],
                          ));
                          if (yes != true) return;
                          try {
                            await _repo.deleteCustomerShortage(companyId: _company.text.trim(), shortageId: _s(row['id']));
                            await reload(refresh);
                          } catch (e) { refresh(() => loadError = 'تعذر حذف النقص: ' + e.toString()); }
                        }, icon: const Icon(Icons.delete_outline, color: Colors.red)),
                      ])),
                    ]);
                  }),
                ))),
            ])),
            actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إغلاق'))],
          );
        }),
      ),
    );
  }

  Future<void> _openIncomingStock() async {
    if (widget.previewOnly || _saving || _loading) return;
    try {
      final todayStart = DateTime(DateTime.now().year,DateTime.now().month,DateTime.now().day).toUtc().toIso8601String();
      final rows = await Supabase.instance.client.from('erp_inventory_movements')
          .select('item_id').eq('company_id',_company.text.trim()).gte('movement_date',todayStart).gt('quantity_in',0);
      final ids = (rows as List).map((r)=>_s(r['item_id'])).where((id)=>id.isNotEmpty).toSet();
      final source = _items.where((item)=>ids.contains(_s(item['id']))).toList();
      if (source.isEmpty) { if(mounted)setState(()=>_message='لا توجد أصناف واردة للمخزون اليوم.'); return; }
      await _openItemPicker(sourceItems:source,sourceTitle:'وارد مخزون اليوم');
    } catch (error) {
      if (mounted) setState(()=>_error='تعذر تحميل وارد مخزون اليوم: $error');
    }
  }

  double? _resolveCustomerOfferPrice(String itemId, String unitId, double quantity) {
    if (!_salesOfferPriority || _partyId == null) return null;
    List<String> ids(dynamic value) => value is List ? value.map((v)=>_s(v)).toList() : <String>[];
    final party = _selectedPartyData;
    final warehouse = _warehouses.where((row)=>_s(row['id'])==_warehouseId);
    final branchId = warehouse.isEmpty ? '' : _s(warehouse.first['branch_id']);
    final customerType = _s(party['customer_type']);
    final matches = _customerOfferRows.where((row) {
      final campaign = row['campaign'] is Map ? Map<String,dynamic>.from(row['campaign'] as Map) : <String,dynamic>{};
      final customers = ids(campaign['target_customer_ids']);
      final warehouseIds = ids(campaign['target_warehouse_ids']);
      final branchIds = ids(campaign['target_branch_ids']);
      final customerTypes = ids(campaign['target_customer_types']);
      final owner = _s(campaign['owner_party_id']);
      return _s(row['item_id']) == itemId &&
          (owner.isEmpty || owner == _partyId) &&
          (customers.isEmpty || customers.contains(_partyId)) &&
          (warehouseIds.isEmpty || warehouseIds.contains(_warehouseId)) &&
          (branchIds.isEmpty || branchIds.contains(branchId)) &&
          (customerTypes.isEmpty || customerTypes.contains(customerType)) &&
          quantity >= _n(row['min_quantity'] == null ? 1 : row['min_quantity']) &&
          (row['max_quantity'] == null || quantity <= _n(row['max_quantity']));
    }).toList()
      ..sort((a,b)=>_n(b['min_quantity']).compareTo(_n(a['min_quantity'])));
    if (matches.isEmpty) return null;
    final offer = _n(matches.first['offer_price']);
    final options = _unitsByItem[itemId] ?? <Map<String,dynamic>>[];
    final unit = options.where((row)=>_s(row['id'])==unitId);
    final factor = unit.isEmpty || _n(unit.first['conversion_factor'])<=0 ? 1.0 : _n(unit.first['conversion_factor']);
    final hasThreeLevels = options.any((row)=>row['unit_level']!=null);
    final largestFactor = hasThreeLevels ? options.map((row)=>_n(row['conversion_factor'])).fold<double>(1,(a,b)=>a>b?a:b) : 1.0;
    return hasThreeLevels
        ? ErpItemUnitConversion.priceForUnit(majorUnitPrice:offer,selectedConversionFactor:factor,largestConversionFactor:largestFactor)
        : (factor>1 ? offer/factor : offer);
  }

  Future<void> _openItemPicker({List<Map<String, dynamic>>? sourceItems, String? sourceTitle}) async {
    if (widget.previewOnly) return;
    List<Map<String, dynamic>> pickerItems = List<Map<String, dynamic>>.from(sourceItems ?? _items);
    if (_saving || _loading) return;
    var selectedDoc = _rows.where((r) => _s(r['id']) == _selectedDocumentId);
    if (selectedDoc.isEmpty || _s(selectedDoc.first['status']) != 'draft') {
      if (!(widget.kind == ErpOperationalKind.sales && _documentType == 'invoice')) {
        setState(() => _error = 'أنشئ مسودة أو اختر مستندًا بحالة مسودة أولًا.');
        return;
      }
      if (_company.text.trim().isEmpty) {
        setState(() => _error = 'أدخل معرّف الشركة ثم اضغط تحديث قبل جلب الأصناف.');
        return;
      }
      if (_partyId == null || _warehouseId == null) {
        setState(() => _error = 'اختر العميل والمخزن أولًا. تأكد من تحميل بيانات الشركة.');
        return;
      }
      if (_documentNumber.text.trim().isEmpty) {
        _documentNumber.text = 'S-' + DateTime.now().millisecondsSinceEpoch.toString();
      }
      await _createDraft();
      if (!mounted || _selectedDocumentId == null) return;
      selectedDoc = _rows.where((r) => _s(r['id']) == _selectedDocumentId);
      if (selectedDoc.isEmpty || _s(selectedDoc.first['status']) != 'draft') {
        setState(() => _error = 'لم يتم إنشاء مسودة صالحة؛ راجع رسالة الخطأ قبل اختيار الأصناف.');
        return;
      }
    }
    if (_warehouseId == null || _partyId == null || pickerItems.isEmpty) {
      setState(() => _error = 'حمّل بيانات الشركة واختر العميل والمخزن قبل اختيار الأصناف.');
      return;
    }

    setState(() { _loading = true; _error = null; _message = null; });
    List<Map<String, dynamic>> unitRows = [];
    List<Map<String, dynamic>> balanceRows = [];
    List<Map<String, dynamic>> reservationRows = [];
    List<Map<String, dynamic>> allBalanceRows = [];
    List<Map<String, dynamic>> allReservationRows = [];
    try {
      try {
        unitRows = await _repo.fetchUnits(
          companyId: _company.text.trim(),
          itemIds: _items.map((item) => _s(item['id'])).where((id) => id.isNotEmpty).toList(),
        );
      } catch (_) {
        // Older installations may not have optional packaging units configured yet.
        unitRows = [];
      }
      balanceRows = await _repo.fetchWarehouseBalances(
        companyId: _company.text.trim(), warehouseId: _warehouseId!,
      );
      reservationRows = await _repo.fetchActiveReservations(
        companyId: _company.text.trim(), warehouseId: _warehouseId!,
      );
      allBalanceRows = await Supabase.instance.client.from('erp_stock_balances').select('item_id,quantity_on_hand').eq('company_id',_company.text.trim());
      allReservationRows = await Supabase.instance.client.from('erp_stock_reservations').select('item_id,quantity_base').eq('company_id',_company.text.trim()).eq('status','active');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'تعذر تحميل أرصدة المخزن والحجوزات. طبّق ترحيل الوحدات والحجوزات قبل استخدام اختيار الأصناف: $error';
      });
      return;
    }
    if (!mounted) return;
    setState(() => _loading = false);

    final unitsByItem = <String, List<Map<String, dynamic>>>{};
    for (final unit in unitRows) {
      unitsByItem.putIfAbsent(_s(unit['item_id']), () => []).add(unit);
    }
    if (mounted) setState(() => _unitsByItem = unitsByItem);

    final actual = <String, double>{};
    final reserved = <String, double>{};
    final allActual = <String,double>{};
    final allReserved = <String,double>{};
    for (final row in balanceRows) {
      final id = _s(row['item_id']);
      actual[id] = (actual[id] ?? 0) + _n(row['quantity_on_hand']);
    }
    for (final row in reservationRows) {
      final id = _s(row['item_id']);
      reserved[id] = (reserved[id] ?? 0) + _n(row['quantity_base']);
    }
    for (final row in allBalanceRows) { final id=_s(row['item_id']); allActual[id]=(allActual[id]??0)+_n(row['quantity_on_hand']); }
    for (final row in allReservationRows) { final id=_s(row['item_id']); allReserved[id]=(allReserved[id]??0)+_n(row['quantity_base']); }

    final quantities = <String, TextEditingController>{};
    final quantityFocusNodes = <String, FocusNode>{};
    final unitFocusNodes = <String, FocusNode>{};
    final selectedUnits = <String, String>{};
    final pickerPolicyPrices = <String,double>{};
    final pickerPolicyLoading = <String>{};
    final search = TextEditingController();
    final searchFocusNode = FocusNode();
    bool pickerSearchLoading = false;
    void ensurePickerItem(Map<String, dynamic> item) {
      final id = _s(item['id']);
      if (quantities.containsKey(id)) return;
      final suggestedQuantity = sourceTitle == 'نواقص العميل'
          ? (_n(item['requested_quantity']) - _n(item['fulfilled_quantity'])).clamp(0, double.infinity)
          : 0.0;
      quantities[id] = TextEditingController(text: suggestedQuantity > 0 ? suggestedQuantity.toString() : '');
      quantityFocusNodes[id] = FocusNode(debugLabel: 'quantity-$id');
      unitFocusNodes[id] = FocusNode(debugLabel: 'unit-$id');
      final options = unitsByItem[id] ?? [];
      final preferredUnit = ErpItemUnitConversion.preferredSelectableUnit(
        itemBaseUnit: _s(item['base_unit']),
        units: options,
      );
      selectedUnits[id] = preferredUnit == null ? '' : _s(preferredUnit['id']);
    }
    for (final item in pickerItems) {
      ensurePickerItem(item);
    }

    List<Map<String, dynamic>>? picked;
    try {
      picked = await showDialog<List<Map<String, dynamic>>>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => Directionality(
          textDirection: TextDirection.rtl,
          child: StatefulBuilder(builder: (context, refresh) {
          final query = search.text.trim().toLowerCase();
          final visibleItems = pickerItems.where((item) {
            final haystack = '${_s(item['item_code'])} ${_s(item['item_name'])} ${_s(item['barcode'])}'.toLowerCase();
            return query.isEmpty || haystack.contains(query);
          }).toList();
          final selectedItems = pickerItems.where((item) {
            final quantity = double.tryParse(quantities[_s(item['id'])]!.text.trim()) ?? 0;
            return quantity > 0;
          }).toList();
          Future<void> resolvePickerPolicyPrice(Map<String,dynamic> item,String unitId,double qty) async {
            final id=_s(item['id']);
            if(widget.kind!=ErpOperationalKind.sales||pickerPolicyLoading.contains(id))return;
            pickerPolicyLoading.add(id);
            try {
              final resolved=await _repo.resolvePrice(companyId:_company.text.trim(),itemId:id,kind:'sale',quantity:qty>0?qty:1,partyId:_partyId,unitId:unitId.isEmpty?null:unitId);
              final offerPrice = _resolveCustomerOfferPrice(id,unitId,qty>0?qty:1);
              if(resolved!=null&&context.mounted)refresh(()=>pickerPolicyPrices[id]=offerPrice??_n(resolved['net_unit_price']));
            } catch (_) {} finally { pickerPolicyLoading.remove(id); }
          }
          void focusQuantityAt(int index) {
            if (visibleItems.isEmpty) return;
            final safeIndex = index.clamp(0, visibleItems.length - 1);
            quantityFocusNodes[_s(visibleItems[safeIndex]['id'])]?.requestFocus();
          }
          void focusUnitAt(int index) {
            if (visibleItems.isEmpty) return;
            final safeIndex = index.clamp(0, visibleItems.length - 1);
            unitFocusNodes[_s(visibleItems[safeIndex]['id'])]?.requestFocus();
          }

          List<Map<String, dynamic>> optionsFor(Map<String, dynamic> item) {
            final options = unitsByItem[_s(item['id'])] ?? [];
            if (options.isNotEmpty) return options;
            final base = _s(item['base_unit']).isEmpty ? 'وحدة' : _s(item['base_unit']);
            return [{'id': '', 'unit_code': base, 'unit_name': base, 'conversion_factor': 1, 'is_base_unit': true}];
          }

          List<Map<String, dynamic>> buildPickedResult() {
            final result = <Map<String, dynamic>>[];
            for (final item in selectedItems) {
              final id = _s(item['id']);
              final qty = double.tryParse(quantities[id]!.text.trim()) ?? 0;
              final options = optionsFor(item);
              final unitId = selectedUnits[id] ?? '';
              final unit = options.firstWhere((row) => _s(row['id']) == unitId, orElse: () => options.first);
              final factor = _n(unit['conversion_factor']) <= 0 ? 1.0 : _n(unit['conversion_factor']);
              final basePrice = widget.kind == ErpOperationalKind.purchase ? _n(item['purchase_price']) : _n(item['sale_price']);
              final offerPrice = sourceItems == null ? basePrice : _n(item['offer_price']);
              final minQuantity = sourceItems == null ? null : item['min_quantity'];
              final maxQuantity = sourceItems == null ? null : item['max_quantity'];
              final hasThreeLevels = options.any((row) => row['unit_level'] != null);
              final largestFactor = hasThreeLevels
                  ? options.map((row) => _n(row['conversion_factor'])).fold<double>(1, (a, b) => a > b ? a : b)
                  : 1.0;
              final resolvedPickerPrice = sourceItems == null ? pickerPolicyPrices[id] : null;
              final selectedUnitPrice = resolvedPickerPrice ?? (hasThreeLevels
                  ? ErpItemUnitConversion.priceForUnit(
                      majorUnitPrice: offerPrice,
                      selectedConversionFactor: factor,
                      largestConversionFactor: largestFactor,
                    )
                  : (factor > 1 ? offerPrice / factor : offerPrice));
              result.add({
                'item_id': id,
                'quantity': qty,
                'unit_id': unitId,
                'unit_name': _s(unit['unit_name']).isEmpty ? _s(unit['unit_code']) : _s(unit['unit_name']),
                'conversion_factor': factor,
                'unit_price': selectedUnitPrice,
                'fixed_unit_price': sourceItems == null ? resolvedPickerPrice : selectedUnitPrice,
                'min_quantity': minQuantity,
                'max_quantity': maxQuantity == null ? null : (_n(maxQuantity) / factor),
                'representative_incentive': _n(item['representative_incentive']),
                'customer_incentive': _n(item['customer_incentive']),
                'offer_title': sourceTitle,
                'shortage_id': item['shortage_id'],
                'campaign_item_id': item['campaign_item_id'],
                'discount': 0.0,
                'tax': 0.0,
              });
            }
            return result;
          }

          return Focus(
            autofocus: true,
            onKeyEvent: (node, event) {
              if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.f11) {
                if (selectedItems.isNotEmpty) Navigator.pop(dialogContext, buildPickedResult());
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: AlertDialog(
            title: Row(children: [
              Expanded(child: Text(sourceTitle == null ? 'اختيار الأصناف — F11' : 'اختيار الأصناف — ' + sourceTitle + ' (F11)', style: const TextStyle(color: Color(0xFF3E007D), fontWeight: FontWeight.w900))),
              Chip(label: Text('${selectedItems.length} صنف')),
            ]),
            content: SizedBox(
              width: 1240,
              height: 650,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                TextField(
      textAlignVertical: TextAlignVertical.center,
                  controller: search,
                  focusNode: searchFocusNode,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) async {
                    if (sourceItems != null) { focusQuantityAt(0); return; }
                    final term = search.text.trim();
                    refresh(() => pickerSearchLoading = true);
                    try {
                      final matches = await _repo.fetchItems(_company.text.trim(), pageSize: 500, search: term);
                      final units = await _repo.fetchUnits(
                        companyId: _company.text.trim(),
                        itemIds: matches.map((item) => _s(item['id'])).where((id) => id.isNotEmpty).toList(),
                      );
                      final selectedBeforeSearch = pickerItems.where((item) {
                        final controller = quantities[_s(item['id'])];
                        return controller != null && (double.tryParse(controller.text.trim()) ?? 0) > 0;
                      }).toList();
                      refresh(() {
                        for (final item in matches) { unitsByItem[_s(item['id'])] = <Map<String, dynamic>>[]; }
                        for (final unit in units) {
                          unitsByItem.putIfAbsent(_s(unit['item_id']), () => []).add(unit);
                        }
                        for (final item in matches) { ensurePickerItem(item); }
                        final matchedIds = matches.map((item) => _s(item['id'])).toSet();
                        pickerItems = <Map<String, dynamic>>[...matches, ...selectedBeforeSearch.where((item) => !matchedIds.contains(_s(item['id'])))];
                        pickerSearchLoading = false;
                      });
                    } catch (error) {
                      refresh(() => pickerSearchLoading = false);
                      if (mounted) setState(() => _error = 'تعذر البحث عن الأصناف على الخادم: $error');
                    }
                  },
                  onChanged: (_) => refresh(() {}),
                  decoration: const InputDecoration(
                    labelText: 'ابحث بالاسم أو الكود أو الباركود ثم اضغط Enter للبحث في كل الأصناف',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                  ),
                ),
                if (pickerSearchLoading) const LinearProgressIndicator(),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                  color: const Color(0xFFF2EAFB),
                  child: const Row(children: [
                    SizedBox(width: 95, child: Text('الكود', style: TextStyle(fontWeight: FontWeight.w900))),
                    SizedBox(width: 190, child: Text('اسم الصنف', style: TextStyle(fontWeight: FontWeight.w900))),
                    SizedBox(width: 85, child: Text('سعر الصنف', style: TextStyle(fontWeight: FontWeight.w900))),
                    SizedBox(width: 90, child: Text('سعر السياسة', style: TextStyle(fontWeight: FontWeight.w900))),
                    SizedBox(width: 75, child: Text('فعلي', style: TextStyle(fontWeight: FontWeight.w900))),
                    SizedBox(width: 75, child: Text('محجوز', style: TextStyle(fontWeight: FontWeight.w900))),
                    SizedBox(width: 75, child: Text('متاح', style: TextStyle(fontWeight: FontWeight.w900))),
                    SizedBox(width: 90, child: Text('متاح بكل المخازن', style: TextStyle(fontWeight: FontWeight.w900))),
                    SizedBox(width: 190, child: Text('الوحدة', style: TextStyle(fontWeight: FontWeight.w900))),
                    SizedBox(width: 110, child: Text('الكمية', style: TextStyle(fontWeight: FontWeight.w900))),
                  ]),
                ),
                const SizedBox(height: 4),
                Expanded(child: ListView.builder(
                  itemCount: visibleItems.length,
                  itemBuilder: (context, itemIndex) {
                    final item = visibleItems[itemIndex];
                    final id = _s(item['id']);
                    final options = optionsFor(item);
                    final selectedUnitId = selectedUnits[id] ?? '';
                    final selectedUnit = options.firstWhere(
                      (unit) => _s(unit['id']) == selectedUnitId,
                      orElse: () => options.first,
                    );
                    final factor = _n(selectedUnit['conversion_factor']) <= 0 ? 1.0 : _n(selectedUnit['conversion_factor']);
                    final onHand = actual[id] ?? 0;
                    final held = reserved[id] ?? 0;
                    final available = onHand - held;
                    final totalAvailable = (allActual[id]??0)-(allReserved[id]??0);
                    final baseDisplayPrice = sourceItems != null ? _n(item['offer_price']) : (widget.kind == ErpOperationalKind.purchase
                        ? _n(item['purchase_price']) : _n(item['sale_price']));
                    final price = factor > 1 ? baseDisplayPrice / factor : baseDisplayPrice;
                    if(widget.kind==ErpOperationalKind.sales&&!pickerPolicyPrices.containsKey(id)&&!pickerPolicyLoading.contains(id)){resolvePickerPolicyPrice(item,selectedUnitId,1);}
                    final sourceDetails = sourceItems == null ? '' :
                        'سعر الصنف: ' + _money(item['sale_price']) + ' | سعر العرض: ' + _money(item['offer_price']) +
                        ' | أقل كمية: ' + _money(item['min_quantity']) + ' | أعلى كمية: ' +
                        (_s(item['max_quantity']).isEmpty ? 'مفتوح' : _money(item['max_quantity'])) +
                        (_s(item['offer_type']) == 'slow_moving' ? ' | حافز المندوب: ' + _money(item['representative_incentive']) + ' | حافز العميل: ' + _money(item['customer_incentive']) : '');
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: (quantities[id]!.text.trim().isNotEmpty ? const Color(0xFFFFF3DB) : Colors.white),
                        border: const Border(bottom: BorderSide(color: Color(0xFFE9E2EF))),
                      ),
                      child: Row(children: [
                        SizedBox(width: 95, child: Text(_s(item['item_code']), maxLines: 1, overflow: TextOverflow.ellipsis)),
                        SizedBox(width: 190, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(_s(item['item_name']), maxLines: 2, overflow: TextOverflow.ellipsis),
                          if (sourceItems != null) Text(sourceDetails, maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Color(0xFF3E007D))),
                        ])),
                        SizedBox(width: 85, child: Text(_money(price))),
                        SizedBox(width: 90, child: Text(_money(sourceItems != null ? _n(item['offer_price']) : (pickerPolicyPrices[id] ?? price)))),
                        SizedBox(width: 75, child: Text(_money(onHand))),
                        SizedBox(width: 75, child: Text(_money(held), style: const TextStyle(color: Color(0xFFB56B00)))),
                        SizedBox(width: 75, child: Text(_money(available), style: TextStyle(color: available < 0 ? Colors.red : const Color(0xFF3E007D), fontWeight: FontWeight.w800))),
                        SizedBox(width: 90, child: Text(_money(totalAvailable), style: const TextStyle(fontWeight: FontWeight.w800))),
                        SizedBox(width: 190, child: Focus(
                          focusNode: unitFocusNodes[id],
                          onKeyEvent: (node, event) {
                            if (event is KeyDownEvent) {
                              if (event.logicalKey == LogicalKeyboardKey.enter ||
                                  event.logicalKey == LogicalKeyboardKey.numpadEnter ||
                                  event.logicalKey == LogicalKeyboardKey.arrowLeft) {
                                quantityFocusNodes[id]?.requestFocus();
                                return KeyEventResult.handled;
                              }
                              if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
                                focusUnitAt(itemIndex - 1);
                                return KeyEventResult.handled;
                              }
                              if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
                                focusUnitAt(itemIndex + 1);
                                return KeyEventResult.handled;
                              }
                            }
                            return KeyEventResult.ignored;
                          },
                          child: DropdownButtonFormField<String>(
                            itemHeight: 48,
                            value: selectedUnitId,
                            isDense: true,
                            isExpanded: true,
                            decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 7)),
                            items: options.map((unit) => DropdownMenuItem<String>(
                              value: _s(unit['id']),
                              child: Text(_s(unit['unit_name']).isEmpty ? _s(unit['unit_code']) : _s(unit['unit_name']), overflow: TextOverflow.ellipsis),
                            )).toList(),
                            onChanged: (value) { final next=value??''; refresh(() => selectedUnits[id] = next); resolvePickerPolicyPrice(item,next,double.tryParse(quantities[id]!.text.trim())??1); },
                          ),
                        )),
                        const SizedBox(width: 8),
                        SizedBox(width: 102, child: Focus(
                          focusNode: quantityFocusNodes[id],
                          onKeyEvent: (node, event) {
                            if (event is KeyDownEvent) {
                              if (event.logicalKey == LogicalKeyboardKey.enter ||
                                  event.logicalKey == LogicalKeyboardKey.numpadEnter ||
                                  event.logicalKey == LogicalKeyboardKey.arrowDown) {
                                focusQuantityAt(itemIndex + 1);
                                return KeyEventResult.handled;
                              }
                              if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
                                if (itemIndex == 0) {
                                  searchFocusNode.requestFocus();
                                } else {
                                  focusQuantityAt(itemIndex - 1);
                                }
                                return KeyEventResult.handled;
                              }
                              if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
                                unitFocusNodes[id]?.requestFocus();
                                return KeyEventResult.handled;
                              }
                            }
                            return KeyEventResult.ignored;
                          },
                          child: TextField(
      textAlignVertical: TextAlignVertical.center,
                            controller: quantities[id],
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            textInputAction: TextInputAction.next,
                            onSubmitted: (_) => focusQuantityAt(itemIndex + 1),
                            onChanged: (value) { refresh(() {}); resolvePickerPolicyPrice(item,selectedUnitId,double.tryParse(value)??1); },
                            decoration: const InputDecoration(hintText: '0', isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8)),
                          ),
                        )),
                        const SizedBox(width: 8),
                        SizedBox(width: 95, child: Text('× ${_money(factor)}', style: const TextStyle(color: Colors.black54, fontSize: 11))),
                      ]),
                    );
                  },
                )),
                const SizedBox(height: 8),
                const Text('معاينة البنود المحددة', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF3E007D))),
                const SizedBox(height: 4),
                Container(
                  height: 145,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(color: const Color(0xFFF8F5FC), borderRadius: BorderRadius.circular(8)),
                  child: selectedItems.isEmpty
                      ? const Center(child: Text('اكتب كمية بجوار الصنف لإضافته إلى المعاينة.'))
                      : Column(children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                            color: const Color(0xFFF2EAFB),
                            child: const Row(children: [
                              SizedBox(width: 85, child: Text('الكود', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11))),
                              Expanded(child: Text('اسم الصنف', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11))),
                              SizedBox(width: 90, child: Text('الوحدة', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11))),
                              SizedBox(width: 68, child: Text('الكمية', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11))),
                              SizedBox(width: 78, child: Text('السعر', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11))),
                              SizedBox(width: 40, child: Text('حذف', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11))),
                            ]),
                          ),
                          Expanded(child: ListView(children: selectedItems.map((item) {
                            final id = _s(item['id']);
                            final qty = double.tryParse(quantities[id]!.text.trim()) ?? 0;
                            final options = optionsFor(item);
                            final unitId = selectedUnits[id] ?? '';
                            final unit = options.firstWhere((row) => _s(row['id']) == unitId, orElse: () => options.first);
                            final factor = _n(unit['conversion_factor']) <= 0 ? 1.0 : _n(unit['conversion_factor']);
                            final itemPrice = sourceItems != null ? _n(item['offer_price']) : (widget.kind == ErpOperationalKind.purchase ? _n(item['purchase_price']) : _n(item['sale_price']));
                            final unitPrice = factor > 1 ? itemPrice / factor : itemPrice;
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFE9E2EF)))),
                              child: Row(children: [
                                SizedBox(width: 85, child: Text(_s(item['item_code']), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11))),
                                Expanded(child: Text(_s(item['item_name']), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11))),
                                SizedBox(width: 90, child: Text(_s(unit['unit_name']).isEmpty ? _s(unit['unit_code']) : _s(unit['unit_name']), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11))),
                                SizedBox(width: 68, child: Text(_money(qty), style: const TextStyle(fontSize: 11))),
                                SizedBox(width: 78, child: Text(_money(unitPrice), style: const TextStyle(fontSize: 11))),
                                SizedBox(width: 40, child: IconButton(
                                  tooltip: 'حذف من المعاينة',
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(minWidth: 32, minHeight: 54),
                                  onPressed: () async {
                                    final confirmed = await showDialog<bool>(
                                      context: dialogContext,
                                      builder: (confirmContext) => AlertDialog(
                                        title: const Text('تأكيد إزالة الصنف من المعاينة'),
                                        content: Text('هل تريد إزالة «${_s(item['item_name'])}» من قائمة الاختيار الحالية؟'),
                                        actions: [
                                          TextButton(onPressed: () => Navigator.pop(confirmContext, false), child: const Text('No / لا')),
                                          FilledButton(
                                            style: FilledButton.styleFrom(backgroundColor: Colors.red),
                                            onPressed: () => Navigator.pop(confirmContext, true),
                                            child: const Text('Yes / نعم، أزل الصنف'),
                                          ),
                                        ],
                                      ),
                                    );
                                    if (confirmed == true) { quantities[id]!.clear(); refresh(() {}); }
                                  },
                                  icon: const Icon(Icons.delete_forever_rounded, color: Colors.red, size: 20),
                                )),
                              ]),
                            );
                          }).toList())),
                        ]),
                ),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
              FilledButton.icon(
                onPressed: selectedItems.isEmpty ? null : () => Navigator.pop(dialogContext, buildPickedResult()),
                icon: const Icon(Icons.check_circle_outline),
                label: const Text('موافق وإضافة البنود (F1)'),
              ),
            ],
          ),
          );
          }),
        ),
      );
    } finally {
      search.dispose();
      searchFocusNode.dispose();
      for (final controller in quantities.values) {
        controller.dispose();
      }
      for (final node in quantityFocusNodes.values) {
        node.dispose();
      }
      for (final node in unitFocusNodes.values) {
        node.dispose();
      }
    }

    if (picked == null || picked.isEmpty || !mounted) return;
    setState(() { _saving = true; _error = null; _message = null; });
    try {
      final selectedPartyId = _s(widget.kind == ErpOperationalKind.purchase
          ? selectedDoc.first['supplier_id']
          : selectedDoc.first['customer_id']);
      if (selectedPartyId.isEmpty) {
        throw StateError('المستند لا يحتوي على مورد أو عميل صالح للتسعير.');
      }
      final pricedLines = <Map<String, Object?>>[];
      for (final line in picked) {
        final itemId = _s(line['item_id']);
        final quantity = _n(line['quantity']);
        final factor = _n(line['conversion_factor']) <= 0 ? 1.0 : _n(line['conversion_factor']);
        final fixedOfferPrice = line['fixed_unit_price'];
        if (fixedOfferPrice != null) {
          final minQty = line['min_quantity'] == null ? 0.0 : _n(line['min_quantity']);
          final maxQty = line['max_quantity'] == null || _s(line['max_quantity']).isEmpty ? double.infinity : _n(line['max_quantity']);
          if (quantity < minQty || quantity > maxQty) {
            throw ArgumentError('كمية الصنف $itemId يجب أن تكون بين ${minQty.toStringAsFixed(2)} و ${maxQty.isInfinite ? 'غير محدد' : maxQty.toStringAsFixed(2)} حسب شروط العرض.');
          }
        }
        final itemUnits = _unitsByItem[itemId] ?? <Map<String, dynamic>>[];
        final hasThreeLevels = itemUnits.any((unit) => unit['unit_level'] != null);
        final largestFactor = hasThreeLevels
            ? itemUnits.map((unit) => _n(unit['conversion_factor']))
                .fold<double>(1, (a, b) => a > b ? a : b)
            : 1.0;
        final selectedUnitId = _s(line['unit_id']);
        final resolved = fixedOfferPrice != null ? <String, dynamic>{
          'base_unit_price': fixedOfferPrice,
          'net_unit_price': fixedOfferPrice,
          'discount_percent': 0,
        } : await _repo.resolvePrice(
          companyId: _company.text.trim(),
          itemId: itemId,
          kind: widget.kind == ErpOperationalKind.purchase ? 'purchase' : 'sale',
          quantity: hasThreeLevels ? quantity : quantity * factor,
          partyId: selectedPartyId,
          unitId: selectedUnitId.isEmpty ? null : selectedUnitId,
        );
        if (resolved == null) {
          throw StateError('لم يتمكن النظام من تحديد سياسة التسعير للصنف $itemId.');
        }
        final unitPrice = fixedOfferPrice != null
            ? _n(fixedOfferPrice)
            : _n(resolved['base_unit_price']) / (hasThreeLevels ? 1 : factor);
        final discountPercent = 0.0;
        final discount = 0.0;
        final item = _items.firstWhere((row) => _s(row['id']) == itemId, orElse: () => <String, dynamic>{});
        final majorUnitPrice = widget.kind == ErpOperationalKind.purchase ? _n(item['purchase_price']) : _n(item['sale_price']);
        final basePrice = hasThreeLevels
            ? ErpItemUnitConversion.priceForUnit(
                majorUnitPrice: majorUnitPrice,
                selectedConversionFactor: 1,
                largestConversionFactor: largestFactor,
              )
            : majorUnitPrice / factor;
        final adjustedPrice = fixedOfferPrice != null
            ? _n(fixedOfferPrice)
            : _n(resolved['net_unit_price']) / (hasThreeLevels ? 1 : factor);
        final taxRate = widget.kind == ErpOperationalKind.sales ? _n(item['tax_rate']) : 0.0;
        final tax = ((quantity * adjustedPrice - discount).clamp(0, double.infinity)) * (_isTaxInvoice ? taxRate : 0.0) / 100;
        pricedLines.add({
          'item_id': itemId,
          'quantity': quantity,
          'unit_id': _s(line['unit_id']).isEmpty ? null : line['unit_id'],
          'base_price': basePrice,
          'policy_price': adjustedPrice,
          'adjusted_price': adjustedPrice,
          'discount_percent': discountPercent,
          'discount_limit': _n(item['discount_limit']),
          'conversion_factor': factor,
          'unit_price': adjustedPrice,
          'discount': discount,
          'tax': tax,
          'tax_rate': taxRate,
          'representative_incentive': _n(line['representative_incentive']),
          'customer_incentive': _n(line['customer_incentive']),
          'offer_title': _s(line['offer_title']),
          'campaign_item_id': line['campaign_item_id'],
          'shortage_id': line['shortage_id'],
        });
      }
      if (!mounted) return;
      setState(() {
        _saving = false;
        _pendingLines = [
          ..._pendingLines,
          ...pricedLines.map((line) => <String, dynamic>{
            ...line,
            'item_code': _s(_items.firstWhere((item) => _s(item['id']) == _s(line['item_id']), orElse: () => {})['item_code']),
            'item_name': _s(_items.firstWhere((item) => _s(item['id']) == _s(line['item_id']), orElse: () => {})['item_name']),
            'unit_name': _s(picked!.firstWhere((pickedLine) => _s(pickedLine['item_id']) == _s(line['item_id']), orElse: () => {})['unit_name']),
          }),
        ];
        final subtotal = _pendingLines.fold<double>(0, (sum, line) => sum + _n(line['quantity']) * _n(line['unit_price']));
        final percent = double.tryParse(_invoiceDiscountPercent.text.trim()) ?? 0;
        if (percent > 0) {
          _invoiceDiscountAmount.text = (subtotal * percent / 100).toStringAsFixed(2);
        }
        _recalculatePendingTax();
        _message = 'تم نقل الأصناف إلى جريد معاينة الفاتورة. لن تُحفظ في قاعدة البيانات إلا بعد الضغط على «موافقة وحفظ الأصناف».';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() { _saving = false; _error = 'لم تُحفظ البنود المحددة؛ ألغت قاعدة البيانات العملية كاملة عند فشل التحقق أو الحجز: $error'; });
    }
  }

  Future<void> _savePendingLines() async {
    if (widget.previewOnly) return;
    if (_selectedDocumentId == null || _pendingLines.isEmpty) {
      setState(() => _error = 'اختر الأصناف باستخدام F1 أولًا قبل الحفظ.');
      return;
    }
    final selected = _rows.where((row) => _s(row['id']) == _selectedDocumentId);
    if (selected.isEmpty || _s(selected.first['status']) != 'draft') {
      setState(() => _error = 'لا يمكن حفظ الأصناف إلا داخل فاتورة بحالة مسودة.');
      return;
    }
    setState(() { _saving = true; _error = null; _message = null; });
    try {
      final grossTotal = _pendingLines.fold<double>(0, (sum, line) => sum + _n(line['quantity']) * _n(line['unit_price']));
      final currentLineDiscounts = _pendingLines.fold<double>(0, (sum, line) => sum + _n(line['discount']));
      final invoiceDiscount = widget.kind == ErpOperationalKind.sales && _documentType == 'invoice'
          ? (double.tryParse(_invoiceDiscountAmount.text.trim()) ?? 0)
          : 0.0;
      final maxDiscount = (grossTotal - currentLineDiscounts).clamp(0, double.infinity);
      if (widget.kind == ErpOperationalKind.sales && _documentType == 'invoice') {
        final userId = Supabase.instance.client.auth.currentUser?.id;
        if (userId != null) {
          final limitRow = await Supabase.instance.client.from('erp_sales_user_discount_limits')
              .select('max_item_discount_percent,max_invoice_discount_percent,max_monthly_discount_percent')
              .eq('company_id',_company.text.trim()).eq('user_id',userId).eq('is_active',true).maybeSingle();
          final maxItem = _n(limitRow?['max_item_discount_percent']);
          final maxInvoice = _n(limitRow?['max_invoice_discount_percent']);
          final maxMonthly = _n(limitRow?['max_monthly_discount_percent']);
          final maxLinePercent = _pendingLines.fold<double>(0,(current,line)=>current>_n(line['discount_percent'])?current:_n(line['discount_percent']));
          final invoicePercent = grossTotal<=0?0.0:invoiceDiscount*100/grossTotal;
          if (maxLinePercent > maxItem + 0.0001) throw ArgumentError('تجاوز خصم أحد الأصناف الحد المسموح للمستخدم (' + maxItem.toStringAsFixed(2) + '%).');
          if (invoicePercent > maxInvoice + 0.0001) throw ArgumentError('تجاوز خصم الفاتورة الحد المسموح للمستخدم (' + maxInvoice.toStringAsFixed(2) + '%).');
          final monthStart = DateTime(DateTime.now().year,DateTime.now().month,1).toIso8601String().substring(0,10);
          final monthlyRows = await Supabase.instance.client.from('erp_sales_documents')
              .select('subtotal,discount_total').eq('company_id',_company.text.trim())
              .eq('created_by',userId).eq('status','posted').gte('document_date',monthStart);
          final usedBase = (monthlyRows as List).fold<double>(0,(sum,row)=>sum+_n(row['subtotal']));
          final usedDiscount = (monthlyRows as List).fold<double>(0,(sum,row)=>sum+_n(row['discount_total']));
          final projectedMonthlyPercent = (usedBase+grossTotal)<=0?0.0:(usedDiscount+currentLineDiscounts+invoiceDiscount)*100/(usedBase+grossTotal);
          if (projectedMonthlyPercent > maxMonthly + 0.0001) throw ArgumentError('تجاوز إجمالي خصومات الشهر الحد المسموح للمستخدم (' + maxMonthly.toStringAsFixed(2) + '%).');
        }
      }
      if (invoiceDiscount < 0 || invoiceDiscount > maxDiscount + 0.005) {
        throw ArgumentError('خصم الفاتورة يجب أن يكون بين صفر وصافي قيمة الأصناف بعد خصوماتها؛ الحد المتاح ${maxDiscount.toStringAsFixed(2)}.');
      }
      var remainingInvoiceDiscount = invoiceDiscount;
      final payload = <Map<String, Object?>>[];
      for (var index = 0; index < _pendingLines.length; index++) {
        final line = _pendingLines[index];
        final gross = _n(line['quantity']) * _n(line['unit_price']);
        final allocatedDiscount = index == _pendingLines.length - 1
            ? remainingInvoiceDiscount
            : (grossTotal <= 0 ? 0.0 : (invoiceDiscount * gross / grossTotal * 100).roundToDouble() / 100);
        remainingInvoiceDiscount = (remainingInvoiceDiscount - allocatedDiscount).clamp(0, double.infinity);
        final totalDiscount = _n(line['discount']) + allocatedDiscount;
        if (totalDiscount > gross + 0.005) throw ArgumentError('خصم السطر أكبر من قيمة الصنف.');
        final taxRate = widget.kind == ErpOperationalKind.sales && _isTaxInvoice ? _n(line['tax_rate']) : 0.0;
        final taxableBase = (gross - totalDiscount).clamp(0, double.infinity);
        final taxAmount = (taxableBase * taxRate / 100 * 100).roundToDouble() / 100;
        payload.add({
          'item_id': line['item_id'],
          'quantity': line['quantity'],
          'unit_id': line['unit_id'],
          'unit_price': line['unit_price'],
          'discount': totalDiscount,
          'tax': taxAmount,
          'policy_unit_price': line['policy_price'] ?? line['unit_price'],
          'pricing_limit': line['discount_limit'] ?? 0,
          'tax_rate': line['tax_rate'] ?? 0,
          'discount_percent': line['discount_percent'] ?? 0,
          'invoice_discount_share': allocatedDiscount,
          'campaign_item_id': line['campaign_item_id'],
          'shortage_id': line['shortage_id'],
        });
      }
      final count = await _repo.addLinesAtomically(
        documentId: _selectedDocumentId!,
        kind: widget.kind,
        lines: payload,
      );
      if (widget.kind == ErpOperationalKind.sales && _documentType == 'invoice') {
        await Supabase.instance.client.from('erp_sales_documents').update({
          'document_date': _documentDate.toIso8601String().substring(0,10),
          'delivery_period_id': _deliveryPeriodId,
          'delivery_date': _deliveryDate.toIso8601String().substring(0,10),
          'invoice_expenses': _n(_invoiceExpenses.text),
          'invoice_discount_amount': invoiceDiscount,
          'invoice_discount_percent': grossTotal<=0?0.0:invoiceDiscount*100/grossTotal,
          'grand_total': grossTotal - currentLineDiscounts - invoiceDiscount + _pendingLines.fold<double>(0,(sum,line)=>sum+_n(line['tax'])) + _n(_invoiceExpenses.text),
        }).eq('id', _selectedDocumentId!).eq('company_id', _company.text.trim()).eq('status', 'draft');
      }
      if (!mounted) return;
      setState(() {
        _saving = false;
        _pendingLines = [];
        _invoiceDiscountAmount.text = '0';
        _invoiceDiscountPercent.text = '0';
        _message = 'تم حفظ $count صنفًا في الفاتورة بنجاح.';
      });
      await _load(clearMessage: false);
      if (mounted && _selectedDocumentId != null) await _loadLines(_selectedDocumentId!);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'تعذر حفظ الأصناف؛ ما زالت بيانات المعاينة موجودة ولم يتم حذفها: $error';
      });
    }
  }

  Future<void> _addLine() async {
    final selected = _rows.where((r) => _s(r['id']) == _selectedDocumentId);
    if (selected.isEmpty || _s(selected.first['status']) != 'draft') {
      setState(() => _error = 'اختر مستندًا بحالة مسودة لإضافة بند.');
      return;
    }
    final quantity = double.tryParse(_quantity.text.trim()) ?? -1;
    final price = double.tryParse(_unitPrice.text.trim()) ?? -1;
    final discount = double.tryParse(_discount.text.trim()) ?? -1;
    final tax = double.tryParse(_tax.text.trim()) ?? -1;
    if (_itemId == null) { setState(() => _error = 'اختر الصنف.'); return; }
    setState(() { _saving = true; _error = null; _message = null; });
    try {
      await _repo.addLine(documentId: _selectedDocumentId!, kind: widget.kind,
        itemId: _itemId!, quantity: quantity, unitPrice: price, discount: discount, tax: tax);
      if (!mounted) return;
      setState(() { _saving = false; _message = 'تمت إضافة البند وتحديث إجمالي المستند.'; });
      await _load(clearMessage: false);
      if (mounted && _selectedDocumentId != null) await _loadLines(_selectedDocumentId!);
    } catch (e) {
      if (!mounted) return;
      setState(() { _saving = false; _error = 'تعذرت إضافة البند: $e'; });
    }
  }

  Future<void> _loadLines(String documentId) async {
    if (widget.previewOnly) return;
    try {
      final rows = await _repo.fetchLines(documentId, widget.kind);
      if (mounted) setState(() => _lines = rows);
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر تحميل بنود المستند: $e');
    }
  }

  Future<void> _postAccounting(Map<String, dynamic> row) async {
    if (widget.previewOnly) return;
    final number = _s(row['document_number']);
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('ترحيل الأثر المحاسبي'),
      content: Text('سيُنشأ قيد يومية مرتبط بالمستند $number اعتمادًا على خريطة الحسابات التشغيلية وتكلفة حركات المخزون. يمكن تكرار الطلب بأمان بعد نجاحه.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إنشاء القيد')),
      ],
    ));
    if (yes != true || !mounted) return;
    setState(() { _loading = true; _error = null; _message = null; });
    try {
      final id = await _accountingRepo.postDocumentAccounting(
        _s(row['id']), widget.kind == ErpOperationalKind.purchase ? 'purchase' : 'sales',
      );
      if (!mounted) return;
      setState(() { _loading = false; _message = 'تم إنشاء/تأكيد القيد المحاسبي للمستند $number. رقم معرّف القيد: $id'; });
      await _load(clearMessage: false);
    } catch (e) {
      if (!mounted) return;
      setState(() { _loading = false; _error = 'تعذر ترحيل الأثر المحاسبي: $e'; });
    }
  }

  Future<void> _post(Map<String, dynamic> row) async {
    if (widget.previewOnly) return;
    final number = _s(row['document_number']);    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('تأكيد الترحيل'),
      content: Text('سيتم ترحيل المستند $number وإنشاء حركات مخزنية فعلية. لا يمكن إعادة ترحيله بعد نجاح العملية.'),      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ترحيل')),      ],
    ));
    if (yes != true || !mounted) return;
    setState(() { _loading = true; _error = null; _message = null; });
    try {
      await _repo.postDocument(_s(row['id']), widget.kind);
      if (!mounted) return;
      setState(() { _loading = false; _message = 'تم ترحيل المستند $number وتسجيل حركات المخزون.'; });
      await _load(clearMessage: false);
    } catch (e) {
      if (!mounted) return;
      setState(() { _loading = false; _error = 'تعذر ترحيل المستند: $e'; });
    }
  }

  void _showSalesQuickPreview() {
    if (widget.previewOnly) return;
    final rows = _pendingLines.isNotEmpty ? _pendingLines : _lines;
    showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: Text('معاينة ' + _salesDocumentTitle(_documentType)),
      content: SizedBox(width: 650, child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('رقم المستند: ' + _documentNumber.text),
        Text('العميل: ' + _partyCode.text),
        const Divider(),
        if (rows.isEmpty) const Text('لا توجد بنود للمعاينة.'),
        ...rows.map((line) => Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(_s(line['item_name']) + ' • كمية ' + _money(line['quantity']) + ' • سعر ' + _money(line['unit_price'])))),
        const Divider(),
        Text('الإجمالي: ' + _money(rows.fold<double>(0, (sum, line) => sum + _n(line['quantity']) * _n(line['unit_price']))) + ' ج.م'),
      ]))),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق'))],
    ));
  }

  Future<void> _printSalesQuickPdf() async {
    if (widget.previewOnly) return;
    try {
      final rows = _pendingLines.isNotEmpty ? _pendingLines : _lines;
      final font = pw.Font.ttf(await rootBundle.load('assets/fonts/Tajawal.ttf'));
      final pdf = pw.Document();
      pdf.addPage(pw.MultiPage(header: ErpPrintSupport.header, footer: ErpPrintSupport.footer, textDirection: pw.TextDirection.rtl, theme: pw.ThemeData.withFont(base: font, bold: font), build: (_) => [
        ErpPrintSupport.text('Silsila - ' + _salesDocumentTitle(_documentType), style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 8),
        ErpPrintSupport.text('Document: ' + _documentNumber.text),
        pw.TableHelper.fromTextArray(headers: ['Item', 'Quantity', 'Unit price', 'Total'], data: ErpPrintSupport.normalizeTable(rows.map((line) => [_s(line['item_name']), _money(line['quantity']), _money(line['unit_price']), _money(_n(line['quantity']) * _n(line['unit_price']))]).toList())),
        pw.SizedBox(height: 8),
        ErpPrintSupport.text('Total: ' + _money(rows.fold<double>(0, (sum, line) => sum + _n(line['quantity']) * _n(line['unit_price'])))),
      ]));
      await Printing.layoutPdf(onLayout: (_) async => pdf.save());
    } catch (e) { if (mounted) setState(() => _error = 'تعذرت الطباعة أو إنشاء PDF: ' + e.toString()); }
  }

  Future<void> _importSalesQuickExcel() async {
    if (widget.previewOnly) return;
    if (_selectedDocumentId == null) { setState(() => _error = 'أنشئ مسودة أو اختر فاتورة بحالة مسودة قبل استيراد الأصناف.'); return; }
    try {
      final picked = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: const ['xlsx'], withData: true);
      if (picked == null || picked.files.isEmpty) return;
      final bytes = picked.files.single.bytes;
      if (bytes == null || bytes.isEmpty) throw StateError('تعذر قراءة ملف Excel.');
      final book = excel.Excel.decodeBytes(bytes);
      final sheets = book.tables.values.where((sheet) => sheet.rows.isNotEmpty).toList();
      if (sheets.isEmpty) throw StateError('ملف Excel فارغ.');
      final rows = sheets.first.rows;
      final headers = rows.first.map((cell) => (cell?.value?.toString() ?? '').trim().toLowerCase()).toList();
      final codeCol = headers.indexWhere((h) => ['كود الصنف', 'الكود', 'item code', 'code', 'barcode'].contains(h));
      final nameCol = headers.indexWhere((h) => ['اسم الصنف', 'الصنف', 'item name', 'item'].contains(h));
      final qtyCol = headers.indexWhere((h) => ['الكمية', 'qty', 'quantity'].contains(h));
      final priceCol = headers.indexWhere((h) => ['سعر الوحدة', 'السعر', 'unit price', 'price'].contains(h));
      if (qtyCol < 0 || (codeCol < 0 && nameCol < 0)) throw StateError('يلزم عمود كود/اسم الصنف وعمود الكمية.');
      String valueAt(List<excel.Data?> row, int col) => col >= 0 && col < row.length ? (row[col]?.value?.toString().trim() ?? '') : '';
      final added = <Map<String, dynamic>>[];
      final seenItemIds = <String>{
        ..._lines.map((line) => _s(line['item_id'])),
        ..._pendingLines.map((line) => _s(line['item_id'])),
      }..remove('');
      var duplicates = 0, invalid = 0;
      for (final row in rows.skip(1)) {
        final code = valueAt(row, codeCol).toLowerCase();
        final name = valueAt(row, nameCol).toLowerCase();
        if (code.isEmpty && name.isEmpty && valueAt(row, qtyCol).isEmpty) continue;
        final matches = _items.where((item) => (code.isNotEmpty && (code == _s(item['item_code']).toLowerCase() || code == _s(item['barcode']).toLowerCase())) || (name.isNotEmpty && name == _s(item['item_name']).toLowerCase()));
        if (matches.isEmpty) { invalid++; continue; }
        final item = matches.first;
        final itemId = _s(item['id']);
        final qty = double.tryParse(valueAt(row, qtyCol).replaceAll(',', '.')) ?? 0;
        if (qty <= 0) { invalid++; continue; }
        if (!seenItemIds.add(itemId)) { duplicates++; continue; }
        final basePrice = widget.kind == ErpOperationalKind.purchase ? _n(item['purchase_price']) : _n(item['sale_price']);
        final importedPrice = double.tryParse(valueAt(row, priceCol).replaceAll(',', '.')) ?? basePrice;
        added.add({'item_id': itemId, 'item_code': _s(item['item_code']), 'item_name': _s(item['item_name']), 'quantity': qty, 'unit_id': '', 'unit_name': (_s(item['base_unit']).trim().isEmpty ? 'وحدة' : _s(item['base_unit'])), 'conversion_factor': 1.0, 'unit_price': importedPrice, 'discount': 0.0, 'tax': 0.0});
      }
      if (added.isEmpty) throw StateError('لم تُضف بنودًا جديدة. المكرر: $duplicates، غير الصالح أو غير المطابق: $invalid.');
      if (mounted) setState(() { _pendingLines = [..._pendingLines, ...added]; _message = 'تم استيراد ' + added.length.toString() + ' بندًا جديدًا؛ تم تجاوز ' + duplicates.toString() + ' مكررًا و' + invalid.toString() + ' صف غير صالح/غير مطابق. راجع المعاينة ثم احفظ.'; });
    } catch (e) { if (mounted) setState(() => _error = 'تعذر استيراد Excel: ' + e.toString()); }
  }

  Future<void> _exportOperationalDocuments() async {
    if (widget.previewOnly) return;
    try {
      final sourceLines = _pendingLines.isNotEmpty ? _pendingLines : _lines;
      final importTemplateRows = sourceLines.map((line) {
        final item = _items.firstWhere((candidate) => _s(candidate['id']) == _s(line['item_id']), orElse: () => <String, dynamic>{});
        return <String, dynamic>{
          'item_code': _s(item['item_code']).isNotEmpty ? _s(item['item_code']) : _s(line['item_code']),
          'item_name': _s(item['item_name']).isNotEmpty ? _s(item['item_name']) : _s(line['item_name']),
          'quantity': line['quantity'],
          'unit_price': line['unit_price'],
        };
      }).toList();
      await exportErpExcel(
        fileName: widget.kind == ErpOperationalKind.sales ? 'silsila_sales_documents' : 'silsila_purchase_documents',
        sheets: {
          // First non-empty sheet matches the exact headers consumed by the invoice item importer.
          'قالب استيراد البنود': importTemplateRows,
          'المستندات': _rows,
          'بنود المستند المحدد': _lines,
          'بنود المعاينة غير المحفوظة': _pendingLines,
        },
        columns: {
          'قالب استيراد البنود': {
            'كود الصنف': 'item_code',
            'اسم الصنف': 'item_name',
            'الكمية': 'quantity',
            'سعر الوحدة': 'unit_price',
          },
          'المستندات': {
            'معرف المستند': 'id',
            'رقم المستند': 'document_number',
            'المسلسل الآلي': 'auto_number',
            'نوع المستند': 'document_type',
            'التاريخ': 'document_date',
            'معرف العميل': 'customer_id',
            'معرف المورد': 'supplier_id',
            'معرف المخزن': 'warehouse_id',
            'الحالة': 'status',
            'الإجمالي': 'grand_total',
            'المدفوع': 'paid_total',
            'المتبقي': 'remaining_total',
            'ملاحظات': 'notes',
          },
          'بنود المستند المحدد': {
            'معرف البند': 'id',
            'معرف المستند': 'document_id',
            'معرف الصنف': 'item_id',
            'الكمية': 'quantity',
            'معرف الوحدة': 'unit_id',
            'سعر الوحدة': 'unit_price',
            'الخصم': 'discount_amount',
            'الضريبة': 'tax_amount',
            'الإجمالي': 'line_total',
          },
          'بنود المعاينة غير المحفوظة': {
            'معرف الصنف': 'item_id',
            'كود الصنف': 'item_code',
            'اسم الصنف': 'item_name',
            'الكمية': 'quantity',
            'معرف الوحدة': 'unit_id',
            'السعر': 'unit_price',
            'الخصم': 'discount',
            'الضريبة': 'tax',
          },
        },
      );
      if (mounted) setState(() => _message = 'تم تصدير ${_rows.length} مستندًا و${_lines.length} بندًا محفوظًا و${_pendingLines.length} بند معاينة من بيانات الشاشة الفعلية.');
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر تصدير المستندات: $e');
    }
  }

  Future<void> _deleteSelectedSalesDraft() async {
    if (widget.previewOnly) return;
    final id = _selectedDocumentId;
    if (id == null) { setState(() => _error = 'اختر مسودة أولًا.'); return; }
    final rows = _rows.where((row) => _s(row['id']) == id);
    if (rows.isEmpty || _s(rows.first['status']) != 'draft') { setState(() => _error = 'الحذف متاح للمسودات فقط.'); return; }
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(title: const Text('تأكيد الحذف'), content: const Text('حذف مسودة المستند المحددة؟'), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لا')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Yes / نعم، احذف'))]));
    if (yes != true) return;
    try {
      await Supabase.instance.client.from('erp_sales_documents').delete().eq('company_id', _company.text.trim()).eq('id', id).eq('status', 'draft');
      if (!mounted) return;
      setState(() { _selectedDocumentId = null; _lines = []; _pendingLines = []; _message = 'تم حذف المسودة.'; });
      await _load(clearMessage: false);
    } catch (e) { if (mounted) setState(() => _error = 'تعذر حذف المسودة: ' + e.toString()); }
  }

  Future<String?> _searchLookup({
    required String title,
    required List<Map<String, dynamic>> rows,
    required String Function(Map<String, dynamic>) label,
    required List<String> Function(Map<String, dynamic>) searchable,
  }) async {
    final search = TextEditingController();
    String query = '';
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final normalized = query.trim().toLowerCase();
          final filtered = rows.where((row) => normalized.isEmpty ||
              searchable(row).any((value) => value.toLowerCase().contains(normalized))).toList();
          return AlertDialog(
            title: Text(title, style: const TextStyle(color: Color(0xFF3E007D), fontWeight: FontWeight.w900)),
            content: SizedBox(width: 760, height: 470, child: Column(children: [
              TextField(
      textAlignVertical: TextAlignVertical.center,
                controller: search,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'بحث بالاسم العربي أو الإنجليزي أو الكود أو التصنيف',
                  prefixIcon: Icon(Icons.search), border: OutlineInputBorder(),
                ),
                onChanged: (value) => setDialogState(() => query = value),
                onSubmitted: (_) { if (filtered.length == 1) Navigator.pop(dialogContext, _s(filtered.first['id'])); },
              ),
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerRight, child: Text('عدد النتائج: ${filtered.length}', style: const TextStyle(color: Colors.black54))),
              const SizedBox(height: 6),
              Expanded(child: filtered.isEmpty
                  ? const Center(child: Text('لا توجد نتائج مطابقة'))
                  : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final row = filtered[index];
                        return ListTile(
                          dense: true,
                          leading: const Icon(Icons.radio_button_unchecked, color: Color(0xFF3E007D)),
                          title: Text(label(row), style: const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text(searchable(row).where((v) => v.trim().isNotEmpty).take(5).join(' • '), maxLines: 1, overflow: TextOverflow.ellipsis),
                          onTap: () => Navigator.pop(dialogContext, _s(row['id'])),
                        );
                      },
                    )),
            ])),
            actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء'))],
          );
        },
      ),
    );
    search.dispose();
    return selected;
  }

  Future<void> _openCustomerPicker() async {
    if (widget.previewOnly) return;
    final selected = await _searchLookup(
      title: 'اختيار العميل — F1 أو دبل كليك',
      rows: _parties,
      label: (p) => '${_s(p['party_code'])} — ${_s(p['party_name'])}',
      searchable: (p) => [
        _s(p['party_code']), _s(p['party_name']), _s(p['party_name_en']),
        _s(p['party_kind']), _s(p['transaction_type']), _s(p['customer_type']), _s(p['business_classification']),
        _firstOrEmpty(_representatives.where((r) => _s(r['id']) == _s(p['sales_rep_id'])).map((r) => _s(r['rep_name']))),
      ],
    );
    if (selected != null && mounted) await _onPartyChanged(selected);
  }

  Future<void> _openWarehousePicker() async {
    if (widget.previewOnly) return;
    if (!_canChangeWarehouse) {
      setState(() => _message = 'تغيير المخزن غير مسموح لهذا المستخدم؛ يلزم منحه الصلاحية من إدارة المستخدمين.');
      return;
    }
    final selected = await _searchLookup(
      title: 'اختيار المخزن — F1 أو دبل كليك',
      rows: _warehouses,
      label: (w) => '${_s(w['warehouse_code'])} — ${_s(w['warehouse_name'])}${_s(w['branch_name']).isEmpty ? '' : ' • ' + _s(w['branch_name'])}',
      searchable: (w) => [_s(w['warehouse_code']), _s(w['warehouse_name']), _s(w['branch_id']), _s(w['branch_code']), _s(w['branch_name']), _s(w['branch_name_en'])],
    );
    if (selected != null && mounted) setState(() => _warehouseId = selected);
  }

  Future<void> _openRepresentativePicker() async {
    if (widget.previewOnly) return;
    if (!_canChangeSalesRep) {
      setState(() => _message = 'تغيير المندوب غير مسموح لهذا المستخدم؛ يلزم منحه الصلاحية من إدارة المستخدمين.');
      return;
    }
    final selected = await _searchLookup(
      title: 'اختيار مندوب المبيعات — F1 أو دبل كليك',
      rows: _representatives,
      label: (r) => '${_s(r['rep_code'])} — ${_s(r['rep_name'])}',
      searchable: (r) => [_s(r['rep_code']), _s(r['rep_name']), _s(r['rep_classification']), _s(r['name_en'])],
    );
    if (selected != null && mounted) setState(() => _salesRepId = selected);
  }

  Widget _lookupInput({
    required String label,
    required String value,
    required VoidCallback onOpen,
    bool enabled = true,
  }) => Focus(
    onKeyEvent: (node, event) {
      if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.f1) {
        onOpen();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    },
    child: GestureDetector(
      onDoubleTap: enabled ? onOpen : null,
      child: InkWell(
        onTap: enabled ? onOpen : null,
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: const Icon(Icons.search, color: Color(0xFF3E007D)),
            suffixIcon: const Icon(Icons.keyboard_double_arrow_down),
            isDense: true, filled: true, fillColor: const Color(0xFFFCFBFE),
            contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 13),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(9)),
          ),
          child: Text(value.isEmpty ? 'اضغط F1 أو دبل كليك للاختيار' : value,
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(fontWeight: FontWeight.w700, color: enabled ? const Color(0xFF241735) : Colors.black45)),
        ),
      ),
    ),
  );

  Widget _invoiceCard(String title, IconData icon, Widget child, {Key? key}) {
    final profile = const <String, dynamic>{};
    final primary = Color((profile['primary'] as int?) ?? const Color(0xFF3E007D).toARGB32());
    final accent = Color((profile['accent'] as int?) ?? const Color(0xFFFF27C3).toARGB32());
    final radius = (profile['cornerRadius'] as num?)?.toDouble() ?? 12;
    final luxury = (profile['themePreset'] as String? ?? 'glossy_neon_luxury') != 'classic';
    final sectionKey = key ?? switch (title) {
      'بيانات المستند والعميل' => _invoiceSectionKeys[0],
      'تفاصيل الأصناف' => _invoiceSectionKeys[1],
      'الخصم والملاحظات' => _invoiceSectionKeys[2],
      'ملخص الحسابات' => _invoiceSectionKeys[3],
      'إعدادات الاتصال والفواتير السابقة' => _invoiceSectionKeys[4],
      _ => null,
    };
    return Card(
      key: sectionKey,
      elevation: luxury ? 4 : 1,
      color: profile['themePreset'] == 'platinum' ? const Color(0xFFF8F9FC) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius), side: BorderSide(color: accent.withValues(alpha: .28))),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(icon, color: primary, size: 19),
            const SizedBox(width: 7),
            Expanded(child: Text(title, style: TextStyle(color: primary, fontSize: 14, fontWeight: FontWeight.w900))),
          ]),
          const SizedBox(height: 9),
          child,
        ]),
      ),
    );
  }

  Widget _invoiceMetric(String label, String value, {bool strong = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      constraints: const BoxConstraints(minHeight: 30),
      decoration: BoxDecoration(
        color: strong ? const Color(0xFFF5EFFB) : const Color(0xFFFAF8FC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE8E1F0)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 10, height: 1.0, color: Color(0xFF8B7D99), fontWeight: FontWeight.w700)),
        const SizedBox(height: 1),
        Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(color: strong ? const Color(0xFF3E007D) : const Color(0xFF241735), fontWeight: FontWeight.w900, fontSize: strong ? 12 : 11, height: 1.0)),
      ]),
    );
  }

  IconData _salesActionIcon(String action) {
    final preset = const <String, dynamic>{}['iconPreset'] as String? ?? 'rounded';
    final rounded = preset == 'rounded';
    switch (action) {
      case 'تحديث': return rounded ? Icons.refresh_rounded : Icons.refresh;
      case 'حفظ': return rounded ? Icons.save_rounded : Icons.save_outlined;
      case 'إضافة': return rounded ? Icons.add_circle_rounded : Icons.add;
      case 'تعديل': return rounded ? Icons.edit_rounded : Icons.edit_outlined;
      case 'حذف': return rounded ? Icons.delete_rounded : Icons.delete_outline;
      case 'معاينة': return rounded ? Icons.preview_rounded : Icons.preview_outlined;
      case 'طباعة': return rounded ? Icons.print_rounded : Icons.print_outlined;
      case 'استيراد Excel': return rounded ? Icons.file_upload_rounded : Icons.file_upload_outlined;
      case 'تصدير Excel': return rounded ? Icons.file_download_rounded : Icons.file_download_outlined;
      case 'طباعة PDF': return rounded ? Icons.picture_as_pdf_rounded : Icons.picture_as_pdf_outlined;
      default: return Icons.circle_outlined;
    }
  }

  void _selectInvoiceTab(int index) {
    if (index < 0 || index >= _invoiceSectionKeys.length) return;
    setState(() => _invoiceSelectedTab = index);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _invoiceSectionKeys[index].currentContext;
      if (target != null) {
        Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic, alignment: .04);
      }
    });
  }

  List<Widget> _orderedProfileWidgets(
    Map<String, Widget> widgets,
    String orderKey,
  ) {
    final saved = const <String, dynamic>{}[orderKey];
    final requested = saved is List ? saved.map((value) => value.toString()).toList() : <String>[];
    final keys = <String>[
      ...requested.where(widgets.containsKey),
      ...widgets.keys.where((key) => !requested.contains(key)),
    ];
    return keys.map((key) => widgets[key]!).toList(growable: false);
  }

  List<Widget> _orderedSalesActionWidgets(BuildContext context, String status) {
    final saved = const <String, dynamic>{}['salesActionOrder'];
    final requested = saved is List ? saved.map((value) => value.toString()).toList() : <String>[];
    final actions = <String, Widget>{
      'تحديث': FilledButton.icon(
        onPressed: widget.previewOnly || _loading ? null : _load,
        icon: Icon(_salesActionIcon('تحديث'), size: 16), label: const Text('تحديث'),
        style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2475B8), foregroundColor: Colors.white, visualDensity: VisualDensity.compact),
      ),
      'حفظ': FilledButton.icon(
        onPressed: widget.previewOnly || _saving ? null : (_selectedDocumentId == null ? _createDraft : _savePendingLines),
        icon: Icon(_salesActionIcon('حفظ'), size: 16), label: const Text('حفظ'),
        style: FilledButton.styleFrom(backgroundColor: const Color(0xFF3E007D), foregroundColor: Colors.white, visualDensity: VisualDensity.compact),
      ),
      'إضافة': FilledButton.icon(
        onPressed: widget.previewOnly || _loading || _saving ? null : _createDraft,
        icon: Icon(_salesActionIcon('إضافة'), size: 16), label: const Text('إضافة'),
        style: FilledButton.styleFrom(backgroundColor: const Color(0xFF16834A), foregroundColor: Colors.white, visualDensity: VisualDensity.compact),
      ),
      'تعديل': FilledButton.icon(
        onPressed: widget.previewOnly || _selectedDocumentId == null ? null : () => _loadLines(_selectedDocumentId!),
        icon: Icon(_salesActionIcon('تعديل'), size: 16), label: const Text('تعديل'),
        style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFFA015), foregroundColor: Colors.white, visualDensity: VisualDensity.compact),
      ),
      'حذف': FilledButton.icon(
        onPressed: widget.previewOnly || _selectedDocumentId == null ? null : _deleteSelectedSalesDraft,
        icon: Icon(_salesActionIcon('حذف'), size: 16), label: const Text('حذف'),
        style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB42318), foregroundColor: Colors.white, visualDensity: VisualDensity.compact),
      ),
      'معاينة': FilledButton.icon(
        onPressed: widget.previewOnly ? null : _showSalesQuickPreview,
        icon: Icon(_salesActionIcon('معاينة'), size: 16), label: const Text('معاينة'),
        style: FilledButton.styleFrom(backgroundColor: const Color(0xFF6E2BA6), foregroundColor: Colors.white, visualDensity: VisualDensity.compact),
      ),
      'طباعة': FilledButton.icon(
        onPressed: widget.previewOnly ? null : _printSalesQuickPdf,
        icon: Icon(_salesActionIcon('طباعة'), size: 16), label: const Text('طباعة'),
        style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFF27C3), foregroundColor: Colors.white, visualDensity: VisualDensity.compact),
      ),
      'استيراد Excel': FilledButton.icon(
        onPressed: widget.previewOnly ? null : _importSalesQuickExcel,
        icon: Icon(_salesActionIcon('استيراد Excel'), size: 16), label: const Text('استيراد Excel'),
        style: FilledButton.styleFrom(backgroundColor: const Color(0xFF16834A), foregroundColor: Colors.white, visualDensity: VisualDensity.compact),
      ),
      'تصدير Excel': FilledButton.icon(
        onPressed: widget.previewOnly || _loading ? null : _exportOperationalDocuments,
        icon: Icon(_salesActionIcon('تصدير Excel'), size: 16), label: const Text('تصدير Excel'),
        style: FilledButton.styleFrom(backgroundColor: const Color(0xFF16834A), foregroundColor: Colors.white, visualDensity: VisualDensity.compact),
      ),
      'طباعة PDF': FilledButton.icon(
        onPressed: widget.previewOnly ? null : _printSalesQuickPdf,
        icon: Icon(_salesActionIcon('طباعة PDF'), size: 16), label: const Text('طباعة PDF'),
        style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD32F2F), foregroundColor: Colors.white, visualDensity: VisualDensity.compact),
      ),
    };
    final keys = <String>[
      ...requested.where(actions.containsKey),
      ...actions.keys.where((key) => !requested.contains(key)),
    ];
    return <Widget>[
      Chip(avatar: const Icon(Icons.circle, size: 9, color: Color(0xFFFFA015)), label: Text(status), backgroundColor: const Color(0xFFF5EFFB), side: const BorderSide(color: Color(0xFFE8E1F0))),
      for (final key in keys) Padding(
        padding: const EdgeInsetsDirectional.only(start: 6),
        child: actions[key]!,
      ),
    ];
  }

  Future<Uint8List?> _invoiceItemImage(String itemId) {
    if (widget.previewOnly || _company.text.trim().isEmpty || itemId.isEmpty) {
      return Future<Uint8List?>.value(null);
    }
    final cacheKey = '${_company.text.trim()}:$itemId';
    return _invoiceImageFutures.putIfAbsent(
      cacheKey,
      () => _inventoryImageRepo.fetchItemImage(_company.text.trim(), itemId).catchError((Object _) => null),
    );
  }

  Widget _salesImagePanel(BuildContext context) {
    final rows = _pendingLines.isNotEmpty ? _pendingLines : _lines;
    final primary = Color((const <String, dynamic>{}['primary'] as int?) ?? const Color(0xFF3E007D).toARGB32());
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 150, maxWidth: 340),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: rows.isEmpty
            ? [const Column(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.image_outlined, size: 28), Text('صور الأصناف')])]
            : rows.map((row) => SizedBox(
                width: 92,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: 64, height: 56,
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: .07),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: primary.withValues(alpha: .18)),
                    ),
                    child: FutureBuilder<Uint8List?>(
                      future: _invoiceItemImage(_s(row['item_id'])),
                      builder: (context, snapshot) => snapshot.data == null
                          ? Icon(Icons.inventory_2_outlined, size: 28, color: primary)
                          : ClipRRect(
                              borderRadius: BorderRadius.circular(9),
                              child: Image.memory(
                                snapshot.data!,
                                fit: BoxFit.cover,
                                width: 64,
                                height: 56,
                                errorBuilder: (context, error, stackTrace) => Icon(Icons.inventory_2_outlined, size: 28, color: primary),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(_s(row['item_name']), maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10)),
                ]),
              )).toList(),
      ),
    );
  }

  Widget _salesSummarySidebar(BuildContext context) {
    final rows = _pendingLines.isNotEmpty ? _pendingLines : _lines;
    final gross = rows.fold<double>(0, (sum, row) => sum + _n(row['quantity']) * _n(row['unit_price']));
    final primary = Color((const <String, dynamic>{}['primary'] as int?) ?? const Color(0xFF3E007D).toARGB32());
    return SizedBox(
      width: 170,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('ملخص الفاتورة', style: TextStyle(color: primary, fontWeight: FontWeight.w900)),
        const SizedBox(height: 6),
        Text('عدد الأصناف: ${rows.length}', style: const TextStyle(fontSize: 11)),
        Text('قيمة الأصناف: ${_money(gross)} ج.م', style: const TextStyle(fontSize: 11)),
        Text('حالة المستند: ${_selectedDocumentId == null ? 'جديد' : 'مسودة / محدد'}', style: const TextStyle(fontSize: 11)),
      ]),
    );
  }

  Widget _salesDateFilter(BuildContext context) {
    final dateText = _documentDate.day.toString().padLeft(2, '0') + '/' +
        _documentDate.month.toString().padLeft(2, '0') + '/' + _documentDate.year.toString();
    final primary = Color((const <String, dynamic>{}['primary'] as int?) ?? const Color(0xFF3E007D).toARGB32());
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 190, maxWidth: 260),
      child: InkWell(
        onTap: widget.previewOnly || _saving || !_canChangeDocumentDate ? null : () async {
          final chosen = await showDatePicker(
            context: context,
            initialDate: _documentDate,
            firstDate: DateTime(2000),
            lastDate: DateTime(2100),
          );
          if (chosen == null || !mounted) return;
          setState(() {
            _documentDate = chosen;
            final day = chosen.toIso8601String().substring(0, 10);
            final period = _fiscalPeriods.where((p) =>
                day.compareTo(_s(p['starts_on'])) >= 0 &&
                day.compareTo(_s(p['ends_on'])) <= 0);
            _fiscalPeriodId = period.isEmpty ? null : _s(period.first['id']);
            _fiscalYear.text = period.isEmpty ? chosen.year.toString() : _s(period.first['period_name']);
          });
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: 'تاريخ المستند',
            prefixIcon: const Icon(Icons.calendar_month_outlined),
            isDense: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
          child: Text(dateText, style: TextStyle(fontWeight: FontWeight.w800, color: primary)),
        ),
      ),
    );
  }

  void _removePendingInvoiceLine(int index) {
    if (index < 0 || index >= _pendingLines.length) return;
    setState(() {
      _pendingLines.removeAt(index);
      if (_pendingGross <= 0) {
        _invoiceDiscountAmount.text = '0';
        _invoiceDiscountPercent.text = '0';
      } else {
        final percent = double.tryParse(_invoiceDiscountPercent.text.trim()) ?? 0;
        _invoiceDiscountAmount.text = (_pendingGross * percent / 100).toStringAsFixed(2);
      }
      _recalculatePendingTax();
    });
  }

  Widget _salesInvoiceLineCard(BuildContext context, int index) {
    final rows = _pendingLines.isNotEmpty ? _pendingLines : _lines;
    final line = rows[index];
    final editable = _pendingLines.isNotEmpty;
    final discount = _n(line['discount'] ?? line['discount_amount']);
    final tax = _n(line['tax'] ?? line['tax_amount']);
    final gross = _n(line['quantity']) * _n(line['unit_price']);
    final total = (gross - discount - (editable ? _invoiceDiscountForLine(index) : 0) + tax).clamp(0, double.infinity);
    final primary = Theme.of(context).colorScheme.primary;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(9),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(_s(line['item_name']), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: primary, fontWeight: FontWeight.w900)),
          Text(_s(line['item_code']), style: const TextStyle(fontSize: 10, color: Colors.black54)),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(child: Text('السعر: ${_money(line['unit_price'])} ج.م', style: const TextStyle(fontSize: 11))),
            if (editable) IconButton(tooltip: 'حذف الصنف', onPressed: () => _removePendingInvoiceLine(index), icon: const Icon(Icons.delete_outline, color: Colors.red, size: 18)),
          ]),
          if (editable)
            TextFormField(
      textAlignVertical: TextAlignVertical.center,
              key: ValueKey('sales-view-qty-$index-${_s(line['item_id'])}'),
              initialValue: _money(line['quantity']),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'الكمية', isDense: true),
              onChanged: (value) => _updatePendingLine(index, quantity: double.tryParse(value) ?? 0),
            )
          else
            Text('الكمية: ${_money(line['quantity'])}', style: const TextStyle(fontSize: 11)),
          const SizedBox(height: 5),
          Text('الخصم: ${_money(discount)} • الضريبة: ${_money(tax)}', style: const TextStyle(fontSize: 10)),
          Text('الإجمالي: ${_money(total)} ج.م', style: TextStyle(color: primary, fontWeight: FontWeight.w900)),
        ]),
      ),
    );
  }

  Widget _salesInvoiceAlternateLinesView(BuildContext context, String view) {
    final rows = _pendingLines.isNotEmpty ? _pendingLines : _lines;
    if (view == 'tree') {
      return Column(children: [
        for (var index = 0; index < rows.length; index++)
          Card(
            child: ExpansionTile(
              key: ValueKey('sales-line-tree-$index-${_s(rows[index]['item_id'])}'),
              title: Text(_s(rows[index]['item_name']), style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text('${_s(rows[index]['item_code'])} • الكمية: ${_money(rows[index]['quantity'])}'),
              children: [
                Padding(padding: const EdgeInsets.all(10), child: _salesInvoiceLineCard(context, index)),
              ],
            ),
          ),
      ]);
    }
    final grid = LayoutBuilder(builder: (context, constraints) {
      final cardWidth = constraints.maxWidth < 520 ? constraints.maxWidth : 235.0;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var index = 0; index < rows.length; index++)
            SizedBox(width: cardWidth, child: _salesInvoiceLineCard(context, index)),
        ],
      );
    });
    if (view == 'split') {
      return LayoutBuilder(builder: (context, constraints) {
        final summary = Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('ملخص الأصناف', style: TextStyle(fontWeight: FontWeight.w900)),
              Text('عدد البنود: ${rows.length}'),
              Text('إجمالي الكميات: ${_money(rows.fold<double>(0, (sum, line) => sum + _n(line['quantity'])))}'),
              Text('قيمة الأصناف: ${_money(rows.fold<double>(0, (sum, line) => sum + _n(line['quantity']) * _n(line['unit_price'])))} ج.م'),
            ]),
          ),
        );
        return constraints.maxWidth < 720
            ? Column(children: [grid, const SizedBox(height: 8), summary])
            : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 3, child: grid),
                const SizedBox(width: 10),
                Expanded(flex: 1, child: summary),
              ]);
      });
    }
    return grid;
  }

  Widget _buildSalesInvoiceScreen(BuildContext context) {
    final screenTheme = Theme.of(context);
    final screenPrimary = screenTheme.colorScheme.primary;
    final screenAccent = screenTheme.colorScheme.secondary;
    final layoutProfile = const <String, dynamic>{};
    final invoiceGridStyle = layoutProfile['gridStyle'] as String? ?? 'compact';
    final invoiceSpacing = (layoutProfile['spacing'] as num?)?.toDouble() ?? 5.0;
    final matches = _rows.where((row) => _s(row['id']) == _selectedDocumentId);
    final doc = matches.isEmpty ? <String, dynamic>{} : matches.first;
    final hasDraft = doc.isNotEmpty && _s(doc['status']) == 'draft';
    final status = doc.isEmpty ? _salesDocumentTitle(_documentType) + ' جديدة' : hasDraft ? 'مسودة' : _s(doc['status']) == 'posted' ? 'معتمدة / مرحلة' : _s(doc['status']);
    final hasPendingPreview = _pendingLines.isNotEmpty;
    final gross = hasPendingPreview
        ? _pendingGross
        : _lines.fold<double>(0, (sum, line) => sum + _n(line['quantity']) * _n(line['unit_price']));
    final lineDiscounts = hasPendingPreview
        ? _pendingLineDiscounts
        : _lines.fold<double>(0, (sum, line) => sum + _n(line['discount_amount']));
    final savedInvoiceDiscount = (_n(doc['discount_total']) - lineDiscounts).clamp(0, double.infinity);
    final invoiceDiscount = (hasPendingPreview ? _invoiceDiscountValue : savedInvoiceDiscount)
        .clamp(0, (gross - lineDiscounts).clamp(0, double.infinity));
    final taxTotal = hasPendingPreview
        ? (_isTaxInvoice ? _pendingLines.fold<double>(0, (sum, line) => sum + _n(line['tax'])) : 0.0)
        : _n(doc['tax_total']);
    final net = hasPendingPreview
        ? (gross - lineDiscounts - invoiceDiscount + taxTotal).clamp(0, double.infinity)
        : _n(doc['grand_total']);
    final invoiceRadius = (layoutProfile['cornerRadius'] as num?)?.toDouble() ?? 12;
    InputDecoration field(String label, {Widget? suffix, String? helperText}) => InputDecoration(
      labelText: label, helperText: helperText, suffixIcon: suffix, isDense: true, filled: true,
      fillColor: screenTheme.inputDecorationTheme.fillColor ?? screenPrimary.withValues(alpha: .025),
      contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(invoiceRadius), borderSide: BorderSide(color: screenPrimary.withValues(alpha: .22))),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(invoiceRadius), borderSide: BorderSide(color: screenPrimary.withValues(alpha: .22))),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(invoiceRadius), borderSide: BorderSide(color: screenAccent, width: 1.5)),
    );
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Focus(
        autofocus: true,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent) {
            if (event.logicalKey == LogicalKeyboardKey.f1) {
              _openItemPicker();
              return KeyEventResult.handled;
            }
            if (event.logicalKey == LogicalKeyboardKey.f5 ||
                (HardwareKeyboard.instance.isControlPressed && event.logicalKey == LogicalKeyboardKey.keyS)) {
              if (hasDraft && _pendingLines.isNotEmpty) { _savePendingLines(); }
              else if (doc.isEmpty) { _createDraft(); }
              return KeyEventResult.handled;
            }
          }
          return KeyEventResult.ignored;
        },
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(height: 8),
          if (widget.previewOnly)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: screenAccent.withValues(alpha: .08),
                borderRadius: BorderRadius.circular(invoiceRadius),
                border: Border.all(color: screenAccent.withValues(alpha: .35)),
              ),
              child: Row(children: [
                Icon(Icons.visibility_outlined, color: screenPrimary, size: 18),
                const SizedBox(width: 7),
                const Expanded(child: Text('معاينة آمنة — بيانات تجريبية فقط، جميع عمليات الحفظ والترحيل معطّلة.',style:TextStyle(fontSize:11,fontWeight:FontWeight.w700))),
              ]),
            ),
          if (_loading) const LinearProgressIndicator(minHeight: 3),
          if (_error != null) _notice(_error!, Colors.red),
          if (_message != null) _notice(_message!, Colors.green),
          _invoiceCard('بيانات المستند والعميل', Icons.description_outlined, LayoutBuilder(builder: (context, constraints) {
            final fieldWidth = constraints.maxWidth >= 850 ? 165.0 : constraints.maxWidth >= 700 ? 145.0 : constraints.maxWidth;
            final warehouseFieldWidth = constraints.maxWidth >= 850 ? 260.0 : constraints.maxWidth >= 700 ? 220.0 : constraints.maxWidth;
            final customerFieldWidth = constraints.maxWidth >= 850 ? 210.0 : constraints.maxWidth >= 700 ? 190.0 : constraints.maxWidth;
            final docCode = _s(doc['auto_number']).isEmpty
                ? '${const <String,String>{'quotation':'QUO','order':'SO','invoice':'INV','return':'SRT','delivery':'DLV'}[_documentType] ?? 'SAL'}-سيصدر-عند-الحفظ'
                : _s(doc['auto_number']);
            final fiscalOptions = _fiscalPeriods;
            Widget box(Widget child, {double? width}) => SizedBox(width: width ?? fieldWidth, child: child);
            Widget metric(String label, String value) => _invoiceMetric(label, value, strong: true);
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFFF5EFFB), Color(0xFFFFF8EC)]),
                  borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFE8E1F0)),
                ),
                child: LayoutBuilder(builder: (context, headerConstraints) {
                  final compactHeader = headerConstraints.maxWidth < 680;
                  final titleBlock = Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_salesDocumentTitle(_documentType), textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF3E007D))),
                    const SizedBox(height: 4),
                    Text('$docCode / ${_fiscalYear.text}', textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: Color(0xFFB56A00))),
                  ]);
                  final serialField = TextField(
      textAlignVertical: TextAlignVertical.center,
                    controller: _documentNumber,
                    decoration: field('رقم المستند (تلقائي)', helperText: 'يُنشأ من سياسات التكويد عند الحفظ', suffix: const Icon(Icons.auto_awesome)),
                    readOnly: true,
                    enabled: !hasDraft,
                  );
                  final fiscalField = DropdownButtonFormField<String>(itemHeight: 48, 
                    value: fiscalOptions.any((p) => _s(p['id']) == _fiscalPeriodId) ? _fiscalPeriodId : null,
                    isExpanded: true,
                    decoration: field('السنة المالية'),
                    items: fiscalOptions.map((p) => DropdownMenuItem<String>(
                      value: _s(p['id']),
                      child: Text(_s(p['period_name']), overflow: TextOverflow.ellipsis),
                    )).toList(),
                    onChanged: hasDraft ? null : (value) {
                      final matches = fiscalOptions.where((p) => _s(p['id']) == value);
                      if (matches.isEmpty) return;
                      setState(() {
                        _fiscalPeriodId = value;
                        _fiscalYear.text = _s(matches.first['period_name']);
                      });
                    },
                    hint: Text(_fiscalYear.text),
                  );
                  final serialAndFiscal = Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Align(alignment: Alignment.centerRight, child: FractionallySizedBox(widthFactor: 2 / 3, child: fiscalField)),
                      const SizedBox(height: 6),
                      Align(alignment: Alignment.centerRight, child: FractionallySizedBox(widthFactor: 1 / 2, child: serialField)),
                    ],
                  );
                  if (widget.kind == ErpOperationalKind.sales && _documentType == 'invoice') return titleBlock;
                  if (compactHeader) {
                    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      titleBlock,
                      const SizedBox(height: 8),
                      serialAndFiscal,
                    ]);
                  }
                  return Row(children: [
                    Expanded(flex: 3, child: titleBlock),
                    const SizedBox(width: 12),
                    Expanded(flex: 1, child: serialAndFiscal),
                  ]);
                }),
              ),
              const SizedBox(height: 12),
              if (widget.kind == ErpOperationalKind.sales && _documentType == 'invoice')
                LayoutBuilder(builder: (context, headerLayout) {
                  final narrow = headerLayout.maxWidth < 850;
                  Widget valueBox(String label, String value) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                    decoration: BoxDecoration(color: const Color(0xFFF8F5FB), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE8E1F0))),
                    child: Row(children: [Expanded(child: Text(label, style: const TextStyle(fontSize: 11, color: Colors.black54))), Text(value, style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF3E007D), fontSize: 12))]),
                  );
                  final deliveryOptions = _deliveryPeriods;
                  final periodDate = _deliveryDate;
                  final postedDate = _s(doc['posted_at']).isNotEmpty ? _s(doc['posted_at']) : 'غير مرحلة';
                  final creditMethodLabel = const <String,String>{
                    'full_settlement':'السماح بعد سداد المديونية بالكامل',
                    'last_installment':'السماح في آخر دفعة حسب مدة الائتمان',
                    'oldest_invoice_first':'سداد الفاتورة القديمة وبقاء الجديدة',
                    'keep_last_n_invoices':'السماح ببقاء عدد محدد من الفواتير',
                  }[_s(_selectedPartyData['credit_method'])] ?? '—';
                  final right = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    _salesDateFilter(context),
                    valueBox('تاريخ الترحيل', postedDate == 'غير مرحلة' ? postedDate : DateTime.tryParse(postedDate)?.toLocal().toString().split('.').first ?? postedDate),
                    const SizedBox(height: 7),
                    Row(children: [
                      Expanded(child: valueBox('كود العميل', _partyCode.text.isEmpty ? '—' : _partyCode.text)),
                      const SizedBox(width: 6),
                      Expanded(child: valueBox('اسم العميل', _partyLabel(_partyId))),
                    ]),
                    const SizedBox(height: 7),
                    Row(children: [
                      Expanded(child: valueBox('الرصيد الحالي', _money(_customerCurrentBalance) + ' ج.م')),
                      const SizedBox(width: 6),
                      Expanded(child: valueBox('نوع العميل', _s(_selectedPartyData['transaction_type']).isEmpty ? _paymentType : _s(_selectedPartyData['transaction_type']))),
                    ]),
                    const SizedBox(height: 7),
                    Row(children: [
                      Expanded(child: valueBox('مدة الائتمان', _s(_selectedPartyData['credit_days']) + ' يوم')),
                      const SizedBox(width: 6),
                      Expanded(child: valueBox('قيمة الائتمان', _money(_selectedPartyData['credit_limit']) + ' ج.م')),
                    ]),
                    const SizedBox(height: 5),
                    valueBox('طريقة الائتمان', creditMethodLabel),
                    valueBox('عدد الفواتير المسموح ببقائها', _s(_selectedPartyData['credit_invoice_count']).isEmpty ? '0' : _s(_selectedPartyData['credit_invoice_count'])),
                    if (_s(_selectedPartyData['credit_notes']).isNotEmpty)
                      valueBox('ملاحظات مسؤول الائتمان', _s(_selectedPartyData['credit_notes'])),
                  ]);
                  final center = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    valueBox('مسلسل الفاتورة / السنة المالية', (_documentNumber.text.isEmpty?'يُنشأ تلقائيًا':_documentNumber.text)+' / '+(_fiscalYear.text.isEmpty?'السنة الحالية':_fiscalYear.text)),
                    const SizedBox(height:7),
                    DropdownButtonFormField<String>(itemHeight: 52, value: _sourceChannel, isExpanded: true,
                      decoration: field('مصدر الفاتورة'),
                      items: const [
                        DropdownMenuItem(value:'manual',child:Text('يدوي')),
                        DropdownMenuItem(value:'order',child:Text('من أمر بيع')),
                        DropdownMenuItem(value:'quotation',child:Text('من عرض سعر')),
                        DropdownMenuItem(value:'app',child:Text('من تطبيق سلسلة')),
                        DropdownMenuItem(value:'external_app',child:Text('من تطبيق خارجي')),
                        DropdownMenuItem(value:'follow_up',child:Text('من شاشة متابعة العملاء')),
                        DropdownMenuItem(value:'call_center',child:Text('من شاشة كول سنتر')),
                      ],
                      onChanged: hasDraft || _sourceDocumentIds.isNotEmpty ? null : (v)=>setState(()=>_sourceChannel=v??'manual')),
                    const SizedBox(height:7),
                    valueBox('حالة الفاتورة', status == 'posted' ? 'مرحلة' : 'غير مرحلة'),
                    const SizedBox(height:7),
                    DropdownButtonFormField<String>(itemHeight: 52, value: deliveryOptions.any((p)=>_s(p['id'])==_deliveryPeriodId)?_deliveryPeriodId:null, isExpanded:true,
                      decoration: field('فترة التوصيل المفضلة'),
                      items: deliveryOptions.map((p)=>DropdownMenuItem<String>(value:_s(p['id']),child:Text(_s(p['period_name'])+' ('+_s(p['starts_at'])+'–'+_s(p['ends_at'])+')',overflow:TextOverflow.ellipsis))).toList(),
                      onChanged: hasDraft || !_canChangeDocumentDate ? null : (v)=>setState(()=>_deliveryPeriodId=v)),
                    const SizedBox(height:7),
                    OutlinedButton.icon(
                      onPressed: hasDraft || !_canChangeDocumentDate ? null : () async {
                        final chosen=await showDatePicker(context:context,initialDate:periodDate,firstDate:DateTime(2000),lastDate:DateTime(2100));
                        if(chosen!=null&&mounted)setState(()=>_deliveryDate=chosen);
                      },
                      icon: const Icon(Icons.local_shipping_outlined),
                      label: Text('تاريخ التوصيل: '+periodDate.toIso8601String().substring(0,10)),
                    ),
                    const SizedBox(height:7),
                    _lookupInput(label:'المخزن',value:_warehouseLabel(_warehouseId),enabled:!hasDraft&&_canChangeWarehouse,onOpen:_openWarehousePicker),
                  ]);
                  final left = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    valueBox('قيمة الأصناف',_money(gross)+' ج.م'),
                    const SizedBox(height:5),
                    valueBox('خصم الأصناف',_money(lineDiscounts)+' ج.م'),
                    const SizedBox(height:5),
                    valueBox('نسبة خصم الأصناف',_money(gross<=0?0:lineDiscounts*100/gross)+'%'),
                    const SizedBox(height:5),
                    TextField(controller:_invoiceDiscountPercent,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:field('نسبة خصم الفاتورة %'),onChanged:(value){
                      final percent=(double.tryParse(value)??0).clamp(0,100);
                      final base=(gross-lineDiscounts).clamp(0,double.infinity);
                      _invoiceDiscountAmount.text=(base*percent/100).toStringAsFixed(2);
                      setState(_recalculatePendingTax);
                    }),
                    const SizedBox(height:5),
                    TextField(controller:_invoiceDiscountAmount,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:field('قيمة خصم الفاتورة'),onChanged:(value){
                      final amount=(double.tryParse(value)??0).clamp(0,(gross-lineDiscounts).clamp(0,double.infinity));
                      final base=(gross-lineDiscounts).clamp(0,double.infinity);
                      _invoiceDiscountPercent.text=base<=0?'0':(amount*100/base).toStringAsFixed(2);
                      setState(_recalculatePendingTax);
                    }),
                    const SizedBox(height:5),
                    valueBox('نسبة الضريبة',_money((gross-lineDiscounts-invoiceDiscount)<=0?0:taxTotal*100/(gross-lineDiscounts-invoiceDiscount))+'%'),
                    const SizedBox(height:5),
                    valueBox('قيمة الضريبة',_money(taxTotal)+' ج.م'),
                    const SizedBox(height:5),
                    valueBox('المدفوع مقدمًا',_money(_n(doc['paid_total']))+' ج.م'),
                    const SizedBox(height:5),
                    TextField(controller:_invoiceExpenses,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:field('مصاريف الفاتورة')),
                    const SizedBox(height:5),
                    Container(padding:const EdgeInsets.all(10),decoration:BoxDecoration(color:const Color(0xFFFFF4E2),borderRadius:BorderRadius.circular(9)),child:Row(children:[const Expanded(child:Text('قيمة الفاتورة',style:TextStyle(fontWeight:FontWeight.w900))),Text(_money(net+_n(_invoiceExpenses.text))+' ج.م',style:const TextStyle(fontWeight:FontWeight.w900,color:Color(0xFF3E007D),fontSize:16))])),
                  ]);
                  return Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color:const Color(0xFFFCFAFE),borderRadius:BorderRadius.circular(12),border:Border.all(color:const Color(0xFFE8E1F0))),
                    child: narrow ? Column(children:[right, const SizedBox(height:10),center,const SizedBox(height:10),left])
                      : Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
                        Expanded(flex:4,child:right),const SizedBox(width:10),
                        Expanded(flex:3,child:center),const SizedBox(width:10),
                        Expanded(flex:2,child:left),
                      ]),
                  );
                }),
              if (widget.kind == ErpOperationalKind.sales && _documentType == 'invoice') ...[
                const SizedBox(height:8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero, dense: true, value: _isTaxInvoice,
                  title: const Text('فاتورة ضريبية'),
                  subtitle: const Text('عند التفعيل تُحسب الضريبة وفق بيانات الأصناف.'),
                  onChanged: hasDraft ? null : (value) => setState(() { _isTaxInvoice = value ?? false; _recalculatePendingTax(); }),
                ),
              ],
            ]);
          })),
          const SizedBox(height: 10),
          _invoiceCard('تفاصيل الأصناف', Icons.inventory_2_outlined, Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.icon(onPressed: _saving || _loading ? null : _openItemPicker, icon: const Icon(Icons.playlist_add_rounded), label: const Text('جلب الأصناف  F11')),
              if (widget.kind == ErpOperationalKind.sales && _documentType == 'invoice') ...[
                FilledButton.tonalIcon(style: FilledButton.styleFrom(backgroundColor:_salesInvoiceSourceCounts['customer_magazine']!>0?const Color(0xFFFFA015):const Color(0xFF3E007D),foregroundColor:Colors.white),onPressed: _saving || _loading ? null : () => _openCampaignPicker('customer_magazine'), icon: const Icon(Icons.menu_book_outlined), label: Text('عروض عملاء (${_salesInvoiceSourceCounts['customer_magazine']})')),
                FilledButton.tonalIcon(style: FilledButton.styleFrom(backgroundColor:_salesInvoiceSourceCounts['promotion']!>0?const Color(0xFFFFA015):const Color(0xFF3E007D),foregroundColor:Colors.white),onPressed: _saving || _loading ? null : () => _openCampaignPicker('promotion'), icon: const Icon(Icons.campaign_outlined), label: Text('عروض ترويج خارجية (${_salesInvoiceSourceCounts['promotion']})')),
                FilledButton.tonalIcon(style: FilledButton.styleFrom(backgroundColor:_salesInvoiceSourceCounts['slow_moving']!>0?const Color(0xFFFFA015):const Color(0xFF3E007D),foregroundColor:Colors.white),onPressed: _saving || _loading ? null : () => _openCampaignPicker('slow_moving'), icon: const Icon(Icons.inventory_2_outlined), label: Text('عروض رواكد داخلية (${_salesInvoiceSourceCounts['slow_moving']})')),
                FilledButton.tonalIcon(style: FilledButton.styleFrom(backgroundColor:_salesInvoiceSourceCounts['stock_today']!>0?const Color(0xFFFFA015):const Color(0xFF3E007D),foregroundColor:Colors.white),onPressed: _saving || _loading ? null : _openIncomingStock, icon: const Icon(Icons.move_to_inbox_outlined), label: Text('وارد مخزون اليوم (${_salesInvoiceSourceCounts['stock_today']})')),
                FilledButton.tonalIcon(style: FilledButton.styleFrom(backgroundColor:_salesInvoiceSourceCounts['shortages']!>0?const Color(0xFFFFA015):const Color(0xFF3E007D),foregroundColor:Colors.white),onPressed: _saving || _loading ? null : _openCustomerShortages, icon: const Icon(Icons.playlist_remove_outlined), label: Text('أرشيف نواقص العملاء (${_salesInvoiceSourceCounts['shortages']})')),
              ],
              if (_pendingLines.isNotEmpty) FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFFA015), foregroundColor: const Color(0xFF241735)),
                onPressed: _saving || _loading || !hasDraft ? null : _savePendingLines,
                icon: const Icon(Icons.check_circle_outline), label: const Text('حفظ الأصناف المحددة')),
            ]),
            if (widget.kind == ErpOperationalKind.sales && _documentType == 'invoice') ...[
              const SizedBox(height: 8),
              Wrap(spacing: 8,runSpacing: 8,children: [
                _invoiceTotalPill('عدد الأصناف',_pendingLines.where((line)=>_s(line['item_id']).isNotEmpty).length.toString()),
                _invoiceTotalPill('إجمالي الكميات',_money(_pendingLines.fold<double>(0,(sum,line)=>sum+_n(line['quantity'])))),
                _invoiceTotalPill('قيمة الأصناف',_money(gross)),
                _invoiceTotalPill('قيمة البيع قبل خصم الفاتورة',_money(gross-lineDiscounts)),
                _invoiceTotalPill('خصم الأصناف',_money(lineDiscounts)),
                _invoiceTotalPill('خصم الفاتورة',_money(invoiceDiscount)),
                _invoiceTotalPill('قيمة الضريبة',_money(taxTotal)),
                _invoiceTotalPill('مصاريف الفاتورة',_money(_n(_invoiceExpenses.text))),
                _invoiceTotalPill('إجمالي الفاتورة',_money(net)),
              ]),
            ],
            const SizedBox(height: 10),
            if (_pendingLines.isEmpty && _lines.isEmpty)
              Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20), decoration: BoxDecoration(color: const Color(0xFFFAF8FC), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFE8E1F0))),
                child: const Column(children: [
                  Icon(Icons.inventory_2_outlined, size: 34, color: Color(0xFF9B8BAE)),
                  SizedBox(height: 8), Text('لم تتم إضافة أصناف بعد', style: TextStyle(fontWeight: FontWeight.w800)),
                  SizedBox(height: 4), Text('اضغط F11 أو زر اختيار الأصناف لفتح نافذة الاختيار.', style: TextStyle(color: Colors.black54, fontSize: 12)),
                ])),
            if (_pendingLines.isNotEmpty && (layoutProfile['view'] as String? ?? 'table') == 'table') SingleChildScrollView(scrollDirection: Axis.horizontal, child: DataTable(
              headingRowColor: WidgetStateProperty.all(Theme.of(context).colorScheme.primary.withValues(alpha: .08)),
              headingTextStyle: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w900, fontSize: 12),
              border: invoiceGridStyle == 'outlined' ? TableBorder.all(color: screenPrimary.withValues(alpha: .18)) : null,
              dataRowMinHeight: Theme.of(context).dataTableTheme.dataRowMinHeight ?? 40, dataRowMaxHeight: Theme.of(context).dataTableTheme.dataRowMaxHeight ?? 40, horizontalMargin: 5, columnSpacing: 2,
              columns: const [DataColumn(label: Text('م.')), DataColumn(label: Text('كود صنف')), DataColumn(label: Text('اسم صنف')), DataColumn(label: Text('الوحدة')), DataColumn(label: Text('الكمية')), DataColumn(label: Text('سعر الصنف')), DataColumn(label: Text('سعر سياسة')), DataColumn(label: Text('حد التسعير')), DataColumn(label: Text('سعر بيع')), DataColumn(label: Text('نسبة ضريبة')), DataColumn(label: Text('قيمة ضريبة')), DataColumn(label: Text('خصم %')), DataColumn(label: Text('قيمة خصم')), DataColumn(label: Text('إجمالي القيمة')), DataColumn(label: Text(''))],
              rows: <DataRow>[
              DataRow(
                color: WidgetStateProperty.all(const Color(0xFFFFF4E2)),
                cells: [
                  const DataCell(Text('Σ', style: TextStyle(fontWeight: FontWeight.w900))),
                  const DataCell(Text('—')),
                  DataCell(Text('عدد الأصناف: ${_pendingLines.where((line)=>_s(line['item_id']).isNotEmpty).length}', style: const TextStyle(fontWeight: FontWeight.w900))),
                  const DataCell(Text('—')),
                  DataCell(Text(_money(_pendingLines.fold<double>(0,(sum,line)=>sum+_n(line['quantity']))), style: const TextStyle(fontWeight: FontWeight.w900))),
                  DataCell(Text(_money(_pendingLines.fold<double>(0,(sum,line)=>sum+_n(line['quantity'])*_n(line['base_price']))))),
                  DataCell(Text(_money(_pendingLines.fold<double>(0,(sum,line)=>sum+_n(line['quantity'])*_n(line['policy_price']))))),
                  const DataCell(Text('—')),
                  DataCell(Text(_money(_pendingLines.fold<double>(0,(sum,line)=>sum+_n(line['quantity'])*_n(line['adjusted_price']))))),
                  const DataCell(Text('—')),
                  DataCell(Text(_money(_pendingLines.fold<double>(0,(sum,line)=>sum+_n(line['tax']))))),
                  const DataCell(Text('—')),
                  DataCell(Text(_money(_pendingLineDiscounts))),
                  DataCell(Text(_money(net + _n(_invoiceExpenses.text)), style: const TextStyle(fontWeight: FontWeight.w900))),
                  const DataCell(Text('—')),
                ],
              ),
              ...List<DataRow>.generate(_pendingLines.length, (index) {
                final line = _pendingLines[index];
                final lineGross = _n(line['quantity']) * _n(line['unit_price']);
                final total = (lineGross - _n(line['discount']) - _invoiceDiscountForLine(index) + _n(line['tax'])).clamp(0, double.infinity);
                final units = _unitsByItem[_s(line['item_id'])] ?? [];
                return DataRow(cells: [
                  DataCell(Text((index + 1).toString())),
                  DataCell(Text(_s(line['item_code']))),
                  DataCell(SizedBox(width: 170, child: Text(_s(line['item_name']), maxLines: 2, overflow: TextOverflow.ellipsis))),
                  DataCell(SizedBox(width: 140, child: DropdownButtonFormField<String>(itemHeight: 48, isExpanded: true, 
                    value: units.any((u) => _s(u['id']) == _s(line['unit_id'])) ? _s(line['unit_id']) : (units.isNotEmpty ? _s(units.first['id']) : null),
                    isDense: true, decoration: const InputDecoration(isDense: true, border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 5, vertical: 5)),
                    items: units.map((u) => DropdownMenuItem<String>(value: _s(u['id']), child: Text(_s(u['unit_name']).isEmpty ? _s(u['unit_code']) : _s(u['unit_name']), overflow: TextOverflow.ellipsis))).toList(),
                    onChanged: units.isEmpty ? null : (value) { if (value != null) _updatePendingLine(index, unitId: value); },
                  ))),
                  DataCell(SizedBox(width: 78, child: TextFormField(
      textAlignVertical: TextAlignVertical.center,key: ValueKey('sale-qty-' + index.toString() + _s(line['item_id'])), initialValue: _money(line['quantity']), keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(isDense: true, border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 8)), onChanged: (v) => _updatePendingLine(index, quantity: double.tryParse(v) ?? 0)))),
                  DataCell(Text(_money(line['base_price']))),
                  DataCell(Text(_money(line['policy_price']))),
                  DataCell(Text(_money(line['discount_limit']))),
                  DataCell(SizedBox(width: 88, child: TextFormField(
      textAlignVertical: TextAlignVertical.center,key: ValueKey('sale-price-' + index.toString() + _s(line['item_id'])), initialValue: _money(line['adjusted_price']), enabled: hasDraft && _canChangeDocumentDate, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(isDense: true, border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 8)), onChanged: (v) => _updatePendingLine(index, adjustedPrice: double.tryParse(v) ?? 0)))),
                  DataCell(Text(_money(line['tax_rate']) + '%')),
                  DataCell(Text(_isTaxInvoice ? _money(line['tax']) : '0')),
                  DataCell(SizedBox(width: 75, child: TextFormField(
      textAlignVertical: TextAlignVertical.center,key: ValueKey('sale-discpct-' + index.toString() + _s(line['item_id'])), initialValue: _money(line['discount_percent']), keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(isDense: true, border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 8)), onChanged: (v) => _updatePendingLine(index, discountPercent: double.tryParse(v) ?? 0)))),
                  DataCell(SizedBox(width: 82, child: TextFormField(
      textAlignVertical: TextAlignVertical.center,key: ValueKey('sale-disc-' + index.toString() + _s(line['item_id'])), initialValue: _money(line['discount']), keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(isDense: true, border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 8)), onChanged: (v) => _updatePendingLine(index, discountAmount: double.tryParse(v) ?? 0)))),
                  DataCell(Text(_money(total), style: const TextStyle(color: Color(0xFF3E007D), fontWeight: FontWeight.w900))),
                  DataCell(IconButton(tooltip: 'حذف من المعاينة', icon: const Icon(Icons.delete_outline, color: Colors.red), onPressed: _saving ? null : () => setState(() {
                    _pendingLines.removeAt(index);
                    if (_pendingGross <= 0) { _invoiceDiscountAmount.text = '0'; _invoiceDiscountPercent.text = '0'; }
                    else { final p = double.tryParse(_invoiceDiscountPercent.text) ?? 0; _invoiceDiscountAmount.text = (_pendingGross * p / 100).toStringAsFixed(2); }
                    _recalculatePendingTax();
                  }))),
                ]);
              }),
              DataRow(
                color: WidgetStateProperty.all(const Color(0xFFF5EFFB)),
                cells: [
                  const DataCell(Text('الإجمالي', style: TextStyle(fontWeight: FontWeight.w900))),
                  const DataCell(Text('—')), DataCell(Text('عدد الأصناف: ${_pendingLines.where((line)=>_s(line['item_id']).isNotEmpty).length}')), const DataCell(Text('—')),
                  DataCell(Text(_money(_pendingLines.fold<double>(0,(s,l)=>s+_n(l['quantity']))))),
                  DataCell(Text(_money(_pendingLines.fold<double>(0,(s,l)=>s+_n(l['quantity'])*_n(l['base_price']))))),
                  DataCell(Text(_money(_pendingLines.fold<double>(0,(s,l)=>s+_n(l['quantity'])*_n(l['policy_price']))))),
                  const DataCell(Text('—')),
                  DataCell(Text(_money(_pendingLines.fold<double>(0,(s,l)=>s+_n(l['quantity'])*_n(l['adjusted_price']))))),
                  const DataCell(Text('—')),
                  DataCell(Text(_money(_pendingLines.fold<double>(0,(s,l)=>s+_n(l['tax']))))),
                  const DataCell(Text('—')),
                  DataCell(Text(_money(_pendingLineDiscounts))),
                  DataCell(Text(_money(_pendingLines.fold<double>(0,(s,l)=>s+_n(l['quantity'])*_n(l['unit_price'])-_n(l['discount'])+_n(l['tax']))))),
                  const DataCell(Text('—')),
                ],
              ),
            ],
            )),
            if ((_pendingLines.isNotEmpty || _lines.isNotEmpty) && (layoutProfile['view'] as String? ?? 'table') != 'table')
              _salesInvoiceAlternateLinesView(context, layoutProfile['view'] as String),
            if (_lines.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('بنود محفوظة في ${_salesDocumentTitle(_documentType)}', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF3E007D))),
              ..._lines.map((line) => ListTile(
                dense: true, leading: const Icon(Icons.check_circle_outline, color: Color(0xFF2E7D32)),
                title: Text(_itemLabel(_s(line['item_id']))),
                subtitle: Text('الكمية: ' + _s(line['quantity']) + ' ' + _s(line['unit_code']) + ' • سعر الوحدة: ' + _money(line['unit_price']) + ' • الخصم: ' + _money(line['discount_amount'])),
                trailing: Text(_money(line['line_total']) + ' ج.م', style: const TextStyle(fontWeight: FontWeight.w900)),
              )),
            ],
            if (widget.kind == ErpOperationalKind.purchase && _documentType == 'invoice') CheckboxListTile(value: _isTaxInvoice, dense: true, contentPadding: EdgeInsets.zero, activeColor: const Color(0xFF3E007D),
              title: const Text('فاتورة ضريبية'), subtitle: const Text('غير ضريبية افتراضيًا؛ تُحسب الضريبة وفق بيانات الصنف عند التفعيل.'),
              onChanged: hasDraft ? (v) => setState(() { _isTaxInvoice = v ?? false; _recalculatePendingTax(); }) : null),
          ])),
          const SizedBox(height: 10),
          _invoiceCard('الخصم والملاحظات', Icons.tune_rounded, LayoutBuilder(builder: (context, constraints) {
            final count = constraints.maxWidth > 1000 ? 3 : constraints.maxWidth > 650 ? 2 : 1;
            final width = (constraints.maxWidth - (count - 1) * 10) / count;
            return Wrap(spacing: 10, runSpacing: 10, children: [
              SizedBox(width: width, child: TextField(
      textAlignVertical: TextAlignVertical.center,controller: _invoiceDiscountAmount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: field('خصم الفاتورة بالقيمة'), onChanged: (v) {
                final amount = double.tryParse(v) ?? 0; _invoiceDiscountPercent.text = gross <= 0 ? '0' : (amount * 100 / gross).toStringAsFixed(2); setState(_recalculatePendingTax);
              })),
              SizedBox(width: width, child: TextField(
      textAlignVertical: TextAlignVertical.center,controller: _invoiceDiscountPercent, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: field('خصم الفاتورة %'), onChanged: (v) {
                final percent = (double.tryParse(v) ?? 0).clamp(0, 100); _invoiceDiscountAmount.text = (gross * percent / 100).toStringAsFixed(2); setState(_recalculatePendingTax);
              })),
              SizedBox(width: width, child: TextField(
      textAlignVertical: TextAlignVertical.center,controller: _notes, decoration: field('ملاحظات / بيان الفاتورة'))),
            ]);
          })),
          const SizedBox(height: 10),
          _invoiceCard('ملخص الحسابات', Icons.calculate_outlined, LayoutBuilder(builder: (context, constraints) {
            final count = constraints.maxWidth > 1000 ? 5 : constraints.maxWidth > 650 ? 3 : 2;
            final width = (constraints.maxWidth - (count - 1) * 10) / count;
            return Wrap(spacing: 10, runSpacing: 10, children: [
              SizedBox(width: width, child: _invoiceMetric('إجمالي الأصناف', _money(gross) + ' ج.م')),
              SizedBox(width: width, child: _invoiceMetric('خصم الأصناف', _money(lineDiscounts) + ' ج.م')),
              SizedBox(width: width, child: _invoiceMetric('خصم الفاتورة', _money(invoiceDiscount) + ' ج.م')),
              SizedBox(width: width, child: _invoiceMetric('الضريبة', _money(taxTotal) + ' ج.م')),
              SizedBox(width: width, child: _invoiceMetric('صافي الفاتورة', _money(net) + ' ج.م', strong: true)),
            ]);
          })),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF3E007D), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              onPressed: _saving || _loading || hasDraft || doc.isNotEmpty ? null : _createDraft,
              icon: const Icon(Icons.save_outlined), label: Text('حفظ مسودة ${_salesDocumentTitle(_documentType)}')),
            FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFFA015), foregroundColor: const Color(0xFF241735), padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              onPressed: _saving || _loading || !hasDraft || _pendingLines.isEmpty ? null : _savePendingLines, icon: const Icon(Icons.playlist_add_check), label: const Text('حفظ البنود')),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF3E007D), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              onPressed: _saving || _loading || !hasDraft ? null : () => _post(doc), icon: const Icon(Icons.verified_outlined), label: const Text('اعتماد المستند')),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF3E007D), padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), side: const BorderSide(color: Color(0xFFE1D6ED))),
              onPressed: _loading ? null : _load, icon: const Icon(Icons.history_rounded), label: const Text('الفواتير السابقة')),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF3E007D), padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), side: const BorderSide(color: Color(0xFFE1D6ED))),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ErpOperationalAccountMappingsScreen(initialCompanyId: _company.text.trim()))), icon: const Icon(Icons.account_tree_outlined), label: const Text('خريطة الحسابات')),
          ]),
          const SizedBox(height: 10),
          _invoiceCard('إعدادات الاتصال والفواتير السابقة', Icons.settings_suggest_outlined, Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(
      textAlignVertical: TextAlignVertical.center,controller: _company, decoration: field('معرّف الشركة (UUID)')),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              _invoiceMetric('عدد الفواتير', _rows.length.toString()),
              _invoiceMetric('المسودات', _rows.where((r) => _s(r['status']) == 'draft').length.toString()),
              _invoiceMetric('المعتمدة / المرحلة', _rows.where((r) => _s(r['status']) == 'posted').length.toString()),
            ]),
            if (_rows.isNotEmpty) ...[
              const SizedBox(height: 8),
              ..._rows.map((row) => Container(
                margin: const EdgeInsets.only(bottom: 6),
                decoration: BoxDecoration(color: _s(row['id']) == _selectedDocumentId ? const Color(0xFFF5EFFB) : Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFE8E1F0))),
                child: ListTile(
                  dense: true, leading: const Icon(Icons.receipt_outlined, color: Color(0xFF3E007D)),
                  title: Text(_s(row['document_number']) + ' • مسلسل ' + _s(row['auto_number']), style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(_s(row['document_date']) + ' • ' + _s(row['status']) + ' • ' + _money(row['grand_total']) + ' ج.م'),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: () async {
                    setState(() {
                      _selectedDocumentId = _s(row['id']); _lines = []; _pendingLines = []; _documentType = _s(row['document_type']);
                      _partyId = _s(row['customer_id']); final p = _parties.where((item) => _s(item['id']) == _partyId);
                      _partyCode.text = p.isEmpty ? '' : _s(p.first['party_code']);
                      _warehouseId = _s(row['warehouse_id']); _documentNumber.text = _s(row['document_number']); _notes.text = _s(row['notes']);
                      _documentDate = DateTime.tryParse(_s(row['document_date'])) ?? _documentDate;
                      _sourceChannel = _s(row['source_channel']).isEmpty ? 'manual' : _s(row['source_channel']);
                      _sourceDocumentIds = (row['source_document_ids'] as List? ?? const []).map((id) => id.toString()).toList();
                      _salesRepId = _s(row['sales_rep_id']).isEmpty ? null : _s(row['sales_rep_id']); _isTaxInvoice = row['is_tax_invoice'] == true;
                    });
                    await _loadLines(_s(row['id'])); await _applyCustomerWarehouseRules(_partyId);
                  },
                ),
              )),
            ],
          ])),
          const SizedBox(height: 8),
          const Text('اختصارات: F1 اختيار الأصناف • F5 أو Ctrl+S حفظ المسودة أو الأصناف المحددة • Esc لإغلاق نافذة الاختيار.',
            style: TextStyle(color: Colors.black54, fontSize: 12)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ErpKeyboardNavigation.registerActions(add: _createDraft, save: _savePendingLines);
    if (widget.kind == ErpOperationalKind.sales) {
      final selected = _rows.where((row) => _s(row['id']) == _selectedDocumentId);
      final currentDocument = selected.isEmpty ? <String, dynamic>{} : selected.first;
      final hasDraft = currentDocument.isNotEmpty && _s(currentDocument['status']) == 'draft';
      final invoiceStatus = currentDocument.isEmpty ? _salesDocumentTitle(_documentType) + ' جديدة' : hasDraft ? 'مسودة' : _s(currentDocument['status']) == 'posted' ? 'معتمدة / مرحلة' : _s(currentDocument['status']);
      return ErpScreenFrame(
        title: _title,
        subtitle: 'سلسلة • بنربط السوق ببعضه',
        icon: Icons.receipt_long_rounded,
        profileKey: _title,
        scrollContent: true,
        padding: EdgeInsets.zero,
        actions: _orderedSalesActionWidgets(context, invoiceStatus),
        dateFilter: _salesDateFilter(context),
        imagePanel: _salesImagePanel(context),
        sidebar: _salesSummarySidebar(context),
        footer: widget.previewOnly ? const Text('معاينة فقط • بيانات تجريبية • لا يتم الحفظ أو الترحيل.') : null,
        tabs: const ['بيانات الفاتورة','الأصناف','الخصومات والملاحظات','الملخص','الفواتير السابقة'],
        selectedTab: _invoiceSelectedTab,
        onTabSelected: _selectInvoiceTab,
        child: Builder(builder: (styledContext) => _buildSalesInvoiceScreen(styledContext)),
      );
    }
    final draftCount = _rows.where((r) => _s(r['status']) == 'draft').length;
    return Directionality(textDirection: TextDirection.rtl, child: Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.f1) {
          _openItemPicker();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: SingleChildScrollView(child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(_title, key: const ValueKey('operational-document-title'), style: const TextStyle(color: Color(0xFF3E007D), fontSize: 22, fontWeight: FontWeight.w900)),
        const SizedBox(height: 6),
        const Text('عرض المستندات المسجلة وترحيل المستندات المؤهلة إلى دفتر المخزون من خلال معاملة خادمية واحدة.',
          style: TextStyle(color: Colors.black54, height: 1.5)),
        const SizedBox(height: 12),
        TextField(
      textAlignVertical: TextAlignVertical.center,controller: _company, decoration: const InputDecoration(labelText: 'معرّف الشركة (UUID)', border: OutlineInputBorder())),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: FilledButton.icon(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh), label: const Text('تحميل المستندات'))),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => ErpOperationalAccountMappingsScreen(initialCompanyId: _company.text.trim()),
            )),
            icon: const Icon(Icons.account_tree_outlined),
            label: const Text('خريطة الحسابات'),
          )),
        ]),
        if (_loading) const LinearProgressIndicator(),
        if (_error != null) _notice(_error!, Colors.red),
        if (_message != null) _notice(_message!, Colors.green),

        Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.kind == ErpOperationalKind.sales ? 'بيانات رأس ' + _salesDocumentTitle(_documentType) : 'إنشاء مستند جديد', style: const TextStyle(color: Color(0xFF3E007D), fontWeight: FontWeight.w900, fontSize: 17)),
            const SizedBox(height: 8),
            if (!(widget.kind == ErpOperationalKind.sales && _documentType == 'invoice')) ...[
            const SizedBox(height: 8),
            TextField(
      textAlignVertical: TextAlignVertical.center,controller: _documentNumber, decoration: const InputDecoration(labelText: 'رقم المستند / المسلسل اليدوي *', border: OutlineInputBorder(), isDense: true)),
            const SizedBox(height: 4),
            const Text('المسلسل الآلي يصدر من قاعدة البيانات، ورقم المستند اليدوي يمكن إدخاله هنا.', style: TextStyle(fontSize: 12, color: Colors.black54)),
            ],
            if (widget.kind == ErpOperationalKind.sales && _documentType == 'invoice') ...[
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: _isTaxInvoice,
                title: const Text('فاتورة ضريبية'),
                subtitle: const Text('الافتراضي فاتورة غير ضريبية؛ عند التفعيل تُحتسب ضريبة الأصناف وفق بياناتها.'),
                onChanged: (value) => setState(() {
                  _isTaxInvoice = value ?? false;
                  _recalculatePendingTax();
                }),
              ),
            ],
            const SizedBox(height: 8),
            if (widget.kind == ErpOperationalKind.purchase)
              DropdownButtonFormField<String>(itemHeight: 48, 
                value: _documentType, isExpanded: true,
                decoration: const InputDecoration(labelText: 'نوع المستند', border: OutlineInputBorder()),
                items: const <String, String>{'order':'طلب شراء','receipt':'استلام مشتريات','invoice':'فاتورة مشتريات','return':'مرتجع مشتريات'}.entries
                    .map((e) => DropdownMenuItem<String>(value: e.key, child: Text(e.value))).toList(),
                onChanged: (v) => setState(() {
                  final nextType = v ?? _documentType;
                  if (nextType != _documentType) _sourceDocumentIds = <String>[];
                  _documentType = nextType;
                }),
              )
            else
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF5EFFB),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: const Color(0xFFE1D9EB)),
                ),
                child: Row(children: [
                  const Icon(Icons.description_outlined, color: Color(0xFF3E007D)),
                  const SizedBox(width: 8),
                  Text('نوع المستند: ' + _salesDocumentTitle(_documentType),
                    style: const TextStyle(color: Color(0xFF3E007D), fontWeight: FontWeight.w800)),
                ]),
              ),
            if (['order', 'invoice'].contains(_documentType)) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _saving || _loading ? null : _pickSourceDocuments,
                icon: const Icon(Icons.link),
                label: Text(_sourceDocumentIds.isEmpty
                    ? (_documentType == 'order' ? 'ربط أمر توريد سابق' : 'ربط أمر شراء سابق')
                    : 'المستندات المصدر المحددة: ${_sourceDocumentIds.length}'),
              ),
            ],
            const SizedBox(height: 8),
            if (widget.kind == ErpOperationalKind.sales) ...[
              TextField(
      textAlignVertical: TextAlignVertical.center,
                controller: _partyCode,
                decoration: const InputDecoration(labelText: 'كود العميل', border: OutlineInputBorder(), isDense: true, suffixIcon: Icon(Icons.person_search_outlined)),
                onChanged: (code) {
                  final normalized = code.trim().toLowerCase();
                  if (normalized.isEmpty) {
                    setState(() {
                      _partyId = null;
                      _salesRepId = null;
                      _warehouses = List<Map<String, dynamic>>.from(_allWarehouses);
                      if (!_warehouses.any((row) => _s(row['id']) == _warehouseId)) {
                        _warehouseId = _warehouses.isEmpty ? null : _s(_warehouses.first['id']);
                      }
                    });
                    return;
                  }
                  final matches = _parties.where((party) => _s(party['party_code']).trim().toLowerCase() == normalized);
                  if (matches.isEmpty) {
                    setState(() {
                      _partyId = null;
                      _salesRepId = null;
                      _warehouses = List<Map<String, dynamic>>.from(_allWarehouses);
                      if (!_warehouses.any((row) => _s(row['id']) == _warehouseId)) {
                        _warehouseId = _warehouses.isEmpty ? null : _s(_warehouses.first['id']);
                      }
                    });
                    return;
                  }
                  if (matches.length == 1) {
                    final party = matches.first;
                    final id = _s(party['id']);
                    if (_partyId != id) {
                      setState(() {
                        _partyId = id;
                        final defaultRep = _s(party['sales_rep_id']);
                        _salesRepId = defaultRep.isNotEmpty && _representatives.any((rep) => _s(rep['id']) == defaultRep)
                            ? defaultRep
                            : null;
                      });
                      _applyCustomerWarehouseRules(id);
                    }
                  }
                },
                onSubmitted: (code) {
                  final matches = _parties.where((party) => _s(party['party_code']).trim().toLowerCase() == code.trim().toLowerCase());
                  if (matches.isEmpty) {
                    setState(() => _error = 'كود العميل غير موجود أو العميل غير نشط.');
                    return;
                  }
                  final party = matches.first;
                  setState(() {
                    _partyId = _s(party['id']);
                    final defaultRep = _s(party['sales_rep_id']);
                    _salesRepId = defaultRep.isNotEmpty && _representatives.any((rep) => _s(rep['id']) == defaultRep)
                        ? defaultRep
                        : null;
                    _error = null;
                  });
                  _applyCustomerWarehouseRules(_s(party['id']));
                },
              ),
              const SizedBox(height: 6),
            ],
            DropdownButtonFormField<String>(itemHeight: 48, 
              value: _partyId, isExpanded: true,
              decoration: InputDecoration(labelText: widget.kind == ErpOperationalKind.purchase ? 'المورد' : 'اختيار العميل بالاسم أو الكود', border: const OutlineInputBorder()),
              items: _parties.map((r) => DropdownMenuItem<String>(value: _s(r['id']), child: Text(_partyLabel(_s(r['id'])), overflow: TextOverflow.ellipsis))).toList(),
              onChanged: _onPartyChanged,
            ),
            if (widget.kind == ErpOperationalKind.sales) ...[
              const SizedBox(height: 4),
              Align(alignment: Alignment.centerRight, child: Text(
                'اسم العميل: ${_partyLabel(_partyId)}',
                style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF3E007D)),
              )),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(itemHeight: 48, 
                value: _representatives.any((rep) => _s(rep['id']) == _salesRepId) ? _salesRepId : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'مندوب المبيعات', border: OutlineInputBorder(), isDense: true),
                items: _representatives.map((rep) => DropdownMenuItem<String>(
                  value: _s(rep['id']),
                  child: Text('${_s(rep['rep_code'])} — ${_s(rep['rep_name'])}', overflow: TextOverflow.ellipsis),
                )).toList(),
                onChanged: _canChangeSalesRep ? (value) => setState(() => _salesRepId = value) : null,
              ),
              if (!_canChangeSalesRep) const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('تغيير المندوب مقيد بصلاحية تعديل فاتورة المبيعات.', style: TextStyle(fontSize: 12, color: Colors.black54)),
              ),
            ],
            const SizedBox(height: 8),
            if (!(widget.kind == ErpOperationalKind.sales && _documentType == 'invoice')) ...[
              DropdownButtonFormField<String>(itemHeight: 48, 
                value: _warehouses.any((row) => _s(row['id']) == _warehouseId) ? _warehouseId : null, isExpanded: true,
                decoration: const InputDecoration(labelText: 'المخزن', border: OutlineInputBorder()),
                items: _warehouses.map((r) => DropdownMenuItem<String>(value: _s(r['id']), child: Text(_warehouseLabel(_s(r['id'])), overflow: TextOverflow.ellipsis))).toList(),
                onChanged: (v) => setState(() => _warehouseId = v),
              ),
              Align(alignment: Alignment.centerRight, child: Text('المخزن المحدد: ${_warehouseLabel(_warehouseId)}', style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF3E007D)))),
            ],
            const SizedBox(height: 8),
            TextField(
      textAlignVertical: TextAlignVertical.center,controller: _notes, maxLines: 2, decoration: const InputDecoration(labelText: 'ملاحظات', border: OutlineInputBorder())),
            const SizedBox(height: 8),
            FilledButton.icon(onPressed: _saving ? null : _createDraft, icon: const Icon(Icons.add), label: const Text('إنشاء المسودة')),
          ],
        ))),
        const SizedBox(height: 10),
        Wrap(spacing: 8, children: [
          _metric('المستندات', '${_rows.length}'),
          _metric('جاهز للترحيل', '$draftCount'),          _metric('مرحّل', '${_rows.where((r) => _s(r['status']) == 'posted').length}'),
        ]),
        const SizedBox(height: 10),
        if (_rows.isEmpty && !_loading) const Padding(padding: EdgeInsets.all(12), child: Text('لا توجد مستندات مسجلة بعد.')),

        if (_selectedDocumentId != null && _rows.any((r) => _s(r['id']) == _selectedDocumentId && _s(r['status']) == 'draft'))
          Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('إضافة بند للمستند المحدد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                onPressed: _saving || _loading ? null : _openItemPicker,
                icon: const Icon(Icons.search_rounded),
                label: const Text('اختيار عدة أصناف — F1'),
              ),
              if (!(widget.kind == ErpOperationalKind.sales && _documentType == 'invoice')) ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(itemHeight: 48, 
                value: _itemId, isExpanded: true,
                decoration: const InputDecoration(labelText: 'الصنف', border: OutlineInputBorder()),
                items: _items.map((r) => DropdownMenuItem<String>(value: _s(r['id']), child: Text(_itemLabel(_s(r['id'])), overflow: TextOverflow.ellipsis))).toList(),
                onChanged: (v) => setState(() => _itemId = v),
              ),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: TextField(
      textAlignVertical: TextAlignVertical.center,controller: _quantity, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'الكمية', border: OutlineInputBorder()))),
                const SizedBox(width: 6),
                Expanded(child: TextField(
      textAlignVertical: TextAlignVertical.center,controller: _unitPrice, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: widget.kind == ErpOperationalKind.purchase ? 'سعر الشراء' : 'سعر البيع', border: const OutlineInputBorder()))),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: TextField(
      textAlignVertical: TextAlignVertical.center,controller: _discount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'الخصم', border: OutlineInputBorder()))),
                const SizedBox(width: 6),
                Expanded(child: TextField(
      textAlignVertical: TextAlignVertical.center,controller: _tax, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'الضريبة', border: OutlineInputBorder()))),
              ]),
              const SizedBox(height: 8),
              OutlinedButton.icon(onPressed: _saving ? null : _applyPriceList, icon: const Icon(Icons.price_check_outlined), label: const Text('جلب سعر القائمة للطرف والكمية')),
              const SizedBox(height: 8),
              FilledButton.icon(onPressed: _saving ? null : _addLine, icon: const Icon(Icons.playlist_add), label: const Text('إضافة البند')),
              ],
            ],
          ))),
        if (_selectedDocumentId != null && _pendingLines.isNotEmpty) ...[
          const SizedBox(height: 10),          Card(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  const Expanded(child: Text('جريد معاينة أصناف الفاتورة', style: TextStyle(color: Color(0xFF3E007D), fontWeight: FontWeight.w900, fontSize: 16))),
                  Chip(label: Text('${_pendingLines.length} سطر')),
                ]),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    headingRowColor: WidgetStateProperty.all(const Color(0xFFF2EAFB)),
                    columns: const [
                      DataColumn(label: Text('م')),
                      DataColumn(label: Text('كود الصنف')),
                      DataColumn(label: Text('اسم الصنف')),
                      DataColumn(label: Text('الكمية')),
                      DataColumn(label: Text('الوحدة')),
                      DataColumn(label: Text('السعر الأساسي')),
                      DataColumn(label: Text('سعر قائمة العميل')),
                      DataColumn(label: Text('سعر البيع المعدل')),
                      DataColumn(label: Text('خصم القيمة')),
                      DataColumn(label: Text('خصم %')),
                      DataColumn(label: Text('نسبة الضريبة')),
                      DataColumn(label: Text('قيمة الضريبة')),
                      DataColumn(label: Text('قيمة الصنف')),
                      DataColumn(label: Text('')),
                    ],
                    rows: List<DataRow>.generate(_pendingLines.length, (index) {
                      final line = _pendingLines[index];
                      final gross = _n(line['quantity']) * _n(line['unit_price']);
                      final total = (gross - _n(line['discount']) - _invoiceDiscountForLine(index) + _n(line['tax'])).clamp(0, double.infinity);
                      return DataRow(cells: [
                        DataCell(Text('${index + 1}')),
                        DataCell(Text(_s(line['item_code']))),
                        DataCell(Text(_s(line['item_name']))),
                        DataCell(SizedBox(
                          width: 84,
                          child: TextFormField(
      textAlignVertical: TextAlignVertical.center,
                            key: ValueKey('preview-qty-$index-${_s(line['item_id'])}'),
                            initialValue: _money(line['quantity']),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 8), border: OutlineInputBorder()),
                            onChanged: (value) => _updatePendingLine(index, quantity: double.tryParse(value) ?? 0),
                          ),
                        )),
                        DataCell(SizedBox(
                          width: 135,
                          child: DropdownButtonFormField<String>(itemHeight: 48, 
                            value: (_unitsByItem[_s(line['item_id'])] ?? []).any((unit) => _s(unit['id']) == _s(line['unit_id']))
                                ? _s(line['unit_id'])
                                : ((_unitsByItem[_s(line['item_id'])] ?? []).isNotEmpty ? _s((_unitsByItem[_s(line['item_id'])]!).first['id']) : null),
                            isDense: true,
                            decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 6), border: OutlineInputBorder()),
                            items: (_unitsByItem[_s(line['item_id'])] ?? []).map((unit) => DropdownMenuItem<String>(
                              value: _s(unit['id']),
                              child: Text(_s(unit['unit_name']).isEmpty ? _s(unit['unit_code']) : _s(unit['unit_name']), overflow: TextOverflow.ellipsis),
                            )).toList(),
                            onChanged: (_unitsByItem[_s(line['item_id'])] ?? []).isEmpty ? null : (value) { if (value != null) _updatePendingLine(index, unitId: value); },
                          ),
                        )),
                        DataCell(Text(_money(line['base_price'] ?? line['unit_price']))),
                        DataCell(Text(_money(line['policy_price'] ?? line['unit_price']))),
                        DataCell(Text(_money(line['adjusted_price'] ?? line['unit_price']))),
                        DataCell(SizedBox(
                          width: 95,
                          child: TextFormField(
      textAlignVertical: TextAlignVertical.center,
                            key: ValueKey('preview-disc-$index-${_s(line['item_id'])}'),
                            initialValue: _money(line['discount']),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 8), border: OutlineInputBorder()),
                            onChanged: (value) => _updatePendingLine(index, discountAmount: double.tryParse(value) ?? 0),
                          ),
                        )),
                        DataCell(SizedBox(
                          width: 78,
                          child: TextFormField(
      textAlignVertical: TextAlignVertical.center,
                            key: ValueKey('preview-disc-pct-$index-${_s(line['item_id'])}'),
                            initialValue: _money(line['discount_percent']),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 8), border: OutlineInputBorder()),
                            onChanged: (value) => _updatePendingLine(index, discountPercent: double.tryParse(value) ?? 0),
                          ),
                        )),
                        DataCell(Text(_isTaxInvoice ? '${_money(line['tax_rate'])}%' : '—')),
                        DataCell(Text(_isTaxInvoice ? _money(line['tax']) : '—')),
                        DataCell(Text(_money(total), style: const TextStyle(fontWeight: FontWeight.w900))),
                        DataCell(IconButton(
                          tooltip: 'حذف من المعاينة',
                          icon: const Icon(Icons.delete_outline, color: Colors.red),
                          onPressed: _saving ? null : () => setState(() {
                            _pendingLines.removeAt(index);
                            if (_pendingGross <= 0) {
                              _invoiceDiscountAmount.text = '0';
                              _invoiceDiscountPercent.text = '0';
                            } else {
                              final percent = double.tryParse(_invoiceDiscountPercent.text.trim()) ?? 0;
                              _invoiceDiscountAmount.text = (_pendingGross * percent / 100).toStringAsFixed(2);
                            }
                            _recalculatePendingTax();
                          }),
                        )),
                      ]);
                    }),
                  ),
                ),
                const Divider(),
                Row(children: [
                  const Expanded(child: Text('قيمة الأصناف قبل خصم الفاتورة', style: TextStyle(fontWeight: FontWeight.w900))),
                  Text('${_money(_pendingGross - _pendingLineDiscounts)} ج.م', style: const TextStyle(fontWeight: FontWeight.w800)),
                ]),
                const SizedBox(height: 4),
                Row(children: [
                  const Expanded(child: Text('ضريبة الأصناف', style: TextStyle(fontWeight: FontWeight.w700))),
                  Text('${_money(_isTaxInvoice ? _pendingLines.fold<double>(0, (sum, line) => sum + _n(line['tax'])) : 0)} ج.م'),
                ]),
                const SizedBox(height: 4),
                Row(children: [
                  const Expanded(child: Text('خصم الفاتورة', style: TextStyle(fontWeight: FontWeight.w700))),
                  Text('${_money(_invoiceDiscountValue)} ج.م'),
                ]),
                const Divider(),
                Row(children: [
                  const Expanded(child: Text('صافي الإجمالي بالمعاينة', style: TextStyle(fontWeight: FontWeight.w900))),
                  Text(
                    '${_money((_pendingGross - _pendingLineDiscounts - _invoiceDiscountValue + (_isTaxInvoice ? _pendingLines.fold<double>(0, (sum, line) => sum + _n(line['tax'])) : 0)).clamp(0, double.infinity))} ج.م',
                    style: const TextStyle(color: Color(0xFF3E007D), fontWeight: FontWeight.w900, fontSize: 18),
                  ),
                ]),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _saving || _loading ? null : _savePendingLines,
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('موافقة وحفظ الأصناف في الفاتورة'),
                ),
                const Text('الأصناف في هذا الجدول معاينة مؤقتة؛ لن تُحفظ إلا بعد الموافقة.', style: TextStyle(fontSize: 12, color: Colors.black54)),
              ]),
            ),
          ),
        ],
        if (_selectedDocumentId != null && _lines.isNotEmpty) ...[
          const SizedBox(height: 8),
          const Text('بنود المستند المحدد', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
          ..._lines.map((line) => Card(child: ListTile(
            title: Text(_itemLabel(_s(line['item_id']))),
            subtitle: Text('الكمية: ' + _s(line['quantity']) + ' ' + _s(line['unit_code']) + ' • الأساس: ' + _money(line['base_quantity']) + ' • السعر: ' + _money(line['unit_price']) +
              ' • خصم: ' + _money(line['discount_amount']) + ' • ضريبة: ' + _money(line['tax_amount'])),
            isThreeLine: false,
            trailing: Text(_money(line['line_total']) + ' ج.م', style: const TextStyle(fontWeight: FontWeight.w900)),
          ))),
        ],
        ..._rows.map((r) {
          final status = _s(r['status']);
          final type = _s(r['document_type']);
          final eligibleType = widget.kind == ErpOperationalKind.purchase
              ? ['receipt','invoice','return'].contains(type)
              : ['delivery','invoice','return'].contains(type);
          final canPost = status == 'draft' && eligibleType;
          final date = _s(r['document_date']);
          return Card(color: _s(r['id']) == _selectedDocumentId ? const Color(0xFFF0E8FA) : null, child: InkWell(onTap: () async { setState(() {
            _selectedDocumentId = _s(r['id']);
            _lines = [];
            _pendingLines = [];
            _documentType = _s(r['document_type']);
            _partyId = _s(widget.kind == ErpOperationalKind.purchase ? r['supplier_id'] : r['customer_id']);
            final partyMatches = _parties.where((party) => _s(party['id']) == _partyId);
            _partyCode.text = partyMatches.isEmpty ? '' : _s(partyMatches.first['party_code']);
            _warehouseId = _s(r['warehouse_id']);
            if (_s(r['document_date']).isNotEmpty) _documentDate = DateTime.tryParse(_s(r['document_date'])) ?? _documentDate;
            _salesRepId = _s(r['sales_rep_id']).isEmpty ? null : _s(r['sales_rep_id']);
            _isTaxInvoice = r['is_tax_invoice'] == true;
          }); await _loadLines(_s(r['id'])); }, child: Padding(padding: const EdgeInsets.all(12), child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                const Icon(Icons.description_outlined, color: Color(0xFF3E007D)),
                const SizedBox(width: 8),
                Expanded(child: Text('مسلسل آلي ${_s(r['auto_number'])} • رقم المستند ${_s(r['document_number'])}', style: const TextStyle(fontWeight: FontWeight.w900))),
                ErpStatusBadge(value: status),
              ]),
              const SizedBox(height: 4),
              Text('النوع: $type • التاريخ: $date'),
              const SizedBox(height: 4),
              Text('الإجمالي: ${_money(r['grand_total'])} ج.م • المدفوع: ${_money(r['paid_total'])} ج.م'),
              if (_s(r['notes']).isNotEmpty) Text('ملاحظات: ${_s(r['notes'])}'),
              if (!canPost && status == 'draft') const Padding(padding: EdgeInsets.only(top: 6), child: Text('هذا النوع لا ينشئ حركة مخزنية مباشرة، لذلك لا يظهر له زر الترحيل هنا.', style: TextStyle(color: Colors.black54, fontSize: 12))),
              if (canPost) Align(alignment: Alignment.centerLeft, child: FilledButton.icon(
                onPressed: _loading ? null : () => _post(r),
                icon: const Icon(Icons.verified_outlined),
                label: const Text('ترحيل وتسجيل حركة المخزون'),
              )),
              if (status == 'posted' && eligibleType) Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(
                onPressed: _loading ? null : () => _postAccounting(r),
                icon: const Icon(Icons.account_balance_outlined),
                label: const Text('إنشاء / مراجعة القيد المحاسبي'),
              )),
            ],
          ))));
        }),
      ],
    ))));
  }

  Widget _notice(String text, Color color) => Container(
    margin: const EdgeInsets.only(top: 8), padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(color: color.withValues(alpha: .09), borderRadius: BorderRadius.circular(10)),
    child: Text(text, style: TextStyle(color: color)),
  );

  Widget _metric(String label, String value) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(color: const Color(0xFFF7F5FA), borderRadius: BorderRadius.circular(10)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(color: Colors.black54, fontSize: 12)),
      Text(value, style: const TextStyle(color: Color(0xFF3E007D), fontWeight: FontWeight.w900, fontSize: 18)),
    ]),
  );
}