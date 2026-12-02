import 'dart:convert';
import '../widgets/erp_center_toast.dart';
import '../services/erp_print_support.dart';
import 'package:excel/excel.dart' as excel;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../widgets/erp_keyboard_navigation.dart';
import '../widgets/erp_quick_task_button.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'erp_user_classifications_screen.dart';
import '../services/erp_menu_catalog.dart';

const _userAdminPurple = Color(0xFF3E007D);
const _userAdminCanvas = Color(0xFFF7F5FA);
const _userAdminActions = <String>['مسموح','تحديث','إضافة','حفظ','تعديل','حذف','معاينة','طباعة','استيراد Excel','تصدير Excel','طباعة PDF','الوصول السريع'];
const _userAdminActionFields = <String,String>{'مسموح':'can_access','تحديث':'can_refresh','إضافة':'can_add','حفظ':'can_save','تعديل':'can_edit','حذف':'can_delete','معاينة':'can_preview','طباعة':'can_print','استيراد Excel':'can_import_excel','تصدير Excel':'can_export_excel','طباعة PDF':'can_print_pdf','الوصول السريع':'show_in_quick_tasks'};
const _permissionActions = <String>['مسموح','تحديث','إضافة','حفظ','تعديل','حذف','معاينة','طباعة','استيراد Excel','تصدير Excel','PDF'];
const _permissionActionFields = <String,String>{'مسموح':'can_access','تحديث':'can_refresh','إضافة':'can_add','حفظ':'can_save','تعديل':'can_edit','حذف':'can_delete','معاينة':'can_preview','طباعة':'can_print','Excel':'can_import_excel','استيراد Excel':'can_import_excel','تصدير Excel':'can_export_excel','PDF':'can_print_pdf'};
const _userAdminTree = ErpMenuCatalog.modules;

class ErpUserAdminScreen extends StatefulWidget {
  const ErpUserAdminScreen({super.key, required this.companyId, required this.initialView});
  final String? companyId;
  final String initialView;
  @override
  State<ErpUserAdminScreen> createState() => _ErpUserAdminScreenState();
}

class _ErpUserAdminScreenState extends State<ErpUserAdminScreen> {
  SupabaseClient? _db;
  final _picker = ImagePicker();
  late String _view;
  bool _loading = false, _saving = false, _editMode = false;
  String? _error, _message, _selectedId, _selectedUserId;
  List<Map<String,dynamic>> _rows = [], _types = [], _users = [], _templates = [], _rules = [];
  List<Map<String,dynamic>> _branches = [], _warehouses = [], _employees = [], _classifications = [], _activityOptions = [];
  bool _permissionAllUsers = true;
  String _permissionMode = 'template';
  final Set<String> _permissionSelectedUserIds = <String>{};
  String? _selectedTemplateId;
  String? _selectedNodeKind;
  String _viewMode = 'tree';
  final Set<String> _expandedHierarchyNodes = <String>{};
  final TextEditingController _hierarchySearchController = TextEditingController();
  String _hierarchySearch = '';
  String? _activeCompanyId;
  static const _typeNames = <String,String>{
    'types':'أنواع المستخدمين','users':'المستخدمين','hierarchy':'احتياطي شاشة المستخدمين','classifications':'تصنيفات المستخدمين','templates':'قوالب صلاحيات المستخدمين','permissions':'صلاحيات المستخدمين'
  };

  @override void initState() { super.initState(); _view=widget.initialView; _activeCompanyId=widget.companyId; try {_db=Supabase.instance.client;} catch (_) {} _load(); }
  @override void didUpdateWidget(covariant ErpUserAdminScreen oldWidget) { super.didUpdateWidget(oldWidget); if(oldWidget.companyId!=widget.companyId || oldWidget.initialView!=widget.initialView){_activeCompanyId=widget.companyId;_view=widget.initialView;_load();} }
  @override void dispose() { _hierarchySearchController.dispose(); super.dispose(); }
  String _s(dynamic v) => (v??'').toString();

  String _nextUniqueName(String base, {String field = 'name_ar'}) {
    final used = _rows
        .map((row) => _s(row[field]))
        .where((value) => value.isNotEmpty)
        .toSet();
    if (!used.contains(base)) return base;
    var suffix = 2;
    while (used.contains('$base $suffix')) {
      suffix++;
    }
    return '$base $suffix';
  }

  // Always keep the user-types grid visible even if database reads/writes are
  // blocked by company membership or RLS. These rows are preview-only until saved.
  List<Map<String, dynamic>> _localDefaultUserTypes() {
    const defaults = <Map<String, dynamic>>[
      {'name_ar':'ادمن','name_en':'Admin','description':'إدارة النظام والصلاحيات','show_at_login':false},
      {'name_ar':'مورد','name_en':'Supplier','description':'توريد الأصناف والأسعار','show_at_login':true},
      {'name_ar':'عميل','name_en':'Customer','description':'شراء الأصناف ومتابعة الطلبات','show_at_login':true},
      {'name_ar':'شركة شحن','name_en':'Shipping Company','description':'إدارة الشحن والتوصيل','show_at_login':true},
      {'name_ar':'مندوب','name_en':'Sales Representative','description':'البيع والتوزيع والتحصيل','show_at_login':true},
    ];
    return List<Map<String, dynamic>>.generate(defaults.length, (i) => {
      'id': 'local-default-user-type-$i',
      'type_code': i + 1,
      'type_code_display': 'Typ${(i + 1).toString().padLeft(2, '0')}',
      ...defaults[i],
      'is_active': true,
      '_local_default': true,
    });
  }
  String get _company => (_activeCompanyId ?? widget.companyId ?? '').trim();
  bool get _isHierarchy => _view=='hierarchy';
  bool get _isType => _view=='types';
  bool get _isUser => _view=='users';
  bool get _isTemplate => _view=='templates';
  bool get _isPermissions => _view=='permissions';
  String get _table => _isType?'erp_user_types':_isUser?'erp_users':'erp_permission_templates';

  Future<void> _load() async {
    if (!mounted) return;
    if (_db == null) {
      setState(() {
        _loading = false;
        _error = 'الاتصال بقاعدة البيانات غير متاح.';
        if (_isType || _isHierarchy) {
          _types = _localDefaultUserTypes();
          _rows = List<Map<String, dynamic>>.from(_types);
          _message = 'الجريد ظاهر بالأنواع الافتراضية للمعاينة، لكن قاعدة البيانات غير متاحة حاليًا.';
        }
      });
      return;
    }
    setState(() { _loading = true; _error = null; _message = null; });
    try {
      // Resolve the signed-in user's active company even when the dashboard supplied a stale
      // company ID. A stale non-empty ID must not leave this screen with an empty types grid.
      final userId = _db!.auth.currentUser?.id;
      if (userId != null) {
        try {
          final memberships = await _db!
              .from('erp_company_members')
              .select('company_id')
              .eq('user_id', userId)
              .eq('is_active', true)
              .order('created_at');
          final ids = (memberships as List)
              .map((row) => (row['company_id'] ?? '').toString())
              .where((id) => id.isNotEmpty)
              .toList();
          if (ids.isNotEmpty && !ids.contains(_company)) {
            _activeCompanyId = ids.first;
          } else if (_company.isEmpty && ids.isNotEmpty) {
            _activeCompanyId = ids.first;
          }
        } catch (_) {
          // Continue with the company ID supplied by the parent if membership lookup is unavailable.
        }
      }
      if (_company.isEmpty) {
        throw StateError('لم يتم العثور على شركة نشطة مرتبطة بالمستخدم الحالي.');
      }
      if (_isUser || _isHierarchy) {
        final activityRows = await _db!.from('activity_types')
            .select('code,name,is_active,show_in_app,sort_order')
            .eq('is_active', true)
            .eq('show_in_app', true)
            .order('sort_order');
        _activityOptions = (activityRows as List)
            .map((item) => Map<String, dynamic>.from(item as Map))
            .where((item) => _s(item['code']).isNotEmpty && _s(item['name']).isNotEmpty)
            .toList();
      }
      String? loadWarning;
      List<Map<String, dynamic>> typeList = [];
      List<Map<String, dynamic>> userList = [];
      List<Map<String, dynamic>> templateList = [];

      if (_isType || _isUser || _isHierarchy || _isPermissions) {
        try {
        final result = await _db!.from('erp_user_types').select().eq('company_id', _company).order('type_code');
        typeList = (result as List).map((x) => Map<String, dynamic>.from(x)).toList();
        const defaults = <Map<String, dynamic>>[
          {'name_ar':'ادمن','name_en':'Admin','description':'إدارة النظام والصلاحيات','show_at_login':false},
          {'name_ar':'مورد','name_en':'Supplier','description':'توريد الأصناف والأسعار','show_at_login':true},
          {'name_ar':'عميل','name_en':'Customer','description':'شراء الأصناف ومتابعة الطلبات','show_at_login':true},
          {'name_ar':'شركة شحن','name_en':'Shipping Company','description':'إدارة الشحن والتوصيل','show_at_login':true},
          {'name_ar':'مندوب','name_en':'Sales Representative','description':'البيع والتوزيع والتحصيل','show_at_login':true},
        ];
        // Repair missing defaults one at a time. A denied/duplicate insert must
        // not abort the whole screen load or hide already-saved rows.
        var seedWarning = false;
        for (final type in defaults) {
          final exists = typeList.any((row) => _s(row['name_ar']) == type['name_ar']);
          if (!exists) {
            try {
              // Idempotent seed: another tab/session may have created this type
              // after the initial read. Ignore the unique (company_id, name_ar)
              // conflict instead of surfacing a failed request in database logs.
              await _db!.from('erp_user_types').upsert(<String,dynamic>{
                ...type, 'company_id':_company, 'is_active':true,
              }, onConflict: 'company_id,name_ar', ignoreDuplicates: true);
            } catch (_) {
              seedWarning = true;
            }
          }
        }
        // Always show all saved types, including Delegate; never filter a type
        // from the grid because it is legacy or not shown at login.
        typeList = (await _db!.from('erp_user_types').select()
            .eq('company_id', _company).order('type_code') as List)
            .map((x) => Map<String, dynamic>.from(x))
            .toList();
        if (seedWarning && typeList.length < 5 && mounted) {
          setState(() => _message = 'تم تحميل الأنواع الموجودة، لكن تعذر إنشاء بعض الأنواع الناقصة. راجع صلاحيات المالك/المدير وسياسات قاعدة البيانات.');
        }
        if (typeList.isEmpty) {
          typeList = _localDefaultUserTypes();
          if (mounted) setState(() => _message =
            'تعذر جلب أنواع المستخدمين المحفوظة من قاعدة البيانات؛ يعرض الجدول الأنواع الافتراضية للمعاينة. راجع عضوية الشركة وسياسات RLS ثم اضغط تحديث.');
        }
        const priority = {'ادمن':0,'مورد':1,'عميل':2,'شركة شحن':3,'مندوب':4,'موظف':5};
        typeList.sort((a,b) => (priority[_s(a['name_ar'])] ?? 99).compareTo(priority[_s(b['name_ar'])] ?? 99));
        } catch (e) {
          // A type-table/RLS failure must not abort loading the independent users table.
          typeList = _localDefaultUserTypes();
          loadWarning = 'تعذر تحميل أنواع المستخدمين من قاعدة البيانات؛ تظهر الأنواع الافتراضية للمعاينة. تفاصيل الخطأ: $e';
        }
      }
      if (_isUser || _isHierarchy || _isPermissions) {
        // Load users directly; avoid a fragile PostgREST embedded foreign-key relationship.
        try {
          final result = await _db!.from('erp_users').select().eq('company_id', _company);
          userList = (result as List).map((x) => Map<String,dynamic>.from(x)).toList();
        } catch (e) {
          // Keep the screen alive and show the actual data-access failure rather than
          // replacing the entire hierarchy with an empty widget.
          userList = [];
          loadWarning = 'تعذر تحميل المستخدمين من قاعدة البيانات. راجع الشركة النشطة وسياسات RLS. تفاصيل الخطأ: $e';
        }
        // User codes contain the numeric user-type code followed by a 5-digit serial.
        // Sort by the trailing serial, not by the inherited type segment.
        int codeNumber(Map<String, dynamic> row) {
          final match = RegExp(r'(\d+)$').firstMatch((row['user_code'] ?? '').toString());
          return int.tryParse(match?.group(1) ?? '') ?? 0;
        }
        userList.sort((a, b) => codeNumber(a).compareTo(codeNumber(b)));
        if (_isUser || _isHierarchy) {
          try {
            final classifications = await _db!.from('erp_user_classifications').select('id,company_id,user_type_id,classification_code,name_ar,name_en,is_active').eq('company_id', _company).order('classification_code');
            _classifications = (classifications as List).map((x) => Map<String, dynamic>.from(x)).toList();
            // Inactive/mismatched classifications must not remain selectable on existing rows.
            for (final user in userList) {
              final classificationId = _s(user['classification_id']);
              if (classificationId.isNotEmpty && !_classifications.any((x) => _s(x['id']) == classificationId && _s(x['user_type_id']) == _s(user['user_type_id']) && x['is_active'] == true)) {
                user['classification_id'] = null;
              }
            }
          } catch (_) { _classifications = []; }
          try {
            final e = await _db!.from('erp_employees').select('id,employee_code,full_name,full_name_en,is_active').eq('company_id', _company).eq('is_active', true).order('employee_code');
            _employees = (e as List).map((x) => Map<String,dynamic>.from(x)).toList();
          } catch (_) { _employees = []; }
          try {
            final b = await _db!.from('erp_branches').select().eq('company_id', _company).eq('is_active', true).order('branch_code');
            _branches = (b as List).map((x) => Map<String,dynamic>.from(x)).toList();
          } catch (_) { _branches = []; }
          try {
            final w = await _db!.from('erp_warehouses').select().eq('company_id', _company).eq('is_active', true).order('warehouse_name');
            _warehouses = (w as List).map((x) => Map<String,dynamic>.from(x)).toList();
          } catch (_) { _warehouses = []; }
        }
      }
      if (_isTemplate || _isPermissions) {
        final result = await _db!.from('erp_permission_templates').select().eq('company_id', _company).order('template_code');
        templateList = (result as List).map((x) => Map<String,dynamic>.from(x)).toList();
      }
      if (!mounted) return;
      setState(() {
        _types=typeList; _users=userList; _templates=templateList;
        _rows=_isType?typeList:_isHierarchy?typeList:_isTemplate?templateList:userList;
        if (_selectedId != null && (_isHierarchy ? !typeList.any((r)=>_s(r['id'])==_selectedId) && !userList.any((r)=>_s(r['id'])==_selectedId) : !_rows.any((r)=>_s(r['id'])==_selectedId))) _selectedId=null;
        // Selecting the templates tab must always select its first saved template;
        // otherwise the detail grid can render only its headers.
        if (_isTemplate && _selectedId == null && templateList.isNotEmpty) {
          _selectedId = _s(templateList.first['id']);
        }
        if (_selectedUserId != null && !userList.any((r)=>_s(r['id'])==_selectedUserId)) _selectedUserId=null;
        if (_selectedUserId==null && userList.isNotEmpty) _selectedUserId=_s(userList.first['id']);
        if (_selectedTemplateId != null && !templateList.any((r)=>_s(r['id'])==_selectedTemplateId)) _selectedTemplateId=null;
        if (_selectedTemplateId==null && templateList.isNotEmpty) _selectedTemplateId=_s(templateList.first['id']);
        _loading=false; _error=loadWarning;
        if ((_isUser || _isHierarchy) && userList.isEmpty && loadWarning == null) _message='لا توجد سجلات مستخدمين محفوظة لهذه الشركة حتى الآن. يمكنك إضافة مستخدم من زر إضافة.';
        if ((_isType || _isHierarchy) && typeList.any((r)=>r['_local_default']==true)) _message='أنواع المستخدمين الافتراضية معروضة في الجدول، لكن تعذر حفظها في قاعدة البيانات بسبب الصلاحيات أو سياسات RLS. يمكنك مراجعة السياسات ثم الضغط على تحديث.';
        if ((_isType || _isHierarchy) && typeList.length < 5) _message='عدد أنواع المستخدمين أقل من 5؛ راجع صلاحيات قاعدة البيانات ثم اضغط تحديث لإكمال الأنواع الناقصة.';
      });
      if (_isTemplate && _selectedId!=null) await _loadRules();
      if (_isPermissions) await _loadUserRules();
    } catch(e) {
      if (mounted) setState(() {
        _loading=false;
        _error='تعذر تحميل بيانات الشاشة: $e';
        if (_isType || _isHierarchy) {
          _types = _localDefaultUserTypes();
          _rows = List<Map<String, dynamic>>.from(_types);
          _message = 'تم إظهار الأنواع الافتراضية في الجريد للمعاينة. تعذر الوصول إلى بيانات قاعدة البيانات؛ لا تُعتبر هذه الصفوف محفوظة حتى تنجح المزامنة.';
        }
      });
    }
  }

