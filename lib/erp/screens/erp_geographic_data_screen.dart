import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/erp_geographic_data_repository.dart';
import '../services/erp_excel_export_service.dart';
import '../widgets/erp_quick_task_button.dart';
class ErpGeographicDataScreen extends StatefulWidget {
  const ErpGeographicDataScreen({
    super.key,
    required this.companyId,
  });

  final String? companyId;

  @override
  State<ErpGeographicDataScreen> createState() => _ErpGeographicDataScreenState();
}

class _ErpGeographicDataScreenState extends State<ErpGeographicDataScreen> {
  SupabaseClient? db;
  List<Map<String, dynamic>> rows = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _countries = <Map<String, dynamic>>[];
  bool _countriesLoading = true;
  final Map<String, List<Map<String, dynamic>>> _children = {};
  final Set<String> _expandedIds = <String>{};
  String? error;
  String? message;
  bool loading = false;
  bool _exporting = false;
  int _loadGeneration = 0;
  String? _activeCompanyId;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _viewMode = 'tree';
  String? _membershipDiagnostic;
  String _selectedCountryId = 'all';
  String _selectedGovernorateId = 'all';
  String _selectedDistrictId = 'all';

  String s(dynamic value) => (value ?? '').toString();

  // Prefixes are presentation-only. geo_code remains numeric in the database
  // so parent-child joins, sorting, and existing integrations stay compatible.
  String _geoPrefix(String level) {
    switch (level) {
      case 'governorate': return 'Gov';
      case 'district': return 'Dis';
      case 'area': return 'Rig';
      default: return '';
    }
  }

  String _displayGeoCode(String level, dynamic rawCode) {
    final digits = s(rawCode).replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '';
    return '${_geoPrefix(level)}$digits';
  }

  Uint8List? _decodeLogoBytes(dynamic value) {
    if (value is Uint8List) return value;
    var raw = s(value).trim();
    if (raw.isEmpty) return null;
    if (raw.startsWith(r'\x')) raw = raw.substring(2);
    if (raw.isEmpty || raw.length.isOdd || !RegExp(r'^[0-9a-fA-F]+$').hasMatch(raw)) {
      return null;
    }
    final bytes = <int>[];
    for (var i = 0; i < raw.length; i += 2) {
      bytes.add(int.parse(raw.substring(i, i + 2), radix: 16));
    }
    return Uint8List.fromList(bytes);
  }