  Map<String, dynamic> _normalizeActivityPermissionRow(Map<String, dynamic> row) {
    if (row['menu_name'] == 'إعدادات عامة' && row['submenu_name'] == 'بيانات أساسية') {
      const legacyPages = <String, String>{
        'بيانات الأنشطة': 'أنواع وفئات الأنشطة',
        'أنواع الأنشطة': 'أنواع وفئات الأنشطة',
        'الفروع': 'فروع الشركة',
        'المستخدمين': 'شاشات المستخدمين',
      };
      final oldPage = row['page_name']?.toString();
      final currentPage = legacyPages[oldPage];
      if (currentPage != null) return {...row, 'page_name': currentPage};
    }
    return row;
  }

  Future<void> _loadRules() async {
    if(_selectedId==null)return;
    try {
      final result=await _db!.from('erp_permission_template_rules').select()
          .eq('company_id',_company).eq('template_id',_selectedId!)
          .order('menu_name').order('submenu_name').order('page_name');
      final loaded=(result as List).map((x)=>_normalizeActivityPermissionRow(Map<String,dynamic>.from(x))).toList();
      if(loaded.isEmpty) {
        // A new/legacy template may not have rule rows yet. Build an editable
        // in-memory matrix for every menu, submenu and page so the grid is never
        // reduced to a header-only table. These rows are persisted by Save.
        for(final menu in _userAdminTree.entries) {
          loaded.add({
            'company_id':_company,'template_id':_selectedId,
            'menu_name':menu.key,'submenu_name':'*','page_name':'*',
            for(final field in _userAdminActionFields.values) field:false,
          });
          for(final sub in menu.value.entries) {
            loaded.add({
              'company_id':_company,'template_id':_selectedId,
              'menu_name':menu.key,'submenu_name':sub.key,'page_name':'*',
              for(final field in _userAdminActionFields.values) field:false,
            });
            for(final page in sub.value) {
              loaded.add({
                'company_id':_company,'template_id':_selectedId,
                'menu_name':menu.key,'submenu_name':sub.key,'page_name':page,
                for(final field in _userAdminActionFields.values) field:false,
              });
            }
          }
        }
      }
      if(mounted)setState((){_rules=loaded;_error=null;if(loaded.isNotEmpty && (result as List).isEmpty)_message='القالب المحدد لا يحتوي على تفاصيل محفوظة بعد؛ تم إظهار جميع القوائم والشاشات كمسودة. عدّل الصلاحيات ثم اضغط حفظ.';});
    } catch(e){if(mounted)setState(()=>_error='تعذر تحميل تفاصيل القالب: $e');}
  }
  Future<void> _loadUserRules() async {
    if(_selectedUserId==null)return;
    try { final result=await _db!.from('erp_user_permission_matrix').select().eq('company_id',_company);
      if(mounted)setState(()=>_rules=(result as List).map((x)=>_normalizeActivityPermissionRow(Map<String,dynamic>.from(x))).toList());
    } catch(e){if(mounted)setState(()=>_error='تعذر تحميل صلاحيات المستخدم: $e');}
  }

  bool _hierarchyMatches(Map<String, dynamic> row, {required bool type}) {
    if (_hierarchySearch.isEmpty) return true;
    final code = _s(row[type ? 'type_code' : 'user_code']).toLowerCase();
    return code.contains(_hierarchySearch) ||
      _s(row['name_ar']).toLowerCase().contains(_hierarchySearch) ||
      _s(row['name_en']).toLowerCase().contains(_hierarchySearch);
  }

  List<Map<String, dynamic>> _usersForType(String typeId) => _users
      .where((u) => _s(u['user_type_id']) == typeId && _s(u['parent_user_id']).isEmpty)
      .toList();

  List<Map<String, dynamic>> _childrenForUser(String userId) => _users
      .where((u) => _s(u['parent_user_id']) == userId)
      .toList();

  bool _typeBranchMatches(Map<String, dynamic> type) {
    if (_hierarchyMatches(type, type: true)) return true;
    for (final user in _users.where((u) => _s(u['user_type_id']) == _s(type['id']))) {
      if (_userBranchMatches(user)) return true;
    }
    return false;
  }

  bool _userBranchMatches(Map<String, dynamic> user) {
    if (_hierarchyMatches(user, type: false)) return true;
    return _childrenForUser(_s(user['id'])).any(_userBranchMatches);
  }

  void _selectHierarchyNode(String kind, Map<String, dynamic> row) {
    setState(() {
      _selectedNodeKind = kind;
      _selectedId = _s(row['id']);
      _selectedUserId = kind == 'user' ? _s(row['id']) : null;
      _message = kind == 'type' ? 'تم تحديد نوع المستخدم.' :
        _s(row['parent_user_id']).isEmpty ? 'تم تحديد المستخدم الرئيسي.' : 'تم تحديد مستخدم فرعي.';
    });
  }

  Future<void> _addHierarchyNode() async {
    if (_db == null || _company.isEmpty) {
      setState(() => _error = 'اتصل بقاعدة البيانات وحدد الشركة قبل الإضافة.');
      return;
    }
    try {
      if (_selectedNodeKind == 'user') {
        final parent = _users.where((u) => _s(u['id']) == _selectedId).firstOrNull;
        if (parent == null) {
          setState(() => _error = 'حدد المستخدم الذي تريد إضافة مستخدم فرعي تحته.');
          return;
        }
        final employee = await _pickEmployee();
        if (employee == null) { if(mounted)setState(()=>_error='لا يمكن إنشاء مستخدم فرعي دون اختيار موظف نشط.'); return; }
        final result = await _db!.from('erp_users').insert({
          'company_id': _company,
          'employee_id': employee['id'],
          'name_ar': _s(employee['full_name']),
          'name_en': _s(employee['full_name_en']).isNotEmpty ? employee['full_name_en'] : employee['full_name'],
          'user_type_id': parent['user_type_id'],
          'parent_user_id': parent['id'],
          'is_active': true,
          'has_sub_warehouse': false,
          'primary_activity_code': _activityOptions.isEmpty ? null : _s(_activityOptions.first['code']),
          'allowed_activity_codes': _activityOptions.isEmpty ? <String>[] : [_s(_activityOptions.first['code'])],
        }).select().single();
        final row = Map<String, dynamic>.from(result);
        setState(() {
          _users.add(row);
          _selectedId = _s(row['id']);
          _selectedNodeKind = 'user';
          _editMode = true;
          _error = null;
          _message = 'تمت إضافة مستخدم فرعي تحت المستخدم المحدد. أكمل بياناته ثم اضغط حفظ.';
        });
      } else if (_selectedNodeKind == 'type') {
        final selectedType = _types.where((t) => _s(t['id']) == _selectedId).firstOrNull;
        if (selectedType == null || selectedType['is_active'] != true) { setState(() => _error = 'اختر نوع مستخدم نشطًا قبل إضافة مستخدم تحته.'); return; }
        final employee = await _pickEmployee();
        if (employee == null) { if(mounted)setState(()=>_error='لا يمكن إنشاء مستخدم دون اختيار موظف نشط.'); return; }
        final result = await _db!.from('erp_users').insert({
          'company_id': _company,
          'employee_id': employee['id'],
          'name_ar': _s(employee['full_name']),
          'name_en': _s(employee['full_name_en']).isNotEmpty ? employee['full_name_en'] : employee['full_name'],
          'user_type_id': _selectedId,
          'parent_user_id': null,
          'is_active': true,
          'has_sub_warehouse': false,
          'primary_activity_code': _activityOptions.isEmpty ? null : _s(_activityOptions.first['code']),
          'allowed_activity_codes': _activityOptions.isEmpty ? <String>[] : [_s(_activityOptions.first['code'])],
        }).select().single();
        final row = Map<String, dynamic>.from(result);
        setState(() {
          _users.add(row);
          _selectedId = _s(row['id']);
          _selectedNodeKind = 'user';
          _selectedUserId = _s(row['id']);
          _editMode = true;
          _error = null;
          _message = 'تمت إضافة مستخدم رئيسي تحت نوع المستخدم المحدد.';
        });
      } else {
        final result = await _db!.from('erp_user_types').insert({
          'company_id': _company,
          'name_ar': 'نوع مستخدم جديد',
          'name_en': 'New user type',
          'description': '',
          'show_at_login': false,
          'is_active': true,
        }).select().single();
        final row = Map<String, dynamic>.from(result);
        setState(() {
          _types.add(row);
          _selectedId = _s(row['id']);
          _selectedNodeKind = 'type';
          _editMode = true;
          _error = null;
          _message = 'تمت إضافة نوع مستخدم جديد.';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذرت إضافة العنصر الهرمي: $e');
    }
  }

  Future<void> _saveHierarchy() async {
    if (!_editMode) {
      setState(() => _error = 'اضغط تعديل أو إضافة أولًا قبل حفظ التغييرات.');
      return;
    }
    if (_types.any((r) => r['_local_default'] == true)) {
      setState(() => _error = 'لا يمكن حفظ الأنواع الافتراضية للمعاينة؛ اضغط تحديث حتى تُحمّل الأنواع المحفوظة من قاعدة البيانات.');
      return;
    }
    if (_saving || _db == null) return;
    setState(() { _saving = true; _error = null; });
    try {
      // Validate the entire hierarchy before the first write so a weak password or missing
      // employee link cannot leave an avoidable half-saved batch.
      for (final user in _users) {
        final type = _types.where((t) => _s(t['id']) == _s(user['user_type_id'])).firstOrNull;
        if (type == null || type['is_active'] != true) throw StateError('اختر نوع مستخدم نشطًا للسجل «${_s(user['name_ar'])}».');
        if (_userTypeRequiresEmployee(type) && _s(user['employee_id']).isEmpty) throw StateError('يجب ربط المستخدم ${_s(user['name_ar'])} بموظف نشط باستخدام F1.');
        final classificationId = _s(user['classification_id']);
        if (classificationId.isNotEmpty && !_classifications.any((x) => _s(x['id']) == classificationId && _s(x['user_type_id']) == _s(user['user_type_id']) && x['is_active'] == true)) throw StateError('اختر تصنيفًا نشطًا تابعًا لنوع المستخدم المحدد.');
        final password = _s(user['_password_draft']);
        if (password.isNotEmpty && password.length < 8) throw StateError('كلمة المرور للمستخدم ${_s(user['name_ar'])} يجب ألا تقل عن 8 أحرف.');
      }
      for (final type in _types) {
        final id = _s(type['id']);
        if (id.isEmpty || type['_local_default'] == true) continue;
        await _db!.from('erp_user_types').update({
          'name_ar': _s(type['name_ar']).trim(),
          'name_en': _s(type['name_en']).trim(),
          'image_data': type['image_data'],
          'is_active': type['is_active'] == true,
          'show_at_login': type['show_at_login'] == true,
        }).eq('company_id', _company).eq('id', id);
      }
      for (final user in _users) {
        final id = _s(user['id']);
        if (id.isEmpty) continue;
        final selectedType = _types.where((t) => _s(t['id']) == _s(user['user_type_id'])).firstOrNull;
        if (selectedType == null || selectedType['is_active'] != true) throw StateError('اختر نوع مستخدم نشطًا للسجل «${_s(user['name_ar'])}».');
        if (_userTypeRequiresEmployee(selectedType) && _s(user['employee_id']).isEmpty) throw StateError('يجب ربط المستخدم ${_s(user['name_ar'])} بموظف نشط باستخدام F1.');
        final classificationId = _s(user['classification_id']);
        if (classificationId.isNotEmpty && !_classifications.any((x) => _s(x['id']) == classificationId && _s(x['user_type_id']) == _s(user['user_type_id']) && x['is_active'] == true)) throw StateError('اختر تصنيفًا نشطًا تابعًا لنوع المستخدم المحدد.');
        await _db!.from('erp_users').update({
          'name_ar': _s(user['name_ar']).trim(),
          'name_en': _s(user['name_en']).trim(),
          'employee_id': user['employee_id'],
          'classification_id': user['classification_id'],
          'image_data': user['image_data'],
          'is_active': user['is_active'] == true,
          'user_type_id': user['user_type_id'],
          'parent_user_id': _s(user['parent_user_id']).isEmpty ? null : user['parent_user_id'],
          'has_sub_warehouse': user['has_sub_warehouse'] == true,
          'primary_activity_code': _s(user['primary_activity_code']).isEmpty ? (_activityOptions.isEmpty ? null : _s(_activityOptions.first['code'])) : user['primary_activity_code'],
          'allowed_activity_codes': user['allowed_activity_codes'] is List && (user['allowed_activity_codes'] as List).isNotEmpty
              ? user['allowed_activity_codes']
              : (_s(user['primary_activity_code']).isNotEmpty ? [_s(user['primary_activity_code'])] : (_activityOptions.isEmpty ? <String>[] : [_s(_activityOptions.first['code'])])),
        }).eq('company_id', _company).eq('id', id);
        final password = _s(user['_password_draft']);
        if (password.isNotEmpty) {
          await _db!.rpc('set_erp_user_password', params: {'p_user_id': id, 'p_password': password});
          user['_password_draft'] = '';
        }
      }
      if (mounted) setState(() { _editMode = false; _message = 'تم حفظ أنواع المستخدمين والمستخدمين وعلاقاتهم في قاعدة البيانات.'; });
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر حفظ الهيكل الهرمي للمستخدمين: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _deleteHierarchyNode() async {
    if (_selectedId == null || _selectedNodeKind == null) {
      setState(() => _error = 'حدد نوع مستخدم أو مستخدمًا من الشجرة أولًا.');
      return;
    }
    if (!_editMode) {
      setState(() => _error = 'اضغط تعديل أولًا قبل الحذف.');
      return;
    }
    final isType = _selectedNodeKind == 'type';
    final hasChildren = !isType && _childrenForUser(_selectedId!).isNotEmpty;
    final linkedUsers = isType && _users.any((u) => _s(u['user_type_id']) == _selectedId);
    if (linkedUsers) {
      setState(() => _error = 'لا يمكن حذف نوع المستخدم لأنه مرتبط بمستخدمين. انقل المستخدمين إلى نوع آخر أو احذفهم أولًا.');
      return;
    }
    final prompt = isType
      ? 'سيتم حذف نوع المستخدم المحدد. هل تريد المتابعة؟'
      : hasChildren
        ? 'هذا المستخدم له مستخدمون فرعيون. حذف السجل قد يجعلهم مستخدمين رئيسيين. هل تريد المتابعة؟'
        : 'هل تريد حذف المستخدم المحدد؟';
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('تأكيد الحذف'), content: Text(prompt),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No / لا')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Yes / نعم، احذف')),
      ],
    ));
    if (ok != true) return;
    try {
      if (isType) {
        await _db!.from('erp_user_types').delete().eq('company_id', _company).eq('id', _selectedId!);
        _types.removeWhere((t) => _s(t['id']) == _selectedId);
      } else {
        await _db!.from('erp_users').delete().eq('company_id', _company).eq('id', _selectedId!);
        _users.removeWhere((u) => _s(u['id']) == _selectedId);
      }
      setState(() { _selectedId = null; _selectedNodeKind = null; _editMode = false; });
      await _load();
      if (mounted) setState(() => _message = 'تم حذف السجل المحدد.');
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر الحذف: $e');
    }
  }

  Widget _hierarchyTreeNode(Map<String, dynamic> row, int depth, {required String kind}) {
    final isType = kind == 'type';
    final id = _s(row['id']);
    final nodeKey = '$kind:$id';
    final children = isType
        ? _usersForType(id).where(_userBranchMatches).toList()
        : _childrenForUser(id).where(_userBranchMatches).toList();
    final hasChildren = children.isNotEmpty;
    final expanded = _expandedHierarchyNodes.contains(nodeKey);
    final selected = _selectedNodeKind == kind && _selectedId == id;
    final color = isType ? const Color(0xFFEDE1F8) : depth == 1 ? const Color(0xFFFFE4BE) : const Color(0xFFFFDDF3);
    final level = isType ? 'نوع مستخدم' : _s(row['parent_user_id']).isEmpty ? 'مستخدم رئيسي' : 'مستخدم فرعي';
    final name = _s(row['name_ar']).trim().isEmpty ? 'بدون اسم' : _s(row['name_ar']);
    Widget statusCheck(String label, String field, {bool forceHidden = false}) {
      final value = row[field] == true;
      return Row(mainAxisSize: MainAxisSize.min, children: [
        Checkbox(
          shape: const CircleBorder(),
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          value: value,
          onChanged: _editMode ? (v) => setState(() => row[field] = v == true) : null,
        ),
        Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
      ]);
    }
    return Padding(
      padding: EdgeInsetsDirectional.only(start: depth * 14, bottom: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Material(
          color: color,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => _selectHierarchyNode(kind, row),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsetsDirectional.only(start: 6, end: 5, top: 3, bottom: 3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: selected ? _userAdminPurple : Colors.black12, width: selected ? 1.7 : 1),
              ),
              child: Row(children: [
                if (hasChildren)
                  IconButton(
                    tooltip: expanded ? 'طي الفروع' : 'فتح الفروع',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints.tightFor(width: 28, height: 30),
                    padding: EdgeInsets.zero,
                    onPressed: () => setState(() {
                      if (expanded) { _expandedHierarchyNodes.remove(nodeKey); } else { _expandedHierarchyNodes.add(nodeKey); }
                    }),
                    icon: Icon(expanded ? Icons.expand_more : Icons.chevron_left, color: _userAdminPurple, size: 20),
                  )
                else const SizedBox(width: 24),
                Icon(isType ? Icons.badge_outlined : depth == 1 ? Icons.person_outline : Icons.people_alt_outlined,
                    color: _userAdminPurple, size: 19),
                const SizedBox(width: 6),
                Expanded(
                  flex: 4,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: _editMode
                        ? Column(mainAxisSize: MainAxisSize.min, children: [
                            TextFormField(
      textAlignVertical: TextAlignVertical.center,
                              key: ValueKey('hierarchy-$kind-$id-ar'),
                              initialValue: _s(row['name_ar']),
                              onChanged: (v) => row['name_ar'] = v,
                              decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 5), labelText: 'الاسم بالعربية', border: OutlineInputBorder()),
                            ),
                            const SizedBox(height: 3),
                            TextFormField(
      textAlignVertical: TextAlignVertical.center,
                              key: ValueKey('hierarchy-$kind-$id-en'),
                              initialValue: _s(row['name_en']),
                              onChanged: (v) => row['name_en'] = v,
                              decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 5), labelText: 'English name', border: OutlineInputBorder()),
                            ),
                          ])
                        : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                            Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                            Text('$level • ${_s(row[isType ? 'type_code' : 'user_code'])}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Colors.black87)),
                            if (_s(row['name_en']).isNotEmpty) Text(_s(row['name_en']), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10)),
                          ]),
                  ),
                ),
                if (selected)
                  Flexible(
                    flex: 5,
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: Wrap(spacing: 3, runSpacing: 0, crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.end, children: [
                        statusCheck('نشط', 'is_active'),
                        if (isType)
                          statusCheck('يظهر في التطبيق', 'show_at_login')
                        else ...[
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4), minimumSize: const Size(0, 30), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                            onPressed: () => _openBranchWarehousePicker(id),
                            icon: const Icon(Icons.account_tree_outlined, size: 15),
                            label: const Text('الفروع', style: TextStyle(fontSize: 11)),
                          ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4), minimumSize: const Size(0, 30), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                            onPressed: () => _openProjectAccessPicker(id),
                            icon: const Icon(Icons.assignment_outlined, size: 15),
                            label: const Text('المشروعات', style: TextStyle(fontSize: 11)),
                          ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4), minimumSize: const Size(0, 30), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                            onPressed: () => setState(() { _selectedNodeKind = 'user'; _selectedId = id; _selectedUserId = id; }),
                            icon: const Icon(Icons.person_add_alt_1, size: 15),
                            label: const Text('فرعي', style: TextStyle(fontSize: 11)),
                          ),
                        ],
                      ]),
                    ),
                  )
                else
                  IconButton(
                    tooltip: 'تحديد السجل',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                    padding: EdgeInsets.zero,
                    onPressed: () => _selectHierarchyNode(kind, row),
                    icon: Icon(Icons.radio_button_unchecked, color: _userAdminPurple, size: 19),
                  ),
              ]),
            ),
          ),
        ),
        if (hasChildren && expanded)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 7, top: 3),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children.map((child) => _hierarchyTreeNode(child, depth + 1, kind: 'user')).toList()),
          ),
      ]),
    );
  }

  // Include every loaded user in the hierarchy grid, even if legacy links
  // point to a deleted type/parent. Guard against accidental parent cycles.
  List<Map<String, dynamic>> _flattenHierarchy() {
    final result = <Map<String, dynamic>>[];
    final visited = <String>{};
    void addUser(Map<String, dynamic> user, int depth) {
      final id = _s(user['id']);
      if (id.isEmpty || !visited.add(id)) return;
      result.add({'kind':'user','depth':depth,'row':user});
      for (final child in _childrenForUser(id)) {
        addUser(child, depth + 1);
      }
    }
    for (final type in _types) {
      result.add({'kind':'type','depth':0,'row':type});
      for (final user in _usersForType(_s(type['id']))) addUser(user, 1);
    }
    for (final user in _users) {
      if (!visited.contains(_s(user['id']))) addUser(user, 1);
    }
    return result;
  }

  List<Map<String, dynamic>> _orphanHierarchyRoots() {
    final reachable = <String>{};
    void markUser(Map<String, dynamic> user) {
      final id = _s(user['id']);
      if (id.isEmpty || !reachable.add(id)) return;
      for (final child in _childrenForUser(id)) {
        markUser(child);
      }
    }
    for (final type in _types) {
      for (final user in _usersForType(_s(type['id']))) markUser(user);
    }
    final orphans = _users.where((u) => !reachable.contains(_s(u['id']))).toList();
    final orphanIds = orphans.map((u) => _s(u['id'])).toSet();
    final roots = orphans.where((u) => !orphanIds.contains(_s(u['parent_user_id']))).toList();
    return roots.isEmpty && orphans.isNotEmpty ? orphans : roots;
  }

  Widget _hierarchyView() {
    if (_expandedHierarchyNodes.isEmpty && _hierarchySearch.isEmpty) {
      _expandedHierarchyNodes.addAll(_types.map((t) => 'type:' + _s(t['id'])));
    }
    final types = _types.where(_typeBranchMatches).toList();
    final flat = _flattenHierarchy().where((item) {
      final row = Map<String, dynamic>.from(item['row'] as Map);
      return item['kind'] == 'type' ? _typeBranchMatches(row) : _userBranchMatches(row);
    }).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.fromLTRB(8, 6, 8, 4), child: TextField(
      textAlignVertical: TextAlignVertical.center,
        controller: _hierarchySearchController,
        onChanged: (v) => setState(() => _hierarchySearch = v.trim().toLowerCase()),
        decoration: InputDecoration(labelText: 'بحث في أنواع المستخدمين وأسماء المستخدمين', prefixIcon: const Icon(Icons.search, color: _userAdminPurple), suffixIcon: _hierarchySearch.isEmpty ? null : IconButton(onPressed: () { _hierarchySearchController.clear(); setState(() => _hierarchySearch = ''); }, icon: const Icon(Icons.clear)), isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
      )),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), child: Wrap(spacing: 8, children: [
        ChoiceChip(label: const Text('عرض شجرة'), selected: _viewMode == 'tree', selectedColor: const Color(0xFFEDE1F8), onSelected: (_) => setState(() => _viewMode = 'tree')),
        ChoiceChip(label: const Text('عرض جدول'), selected: _viewMode == 'grid', selectedColor: const Color(0xFFEDE1F8), onSelected: (_) => setState(() => _viewMode = 'grid')),
      ])),
      Expanded(child: _viewMode == 'tree'
        ? ListView(padding: const EdgeInsets.all(8), children: [
            ...types.map((t) => _hierarchyTreeNode(t, 0, kind: 'type')),
            if (_orphanHierarchyRoots().isNotEmpty) ...[
              Container(
                margin: const EdgeInsetsDirectional.only(top: 8, bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF2D9),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFFFA015)),
                ),
                child: Text(
                  'مستخدمون غير مرتبطين بنوع أو بمستخدم رئيسي (' + _orphanHierarchyRoots().length.toString() + ') — تم إظهارهم بدل إخفائهم',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              ..._orphanHierarchyRoots().map((u) => _hierarchyTreeNode(u, 1, kind: 'user')),
            ],
            if (types.isEmpty && _users.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: Text('لا توجد سجلات محفوظة للأنواع أو المستخدمين. اضغط تحديث، أو إضافة لإنشاء أول سجل.')),
              ),
          ])
        : _isUser ? _masterGrid() : SingleChildScrollView(scrollDirection: Axis.horizontal, child: SingleChildScrollView(child: DataTable(
          headingRowColor: WidgetStateProperty.all(const Color(0xFFF0E8F8)),
          columns: const [DataColumn(label: Text('النوع / المستوى')), DataColumn(label: Text('الكود')), DataColumn(label: Text('الاسم العربي')), DataColumn(label: Text('الاسم الإنجليزي')), DataColumn(label: Text('الحالة'))],
          rows: flat.map((item) {
            final kind = _s(item['kind']); final depth = item['depth'] as int; final row = Map<String, dynamic>.from(item['row'] as Map); final isType = kind == 'type'; final id = _s(row['id']);
            final selected = _selectedNodeKind == kind && _selectedId == id;
            final indent = List<String>.filled(depth, '  ').join();
            final levelLabel = isType ? 'نوع مستخدم' : depth == 1 ? 'مستخدم رئيسي' : 'مستخدم فرعي';
            return DataRow(selected: selected, color: WidgetStateProperty.all(isType ? const Color(0xFFEDE1F8) : depth == 1 ? const Color(0xFFFFE4BE) : const Color(0xFFFFDDF3)), onSelectChanged: (_) => _selectHierarchyNode(kind, row), cells: [
              DataCell(Text('$indent$levelLabel')),
              DataCell(Text(_s(row[isType ? 'type_code' : 'user_code']))),
              DataCell(SizedBox(width: 180, child: TextFormField(
      textAlignVertical: TextAlignVertical.center,key: ValueKey('hier-grid-$kind-$id-ar-$_editMode'), initialValue: _s(row['name_ar']), enabled: _editMode, onChanged: (v) => row['name_ar'] = v, decoration: const InputDecoration(isDense: true, border: OutlineInputBorder())))),
              DataCell(SizedBox(width: 180, child: TextFormField(
      textAlignVertical: TextAlignVertical.center,key: ValueKey('hier-grid-$kind-$id-en-$_editMode'), initialValue: _s(row['name_en']), enabled: _editMode, onChanged: (v) => row['name_en'] = v, decoration: const InputDecoration(isDense: true, border: OutlineInputBorder())))),
              DataCell(Checkbox(shape: const CircleBorder(), value: row['is_active'] == true, onChanged: _editMode ? (v) => setState(() => row['is_active'] = v == true) : null)),
            ]);
          }).toList(),
        )))),
    ]);
  }

  Future<String?> _requestExternalUserName() async {
    final controller = TextEditingController();
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('اسم المستخدم الخارجي'),
        content: TextField(
      textAlignVertical: TextAlignVertical.center,
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'اسم العميل أو المورد أو شركة الشحن',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (value) {
            final name = value.trim();
            if (name.isNotEmpty) Navigator.pop(ctx, name);
          },
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              final name = controller.text.trim();
              if (name.isNotEmpty) Navigator.pop(ctx, name);
            },
            child: const Text('متابعة'),
          ),
        ],
      ),
    );
    controller.dispose();
    final name = (picked ?? '').trim();
    return name.isEmpty ? null : name;
  }

  bool _userTypeRequiresEmployee(Map<String, dynamic> type) {
    final label = '${_s(type['name_ar'])} ${_s(type['name_en'])} ${_s(type['type_code_display'])}'.toLowerCase();
    const externalLabels = ['مورد', 'عميل', 'شركة شحن', 'supplier', 'customer', 'shipping company'];
    if (externalLabels.any(label.contains)) return false;
    return true;
  }

  Future<void> _add() async {
    if(_view=='hierarchy'){await _addHierarchyNode();return;}
    if(_saving||_db==null||_company.isEmpty)return;
    if(_isPermissions){setState(()=>_editMode=true);return;}
    setState(()=>_editMode=true);
    try{
      final payload=<String,dynamic>{'company_id':_company,'is_active':true};
      if(_isType){payload.addAll({'name_ar':_nextUniqueName('نوع مستخدم جديد'),'name_en':_nextUniqueName('New user type',field:'name_en'),'description':'','show_at_login':false});}
      else if(_isUser){
        final selectedType=await _pickActiveUserType();
        if(selectedType==null)return;
        if (_userTypeRequiresEmployee(selectedType)) {
          final employee=await _pickEmployee();
          if(employee==null){if(mounted)setState(()=>_error='لم تتم إضافة المستخدم. يجب اختيار موظف نشط أولًا.');return;}
          payload.addAll({'employee_id':employee['id'],'classification_id':null,'name_ar':_s(employee['full_name']),'name_en':_s(employee['full_name_en']).isNotEmpty?employee['full_name_en']:employee['full_name'],'user_type_id':selectedType['id'],'has_sub_warehouse':false});
        } else {
          final externalName = await _requestExternalUserName();
          if (externalName == null) return;
          payload.addAll({'employee_id':null,'classification_id':null,'name_ar':externalName,'name_en':externalName,'user_type_id':selectedType['id'],'has_sub_warehouse':false});
        }
      } else {payload.addAll({'name_ar':_nextUniqueName('قالب صلاحيات جديد'),'name_en':_nextUniqueName('New permission template',field:'name_en')});}
      final result=await _db!.from(_table).insert(payload).select().single();
      if(!mounted)return;
      final row=Map<String,dynamic>.from(result);
      row['_password_draft']='';row['_password_confirmation_draft']='';
      setState((){
        _rows.add(row);
        if(_isType)_types=_rows;else if(_isUser){_users=_rows;_selectedUserId=_s(row['id']);_selectedNodeKind='user';}else _templates=_rows;
        _selectedId=_s(row['id']);_error=null;_message='تم إنشاء السجل. أكمل بياناته ثم اضغط حفظ.';
      });
    }catch(e){if(mounted)setState(()=>_error='تعذر إضافة السجل: $e');}
  }

  Future<void> _save() async {
    if(_view=='hierarchy'){await _saveHierarchy();return;}
    if(!_editMode){setState(()=>_error='اضغط «تعديل» أو «إضافة» أولًا قبل تغيير البيانات.');return;}
    if(_saving||_db==null)return;
    setState(()=>_saving=true);
    try{
      // Preflight all user rows before writing any row to reduce partial saves.
      if (_isUser) {
        for (final row in _rows) {
          if (!_types.any((t)=>_s(t['id'])==_s(row['user_type_id'])&&t['is_active']==true)) throw StateError('اختر نوع مستخدم نشطًا للسجل «${_s(row['name_ar'])}».');
          final type = _types.firstWhere((t)=>_s(t['id'])==_s(row['user_type_id']));
          if (_userTypeRequiresEmployee(type) && _s(row['employee_id']).isEmpty) throw StateError('يجب ربط المستخدم ${_s(row['name_ar'])} بموظف نشط باستخدام F1.');
          final cid = _s(row['classification_id']);
          if (cid.isNotEmpty && !_classifications.any((x)=>_s(x['id'])==cid&&_s(x['user_type_id'])==_s(row['user_type_id'])&&x['is_active']==true)) throw StateError('اختر تصنيفًا نشطًا تابعًا لنوع المستخدم المحدد.');
          final password = _s(row['_password_draft']), confirm = _s(row['_password_confirmation_draft']);
          if (password.isNotEmpty || confirm.isNotEmpty) { if (password.isEmpty || password != confirm) throw StateError('كلمتا المرور غير متطابقتين للمستخدم ${_s(row['name_ar'])}.'); if (password.length < 8) throw StateError('كلمة المرور للمستخدم ${_s(row['name_ar'])} يجب ألا تقل عن 8 أحرف.'); }
          if (_s(row['name_ar']).trim().isEmpty) throw StateError('الاسم العربي مطلوب لكل مستخدم.');
        }
      }
      if(_isType||_isUser||_isTemplate){
        for(final row in _rows){
          final id=_s(row['id']);if(id.isEmpty)continue;
          final payload=<String,dynamic>{};
          if(_isType){
            final desc=_s(row['description']).trim().split(RegExp(r'\s+')).where((w)=>w.isNotEmpty).take(10).join(' ');
            payload.addAll({'name_ar':_s(row['name_ar']).trim(),'name_en':_s(row['name_en']).trim(),'description':desc,'image_data':row['image_data'],'is_active':row['is_active']==true,'show_at_login':row['show_at_login']==true});
          }
          if(_isUser){
            if(!_types.any((t)=>_s(t['id'])==_s(row['user_type_id'])&&t['is_active']==true))throw StateError('اختر نوع مستخدم نشطًا للسجل «${_s(row['name_ar'])}».');
            final selectedType=_types.firstWhere((t)=>_s(t['id'])==_s(row['user_type_id']));
            if(_userTypeRequiresEmployee(selectedType)&&_s(row['employee_id']).isEmpty)throw StateError('يجب ربط المستخدم ${_s(row['name_ar'])} بموظف نشط باستخدام F1.');
            final classificationId=_s(row['classification_id']);
            if(classificationId.isNotEmpty&&!_classifications.any((x)=>_s(x['id'])==classificationId&&_s(x['user_type_id'])==_s(row['user_type_id'])&&x['is_active']==true))throw StateError('اختر تصنيفًا نشطًا تابعًا لنوع المستخدم المحدد.');
            final password=_s(row['_password_draft']),confirm=_s(row['_password_confirmation_draft']);
            if(password.isNotEmpty||confirm.isNotEmpty){if(password.isEmpty||password!=confirm)throw StateError('كلمتا المرور غير متطابقتين للمستخدم ${_s(row['name_ar'])}.');}
            payload.addAll({'name_ar':_s(row['name_ar']).trim(),'name_en':_s(row['name_en']).trim(),'employee_id':row['employee_id'],'classification_id':row['classification_id'],'image_data':row['image_data'],'is_active':row['is_active']==true,'user_type_id':row['user_type_id'],'has_sub_warehouse':row['has_sub_warehouse']==true,'primary_activity_code':_s(row['primary_activity_code']).isEmpty?(_activityOptions.isEmpty?null:_s(_activityOptions.first['code'])):row['primary_activity_code'],'allowed_activity_codes':row['allowed_activity_codes'] is List&&(row['allowed_activity_codes'] as List).isNotEmpty?row['allowed_activity_codes']:_s(row['primary_activity_code']).isNotEmpty?[_s(row['primary_activity_code'])]:(_activityOptions.isEmpty?<String>[]:[_s(_activityOptions.first['code'])])});
          }
          if(_isTemplate)payload.addAll({'name_ar':_s(row['name_ar']).trim(),'name_en':_s(row['name_en']).trim(),'image_data':row['image_data'],'is_active':row['is_active']==true});
          await _db!.from(_table).update(payload).eq('company_id',_company).eq('id',id);
          final password=_s(row['_password_draft']);
          if(_isUser&&password.isNotEmpty){await _db!.rpc('set_erp_user_password',params:{'p_user_id':id,'p_password':password});row['_password_draft']='';row['_password_confirmation_draft']='';}
        }
        if(_isTemplate&&_selectedId!=null)for(final rule in _rules){
          final payload=<String,dynamic>{'company_id':_company,'template_id':_selectedId,'menu_name':rule['menu_name'],'submenu_name':rule['submenu_name']??'','page_name':rule['page_name']};
          for(final field in _userAdminActionFields.values)payload[field]=rule[field]==true;
          await _db!.from('erp_permission_template_rules').upsert(payload,onConflict:'template_id,menu_name,submenu_name,page_name');
        }
      }
      if(_isPermissions){
        final targets=_permissionTargetIds;if(targets.isEmpty)throw StateError('حدد مستخدمًا واحدًا على الأقل قبل حفظ الصلاحيات.');
        final draft=_rules.where((r)=>targets.contains(_s(r['user_id']))).toList();
        for(final rule in draft){final uid=_s(rule['user_id']);if(uid.isEmpty)continue;final payload=<String,dynamic>{'company_id':_company,'user_id':uid,'menu_name':rule['menu_name'],'submenu_name':rule['submenu_name']??'','page_name':rule['page_name']};for(final field in _permissionActionFields.values)payload[field]=rule[field]==true;
          payload['show_in_quick_tasks']=rule['show_in_quick_tasks']==true;await _db!.from('erp_user_permission_matrix').upsert(payload,onConflict:'user_id,menu_name,submenu_name,page_name');}
        for(final uid in targets){final keys=draft.where((r)=>_s(r['user_id'])==uid).map((r)=>'${_s(r['menu_name'])}|${_s(r['submenu_name'])}|${_s(r['page_name'])}').toSet();final old=await _db!.from('erp_user_permission_matrix').select('id,menu_name,submenu_name,page_name').eq('company_id',_company).eq('user_id',uid);for(final r in (old as List).whereType<Map<String,dynamic>>()){final key='${_s(r['menu_name'])}|${_s(r['submenu_name'])}|${_s(r['page_name'])}';if(!keys.contains(key))await _db!.from('erp_user_permission_matrix').delete().eq('company_id',_company).eq('id',r['id']);}}
      }
      if(mounted)setState(()=>_message='تم حفظ التغييرات في قاعدة البيانات.');
      if(mounted)setState(()=>_editMode=false);
      await _load();
    }catch(e){if(mounted)setState(()=>_error='تعذر الحفظ: $e');}
    finally{if(mounted)setState(()=>_saving=false);}
  }

  Future<void> _delete() async {
    if (_isHierarchy || (_isUser && _selectedNodeKind != null)) { await _deleteHierarchyNode(); return; }
    if(!_editMode){setState(()=>_error='اضغط «تعديل» أولًا قبل حذف البيانات.');return;}
    if(_isPermissions){
      if(_selectedUserId==null){setState(()=>_error='اختر مستخدمًا أولًا.');return;}
      final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('مسح صلاحيات المستخدم'),content:const Text('سيتم حذف مصفوفة صلاحيات المستخدم المحدد فقط، ولن يتم حذف حسابه. هل تريد المتابعة؟'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('No / لا')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Yes / نعم، امسح الصلاحيات'))]));
      if(ok!=true)return;
      try{await _db!.from('erp_user_permission_matrix').delete().eq('company_id',_company).eq('user_id',_selectedUserId!);await _loadUserRules();if(mounted)setState(()=>_message='تم مسح صلاحيات المستخدم المحدد.');}catch(e){if(mounted)setState(()=>_error='تعذر مسح الصلاحيات: $e');}
      return;
    }
    if(_selectedId==null){setState(()=>_error='حدد سجلًا من الجدول أولًا.');return;}
    if (_isType && _rows.any((row) => _s(row['id']) == _selectedId && row['_local_default'] == true)) {
      setState(() => _error = 'لا يمكن حذف صف افتراضي للمعاينة؛ لم يُحفظ هذا الصف في قاعدة البيانات.');
      return;
    }
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('تأكيد الحذف'),content:const Text('هل تريد حذف السجل المحدد؟'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('لا')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Yes / نعم، احذف'))]));
    if(ok!=true)return;
    try{await _db!.from(_table).delete().eq('company_id',_company).eq('id',_selectedId!);setState(()=>_selectedId=null);await _load();if(mounted)setState(()=>_message='تم حذف السجل المحدد.');}
    catch(e){if(mounted)setState(()=>_error='تعذر حذف السجل: $e');}
  }

  Future<void> _chooseImage(Map<String,dynamic> row) async {
    final source=await showModalBottomSheet<String>(context:context,builder:(c)=>SafeArea(child:Wrap(children:[
      ListTile(leading:const Icon(Icons.photo_library_outlined),title:const Text('استيراد صورة'),onTap:()=>Navigator.pop(c,'gallery')),
      ListTile(leading:const Icon(Icons.photo_camera_outlined),title:const Text('التقاط صورة'),onTap:()=>Navigator.pop(c,'camera')),
      if(row['image_data']!=null)ListTile(leading:const Icon(Icons.delete_outline),title:const Text('إزالة الصورة'),onTap:()=>Navigator.pop(c,'remove')),
    ])));
    if(source==null)return;
    if(source=='remove'){setState(()=>row['image_data']=null);return;}
    try{
      Uint8List? bytes;
      if(source=='camera'){final file=await _picker.pickImage(source:ImageSource.camera,imageQuality:75,maxWidth:900);if(file!=null)bytes=await file.readAsBytes();}
      else {final result=await FilePicker.platform.pickFiles(type:FileType.image,withData:true);if(result!=null&&result.files.isNotEmpty)bytes=result.files.single.bytes;}
      if(bytes!=null&&mounted)setState(()=>row['image_data']=base64Encode(bytes!));
    }catch(e){if(mounted)setState(()=>_error='تعذر تحميل الصورة: $e');}
  }

  Future<void> _openMenuPicker({required String parentId,required bool template}) async {
    final selected=<String>{};
    await showDialog<void>(context:context,builder:(dialogContext)=>StatefulBuilder(builder:(context,refresh)=>AlertDialog(
      title:const Text('جلب قوائم النظام'),
      content:SizedBox(width:680,height:520,child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        for(final menu in _userAdminTree.entries)
          ExpansionTile(title:Text(menu.key,style:const TextStyle(fontWeight:FontWeight.w900,color:_userAdminPurple)),children:[
            for(final sub in menu.value.entries)
              ExpansionTile(tilePadding:const EdgeInsetsDirectional.only(start:18,end:8),title:Text(sub.key,style:const TextStyle(fontWeight:FontWeight.w700)),children:[
                for(final page in sub.value)
                  CheckboxListTile(dense:true,contentPadding:const EdgeInsetsDirectional.only(start:28,end:8),title:Text(page),value:selected.contains('${menu.key}|${sub.key}|${page}'),onChanged:(v)=>refresh(()=>v==true?selected.add('${menu.key}|${sub.key}|${page}'):selected.remove('${menu.key}|${sub.key}|${page}')),
                  ),
              ]),
          ]),
      ]))),
      actions:[TextButton(onPressed:()=>Navigator.pop(dialogContext),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(dialogContext),child:const Text('إضافة القوائم المحددة'))],
    )));
    if(selected.isEmpty||!mounted)return;
    if(template && _selectedId!=parentId){setState(()=>_selectedId=parentId);await _loadRules();}
    if(!template && _selectedUserId!=parentId){setState(()=>_selectedUserId=parentId);await _loadUserRules();}
    final relevantRules=template?_rules:_rules.where((r)=>_s(r['user_id'])==parentId).toList();
    final existing=relevantRules.map((r)=>'${r['menu_name']}|${r['submenu_name']}|${r['page_name']}').toSet();
    setState((){
      for(final key in selected){
        if(existing.contains(key))continue;
        final parts=key.split('|');
        _rules.add({'menu_name':parts[0],'submenu_name':parts[1],'page_name':parts[2],if(!template)'user_id':parentId,for(final field in _userAdminActionFields.values)field:false,if(template)'can_access':true});
      }
    });
    setState(()=>_message='تم جلب القوائم المحددة. اضغط حفظ لتثبيتها.');
  }

  Future<void> _importExcel() async {
    try{
      final file=await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:['xlsx','xls'],withData:true);
      if(file==null||file.files.isEmpty||file.files.single.bytes==null)return;
      final book=excel.Excel.decodeBytes(file.files.single.bytes!);
      final sheets=book.tables.values.where((s)=>s.maxRows>0);
      if(sheets.isEmpty)throw StateError('الملف لا يحتوي على بيانات.');
      final rows=sheets.first.rows;
      if(_isPermissions)throw StateError('استيراد Excel متاح لسجلات الأنواع والمستخدمين والقوالب، وليس لمصفوفة الصلاحيات.');
      for(final row in rows.skip(1)){
        if(row.length<2)continue;
        final ar=row[0]?.value?.toString().trim()??'';
        final en=row[1]?.value?.toString().trim()??'';
        if(ar.isEmpty)continue;
        final payload=<String,dynamic>{'company_id':_company,'name_ar':ar,'name_en':en,'is_active':true};
        if(_isType)payload['show_at_login']=false;
        if(_isUser&&_types.isNotEmpty)payload['user_type_id']=_types.first['id'];
        if(_isType||_isUser||_isTemplate)await _db!.from(_table).insert(payload);
      }
      await _load();if(mounted)setState(()=>_message='تم استيراد البيانات من Excel.');
    }catch(e){if(mounted)setState(()=>_error='تعذر الاستيراد: $e');}
  }

  Future<void> _printPdf() async {
    try{
      final doc=pw.Document();
      doc.addPage(pw.MultiPage(header: ErpPrintSupport.header, footer: ErpPrintSupport.footer, textDirection: pw.TextDirection.rtl, pageFormat:PdfPageFormat.a4.landscape,build:(context)=>[
        ErpPrintSupport.text('سلسلة — ${_typeNames[_view]}',style:pw.TextStyle(fontSize:18,fontWeight:pw.FontWeight.bold)),
        pw.SizedBox(height:12),
        pw.Table(border:pw.TableBorder.all(color:PdfColors.grey400,width:.5),children:[
          pw.TableRow(children:['م','الكود','الاسم العربي','الاسم الإنجليزي','الحالة'].map((x)=>pw.Padding(padding:const pw.EdgeInsets.all(6),child:ErpPrintSupport.text(x))).toList()),
          for(var i=0;i<_rows.length;i++)pw.TableRow(children:[
            '${i+1}',_s(_rows[i][_isType?'type_code':_isUser?'user_code':'template_code']),_s(_rows[i]['name_ar']),_s(_rows[i]['name_en']),_rows[i]['is_active']==true?'نشط':'غير نشط'
          ].map((x)=>pw.Padding(padding:const pw.EdgeInsets.all(5),child:ErpPrintSupport.text(x,style:const pw.TextStyle(fontSize:9)))).toList()),
        ]),
      ]));
      await Printing.layoutPdf(onLayout:(_)=>doc.save());
    }catch(e){if(mounted)setState(()=>_error='تعذرت الطباعة: $e');}
  }

  Future<void> _preview() async {
    await showDialog<void>(context:context,builder:(c)=>AlertDialog(title:Text('معاينة — ${_typeNames[_view]}'),content:SizedBox(width:700,child:Text('عدد السجلات: ${_rows.length}\n\n'+_rows.take(12).map((r)=>'${_s(r['name_ar'])} — ${_s(r['name_en'])}').join('\n'))),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('إغلاق'))]));
  }