  Widget _governorateLogo(Map<String, dynamic> row) {
    final bytes = _decodeLogoBytes(row['logo_bytes']);
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: Container(
        width: 38,
        height: 38,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFD8C8E8)),
        ),
        child: bytes == null
            ? const Icon(Icons.account_balance_outlined, color: Color(0xFF3E007D), size: 22)
            : Image.memory(
                bytes,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const Icon(
                  Icons.account_balance_outlined,
                  color: Color(0xFF3E007D),
                  size: 22,
                ),
              ),
      ),
    );
  }

  String label(String level, [String? adminType]) {
    if (level == 'district') {
      switch (adminType) {
        case 'markaz':
        case 'مركز':
          return 'مركز';
        case 'qism':
        case 'قسم':
          return 'قسم';
        case 'neighborhood':
        case 'حي':
          return 'حي';
        case 'city':
        case 'مدينة':
          return 'مدينة';
        case 'outlying_area':
          return 'خارج الزمام';
        default:
          return 'وحدة إدارية';
      }
    }
    if (level == 'area') {
      switch (adminType) {
        case 'shiyakha':
        case 'شياخة':
          return 'شياخة';
        case 'urban_locality':
        case 'منطقة حضرية':
          return 'منطقة حضرية (تصنيف مبدئي)';
        case 'rural_locality':
        case 'قرية':
          return 'قرية/منطقة ريفية (تصنيف مبدئي)';
        default:
          return 'منطقة محلية';
      }
    }
    return level == 'governorate' ? 'محافظة' : level;
  }

  String childLevel(String level) =>
      level == 'governorate' ? 'district' : 'area';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    try {
      db = Supabase.instance.client;
    } catch (_) {
      error = 'تعذر الاتصال بقاعدة البيانات.';
    }
    load();
  }

  @override
  void didUpdateWidget(covariant ErpGeographicDataScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.companyId != widget.companyId) {
      _expandedIds.clear();
      load();
    }
  }


  void _rebuildChildren() {
    _children.clear();
    for (final row in rows) {
      final parentId = s(row['parent_id']);
      if (parentId.isEmpty) continue;
      (_children[parentId] ??= <Map<String, dynamic>>[]).add(row);
    }
    for (final children in _children.values) {
      children.sort((a, b) => s(a['geo_code']).compareTo(s(b['geo_code'])));
    }
    _expandedIds.removeWhere(
      (id) => !rows.any((row) => s(row['id']) == id),
    );
  }

  Future<void> load() async {
    final generation = ++_loadGeneration;
    if (db == null) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = 'تعذر الاتصال بقاعدة البيانات.';
      });
      return;
    }

    setState(() {
      loading = true;
      error = null;
      message = null;
    });

    try {
      // Resolve company context from the signed-in user's active memberships.
      // A null/stale dashboard company id must not silently blank this screen.
      final candidates = <String>[];
      final suppliedCompanyId = (widget.companyId ?? '').trim();
      if (suppliedCompanyId.isNotEmpty) candidates.add(suppliedCompanyId);
      final userId = db!.auth.currentUser?.id;
      _membershipDiagnostic = null;
      if (userId != null && userId.isNotEmpty) {
        try {
          final membershipResult = await db!
              .from('erp_company_members')
              .select('company_id')
              .eq('user_id', userId)
              .eq('is_active', true)
              .order('created_at');
          if (!mounted || generation != _loadGeneration) return;
          for (final item in (membershipResult as List)) {
            final id = s((item as Map<String, dynamic>)['company_id']).trim();
            if (id.isNotEmpty && !candidates.contains(id)) candidates.add(id);
          }
        } catch (membershipError) {
          // Keep trying a company explicitly supplied by the dashboard.
          _membershipDiagnostic = 'تعذر قراءة عضوية الشركة: $membershipError';
        }
      }
      if (candidates.isEmpty) {
        throw StateError(
          'لم يتم العثور على شركة نشطة مرتبطة بحساب الدخول. تحقق من عضوية المستخدم.',
        );
      }

      const pageSize = 1000;
      List<Map<String, dynamic>> loadedRows = <Map<String, dynamic>>[];
      String? resolvedCompanyId;
      const fields =
          'id,company_id,country_id,parent_id,geo_code,name_ar,name_en,level,is_active,'
          'latitude,longitude,admin_type,hierarchical_code,show_in_app,short_ar,short_en';

      // Read only rows belonging to a company the signed-in user is linked to.
      // Try all active memberships in case the dashboard passed an old company id.
      String? lastReadError;
      for (final candidateId in candidates) {
        try {
          final candidateRows = <Map<String, dynamic>>[];
          var offset = 0;
          var hasMore = true;
          // Fetch small page batches concurrently: 6k+ rows need only a few
          // round trips instead of waiting for each 1,000-row page in sequence.
          while (hasMore) {
            final pages = await Future.wait<List<dynamic>>(
              List.generate(4, (index) {
                final start = offset + index * pageSize;
                return db!
                    .from('erp_geographic_data')
                    .select(fields)
                    .eq('company_id', candidateId)
                    .order('geo_code')
                    .range(start, start + pageSize - 1)
                    .then((value) => value as List<dynamic>);
              }),
            );
            if (!mounted || generation != _loadGeneration) return;
            hasMore = false;
            for (final page in pages) {
              final mapped = page
                  .map((item) => Map<String, dynamic>.from(item as Map))
                  .toList();
              candidateRows.addAll(mapped);
              if (page.length == pageSize) hasMore = true;
              else if (page.isEmpty) hasMore = false;
            }
            // If any later page is empty, all following pages are empty too.
            if (pages.any((page) => page.isEmpty)) hasMore = false;
            offset += pages.length * pageSize;
          }
          if (candidateRows.isNotEmpty) {
            loadedRows = candidateRows;
            resolvedCompanyId = candidateId;
            break;
          }
        } catch (readError) {
          lastReadError = 'الشركة $candidateId: $readError';
        }
      }

      if (loadedRows.isEmpty) {
        throw StateError(
          'لم تظهر سجلات للشركات المرتبطة. '
          '${lastReadError ?? _membershipDiagnostic ?? 'تحقق من عضوية المستخدم وصلاحيات RLS لجدول erp_geographic_data.'}',
        );
      }

      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _activeCompanyId = resolvedCompanyId;
        rows = loadedRows;
        _rebuildChildren();
        // Keep the initial tree compact: show all governorates immediately,
        // expand districts/areas only when the user opens a branch.
        loading = false;
        error = null;
      });
      await _loadCountries();
      // Geographic rows intentionally exclude logo bytes. The tree remains fast
      // and uses a neutral emblem until a dedicated, lazy logo viewer is opened.
    } catch (e) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        loading = false;
        error = 'تعذر تحميل البيانات الجغرافية: $e';
        rows = <Map<String, dynamic>>[];
        _children.clear();
      });
    }
  }

  Future<void> edit({
    Map<String, dynamic>? row,
    String? parent,
    required String level,
  }) async {
    final code = TextEditingController(text: s(row?['geo_code']));
    final arabic = TextEditingController(text: s(row?['name_ar']));
    final english = TextEditingController(text: s(row?['name_en']));
    var active = row?['is_active'] != false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) => AlertDialog(
          title: Text(row == null ? 'إضافة ${label(level)}' : 'تعديل ${label(level)}'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
      textAlignVertical: TextAlignVertical.center,
                    controller: code,
                    decoration: InputDecoration(labelText: 'كود ${label(level)} *', prefixText: _geoPrefix(level)),
                  ),
                  TextField(
      textAlignVertical: TextAlignVertical.center,
                    controller: arabic,
                    decoration: const InputDecoration(labelText: 'الاسم بالعربي *'),
                  ),
                  CheckboxListTile(
                    value: active,
                    onChanged: (value) => refresh(() => active = value ?? false),
                    title: const Text('نشط'),
                    controlAffinity: ListTileControlAffinity.leading,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('No / لا'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );

    if (ok != true) {
      code.dispose();
      arabic.dispose();
      english.dispose();
      return;
    }

    try {
      if (code.text.trim().isEmpty || arabic.text.trim().isEmpty) {
        throw ArgumentError('الكود والاسم العربي مطلوبان.');
      }
      final companyId = (_activeCompanyId ?? widget.companyId ?? '').trim();
      final rowCompanyId = s(row?['company_id']).trim();
      final writeCompanyId = row == null ? companyId : rowCompanyId;
      if (writeCompanyId.isEmpty) {
        throw ArgumentError('لا توجد شركة نشطة للحفظ. افتح بيانات الشركة أولاً.');
      }
      final data = <String, Object?>{
        'company_id': writeCompanyId,
        'parent_id': parent,
        'geo_code': code.text.trim(),
        'name_ar': arabic.text.trim(),
        'name_en': english.text.trim().isEmpty ? null : english.text.trim(),
        'level': level,
        'is_active': active,
      };

      if (row == null) {
        await db!.from('erp_geographic_data').insert(data);
      } else {
        await db!
            .from('erp_geographic_data')
            .update(data)
            .eq('id', row['id'])
            .eq('company_id', writeCompanyId);
      }

      ErpGeographicDataRepository.invalidate(writeCompanyId);
      if (mounted) {
        setState(() => message = 'تم حفظ البيانات.');
      }
      await load();
    } catch (e) {
      if (mounted) setState(() => error = 'تعذر الحفظ: $e');
    } finally {
      code.dispose();
      arabic.dispose();
      english.dispose();
    }
  }

  Future<void> toggle(Map<String, dynamic> row) async {
    final nextActive = row['is_active'] != true;
    final id = s(row['id']);
    final companyId = s(row['company_id']);
    try {
      await db!
          .from('erp_geographic_data')
          .update({'is_active': nextActive})
          .eq('id', id)
          .eq('company_id', companyId);
      ErpGeographicDataRepository.invalidate(companyId);
      if (!mounted) return;
      // Update the visible row locally instead of reloading all 6k+ geographic
      // records after every checkbox click.
      setState(() {
        final index = rows.indexWhere((item) => s(item['id']) == id);
        if (index >= 0) rows[index]['is_active'] = nextActive;
        error = null;
        message = 'تم تحديث الحالة.';
      });
    } catch (e) {
      if (mounted) setState(() => error = 'تعذر تغيير الحالة: $e');
    }
  }

  Future<void> remove(Map<String, dynamic> row) async {
    final id = s(row['id']);
    final hasChildren = (_children[id] ?? const <Map<String, dynamic>>[]).isNotEmpty;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تأكيد الحذف'),
        content: Text(
          hasChildren
              ? 'لا يمكن حذف سجل له بيانات تابعة. احذف أو انقل التوابع أولاً.'
              : 'هل ترغب في حذف «${s(row['name_ar'])}»؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('No / لا'),
          ),
          if (!hasChildren)
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Yes / نعم، احذف'),
            ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      final companyId = s(row['company_id']);
      await db!
          .from('erp_geographic_data')
          .delete()
          .eq('id', id)
          .eq('company_id', companyId);
      ErpGeographicDataRepository.invalidate(companyId);
      await load();
    } catch (e) {
      if (mounted) setState(() => error = 'تعذر الحذف: $e');
    }
  }

  Future<void> _exportGeographicExcel() async {
    final companyId = (_activeCompanyId ?? widget.companyId ?? '').trim();
    if (db == null || companyId.isEmpty || _exporting) return;

    setState(() {
      _exporting = true;
      error = null;
      message = null;
    });

    try {
      const fields = 'id,company_id,parent_id,geo_code,hierarchical_code,name_ar,name_en,level,admin_type,admin_type_source,is_active,latitude,longitude,source_name,source_url,name_source_name,name_source_url,logo_url,logo_source_url,created_at,updated_at';
      final allRows = <Map<String, dynamic>>[];
      const pageSize = 1000;
      var offset = 0;
      while (true) {
        final page = await db!
            .from('erp_geographic_data')
            .select(fields)
            .eq('company_id', companyId)
            .order('geo_code')
            .range(offset, offset + pageSize - 1);
        final mapped = List<Map<String, dynamic>>.from(
          (page as List).map((item) => Map<String, dynamic>.from(item as Map)),
        );
        allRows.addAll(mapped);
        if (mapped.length < pageSize) break;
        offset += pageSize;
      }

      if (allRows.isEmpty) {
        throw StateError('لا توجد سجلات جغرافية لتصديرها.');
      }

      final byId = <String, Map<String, dynamic>>{
        for (final row in allRows) s(row['id']): row,
      };
      final flatRows = allRows.map((row) {
        final parent = byId[s(row['parent_id'])];
        final governorate = s(row['level']) == 'governorate'
            ? row
            : (s(parent?['level']) == 'governorate'
                ? parent
                : byId[s(parent?['parent_id'])]);
        final district = s(row['level']) == 'district'
            ? row
            : (s(parent?['level']) == 'district' ? parent : null);
        return <String, dynamic>{
          ...row,
          'parent_name_ar': s(parent?['name_ar']),
          'parent_geo_code': s(parent?['geo_code']),
          'geo_code_display': _displayGeoCode(s(row['level']), row['geo_code']),
          'parent_geo_code_display': parent == null ? '' : _displayGeoCode(s(parent['level']), parent['geo_code']),
          'governorate_name_ar': s(governorate?['name_ar']),
          'district_name_ar': s(district?['name_ar']),
          'level_ar': label(s(row['level']), s(row['admin_type'])),
          'status_ar': row['is_active'] == true ? 'نشط' : 'غير نشط',
        };
      }).toList();

      final countriesResult = await db!
          .from('erp_countries')
          .select('id,country_code,country_display_code,full_name_ar,nationality_ar,level_classification,short_ar,short_en,name_ar,name_en,is_active,show_in_app')
          .eq('company_id', companyId)
          .order('country_code');
      final countryRows = List<Map<String, dynamic>>.from(
        (countriesResult as List)
            .map((item) => Map<String, dynamic>.from(item as Map)),
      );

      const geoColumns = <String, String>{
        'الكود الجغرافي': 'geo_code_display',
        'الكود الهرمي المرجعي القديم': 'hierarchical_code',
        'الاسم بالعربية': 'name_ar',
        'الاسم بالإنجليزية': 'name_en',
        'المستوى': 'level_ar',
        'التصنيف الإداري': 'admin_type',
        'مصدر التصنيف': 'admin_type_source',
        'اسم المستوى الأعلى': 'parent_name_ar',
        'كود المستوى الأعلى': 'parent_geo_code_display',
        'المحافظة': 'governorate_name_ar',
        'المركز / القسم / الحي': 'district_name_ar',
        'الحالة': 'status_ar',
        'خط العرض': 'latitude',
        'خط الطول': 'longitude',
        'مصدر البيانات': 'source_name',
        'رابط المصدر': 'source_url',
        'مصدر تدقيق الاسم': 'name_source_name',
        'رابط مصدر الاسم': 'name_source_url',
        'رابط الشعار': 'logo_url',
        'رابط مصدر الشعار': 'logo_source_url',
        'معرّف السجل': 'id',
        'معرّف المستوى الأعلى': 'parent_id',
        'معرّف الشركة': 'company_id',
        'تاريخ الإنشاء': 'created_at',
        'آخر تحديث': 'updated_at',
      };
      const countryColumns = <String, String>{
        'كود الدولة': 'country_display_code',
        'اسم الدولة': 'full_name_ar',
        'اسم الجنسية': 'nationality_ar',
        'اسم الدولة بالإنجليزية': 'name_en',
        'الحالة': 'is_active',
        'معرّف السجل': 'id',
      };
      const summaryColumns = <String, String>{
        'البيان': 'item',
        'القيمة': 'value',
      };
      final sheets = <String, List<Map<String, dynamic>>>{
        'ملخص': [
          {'item': 'إجمالي السجلات الجغرافية', 'value': allRows.length},
          {'item': 'المحافظات', 'value': allRows.where((r) => s(r['level']) == 'governorate').length},
          {'item': 'المراكز والأقسام والأحياء', 'value': allRows.where((r) => s(r['level']) == 'district').length},
          {'item': 'القرى والشياخات والمناطق', 'value': allRows.where((r) => s(r['level']) == 'area').length},
          {'item': 'الدول', 'value': countryRows.length},
          {'item': 'الشركة', 'value': companyId},
          {'item': 'تاريخ التصدير', 'value': DateTime.now().toIso8601String()},
        ],
        'كل التقسيمات': flatRows,
        'المحافظات': flatRows.where((r) => s(r['level']) == 'governorate').toList(),
        'المراكز والأقسام': flatRows.where((r) => s(r['level']) == 'district').toList(),
        'المناطق والقرى': flatRows.where((r) => s(r['level']) == 'area').toList(),
        'الدول': countryRows,
      };
      const columns = <String, Map<String, String>>{
        'ملخص': summaryColumns,
        'كل التقسيمات': geoColumns,
        'المحافظات': geoColumns,
        'المراكز والأقسام': geoColumns,
        'المناطق والقرى': geoColumns,
        'الدول': countryColumns,
      };

      await exportErpExcel(
        fileName: 'Silsila_Geographic_Data_${DateTime.now().toIso8601String().substring(0, 10)}',
        sheets: sheets,
        columns: columns,
      );
      if (mounted) {
        setState(() => message = 'تم تجهيز ملف Excel بنجاح (${allRows.length} سجل جغرافي و${countryRows.length} دولة).');
      }
    } catch (e) {
      if (mounted) setState(() => error = 'تعذر تصدير ملف Excel: $e');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Widget task(String title, IconData icon, Color color, VoidCallback? action) =>
      ErpQuickTaskButton(
        label: title,
        icon: icon,
        onPressed: action,
        fallbackColor: color,
      );

  Widget node(Map<String, dynamic> row, int depth) {
    final id = s(row['id']);
    final level = s(row['level']);
    final children = _children[id] ?? const <Map<String, dynamic>>[];
    final expanded = _expandedIds.contains(id);

    return Padding(
      padding: EdgeInsetsDirectional.only(start: depth * 18, bottom: 5),
      child: Card(
        color: level == 'governorate'
            ? const Color(0xFFEDE1F8)
            : level == 'district'
                ? const Color(0xFFFFE4BE)
                : const Color(0xFFFFDDF3),
        margin: const EdgeInsets.symmetric(vertical: 2),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Column(
            children: [
              Row(
                children: [
                  if (level == 'governorate') _governorateLogo(row),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s(row['name_ar']),
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          '${_displayGeoCode(level, row['geo_code'])}  •  ${label(level, s(row['admin_type']))}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF3E007D),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Checkbox(
                    value: row['is_active'] == true,
                    onChanged: (_) => toggle(row),
                    shape: const CircleBorder(),
                  ),
                  if (children.isNotEmpty)
                    IconButton(
                      tooltip: expanded ? 'طي التابعين' : 'عرض التابعين',
                      onPressed: () => setState(() {
                        if (expanded) {
                          _expandedIds.remove(id);
                        } else {
                          _expandedIds.add(id);
                        }
                      }),
                      icon: Icon(
                        expanded ? Icons.expand_less : Icons.expand_more,
                        color: const Color(0xFF3E007D),
                      ),
                    ),
                  if (level != 'area')
                    TextButton.icon(
                      onPressed: () => edit(parent: id, level: childLevel(level)),
                      icon: const Icon(Icons.add_circle, size: 18),
                      label: Text(level == 'governorate'
                          ? 'إضافة حي / مركز'
                          : 'إضافة منطقة أو حي'),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF3E007D),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  IconButton(
                    tooltip: 'تعديل',
                    onPressed: () => edit(
                      row: row,
                      parent: s(row['parent_id']).isEmpty ? null : s(row['parent_id']),
                      level: level,
                    ),
                    icon: const Icon(Icons.edit, color: Color(0xFFFFA015)),
                  ),
                  IconButton(
                    tooltip: 'حذف',
                    onPressed: () => remove(row),
                    icon: const Icon(Icons.delete_forever, color: Colors.red),
                  ),
                ],
              ),
              if (children.isNotEmpty && expanded)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 8, top: 5),
                  child: Column(
                    children: children.map((item) => node(item, depth + 1)).toList(),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _gridRow(Map<String, dynamic> row) {
    final level = s(row['level']);
    final rowColor = level == 'governorate'
        ? const Color(0xFFEDE1F8)
        : level == 'district'
            ? const Color(0xFFFFE4BE)
            : const Color(0xFFFFDDF3);
    return Container(
      decoration: BoxDecoration(
        color: rowColor,
        border: const Border(bottom: BorderSide(color: Color(0xFFE6DFED))),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Row(
        children: [
          if (level == 'governorate') _governorateLogo(row),
          Expanded(
            flex: 3,
            child: Text(s(row['name_ar']), maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          Expanded(flex: 2, child: Text('${_displayGeoCode(level, row['geo_code'])}')),
          Expanded(flex: 2, child: Text(label(level, s(row['admin_type'])))),
          SizedBox(
            width: 82,
            child: Checkbox(
              value: row['is_active'] == true,
              onChanged: (_) => toggle(row),
              shape: const CircleBorder(),
            ),
          ),
          SizedBox(
            width: 90,
            child: Row(
              children: [
                IconButton(
                  tooltip: 'معاينة/تعديل',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => edit(
                    row: row,
                    parent: s(row['parent_id']).isEmpty ? null : s(row['parent_id']),
                    level: level,
                  ),
                  icon: const Icon(Icons.edit_outlined, color: Color(0xFFFFA015), size: 19),
                ),
                IconButton(
                  tooltip: 'حذف',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => remove(row),
                  icon: const Icon(Icons.delete_outline, color: Colors.red, size: 19),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGeographicTab() {
    final governorates = rows.where((row) => s(row['level']) == 'governorate').length;
    final districts = rows.where((row) => s(row['level']) == 'district').length;
    final areas = rows.where((row) => s(row['level']) == 'area').length;
    final roots = rows
        .where((row) => s(row['level']) == 'governorate' && s(row['parent_id']).isEmpty)
        .toList();
    final matchedRows = _searchQuery.isEmpty
        ? rows
        : rows.where((row) =>
            s(row['name_ar']).toLowerCase().contains(_searchQuery) ||
            s(row['name_en']).toLowerCase().contains(_searchQuery) ||
            s(row['geo_code']).toLowerCase().contains(_searchQuery) ||
            s(row['hierarchical_code']).toLowerCase().contains(_searchQuery)).toList()
          ..sort((a, b) => s(a['geo_code']).compareTo(s(b['geo_code'])));
    final visibleRows = _viewMode == 'tree' && _searchQuery.isEmpty
        ? roots
        : matchedRows;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            color: const Color(0xFF3E007D),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'بيانات جغرافية',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const Text(
                    'المحافظات ثم المراكز والأقسام ثم القرى والشياخات والمناطق المحلية. افتح كل مستوى لعرض التابعين.',
                    style: TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'المصدر الأساسي: Open Admin Data (CC BY 4.0). تمت مراجعة الأسماء المحلية بمصدر مجتمعي؛ والتصنيف الريفي/الحضري لبعض الوحدات مبدئي ويحتاج اعتمادًا رسميًا.',
                    style: TextStyle(color: Colors.white60, fontSize: 11),
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                        task('تحديث', Icons.refresh, Colors.blue, loading ? null : load),
                        task(_exporting ? 'جارٍ التصدير' : 'تصدير Excel', Icons.file_download_outlined, const Color(0xFF168447), (loading || _exporting || rows.isEmpty) ? null : _exportGeographicExcel),
                        task(
                          'إضافة محافظة',
                          Icons.add_location_alt,
                          const Color(0xFF168447),
                          () => edit(level: 'governorate'),
                        ),
                        task(
                          'عرض شجرة',
                          Icons.account_tree_outlined,
                          const Color(0xFF3E007D),
                          () => setState(() => _viewMode = 'tree'),
                        ),
                        task(
                          'عرض جدول',
                          Icons.table_rows_outlined,
                          const Color(0xFF3E007D),
                          () => setState(() => _viewMode = 'grid'),
                        ),
                        task(
                          'معاينة',
                          Icons.preview_outlined,
                          const Color(0xFFFFA015),
                          () => showDialog<void>(
                            context: context,
                            builder: (dialogContext) => AlertDialog(
                              title: const Text('معاينة البيانات الجغرافية'),
                              content: SizedBox(
                                width: 420,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Text('المحافظات: $governorates'),
                                    Text('المراكز والأقسام: $districts'),
                                    Text('القرى والشياخات والمناطق المحلية: $areas'),
                                    Text('إجمالي السجلات: ${rows.length}'),
                                    const Divider(),
                                    const Text('المحافظات المحملة', style: TextStyle(fontWeight: FontWeight.bold)),
                                    ...roots.take(10).map((item) => Text('${s(item['geo_code'])}  •  ${s(item['name_ar'])}')),
                                    if (roots.length > 10) Text('و${roots.length - 10} محافظة أخرى'),
                                  ],
                                ),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(dialogContext),
                                  child: const Text('إغلاق'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                  ),
                ],
              ),
            ),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.all(6),
              child: Text(error!, style: const TextStyle(color: Colors.red)),
            ),
          if (message != null)
            Padding(
              padding: const EdgeInsets.all(6),
              child: Text(message!, style: const TextStyle(color: Colors.green)),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 2),
            child: TextField(
      textAlignVertical: TextAlignVertical.center,
              controller: _searchController,
              onChanged: (value) => setState(() => _searchQuery = value.trim().toLowerCase()),
              decoration: InputDecoration(
                labelText: 'ابحث بكود أو اسم المحافظة أو المركز أو المنطقة',
                prefixIcon: const Icon(Icons.search, color: Color(0xFF3E007D)),
                suffixIcon: _searchQuery.isEmpty ? null : IconButton(
                  tooltip: 'مسح البحث',
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                  icon: const Icon(Icons.clear),
                ),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                isDense: true,
              ),
            ),
          ),
          if (loading) const LinearProgressIndicator(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Text(
              'المحافظات: $governorates  •  المراكز/الأقسام: $districts  •  القرى/الشياخات/المناطق: $areas  •  الإجمالي: ${rows.length}',
              style: const TextStyle(
                color: Color(0xFF3E007D),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: rows.isEmpty && !loading
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.location_off_outlined,
                            size: 48,
                            color: Color(0xFF9B91A8),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            error ??
                                'لا توجد بيانات جغرافية مسجلة لهذه الشركة. اضغط «تحديث» لإعادة المحاولة.',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          FilledButton.icon(
                            onPressed: loading ? null : load,
                            icon: const Icon(Icons.refresh),
                            label: const Text('إعادة المحاولة'),
                          ),
                        ],
                      ),
                    ),
                  )
                : visibleRows.isEmpty
                    ? Center(child: Text(_searchQuery.isEmpty ? 'لا توجد محافظات ظاهرة ضمن البيانات المحملة.' : 'لا توجد نتائج مطابقة للبحث.'))
                    : Column(
                        children: [
                          if (_viewMode == 'grid' || _searchQuery.isNotEmpty)
                            Container(
                              color: const Color(0xFFF5EFFB),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              child: const Row(
                                children: [
                                  Expanded(flex: 3, child: Text('الاسم', style: TextStyle(fontWeight: FontWeight.bold))),
                                  Expanded(flex: 2, child: Text('الكود', style: TextStyle(fontWeight: FontWeight.bold))),
                                  Expanded(flex: 2, child: Text('المستوى', style: TextStyle(fontWeight: FontWeight.bold))),
                                  SizedBox(width: 82, child: Text('الحالة', style: TextStyle(fontWeight: FontWeight.bold))),
                                  SizedBox(width: 90, child: Text('إجراءات', style: TextStyle(fontWeight: FontWeight.bold))),
                                ],
                              ),
                            ),
                          Expanded(
                            child: ListView.builder(
                              key: ValueKey('${_viewMode}-${_searchQuery.isEmpty ? 'all' : _searchQuery}'),
                              itemCount: visibleRows.length,
                              itemBuilder: (context, index) =>
                                  _viewMode == 'tree' && _searchQuery.isEmpty
                                      ? node(visibleRows[index], 0)
                                      : _gridRow(visibleRows[index]),
                            ),
                          ),
                        ],
                      ),
          ),
        ],
      ),
    );
  }
  Future<void> _loadCountries() async {
    final companyId = (_activeCompanyId ?? widget.companyId ?? '').trim();
    if (companyId.isEmpty || db == null) {
      if (mounted) setState(() => _countriesLoading = false);
      return;
    }
    try {
      var result = await db!.from('erp_countries')
          .select('id,company_id,country_code,country_display_code,full_name_ar,level_classification,short_ar,short_en,name_ar,name_en,is_active,show_in_app')
          .eq('company_id', companyId).order('country_display_code');
      var items = List<Map<String, dynamic>>.from(result as List);
      if (mounted) setState(() { _countries = items; _countriesLoading = false; });
    } catch (e) {
      if (mounted) setState(() { _countriesLoading = false; error = 'تعذر تحميل بيانات الدول: $e'; });
    }
  }

  Future<void> _editCountry({Map<String, dynamic>? row}) async {
    final companyId = (_activeCompanyId ?? widget.companyId ?? '').trim();
    if (companyId.isEmpty) return;
    final code = TextEditingController(text: s(row?['country_code']));
    final ar = TextEditingController(text: s(row?['name_ar']));
    final nationality = TextEditingController(text: s(row?['nationality_ar']));
    final en = TextEditingController(text: s(row?['name_en']));
    var active = row?['is_active'] != false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (dialogContext, refresh) =>
        AlertDialog(
          title: Text(row == null ? 'إضافة دولة' : 'تعديل بيانات الدولة'),
          content: SizedBox(width: 390, child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
      textAlignVertical: TextAlignVertical.center,controller: code, keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(2)],
              textAlign: TextAlign.center, decoration: const InputDecoration(labelText: 'كود الدولة (رقمان) *')),
            TextField(
      textAlignVertical: TextAlignVertical.center,controller: ar, decoration: const InputDecoration(labelText: 'اسم الدولة بالعربية *')),
            TextField(textAlignVertical: TextAlignVertical.center, controller: nationality,
              decoration: const InputDecoration(labelText: 'اسم الجنسية *')),
                  CheckboxListTile(value: active, onChanged: (v) => refresh(() => active = v ?? false),
              title: const Text('نشطة'), controlAffinity: ListTileControlAffinity.leading),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('حفظ')),
          ],
        )),
    );
    if (ok == true) {
      try {
        if (!RegExp(r'^[0-9]{2}$').hasMatch(code.text.trim()) ||
            ar.text.trim().isEmpty || nationality.text.trim().isEmpty) {
          throw ArgumentError('كود الدولة يجب أن يتكون من رقمين، واسم الدولة والجنسية مطلوبان.');
        }
        final payload = {
          'company_id': companyId, 'country_code': code.text.trim(),
          'name_ar': ar.text.trim(), 'full_name_ar': ar.text.trim(),
          'nationality_ar': nationality.text.trim(),
          'name_en': en.text.trim().isEmpty ? null : en.text.trim(),
          'is_active': active, 'updated_at': DateTime.now().toUtc().toIso8601String(),
        };
        if (row == null) {
          await db!.from('erp_countries').insert(payload);
        } else {
          await db!.from('erp_countries').update(payload).eq('id', row['id']).eq('company_id', companyId);
        }
        await _loadCountries();
        if (mounted) setState(() => message = 'تم حفظ بيانات الدولة.');
      } catch (e) {
        if (mounted) setState(() => error = 'تعذر حفظ الدولة: $e');
      }
    }
    code.dispose(); ar.dispose(); nationality.dispose(); en.dispose();
  }

  Future<void> _saveGeoField(Map<String, dynamic> row, String field, Object? value) async {
    final id = s(row['id']);
    final companyId = s(row['company_id']);
    try {
      await db!.from('erp_geographic_data')
          .update({field: value, 'updated_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', id).eq('company_id', companyId);
      ErpGeographicDataRepository.invalidate(companyId);
      if (!mounted) return;
      setState(() {
        final index = rows.indexWhere((item) => s(item['id']) == id);
        if (index >= 0) rows[index][field] = value;
        error = null;
        message = 'تم حفظ التعديل.';
      });
    } catch (e) {
      if (mounted) setState(() => error = 'تعذر حفظ التعديل: $e');
    }
  }

  Future<void> _setCountryField(Map<String, dynamic> row, String field, Object? value) async {
    await db!.from('erp_countries').update({field: value}).eq('id', row['id']);
    await _loadCountries();
  }

  Future<void> _setCountryFlag(Map<String, dynamic> row, String field, bool value) async {
    await db!.from('erp_countries').update({field: value}).eq('id', row['id']);
    await _loadCountries();
  }

  Future<void> _setGeoFlag(Map<String, dynamic> row, String field, bool value) async {
    await _saveGeoField(row, field, value);
  }

  Widget _buildCountriesTab() {
    const countryTypes = ['جمهورية','مملكة','إمارة','اتحاد إمارات','سلطنة','إمبراطورية','دولة','اتحاد فيدرالي'];
    final dataRows = <DataRow>[];
    for (var i = 0; i < _countries.length; i++) {
      final row = _countries[i];
      dataRows.add(DataRow(cells: [
        DataCell(Text((i + 1).toString())),
        DataCell(Text(s(row['country_display_code']))),
        DataCell(Text(s(row['full_name_ar']))),
        DataCell(Text(s(row['nationality_ar']))),
        DataCell(DropdownButton<String>(value: countryTypes.contains(s(row['level_classification'])) ? s(row['level_classification']) : countryTypes.first, underline: const SizedBox.shrink(), items: countryTypes.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(), onChanged: (v) { if (v != null) _setCountryField(row, 'level_classification', v); })),
        DataCell(Text(s(row['short_ar']))),
        DataCell(Text(s(row['short_en']))),
        DataCell(Checkbox(value: row['is_active'] == true, onChanged: (v) => _setCountryFlag(row, 'is_active', v ?? false), shape: const CircleBorder())),
        DataCell(Checkbox(value: row['show_in_app'] == true, onChanged: (v) => _setCountryFlag(row, 'show_in_app', v ?? false), shape: const CircleBorder())),
      ]));
    }
    return Directionality(textDirection: TextDirection.rtl, child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Card(color: const Color(0xFF3E007D), child: Padding(
          padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: const [
            Text('بيانات الدول', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
            Text('الدول وتصنيف المستوى والأكواد المعتمدة.', style: TextStyle(color: Colors.white70)),
          ]))),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Wrap(spacing: 6, children: [
            task('تحديث', Icons.refresh, Colors.blue, _countriesLoading ? null : _loadCountries),
          ])),
        if (_countriesLoading) const LinearProgressIndicator(),
        Expanded(child: _countries.isEmpty && !_countriesLoading
          ? const Center(child: Text('لا توجد دول مسجلة.'))
          : Scrollbar(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child:
              SingleChildScrollView(child: DataTable(
                headingRowColor: MaterialStateProperty.all(const Color(0xFFEDE1F8)),
                columnSpacing: 22,
                columns: const [
                  DataColumn(label: Text('م')),
                  DataColumn(label: Text('كود الدولة')),
                  DataColumn(label: Text('اسم الدولة')),
                  DataColumn(label: Text('اسم الجنسية')),
                  DataColumn(label: Text('تصنيف المستوى')),
                  DataColumn(label: Text('مختصر عربي')),
                  DataColumn(label: Text('مختصر إنجليزي')),
                  DataColumn(label: Text('نشط أو لا')),
                  DataColumn(label: Text('يظهر في التطبيق أو لا')),
                ],
                rows: dataRows,
              )),
            ))),
      ]));
  }

  String _displayAdminType(String level, dynamic raw) {
    final value = s(raw);
    const mappings = <String, String>{
      'markaz': 'مركز', 'qism': 'قسم', 'neighborhood': 'حي',
      'city': 'مدينة', 'outlying_area': 'منطقة إدارية',
      'shiyakha': 'شياخة', 'urban_locality': 'منطقة حضرية',
      'rural_locality': 'قرية',
    };
    if (mappings.containsKey(value)) return mappings[value]!;
    if (value.isNotEmpty) return value;
    return level == 'governorate' ? 'محافظة' : level == 'district' ? 'مركز' : 'منطقة حضرية';
  }

  Widget _buildLevelTab(String level) {
    final governorate = level == 'governorate';
    final district = level == 'district';
    final area = level == 'area';
    var visible = rows.where((r) => s(r['level']) == level).toList();
    if (_selectedCountryId != 'all') {
      visible = visible.where((r) => s(r['country_id']) == _selectedCountryId).toList();
    }
    if (district && _selectedGovernorateId != 'all') {
      visible = visible.where((r) => s(r['parent_id']) == _selectedGovernorateId).toList();
    }
    if (area && _selectedDistrictId != 'all') {
      visible = visible.where((r) => s(r['parent_id']) == _selectedDistrictId).toList();
    }
    visible.sort((a, b) => s(a['geo_code']).compareTo(s(b['geo_code'])));
    final countryOptions = <DropdownMenuItem<String>>[
      const DropdownMenuItem(value: 'all', child: Text('كل الدول')),
      ..._countries.map((c) => DropdownMenuItem(value: s(c['id']), child: Text(s(c['short_ar'])))),
    ];
    final govOptions = <DropdownMenuItem<String>>[
      const DropdownMenuItem(value: 'all', child: Text('كل المحافظات')),
      ...rows.where((r) => s(r['level']) == 'governorate').map((r) =>
        DropdownMenuItem(value: s(r['id']), child: Text(s(r['name_ar'])))),
    ];
    final districtOptions = <DropdownMenuItem<String>>[
      const DropdownMenuItem(value: 'all', child: Text('كل المراكز والأحياء')),
      ...rows.where((r) => s(r['level']) == 'district').map((r) =>
        DropdownMenuItem(value: s(r['id']), child: Text(s(r['name_ar'])))),
    ];
    final types = governorate
      ? const ['محافظة', 'إمارة', 'مقاطعة', 'ولاية', 'إقليم']
      : district
        ? const ['مركز', 'قسم', 'شياخة', 'حي', 'مدينة', 'منطقة إدارية']
        : const ['منطقة حضرية', 'قرية', 'عزبة', 'نجع', 'تجمع سكني', 'شياخة'];
    final columns = <DataColumn>[
      const DataColumn(label: Text('م')),
      const DataColumn(label: Text('كود الدولة')),
      const DataColumn(label: Text('اسم الدولة')),
      if (!governorate) const DataColumn(label: Text('كود المستوى الأعلى')),
      if (!governorate) const DataColumn(label: Text('اسم المستوى الأعلى')),
      DataColumn(label: Text(governorate ? 'كود المحافظة' : district ? 'كود المركز / الحي' : 'كود المنطقة')),
      DataColumn(label: Text(governorate ? 'اسم المحافظة' : district ? 'اسم المركز / الحي' : 'اسم المنطقة')),
      const DataColumn(label: Text('التصنيف')),
      if (area || governorate) const DataColumn(label: Text('مختصر عربي')),
      if (area || governorate) const DataColumn(label: Text('مختصر إنجليزي')),
      const DataColumn(label: Text('نشط أو لا')),
      const DataColumn(label: Text('يظهر في التطبيق أو لا')),
    ];
    final dataRows = <DataRow>[];
    for (var i = 0; i < visible.length; i++) {
      final row = visible[i];
      Map<String, dynamic>? parent;
      for (final candidate in rows) {
        if (s(candidate['id']) == s(row['parent_id'])) { parent = candidate; break; }
      }
      Map<String, dynamic>? country;
      for (final candidate in _countries) {
        if (s(candidate['id']) == s(row['country_id'])) { country = candidate; break; }
      }
      final cells = <DataCell>[
        DataCell(Text((i + 1).toString())),
        DataCell(Text(s(country?['country_display_code']))),
        DataCell(Text(s(country?['full_name_ar']))),
        if (!governorate) DataCell(Text(_displayGeoCode(s(parent?['level']), parent?['geo_code']))),
        if (!governorate) DataCell(Text(s(parent?['name_ar']))),
        DataCell(Text(_displayGeoCode(level, row['geo_code']))),
        DataCell(Text(s(row['name_ar']))),
        DataCell(DropdownButton<String>(
          value: types.contains(_displayAdminType(level, row['admin_type'])) ? _displayAdminType(level, row['admin_type']) : types.first,
          underline: const SizedBox.shrink(),
          items: types.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
          onChanged: (v) { if (v != null) _saveGeoField(row, 'admin_type', v); },
        )),
        if (area || governorate) DataCell(Text(s(row['short_ar']))),
        if (area || governorate) DataCell(Text(s(row['short_en']))),
        DataCell(Checkbox(value: row['is_active'] == true, onChanged: (_) => toggle(row), shape: const CircleBorder())),
        DataCell(Checkbox(value: row['show_in_app'] == true, onChanged: (v) => _setGeoFlag(row, 'show_in_app', v ?? false), shape: const CircleBorder())),
      ];
      dataRows.add(DataRow(cells: cells));
    }
    return Directionality(textDirection: TextDirection.rtl, child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.all(8), child: Wrap(spacing: 8, runSpacing: 8, children: [
          SizedBox(width: 210, child: DropdownButtonFormField<String>(
            value: _selectedCountryId, isExpanded: true,
            decoration: const InputDecoration(labelText: 'الدولة', isDense: true, border: OutlineInputBorder()),
            items: countryOptions,
            onChanged: (v) => setState(() { _selectedCountryId = v ?? 'all'; _selectedGovernorateId = 'all'; _selectedDistrictId = 'all'; }),
          )),
          if (district) SizedBox(width: 210, child: DropdownButtonFormField<String>(
            value: _selectedGovernorateId, isExpanded: true,
            decoration: const InputDecoration(labelText: 'المحافظة', isDense: true, border: OutlineInputBorder()),
            items: govOptions, onChanged: (v) => setState(() => _selectedGovernorateId = v ?? 'all'),
          )),
          if (area) SizedBox(width: 230, child: DropdownButtonFormField<String>(
            value: _selectedDistrictId, isExpanded: true,
            decoration: const InputDecoration(labelText: 'المركز أو الحي', isDense: true, border: OutlineInputBorder()),
            items: districtOptions, onChanged: (v) => setState(() => _selectedDistrictId = v ?? 'all'),
          )),
        ])),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Text('عدد السجلات: ' + visible.length.toString(), style: const TextStyle(color: Color(0xFF3E007D), fontWeight: FontWeight.bold))),
        Expanded(child: visible.isEmpty ? const Center(child: Text('لا توجد سجلات مطابقة للفلاتر.')) :
          Scrollbar(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child:
            SingleChildScrollView(child: DataTable(
              headingRowColor: MaterialStateProperty.all(const Color(0xFFEDE1F8)),
              columnSpacing: 20, columns: columns, rows: dataRows,
            )),
          ))),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(length: 5, child: Column(children: [
      Material(color: Colors.white, child: const TabBar(
        isScrollable: true,
        labelColor: Color(0xFF3E007D), unselectedLabelColor: Colors.black54,
        indicatorColor: Color(0xFFFFA015),
        tabs: [
          Tab(icon: Icon(Icons.flag_outlined), text: 'الدول'),
          Tab(icon: Icon(Icons.map_outlined), text: 'المناطق والقرى'),
          Tab(icon: Icon(Icons.location_city_outlined), text: 'المحافظات'),
          Tab(icon: Icon(Icons.apartment_outlined), text: 'المراكز والأحياء'),
          Tab(icon: Icon(Icons.account_tree_outlined), text: 'التقسيم الجغرافي'),
        ],
      )),
      Expanded(child: TabBarView(children: [
        _buildCountriesTab(),
        _buildLevelTab('area'),
        _buildLevelTab('governorate'),
        _buildLevelTab('district'),
        _buildGeographicTab(),
      ])),
    ]));
  }

}
).hasMatch(code.text.trim()) || ar.text.trim().isEmpty || nationality.text.trim().isEmpty) {
          throw ArgumentError('كود الدولة يجب أن يتكون من رقمين، واسم الدولة والجنسية مطلوبان.');
        }
        final payload = {
          'company_id': companyId, 'country_code': code.text.trim(),
          'name_ar': ar.text.trim(), 'name_en': en.text.trim().isEmpty ? null : en.text.trim(),
          'is_active': active, 'updated_at': DateTime.now().toUtc().toIso8601String(),
        };
        if (row == null) {
          await db!.from('erp_countries').insert(payload);
        } else {
          await db!.from('erp_countries').update(payload).eq('id', row['id']).eq('company_id', companyId);
        }
        await _loadCountries();
        if (mounted) setState(() => message = 'تم حفظ بيانات الدولة.');
      } catch (e) {
        if (mounted) setState(() => error = 'تعذر حفظ الدولة: $e');
      }
    }
    code.dispose(); ar.dispose(); en.dispose();
  }

  Future<void> _saveGeoField(Map<String, dynamic> row, String field, Object? value) async {
    final id = s(row['id']);
    final companyId = s(row['company_id']);
    try {
      await db!.from('erp_geographic_data')
          .update({field: value, 'updated_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', id).eq('company_id', companyId);
      ErpGeographicDataRepository.invalidate(companyId);
      if (!mounted) return;
      setState(() {
        final index = rows.indexWhere((item) => s(item['id']) == id);
        if (index >= 0) rows[index][field] = value;
        error = null;
        message = 'تم حفظ التعديل.';
      });
    } catch (e) {
      if (mounted) setState(() => error = 'تعذر حفظ التعديل: $e');
    }
  }

  Future<void> _setCountryField(Map<String, dynamic> row, String field, Object? value) async {
    await db!.from('erp_countries').update({field: value}).eq('id', row['id']);
    await _loadCountries();
  }

  Future<void> _setCountryFlag(Map<String, dynamic> row, String field, bool value) async {
    await db!.from('erp_countries').update({field: value}).eq('id', row['id']);
    await _loadCountries();
  }

  Future<void> _setGeoFlag(Map<String, dynamic> row, String field, bool value) async {
    await _saveGeoField(row, field, value);
  }

  Widget _buildCountriesTab() {
    const countryTypes = ['جمهورية','مملكة','إمارة','اتحاد إمارات','سلطنة','إمبراطورية','دولة','اتحاد فيدرالي'];
    final dataRows = <DataRow>[];
    for (var i = 0; i < _countries.length; i++) {
      final row = _countries[i];
      dataRows.add(DataRow(cells: [
        DataCell(Text((i + 1).toString())),
        DataCell(Text(s(row['country_display_code']))),
        DataCell(Text(s(row['full_name_ar']))),
        DataCell(DropdownButton<String>(value: countryTypes.contains(s(row['level_classification'])) ? s(row['level_classification']) : countryTypes.first, underline: const SizedBox.shrink(), items: countryTypes.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(), onChanged: (v) { if (v != null) _setCountryField(row, 'level_classification', v); })),
        DataCell(Text(s(row['short_ar']))),
        DataCell(Text(s(row['short_en']))),
        DataCell(Checkbox(value: row['is_active'] == true, onChanged: (v) => _setCountryFlag(row, 'is_active', v ?? false), shape: const CircleBorder())),
        DataCell(Checkbox(value: row['show_in_app'] == true, onChanged: (v) => _setCountryFlag(row, 'show_in_app', v ?? false), shape: const CircleBorder())),
      ]));
    }
    return Directionality(textDirection: TextDirection.rtl, child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Card(color: const Color(0xFF3E007D), child: Padding(
          padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: const [
            Text('بيانات الدول', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
            Text('الدول وتصنيف المستوى والأكواد المعتمدة.', style: TextStyle(color: Colors.white70)),
          ]))),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Wrap(spacing: 6, children: [
            task('تحديث', Icons.refresh, Colors.blue, _countriesLoading ? null : _loadCountries),
          ])),
        if (_countriesLoading) const LinearProgressIndicator(),
        Expanded(child: _countries.isEmpty && !_countriesLoading
          ? const Center(child: Text('لا توجد دول مسجلة.'))
          : Scrollbar(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child:
              SingleChildScrollView(child: DataTable(
                headingRowColor: MaterialStateProperty.all(const Color(0xFFEDE1F8)),
                columnSpacing: 22,
                columns: const [
                  DataColumn(label: Text('م')),
                  DataColumn(label: Text('كود الدولة')),
                  DataColumn(label: Text('اسم الدولة')),
                  DataColumn(label: Text('تصنيف المستوى')),
                  DataColumn(label: Text('مختصر عربي')),
                  DataColumn(label: Text('مختصر إنجليزي')),
                  DataColumn(label: Text('نشط أو لا')),
                  DataColumn(label: Text('يظهر في التطبيق أو لا')),
                ],
                rows: dataRows,
              )),
            ))),
      ]));
  }

  String _displayAdminType(String level, dynamic raw) {
    final value = s(raw);
    const mappings = <String, String>{
      'markaz': 'مركز', 'qism': 'قسم', 'neighborhood': 'حي',
      'city': 'مدينة', 'outlying_area': 'منطقة إدارية',
      'shiyakha': 'شياخة', 'urban_locality': 'منطقة حضرية',
      'rural_locality': 'قرية',
    };
    if (mappings.containsKey(value)) return mappings[value]!;
    if (value.isNotEmpty) return value;
    return level == 'governorate' ? 'محافظة' : level == 'district' ? 'مركز' : 'منطقة حضرية';
  }

  Widget _buildLevelTab(String level) {
    final governorate = level == 'governorate';
    final district = level == 'district';
    final area = level == 'area';
    var visible = rows.where((r) => s(r['level']) == level).toList();
    if (_selectedCountryId != 'all') {
      visible = visible.where((r) => s(r['country_id']) == _selectedCountryId).toList();
    }
    if (district && _selectedGovernorateId != 'all') {
      visible = visible.where((r) => s(r['parent_id']) == _selectedGovernorateId).toList();
    }
    if (area && _selectedDistrictId != 'all') {
      visible = visible.where((r) => s(r['parent_id']) == _selectedDistrictId).toList();
    }
    visible.sort((a, b) => s(a['geo_code']).compareTo(s(b['geo_code'])));
    final countryOptions = <DropdownMenuItem<String>>[
      const DropdownMenuItem(value: 'all', child: Text('كل الدول')),
      ..._countries.map((c) => DropdownMenuItem(value: s(c['id']), child: Text(s(c['short_ar'])))),
    ];
    final govOptions = <DropdownMenuItem<String>>[
      const DropdownMenuItem(value: 'all', child: Text('كل المحافظات')),
      ...rows.where((r) => s(r['level']) == 'governorate').map((r) =>
        DropdownMenuItem(value: s(r['id']), child: Text(s(r['name_ar'])))),
    ];
    final districtOptions = <DropdownMenuItem<String>>[
      const DropdownMenuItem(value: 'all', child: Text('كل المراكز والأحياء')),
      ...rows.where((r) => s(r['level']) == 'district').map((r) =>
        DropdownMenuItem(value: s(r['id']), child: Text(s(r['name_ar'])))),
    ];
    final types = governorate
      ? const ['محافظة', 'إمارة', 'مقاطعة', 'ولاية', 'إقليم']
      : district
        ? const ['مركز', 'قسم', 'شياخة', 'حي', 'مدينة', 'منطقة إدارية']
        : const ['منطقة حضرية', 'قرية', 'عزبة', 'نجع', 'تجمع سكني', 'شياخة'];
    final columns = <DataColumn>[
      const DataColumn(label: Text('م')),
      const DataColumn(label: Text('كود الدولة')),
      const DataColumn(label: Text('اسم الدولة')),
      if (!governorate) const DataColumn(label: Text('كود المستوى الأعلى')),
      if (!governorate) const DataColumn(label: Text('اسم المستوى الأعلى')),
      DataColumn(label: Text(governorate ? 'كود المحافظة' : district ? 'كود المركز / الحي' : 'كود المنطقة')),
      DataColumn(label: Text(governorate ? 'اسم المحافظة' : district ? 'اسم المركز / الحي' : 'اسم المنطقة')),
      const DataColumn(label: Text('التصنيف')),
      if (area || governorate) const DataColumn(label: Text('مختصر عربي')),
      if (area || governorate) const DataColumn(label: Text('مختصر إنجليزي')),
      const DataColumn(label: Text('نشط أو لا')),
      const DataColumn(label: Text('يظهر في التطبيق أو لا')),
    ];
    final dataRows = <DataRow>[];
    for (var i = 0; i < visible.length; i++) {
      final row = visible[i];
      Map<String, dynamic>? parent;
      for (final candidate in rows) {
        if (s(candidate['id']) == s(row['parent_id'])) { parent = candidate; break; }
      }
      Map<String, dynamic>? country;
      for (final candidate in _countries) {
        if (s(candidate['id']) == s(row['country_id'])) { country = candidate; break; }
      }
      final cells = <DataCell>[
        DataCell(Text((i + 1).toString())),
        DataCell(Text(s(country?['country_display_code']))),
        DataCell(Text(s(country?['full_name_ar']))),
        if (!governorate) DataCell(Text(_displayGeoCode(s(parent?['level']), parent?['geo_code']))),
        if (!governorate) DataCell(Text(s(parent?['name_ar']))),
        DataCell(Text(_displayGeoCode(level, row['geo_code']))),
        DataCell(Text(s(row['name_ar']))),
        DataCell(DropdownButton<String>(
          value: types.contains(_displayAdminType(level, row['admin_type'])) ? _displayAdminType(level, row['admin_type']) : types.first,
          underline: const SizedBox.shrink(),
          items: types.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
          onChanged: (v) { if (v != null) _saveGeoField(row, 'admin_type', v); },
        )),
        if (area || governorate) DataCell(Text(s(row['short_ar']))),
        if (area || governorate) DataCell(Text(s(row['short_en']))),
        DataCell(Checkbox(value: row['is_active'] == true, onChanged: (_) => toggle(row), shape: const CircleBorder())),
        DataCell(Checkbox(value: row['show_in_app'] == true, onChanged: (v) => _setGeoFlag(row, 'show_in_app', v ?? false), shape: const CircleBorder())),
      ];
      dataRows.add(DataRow(cells: cells));
    }
    return Directionality(textDirection: TextDirection.rtl, child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.all(8), child: Wrap(spacing: 8, runSpacing: 8, children: [
          SizedBox(width: 210, child: DropdownButtonFormField<String>(
            value: _selectedCountryId, isExpanded: true,
            decoration: const InputDecoration(labelText: 'الدولة', isDense: true, border: OutlineInputBorder()),
            items: countryOptions,
            onChanged: (v) => setState(() { _selectedCountryId = v ?? 'all'; _selectedGovernorateId = 'all'; _selectedDistrictId = 'all'; }),
          )),
          if (district) SizedBox(width: 210, child: DropdownButtonFormField<String>(
            value: _selectedGovernorateId, isExpanded: true,
            decoration: const InputDecoration(labelText: 'المحافظة', isDense: true, border: OutlineInputBorder()),
            items: govOptions, onChanged: (v) => setState(() => _selectedGovernorateId = v ?? 'all'),
          )),
          if (area) SizedBox(width: 230, child: DropdownButtonFormField<String>(
            value: _selectedDistrictId, isExpanded: true,
            decoration: const InputDecoration(labelText: 'المركز أو الحي', isDense: true, border: OutlineInputBorder()),
            items: districtOptions, onChanged: (v) => setState(() => _selectedDistrictId = v ?? 'all'),
          )),
        ])),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Text('عدد السجلات: ' + visible.length.toString(), style: const TextStyle(color: Color(0xFF3E007D), fontWeight: FontWeight.bold))),
        Expanded(child: visible.isEmpty ? const Center(child: Text('لا توجد سجلات مطابقة للفلاتر.')) :
          Scrollbar(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child:
            SingleChildScrollView(child: DataTable(
              headingRowColor: MaterialStateProperty.all(const Color(0xFFEDE1F8)),
              columnSpacing: 20, columns: columns, rows: dataRows,
            )),
          ))),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(length: 5, child: Column(children: [
      Material(color: Colors.white, child: const TabBar(
        isScrollable: true,
        labelColor: Color(0xFF3E007D), unselectedLabelColor: Colors.black54,
        indicatorColor: Color(0xFFFFA015),
        tabs: [
          Tab(icon: Icon(Icons.flag_outlined), text: 'الدول'),
          Tab(icon: Icon(Icons.map_outlined), text: 'المناطق والقرى'),
          Tab(icon: Icon(Icons.location_city_outlined), text: 'المحافظات'),
          Tab(icon: Icon(Icons.apartment_outlined), text: 'المراكز والأحياء'),
          Tab(icon: Icon(Icons.account_tree_outlined), text: 'التقسيم الجغرافي'),
        ],
      )),
      Expanded(child: TabBarView(children: [
        _buildCountriesTab(),
        _buildLevelTab('area'),
        _buildLevelTab('governorate'),
        _buildLevelTab('district'),
        _buildGeographicTab(),
      ])),
    ]));
  }

}
).hasMatch(code.text.trim()) ||
            ar.text.trim().isEmpty || nationality.text.trim().isEmpty) {
          throw ArgumentError('كود الدولة يجب أن يتكون من رقمين، واسم الدولة والجنسية مطلوبان.');
        }
        final payload = {
          'company_id': companyId, 'country_code': code.text.trim(),
          'name_ar': ar.text.trim(), 'full_name_ar': ar.text.trim(),
          'nationality_ar': nationality.text.trim(),
          'name_en': en.text.trim().isEmpty ? null : en.text.trim(),
          'is_active': active, 'updated_at': DateTime.now().toUtc().toIso8601String(),
        };
        if (row == null) {
          await db!.from('erp_countries').insert(payload);
        } else {
          await db!.from('erp_countries').update(payload).eq('id', row['id']).eq('company_id', companyId);
        }
        await _loadCountries();
        if (mounted) setState(() => message = 'تم حفظ بيانات الدولة.');
      } catch (e) {
        if (mounted) setState(() => error = 'تعذر حفظ الدولة: $e');
      }
    }
    code.dispose(); ar.dispose(); nationality.dispose(); en.dispose();
  }

  Future<void> _saveGeoField(Map<String, dynamic> row, String field, Object? value) async {
    final id = s(row['id']);
    final companyId = s(row['company_id']);
    try {
      await db!.from('erp_geographic_data')
          .update({field: value, 'updated_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', id).eq('company_id', companyId);
      ErpGeographicDataRepository.invalidate(companyId);
      if (!mounted) return;
      setState(() {
        final index = rows.indexWhere((item) => s(item['id']) == id);
        if (index >= 0) rows[index][field] = value;
        error = null;
        message = 'تم حفظ التعديل.';
      });
    } catch (e) {
      if (mounted) setState(() => error = 'تعذر حفظ التعديل: $e');
    }
  }

  Future<void> _setCountryField(Map<String, dynamic> row, String field, Object? value) async {
    await db!.from('erp_countries').update({field: value}).eq('id', row['id']);
    await _loadCountries();
  }

  Future<void> _setCountryFlag(Map<String, dynamic> row, String field, bool value) async {
    await db!.from('erp_countries').update({field: value}).eq('id', row['id']);
    await _loadCountries();
  }

  Future<void> _setGeoFlag(Map<String, dynamic> row, String field, bool value) async {
    await _saveGeoField(row, field, value);
  }

  Widget _buildCountriesTab() {
    const countryTypes = ['جمهورية','مملكة','إمارة','اتحاد إمارات','سلطنة','إمبراطورية','دولة','اتحاد فيدرالي'];
    final dataRows = <DataRow>[];
    for (var i = 0; i < _countries.length; i++) {
      final row = _countries[i];
      dataRows.add(DataRow(cells: [
        DataCell(Text((i + 1).toString())),
        DataCell(Text(s(row['country_display_code']))),
        DataCell(Text(s(row['full_name_ar']))),
        DataCell(Text(s(row['nationality_ar']))),
        DataCell(DropdownButton<String>(value: countryTypes.contains(s(row['level_classification'])) ? s(row['level_classification']) : countryTypes.first, underline: const SizedBox.shrink(), items: countryTypes.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(), onChanged: (v) { if (v != null) _setCountryField(row, 'level_classification', v); })),
        DataCell(Text(s(row['short_ar']))),
        DataCell(Text(s(row['short_en']))),
        DataCell(Checkbox(value: row['is_active'] == true, onChanged: (v) => _setCountryFlag(row, 'is_active', v ?? false), shape: const CircleBorder())),
        DataCell(Checkbox(value: row['show_in_app'] == true, onChanged: (v) => _setCountryFlag(row, 'show_in_app', v ?? false), shape: const CircleBorder())),
      ]));
    }
    return Directionality(textDirection: TextDirection.rtl, child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Card(color: const Color(0xFF3E007D), child: Padding(
          padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: const [
            Text('بيانات الدول', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
            Text('الدول وتصنيف المستوى والأكواد المعتمدة.', style: TextStyle(color: Colors.white70)),
          ]))),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Wrap(spacing: 6, children: [
            task('تحديث', Icons.refresh, Colors.blue, _countriesLoading ? null : _loadCountries),
          ])),
        if (_countriesLoading) const LinearProgressIndicator(),
        Expanded(child: _countries.isEmpty && !_countriesLoading
          ? const Center(child: Text('لا توجد دول مسجلة.'))
          : Scrollbar(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child:
              SingleChildScrollView(child: DataTable(
                headingRowColor: MaterialStateProperty.all(const Color(0xFFEDE1F8)),
                columnSpacing: 22,
                columns: const [
                  DataColumn(label: Text('م')),
                  DataColumn(label: Text('كود الدولة')),
                  DataColumn(label: Text('اسم الدولة')),
                  DataColumn(label: Text('اسم الجنسية')),
                  DataColumn(label: Text('تصنيف المستوى')),
                  DataColumn(label: Text('مختصر عربي')),
                  DataColumn(label: Text('مختصر إنجليزي')),
                  DataColumn(label: Text('نشط أو لا')),
                  DataColumn(label: Text('يظهر في التطبيق أو لا')),
                ],
                rows: dataRows,
              )),
            ))),
      ]));
  }

  String _displayAdminType(String level, dynamic raw) {
    final value = s(raw);
    const mappings = <String, String>{
      'markaz': 'مركز', 'qism': 'قسم', 'neighborhood': 'حي',
      'city': 'مدينة', 'outlying_area': 'منطقة إدارية',
      'shiyakha': 'شياخة', 'urban_locality': 'منطقة حضرية',
      'rural_locality': 'قرية',
    };
    if (mappings.containsKey(value)) return mappings[value]!;
    if (value.isNotEmpty) return value;
    return level == 'governorate' ? 'محافظة' : level == 'district' ? 'مركز' : 'منطقة حضرية';
  }

  Widget _buildLevelTab(String level) {
    final governorate = level == 'governorate';
    final district = level == 'district';
    final area = level == 'area';
    var visible = rows.where((r) => s(r['level']) == level).toList();
    if (_selectedCountryId != 'all') {
      visible = visible.where((r) => s(r['country_id']) == _selectedCountryId).toList();
    }
    if (district && _selectedGovernorateId != 'all') {
      visible = visible.where((r) => s(r['parent_id']) == _selectedGovernorateId).toList();
    }
    if (area && _selectedDistrictId != 'all') {
      visible = visible.where((r) => s(r['parent_id']) == _selectedDistrictId).toList();
    }
    visible.sort((a, b) => s(a['geo_code']).compareTo(s(b['geo_code'])));
    final countryOptions = <DropdownMenuItem<String>>[
      const DropdownMenuItem(value: 'all', child: Text('كل الدول')),
      ..._countries.map((c) => DropdownMenuItem(value: s(c['id']), child: Text(s(c['short_ar'])))),
    ];
    final govOptions = <DropdownMenuItem<String>>[
      const DropdownMenuItem(value: 'all', child: Text('كل المحافظات')),
      ...rows.where((r) => s(r['level']) == 'governorate').map((r) =>
        DropdownMenuItem(value: s(r['id']), child: Text(s(r['name_ar'])))),
    ];
    final districtOptions = <DropdownMenuItem<String>>[
      const DropdownMenuItem(value: 'all', child: Text('كل المراكز والأحياء')),
      ...rows.where((r) => s(r['level']) == 'district').map((r) =>
        DropdownMenuItem(value: s(r['id']), child: Text(s(r['name_ar'])))),
    ];
    final types = governorate
      ? const ['محافظة', 'إمارة', 'مقاطعة', 'ولاية', 'إقليم']
      : district
        ? const ['مركز', 'قسم', 'شياخة', 'حي', 'مدينة', 'منطقة إدارية']
        : const ['منطقة حضرية', 'قرية', 'عزبة', 'نجع', 'تجمع سكني', 'شياخة'];
    final columns = <DataColumn>[
      const DataColumn(label: Text('م')),
      const DataColumn(label: Text('كود الدولة')),
      const DataColumn(label: Text('اسم الدولة')),
      if (!governorate) const DataColumn(label: Text('كود المستوى الأعلى')),
      if (!governorate) const DataColumn(label: Text('اسم المستوى الأعلى')),
      DataColumn(label: Text(governorate ? 'كود المحافظة' : district ? 'كود المركز / الحي' : 'كود المنطقة')),
      DataColumn(label: Text(governorate ? 'اسم المحافظة' : district ? 'اسم المركز / الحي' : 'اسم المنطقة')),
      const DataColumn(label: Text('التصنيف')),
      if (area || governorate) const DataColumn(label: Text('مختصر عربي')),
      if (area || governorate) const DataColumn(label: Text('مختصر إنجليزي')),
      const DataColumn(label: Text('نشط أو لا')),
      const DataColumn(label: Text('يظهر في التطبيق أو لا')),
    ];
    final dataRows = <DataRow>[];
    for (var i = 0; i < visible.length; i++) {
      final row = visible[i];
      Map<String, dynamic>? parent;
      for (final candidate in rows) {
        if (s(candidate['id']) == s(row['parent_id'])) { parent = candidate; break; }
      }
      Map<String, dynamic>? country;
      for (final candidate in _countries) {
        if (s(candidate['id']) == s(row['country_id'])) { country = candidate; break; }
      }
      final cells = <DataCell>[
        DataCell(Text((i + 1).toString())),
        DataCell(Text(s(country?['country_display_code']))),
        DataCell(Text(s(country?['full_name_ar']))),
        if (!governorate) DataCell(Text(_displayGeoCode(s(parent?['level']), parent?['geo_code']))),
        if (!governorate) DataCell(Text(s(parent?['name_ar']))),
        DataCell(Text(_displayGeoCode(level, row['geo_code']))),
        DataCell(Text(s(row['name_ar']))),
        DataCell(DropdownButton<String>(
          value: types.contains(_displayAdminType(level, row['admin_type'])) ? _displayAdminType(level, row['admin_type']) : types.first,
          underline: const SizedBox.shrink(),
          items: types.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
          onChanged: (v) { if (v != null) _saveGeoField(row, 'admin_type', v); },
        )),
        if (area || governorate) DataCell(Text(s(row['short_ar']))),
        if (area || governorate) DataCell(Text(s(row['short_en']))),
        DataCell(Checkbox(value: row['is_active'] == true, onChanged: (_) => toggle(row), shape: const CircleBorder())),
        DataCell(Checkbox(value: row['show_in_app'] == true, onChanged: (v) => _setGeoFlag(row, 'show_in_app', v ?? false), shape: const CircleBorder())),
      ];
      dataRows.add(DataRow(cells: cells));
    }
    return Directionality(textDirection: TextDirection.rtl, child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.all(8), child: Wrap(spacing: 8, runSpacing: 8, children: [
          SizedBox(width: 210, child: DropdownButtonFormField<String>(
            value: _selectedCountryId, isExpanded: true,
            decoration: const InputDecoration(labelText: 'الدولة', isDense: true, border: OutlineInputBorder()),
            items: countryOptions,
            onChanged: (v) => setState(() { _selectedCountryId = v ?? 'all'; _selectedGovernorateId = 'all'; _selectedDistrictId = 'all'; }),
          )),
          if (district) SizedBox(width: 210, child: DropdownButtonFormField<String>(
            value: _selectedGovernorateId, isExpanded: true,
            decoration: const InputDecoration(labelText: 'المحافظة', isDense: true, border: OutlineInputBorder()),
            items: govOptions, onChanged: (v) => setState(() => _selectedGovernorateId = v ?? 'all'),
          )),
          if (area) SizedBox(width: 230, child: DropdownButtonFormField<String>(
            value: _selectedDistrictId, isExpanded: true,
            decoration: const InputDecoration(labelText: 'المركز أو الحي', isDense: true, border: OutlineInputBorder()),
            items: districtOptions, onChanged: (v) => setState(() => _selectedDistrictId = v ?? 'all'),
          )),
        ])),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Text('عدد السجلات: ' + visible.length.toString(), style: const TextStyle(color: Color(0xFF3E007D), fontWeight: FontWeight.bold))),
        Expanded(child: visible.isEmpty ? const Center(child: Text('لا توجد سجلات مطابقة للفلاتر.')) :
          Scrollbar(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child:
            SingleChildScrollView(child: DataTable(
              headingRowColor: MaterialStateProperty.all(const Color(0xFFEDE1F8)),
              columnSpacing: 20, columns: columns, rows: dataRows,
            )),
          ))),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(length: 5, child: Column(children: [
      Material(color: Colors.white, child: const TabBar(
        isScrollable: true,
        labelColor: Color(0xFF3E007D), unselectedLabelColor: Colors.black54,
        indicatorColor: Color(0xFFFFA015),
        tabs: [
          Tab(icon: Icon(Icons.flag_outlined), text: 'الدول'),
          Tab(icon: Icon(Icons.map_outlined), text: 'المناطق والقرى'),
          Tab(icon: Icon(Icons.location_city_outlined), text: 'المحافظات'),
          Tab(icon: Icon(Icons.apartment_outlined), text: 'المراكز والأحياء'),
          Tab(icon: Icon(Icons.account_tree_outlined), text: 'التقسيم الجغرافي'),
        ],
      )),
      Expanded(child: TabBarView(children: [
        _buildCountriesTab(),
        _buildLevelTab('area'),
        _buildLevelTab('governorate'),
        _buildLevelTab('district'),
        _buildGeographicTab(),
      ])),
    ]));
  }

}
).hasMatch(code.text.trim()) || ar.text.trim().isEmpty || nationality.text.trim().isEmpty) {
          throw ArgumentError('كود الدولة يجب أن يتكون من رقمين، واسم الدولة والجنسية مطلوبان.');
        }
        final payload = {
          'company_id': companyId, 'country_code': code.text.trim(),
          'name_ar': ar.text.trim(), 'name_en': en.text.trim().isEmpty ? null : en.text.trim(),
          'is_active': active, 'updated_at': DateTime.now().toUtc().toIso8601String(),
        };
        if (row == null) {
          await db!.from('erp_countries').insert(payload);
        } else {
          await db!.from('erp_countries').update(payload).eq('id', row['id']).eq('company_id', companyId);
        }
        await _loadCountries();
        if (mounted) setState(() => message = 'تم حفظ بيانات الدولة.');
      } catch (e) {
        if (mounted) setState(() => error = 'تعذر حفظ الدولة: $e');
      }
    }
    code.dispose(); ar.dispose(); en.dispose();
  }

  Future<void> _saveGeoField(Map<String, dynamic> row, String field, Object? value) async {
    final id = s(row['id']);
    final companyId = s(row['company_id']);
    try {
      await db!.from('erp_geographic_data')
          .update({field: value, 'updated_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', id).eq('company_id', companyId);
      ErpGeographicDataRepository.invalidate(companyId);
      if (!mounted) return;
      setState(() {
        final index = rows.indexWhere((item) => s(item['id']) == id);
        if (index >= 0) rows[index][field] = value;
        error = null;
        message = 'تم حفظ التعديل.';
      });
    } catch (e) {
      if (mounted) setState(() => error = 'تعذر حفظ التعديل: $e');
    }
  }

  Future<void> _setCountryField(Map<String, dynamic> row, String field, Object? value) async {
    await db!.from('erp_countries').update({field: value}).eq('id', row['id']);
    await _loadCountries();
  }

  Future<void> _setCountryFlag(Map<String, dynamic> row, String field, bool value) async {
    await db!.from('erp_countries').update({field: value}).eq('id', row['id']);
    await _loadCountries();
  }

  Future<void> _setGeoFlag(Map<String, dynamic> row, String field, bool value) async {
    await _saveGeoField(row, field, value);
  }

  Widget _buildCountriesTab() {
    const countryTypes = ['جمهورية','مملكة','إمارة','اتحاد إمارات','سلطنة','إمبراطورية','دولة','اتحاد فيدرالي'];
    final dataRows = <DataRow>[];
    for (var i = 0; i < _countries.length; i++) {
      final row = _countries[i];
      dataRows.add(DataRow(cells: [
        DataCell(Text((i + 1).toString())),
        DataCell(Text(s(row['country_display_code']))),
        DataCell(Text(s(row['full_name_ar']))),
        DataCell(DropdownButton<String>(value: countryTypes.contains(s(row['level_classification'])) ? s(row['level_classification']) : countryTypes.first, underline: const SizedBox.shrink(), items: countryTypes.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(), onChanged: (v) { if (v != null) _setCountryField(row, 'level_classification', v); })),
        DataCell(Text(s(row['short_ar']))),
        DataCell(Text(s(row['short_en']))),
        DataCell(Checkbox(value: row['is_active'] == true, onChanged: (v) => _setCountryFlag(row, 'is_active', v ?? false), shape: const CircleBorder())),
        DataCell(Checkbox(value: row['show_in_app'] == true, onChanged: (v) => _setCountryFlag(row, 'show_in_app', v ?? false), shape: const CircleBorder())),
      ]));
    }
    return Directionality(textDirection: TextDirection.rtl, child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Card(color: const Color(0xFF3E007D), child: Padding(
          padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: const [
            Text('بيانات الدول', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
            Text('الدول وتصنيف المستوى والأكواد المعتمدة.', style: TextStyle(color: Colors.white70)),
          ]))),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Wrap(spacing: 6, children: [
            task('تحديث', Icons.refresh, Colors.blue, _countriesLoading ? null : _loadCountries),
          ])),
        if (_countriesLoading) const LinearProgressIndicator(),
        Expanded(child: _countries.isEmpty && !_countriesLoading
          ? const Center(child: Text('لا توجد دول مسجلة.'))
          : Scrollbar(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child:
              SingleChildScrollView(child: DataTable(
                headingRowColor: MaterialStateProperty.all(const Color(0xFFEDE1F8)),
                columnSpacing: 22,
                columns: const [
                  DataColumn(label: Text('م')),
                  DataColumn(label: Text('كود الدولة')),
                  DataColumn(label: Text('اسم الدولة')),
                  DataColumn(label: Text('تصنيف المستوى')),
                  DataColumn(label: Text('مختصر عربي')),
                  DataColumn(label: Text('مختصر إنجليزي')),
                  DataColumn(label: Text('نشط أو لا')),
                  DataColumn(label: Text('يظهر في التطبيق أو لا')),
                ],
                rows: dataRows,
              )),
            ))),
      ]));
  }

  String _displayAdminType(String level, dynamic raw) {
    final value = s(raw);
    const mappings = <String, String>{
      'markaz': 'مركز', 'qism': 'قسم', 'neighborhood': 'حي',
      'city': 'مدينة', 'outlying_area': 'منطقة إدارية',
      'shiyakha': 'شياخة', 'urban_locality': 'منطقة حضرية',
      'rural_locality': 'قرية',
    };
    if (mappings.containsKey(value)) return mappings[value]!;
    if (value.isNotEmpty) return value;
    return level == 'governorate' ? 'محافظة' : level == 'district' ? 'مركز' : 'منطقة حضرية';
  }

  Widget _buildLevelTab(String level) {
    final governorate = level == 'governorate';
    final district = level == 'district';
    final area = level == 'area';
    var visible = rows.where((r) => s(r['level']) == level).toList();
    if (_selectedCountryId != 'all') {
      visible = visible.where((r) => s(r['country_id']) == _selectedCountryId).toList();
    }
    if (district && _selectedGovernorateId != 'all') {
      visible = visible.where((r) => s(r['parent_id']) == _selectedGovernorateId).toList();
    }
    if (area && _selectedDistrictId != 'all') {
      visible = visible.where((r) => s(r['parent_id']) == _selectedDistrictId).toList();
    }
    visible.sort((a, b) => s(a['geo_code']).compareTo(s(b['geo_code'])));
    final countryOptions = <DropdownMenuItem<String>>[
      const DropdownMenuItem(value: 'all', child: Text('كل الدول')),
      ..._countries.map((c) => DropdownMenuItem(value: s(c['id']), child: Text(s(c['short_ar'])))),
    ];
    final govOptions = <DropdownMenuItem<String>>[
      const DropdownMenuItem(value: 'all', child: Text('كل المحافظات')),
      ...rows.where((r) => s(r['level']) == 'governorate').map((r) =>
        DropdownMenuItem(value: s(r['id']), child: Text(s(r['name_ar'])))),
    ];
    final districtOptions = <DropdownMenuItem<String>>[
      const DropdownMenuItem(value: 'all', child: Text('كل المراكز والأحياء')),
      ...rows.where((r) => s(r['level']) == 'district').map((r) =>
        DropdownMenuItem(value: s(r['id']), child: Text(s(r['name_ar'])))),
    ];
    final types = governorate
      ? const ['محافظة', 'إمارة', 'مقاطعة', 'ولاية', 'إقليم']
      : district
        ? const ['مركز', 'قسم', 'شياخة', 'حي', 'مدينة', 'منطقة إدارية']
        : const ['منطقة حضرية', 'قرية', 'عزبة', 'نجع', 'تجمع سكني', 'شياخة'];
    final columns = <DataColumn>[
      const DataColumn(label: Text('م')),
      const DataColumn(label: Text('كود الدولة')),
      const DataColumn(label: Text('اسم الدولة')),
      if (!governorate) const DataColumn(label: Text('كود المستوى الأعلى')),
      if (!governorate) const DataColumn(label: Text('اسم المستوى الأعلى')),
      DataColumn(label: Text(governorate ? 'كود المحافظة' : district ? 'كود المركز / الحي' : 'كود المنطقة')),
      DataColumn(label: Text(governorate ? 'اسم المحافظة' : district ? 'اسم المركز / الحي' : 'اسم المنطقة')),
      const DataColumn(label: Text('التصنيف')),
      if (area || governorate) const DataColumn(label: Text('مختصر عربي')),
      if (area || governorate) const DataColumn(label: Text('مختصر إنجليزي')),
      const DataColumn(label: Text('نشط أو لا')),
      const DataColumn(label: Text('يظهر في التطبيق أو لا')),
    ];
    final dataRows = <DataRow>[];
    for (var i = 0; i < visible.length; i++) {
      final row = visible[i];
      Map<String, dynamic>? parent;
      for (final candidate in rows) {
        if (s(candidate['id']) == s(row['parent_id'])) { parent = candidate; break; }
      }
      Map<String, dynamic>? country;
      for (final candidate in _countries) {
        if (s(candidate['id']) == s(row['country_id'])) { country = candidate; break; }
      }
      final cells = <DataCell>[
        DataCell(Text((i + 1).toString())),
        DataCell(Text(s(country?['country_display_code']))),
        DataCell(Text(s(country?['full_name_ar']))),
        if (!governorate) DataCell(Text(_displayGeoCode(s(parent?['level']), parent?['geo_code']))),
        if (!governorate) DataCell(Text(s(parent?['name_ar']))),
        DataCell(Text(_displayGeoCode(level, row['geo_code']))),
        DataCell(Text(s(row['name_ar']))),
        DataCell(DropdownButton<String>(
          value: types.contains(_displayAdminType(level, row['admin_type'])) ? _displayAdminType(level, row['admin_type']) : types.first,
          underline: const SizedBox.shrink(),
          items: types.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
          onChanged: (v) { if (v != null) _saveGeoField(row, 'admin_type', v); },
        )),
        if (area || governorate) DataCell(Text(s(row['short_ar']))),
        if (area || governorate) DataCell(Text(s(row['short_en']))),
        DataCell(Checkbox(value: row['is_active'] == true, onChanged: (_) => toggle(row), shape: const CircleBorder())),
        DataCell(Checkbox(value: row['show_in_app'] == true, onChanged: (v) => _setGeoFlag(row, 'show_in_app', v ?? false), shape: const CircleBorder())),
      ];
      dataRows.add(DataRow(cells: cells));
    }
    return Directionality(textDirection: TextDirection.rtl, child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.all(8), child: Wrap(spacing: 8, runSpacing: 8, children: [
          SizedBox(width: 210, child: DropdownButtonFormField<String>(
            value: _selectedCountryId, isExpanded: true,
            decoration: const InputDecoration(labelText: 'الدولة', isDense: true, border: OutlineInputBorder()),
            items: countryOptions,
            onChanged: (v) => setState(() { _selectedCountryId = v ?? 'all'; _selectedGovernorateId = 'all'; _selectedDistrictId = 'all'; }),
          )),
          if (district) SizedBox(width: 210, child: DropdownButtonFormField<String>(
            value: _selectedGovernorateId, isExpanded: true,
            decoration: const InputDecoration(labelText: 'المحافظة', isDense: true, border: OutlineInputBorder()),
            items: govOptions, onChanged: (v) => setState(() => _selectedGovernorateId = v ?? 'all'),
          )),
          if (area) SizedBox(width: 230, child: DropdownButtonFormField<String>(
            value: _selectedDistrictId, isExpanded: true,
            decoration: const InputDecoration(labelText: 'المركز أو الحي', isDense: true, border: OutlineInputBorder()),
            items: districtOptions, onChanged: (v) => setState(() => _selectedDistrictId = v ?? 'all'),
          )),
        ])),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Text('عدد السجلات: ' + visible.length.toString(), style: const TextStyle(color: Color(0xFF3E007D), fontWeight: FontWeight.bold))),
        Expanded(child: visible.isEmpty ? const Center(child: Text('لا توجد سجلات مطابقة للفلاتر.')) :
          Scrollbar(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child:
            SingleChildScrollView(child: DataTable(
              headingRowColor: MaterialStateProperty.all(const Color(0xFFEDE1F8)),
              columnSpacing: 20, columns: columns, rows: dataRows,
            )),
          ))),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(length: 5, child: Column(children: [
      Material(color: Colors.white, child: const TabBar(
        isScrollable: true,
        labelColor: Color(0xFF3E007D), unselectedLabelColor: Colors.black54,
        indicatorColor: Color(0xFFFFA015),
        tabs: [
          Tab(icon: Icon(Icons.flag_outlined), text: 'الدول'),
          Tab(icon: Icon(Icons.map_outlined), text: 'المناطق والقرى'),
          Tab(icon: Icon(Icons.location_city_outlined), text: 'المحافظات'),
          Tab(icon: Icon(Icons.apartment_outlined), text: 'المراكز والأحياء'),
          Tab(icon: Icon(Icons.account_tree_outlined), text: 'التقسيم الجغرافي'),
        ],
      )),
      Expanded(child: TabBarView(children: [
        _buildCountriesTab(),
        _buildLevelTab('area'),
        _buildLevelTab('governorate'),
        _buildLevelTab('district'),
        _buildGeographicTab(),
      ])),
    ]));
  }

}