Widget _toolbar() => Container(
  color: _userAdminCanvas,
  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
  child: SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      _taskButton('تحديث', Icons.refresh_rounded, _loading ? null : _load),
      _taskButton('إضافة', Icons.add_circle_outline_rounded, _saving ? null : _add),
      _taskButton('حفظ', Icons.save_outlined, _saving ? null : _save),
      _taskButton('تعديل', Icons.edit_outlined, _saving || _editMode ? null : () => setState(() => _editMode = true)),
      _taskButton('حذف', Icons.delete_outline_rounded, _saving ? null : _delete),
      _taskButton('معاينة', Icons.preview_outlined, _preview),
      _taskButton('طباعة', Icons.print_outlined, _printPdf),
      _taskButton('استيراد Excel', Icons.file_upload_outlined, _importExcel),
      _taskButton('طباعة PDF', Icons.picture_as_pdf_outlined, _printPdf),
    ]),
  ),
);

Widget _taskButton(String label, IconData icon, VoidCallback? action) =>
    ErpQuickTaskButton(label: label, icon: icon, onPressed: action, compact: true);

  Widget _imageCell(Map<String,dynamic> row){
    final raw=_s(row['image_data']);
    return Row(mainAxisSize:MainAxisSize.min,children:[
      if(raw.isNotEmpty)ClipRRect(borderRadius:BorderRadius.circular(5),child:Image.memory(base64Decode(raw),width:30,height:30,fit:BoxFit.cover))
      else const Icon(Icons.image_outlined,size:22,color:Colors.black38),
      IconButton(tooltip:'استيراد صورة أو تصوير',visualDensity:VisualDensity.compact,onPressed:_editMode?()=>_chooseImage(row):null,icon:const Icon(Icons.add_a_photo_outlined,size:18,color:_userAdminPurple)),
    ]);
  }
  Widget _textCell(Map<String,dynamic> row,String field,{double width=145})=>SizedBox(width:width,child:TextFormField(
      textAlignVertical: TextAlignVertical.center,
    key:ValueKey('${row['id']}-$field-${row[field]}-$_editMode'),initialValue:_s(row[field]),enabled:_editMode,
    decoration:const InputDecoration(isDense:true,contentPadding:EdgeInsets.symmetric(horizontal:7,vertical:8),border:OutlineInputBorder()),
    onChanged:(v)=>row[field]=v,
  ));

  Future<void> _openBranchWarehousePicker(String userId) async {
    if (_branches.isEmpty || _warehouses.isEmpty) {
      if (mounted) setState(() => _error = 'لا توجد فروع أو مخازن نشطة متاحة. أضف الفروع والمخازن أولًا ثم أعد المحاولة.');
      return;
    }
    try {
      final existing = await _db!.from('erp_user_branch_warehouse_access').select().eq('company_id', _company).eq('user_id', userId);
      final current = (existing as List).map((x) => Map<String, dynamic>.from(x)).toList();
      final selected = <String>{for (final x in current.where((x) => x['is_allowed'] == true)) '${x['branch_id']}|${x['warehouse_id']}'};
      String? primary = current.where((x) => x['is_default'] == true).map((x) => '${x['branch_id']}|${x['warehouse_id']}').firstOrNull;
      final allKeys = <String>{for (final branch in _branches) for (final warehouse in _warehouses.where((w) => _s(w['branch_id']) == _s(branch['id']))) '${branch['id']}|${warehouse['id']}'};
      final picked = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(builder: (context, setDialogState) {
          final allSelected = allKeys.isNotEmpty && selected.containsAll(allKeys);
          final rows = <DataRow>[];
          var index = 0;
          void addWarehouseRows(Map<String, dynamic> branch, Map<String, dynamic> warehouse, int depth) {
            final key = '${branch['id']}|${warehouse['id']}';
            final isSelected = selected.contains(key);
            final children = _warehouses.where((w) => _s(w['parent_warehouse_id']) == _s(warehouse['id'])).toList();
            rows.add(DataRow(
              color: WidgetStateProperty.all(depth == 0 ? const Color(0xFFF5EFFB) : Colors.white),
              cells: [
                DataCell(Text('${++index}')),
                DataCell(Padding(
                  padding: EdgeInsetsDirectional.only(start: depth * 22),
                  child: SizedBox(
                    width: 260,
                    child: Row(children: [
                      Icon(depth == 0 ? Icons.warehouse_outlined : Icons.subdirectory_arrow_left, size: 17, color: _userAdminPurple),
                      const SizedBox(width: 5),
                      Expanded(child: Text(_s(warehouse['warehouse_name']), overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: depth == 0 ? FontWeight.w800 : FontWeight.normal))),
                    ]),
                  ),
                )),
                DataCell(Checkbox(shape: const CircleBorder(), visualDensity: VisualDensity.compact, value: isSelected, onChanged: (v) => setDialogState(() {
                  if (v == true) {
                    selected.add(key);
                  } else {
                    selected.remove(key);
                    if (primary == key) primary = null;
                  }
                }))),
                DataCell(Checkbox(shape: const CircleBorder(), visualDensity: VisualDensity.compact, value: primary == key, onChanged: (v) => setDialogState(() {
                  if (v == true) { selected.add(key); primary = key; } else if (primary == key) { primary = null; }
                }))),
              ],
            ));
            for (final child in children) { addWarehouseRows(branch, child, depth + 1); }
          }
          for (final branch in _branches) {
            final branchWarehouses = _warehouses.where((w) => _s(w['branch_id']) == _s(branch['id']) && _s(w['parent_warehouse_id']).isEmpty).toList();
            final branchKeys = _warehouses.where((w) => _s(w['branch_id']) == _s(branch['id'])).map((w) => '${branch['id']}|${w['id']}').toSet();
            final branchChecked = branchKeys.isNotEmpty && selected.containsAll(branchKeys);
            rows.add(DataRow(
              color: WidgetStateProperty.all(const Color(0xFFEDE1F8)),
              cells: [
                DataCell(Text('${++index}')),
                DataCell(Text(_s(branch['branch_name']), style: const TextStyle(fontWeight: FontWeight.w900, color: _userAdminPurple))),
                DataCell(Checkbox(shape: const CircleBorder(), visualDensity: VisualDensity.compact, value: branchChecked, onChanged: (v) => setDialogState(() {
                  if (v == true) {
                    selected.addAll(branchKeys);
                  } else {
                    selected.removeAll(branchKeys);
                    if (primary != null && branchKeys.contains(primary)) primary = null;
                  }
                }))),
                const DataCell(Text('—')),
              ],
            ));
            for (final warehouse in branchWarehouses) { addWarehouseRows(branch, warehouse, 0); }
          }
          return AlertDialog(
            title: const Text('F1 — الفروع والمخازن'),
            content: SizedBox(
              width: 760,
              height: 520,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('حدد الفروع أو المخازن المسموح بها، ثم اختر مخزنًا افتراضيًا واحدًا. تظهر المخازن الفرعية أسفل مخازنها الرئيسية.', style: TextStyle(fontSize: 12)),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.trailing,
                  title: const Text('اختيار الكل'),
                  value: allSelected,
                  onChanged: (v) => setDialogState(() {
                    if (v == true) { selected.addAll(allKeys); } else { selected.clear(); primary = null; }
                  }),
                ),
                const Divider(height: 1),
                Expanded(child: SingleChildScrollView(child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    headingRowHeight: 36,
                    dataRowMinHeight: 36,
                    dataRowMaxHeight: 36,
                    horizontalMargin: 2,
                    columnSpacing: 2,
                    headingRowColor: WidgetStateProperty.all(const Color(0xFFF0E8F8)),
                    columns: const [
                      DataColumn(label: Text('م')),
                      DataColumn(label: Text('اسم الفرع / المخزن')),
                      DataColumn(label: Text('اختيار')),
                      DataColumn(label: Text('المخزن الافتراضي')),
                    ],
                    rows: rows,
                  ),
                ))),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
              FilledButton(onPressed: () {
                if (primary != null && !selected.contains(primary)) {
                  ErpCenterToast.show(context, 'المخزن الافتراضي يجب أن يكون ضمن المخازن المختارة.');
                  return;
                }
                Navigator.pop(dialogContext, {'allowed': selected.toList(), 'default': primary});
              }, child: const Text('حفظ الاختيارات')),
            ],
          );
        }),
      );
      if (picked == null) return;
      final keys = (picked['allowed'] as List).cast<String>();
      final defaultKey = picked['default'] as String?;
      if (keys.isEmpty) {
        if (mounted) setState(() => _error = 'يجب اختيار مخزن واحد على الأقل قبل حفظ نطاق المستخدم.');
        return;
      }
      final assignments = keys.map((key) {
        final parts = key.split('|');
        return <String, dynamic>{
          'branch_id': parts[0],
          'warehouse_id': parts[1],
          'is_default': key == defaultKey,
        };
      }).toList(growable: false);
      await _db!.rpc('erp_replace_user_branch_warehouse_access', params: {
        'p_company_id': _company,
        'p_user_id': userId,
        'p_assignments': assignments,
      });
      if (mounted) setState(() => _message = 'تم حفظ صلاحيات الفروع والمخازن والمخزن الافتراضي دفعة واحدة.');
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر حفظ صلاحيات الفروع والمخازن: $e');
    }
  }


  Future<void> _openProjectAccessPicker(String userId) async {
    try {
      final result = await _db!.rpc('erp_get_user_project_access', params: {
        'p_company_id': _company,
        'p_user_id': userId,
      });
      final projects = (result as List)
          .map((x) => Map<String, dynamic>.from(x))
          .toList(growable: false);
      if (projects.isEmpty) {
        if (mounted) setState(() => _error = 'لا توجد مشروعات مسجلة لهذه الشركة حتى الآن.');
        return;
      }
      final selected = <String>{
        for (final project in projects)
          if (project['is_allowed'] == true) _s(project['project_id']),
      };
      final picked = await showDialog<Set<String>>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, refresh) => AlertDialog(
            title: const Text('تخصيص مشروعات المستخدم'),
            content: SizedBox(
              width: 620,
              height: 480,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('حدد المشروعات التي يسمح لهذا المستخدم بالوصول إليها. إلغاء جميع الاختيارات يسحب نطاق المشروعات منه.'),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.builder(
                      itemCount: projects.length,
                      itemBuilder: (context, index) {
                        final project = projects[index];
                        final id = _s(project['project_id']);
                        return CheckboxListTile(
                          dense: true,
                          value: selected.contains(id),
                          title: Text('${_s(project['project_code'])} — ${_s(project['project_name'])}'),
                          subtitle: Text('الحالة: ${_s(project['project_status'])}'),
                          onChanged: (value) => refresh(() {
                            if (value == true) {
                              selected.add(id);
                            } else {
                              selected.remove(id);
                            }
                          }),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, Set<String>.from(selected)),
                child: const Text('حفظ التخصيصات'),
              ),
            ],
          ),
        ),
      );
      if (picked == null) return;
      final assignments = picked
          .map((id) => <String, dynamic>{'project_id': id, 'is_allowed': true})
          .toList(growable: false);
      await _db!.rpc('erp_replace_user_project_access', params: {
        'p_company_id': _company,
        'p_user_id': userId,
        'p_access': assignments,
      });
      if (mounted) {
        setState(() {
          _message = 'تم حفظ نطاق المشروعات للمستخدم دفعة واحدة.';
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر تحميل أو حفظ تخصيصات المشروعات: $e');
    }
  }

  String _employeeLabel(String employeeId) {
    if(employeeId.isEmpty)return 'غير مرتبط بموظف';
    final e=_employees.where((x)=>_s(x['id'])==employeeId).firstOrNull;
    if(e==null)return 'موظف غير موجود';
    return '${_s(e['employee_code'])} — ${_s(e['full_name'])}';
  }
  Future<Map<String,dynamic>?> _pickEmployee() async {
    if(_employees.isEmpty){if(mounted)setState(()=>_error='لا توجد سجلات موظفين نشطة. أضف الموظف أولًا من شاشة ملف الموظف.');return null;}
    final search=TextEditingController();
    final picked=await showDialog<Map<String,dynamic>>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,refresh){
      final q=search.text.trim().toLowerCase();
      final rows=_employees.where((e)=>'${_s(e['employee_code'])} ${_s(e['full_name'])} ${_s(e['full_name_en'])}'.toLowerCase().contains(q)).toList();
      return AlertDialog(title:const Text('اختيار موظف وربطه بالمستخدم'),content:SizedBox(width:620,height:420,child:Column(children:[
        TextField(
      textAlignVertical: TextAlignVertical.center,controller:search,decoration:const InputDecoration(prefixIcon:Icon(Icons.search),labelText:'بحث بالكود أو الاسم',isDense:true),onChanged:(_)=>refresh((){})),
        const SizedBox(height:8),Expanded(child:ListView.builder(itemCount:rows.length,itemBuilder:(_,i){final e=rows[i];return ListTile(title:Text(_s(e['full_name'])),subtitle:Text('${_s(e['employee_code'])} • ${_s(e['full_name_en'])}'),onTap:()=>Navigator.pop(ctx,e));})),
      ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('إلغاء'))]);
    }));
    search.dispose();return picked;
  }
  Future<Map<String,dynamic>?> _pickActiveUserType() async {
    final available=_types.where((t)=>t['is_active']==true).toList();
    if(available.isEmpty){if(mounted)setState(()=>_error='لا توجد أنواع مستخدمين نشطة. فعّل نوعًا أولًا.');return null;}
    return showDialog<Map<String,dynamic>>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('اختيار نوع المستخدم'),
      content:SizedBox(width:360,child:ListView(shrinkWrap:true,children:[
        for(final type in available)ListTile(leading:const Icon(Icons.badge_outlined),title:Text(_s(type['name_ar'])),subtitle:Text(_s(type['type_code_display'])),onTap:()=>Navigator.pop(ctx,type)),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('إلغاء'))],
    ));
  }
  Future<void> _openEmployeePicker(Map<String,dynamic> row) async {
    final picked=await _pickEmployee();if(picked==null||!mounted)return;
    setState(() { row['employee_id']=picked['id']; row['name_ar']=picked['full_name']; row['name_en']=_s(picked['full_name_en']).isNotEmpty?picked['full_name_en']:picked['full_name']; _message='تم ربط المستخدم بموظف ${_s(picked['employee_code'])}. احفظ التعديلات لتثبيت الربط.'; _error=null; });
  }
  Future<void> _openUserActivities(Map<String, dynamic> row) async {
    if (!_editMode) return;
    final options = _activityOptions;
    if (options.isEmpty) {
      setState(() => _error = 'لا توجد أنشطة نشطة ومسموح بظهورها في التطبيق لتخصيصها.');
      return;
    }
    final selectedCodes = <String>{
      if (row['allowed_activity_codes'] is List)
        ...(row['allowed_activity_codes'] as List).map((value) => value.toString()),
    };
    final optionCodes = options.map((item) => _s(item['code'])).toSet();
    selectedCodes.removeWhere((code) => !optionCodes.contains(code));
    var primaryCode = _s(row['primary_activity_code']);
    if (selectedCodes.isEmpty) {
      if (primaryCode.isEmpty || !options.any((item) => _s(item['code']) == primaryCode)) {
        primaryCode = _s(options.first['code']);
      }
      selectedCodes.add(primaryCode);
    }
    if (!selectedCodes.contains(primaryCode)) primaryCode = selectedCodes.first;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text('أنشطة المستخدم: ${_s(row['name_ar'])}'),
          content: SizedBox(
            width: 430,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Align(alignment: Alignment.centerRight, child: Text('حدد الأنشطة المسموح بها، واختر النشاط الأساسي الذي يبدأ به المستخدم.')),
              const SizedBox(height: 8),
              Flexible(child: SingleChildScrollView(child: Column(children: options.map((item) {
                final code = _s(item['code']);
                final checked = selectedCodes.contains(code);
                return Row(children: [
                  Expanded(child: CheckboxListTile(
                    dense: true, contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(_s(item['name'])), value: checked,
                    onChanged: (value) => setDialogState(() {
                      if (value == true) {
                        selectedCodes.add(code);
                        if (primaryCode.isEmpty) primaryCode = code;
                      } else if (selectedCodes.length > 1) {
                        selectedCodes.remove(code);
                        if (primaryCode == code) primaryCode = selectedCodes.first;
                      }
                    }),
                  )),
                  Tooltip(message: 'النشاط الأساسي عند الدخول', child: Radio<String>(
                    value: code, groupValue: primaryCode, activeColor: _userAdminPurple,
                    onChanged: checked ? (value) => setDialogState(() => primaryCode = value ?? primaryCode) : null,
                  )),
                ]);
              }).toList()))),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
            FilledButton(
              onPressed: selectedCodes.isEmpty || !selectedCodes.contains(primaryCode) ? null : () => Navigator.pop(dialogContext, {
                'allowed_activity_codes': options.map((item) => _s(item['code'])).where(selectedCodes.contains).toList(),
                'primary_activity_code': primaryCode,
              }),
              child: const Text('حفظ الاختيارات'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      row['allowed_activity_codes'] = result['allowed_activity_codes'];
      row['primary_activity_code'] = result['primary_activity_code'];
      _error = null;
      _message = 'تم تحديث أنشطة المستخدم. اضغط حفظ لتثبيت التغييرات.';
    });
  }

  Widget _masterGrid(){
    final codeField=_isType?'type_code_display':_isUser?'user_code':'template_code_display';
    return SingleChildScrollView(scrollDirection:Axis.horizontal,child:DataTable(
      headingRowHeight: 36,dataRowMinHeight: 36,dataRowMaxHeight: 36,horizontalMargin: 2,columnSpacing: 2,headingRowColor:WidgetStateProperty.all(const Color(0xFFF0E8F8)),
      columns:[
        const DataColumn(label:Text('م')),DataColumn(label:Text(_isType?'كود النوع':_isUser?'كود المستخدم':'كود القالب')),
        if(!_isUser)const DataColumn(label:Text('اسم عربي')),if(!_isUser)const DataColumn(label:Text('اسم إنجليزي')),
        if(_isUser)const DataColumn(label:Text('اسم عربي')),if(_isUser)const DataColumn(label:Text('اسم إنجليزي')),if(_isUser)const DataColumn(label:Text('كود الموظف (F1)')),if(_isUser)const DataColumn(label:Text('تصنيف المستخدم')),
        if(_isUser)const DataColumn(label:Text('كلمة المرور')),if(_isUser)const DataColumn(label:Text('تأكيد كلمة المرور')),if(_isUser)const DataColumn(label:Text('نوع المستخدم')),if(_isUser)const DataColumn(label:Text('الأنشطة المسموح بها')),
        if(_isType)const DataColumn(label:Text('يظهر في التطبيق')),if(!_isUser&&!_isType)const DataColumn(label:Text('الصورة')),
        const DataColumn(label:Text('نشط')),if(_isType)const DataColumn(label:Text('وصف مختصر (10 كلمات)')),
        if(_isUser)const DataColumn(label:Text('له خزينة فرعية')),if(_isUser)const DataColumn(label:Text('الفروع والمخازن')),if(_isUser)const DataColumn(label:Text('المشروعات')),if(_isTemplate)const DataColumn(label:Text('قوائم وصلاحيات')),
      ],
      rows:List.generate(_rows.length,(i){final row=_rows[i];final id=_s(row['id']);return DataRow(selected:id==_selectedId,onSelectChanged:(v)async{
        setState(() { _selectedId=v==true?id:null; if(_isUser){_selectedNodeKind=v==true?'user':null;_selectedUserId=v==true?id:null;} });
        if(v==true&&_isTemplate)await _loadRules();
      },cells:[
        DataCell(Text('${i+1}')),DataCell(Text(_s(row[codeField]).isNotEmpty?_s(row[codeField]):(_isType?'Typ${_s(row['type_code']).padLeft(2,'0')}':_isTemplate?'PT${_s(row['template_code']).padLeft(4,'0')}':_s(row[codeField])))),
        if(!_isUser)DataCell(_textCell(row,'name_ar')),if(!_isUser)DataCell(_textCell(row,'name_en')),if(_isUser)DataCell(_textCell(row,'name_ar',width:165)),if(_isUser)DataCell(_textCell(row,'name_en',width:150)),
        if(_isUser)DataCell(SizedBox(width:175,child:Row(children:[Expanded(child:Text(_employeeLabel(_s(row['employee_id'])),maxLines:2,overflow:TextOverflow.ellipsis)),IconButton(tooltip:'بحث عن موظف (F1)',visualDensity:VisualDensity.compact,onPressed:_editMode?()=>_openEmployeePicker(row):null,icon:const Icon(Icons.search,size:18))]))),
        if(_isUser)DataCell(SizedBox(width:190,child:DropdownButtonFormField<String>(itemHeight: 48, key:ValueKey('${id}-classification-${row['classification_id']}-${row['user_type_id']}-${_editMode}'),value:_classifications.any((x)=>_s(x['id'])==_s(row['classification_id'])&&_s(x['user_type_id'])==_s(row['user_type_id'])&&x['is_active']==true)?_s(row['classification_id']):null,isExpanded:true,decoration:const InputDecoration(isDense:true,labelText:'تصنيف (اختياري)',contentPadding:EdgeInsets.symmetric(horizontal:6,vertical:5),border:OutlineInputBorder()),items:_classifications.where((x)=>_s(x['user_type_id'])==_s(row['user_type_id'])&&x['is_active']==true).map((x)=>DropdownMenuItem(value:_s(x['id']),child:Text(_s(x['name_ar']),overflow:TextOverflow.ellipsis))).toList(),onChanged:_editMode?(v)=>setState(()=>row['classification_id']=v):null))),
        if(_isUser)DataCell(SizedBox(width:175,child:Row(children:[Expanded(child:TextFormField(
      textAlignVertical: TextAlignVertical.center,initialValue:_s(row['_password_draft']),obscureText:row['_password_visible']!=true,enabled:_editMode,decoration:const InputDecoration(hintText:'كلمة مرور',isDense:true,contentPadding:EdgeInsets.symmetric(horizontal:6,vertical:7),border:OutlineInputBorder()),onChanged:(v)=>row['_password_draft']=v)),IconButton(tooltip:'إظهار/إخفاء كلمة المرور',visualDensity:VisualDensity.compact,onPressed:_editMode?()=>setState(()=>row['_password_visible']=row['_password_visible']!=true):null,icon:Icon(row['_password_visible']==true?Icons.visibility_off:Icons.visibility,size:18))]))),
        if(_isUser)DataCell(SizedBox(width:155,child:TextFormField(
      textAlignVertical: TextAlignVertical.center,initialValue:_s(row['_password_confirmation_draft']),obscureText:row['_password_visible']!=true,enabled:_editMode,decoration:const InputDecoration(hintText:'تأكيد كلمة المرور',isDense:true,contentPadding:EdgeInsets.symmetric(horizontal:6,vertical:7),border:OutlineInputBorder()),onChanged:(v)=>row['_password_confirmation_draft']=v))),
        if(_isUser)DataCell(SizedBox(width:120,child:DropdownButtonFormField<String>(itemHeight: 48, key:ValueKey('${id}-type-${row['user_type_id']}-${_editMode}'),value:_types.any((t)=>_s(t['id'])==_s(row['user_type_id'])&&t['is_active']==true)?_s(row['user_type_id']):null,isExpanded:true,decoration:const InputDecoration(isDense:true,contentPadding:EdgeInsets.symmetric(horizontal:6,vertical:5),border:OutlineInputBorder()),items:_types.where((t)=>t['is_active']==true).map((t)=>DropdownMenuItem(value:_s(t['id']),child:Text(_s(t['name_ar']),overflow:TextOverflow.ellipsis))).toList(),onChanged:_editMode?(v){setState(() { row['user_type_id']=v; row['classification_id']=null; });}:null))),
        if(_isUser)DataCell(SizedBox(width:135,child:OutlinedButton.icon(
          onPressed:_editMode?()=>_openUserActivities(row):null,
          icon:const Icon(Icons.tune_rounded,size:16),
          label:Text('${(row['allowed_activity_codes'] is List ? (row['allowed_activity_codes'] as List).length : 0)} نشاط'),
        ))),
        if(_isType)DataCell(Checkbox(shape:const CircleBorder(),value:row['show_at_login']==true,onChanged:_editMode?(v)=>setState(()=>row['show_at_login']=v==true):null,visualDensity:VisualDensity.compact,activeColor:_userAdminPurple)),
        if(!_isUser&&!_isType)DataCell(_imageCell(row)),DataCell(Checkbox(shape:const CircleBorder(),value:row['is_active']==true,onChanged:_editMode?(v)=>setState(()=>row['is_active']=v==true):null,visualDensity:VisualDensity.compact,activeColor:_userAdminPurple)),
        if(_isType)DataCell(_textCell(row,'description',width:220)),if(_isUser)DataCell(Checkbox(shape:const CircleBorder(),value:row['has_sub_warehouse']==true,onChanged:_editMode?(v)=>setState(()=>row['has_sub_warehouse']=v==true):null,visualDensity:VisualDensity.compact,activeColor:_userAdminPurple)),
        if(_isUser)DataCell(OutlinedButton.icon(onPressed:_editMode?()=>_openBranchWarehousePicker(id):null,icon:const Icon(Icons.add_location_alt_outlined,size:16),label:const Text('+ فروع'))),
        if(_isUser)DataCell(OutlinedButton.icon(onPressed:()=>_openProjectAccessPicker(id),icon:const Icon(Icons.assignment_outlined,size:16),label:const Text('تخصيص'))),
        if(_isTemplate)DataCell(OutlinedButton.icon(onPressed:()async{setState(()=>_selectedId=id);await _loadRules();await _openMenuPicker(parentId:id,template:true);},icon:const Icon(Icons.drive_file_move_outlined,size:16),label:const Text('جلب قوائم'))),
      ]);}),
    ));
  }
  List<String> get _permissionTargetIds {
    final all=_users.map((u)=>_s(u['id'])).where((id)=>id.isNotEmpty).toList();
    return _permissionAllUsers?all:all.where(_permissionSelectedUserIds.contains).toList();
  }
  Map<String,dynamic>? _permissionRule(String uid,String menu,String sub,String page)=>
    _rules.where((r)=>_s(r['user_id'])==uid&&_s(r['menu_name'])==menu&&_s(r['submenu_name'])==sub&&_s(r['page_name'])==page).firstOrNull;
  bool _permissionChecked(String menu,String sub,String page,String field){
    final targets=_permissionTargetIds;if(targets.isEmpty)return false;
    bool check(String uid){
      final exact=_permissionRule(uid,menu,sub,page);
      if(exact!=null)return exact[field]==true;
      if(page!='*'||field!='can_access')return false;
      final List<List<String>> pairs=sub=='*'
        ? [for(final s in (_userAdminTree[menu]??const <String,List<String>>{}).entries)for(final pg in s.value)<String>[s.key,pg]]
        : [for(final pg in (_userAdminTree[menu]?[sub]??const <String>[]))<String>[sub,pg]];
      return pairs.any((pair)=>_permissionRule(uid,menu,pair[0],pair[1])?['can_access']==true);
    }
    return targets.every(check);
  }
  void _setPermissionTreeValue(String menu,String sub,String page,String field,bool value){
    final targets=_permissionTargetIds;
    if(targets.isEmpty){setState(()=>_error='حدد مستخدمًا واحدًا على الأقل، أو اختر كل المستخدمين.');return;}
    final keys=<List<String>>[];
    final cascade=field!='can_access'||!value;
    if(page!='*')keys.add([menu,sub,page]);
    else if(sub!='*'){keys.add([menu,sub,'*']);if(cascade)for(final pg in (_userAdminTree[menu]?[sub]??const <String>[]))keys.add([menu,sub,pg]);}
    else {keys.add([menu,'*','*']);if(cascade)for(final s in (_userAdminTree[menu]??const <String,List<String>>{}).entries){keys.add([menu,s.key,'*']);for(final pg in s.value)keys.add([menu,s.key,pg]);}}
    setState((){
      for(final uid in targets)for(final key in keys){
        var rule=_permissionRule(uid,key[0],key[1],key[2]);
        if(rule==null){rule=<String,dynamic>{'company_id':_company,'user_id':uid,'menu_name':key[0],'submenu_name':key[1],'page_name':key[2],for(final f in _permissionActionFields.values)f:false};_rules.add(rule);}
        rule[field]=value;
        if(field=='can_access'&&!value){for(final f in _permissionActionFields.values.where((f)=>f!='can_access'))rule[f]=false;rule['show_in_quick_tasks']=false;}
        else if(value){
          rule['can_access']=true;
          // Any enabled child permission must also enable its parent screen groups.
          final parentKeys=<List<String>>[
            [menu,'*','*'],
            if(sub!='*') [menu,sub,'*'],
          ];
          for(final parentKey in parentKeys){
            var parent=_permissionRule(uid,parentKey[0],parentKey[1],parentKey[2]);
            if(parent==null){parent=<String,dynamic>{'company_id':_company,'user_id':uid,'menu_name':parentKey[0],'submenu_name':parentKey[1],'page_name':parentKey[2],for(final f in _permissionActionFields.values)f:false};_rules.add(parent);}
            parent['can_access']=true;
          }
        }
      }
      _error=null;_message='تم تحديث الصلاحيات كمسودة. اضغط حفظ لتثبيت التغييرات.';
    });
  }
  Widget _permissionRuleCells(String menu,String sub,String page)=>Row(mainAxisSize:MainAxisSize.min,children:[
    for(final entry in _permissionActionFields.entries)SizedBox(width:48,child:Center(child:Checkbox(shape:const CircleBorder(),value:_permissionChecked(menu,sub,page,entry.value),onChanged:_editMode?(v)=>_setPermissionTreeValue(menu,sub,page,entry.value,v==true):null,visualDensity:VisualDensity.compact,activeColor:_userAdminPurple))),
  ]);
  Widget _permissionTreeRow(String label,String menu,String sub,String page,{bool strong=false})=>Container(color:strong?const Color(0xFFF0E8F8):Colors.white,padding:const EdgeInsetsDirectional.only(start:8,end:4,top:3,bottom:3),child:Row(children:[
    Expanded(flex:3,child:Row(children:[
      Expanded(child:Text(label,style:TextStyle(fontWeight:strong?FontWeight.w900:FontWeight.w600,fontSize:12,color:strong?_userAdminPurple:Colors.black87))),
      if(page!='*') IconButton(
        tooltip: !_permissionChecked(menu,sub,page,'can_access') ? 'يجب منح صلاحية الشاشة أولاً' : _permissionChecked(menu,sub,page,'show_in_quick_tasks') ? 'إزالة الشاشة من الوصول السريع' : 'إضافة الشاشة إلى الوصول السريع',
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints(minWidth:28,minHeight:28),
        padding: EdgeInsets.zero,
        onPressed: !_editMode || !_permissionChecked(menu,sub,page,'can_access') ? null : ()=>_setPermissionTreeValue(menu,sub,page,'show_in_quick_tasks',!_permissionChecked(menu,sub,page,'show_in_quick_tasks')),
        icon: Icon(_permissionChecked(menu,sub,page,'show_in_quick_tasks') ? Icons.favorite_rounded : Icons.favorite_border_rounded,size:17,
          color: !_permissionChecked(menu,sub,page,'can_access') ? Colors.black26 : _permissionChecked(menu,sub,page,'show_in_quick_tasks') ? Colors.red : _userAdminPurple),
      ),
    ])),
    Expanded(flex:7,child:SingleChildScrollView(scrollDirection:Axis.horizontal,child:_permissionRuleCells(menu,sub,page))),
  ]));
  Future<void> _fetchPermissionUsers() async {
    if(_db==null||_company.isEmpty)return;
    try{
      final result=await _db!.from('erp_users').select('id,user_code,name_ar,name_en,user_type_id,is_active').eq('company_id',_company).order('user_code');
      if(!mounted)return;
      setState((){_users=(result as List).map((r)=>Map<String,dynamic>.from(r)).toList();_permissionAllUsers=false;_message='تم جلب ${_users.length} مستخدم. حدد المستخدمين المطلوب تطبيق الصلاحيات عليهم.';_error=null;});
    }catch(e){if(mounted)setState(()=>_error='تعذر جلب المستخدمين: $e');}
  }
  void _changePermissionMode(String mode){
    setState((){
      _permissionMode=mode;
      if(mode=='manual')_rules.removeWhere((r)=>_permissionTargetIds.contains(_s(r['user_id'])));
      _editMode=true;_error=null;
      _message=mode=='manual'?'تم بدء تحديد يدوي بصلاحيات غير محددة للمستخدمين المستهدفين.':null;
    });
  }
  Future<void> _openTemplatePicker() async {
    final picked=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('جلب قالب صلاحيات (F1)'),
      content:SizedBox(width:460,height:360,child:ListView(children:[for(final t in _templates.where((t)=>t['is_active']==true))ListTile(title:Text(_s(t['name_ar'])),subtitle:Text(_s(t['template_code_display'])),onTap:()=>Navigator.pop(ctx,_s(t['id'])))])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('إلغاء'))],
    ));
    if(picked==null||!mounted)return;
    setState(()=>_selectedTemplateId=picked);
    await _applyTemplate();
  }
  Widget _permissionUsersGrid(){
    final targets=_permissionTargetIds;
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Wrap(spacing:10,runSpacing:6,crossAxisAlignment:WrapCrossAlignment.center,children:[
        Row(mainAxisSize:MainAxisSize.min,children:[Checkbox(shape:const CircleBorder(),value:_permissionAllUsers,onChanged:_editMode?(v)=>setState(()=>_permissionAllUsers=v==true):null),const Text('كل المستخدمين')]),
        Row(mainAxisSize:MainAxisSize.min,children:[Checkbox(shape:const CircleBorder(),value:!_permissionAllUsers,onChanged:_editMode?(v)=>setState(()=>_permissionAllUsers=!(v==true)):null),const Text('مستخدمون محددون')]),
        OutlinedButton.icon(onPressed:_editMode?_fetchPermissionUsers:null,icon:const Icon(Icons.person_search),label:const Text('جلب مستخدمين')),
        Row(mainAxisSize:MainAxisSize.min,children:[Checkbox(shape:const CircleBorder(),value:_permissionMode=='template',onChanged:_editMode?(v)=>_changePermissionMode(v==true?'template':'manual'):null),const Text('تحديد قالب ثابت')]),
        Row(mainAxisSize:MainAxisSize.min,children:[Checkbox(shape:const CircleBorder(),value:_permissionMode=='manual',onChanged:_editMode?(v)=>_changePermissionMode(v==true?'manual':'template'):null),const Text('تحديد صلاحيات يدوي')]),
        if(_permissionMode=='template')OutlinedButton.icon(onPressed:_editMode?_openTemplatePicker:null,icon:const Icon(Icons.file_open_outlined),label:Text(_selectedTemplateId==null?'جلب قالب (F1)':'تغيير القالب (F1)')),
        if(_permissionMode=='template')OutlinedButton.icon(onPressed:_editMode&&_selectedTemplateId!=null?_applyTemplate:null,icon:const Icon(Icons.playlist_add_check),label:const Text('تطبيق القالب')),
      ]),
      if(!_permissionAllUsers)Container(constraints:const BoxConstraints(maxHeight:130),decoration:BoxDecoration(color:const Color(0xFFFAF8FC),border:Border.all(color:_userAdminPurple.withValues(alpha:.15)),borderRadius:BorderRadius.circular(8)),child:SingleChildScrollView(child:Wrap(spacing:8,runSpacing:2,children:[
        for(final user in _users)SizedBox(width:210,child:CheckboxListTile(dense:true,controlAffinity:ListTileControlAffinity.leading,value:_permissionSelectedUserIds.contains(_s(user['id'])),title:Text(_s(user['name_ar']),maxLines:1,overflow:TextOverflow.ellipsis),subtitle:Text(_s(user['user_code'])),contentPadding:const EdgeInsets.symmetric(horizontal:6),onChanged:_editMode?(v)=>setState(()=>v==true?_permissionSelectedUserIds.add(_s(user['id'])):_permissionSelectedUserIds.remove(_s(user['id']))):null)),
      ]))),
      Padding(padding:const EdgeInsets.symmetric(vertical:8),child:Text('المستخدمون المستهدفون: ${targets.length} • إلغاء «مسموح» من القائمة الرئيسية يلغي صلاحيات الشاشات التابعة.',style:TextStyle(color:Colors.grey.shade700,fontSize:12))),
      Container(color:const Color(0xFFEDE4F8),padding:const EdgeInsetsDirectional.only(start:8,end:4,top:6,bottom:6),child:Row(children:[
        const Expanded(flex:3,child:Text('القائمة / الشاشة',style:TextStyle(fontWeight:FontWeight.w900,color:_userAdminPurple))),
        Expanded(flex:7,child:SingleChildScrollView(scrollDirection:Axis.horizontal,child:Row(children:[for(final action in _permissionActions)SizedBox(width:48,child:Text(action,textAlign:TextAlign.center,style:const TextStyle(fontSize:10,fontWeight:FontWeight.w900)))]))),
      ])),
      Expanded(child:ListView(children:[
        for(final menu in _userAdminTree.entries)ExpansionTile(key:PageStorageKey<String>('perm-menu-${menu.key}'),tilePadding:const EdgeInsets.symmetric(horizontal:4),title:_permissionTreeRow(menu.key,menu.key,'*','*',strong:true),children:[
          for(final sub in menu.value.entries)ExpansionTile(key:PageStorageKey<String>('perm-sub-${menu.key}-${sub.key}'),tilePadding:const EdgeInsetsDirectional.only(start:16,end:4),title:_permissionTreeRow(sub.key,menu.key,sub.key,'*',strong:true),children:[for(final page in sub.value)_permissionTreeRow(page,menu.key,sub.key,page)]),
        ]),
      ])),
    ]);
  }

  Widget _ruleGrid(){
    if(_isPermissions)return _permissionUsersGrid();
    final parentId=_selectedId;
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Row(children:[
        Expanded(child:DropdownButtonFormField<String>(itemHeight: 48, 
          key:ValueKey('permission-parent-$parentId-template'),
          value:parentId,
          decoration:const InputDecoration(isDense:true,labelText:'القالب المحدد'),
          items:_rows.map((r)=>DropdownMenuItem(value:_s(r['id']),child:Text(_s(r['name_ar']),overflow:TextOverflow.ellipsis))).toList(),
          onChanged:(v)async{setState(()=>_selectedId=v);if(v!=null)await _loadRules();},
        )),
        const SizedBox(width:8),
        OutlinedButton.icon(onPressed:parentId==null?null:()=>_openMenuPicker(parentId:parentId,template:true),icon:const Icon(Icons.account_tree_outlined),label:const Text('جلب قوائم (F1)')),
      ]),
      const SizedBox(height:8),
      SingleChildScrollView(scrollDirection:Axis.horizontal,child:DataTable(
        headingRowHeight: 36,dataRowMinHeight: 36,dataRowMaxHeight: 36,horizontalMargin: 2,columnSpacing: 2,
        columns:[const DataColumn(label:Text('القائمة الرئيسية / الفرعية / الشاشة')),for(final action in _userAdminActions)DataColumn(label:SizedBox(width:48,child:Text(action,textAlign:TextAlign.center,style:const TextStyle(fontSize:10,fontWeight:FontWeight.w800))))],
        rows:_rules.map((rule)=>DataRow(cells:[
          DataCell(SizedBox(width:250,child:Row(children:[
            Expanded(child:Text('${rule['menu_name']} › ${rule['submenu_name']} › ${rule['page_name']}',maxLines:2,overflow:TextOverflow.ellipsis)),
            if(_s(rule['page_name'])!='*') IconButton(
              tooltip: rule['can_access']!=true ? 'يجب منح صلاحية الشاشة أولاً' : rule['show_in_quick_tasks']==true ? 'إزالة من الوصول السريع' : 'إضافة إلى الوصول السريع',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth:28,minHeight:28),
              padding: EdgeInsets.zero,
              onPressed: !_editMode || rule['can_access']!=true ? null : ()=>setState(()=>rule['show_in_quick_tasks']=rule['show_in_quick_tasks']!=true),
              icon: Icon(rule['show_in_quick_tasks']==true ? Icons.favorite_rounded : Icons.favorite_border_rounded,size:17,
                color: rule['can_access']!=true ? Colors.black26 : rule['show_in_quick_tasks']==true ? Colors.red : _userAdminPurple),
            ),
          ]))),
          for(final field in _userAdminActionFields.values)DataCell(Center(child:Checkbox(value:rule[field]==true,onChanged:_editMode?(v)=>setState((){final enabled=v==true;if(field=='show_in_quick_tasks'&&enabled&&rule['can_access']!=true)return;rule[field]=enabled;if(field=='can_access'&&!enabled){for(final f in _userAdminActionFields.values.where((f)=>f!='can_access'))rule[f]=false;}else if(enabled){rule['can_access']=true;}}):null,visualDensity:VisualDensity.compact,activeColor:_userAdminPurple))),
        ])).toList(),
      )),
    ]);
  }


  @override Widget build(BuildContext context){
    ErpKeyboardNavigation.registerActions(add: _add, save: _save);
    final title=_typeNames[_view]??'المستخدمين';
    return Focus(autofocus:true,onKeyEvent:(node,event){
      if(event is KeyDownEvent && event.logicalKey==LogicalKeyboardKey.f1){
        if(_isTemplate && _selectedId!=null){_openMenuPicker(parentId:_selectedId!,template:true);return KeyEventResult.handled;}
        if(_isPermissions){_openTemplatePicker();return KeyEventResult.handled;}
        if(_isUser && _selectedId!=null){final user=_users.where((u)=>_s(u['id'])==_selectedId).firstOrNull;if(user!=null)_openEmployeePicker(user);return KeyEventResult.handled;}
      }
      return KeyEventResult.ignored;
    },
    child:Directionality(textDirection:TextDirection.rtl,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Container(color:Colors.white,padding:const EdgeInsets.symmetric(horizontal:14,vertical:12),child:Row(children:[
        const Icon(Icons.admin_panel_settings_outlined,color:_userAdminPurple,size:27),const SizedBox(width:10),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:const TextStyle(fontSize:20,fontWeight:FontWeight.w900,color:_userAdminPurple)),Text('إدارة البيانات والصلاحيات للشركة الحالية',style:TextStyle(fontSize:11,color:Colors.grey.shade700))])),
      ])),
      _toolbar(),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
          _userTab('أنواع المستخدمين','types',Icons.badge_outlined),const SizedBox(width:6),
          _userTab('تصنيفات المستخدمين','classifications',Icons.category_outlined),const SizedBox(width:6),
          _userTab('قوالب صلاحيات المستخدمين','templates',Icons.fact_check_outlined),const SizedBox(width:6),
          _userTab('المستخدمين','users',Icons.people_alt_outlined),const SizedBox(width:6),
          _userTab('احتياطي شاشة المستخدمين','hierarchy',Icons.account_tree_outlined),const SizedBox(width:6),
          _userTab('صلاحيات المستخدمين','permissions',Icons.admin_panel_settings_outlined),
        ])),
      ),
      if(_error!=null)Padding(padding:const EdgeInsets.all(8),child:Text(_error!,style:const TextStyle(color:Colors.red))),
      if(_message!=null)Padding(padding:const EdgeInsets.all(8),child:Text(_message!,style:const TextStyle(color:Colors.green))),
      if(_isPermissions)Padding(padding:const EdgeInsets.all(8),child:Text('حدد المستخدم ثم عيّن صلاحيات كل شاشة باستخدام أعمدة المهام التسعة. زر جلب المستخدمين يتيح الاختيار من القائمة.',style:TextStyle(color:Colors.grey.shade700))),
      Expanded(child:_view=='classifications'
        ? ErpUserClassificationsScreen(companyId: _company)
        : _loading ? const Center(child:CircularProgressIndicator())
        : _isPermissions ? _ruleGrid()
        : (_isHierarchy || _isUser) ? _hierarchyView()
        : SingleChildScrollView(child:Padding(padding:const EdgeInsets.all(8),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          if(_isTemplate) ...[_masterGrid(),const SizedBox(height:12),_ruleGrid()] else _masterGrid(),
        ])))),
    ])));
  }

  Widget _userTab(String label, String view, IconData icon) {
    final selected = _view == view;
    return OutlinedButton.icon(
      onPressed: selected ? null : () {
        setState(() { _view = view; _editMode = false; _error = null; _message = null; });
        if (view != 'classifications') _load();
      },
      icon: Icon(icon, size: 17),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: selected ? Colors.white : _userAdminPurple,
        backgroundColor: selected ? _userAdminPurple : Colors.white,
        side: BorderSide(color: _userAdminPurple.withValues(alpha: selected ? 1 : .3)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
    );
  }

  Future<void> _applyTemplate() async {
    final targets=_permissionTargetIds;
    if(targets.isEmpty||_selectedTemplateId==null){if(mounted)setState(()=>_error='اختر المستخدمين المستهدفين ثم حدد قالب الصلاحيات.');return;}
    try{
      final source=await _db!.from('erp_permission_template_rules').select().eq('company_id',_company).eq('template_id',_selectedTemplateId!);
      final rows=(source as List).whereType<Map<String,dynamic>>().toList();
      setState((){
        _rules.removeWhere((r)=>targets.contains(_s(r['user_id'])));
        for(final uid in targets)for(final item in rows){
          final anyAction=_userAdminActionFields.values.where((field)=>field!='show_in_quick_tasks').any((field)=>item[field]==true);
          _rules.add(<String,dynamic>{
            'company_id':_company,'user_id':uid,'menu_name':item['menu_name'],'submenu_name':item['submenu_name']??'','page_name':item['page_name'],
            'can_access':item['can_access']==true||anyAction||item['show_in_quick_tasks']==true,
            for(final field in _permissionActionFields.values.where((f)=>f!='can_access'))field:item[field]==true,
            'show_in_quick_tasks':item['show_in_quick_tasks']==true,
          });
        }
        _editMode=true;_error=null;_message='تم تحميل القالب كمسودة على ${targets.length} مستخدم. اضغط حفظ لتثبيت الصلاحيات.';
      });
    }catch(e){if(mounted)setState(()=>_error='تعذر جلب القالب: $e');}
  }

}
