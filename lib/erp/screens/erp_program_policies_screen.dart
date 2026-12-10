import 'dart:convert';
import '../services/erp_print_support.dart';
import 'package:file_picker/file_picker.dart';
import 'package:file_saver/file_saver.dart';
import 'package:excel/excel.dart' as excel;
import 'package:flutter/services.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../widgets/erp_quick_task_button.dart';
import '../widgets/erp_screen_frame.dart';
import '../widgets/erp_center_toast.dart';
import '../../core/app_theme.dart' show SilsilaThemeController;

class ErpProgramPoliciesScreen extends StatefulWidget {
  const ErpProgramPoliciesScreen({super.key, required this.companyId});
  final String? companyId;
  @override State<ErpProgramPoliciesScreen> createState() => _ErpProgramPoliciesScreenState();
}

class _ErpProgramPoliciesScreenState extends State<ErpProgramPoliciesScreen> {
  static const tabs = ['الكل','برمجية','تكويدية','محاسبية','مخزنية','بيعية','شرائية','إدارية','الخطوط والألوان','الهوية البصرية'];
  static const defaults = <Map<String,dynamic>>[
    {'key':'visual_identity.program_name','category':'برمجية','ar':'اسم المشروع','en':'Project name','value':'سلسلة','mandatory':true,'all':true},
    {'key':'visual_identity.logo','category':'برمجية','ar':'شعار المشروع','en':'Project logo','value':'','mandatory':true,'all':true},
    {'key':'code_generation_registry','category':'تكويدية','ar':'التكويد المركزي','en':'Central code generation policies','value':'إعدادات التكويد المركزي','mandatory':true,'all':true},
    {'key':'activity_code','category':'تكويدية','ar':'تكويد الأنشطة','en':'Activity coding policy','value':'{"prefix":"ACT","digits":2,"automatic":true,"composite":false}','mandatory':true,'all':true},
    {'key':'geo_code.country','category':'تكويدية','ar':'تكويد دول','en':'Country coding policy','value':'{"prefix":"Con","digits":2,"parent_digits":0}','mandatory':true,'all':true},
    {'key':'geo_code.governorate','category':'تكويدية','ar':'تكويد المحافظات ( يرث ك دولة )','en':'Governorate coding policy','value':'{"prefix":"Gov","digits":2,"parent_digits":2}','mandatory':true,'all':true},
    {'key':'geo_code.district','category':'تكويدية','ar':'تكويد حي/مركز ( يرث ك محافظة )','en':'District/center coding policy','value':'{"prefix":"Dis","digits":2,"parent_digits":4}','mandatory':true,'all':true},
    {'key':'geo_code.area','category':'تكويدية','ar':'تكويد منطقة ( يرث ك حي/مركز )','en':'Area/village coding policy','value':'{"prefix":"Rig","digits":2,"parent_digits":6}','mandatory':true,'all':true},
    {'key':'customer_code','category':'تكويدية','ar':'تكويد العملاء ( يرث ك منطقة )','en':'Customer coding policy','value':'{"prefix":"Cus","geo_digits":8,"serial_digits":4,"required":true,"apply_to_all":true}','mandatory':true,'all':true},
    {'key':'category_code.main','category':'تكويدية','ar':'تكويد فئات أصناف رئيسية (ترث كود النشاط)','en':'Main item category coding policy','value':'{"prefix":"Cat","digits":2,"parent_digits":2}','mandatory':true,'all':true},
    {'key':'category_code.sub','category':'تكويدية','ar':'تكويد فئات فرعية ( يرث ك ف رئيسية )','en':'Sub item category coding policy','value':'{"prefix":"Cat","digits":2,"parent_digits":4}','mandatory':true,'all':true},
    {'key':'category_code.secondary','category':'تكويدية','ar':'تكويد فئات ثانوية ( يرث ك ف فرعية )','en':'Secondary item category coding policy','value':'{"prefix":"Cat","digits":2,"parent_digits":6}','mandatory':true,'all':true},
    {'key':'brand_code','category':'تكويدية','ar':'تكويد البراند','en':'Brand coding policy','value':'{"prefix":"Bra","digits":4,"parent_digits":0}','mandatory':true,'all':true},
    {'key':'code_type.brand_group','category':'تكويدية','ar':'مجموعات البراندات','en':'Brand groups','value':'Brg + 2 أرقام تسلسلية','mandatory':true,'all':true},
    {'key':'item_code','category':'تكويدية','ar':'تكويد الأصناف ( يرث كود الفئة الثانوية )','en':'Item coding policy','value':'{"prefix":"Itm","category_digits":8,"brand_digits":4,"serial_digits":3}','mandatory':true,'all':true},
    {'key':'code_policy.company','category':'تكويدية','ar':'الشركة','en':'Company','value':'Com + 2 أرقام تسلسلية','mandatory':true,'all':true},
    {'key':'code_policy.program_policy','category':'تكويدية','ar':'البرنامج','en':'Program policies','value':'Pol + 3 أرقام تسلسلية','mandatory':true,'all':true},
    {'key':'code_policy.employee','category':'تكويدية','ar':'الموظفون','en':'Employees','value':'Emp + 5 أرقام تسلسلية','mandatory':true,'all':true},
    {'key':'code_policy.user','category':'تكويدية','ar':'المستخدمون','en':'Users','value':'Usr + الأرقام الموروثة من نوع المستخدم بدون Typ + 5 أرقام تسلسلية مستقلة؛ دون الاعتماد على كود الموظف','mandatory':true,'all':true},
    {'key':'code_policy.supplier','category':'تكويدية','ar':'الموردون','en':'Suppliers','value':'Ven + 5 أرقام تسلسلية','mandatory':true,'all':true},
    {'key':'code_policy.representative','category':'تكويدية','ar':'المندوبون','en':'Representatives','value':'Rep + كود الموظف المرتبط بدون البادئة Emp','mandatory':true,'all':true},
    {'key':'code_policy.branch','category':'تكويدية','ar':'الفروع','en':'Branches','value':'Brn + 3 أرقام تسلسلية','mandatory':true,'all':true},
    {'key':'code_policy.storage_location','category':'تكويدية','ar':'مواقع التخزين','en':'Storage locations','value':'Loc + كود الفرع بدون البادئة + كود المخزن بدون البادئة + تسلسل عام 3 أرقام','mandatory':true,'all':true},
    {'key':'code_policy.department','category':'تكويدية','ar':'إدارات الشركة','en':'Company departments','value':'Dep + 3 أرقام تسلسلية','mandatory':true,'all':true},
    {'key':'code_policy.section','category':'تكويدية','ar':'الأقسام','en':'Sections','value':'Sec + كود الإدارة بدون البادئة + تسلسل عام 3 أرقام','mandatory':true,'all':true},
    {'key':'code_policy.work_location','category':'تكويدية','ar':'مواقع العمل','en':'Work locations','value':'Plc + 3 أرقام تسلسلية','mandatory':true,'all':true},
    {'key':'code_policy.job','category':'تكويدية','ar':'الوظائف','en':'Jobs','value':'Job + 5 أرقام تسلسلية','mandatory':true,'all':true},
    {'key':'code_policy.grade','category':'تكويدية','ar':'الدرجات الوظيفية','en':'Job grades','value':'Grd + 3 أرقام تسلسلية','mandatory':true,'all':true},
    {'key':'code_policy.salary_element','category':'تكويدية','ar':'عناصر المرتبات','en':'Payroll elements','value':'Elm + 3 أرقام تسلسلية','mandatory':true,'all':true},
    {'key':'ui_dimensions','category':'برمجية','ar':'السماح بتعديل مساحة وحدود الأزرار والخانات','en':'Allow changing button and field dimensions'},
    {'key':'ui_reorder','category':'برمجية','ar':'نقل مكان الأزرار وتعديل ترتيب الأعمدة أو الصفوف','en':'Reposition buttons and reorder columns or rows'},
    {'key':'ui_layout_standard','category':'برمجية','ar':'المعيار الموحد لارتفاع الخانات والصفوف والمسافات بين الخانات والأعمدة','en':'Global standard for cell/row height and cell/column spacing','value':'{"row_height":36,"field_height":32,"column_spacing":2,"vertical_spacing":2}','mandatory':true,'all':true},
    {'key':'ui_dropdown_item_height','category':'برمجية','ar':'الارتفاع القياسي لكل اختيار داخل القوائم المنسدلة','en':'Standard dropdown option height','value':'40 بكسل','all':true},
    {'key':'ui_field_label_alignment','category':'برمجية','ar':'موضع اسم الخانة بالنسبة إلى القيمة أو الاختيار','en':'Field label alignment','value':'اسم الخانة على يمين القيمة أو الاختيار في صف واحد متناسق','all':true},
    {'key':'ui_mobile_header_compact','category':'برمجية','ar':'ارتفاع الهيدر في شاشات الموبايل','en':'Compact mobile screen headers','value':'هيدر مدمج بارتفاع مناسب دون فراغات أو ارتفاع مبالغ فيه','all':true},
    {'key':'data_integrity.prevent_delete_with_references','category':'برمجية','ar':'منع حذف أي بيانات لها سجلات مرتبطة تمنع الحذف','en':'Block deletion when dependent records prevent it','value':'إلزامي ومفعل على جميع المستخدمين والشاشات؛ ترفض قاعدة البيانات حذف السجل عند وجود سجلات تابعة مرتبطة بعلاقات NO ACTION أو RESTRICT.','mandatory':true,'all':true},
    {'key':'fiscal_year','category':'محاسبية','ar':'فترة السنة المالية','en':'Fiscal year','mandatory':true,'value':'01/01 - 12/31'},
    {'key':'inventory_valuation','category':'محاسبية','ar':'طريقة تقييم المخزون','en':'Inventory valuation method','mandatory':true,'value':'المتوسط المرجح','options':['المتوسط المرجح','الوارد أولاً صادر أولاً (FIFO)','التحديد المحدد']},
    {'key':'inventory_count','category':'محاسبية','ar':'طريقة الجرد','en':'Inventory counting method','mandatory':true,'value':'الجرد المستمر','options':['الجرد المستمر','الجرد الدوري']},
    {'key':'depreciation','category':'محاسبية','ar':'طريقة إهلاك الأصول','en':'Asset depreciation method','mandatory':true,'value':'القسط الثابت','options':['القسط الثابت','القسط المتناقص','وحدات الإنتاج']},
    {'key':'group_duplicate_items','category':'مخزنية','ar':'تجميع الأصناف المتكررة في شاشات المخازن','en':'Group duplicate items in inventory screens'},
    {'key':'zero_adjustment_only','category':'مخزنية','ar':'اشتراط ترحيل التسوية المخزنية بصفر فقط','en':'Require inventory adjustments to post only at zero'},
    {'key':'adjustment_sale_price','category':'مخزنية','ar':'سعر الصنف في التسوية المخزنية هو سعر البيع بدلاً من سعر الشراء','en':'Use sale price in inventory adjustments'},
    {'key':'inventory.stocktake.valuation_basis','category':'مخزنية','ar':'أساس تقييم فروق الجرد','en':'Stocktake variance valuation basis','mandatory':true,'value':'sale','options':['sale','purchase']},
    {'key':'balance_sale_price','category':'مخزنية','ar':'سعر الصنف في تقارير الأرصدة هو سعر البيع بدلاً من سعر الشراء','en':'Use sale price in balance reports'},
    {'key':'trader_market.sell_duration_hours','category':'بيعية','ar':'الحد الأقصى لمدة طلبات عايز أبيع (بالساعات)','en':'Maximum sell request duration (hours)','value':'24','enabled_default':true,'all':true},
    {'key':'trader_market.buy_duration_hours','category':'بيعية','ar':'الحد الأقصى لمدة طلبات عايز أشتري (بالساعات)','en':'Maximum buy request duration (hours)','value':'24','enabled_default':true,'all':true},
    {'key':'trader_market.transfer_duration_hours','category':'بيعية','ar':'الحد الأقصى لمدة طلبات عايز أنقل (بالساعات)','en':'Maximum transfer request duration (hours)','value':'24','enabled_default':true,'all':true},
    {'key':'trader_market.story_duration','category':'بيعية','ar':'الحد الأقصى لمدة القصة','en':'Maximum story duration','value':'60','enabled_default':true,'all':true},
    {'key':'trader_market.story_duration_unit','category':'بيعية','ar':'وحدة قياس مدة القصة','en':'Story duration unit','value':'دقيقة','options':['دقيقة','ساعة'],'enabled_default':true,'all':true},
    {'key':'customer_default_rep','category':'بيعية','ar':'إمكانية تغيير المندوب الافتراضي للعميل','en':'Allow changing customer default sales representative'},
    {'key':'customer_default_price_policy','category':'بيعية','ar':'إمكانية تغيير الأسعار الافتراضية للعميل','en':'Allow changing customer default price policy'},
    {'key':'edit_other_user_document','category':'بيعية','ar':'إمكانية تعديل المستند لغير المستخدم الأصلي','en':'Allow editing documents created by another user'},
    {'key':'customer_shortages_to_invoice','category':'بيعية','ar':'إضافة نواقص العملاء الواردة إلى فاتورة البيع مباشرة','en':'Add customer shortages directly to sales invoice'},
    {'key':'sales_invoice_audit','category':'بيعية','ar':'عمل سجل لكل حركات فاتورة البيع','en':'Log all sales invoice actions'},
    {'key':'skip_quotation','category':'بيعية','ar':'تخطي عرض أسعار في أمر البيع','en':'Skip quotation in sales order','all':true},
    {'key':'skip_sales_order','category':'بيعية','ar':'تخطي أمر البيع في فاتورة البيع','en':'Skip sales order in sales invoice'},
    {'key':'skip_supply_order','category':'شرائية','ar':'تخطي أمر التوريد في أمر الشراء','en':'Skip supply order in purchase order'},
    {'key':'skip_purchase_order','category':'شرائية','ar':'تخطي أمر الشراء في فاتورة الشراء','en':'Skip purchase order in purchase invoice'},
    {'key':'supplier_bonus_variance','category':'شرائية','ar':'تحديد نسبة فروقات وارد حوافز الموردين','en':'Set supplier incentives incoming variance','value':'0.025%'},
    {'key':'national_id_required','category':'إدارية','ar':'الرقم القومي الزامي لتسجيل موظف جديد','en':'Require national ID for new employees','all':true},
    {'key':'appearance.theme_preset','category':'الخطوط والألوان','ar':'الثيم الافتراضي','en':'Default theme','value':'glossy','options':['glossy','classic'],'mandatory':true,'all':true},
    {'key':'appearance.dark_mode','category':'الخطوط والألوان','ar':'الوضع الداكن','en':'Dark mode','value':'false','options':['false','true'],'mandatory':true,'all':true},
    {'key':'appearance.language','category':'الخطوط والألوان','ar':'لغة واجهة البرنامج والتطبيقات','en':'Program and apps interface language','value':'العربية','options':['العربية','الإنجليزية'],'mandatory':true,'all':true},
    {'key':'appearance.header_background','category':'الخطوط والألوان','ar':'لون الهيدر في جميع الشاشات والتقارير','en':'Header background color','value':'#3E007D','mandatory':true,'all':true},
    {'key':'appearance.screen_background','category':'الخطوط والألوان','ar':'لون الخلفية في جميع الشاشات والتقارير','en':'Screen and report background color','value':'#FFFFFF','mandatory':true,'all':true},
    {'key':'appearance.header_text','category':'الخطوط والألوان','ar':'لون خط الهيدر ونوعه','en':'Header font style','value':'{"font":"Tajawal","size":25,"bold":false,"color":"#FFFFFF"}','mandatory':true,'all':true},
    {'key':'appearance.main_heading','category':'الخطوط والألوان','ar':'تنسيق خط العنوان الرئيسي ونوعه','en':'Main heading font style','value':'{"font":"Tajawal","size":20,"bold":true,"color":"#3E007D"}','mandatory':true,'all':true},
    {'key':'appearance.subheading_1','category':'الخطوط والألوان','ar':'تنسيق خط العنوان الفرعي الأول','en':'First subheading font style','value':'{"font":"Tajawal","size":15,"bold":true,"color":"#3E007D"}','mandatory':true,'all':true},
    {'key':'appearance.subheading_2','category':'الخطوط والألوان','ar':'تنسيق خط العنوان الفرعي الثاني ونوعه','en':'Second subheading font style','value':'{"font":"Tajawal","size":10,"bold":true,"color":"#FFA015"}','mandatory':true,'all':true},
    {'key':'appearance.subheading_3','category':'الخطوط والألوان','ar':'تنسيق خط العنوان الفرعي الثالث ونوعه','en':'Third subheading font style','value':'{"font":"Tajawal","size":10,"bold":false,"color":"#FF27C3"}','mandatory':true,'all':true},
    {'key':'appearance.body_text','category':'الخطوط والألوان','ar':'تنسيق خط النصوص والعناوين الصغيرة ونوعه','en':'Body text and small labels font style','value':'{"font":"Tajawal","size":10,"bold":false,"color":"#3E007D"}','mandatory':true,'all':true},
  ];
  final db = Supabase.instance.client;
  final values = <String,Map<String,dynamic>>{};
  final Map<String, String> _policyCodes = {};
  final Set<String> _lockedCodePolicies = <String>{};
  bool _codePolicyLockStatusLoaded = false;
  bool _isEditing = false;
  String _editSnapshot = '';
  final users = <Map<String,dynamic>>[];
  final List<String> _registeredFonts = <String>['Tajawal'];
  final Map<String, TextEditingController> _appearanceColorControllers = {};
  final Map<String, TextEditingController> _codePolicyPrefixControllers = {};
  final Map<String, TextEditingController> _codePolicyDigitsControllers = {};
  final Map<String, TextEditingController> _geoCodePrefixControllers = {};
  final Map<String, TextEditingController> _appearanceSizeControllers = {};
  final TextEditingController _programNameController = TextEditingController(text: 'سلسلة');
  String? _programLogoBase64;
  String? _programLogoMime;
  final ScrollController _policyHorizontalController = ScrollController();
  final ScrollController _policyVerticalController = ScrollController();
  int tab = 0; bool loading = true, saving = false; String? error, message;
  String get company => (widget.companyId ?? '').trim();
  Future<void> _loadCodePolicyLocks() async {
    try {
      final result = await db.rpc(
        'erp_code_policy_lock_status',
        params: {'p_company_id': company},
      );
      final locked = (result as List).map((value) => value.toString()).toSet();
      if (mounted) {
        setState(() {
          _lockedCodePolicies
            ..clear()
            ..addAll(locked);
          _codePolicyLockStatusLoaded = true;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _lockedCodePolicies.clear();
          _codePolicyLockStatusLoaded = false;
          error = 'تعذر التحقق من الأكواد الحالية؛ تم إيقاف تعديل سياسات الأكواد لحين استعادة الاتصال.';
        });
      }
    }
  }
  bool _codePolicyIsLocked(String key) => !_codePolicyLockStatusLoaded || _lockedCodePolicies.contains(key);
  bool get _hasUnsavedChanges => _isEditing && _editSnapshot != _currentEditSnapshot();
  String _currentEditSnapshot() => jsonEncode({
    'values': values.map((key, value) => MapEntry(key, {
      'value': value['value'], 'enabled': value['enabled'],
      'all': value['all'], 'user_ids': value['user_ids'],
    })),
    'program_name': _programNameController.text,
    'logo': _programLogoBase64,
  });
  Future<String?> _askSaveBeforeLeaving() => showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      title: const Text('تعديلات غير محفوظة'),
      content: const Text('هل ترغب في حفظ التعديلات قبل الخروج؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, 'cancel'), child: const Text('إلغاء الأمر')),
        TextButton(onPressed: () => Navigator.pop(ctx, 'no'), child: const Text('لا')),
        FilledButton(onPressed: () => Navigator.pop(ctx, 'yes'), child: const Text('نعم')),
      ],
    ),
  );
  Future<bool> _onWillPop() async {
    if (!_hasUnsavedChanges) return true;
    final choice = await _askSaveBeforeLeaving();
    if (choice == 'yes') {
      try { await _save(); return true; } catch (_) { return false; }
    }
    if (choice == 'no') { _isEditing = false; return true; }
    return false;
  }
  Future<void> _selectPolicyTab(int nextTab) async {
    if (nextTab == tab) return;
    if (!_hasUnsavedChanges) {
      setState(() { tab = nextTab; _isEditing = false; });
      return;
    }
    final choice = await _askSaveBeforeLeaving();
    if (choice == 'yes') {
      try { await _save(); if (mounted) setState(() => tab = nextTab); } catch (_) {}
    } else if (choice == 'no') {
      await _load();
      if (mounted) setState(() { tab = nextTab; _isEditing = false; });
    }
  }
  // The displayed identifier is always read from erp_program_policies.policy_code.
  String _programPolicyCode(String key) => _policyCodes[key] ?? '';
  @override void initState(){super.initState(); final policyKeys = defaults.map((p) => p['key']).toSet(); if (policyKeys.length != defaults.length) { throw StateError('يوجد كود داخلي مكرر في سجل سياسات البرنامج.'); } for(final p in defaults){values[p['key'] as String]={...p,'enabled':p['mandatory']==true || p['enabled_default']==true || p['key']=='skip_quotation' || p['key']=='national_id_required','all':p['mandatory']==true || p['all']==true,'user_ids':<String>[]};} _load();}
  @override void didUpdateWidget(covariant ErpProgramPoliciesScreen oldWidget){super.didUpdateWidget(oldWidget);if(oldWidget.companyId!=widget.companyId)_load();}
  Future<void> _load({bool propagateError = false}) async {
    if(company.isEmpty){setState(() { loading=false; error='اختر الشركة وسجّل الدخول أولاً.'; }); if(propagateError) throw StateError(error!); return;}
    setState(() { loading=true; error=null; message=null; });
    try {
      var rows=await db.from('erp_program_policies').select().eq('company_id',company);      if ((rows as List).isEmpty) {        final initial=defaults.map((p)=><String,dynamic>{'company_id':company,'policy_key':p['key'],'category':p['category'],'name_ar':p['ar'],'name_en':p['en'],'is_enabled':p['mandatory']==true || p['enabled_default']==true || p['key']=='skip_quotation' || p['key']=='national_id_required','is_mandatory':p['mandatory']==true,'apply_to_all':p['mandatory']==true || p['all']==true,'user_ids':<String>[],'policy_value':p['value']??''}).toList();        await db.from('erp_program_policies').upsert(initial,onConflict:'company_id,policy_key');        rows=await db.from('erp_program_policies').select().eq('company_id',company);
      }
      final existingKeys = (rows as List).whereType<Map<String,dynamic>>().map((row)=>(row['policy_key']??'').toString()).toSet();
      final missingPolicies = defaults.where((p)=>!existingKeys.contains(p['key'])).map((p)=><String,dynamic>{
        'company_id':company,'policy_key':p['key'],'category':p['category'],'name_ar':p['ar'],'name_en':p['en'],
        'is_enabled':p['mandatory']==true || p['enabled_default']==true || p['key']=='skip_quotation' || p['key']=='national_id_required',
        'is_mandatory':p['mandatory']==true,'apply_to_all':p['mandatory']==true || p['all']==true,'user_ids':<String>[],'policy_value':p['value']??'',
      }).toList();
      if(missingPolicies.isNotEmpty){
        await db.from('erp_program_policies').upsert(missingPolicies,onConflict:'company_id,policy_key');
        rows=await db.from('erp_program_policies').select().eq('company_id',company);
      }
      final registryRows = (rows as List).whereType<Map<String,dynamic>>()
          .where((row) => row['policy_key'] == 'code_generation_registry').toList();
      final registryPayload = <String, dynamic>{};
      if (registryRows.isNotEmpty) {
        try { final decoded = jsonDecode((registryRows.first['policy_value'] ?? '{}').toString()); if (decoded is Map) registryPayload.addAll(Map<String, dynamic>.from(decoded)); } catch (_) {}
      }
      final registryTypes = Map<String, dynamic>.from(registryPayload['types'] as Map? ?? {});
      final existingTypeKeys = (rows as List).whereType<Map<String,dynamic>>().map((row) => (row['policy_key'] ?? '').toString()).toSet();
      final newTypeRows = <Map<String, dynamic>>[];
      var nextPolicySequence = 0;
      for (final row in (rows as List).whereType<Map<String, dynamic>>()) {
        final match = RegExp(r'^Pol(\d+)$').firstMatch((row['policy_code'] ?? '').toString());
        final number = int.tryParse(match?.group(1) ?? '') ?? 0;
        if (number > nextPolicySequence) nextPolicySequence = number;
      }
      for (var i = 0; i < _codePolicyTypeDefinitions.length; i++) {
        final definition = _codePolicyTypeDefinitions[i];
        final typeKey = definition['key']!;
        final policyKey = 'code_type.$typeKey';
        if (existingTypeKeys.contains(policyKey)) continue;
        final config = Map<String, dynamic>.from(registryTypes[typeKey] as Map? ?? {});
        newTypeRows.add({
          'company_id': company, 'policy_key': policyKey, 'category': 'تكويدية',
          'name_ar': definition['name'], 'name_en': definition['en'],
          'is_enabled': true, 'apply_to_all': true, 'user_ids': <String>[],
          'policy_value': jsonEncode({
            'prefix': (config['prefix'] ?? definition['prefix']).toString(),
            'digits': int.tryParse((config['digits'] ?? definition['digits']).toString()) ?? 5,
            if (typeKey == 'unit') 'inheritance': 'يرث أرقام كود النشاط بعد UNT ثم يضاف 3 أرقام تسلسلية',
          }),
          'policy_code': 'Pol${(++nextPolicySequence).toString().padLeft(3, '0')}',
        });
      }
      if (newTypeRows.isNotEmpty) {
        await db.from('erp_program_policies').upsert(newTypeRows, onConflict: 'company_id,policy_key');
        rows = await db.from('erp_program_policies').select().eq('company_id', company);
      }
      _policyCodes
        ..clear()
        ..addEntries((rows as List).whereType<Map<String,dynamic>>().map((row) => MapEntry((row['policy_key'] ?? '').toString(), (row['policy_code'] ?? '').toString())));
      // Include database policies not represented by a dedicated editor in the
      // defaults catalog (including retained legacy policies) in the All tab.
      for (final row in (rows as List).whereType<Map<String,dynamic>>()) {
        final key = (row['policy_key'] ?? '').toString();
        if (key.isEmpty || values.containsKey(key)) continue;
        values[key] = {
          'key': key,
          'category': (row['category'] ?? 'أخرى').toString(),
          'ar': (row['name_ar'] ?? key).toString(),
          'en': (row['name_en'] ?? key).toString(),
          'value': (row['policy_value'] ?? '').toString(),
          'enabled': row['is_enabled'] == true,
          'all': row['apply_to_all'] == true,
          'user_ids': List<String>.from((row['user_ids'] as List?) ?? const []),
          'mandatory': false,
        };
      }
      for(final row in (rows as List).whereType<Map<String,dynamic>>()) { final key=(row['policy_key']??'').toString(); if(!values.containsKey(key))continue; final p=values[key]!; p['mandatory']=row['is_mandatory']==true; p['enabled']=row['is_enabled']==true || p['mandatory']==true; p['all']=row['apply_to_all']==true || p['mandatory']==true; p['value']=(row['policy_value']??p['value']??'').toString(); p['user_ids']=List<String>.from((row['user_ids'] as List?)??const []); }
      final referenceDeletePolicy = values['data_integrity.prevent_delete_with_references'];
      if (referenceDeletePolicy != null) {
        referenceDeletePolicy['mandatory'] = true;
        referenceDeletePolicy['enabled'] = true;
        referenceDeletePolicy['all'] = true;
        referenceDeletePolicy['user_ids'] = <String>[];
      }
      for (final definition in _codePolicyTypeDefinitions) {
        final key = 'code_type.${definition['key']}';
        final matches = (rows as List).whereType<Map<String,dynamic>>().where((item) => item['policy_key'] == key).toList();
        if (matches.isEmpty) continue;
        final row = matches.first;
        values[key] = {
          'key': key, 'category': 'تكويدية', 'ar': definition['name'], 'en': definition['en'],
          'value': (row['policy_value'] ?? '').toString(),
          'enabled': row['is_enabled'] == true, 'all': row['apply_to_all'] == true,
          'user_ids': List<String>.from((row['user_ids'] as List?) ?? const []), 'mandatory': true,
        };
      }
      // Enforce the project-wide UI standard for every user and screen:
      // 36px data rows, 32px input fields, and 2px spacing.
      final layoutPolicy = values['ui_layout_standard'];
      if (layoutPolicy != null) {
        Map<String, dynamic>? parsedLayout;
        try {
          final decoded = jsonDecode((layoutPolicy['value'] ?? '').toString());
          if (decoded is Map) parsedLayout = Map<String, dynamic>.from(decoded);
        } catch (_) {}
        const rowHeight = 36;
        const fieldHeight = 32;
        final previousSpacing = int.tryParse((parsedLayout?['column_spacing'] ?? '').toString());
        final previousRowHeight = int.tryParse((parsedLayout?['row_height'] ?? '').toString());
        final previousFieldHeight = int.tryParse((parsedLayout?['field_height'] ?? '').toString());
        final previousVerticalSpacing = int.tryParse((parsedLayout?['vertical_spacing'] ?? '').toString());
        layoutPolicy['value'] = jsonEncode({
          'row_height': rowHeight,          'field_height': fieldHeight,
          'column_spacing': 2,
          'vertical_spacing': 2,
        });
        layoutPolicy['enabled'] = true;
        layoutPolicy['all'] = true;
        if (parsedLayout == null || previousSpacing != 2 ||
            previousRowHeight != rowHeight || previousFieldHeight != fieldHeight ||
            previousVerticalSpacing != 2) {
          await db.from('erp_program_policies').upsert({
            'company_id': company,
            'policy_key': 'ui_layout_standard',
            'category': 'برمجية',
            'name_ar': layoutPolicy['ar'],
            'name_en': layoutPolicy['en'],
            'is_enabled': true,
            'apply_to_all': true,
            'user_ids': <String>[],
            'policy_value': layoutPolicy['value'],
            'policy_code': _policyCodes['ui_layout_standard'],
          }, onConflict: 'company_id,policy_key');
        }
      }
      final programSettings = await db.from('erp_program_settings').select().eq('company_id', company).maybeSingle();
      await SilsilaThemeController.selectPreset((values['appearance.theme_preset']?['value'] ?? 'glossy').toString());
      await SilsilaThemeController.selectDark((values['appearance.dark_mode']?['value'] ?? 'false').toString() == 'true');
      _programNameController.text = (programSettings?['program_name'] ?? 'سلسلة').toString();
      _programLogoBase64 = programSettings?['logo_base64']?.toString();
      _programLogoMime = programSettings?['logo_mime_type']?.toString();
      if (values.containsKey('visual_identity.program_name')) values['visual_identity.program_name']!['value'] = _programNameController.text;
      if (values.containsKey('visual_identity.logo')) values['visual_identity.logo']!['value'] = _programLogoBase64 == null ? '' : 'تم تحديد الشعار';
      final fontSettings = programSettings;
      final discoveredFonts = <String>{'Tajawal'};
      final savedStyles = fontSettings?['heading_styles'];
      if (savedStyles is List) {
        for (final style in savedStyles.whereType<Map>()) {
          final family = (style['font'] ?? '').toString().trim();
          if (family.isNotEmpty) discoveredFonts.add(family);
        }
      }
      final us=await db.from('erp_users').select('id,user_code,name_ar').eq('company_id',company);
      await _loadCodePolicyLocks();
      if(mounted)setState(() { users..clear()..addAll((us as List).whereType<Map<String,dynamic>>().map(Map<String,dynamic>.from)); _registeredFonts..clear()..addAll(discoveredFonts.toList()..sort()); loading=false; });
    } catch(e){if(mounted)setState(() { loading=false; error='تعذر تحميل السياسات. طبّق migration سياسات البرنامج أولاً. $e'; }); if(propagateError) rethrow;}
  }
  Future<void> _pickProgramLogo() async {
    try {
      final result = await FilePicker.platform.pickFiles(type: FileType.image, allowMultiple: false, withData: true);
      if (result == null || result.files.isEmpty) return;
      final file = result.files.single;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) throw StateError('تعذر قراءة صورة الشعار.');
      if (bytes.length > 1024 * 1024) throw ArgumentError('حجم الشعار يجب ألا يتجاوز 1 ميجابايت.');
      final ext = (file.extension ?? '').toLowerCase();
      final mime = {'png':'image/png','jpg':'image/jpeg','jpeg':'image/jpeg','webp':'image/webp'}[ext];
      if (mime == null) throw ArgumentError('الصيغ المدعومة للشعار PNG وJPG وWEBP.');
      setState(() {
        _programLogoBase64 = base64Encode(bytes);
        _programLogoMime = mime;
        if (values.containsKey('visual_identity.logo')) values['visual_identity.logo']!['value'] = 'تم تحديد الشعار';
        message = 'تم اختيار الشعار. اضغط حفظ لتثبيته.';
        error = null;
      });
    } catch (e) {      if (mounted) setState(() => error = 'تعذر اختيار الشعار: $e');
    }  }
  Future<void> _save() async {
    if (_programNameController.text.trim().isEmpty) {      setState(() { error = 'اسم المشروع مطلوب.'; });
      throw StateError(error!);
    }
    if (values.containsKey('visual_identity.program_name')) {
      values['visual_identity.program_name']!['value'] = _programNameController.text.trim();
    }
    if (values.containsKey('visual_identity.logo')) {
      values['visual_identity.logo']!['value'] = _programLogoBase64 == null ? '' : 'تم تحديد الشعار';
    }
    for (final key in ['trader_market.sell_duration_hours','trader_market.buy_duration_hours','trader_market.transfer_duration_hours']) {
      final value = int.tryParse((values[key]?['value'] ?? '24').toString());
      if (value == null || value < 1 || value > 720) {
        setState(() { error = 'مدة طلبات سوق التجار يجب أن تكون من ساعة إلى 720 ساعة.'; });
        throw StateError(error!);
      }
    }
    final storyValue = int.tryParse((values['trader_market.story_duration']?['value'] ?? '60').toString());
    final storyUnit = (values['trader_market.story_duration_unit']?['value'] ?? 'دقيقة').toString();
    if (storyValue == null || storyValue < 1 || storyValue > (storyUnit == 'ساعة' ? 24 : 1440)) {
      setState(() { error = 'مدة القصة يجب أن تكون من 1 إلى 1440 دقيقة أو 24 ساعة.'; });
      throw StateError(error!);
    }
    for (final key in ['appearance.header_background', 'appearance.screen_background']) {
      final color = (values[key]?['value'] ?? '').toString().trim();
      if (!RegExp(r'^#(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$').hasMatch(color)) {
        setState(() { error = 'أدخل كود لون صحيح بصيغة HEX مثل #3E007D.'; });
        throw StateError(error!);
      }
    }
    for (final key in _appearancePolicyKeys.where((key) => key != 'appearance.theme_preset' && key != 'appearance.dark_mode' && key != 'appearance.language' && key != 'appearance.header_background' && key != 'appearance.screen_background')) {
      final style = _fontStyle(values[key]!);
      final size = double.tryParse((style['size'] ?? '').toString());
      final color = (style['color'] ?? '').toString().trim();
      if (size == null || size < 8 || size > 72 || !RegExp(r'^#(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$').hasMatch(color) || !_registeredFonts.contains((style['font'] ?? '').toString())) {
        setState(() { error = 'راجع نوع الخط ودرجته وكود اللون في سياسات الخطوط والألوان.'; });
        throw StateError(error!);
      }
    }
    final codePoliciesToValidate = <Map<String, dynamic>>[
      ..._codePolicyDefaults.keys.map((key) => values[key]).whereType<Map<String, dynamic>>(),
      ..._codePolicyTypeDefinitions.map((definition) => values['code_type.${definition['key']}']).whereType<Map<String, dynamic>>(),
    ];
    for (final policy in codePoliciesToValidate) {
      final config = _codePolicyConfig(policy);
      final prefix = (config['prefix'] ?? '').toString().trim();
      final digits = int.tryParse((config['digits'] ?? '').toString());
      if (!RegExp(r'^[A-Za-z]{3}$').hasMatch(prefix) || digits == null || digits < 1 || digits > 12) {
        throw StateError('راجع بادئة وعدد خانات سياسة ' + (policy['ar'] ?? policy['key'] ?? 'سياسة').toString() + '؛ البادئة ثلاثة أحرف إنجليزية وعدد الأرقام من 1 إلى 12.');
      }
      policy['value'] = jsonEncode(config);
    }
    final customerCode = _customerCodeConfig(values['customer_code']!);
    final customerPrefix = (customerCode['prefix'] ?? '').toString().trim();
    final customerSerialDigits = int.tryParse((customerCode['serial_digits'] ?? '').toString());
    if (!RegExp(r'^[A-Za-z]{1,10}$').hasMatch(customerPrefix) ||
        customerCode['geo_digits'] != 8 ||
        customerSerialDigits == null || customerSerialDigits < 1 || customerSerialDigits > 12) {
      throw StateError('بادئة كود العميل يجب أن تكون من 1 إلى 10 حروف إنجليزية، وعدد خانات التسلسل من 1 إلى 12، مع بقاء الكود الجغرافي 8 أرقام.');
    }
    customerCode['prefix'] = customerPrefix;
    customerCode['serial_digits'] = customerSerialDigits;
    customerCode['required'] = true;
    customerCode['apply_to_all'] = true;
    values['customer_code']!['value'] = jsonEncode(customerCode);
    for (final key in <String>[
      'geo_code.country','geo_code.governorate','geo_code.district','geo_code.area',
      'category_code.main','category_code.sub','category_code.secondary','brand_code',
    ]) {
      final policy = values[key];
      if (policy == null) continue;
      final config = _geoCodeConfig(policy);
      final prefix = (config['prefix'] ?? '').toString();
      final digits = int.tryParse((config['digits'] ?? '').toString());
      final parentLevel = (config['parent_level'] ?? 'none').toString();
      if (!RegExp(r'^[A-Za-z]{3}$').hasMatch(prefix) ||
          digits == null || digits < 1 || digits > 12 ||
          (parentLevel != 'none' && !_codeParentLevels.any((level) => level['value'] == parentLevel))) {
        throw StateError('راجع إعدادات مستوى الارتباط وعدد الأرقام في سياسة ' + (policy['ar'] ?? key).toString() + '.');
      }
      config['inherit_parent_digits'] = config['inherit_parent_digits'] == true && parentLevel != 'none';
      config['parent_digits'] = config['inherit_parent_digits'] == true
          ? _codeParentLevelDigits(parentLevel) : 0;
      policy['value'] = jsonEncode(config);
    }
    final itemCode = _itemCodeConfig(values['item_code']!);
    final itemPrefix = (itemCode['prefix'] ?? '').toString().trim();
    final itemSerialDigits = int.tryParse((itemCode['serial_digits'] ?? '').toString());
    if (!RegExp(r'^[A-Za-z]{3}$').hasMatch(itemPrefix) || itemCode['category_digits'] != 8 || itemCode['brand_digits'] != 4 || itemSerialDigits == null || itemSerialDigits < 1 || itemSerialDigits > 8) {
      throw StateError('سياسة كود الصنف تتطلب بادئة من ثلاثة أحرف، وثمانية أرقام للنشاط ومستويات الفئات، أربعة أرقام للبراند، وتسلسلًا من 1 إلى 8 أرقام.');
    }
    itemCode['prefix'] = itemPrefix;
    itemCode['brand_digits'] = 4;
    itemCode['serial_digits'] = itemSerialDigits;
    values['item_code']!['value'] = jsonEncode(itemCode);
    setState(() { saving=true; error=null; message=null; });
    try {
      final registryRecord = await db.from('erp_program_policies').select('policy_value').eq('company_id', company).eq('policy_key', 'code_generation_registry').maybeSingle();
      final registryPayload = <String, dynamic>{};
      try { final decoded = jsonDecode((registryRecord?['policy_value'] ?? '{}').toString()); if (decoded is Map) registryPayload.addAll(Map<String, dynamic>.from(decoded)); } catch (_) {}
      final registryTypes = Map<String, dynamic>.from(registryPayload['types'] as Map? ?? {});
      const legacyRegistryKeys = <String, String>{
        'code_policy.employee':'employee', 'code_policy.user':'user',
        'code_policy.supplier':'supplier', 'code_policy.representative':'delegate',
        'code_policy.branch':'branch', 'code_policy.department':'department',
        'code_policy.work_location':'work_location', 'code_policy.job':'job',
        'code_policy.grade':'grade', 'code_policy.salary_element':'salary_element',
      };
      final activityPolicy = values['activity_code'];
      if (activityPolicy != null) { final c = _codePolicyConfig(activityPolicy); registryTypes['activity'] = {...Map<String, dynamic>.from(registryTypes['activity'] as Map? ?? {}), 'prefix': c['prefix'], 'digits': c['digits'], 'parent_level': c['parent_level'] ?? 'none', 'inherit_parent_digits': c['inherit_parent_digits'] == true, 'automatic': true, 'composite': false}; }
      for (final entry in legacyRegistryKeys.entries) {
        final policy = values[entry.key];
        if (policy == null) continue;
        final config = _codePolicyConfig(policy);
        final previous = Map<String, dynamic>.from(registryTypes[entry.value] as Map? ?? {});
        registryTypes[entry.value] = {
          ...previous, 'prefix': config['prefix'], 'digits': config['digits'],
          'parent_level': config['parent_level'] ?? 'none',
          'inherit_parent_digits': config['inherit_parent_digits'] == true,
        };
      }
      final customerPrevious = Map<String, dynamic>.from(registryTypes['customer'] as Map? ?? {});
      registryTypes['customer'] = {
        ...customerPrevious,
        'prefix': customerPrefix,
        'digits': customerSerialDigits,
        'serial_digits': customerSerialDigits,
        'geo_digits': 8,
        'fields': [
          {'name': 'كود الدولة والمحافظة والحي/المركز والمنطقة بدون حروف', 'digits': 8},
          {'name': 'تسلسل العميل', 'digits': customerSerialDigits},
        ],
      };
      registryTypes['category'] = {...Map<String, dynamic>.from(registryTypes['category'] as Map? ?? {}), 'prefix': 'Cat', 'digits': 2, 'automatic': true, 'composite': true, 'hierarchy_levels': 3, 'inherits_activity': true};
      registryPayload['category_prefix'] = 'Cat';
      registryPayload['item_prefix'] = itemPrefix;
      registryPayload['item_segments'] = {'main':2,'sub':2,'secondary':2,'serial':itemSerialDigits};
      for (final definition in _codePolicyTypeDefinitions) {
        final policy = values['code_type.${definition['key']}'];
        if (policy == null) continue;
        final config = _codePolicyConfig(policy);
        final previous = Map<String, dynamic>.from(registryTypes[definition['key']] as Map? ?? {});
        registryTypes[definition['key']!] = {
          ...previous, 'prefix': config['prefix'], 'digits': config['digits'],
          'parent_level': config['parent_level'] ?? 'none',
          'inherit_parent_digits': config['inherit_parent_digits'] == true,
          if (config['inheritance'] != null) 'inheritance': config['inheritance'],
        };
      }
      registryPayload['version'] ??= 4;
      registryPayload['types'] = registryTypes;
      if (values.containsKey('code_generation_registry')) values['code_generation_registry']!['value'] = jsonEncode(registryPayload);
      final referenceDeletePolicy = values['data_integrity.prevent_delete_with_references'];
     if (referenceDeletePolicy != null) {
       referenceDeletePolicy['mandatory'] = true;
       referenceDeletePolicy['enabled'] = true;
       referenceDeletePolicy['all'] = true;
       referenceDeletePolicy['user_ids'] = <String>[];
     }
     final rows=values.values.map((p)=><String,dynamic>{'company_id':company,'policy_key':p['key'],'category':p['category'],'name_ar':p['ar'],'name_en':p['en'],'is_enabled':p['mandatory']==true?true:p['enabled']==true,'is_mandatory':p['mandatory']==true,'apply_to_all':p['mandatory']==true||p['all']==true,'user_ids':p['mandatory']==true||p['all']==true?[]:p['user_ids'],'policy_value':p['value']??'','policy_code':_policyCodes[p['key']] }).toList();
      await db.from('erp_program_policies').upsert(rows,onConflict:'company_id,policy_key');
      await SilsilaThemeController.selectPreset((values['appearance.theme_preset']?['value'] ?? 'glossy').toString());
      await SilsilaThemeController.selectDark((values['appearance.dark_mode']?['value'] ?? 'false').toString() == 'true');
      final settings = await db.from('erp_program_settings').select().eq('company_id',company).maybeSingle();
      await db.from('erp_program_settings').upsert({...?settings,'company_id':company,'program_name':_programNameController.text.trim().isEmpty?'سلسلة':_programNameController.text.trim(),'logo_base64':_programLogoBase64,'logo_mime_type':_programLogoMime,'updated_at':DateTime.now().toUtc().toIso8601String(),'updated_by':db.auth.currentUser?.id},onConflict:'company_id');
      if(mounted){setState(() { saving=false; _isEditing=false; _editSnapshot=''; message='تم الحفظ'; }); ErpCenterToast.show(context, 'تم الحفظ');} } catch(e){if(mounted)setState(() { saving=false; error='تعذر حفظ السياسات: $e'; }); rethrow;}
  }
  Future<void> _refreshCurrentTab() async => _load(propagateError: true);

  Future<void> _saveCurrentTab() async => _save();

  void _editCurrentTab() {
    setState(() {
      _isEditing = true;
      _editSnapshot = _currentEditSnapshot();
      message = 'وضع التعديل مفعل لتبويب «${tabs[tab]}».';
      error = null;
    });
  }

  static const Map<String, Map<String, dynamic>> _codePolicyDefaults = {
    'activity_code': {'prefix':'ACT','digits':2},
    // Keep this legacy company policy aligned with its persisted Com + 2 format.
    'code_policy.company': {'prefix':'Com','digits':2},
    'code_policy.program_policy': {'prefix':'Pol','digits':3},
    'code_policy.employee': {'prefix':'Emp','digits':5},
    'code_policy.user': {'prefix':'Usr','digits':5,'inheritance':'يرث الأرقام من كود نوع المستخدم بدون البادئة Typ، ثم يضاف تسلسل مستقل من 5 أرقام؛ ولا يرث كود الموظف'},
    'code_policy.supplier': {'prefix':'Ven','digits':5},
    'code_policy.representative': {'prefix':'Rep','digits':5,'inheritance':'يرث تسلسل كود الموظف المرتبط بدون البادئة Emp'},
    'code_policy.branch': {'prefix':'Brn','digits':3},
    'code_policy.storage_location': {'prefix':'Loc','digits':3,'inheritance':'يرث كود الفرع والمخزن بدون البادئتين، مع تسلسل عام على مستوى الشركة لمنع التكرار'},
    'code_policy.department': {'prefix':'Dep','digits':3},
    'code_policy.section': {'prefix':'Sec','digits':3,'inheritance':'يرث كود الإدارة بدون البادئة، مع تسلسل عام على مستوى الشركة لمنع التكرار'},
    'code_policy.work_location': {'prefix':'Plc','digits':3},
    'code_policy.job': {'prefix':'Job','digits':5},
    'code_policy.grade': {'prefix':'Grd','digits':3},
    'code_policy.salary_element': {'prefix':'Elm','digits':3},
  };

  static const List<Map<String, String>> _codePolicyTypeDefinitions = [
    {'key':'brand_group','name':'مجموعات البراندات','en':'Brand groups','prefix':'Brg','digits':'2'},
    {'key':'payroll_run','name':'مسيرات الرواتب','en':'Payroll runs','prefix':'Prl','digits':'5'},
    {'key':'warehouse','name':'المخازن','en':'Warehouses','prefix':'Whs','digits':'5'},
    {'key':'unit','name':'وحدات الأصناف','en':'Item units','prefix':'UNT','digits':'3'},
    {'key':'payment_method','name':'طرق الدفع','en':'Payment methods','prefix':'PAY','digits':'4'},
    {'key':'shift','name':'ورديات العمل','en':'Work shifts','prefix':'Shf','digits':'5'},
    {'key':'commission_plan','name':'خطط العمولات','en':'Commission plans','prefix':'Com','digits':'5'},
    {'key':'sales_fulfillment','name':'أذون التجهيز والتسليم','en':'Sales fulfillment notes','prefix':'Ful','digits':'5'},
    {'key':'user_type','name':'أنواع المستخدمين','en':'User types','prefix':'Typ','digits':'2'},
    {'key':'permission_template','name':'قوالب الصلاحيات','en':'Permission templates','prefix':'Tpl','digits':'5'},
    {'key':'user_classification','name':'تصنيفات المستخدمين','en':'User classifications','prefix':'Cls','digits':'5'},
    {'key':'journal_entry','name':'القيود اليومية','en':'Journal entries','prefix':'Jrn','digits':'5'},
    {'key':'account','name':'الحسابات المالية','en':'Financial accounts','prefix':'Acc','digits':'5'},
    {'key':'cashbox','name':'الخزائن والحسابات البنكية','en':'Cashboxes and bank accounts','prefix':'Csh','digits':'5'},
    {'key':'cost_center','name':'مراكز التكلفة','en':'Cost centers','prefix':'Cst','digits':'5'},
    {'key':'price_list','name':'قوائم الأسعار','en':'Price lists','prefix':'Pli','digits':'5'},
    {'key':'sales_invoice','name':'فواتير البيع','en':'Sales invoices','prefix':'Siv','digits':'5'},
    {'key':'sales_order','name':'أوامر البيع','en':'Sales orders','prefix':'Sor','digits':'5'},
    {'key':'sales_delivery','name':'أذون تسليم المبيعات','en':'Sales delivery notes','prefix':'Dlv','digits':'5'},
    {'key':'sales_return','name':'مرتجعات المبيعات','en':'Sales returns','prefix':'Srt','digits':'5'},
    {'key':'quotation','name':'عروض الأسعار','en':'Quotations','prefix':'Qot','digits':'5'},
    {'key':'purchase_invoice','name':'فواتير الشراء','en':'Purchase invoices','prefix':'Piv','digits':'5'},
    {'key':'purchase_order','name':'أوامر الشراء','en':'Purchase orders','prefix':'Por','digits':'5'},
    {'key':'purchase_receipt','name':'إيصالات استلام المشتريات','en':'Purchase receipts','prefix':'Prr','digits':'5'},
    {'key':'purchase_return','name':'مرتجعات المشتريات','en':'Purchase returns','prefix':'Prt','digits':'5'},
    {'key':'cash_receipt','name':'سندات القبض','en':'Cash receipts','prefix':'Rcp','digits':'5'},
    {'key':'cash_payment','name':'سندات الصرف','en':'Cash payments','prefix':'Cpy','digits':'5'},
    {'key':'cash_transfer','name':'سندات التحويل','en':'Cash transfers','prefix':'Trf','digits':'5'},
    {'key':'cash_movement','name':'الحركات النقدية','en':'Cash movements','prefix':'Cmv','digits':'5'},
    {'key':'cash_order','name':'أوامر الخزينة','en':'Treasury orders','prefix':'Cso','digits':'5'},
    {'key':'checkbook','name':'دفاتر الشيكات','en':'Checkbooks','prefix':'Ckb','digits':'5'},
    {'key':'workspace_branch','name':'فروع النشاطات','en':'Activity branches','prefix':'Wbr','digits':'5'},
    {'key':'workspace_cash_movement','name':'حركات نقدية إدارة النشاط','en':'Workspace cash movements','prefix':'Wcm','digits':'5'},
    {'key':'workspace_customer','name':'عملاء إدارة النشاط','en':'Workspace customers','prefix':'Wcu','digits':'5'},
    {'key':'workspace_supplier','name':'موردو إدارة النشاط','en':'Workspace suppliers','prefix':'Wsu','digits':'5'},
    {'key':'workspace_department','name':'إدارات إدارة النشاط','en':'Workspace departments','prefix':'Wdp','digits':'5'},
    {'key':'workspace_employee','name':'موظفو إدارة النشاط','en':'Workspace employees','prefix':'Wem','digits':'5'},
    {'key':'workspace_warehouse','name':'مخازن النشاطات','en':'Activity warehouses','prefix':'Wwh','digits':'5'},
    {'key':'workspace_purchase','name':'مستندات شراء إدارة النشاط','en':'Workspace purchase documents','prefix':'Wpi','digits':'5'},
    {'key':'workspace_purchase_return','name':'مرتجعات شراء إدارة النشاط','en':'Workspace purchase returns','prefix':'Wpr','digits':'5'},
    {'key':'workspace_sale','name':'مستندات بيع إدارة النشاط','en':'Workspace sales documents','prefix':'Wsi','digits':'5'},
    {'key':'workspace_sale_return','name':'مرتجعات بيع إدارة النشاط','en':'Workspace sales returns','prefix':'Wsr','digits':'5'},
    {'key':'workspace_transfer','name':'تحويلات إدارة النشاط','en':'Workspace transfers','prefix':'Wtr','digits':'5'},
    {'key':'workspace_adjustment','name':'تسويات إدارة النشاط','en':'Workspace adjustments','prefix':'Wad','digits':'5'},
    {'key':'workspace_item_link','name':'ربط الأصناف بالنشاط','en':'Workspace item links','prefix':'Wil','digits':'5'},
    {'key':'fixed_asset','name':'الأصول الثابتة','en':'Fixed assets','prefix':'Ast','digits':'5'},
    {'key':'asset_category','name':'فئات الأصول','en':'Asset categories','prefix':'Aca','digits':'3'},
    {'key':'asset_depreciation_run','name':'عمليات إهلاك الأصول','en':'Asset depreciation runs','prefix':'Adr','digits':'5'},
    {'key':'asset_disposal','name':'استبعادات الأصول','en':'Asset disposals','prefix':'Adp','digits':'5'},
    {'key':'crm_activity','name':'أنشطة علاقات العملاء','en':'CRM activities','prefix':'Act','digits':'5'},
    {'key':'crm_lead','name':'العملاء المحتملون','en':'CRM leads','prefix':'Led','digits':'5'},
            {'key':'construction_project','name':'المشروعات','en':'Construction projects','prefix':'Cpj','digits':'5'},    {'key':'construction_material_request','name':'طلبات مواد المشروعات','en':'Construction material requests','prefix':'Cmr','digits':'5'},
    {'key':'construction_payment_certificate','name':'مستخلصات المشروعات','en':'Construction payment certificates','prefix':'Cpc','digits':'5'},
    {'key':'construction_site_report','name':'تقارير مواقع المشروعات','en':'Construction site reports','prefix':'Csr','digits':'5'},
    {'key':'construction_material_movement','name':'حركات مواد المشروعات','en':'Construction material movements','prefix':'Cmm','digits':'5'},
    {'key':'manufacturing_bom','name':'قوائم مكونات التصنيع','en':'Manufacturing bills of materials','prefix':'Mfb','digits':'5'},
    {'key':'manufacturing_work_center','name':'مراكز تشغيل التصنيع','en':'Manufacturing work centers','prefix':'Mwc','digits':'4'},
    {'key':'production_order','name':'أوامر الإنتاج','en':'Production orders','prefix':'Pdo','digits':'5'},
    {'key':'production_quality_check','name':'فحوص جودة الإنتاج','en':'Production quality checks','prefix':'Pqc','digits':'5'},
    {'key':'production_variance','name':'فروقات الإنتاج','en':'Production variances','prefix':'Pvr','digits':'5'},
    {'key':'service_ticket','name':'تذاكر الخدمة','en':'Service tickets','prefix':'Svt','digits':'5'},
    {'key':'service_visit','name':'زيارات الخدمة','en':'Service visits','prefix':'Svs','digits':'5'},
    {'key':'hr_contract','name':'عقود الموظفين','en':'Employee contracts','prefix':'Hct','digits':'5'},
    {'key':'hr_advance','name':'سلف الموظفين','en':'Employee advances','prefix':'Hav','digits':'5'},
    {'key':'hr_custody','name':'عهَد الموظفين','en':'Employee custodies','prefix':'Hcy','digits':'5'},
        {'key':'service_sla_policy','name':'سياسات مستوى الخدمة','en':'Service level policies','prefix':'Slp','digits':'4'},
    {'key':'business_suite_record','name':'سجلات إدارة الأنشطة','en':'Business suite records','prefix':'Bsr','digits':'5'},
  ];

  Map<String, dynamic> _codePolicyConfig(Map<String, dynamic> policy) {
    final key = (policy['key'] ?? '').toString();
    final defaults = _codePolicyDefaults[key] ?? (key == 'code_type.unit'
        ? const {'prefix':'UNT','digits':3,'inheritance':'يرث أرقام كود النشاط ثم يضاف 3 أرقام تسلسلية'}
        : const {'prefix':'Cod','digits':3});
    final rawValue = (policy['value'] ?? '').toString().trim();
    try {
      final parsed = jsonDecode(rawValue);
      if (parsed is Map) return {...defaults, ...Map<String, dynamic>.from(parsed)};
    } catch (_) {
      // Older policy rows store readable values such as "Com + 2 أرقام".
      final legacy = RegExp(r'^([A-Za-z]{3})\s*\+\s*(\d+)').firstMatch(rawValue);
      if (legacy != null) {
        return {
          ...defaults,
          'prefix': legacy.group(1)!,
          'digits': int.parse(legacy.group(2)!),
        };
      }
    }
    return Map<String, dynamic>.from(defaults);
  }
  TextEditingController _codePolicyController(Map<String, dynamic> policy, {required bool prefix}) {
    final key = (policy['key'] ?? '').toString();
    final config = _codePolicyConfig(policy);
    final value = (config[prefix ? 'prefix' : 'digits'] ?? (prefix ? 'Cod' : 3)).toString();
    final controllers = prefix ? _codePolicyPrefixControllers : _codePolicyDigitsControllers;
    return controllers.putIfAbsent(key, () => TextEditingController(text: value));
  }
  static const List<Map<String, String>> _codeParentLevels = [
    {'value':'country','label':'دولة'},
    {'value':'governorate','label':'محافظة'},
    {'value':'district','label':'حي/مركز'},
    {'value':'area','label':'منطقة/قرية'},
    {'value':'activity','label':'نشاط'},
  ];

  int _codeParentLevelDigits(String? level) {
    switch (level) {
      case 'country': return 2;
      case 'governorate': return 4;
      case 'district': return 6;
      case 'area': return 8;
      case 'activity': return 2;
      default: return 0;
    }
  }

  String _defaultCodeParentLevel(String key) {
    if (key == 'geo_code.governorate') return 'country';
    if (key == 'geo_code.district') return 'governorate';
    if (key == 'geo_code.area') return 'district';
    if (key == 'category_code.main' || key == 'code_type.unit') return 'activity';
    return 'none';
  }

  Widget _codeParentControls(
    Map<String, dynamic> config,
    void Function(String, dynamic) update, {
    required bool enabled,
  }) {
    final selected = (config['parent_level'] ?? 'none').toString();
    final inherit = config['inherit_parent_digits'] == true;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      const Text('يرتبط بـ', style: TextStyle(fontSize:9)),
      const SizedBox(width:4),
      SizedBox(width:112, height:30, child: DropdownButtonFormField<String>(
        value: selected == 'none' ? null : selected,
        isExpanded: true,
        decoration: const InputDecoration(
          hintText:'بدون مستوى سابق', isDense:true,
          contentPadding:EdgeInsets.symmetric(horizontal:5,vertical:4),
          border:OutlineInputBorder(),
        ),
        style: const TextStyle(fontSize:9,color:Colors.black87),
        items: _codeParentLevels.map((level) => DropdownMenuItem<String>(
          value:level['value'], child:Text(level['label']!, overflow:TextOverflow.ellipsis),
        )).toList(),
        onChanged: enabled ? (value) => update('parent_level', value ?? 'none') : null,
      )),
      const SizedBox(width:5),
      SizedBox(width:22,height:28,child:Checkbox(
        value:inherit && selected != 'none',
        onChanged:enabled && selected != 'none'
          ? (value) => update('inherit_parent_digits', value == true)
          : null,
        materialTapTargetSize:MaterialTapTargetSize.shrinkWrap,
        visualDensity:const VisualDensity(horizontal:-4,vertical:-4),
      )),
      const Text('وراثة الأرقام', style:TextStyle(fontSize:9)),
    ]);
  }

  Widget _codePolicyEditor(Map<String, dynamic> policy) {
    final config = _codePolicyConfig(policy);
    final prefix = (config['prefix'] ?? 'Cod').toString();
    final digits = int.tryParse((config['digits'] ?? 3).toString()) ?? 3;
    final locked = _codePolicyIsLocked((policy['key'] ?? '').toString());
    final policyKey = (policy['key'] ?? '').toString();
    config.putIfAbsent('parent_level', () => _defaultCodeParentLevel(policyKey));
    config.putIfAbsent('inherit_parent_digits', () => config['parent_level'] != 'none');
    final parentLevel = (config['parent_level'] ?? 'none').toString();
    final inheritedDigits = config['inherit_parent_digits'] == true
        ? _codeParentLevelDigits(parentLevel) : 0;
    final preview = (policyKey == 'code_type.unit' ? 'UNT' : prefix) +
        (inheritedDigits > 0 ? '01'.padLeft(inheritedDigits, '0') : '') +
        '1'.padLeft(digits.clamp(1, 12).toInt(), '0');
    void update(String field, dynamic value) {
      final next = _codePolicyConfig(policy)..[field] = value;
      policy['value'] = jsonEncode(next);
      setState(() {});
    }
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
      SizedBox(width:78,height:32,child:TextField(controller:_codePolicyController(policy,prefix:true),readOnly:!_isEditing || locked || policyKey == 'code_type.unit',textAlign:TextAlign.center,
        textAlignVertical:TextAlignVertical.center,maxLength:3,inputFormatters:[FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z]'))],style:const TextStyle(fontSize:10,fontWeight:FontWeight.w700),decoration:const InputDecoration(hintText:'ABC',counterText:'',isDense:true,constraints:BoxConstraints(minHeight:32,maxHeight:32),contentPadding:EdgeInsets.symmetric(horizontal:4,vertical:4),border:OutlineInputBorder()),onChanged:(v)=>update('prefix',v))),
      const SizedBox(width:5),
      SizedBox(width:58,height:32,child:TextField(controller:_codePolicyController(policy,prefix:false),readOnly:!_isEditing || locked,textAlign:TextAlign.center,
        textAlignVertical:TextAlignVertical.center,maxLength:2,keyboardType:TextInputType.number,inputFormatters:[FilteringTextInputFormatter.digitsOnly],style:const TextStyle(fontSize:10,fontWeight:FontWeight.w700),decoration:const InputDecoration(hintText:'3',counterText:'',isDense:true,constraints:BoxConstraints(minHeight:32,maxHeight:32),contentPadding:EdgeInsets.symmetric(horizontal:4,vertical:4),border:OutlineInputBorder()),onChanged:(v)=>update('digits',v))),
      const SizedBox(width:7),
      Expanded(child:Text(preview,textAlign:TextAlign.center,
        maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:11,fontWeight:FontWeight.w900,color:Color(0xFF3E007D)))),
      ]),
      const SizedBox(height:3),
      _codeParentControls(config, update, enabled:_isEditing && !locked && policyKey != 'code_type.unit'),
      if (policyKey == 'code_type.unit') const Text('وراثة أرقام كود النشاط إلزامية لوحدات الأصناف.', style: TextStyle(color: Color(0xFF3E007D), fontSize: 9, height: 1.2)),
      if (locked) const Text('لا يمكن التعديل بعد عمل أول كود', style: TextStyle(color: Colors.red, fontSize: 8, height: 1)),
    ]);
  }

  Map<String, dynamic> _geoCodeConfig(Map<String, dynamic> policy) {
    final key = (policy['key'] ?? '').toString();
    const defaults = <String, Map<String, dynamic>>{
      'geo_code.country': {'prefix': 'Con', 'digits': 2, 'parent_digits': 0, 'parent_level':'none', 'inherit_parent_digits':false},
      'geo_code.governorate': {'prefix': 'Gov', 'digits': 2, 'parent_digits': 2, 'parent_level':'country', 'inherit_parent_digits':true},
      'geo_code.district': {'prefix': 'Dis', 'digits': 2, 'parent_digits': 4, 'parent_level':'governorate', 'inherit_parent_digits':true},
      'geo_code.area': {'prefix': 'Rig', 'digits': 2, 'parent_digits': 6, 'parent_level':'district', 'inherit_parent_digits':true},
      'category_code.main': {'prefix': 'Cat', 'digits': 2, 'parent_digits': 2, 'parent_level':'activity', 'inherit_parent_digits':true},
      'category_code.sub': {'prefix': 'Cat', 'digits': 2, 'parent_digits': 4, 'parent_level':'activity', 'inherit_parent_digits':true},
      'category_code.secondary': {'prefix': 'Cat', 'digits': 2, 'parent_digits': 6, 'parent_level':'activity', 'inherit_parent_digits':true},
      'brand_code': {'prefix': 'Bra', 'digits': 4, 'parent_digits': 0, 'parent_level':'none', 'inherit_parent_digits':false},
    };
    final fallback = defaults[key] ?? defaults['geo_code.country']!;
    try {
      final parsed = jsonDecode((policy['value'] ?? '{}').toString());
      if (parsed is Map) {
        final config = <String, dynamic>{...fallback, ...Map<String, dynamic>.from(parsed)};
        if (key.startsWith('category_code.') &&
            (config['prefix'] ?? '').toString().trim().isEmpty) {
          config['prefix'] = 'Cat';
        }
        return config;
      }
    } catch (_) {}
    return <String, dynamic>{...fallback};
  }

  Map<String, dynamic> _customerCodeConfig(Map<String, dynamic> policy) {
    try {
      final parsed = jsonDecode((policy['value'] ?? '{}').toString());
      if (parsed is Map) return Map<String, dynamic>.from(parsed);
    } catch (_) {}
    return {'prefix':'Cus','geo_digits':8,'serial_digits':4,'required':true,'apply_to_all':true};
  }

  Widget _customerCodeEditor(Map<String, dynamic> policy) {
    final config = _customerCodeConfig(policy);
    final prefix = (config['prefix'] ?? 'Cus').toString();
    final serialDigits = int.tryParse((config['serial_digits'] ?? 4).toString()) ?? 4;
    final locked = _codePolicyIsLocked('customer_code');
    void update(String key, dynamic value) {
      final next = _customerCodeConfig(policy)..[key] = value;
      next['required'] = true;
      next['apply_to_all'] = true;
      // Customer code inherits the eight-digit geographic code.
      next['geo_digits'] = 8;
      policy['value'] = jsonEncode(next);
      setState(() {});
    }
    final safeSerialDigits = serialDigits.clamp(1, 12).toInt();
    final preview = prefix + List.filled(8, '0').join() +
        '1'.padLeft(safeSerialDigits, '0');
    return Column(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(width:300,height:32,child:Row(children:[
      SizedBox(width:66,height:32,child:TextFormField(
        key:ValueKey('customer-code-prefix-$prefix'),
        initialValue:prefix,readOnly:!_isEditing || locked,maxLength:10,
        textAlign:TextAlign.center,
        textAlignVertical:TextAlignVertical.center,
        style:const TextStyle(fontSize:10,fontWeight:FontWeight.w700),
        inputFormatters:[FilteringTextInputFormatter.allow(RegExp('[a-zA-Z]'))],
        decoration:const InputDecoration(
          counterText:'',isDense:true,
          constraints:BoxConstraints(minHeight:32,maxHeight:32),
          contentPadding:EdgeInsets.symmetric(horizontal:3,vertical:4),
          border:OutlineInputBorder(),
        ),
        onChanged:(v)=>update('prefix',v),
      )),
      const SizedBox(width:4),
      SizedBox(width:48,height:32,child:TextFormField(
        key:ValueKey('customer-code-serial-$serialDigits'),
        initialValue:serialDigits.toString(),readOnly:!_isEditing || locked,maxLength:2,
        textAlign:TextAlign.center,
        textAlignVertical:TextAlignVertical.center,
        style:const TextStyle(fontSize:10,fontWeight:FontWeight.w700),
        keyboardType:TextInputType.number,
        inputFormatters:[FilteringTextInputFormatter.digitsOnly],
        decoration:const InputDecoration(
          counterText:'',isDense:true,
          constraints:BoxConstraints(minHeight:32,maxHeight:32),
          contentPadding:EdgeInsets.symmetric(horizontal:3,vertical:4),
          border:OutlineInputBorder(),
        ),
        onChanged:(v){
          final n=int.tryParse(v);
          if(n!=null&&n>=1&&n<=12)update('serial_digits',n);
        },
      )),
      const SizedBox(width:5),
      Expanded(child:Text(preview,textAlign:TextAlign.center,
        maxLines:1,overflow:TextOverflow.ellipsis,
        style:const TextStyle(fontSize:10,fontWeight:FontWeight.w900,
          color:Color(0xFF3E007D)))),
      ])),
      if (locked) const Text('لا يمكن التعديل بعد عمل أول كود', style: TextStyle(color: Colors.red, fontSize: 8, height: 1)),
    ]);
  }

  Map<String, dynamic> _itemCodeConfig(Map<String, dynamic> policy) {
    try {
      final parsed = jsonDecode((policy['value'] ?? '{}').toString());
      if (parsed is Map) return Map<String, dynamic>.from(parsed);
    } catch (_) {}
    return {'prefix':'Itm','category_digits':8,'brand_digits':4,'serial_digits':3};
  }

  Widget _itemCodeEditor(Map<String, dynamic> policy) {
    final config = _itemCodeConfig(policy);
    final prefix = (config['prefix'] ?? 'Itm').toString();
    final serialDigits = int.tryParse((config['serial_digits'] ?? 3).toString()) ?? 3;
    final locked = _codePolicyIsLocked('item_code');
    void update(String field, dynamic value) {
      final next = _itemCodeConfig(policy)..[field] = value;
      next['category_digits'] = 8;
      policy['value'] = jsonEncode(next);
      setState(() {});
    }
    // The eight digits (activity + three category levels) are inherited from the secondary category;
    // only the serial length is displayed as an editable-policy value.
    const inheritedCategoryCode = '01010101';
    final preview = '$prefix$inheritedCategoryCode${'1'.padLeft(2, '0')}${'1'.padLeft(serialDigits.clamp(1, 8).toInt(), '0')}';
    return Column(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(width:300,height:32,child:Row(children:[
      SizedBox(width:66,height:32,child:TextFormField(
        key:ValueKey('item-code-prefix-$prefix'),initialValue:prefix,readOnly:!_isEditing || locked,textAlign:TextAlign.center,
        textAlignVertical:TextAlignVertical.center,maxLength:3,
        inputFormatters:[FilteringTextInputFormatter.allow(RegExp('[a-zA-Z]'))],
        onChanged:(v)=>update('prefix',v),
        decoration:const InputDecoration(counterText:'',isDense:true,constraints:BoxConstraints(minHeight:32,maxHeight:32),contentPadding:EdgeInsets.symmetric(horizontal:3,vertical:4),border:OutlineInputBorder()),
        style:const TextStyle(fontSize:10,fontWeight:FontWeight.w700),
      )),
      const SizedBox(width:4),
      SizedBox(width:48,height:32,child:TextFormField(
        key:ValueKey('item-code-serial-$serialDigits'),initialValue:serialDigits.toString(),readOnly:!_isEditing || locked,textAlign:TextAlign.center,
        textAlignVertical:TextAlignVertical.center,maxLength:2,
        keyboardType:TextInputType.number,inputFormatters:[FilteringTextInputFormatter.digitsOnly],
        onChanged:(v){final n=int.tryParse(v);if(n!=null&&n>=1&&n<=12)update('serial_digits',n);},
        decoration:const InputDecoration(counterText:'',isDense:true,constraints:BoxConstraints(minHeight:32,maxHeight:32),contentPadding:EdgeInsets.symmetric(horizontal:3,vertical:4),border:OutlineInputBorder()),
        style:const TextStyle(fontSize:10,fontWeight:FontWeight.w700),
      )),
      const SizedBox(width:5),
      Expanded(child:Text(preview,textAlign:TextAlign.center,
        maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:10,fontWeight:FontWeight.w900,color:Color(0xFF3E007D)))),
      ])),
      if (locked) const Text('لا يمكن التعديل بعد عمل أول كود', style: TextStyle(color: Colors.red, fontSize: 8, height: 1)),
    ]);
  }

  TextEditingController _geoCodePrefixController(Map<String, dynamic> policy) {
    final key = (policy['key'] ?? '').toString();
    final prefix = (_geoCodeConfig(policy)['prefix'] ?? '').toString();
    return _geoCodePrefixControllers.putIfAbsent(
      key,
      () => TextEditingController(text: prefix),
    );
  }

  Widget _geoCodeEditor(Map<String, dynamic> policy) {
    final config = _geoCodeConfig(policy);
    final prefix = (config['prefix'] ?? '').toString();
    final key = (policy['key'] ?? '').toString();
    final digits = int.tryParse((config['digits'] ?? (key == 'brand_code' ? 4 : 2)).toString()) ?? (key == 'brand_code' ? 4 : 2);
    config.putIfAbsent('parent_level', () => _defaultCodeParentLevel(key));
    config.putIfAbsent('inherit_parent_digits', () => key != 'geo_code.country' && key != 'brand_code');
    final parentLevel = (config['parent_level'] ?? 'none').toString();
    final parentDigits = config['inherit_parent_digits'] == true
        ? _codeParentLevelDigits(parentLevel) : 0;
    final previewDigits = key == 'brand_code'
        ? '0001'
        : '01'.padLeft(parentDigits, '0') + '1'.padLeft(digits.clamp(1, 12).toInt(), '0');
    void update(String key, dynamic value) {
      final next = _geoCodeConfig(policy)..[key] = value;
      if (key == 'parent_level' && next['inherit_parent_digits'] == true) {
        next['parent_digits'] = _codeParentLevelDigits(value?.toString());
      }
      if (key == 'inherit_parent_digits') {
        next['parent_digits'] = value == true
            ? _codeParentLevelDigits((next['parent_level'] ?? 'none').toString()) : 0;
      }
      policy['value'] = jsonEncode(next);
      setState(() {});
    }
    return Column(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(width:300,height:32,child:Row(children:[
      SizedBox(width:66,height:32,child:TextFormField(
        key:ValueKey('geo-prefix-${policy['key']}'),controller:_geoCodePrefixController(policy),
        readOnly:!_isEditing || key.startsWith('category_code.'),
        textAlign:TextAlign.center,
        textAlignVertical:TextAlignVertical.center,maxLength:3,
        inputFormatters:[FilteringTextInputFormatter.allow(RegExp('[a-zA-Z]'))],
        style:const TextStyle(fontSize:10,fontWeight:FontWeight.w700),
        decoration:const InputDecoration(counterText:'',isDense:true,constraints:BoxConstraints(minHeight:32,maxHeight:32),contentPadding:EdgeInsets.symmetric(horizontal:3,vertical:4),border:OutlineInputBorder()),
        onChanged:(v)=>update('prefix',v.toUpperCase()),
      )),
      const SizedBox(width:4),
      SizedBox(width:48,height:32,child:TextFormField(
        key:ValueKey('geo-digits-${policy['key']}-$digits'),initialValue:digits.toString(),
        readOnly:true,
        textAlign:TextAlign.center,
        textAlignVertical:TextAlignVertical.center,maxLength:2,keyboardType:TextInputType.number,
        inputFormatters:[FilteringTextInputFormatter.digitsOnly],        style:const TextStyle(fontSize:10,fontWeight:FontWeight.w700),
        decoration:const InputDecoration(counterText:'',isDense:true,constraints:BoxConstraints(minHeight:32,maxHeight:32),contentPadding:EdgeInsets.symmetric(horizontal:3,vertical:4),border:OutlineInputBorder()),
        onChanged:(v){final n=int.tryParse(v);if(n!=null&&n>=1&&n<=2)update('digits',n);},
      )),      const SizedBox(width:5),
      Expanded(child:Text('$prefix$previewDigits',textAlign:TextAlign.center,
        maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:10,fontWeight:FontWeight.w900,color:Color(0xFF3E007D)))),
      ])),
      const SizedBox(height:3),
      _codeParentControls(config, update, enabled:_isEditing && !_codePolicyIsLocked(key) && key != 'geo_code.country' && key != 'brand_code'),
    ]);
  }
  Future<void> _previewCurrentTab() async {
    final current = values.values.where((p) => tabs[tab] == 'الكل' || p['category'] == tabs[tab]).toList();
    await showDialog<void>(      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('معاينة ${tabs[tab]}'),
        content: SizedBox(
          width: 520,
          child: current.isEmpty
              ? const Text('المعاينة التفصيلية متاحة من محتوى التبويب الحالي.')
              : ListView(
                  shrinkWrap: true,
                  children: current.map((p) => ListTile(
                    dense: true,
                    title: Text((p['ar'] ?? '').toString()),
                    subtitle: Text('القيمة: ${(p['value'] ?? '—').toString()}'),
                    trailing: Icon(p['enabled'] == true ? Icons.check_circle : Icons.remove_circle_outline,
                      color: p['enabled'] == true ? Colors.green : Colors.grey),
                  )).toList(),
                ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إغلاق'))],
      ),
    );
  }

  Future<List<List<String>>> _currentExportRows() async {
    final current = values.values
        .where((p) => tabs[tab] == 'الكل' || p['category'] == tabs[tab])
        .toList();
    current.sort((a, b) {
      final aCode = _programPolicyCode((a['key'] ?? '').toString());
      final bCode = _programPolicyCode((b['key'] ?? '').toString());
      if (aCode.isEmpty) return bCode.isEmpty ? 0 : 1;
      if (bCode.isEmpty) return -1;
      return aCode.compareTo(bCode);
    });

    String zeros(int count) => List.filled(count > 0 ? count : 0, '0').join();

    String codePrefix(Map<String, dynamic> policy) {
      final key = (policy['key'] ?? '').toString();
      if (key == 'customer_code') {
        return (_customerCodeConfig(policy)['prefix'] ?? 'Cus').toString();
      }
      if (key == 'item_code') {
        return (_itemCodeConfig(policy)['prefix'] ?? 'Itm').toString();
      }
      if (key.startsWith('geo_code.') || key.startsWith('category_code.') || key == 'brand_code') {
        return (_geoCodeConfig(policy)['prefix'] ?? 'Cod').toString();
      }
      if (key.startsWith('code_policy.') || key.startsWith('code_type.')) {
        return (_codePolicyConfig(policy)['prefix'] ?? 'Cod').toString();
      }
      return '';
    }

    String codeStructure(Map<String, dynamic> policy) {
      final key = (policy['key'] ?? '').toString();
      if (key == 'customer_code') {
        final config = _customerCodeConfig(policy);
        final geo = int.tryParse((config['geo_digits'] ?? 8).toString()) ?? 8;
        final serial = int.tryParse((config['serial_digits'] ?? 4).toString()) ?? 4;
        return '$geo أرقام جغرافية + $serial أرقام تسلسلية';
      }
      if (key == 'item_code') {
        final config = _itemCodeConfig(policy);
        final categories = int.tryParse((config['category_digits'] ?? 8).toString()) ?? 8;
        final brand = int.tryParse((config['brand_digits'] ?? 4).toString()) ?? 4;
        final serial = int.tryParse((config['serial_digits'] ?? 3).toString()) ?? 3;
        return '$categories أرقام فئات + $brand للبراند + $serial للتسلسل';
      }
      if (key == 'code_type.unit') return 'يرث أرقام كود النشاط بعد UNT + 3 أرقام تسلسلية';
      if (key == 'category_code.main') return 'يرث رقمَي كود النشاط + رقمَي تسلسل للفئة الرئيسية';
      if (key == 'category_code.sub') return 'يرث كود الفئة الرئيسية كاملًا + رقمَي تسلسل';
      if (key == 'category_code.secondary') return 'يرث كود الفئة الفرعية كاملًا + رقمَي تسلسل';
      if (key.startsWith('geo_code.') || key == 'brand_code') {
        final config = _geoCodeConfig(policy);
        final own = int.tryParse((config['digits'] ?? (key == 'brand_code' ? 4 : 2)).toString()) ?? (key == 'brand_code' ? 4 : 2);
        final parent = int.tryParse((config['parent_digits'] ?? 0).toString()) ?? 0;
        return parent > 0 ? '$parent أرقام موروثة + $own أرقام' : '$own أرقام';
      }
      if (key.startsWith('code_policy.') || key.startsWith('code_type.')) {
        final config = _codePolicyConfig(policy);
        final inheritance = (config['inheritance'] ?? '').toString().trim();
        if (inheritance.isNotEmpty) return inheritance;
        final digits = int.tryParse((config['digits'] ?? 3).toString()) ?? 3;
        return '$digits أرقام تسلسلية';
      }
      return (policy['value'] ?? '').toString();
    }

    String codeExample(Map<String, dynamic> policy) {
      final key = (policy['key'] ?? '').toString();
      final prefix = codePrefix(policy);
      if (key == 'customer_code') {
        final config = _customerCodeConfig(policy);
        final geo = int.tryParse((config['geo_digits'] ?? 8).toString()) ?? 8;
        final serial = int.tryParse((config['serial_digits'] ?? 4).toString()) ?? 4;
        return '$prefix${zeros(geo)}${zeros(serial > 0 ? serial - 1 : 0)}1';
      }
      if (key == 'item_code') {
        final config = _itemCodeConfig(policy);
        final categories = int.tryParse((config['category_digits'] ?? 8).toString()) ?? 8;
        final brand = int.tryParse((config['brand_digits'] ?? 4).toString()) ?? 4;
        final serial = int.tryParse((config['serial_digits'] ?? 3).toString()) ?? 3;
        return '$prefix${zeros(categories)}${zeros(brand)}${zeros(serial > 0 ? serial - 1 : 0)}1';
      }
      if (key.startsWith('category_code.')) {
        final config = _geoCodeConfig(policy);
        final parent = int.tryParse((config['parent_digits'] ?? 2).toString()) ?? 2;
        final own = int.tryParse((config['digits'] ?? 2).toString()) ?? 2;
        final segments = List.filled((parent ~/ 2), '01')..add('01'.padLeft(own, '0'));
        return '${config['prefix'] ?? 'Cat'}${segments.join()}';
      }
      if (key.startsWith('geo_code.') || key == 'brand_code') {
        final config = _geoCodeConfig(policy);
        final own = int.tryParse((config['digits'] ?? (key == 'brand_code' ? 4 : 2)).toString()) ?? (key == 'brand_code' ? 4 : 2);
        final parent = int.tryParse((config['parent_digits'] ?? 0).toString()) ?? 0;
        return '$prefix${zeros(parent + (own > 0 ? own - 1 : 0))}1';
      }
      if (key == 'code_policy.storage_location') return '${prefix}001CAI001';
      if (key == 'code_policy.section') return '${prefix}001001';
      if (key == 'code_type.unit') return 'UNT01${zeros(2)}1';
      if (key.startsWith('code_policy.') || key.startsWith('code_type.')) {
        final config = _codePolicyConfig(policy);
        final digits = int.tryParse((config['digits'] ?? 3).toString()) ?? 3;
        if (key == 'code_policy.user') return '${prefix}01${zeros(4)}1';
        return '$prefix${zeros(digits > 0 ? digits - 1 : 0)}1';
      }
      return (policy['value'] ?? '').toString();
    }

    final rows = <List<String>>[];
    if (tab == 2) {
      rows.add(['م', 'كود السياسة', 'اسم السياسة', 'البادئة', 'التركيب / عدد الخانات', 'مثال', 'مفعلة', 'على الكل', 'عدد المستخدمين']);
      for (var i = 0; i < current.length; i++) {
        final policy = current[i];
        final key = (policy['key'] ?? '').toString();
        rows.add([
          (i + 1).toString(),
          _programPolicyCode(key),
          (policy['ar'] ?? '').toString(),
          codePrefix(policy),
          codeStructure(policy),
          codeExample(policy),
          policy['enabled'] == true ? 'نعم' : 'لا',
          policy['all'] == true ? 'نعم' : 'لا',
          ((policy['user_ids'] as List?)?.length ?? 0).toString(),
        ]);
      }
    } else {
      rows.add(['م', 'كود السياسة', 'اسم السياسة', 'القيمة', 'مفعلة', 'على الكل', 'عدد المستخدمين']);
      for (var i = 0; i < current.length; i++) {
        final policy = current[i];
        final key = (policy['key'] ?? '').toString();
        final value = key == 'visual_identity.program_name'
            ? _programNameController.text
            : key == 'visual_identity.logo'
                ? (_programLogoBase64 == null ? 'غير محدد' : 'تم تحديد شعار')
                : key == 'code_generation_registry'
                    ? 'إعدادات التكويد المركزي'
                    : (key.startsWith('code_policy.') ||
                       key.startsWith('code_type.') ||
                       key == 'customer_code' ||
                       key == 'item_code' ||
                       key.startsWith('geo_code.') ||
                       key.startsWith('category_code.') ||
                       key == 'brand_code')
                        ? codeExample(policy)
                        : (policy['value'] ?? '').toString();
        rows.add([
          (i + 1).toString(),
          _programPolicyCode(key),
          (policy['ar'] ?? '').toString(),
          value,
          policy['enabled'] == true ? 'نعم' : 'لا',
          policy['all'] == true ? 'نعم' : 'لا',
          ((policy['user_ids'] as List?)?.length ?? 0).toString(),
        ]);
      }
    }

    if (rows.length <= 1) throw StateError('لا توجد بيانات في التبويب الحالي للتصدير.');
    return rows;
  }

  Future<void> _exportCurrentExcel() async {
    try {
      final rows = await _currentExportRows();
      final workbook = excel.Excel.createExcel();
      final sheet = workbook['سياسات البرنامج'];
      for (final row in rows) {
        sheet.appendRow(row.map<excel.CellValue?>((value) => excel.TextCellValue(value)).toList());
      }
      final bytes = workbook.encode();
      if (bytes == null || bytes.isEmpty) throw StateError('تعذر إنشاء ملف Excel.');
      await FileSaver.instance.saveFile(
        name: 'Silsila_Program_Policies',
        bytes: Uint8List.fromList(bytes),
        fileExtension: 'xlsx',
        mimeType: MimeType.microsoftExcel,
      );
      if (mounted) ErpCenterToast.show(context, 'تم تصدير ملف Excel بنجاح.');
    } catch (e) {
      if (mounted) ErpCenterToast.show(context, 'تعذر تصدير Excel: $e', isError: true, duration: const Duration(seconds: 3));
      rethrow;
    }
  }
  Future<Uint8List> _buildCurrentPdf() async {
    final rows = await _currentExportRows();
    final font = pw.Font.ttf(await rootBundle.load('assets/fonts/Tajawal.ttf'));
    final pdf = pw.Document();    pdf.addPage(pw.MultiPage(header: ErpPrintSupport.header, footer: ErpPrintSupport.footer, textDirection: pw.TextDirection.rtl, 
      theme: pw.ThemeData.withFont(base: font, bold: font),
      build: (_) => [
        ErpPrintSupport.text('Silsila • ${tabs[tab]}', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 10),        pw.TableHelper.fromTextArray(headers: rows.first, data: ErpPrintSupport.normalizeTable(rows.skip(1).toList())),
      ],
    ));
    return Uint8List.fromList(await pdf.save());
  }
  Future<void> _printCurrentPolicies() async {
    try {
      final bytes = await _buildCurrentPdf();
      final printed = await Printing.layoutPdf(onLayout: (_) async => bytes);
      if (printed && mounted) {
        ErpCenterToast.show(context, 'تم إرسال المستند إلى الطباعة.');
      }
    } catch (e) {
      if (mounted) ErpCenterToast.show(context, 'تعذرت الطباعة: $e', isError: true);
      rethrow;
    }
  }

  Future<void> _exportCurrentPdf() async {
    try {
      final bytes = await _buildCurrentPdf();
      await FileSaver.instance.saveFile(
        name: 'Silsila_Program_Policies',
        bytes: bytes,
        fileExtension: 'pdf',
        mimeType: MimeType.pdf,
      );
      if (mounted) ErpCenterToast.show(context, 'تم تصدير PDF بنجاح.');
    } catch (e) {
      if (mounted) ErpCenterToast.show(context, 'تعذر تصدير PDF: $e', isError: true, duration: const Duration(seconds: 3));
      rethrow;
    }
  }

  Future<void> _pickUsers(Map<String,dynamic> p) async {
    final chosen=<String>{...List<String>.from(p['user_ids'] as List)};
    final result=await showDialog<Set<String>>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,ds)=>AlertDialog(title:const Text('تحديد المستخدمين — F1'),content:SizedBox(width:480,child:Column(mainAxisSize:MainAxisSize.min,children:[Align(alignment:Alignment.centerRight,child:TextButton(onPressed:()=>ds(() { if(chosen.length==users.length){chosen.clear();}else{chosen.addAll(users.map((u)=>(u['id']??'').toString()));} }),child:const Text('تحديد الكل / إلغاء تحديد الكل'))),Flexible(child:ListView(shrinkWrap:true,children:users.map((u){final id=(u['id']??'').toString();final name=(u['name_ar']??u['user_code']??id).toString();return CheckboxListTile(dense:true,value:chosen.contains(id),title:Text(name),onChanged:(v)=>ds(() { if(v==true){chosen.add(id);}else{chosen.remove(id);} }));}).toList()))])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(ctx,chosen),child:const Text('حفظ'))])));
    if(result!=null&&mounted)setState(() { p['user_ids']=result.toList(); p['all']=false; });
  }

  static const List<String> _appearancePolicyKeys = [
    'appearance.theme_preset',
    'appearance.dark_mode',
    'appearance.language',
    'appearance.header_background',
    'appearance.screen_background',
    'appearance.header_text',
    'appearance.main_heading',
    'appearance.subheading_1',
    'appearance.subheading_2',
    'appearance.subheading_3',
    'appearance.body_text',
  ];

  Map<String, dynamic> _fontStyle(Map<String, dynamic> policy) {
    try {
      final parsed = jsonDecode((policy['value'] ?? '{}').toString());
      if (parsed is Map) return Map<String, dynamic>.from(parsed);
    } catch (_) {}
    return {'font': 'Tajawal', 'size': 10, 'bold': false, 'color': '#3E007D'};
  }

  Color _appearanceColor(String value) {
    final hex = value.trim().replaceFirst('#', '');
    try {
      return Color(int.parse(hex.length == 6 ? 'FF$hex' : hex, radix: 16));
    } catch (_) {
      return const Color(0xFFBDBDBD);
    }
  }

  Future<void> _chooseAppearanceColor(Map<String, dynamic> policy, {bool fontStyle = false}) async {
    final initial = fontStyle
        ? (_fontStyle(policy)['color'] ?? '#3E007D').toString()
        : (policy['value'] ?? '#FFFFFF').toString();
    final initialColor = _appearanceColor(initial);
    final initialHsv = HSVColor.fromColor(initialColor);
    final selected = await showDialog<Color>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) {
        HSVColor hsv = initialHsv;
        String hex = '#${initialColor.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
        Color current = initialColor;
        void update(HSVColor next) {
          hsv = next; current = hsv.toColor();
          hex = '#${current.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
          refresh(() {});
        }
        return AlertDialog(
          title: const Text('لوحة اختيار الألوان الكاملة'),
          content: SizedBox(width: 420, child: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: 170, child: Row(children: [
                SizedBox(width: 48, child: RotatedBox(quarterTurns: 3, child: Slider(
                  value: hsv.hue, min: 0, max: 360, activeColor: current,
                  onChanged: (v) => update(hsv.withHue(v)),
                ))),
                Expanded(child: LayoutBuilder(builder: (context, constraints) => GestureDetector(
                  onPanDown: (d) => update(hsv.withSaturation((d.localPosition.dx / constraints.maxWidth).clamp(0.0,1.0)).withValue((1-d.localPosition.dy / constraints.maxHeight).clamp(0.0,1.0))),
                  onPanUpdate: (d) => update(hsv.withSaturation((d.localPosition.dx / constraints.maxWidth).clamp(0.0,1.0)).withValue((1-d.localPosition.dy / constraints.maxHeight).clamp(0.0,1.0))),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.black26),
                      gradient: LinearGradient(colors: [HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor(), Colors.white]),
                    ),
                    child: DecoratedBox(decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.black]),
                    )),
                  ),
                ))),
              ])),
              const SizedBox(height: 8),
              Text('درجة اللون الحالية: $hex', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Row(children: [
                Container(width: 42, height: 34, decoration: BoxDecoration(color: current, borderRadius: BorderRadius.circular(7), border: Border.all(color: Colors.black26))),
                const SizedBox(width: 8),
                Expanded(child: TextFormField(
      textAlignVertical: TextAlignVertical.center,                  initialValue: hex, textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'كود HEX', hintText: '#3E007D'),
                  onChanged: (v) {
                    final normalized = v.startsWith('#') ? v : '#$v';
                    if (RegExp(r'^#(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$').hasMatch(normalized)) {
                      current = _appearanceColor(normalized); hsv = HSVColor.fromColor(current); hex = normalized.toUpperCase(); refresh(() {});
                    }
                  },
                )),
              ]),
              const SizedBox(height: 6),
              Slider(value: hsv.saturation, onChanged: (v) => update(hsv.withSaturation(v))),
              Slider(value: hsv.value, onChanged: (v) => update(hsv.withValue(v))),
            ],
          ))),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, current), child: const Text('اعتماد اللون')),
          ],
        );
      }),
    );
    if (selected == null || !mounted) return;
    final hex = '#${selected.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
    setState(() {
      if (fontStyle) {
        final style = _fontStyle(policy)..['color'] = hex;
        policy['value'] = jsonEncode(style);
      } else { policy['value'] = hex; }
      _appearanceColorController(policy, fontStyle: fontStyle).text = hex;
    });
  }

  TextEditingController _appearanceSizeController(Map<String, dynamic> policy) {
    final key = (policy['key'] ?? '').toString();
    final value = (_fontStyle(policy)['size'] ?? 10).toString();
    final controller = _appearanceSizeControllers.putIfAbsent(key, () => TextEditingController(text: value));
    if (controller.text != value) {
      controller.value = TextEditingValue(text: value, selection: TextSelection.collapsed(offset: value.length));
    }
    return controller;
  }

  TextEditingController _appearanceColorController(Map<String, dynamic> policy, {bool fontStyle = false}) {
    final key = (policy['key'] ?? '').toString();
    final value = fontStyle ? (_fontStyle(policy)['color'] ?? '#3E007D').toString() : (policy['value'] ?? '#FFFFFF').toString();
    final controller = _appearanceColorControllers.putIfAbsent(key, () => TextEditingController(text: value));
    if (controller.text != value) {
      controller.value = TextEditingValue(text: value, selection: TextSelection.collapsed(offset: value.length));
    }
    return controller;
  }

  Widget _appearanceColorEditor(Map<String, dynamic> policy, {bool fontStyle = false, double width = 150}) {
    final style = fontStyle ? _fontStyle(policy) : <String, dynamic>{};
    final value = (fontStyle ? style['color'] : policy['value'] ?? '#FFFFFF').toString();
    return SizedBox(width: width, height: 40, child: Row(children: [
      SizedBox(width: width - 66, height: 40, child: TextField(
      textAlignVertical: TextAlignVertical.center,
        controller: _appearanceColorController(policy, fontStyle: fontStyle),
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 9),
        decoration: const InputDecoration(isDense: true, constraints: BoxConstraints(minHeight: 32, maxHeight: 32), contentPadding: EdgeInsets.symmetric(horizontal: 2, vertical: 4), border: OutlineInputBorder()),
        onChanged: (v) => setState(() {
          if (fontStyle) {
            final next = _fontStyle(policy)..['color'] = v;
            policy['value'] = jsonEncode(next);
          } else {
            policy['value'] = v;
          }
        }),
      )),
      const SizedBox(width: 3),
      SizedBox(width: 22, height: 40, child: IconButton(
        padding: EdgeInsets.zero, visualDensity: VisualDensity.compact, tooltip: 'لوحة الألوان',
        onPressed: () => _chooseAppearanceColor(policy, fontStyle: fontStyle),
        icon: const Icon(Icons.palette_outlined, size: 17),
      )),
      const SizedBox(width: 3),
      Container(width: 4, height: 4, decoration: BoxDecoration(
        color: _appearanceColor(value), shape: BoxShape.circle, border: Border.all(color: Colors.black26),
      )),
    ]));
  }

  Widget _appearanceFontStyleEditor(Map<String, dynamic> policy) {
    final style = _fontStyle(policy);
    final font = (style['font'] ?? 'Tajawal').toString();
    final bold = style['bold'] == true;
    return SizedBox(height: 40, child: Row(children: [
      SizedBox(width: 106, height: 40, child: DropdownButtonFormField<String>(
        value: _registeredFonts.contains(font) ? font : (_registeredFonts.isEmpty ? null : _registeredFonts.first),
        isExpanded: true, isDense: true, itemHeight: 48, menuMaxHeight: 240,
        decoration: const InputDecoration(isDense: true, constraints: BoxConstraints(minHeight: 32, maxHeight: 32), contentPadding: EdgeInsets.symmetric(horizontal: 3, vertical: 4), border: OutlineInputBorder()),
        items: _registeredFonts.map((family) => DropdownMenuItem(value: family, child: Text(family, style: const TextStyle(fontSize: 9), overflow: TextOverflow.ellipsis))).toList(),
        onChanged: (v) { if (v != null) setState(() { final next = _fontStyle(policy)..['font'] = v; policy['value'] = jsonEncode(next); }); },
      )),
      const SizedBox(width: 3),
      SizedBox(width: 53, height: 40, child: TextField(
      textAlignVertical: TextAlignVertical.center,
        controller: _appearanceSizeController(policy), textAlign: TextAlign.center, keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: const TextStyle(fontSize: 9),
        decoration: const InputDecoration(isDense: true, constraints: BoxConstraints(minHeight: 32, maxHeight: 32), contentPadding: EdgeInsets.symmetric(horizontal: 2, vertical: 4), border: OutlineInputBorder()),
        onChanged: (v) => setState(() { final next = _fontStyle(policy)..['size'] = v; policy['value'] = jsonEncode(next); }),
      )),
      const SizedBox(width: 2),
      SizedBox(width: 32, height: 40, child: Tooltip(message: 'سميك', child: Checkbox(
        value: bold, onChanged: (v) => setState(() { final next = _fontStyle(policy)..['bold'] = v == true; policy['value'] = jsonEncode(next); }),
        visualDensity: const VisualDensity(horizontal: -4, vertical: -4), materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ))),
      const SizedBox(width: 3),
      _appearanceColorEditor(policy, fontStyle: true, width: 100),
    ]));  }

  Widget _buildFontsColorsGrid() {
    final rows = _appearancePolicyKeys.map((key) => values[key]).whereType<Map<String, dynamic>>().toList();
    Widget headerCell(String label, double width) => SizedBox(width: width, child: Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)));
    Widget header = Card(
      margin: const EdgeInsets.symmetric(vertical: 1, horizontal: 1), elevation: 0, color: const Color(0xFFF5EFFB),      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3), child: SizedBox(width: 1200, child: Row(children: [
        headerCell('م',34), const SizedBox(width:8), headerCell('كود السياسة',82), const SizedBox(width:8),
        headerCell('بيانات السياسة',225), const SizedBox(width:8), headerCell('القيمة / الاختيار',300), const SizedBox(width:4),
        headerCell('تفعيل',50), const SizedBox(width:4), headerCell('الكل',62), const SizedBox(width:4),
        headerCell('اختيار',44), const SizedBox(width:4), headerCell('عدد المحدد',58),
      ]))),
    );    return Scrollbar(controller: _policyVerticalController, thumbVisibility: true, scrollbarOrientation: ScrollbarOrientation.left,
      child: Scrollbar(controller: _policyHorizontalController, thumbVisibility: true, scrollbarOrientation: ScrollbarOrientation.bottom,
        child: SingleChildScrollView(controller: _policyHorizontalController, scrollDirection: Axis.horizontal,
          child: SizedBox(width: 1254, child: Column(children: [
            header,
            Expanded(child: ListView(controller: _policyVerticalController, padding: const EdgeInsets.fromLTRB(5,1,5,3), children: [
            ...List.generate(rows.length, (index) {
              final p = rows[index];              final key = (p['key'] ?? '').toString();
              Widget editor;
              if (key == 'appearance.theme_preset' || key == 'appearance.dark_mode') {
                final isTheme = key == 'appearance.theme_preset';
                final current = (p['value'] ?? (isTheme ? 'glossy' : 'false')).toString();
                editor = SizedBox(width: 150, height: 40, child: DropdownButtonFormField<String>(
                  value: current,
                  isExpanded: true, isDense: true, itemHeight: 40,
                  decoration: const InputDecoration(isDense: true, constraints: BoxConstraints(minHeight:32,maxHeight:32), contentPadding: EdgeInsets.symmetric(horizontal:6,vertical:4), border: OutlineInputBorder()),
                  items: isTheme
                    ? const [DropdownMenuItem(value:'glossy',child:Text('Glossy فاخر')),DropdownMenuItem(value:'classic',child:Text('Classic كلاسيكي'))]
                    : const [DropdownMenuItem(value:'false',child:Text('إيقاف')),DropdownMenuItem(value:'true',child:Text('تشغيل'))],
                  onChanged: (v) { if (v != null) setState(() => p['value'] = v); },
                ));
              } else if (key == 'appearance.language') {
                editor = SizedBox(width: 150, height: 40, child: DropdownButtonFormField<String>(
                  value: (p['value'] ?? 'العربية').toString(),
                  isExpanded: true, isDense: true, itemHeight: 48,
                  decoration: const InputDecoration(isDense: true, constraints: BoxConstraints(minHeight:32,maxHeight:32), contentPadding: EdgeInsets.symmetric(horizontal:6,vertical:4), border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value:'العربية', child: Text('اللغة العربية')),
                    DropdownMenuItem(value:'الإنجليزية', child: Text('اللغة الإنجليزية')),
                  ],
                  onChanged: (v) { if (v != null) setState(() => p['value'] = v); },
                ));
              } else if (key == 'appearance.header_background' || key == 'appearance.screen_background') {
                editor = _appearanceColorEditor(p, width: 150);
              } else {
                editor = _appearanceFontStyleEditor(p);
              }
              return Card(
                margin: const EdgeInsets.symmetric(vertical:1,horizontal:1), elevation:0,
                shape: RoundedRectangleBorder(side: BorderSide(color: Colors.deepPurple.withValues(alpha:.16)), borderRadius: BorderRadius.circular(6)),
                child: SizedBox(height:50, child: Padding(padding: const EdgeInsets.symmetric(horizontal:5,vertical:4),
                  child: SizedBox(width:1200, child: Row(children: [
                    SizedBox(width:34, child: Text('${index+1}', textAlign:TextAlign.center,
        style:const TextStyle(fontSize:10))),
                    const SizedBox(width:8),
                    SizedBox(width:82, child: Text(_programPolicyCode(key), textAlign:TextAlign.center,
        style:const TextStyle(fontSize:10,fontWeight:FontWeight.w700))),
                    const SizedBox(width:8),
                    SizedBox(width:225, child: Text((p['ar'] ?? '').toString(), maxLines:2, overflow:TextOverflow.ellipsis, style:const TextStyle(fontSize:10,fontWeight:FontWeight.w600))),
                    const SizedBox(width:8),
                    SizedBox(width:300, child: Align(alignment:AlignmentDirectional.centerStart, child:editor)),
                    const SizedBox(width:4),
                    SizedBox(width:50, child: Center(child: Checkbox(value:true,onChanged:null,activeColor:Colors.green,fillColor:const WidgetStatePropertyAll<Color>(Colors.green),visualDensity:const VisualDensity(horizontal:-4,vertical:-4),materialTapTargetSize:MaterialTapTargetSize.shrinkWrap))),
                    const SizedBox(width:4),
                    SizedBox(width:62, child: Center(child: Checkbox(value:true,onChanged:null,activeColor:Colors.green,fillColor:const WidgetStatePropertyAll<Color>(Colors.green),visualDensity:const VisualDensity(horizontal:-4,vertical:-4),materialTapTargetSize:MaterialTapTargetSize.shrinkWrap))),
                    const SizedBox(width:4),
                    const SizedBox(width:44),
                    const SizedBox(width:4),
                    const SizedBox(width:58, child: Text('—',textAlign:TextAlign.center,
        style:TextStyle(fontSize:9))),
                  ])),
                )),
              );
            }),
            const Padding(padding:EdgeInsets.all(6),child:Text('الخطوط المعروضة مأخوذة من الخطوط المحفوظة في إعدادات الشركة بقاعدة البيانات. يمكن تعديل القيم ثم الضغط على حفظ.',style:TextStyle(fontSize:10,color:Color(0xFF3E007D)))),
          ])),
          ])),
        ),
      ),
    );
  }

  Map<String, int> _layoutDimensions(Map<String, dynamic> policy) {
    try {
      final decoded = jsonDecode((policy['value'] ?? '').toString());
      if (decoded is Map) {
        return {
          'row_height': int.tryParse((decoded['row_height'] ?? 36).toString()) ?? 36,
          'field_height': 32,
          'column_spacing': 2,
          'vertical_spacing': 2,
        };
      }
    } catch (_) {}
    return {'row_height': 36, 'field_height': 32, 'column_spacing': 2, 'vertical_spacing': 2};
  }

  void _updateLayoutDimension(Map<String, dynamic> policy, String key, int value) {
    final dimensions = _layoutDimensions(policy);
    dimensions[key] = key == 'column_spacing' ? 2 : value;
    policy['value'] = jsonEncode(dimensions);
    setState(() {});
  }

  Widget _layoutDimensionSelector(Map<String, dynamic> policy) {
    final dimensions = _layoutDimensions(policy);
    Widget selector(String label, String key, List<int> options) => SizedBox(
      width: 140,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        DropdownButtonFormField<int>(
          value: options.contains(dimensions[key]) ? dimensions[key] : options.first,          isExpanded: true, isDense: true, itemHeight: 48,
          decoration: const InputDecoration(
            isDense: true,
            constraints: BoxConstraints(minHeight: 32, maxHeight: 32),
            contentPadding: EdgeInsets.symmetric(horizontal: 5, vertical: 4),
            border: OutlineInputBorder(),
          ),
          style: const TextStyle(fontSize: 10, color: Colors.black87),          items: options.map((v) => DropdownMenuItem<int>(value: v, child: Text('$v بكسل', maxLines: 1, overflow: TextOverflow.ellipsis))).toList(),
          onChanged: (v) { if (v != null) _updateLayoutDimension(policy, key, v); },
        ),
      ]),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,      children: [
        selector('ارتفاع الصفوف', 'row_height', [36]),
        const SizedBox(height: 3),
        selector('ارتفاع الخانات', 'field_height', [32]),
        const SizedBox(height: 3),
        selector('المسافة بين الأعمدة', 'column_spacing', [2]),
        const SizedBox(height: 3),
        selector('المسافة أعلى وأسفل الخانة', 'vertical_spacing', [2]),
      ],
    );  }

  String policySearch = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    _policyHorizontalController.dispose();
    _policyVerticalController.dispose();
    _programNameController.dispose();
    for (final controller in _appearanceColorControllers.values) { controller.dispose(); }
    for (final controller in _codePolicyPrefixControllers.values) { controller.dispose(); }
    for (final controller in _codePolicyDigitsControllers.values) { controller.dispose(); }
    for (final controller in _geoCodePrefixControllers.values) { controller.dispose(); }
    for (final controller in _appearanceSizeControllers.values) { controller.dispose(); }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = policySearch.trim().toLowerCase();
    final list = values.values.where((p) {
      if (tabs[tab] != 'الكل' && p['category'] != tabs[tab]) return false;
      if (query.isEmpty) return true;
      final ar = (p['ar'] ?? '').toString().toLowerCase();
      final en = (p['en'] ?? '').toString().toLowerCase();
      final key = (p['key'] ?? '').toString().toLowerCase();
      return ar.contains(query) || en.contains(query) || key.contains(query);
    }).toList();
    list.sort((a, b) {
      final aCode = _programPolicyCode((a['key'] ?? '').toString());
      final bCode = _programPolicyCode((b['key'] ?? '').toString());
      if (aCode.isEmpty) return bCode.isEmpty ? 0 : 1;
      if (bCode.isEmpty) return -1;
      return aCode.compareTo(bCode);
    });

    return PopScope(
      canPop: !_hasUnsavedChanges,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final shouldPop = await _onWillPop();
        if (shouldPop && mounted) Navigator.of(context).pop();
      },
      child: Column(children: [
      Container(
        color: const Color(0xFF3E007D),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Icon(Icons.policy_outlined, color: Color(0xFFFFA015), size: 23),
            const SizedBox(width: 6),
            const Expanded(child: Text('سياسات البرنامج', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 17))),
            SizedBox(width: 190, height: 40, child: TextField(
      textAlignVertical: TextAlignVertical.center,
              controller: _searchController,              style: const TextStyle(fontSize: 11),
              textInputAction: TextInputAction.search,
              onSubmitted: (v) => setState(() => policySearch = v),
              decoration: InputDecoration(
                hintText: 'ابحث باسم السياسة...',
                hintStyle: const TextStyle(fontSize: 10),
                filled: true, fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(5), borderSide: BorderSide.none),
                isDense: true,
              ),
            )),
            const SizedBox(width: 3),
            SizedBox(height: 40, child: FilledButton.tonalIcon(
              onPressed: () => setState(() => policySearch = _searchController.text),
              icon: const Icon(Icons.search, size: 15),
              label: const Text('بحث', style: TextStyle(fontSize: 11)),
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8), visualDensity: VisualDensity.compact),
            )),
          ]),
          SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
            ErpQuickTaskButton(label: 'تحديث', icon: Icons.refresh_rounded, compact: true, onPressed: loading || _hasUnsavedChanges ? null : _refreshCurrentTab),
            ErpQuickTaskButton(label: 'إضافة', icon: Icons.add_circle_outline_rounded, compact: true, onPressed: null),
            ErpQuickTaskButton(label: 'حفظ', icon: Icons.save_outlined, compact: true, onPressed: saving || !_isEditing ? null : _saveCurrentTab),
            ErpQuickTaskButton(label: 'تعديل', icon: Icons.edit_outlined, compact: true, onPressed: loading || _isEditing ? null : _editCurrentTab),
            ErpQuickTaskButton(label: 'حذف', icon: Icons.delete_outline_rounded, compact: true, onPressed: null),
            ErpQuickTaskButton(label: 'معاينة', icon: Icons.preview_outlined, compact: true, onPressed: _previewCurrentTab),
            ErpQuickTaskButton(label: 'طباعة', icon: Icons.print_outlined, compact: true, onPressed: _printCurrentPolicies),
            ErpQuickTaskButton(label: 'Excel', icon: Icons.table_view_outlined, compact: true, onPressed: _exportCurrentExcel),
            ErpQuickTaskButton(label: 'PDF', icon: Icons.picture_as_pdf_outlined, compact: true, onPressed: _exportCurrentPdf),
          ])),
        ]),
      ),      if (error != null) Padding(padding: const EdgeInsets.all(4), child: Text(error!, style: const TextStyle(color: Colors.red, fontSize: 11))),
      if (message != null) Padding(padding: const EdgeInsets.all(4), child: Text(message!, style: const TextStyle(color: Colors.green, fontSize: 11))),
      SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: List.generate(tabs.length, (i) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
        child: ChoiceChip(label: Text(tabs[i]), selected: tab == i, onSelected: (_) => _selectPolicyTab(i), visualDensity: VisualDensity.compact, materialTapTargetSize: MaterialTapTargetSize.shrinkWrap),
      )))),
      Expanded(
        child: tab == 8
                ? _buildFontsColorsGrid()                    : loading
                ? const Center(child: CircularProgressIndicator())
                : list.isEmpty
                    ? Center(child: Text(query.isEmpty ? 'لا توجد سياسات في هذه المجموعة.' : 'لا توجد سياسات تطابق البحث.', style: const TextStyle(fontSize: 12)))
                    : Scrollbar(
                      controller: _policyVerticalController,
                      thumbVisibility: true,                      scrollbarOrientation: ScrollbarOrientation.left,
                      child: Scrollbar(
                        controller: _policyHorizontalController,
                        thumbVisibility: true,
                        scrollbarOrientation: ScrollbarOrientation.bottom,
                        child: SingleChildScrollView(
                          controller: _policyHorizontalController,
                          scrollDirection: Axis.horizontal,
                          child: SizedBox(width: 1200, child: Column(children: [
                                                      Card(
                            margin: const EdgeInsets.symmetric(vertical: 1, horizontal: 1),
                            elevation: 0, color: const Color(0xFFF5EFFB),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                              child: SizedBox(width: 1254, child: Row(children: const [
                                SizedBox(width: 34, child: Text('م', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
                                SizedBox(width: 8),
                                SizedBox(width: 82, child: Text('كود السياسة', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
                                SizedBox(width: 8),
                                SizedBox(width: 225, child: Text('بيانات السياسة', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
                                SizedBox(width: 8),
                                SizedBox(width: 300, child: Text('القيمة / الاختيار', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
                                SizedBox(width: 4),
                                SizedBox(width: 50, child: Text('إلزامي', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
                                SizedBox(width: 4),
                                SizedBox(width: 50, child: Text('تفعيل', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
                                SizedBox(width: 4),
                                SizedBox(width: 62, child: Text('الكل', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
                                SizedBox(width: 4),
                                SizedBox(width: 44, child: Text('اختيار', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
                                SizedBox(width: 4),
                                SizedBox(width: 58, child: Text('عدد المحدد', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
                              ])),
                            ),
                          ),

                            Expanded(child: ListView(
                        controller: _policyVerticalController,                        padding: const EdgeInsets.fromLTRB(5, 1, 5, 3),
                        children: [
                          ...List.generate(list.length, (index) {
                            final p = list[index];
                            final mandatory = p['mandatory'] == true;
                            final all = p['all'] == true;
                            final options = (p['options'] as List?)?.cast<String>() ?? const <String>[];
                            final policyCode = _programPolicyCode((p['key'] ?? '').toString());
                            Widget checkColumn(String label, bool value, ValueChanged<bool?>? onChanged, double width) => SizedBox(
                              width: width,
                              height: 32,
                              child: Center(child: Tooltip(message: label, child: Checkbox(value: value, onChanged: onChanged, activeColor: onChanged == null && value ? Colors.green : null, fillColor: onChanged == null && value ? const WidgetStatePropertyAll<Color>(Colors.green) : null, visualDensity: const VisualDensity(horizontal: -4, vertical: -4), materialTapTargetSize: MaterialTapTargetSize.shrinkWrap))),
                            );
                            return Card(
                              margin: const EdgeInsets.symmetric(vertical: 1, horizontal: 1),
                              elevation: 0,
                              shape: RoundedRectangleBorder(side: BorderSide(color: Colors.deepPurple.withValues(alpha: 0.16)), borderRadius: BorderRadius.circular(6)),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                child: IgnorePointer(ignoring: !_isEditing, child: SizedBox(width: 1254, child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
                                  SizedBox(width: 34, child: Text((index + 1).toString(), textAlign: TextAlign.center, style: const TextStyle(fontSize: 10))),
                                  const SizedBox(width: 8),
                                  SizedBox(width: 82, child: Text(policyCode, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600))),
                                  const SizedBox(width: 8),
                                  SizedBox(width: 225, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(p['ar'].toString(), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                                                                      ])),
                                  const SizedBox(width: 8),
                                  SizedBox(width: 300, child: ((p['key'] as String).startsWith('geo_code.') || (p['key'] as String).startsWith('category_code.') || p['key'] == 'brand_code')
                                    ? _geoCodeEditor(p)
                                    : p['key'] == 'customer_code'
                                      ? _customerCodeEditor(p)
                                      : p['key'] == 'item_code'
                                      ? _itemCodeEditor(p)
                                      : p['key'] == 'code_generation_registry'
                                      ? const Text('إعدادات التكويد المركزي', style: TextStyle(fontSize:10,fontWeight:FontWeight.w600))
                                      : ((p['key'] as String) == 'activity_code' || (p['key'] as String).startsWith('code_policy.') || (p['key'] as String).startsWith('code_type.'))
                                      ? _codePolicyEditor(p)
                                      : p['key'] == 'visual_identity.program_name'
                                    ? TextField(
      textAlignVertical: TextAlignVertical.center,
                                        controller: _programNameController,
                                        maxLines: 1,
                                        style: const TextStyle(fontSize: 11),
                                        decoration: const InputDecoration(isDense: true, constraints: BoxConstraints(minHeight: 32, maxHeight: 32), contentPadding: EdgeInsets.symmetric(horizontal: 7, vertical: 5), border: OutlineInputBorder(), hintText: 'سلسلة'),
                                        onChanged: (v) => p['value'] = v,
                                      )                                    : p['key'] == 'visual_identity.logo'
                                    ? Row(children: [
                                        if (_programLogoBase64 != null) Container(width: 34, height: 34, margin: const EdgeInsetsDirectional.only(end: 5), decoration: BoxDecoration(border: Border.all(color: Colors.black12), borderRadius: BorderRadius.circular(5)), child: ClipRRect(borderRadius: BorderRadius.circular(5), child: Image.memory(base64Decode(_programLogoBase64!), fit: BoxFit.contain))),
                                        OutlinedButton.icon(onPressed: _pickProgramLogo, icon: const Icon(Icons.upload_file, size: 15), label: const Text('اختيار الشعار', style: TextStyle(fontSize: 10)), style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 7), visualDensity: VisualDensity.compact)),
                                        if (_programLogoBase64 != null) IconButton(onPressed: () => setState(() { _programLogoBase64 = null; _programLogoMime = null; p['value'] = ''; }), icon: const Icon(Icons.delete_outline, color: Colors.red, size: 18), visualDensity: VisualDensity.compact, padding: EdgeInsets.zero),
                                      ])
                                    : p['key'] == 'ui_layout_standard'
                                    ? _layoutDimensionSelector(p)
                                    : p['key'] == 'fiscal_year'
                                    ? Row(children: [
                                        Expanded(child: TextFormField(
      textAlignVertical: TextAlignVertical.center,
                                          key: ValueKey('fiscal-from-' + (p['value'] ?? '').toString()),                                          initialValue: ((p['value'] ?? '01/01 - 12/31').toString().split(' - ').first),
                                          decoration: const InputDecoration(isDense: true, constraints: BoxConstraints(minHeight: 32, maxHeight: 32), contentPadding: EdgeInsets.symmetric(horizontal: 5, vertical: 4), border: OutlineInputBorder()),
                                          style: const TextStyle(fontSize: 10),
                                          onChanged: (v) {
                                            final parts = (p['value'] ?? '01/01 - 12/31').toString().split(' - ');
                                            p['value'] = '${v.trim()} - ${parts.length > 1 ? parts[1] : '12/31'}';
                                          },
                                        )),                                        const SizedBox(width: 4),
                                        Expanded(child: TextFormField(
      textAlignVertical: TextAlignVertical.center,
                                          key: ValueKey('fiscal-to-' + (p['value'] ?? '').toString()),
                                          initialValue: ((p['value'] ?? '01/01 - 12/31').toString().split(' - ').length > 1 ? (p['value'] ?? '01/01 - 12/31').toString().split(' - ')[1] : '12/31'),
                                          decoration: const InputDecoration(isDense: true, constraints: BoxConstraints(minHeight: 32, maxHeight: 32), contentPadding: EdgeInsets.symmetric(horizontal: 5, vertical: 4), border: OutlineInputBorder()),
                                          style: const TextStyle(fontSize: 10),
                                          onChanged: (v) {
                                            final parts = (p['value'] ?? '01/01 - 12/31').toString().split(' - ');
                                            p['value'] = '${parts.first} - ${v.trim()}';
                                          },                                        )),
                                      ])
                                    : (p['key'] as String).startsWith('trader_market.') && options.isEmpty
                                      ? TextFormField(
      textAlignVertical: TextAlignVertical.center,
                                          key: ValueKey('market-policy-' + (p['value'] ?? '').toString()),
                                          initialValue: p['value']?.toString() ?? '24',
                                          decoration: const InputDecoration(isDense: true, constraints: BoxConstraints(minHeight: 32, maxHeight: 32), contentPadding: EdgeInsets.symmetric(horizontal: 5, vertical: 4), border: OutlineInputBorder()),
                                          keyboardType: TextInputType.number,
                                          style: const TextStyle(fontSize: 10),
                                          onChanged: (v) => p['value'] = v,
                                        )
                                      : p['key'] == 'supplier_bonus_variance'
                                      ? TextFormField(
      textAlignVertical: TextAlignVertical.center,
                                          key: ValueKey('variance-' + (p['value'] ?? '').toString()),
                                          initialValue: p['value']?.toString() ?? '',
                                          decoration: const InputDecoration(isDense: true, constraints: BoxConstraints(minHeight: 32, maxHeight: 32), contentPadding: EdgeInsets.symmetric(horizontal: 5, vertical: 4), border: OutlineInputBorder()),
                                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                          style: const TextStyle(fontSize: 10),
                                          onChanged: (v) => p['value'] = v,
                                        )
                                      : options.isNotEmpty
                                        ? DropdownButtonFormField<String>(
                                            value: options.contains(p['value']) ? p['value'] as String : options.first,
                                            isExpanded: true, isDense: true, itemHeight: 48,
                                            decoration: const InputDecoration(isDense: true, constraints: BoxConstraints(minHeight: 32, maxHeight: 32), contentPadding: EdgeInsets.symmetric(horizontal: 5, vertical: 4), border: OutlineInputBorder()),
                                            style: const TextStyle(fontSize: 10, color: Colors.black87),
                                            items: options.map((v) => DropdownMenuItem(value: v, child: Text(p['key']=='inventory.stocktake.valuation_basis' ? (v=='sale'?'سعر البيع':'سعر الشراء') : v, maxLines: 1, overflow: TextOverflow.ellipsis))).toList(),
                                            onChanged: (v) => setState(() => p['value'] = v),
                                          )
                                        : Text((p['value'] ?? '').toString().isEmpty ? '—' : (p['value'] ?? '').toString(), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10))),
                                  const SizedBox(width: 4),
                                  checkColumn('إلزامي', mandatory, (v) => setState(() { p['mandatory'] = v == true; if (v == true) { p['enabled'] = true; p['all'] = true; p['user_ids'] = <String>[]; } }), 50),
                                  const SizedBox(width: 4),
                                  checkColumn('تفعيل', mandatory || p['enabled'] == true, mandatory ? null : (v) => setState(() => p['enabled'] = v == true), 50),
                                  const SizedBox(width: 4),
                                  checkColumn('الكل', mandatory || all, mandatory ? null : (v) => setState(() { p['all'] = v == true; if (v == true) p['user_ids'] = <String>[]; }), 62),
                                  const SizedBox(width: 4),
                                  SizedBox(width: 44, height: 32, child: Focus(
                                    onKeyEvent: (node, event) {
                                      if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.f1 && !mandatory && !all) { _pickUsers(p); return KeyEventResult.handled; }
                                      return KeyEventResult.ignored;
                                    },
                                    child: OutlinedButton(
                                      onPressed: mandatory || all ? null : () => _pickUsers(p),
                                      style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4), visualDensity: VisualDensity.compact, tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                                      child: const Text('اختيار', textAlign: TextAlign.center, maxLines: 1, style: TextStyle(fontSize: 9, height: 1.0)),
                                    ),
                                  )),
                                  const SizedBox(width: 4),
                                  SizedBox(width: 58, child: Text(mandatory ? '—' : (p['user_ids'] as List).length.toString(), textAlign: TextAlign.center, style: const TextStyle(fontSize: 9))),
                                ]))),
                              ),
                            );
                          }),
                          if (tab == 2) ...[
                            const SizedBox(height: 6),
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              child: Text(
                                'إعدادات الأبعاد قابلة للتغيير من سياسة «المعيار الموحد لارتفاع الخانات والصفوف والمسافات بين الأعمدة»، ثم اضغط حفظ لتثبيت القيم.',
                                style: TextStyle(fontSize: 10, color: Color(0xFF3E007D), fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ],
                          )),
                          ])),
                        ),
                      ),
                    ),
      ),
    ]));
  }
}).hasMatch(prefix) ||
          digits == null || digits < 1 || digits > 12 ||
          (parentLevel != 'none' && !_codeParentLevels.any((level) => level['value'] == parentLevel))) {
        throw StateError('راجع إعدادات مستوى الارتباط وعدد الأرقام في سياسة ${policy['ar']}.');
      }
      config['inherit_parent_digits'] = config['inherit_parent_digits'] == true && parentLevel != 'none';
      config['parent_digits'] = config['inherit_parent_digits'] == true
          ? _codeParentLevelDigits(parentLevel) : 0;
      policy['value'] = jsonEncode(config);
    }
    final itemCode = _itemCodeConfig(values['item_code']!);
    final itemPrefix = (itemCode['prefix'] ?? '').toString().trim();
    final itemSerialDigits = int.tryParse((itemCode['serial_digits'] ?? '').toString());
    if (!RegExp(r'^[A-Za-z]{3}$').hasMatch(itemPrefix) || itemCode['category_digits'] != 8 || itemCode['brand_digits'] != 4 || itemSerialDigits == null || itemSerialDigits < 1 || itemSerialDigits > 8) {
      throw StateError('سياسة كود الصنف تتطلب بادئة من ثلاثة أحرف، وثمانية أرقام للنشاط ومستويات الفئات، أربعة أرقام للبراند، وتسلسلًا من 1 إلى 8 أرقام.');
    }
    itemCode['prefix'] = itemPrefix;
    itemCode['brand_digits'] = 4;
    itemCode['serial_digits'] = itemSerialDigits;
    values['item_code']!['value'] = jsonEncode(itemCode);
    setState(() { saving=true; error=null; message=null; });
    try {
      final registryRecord = await db.from('erp_program_policies').select('policy_value').eq('company_id', company).eq('policy_key', 'code_generation_registry').maybeSingle();
      final registryPayload = <String, dynamic>{};
      try { final decoded = jsonDecode((registryRecord?['policy_value'] ?? '{}').toString()); if (decoded is Map) registryPayload.addAll(Map<String, dynamic>.from(decoded)); } catch (_) {}
      final registryTypes = Map<String, dynamic>.from(registryPayload['types'] as Map? ?? {});
      const legacyRegistryKeys = <String, String>{
        'code_policy.employee':'employee', 'code_policy.user':'user',
        'code_policy.supplier':'supplier', 'code_policy.representative':'delegate',
        'code_policy.branch':'branch', 'code_policy.department':'department',
        'code_policy.work_location':'work_location', 'code_policy.job':'job',
        'code_policy.grade':'grade', 'code_policy.salary_element':'salary_element',
      };
      final activityPolicy = values['activity_code'];
      if (activityPolicy != null) { final c = _codePolicyConfig(activityPolicy); registryTypes['activity'] = {...Map<String, dynamic>.from(registryTypes['activity'] as Map? ?? {}), 'prefix': c['prefix'], 'digits': c['digits'], 'automatic': true, 'composite': false}; }
      for (final entry in legacyRegistryKeys.entries) {
        final policy = values[entry.key];
        if (policy == null) continue;
        final config = _codePolicyConfig(policy);
        final previous = Map<String, dynamic>.from(registryTypes[entry.value] as Map? ?? {});
        registryTypes[entry.value] = {...previous, 'prefix': config['prefix'], 'digits': config['digits']};
      }
      final customerPrevious = Map<String, dynamic>.from(registryTypes['customer'] as Map? ?? {});
      registryTypes['customer'] = {
        ...customerPrevious,
        'prefix': customerPrefix,
        'digits': customerSerialDigits,
        'serial_digits': customerSerialDigits,
        'geo_digits': 8,
        'fields': [
          {'name': 'كود الدولة والمحافظة والحي/المركز والمنطقة بدون حروف', 'digits': 8},
          {'name': 'تسلسل العميل', 'digits': customerSerialDigits},
        ],
      };
      registryTypes['category'] = {...Map<String, dynamic>.from(registryTypes['category'] as Map? ?? {}), 'prefix': 'Cat', 'digits': 2, 'automatic': true, 'composite': true, 'hierarchy_levels': 3, 'inherits_activity': true};
      registryPayload['category_prefix'] = 'Cat';
      registryPayload['item_prefix'] = itemPrefix;
      registryPayload['item_segments'] = {'main':2,'sub':2,'secondary':2,'serial':itemSerialDigits};
      for (final definition in _codePolicyTypeDefinitions) {
        final policy = values['code_type.${definition['key']}'];
        if (policy == null) continue;
        final config = _codePolicyConfig(policy);
        final previous = Map<String, dynamic>.from(registryTypes[definition['key']] as Map? ?? {});
        registryTypes[definition['key']!] = {
          ...previous, 'prefix': config['prefix'], 'digits': config['digits'],
          if (config['inheritance'] != null) 'inheritance': config['inheritance'],
        };
      }
      registryPayload['version'] ??= 4;
      registryPayload['types'] = registryTypes;
      if (values.containsKey('code_generation_registry')) values['code_generation_registry']!['value'] = jsonEncode(registryPayload);
      final referenceDeletePolicy = values['data_integrity.prevent_delete_with_references'];
     if (referenceDeletePolicy != null) {
       referenceDeletePolicy['mandatory'] = true;
       referenceDeletePolicy['enabled'] = true;
       referenceDeletePolicy['all'] = true;
       referenceDeletePolicy['user_ids'] = <String>[];
     }
     final rows=values.values.map((p)=><String,dynamic>{'company_id':company,'policy_key':p['key'],'category':p['category'],'name_ar':p['ar'],'name_en':p['en'],'is_enabled':p['mandatory']==true?true:p['enabled']==true,'is_mandatory':p['mandatory']==true,'apply_to_all':p['mandatory']==true||p['all']==true,'user_ids':p['mandatory']==true||p['all']==true?[]:p['user_ids'],'policy_value':p['value']??'','policy_code':_policyCodes[p['key']] }).toList();
      await db.from('erp_program_policies').upsert(rows,onConflict:'company_id,policy_key');
      await SilsilaThemeController.selectPreset((values['appearance.theme_preset']?['value'] ?? 'glossy').toString());
      await SilsilaThemeController.selectDark((values['appearance.dark_mode']?['value'] ?? 'false').toString() == 'true');
      final settings = await db.from('erp_program_settings').select().eq('company_id',company).maybeSingle();
      await db.from('erp_program_settings').upsert({...?settings,'company_id':company,'program_name':_programNameController.text.trim().isEmpty?'سلسلة':_programNameController.text.trim(),'logo_base64':_programLogoBase64,'logo_mime_type':_programLogoMime,'updated_at':DateTime.now().toUtc().toIso8601String(),'updated_by':db.auth.currentUser?.id},onConflict:'company_id');
      if(mounted){setState(() { saving=false; _isEditing=false; _editSnapshot=''; message='تم الحفظ'; }); ErpCenterToast.show(context, 'تم الحفظ');} } catch(e){if(mounted)setState(() { saving=false; error='تعذر حفظ السياسات: $e'; }); rethrow;}
  }
  Future<void> _refreshCurrentTab() async => _load(propagateError: true);

  Future<void> _saveCurrentTab() async => _save();

  void _editCurrentTab() {
    setState(() {
      _isEditing = true;
      _editSnapshot = _currentEditSnapshot();
      message = 'وضع التعديل مفعل لتبويب «${tabs[tab]}».';
      error = null;
    });
  }

  static const Map<String, Map<String, dynamic>> _codePolicyDefaults = {
    'activity_code': {'prefix':'ACT','digits':2},
    // Keep this legacy company policy aligned with its persisted Com + 2 format.
    'code_policy.company': {'prefix':'Com','digits':2},
    'code_policy.program_policy': {'prefix':'Pol','digits':3},
    'code_policy.employee': {'prefix':'Emp','digits':5},
    'code_policy.user': {'prefix':'Usr','digits':5,'inheritance':'يرث الأرقام من كود نوع المستخدم بدون البادئة Typ، ثم يضاف تسلسل مستقل من 5 أرقام؛ ولا يرث كود الموظف'},
    'code_policy.supplier': {'prefix':'Ven','digits':5},
    'code_policy.representative': {'prefix':'Rep','digits':5,'inheritance':'يرث تسلسل كود الموظف المرتبط بدون البادئة Emp'},
    'code_policy.branch': {'prefix':'Brn','digits':3},
    'code_policy.storage_location': {'prefix':'Loc','digits':3,'inheritance':'يرث كود الفرع والمخزن بدون البادئتين، مع تسلسل عام على مستوى الشركة لمنع التكرار'},
    'code_policy.department': {'prefix':'Dep','digits':3},
    'code_policy.section': {'prefix':'Sec','digits':3,'inheritance':'يرث كود الإدارة بدون البادئة، مع تسلسل عام على مستوى الشركة لمنع التكرار'},
    'code_policy.work_location': {'prefix':'Plc','digits':3},
    'code_policy.job': {'prefix':'Job','digits':5},
    'code_policy.grade': {'prefix':'Grd','digits':3},
    'code_policy.salary_element': {'prefix':'Elm','digits':3},
  };

  static const List<Map<String, String>> _codePolicyTypeDefinitions = [
    {'key':'brand_group','name':'مجموعات البراندات','en':'Brand groups','prefix':'Brg','digits':'2'},
    {'key':'payroll_run','name':'مسيرات الرواتب','en':'Payroll runs','prefix':'Prl','digits':'5'},
    {'key':'warehouse','name':'المخازن','en':'Warehouses','prefix':'Whs','digits':'5'},
    {'key':'unit','name':'وحدات الأصناف','en':'Item units','prefix':'UNT','digits':'3'},
    {'key':'payment_method','name':'طرق الدفع','en':'Payment methods','prefix':'PAY','digits':'4'},
    {'key':'shift','name':'ورديات العمل','en':'Work shifts','prefix':'Shf','digits':'5'},
    {'key':'commission_plan','name':'خطط العمولات','en':'Commission plans','prefix':'Com','digits':'5'},
    {'key':'sales_fulfillment','name':'أذون التجهيز والتسليم','en':'Sales fulfillment notes','prefix':'Ful','digits':'5'},
    {'key':'user_type','name':'أنواع المستخدمين','en':'User types','prefix':'Typ','digits':'2'},
    {'key':'permission_template','name':'قوالب الصلاحيات','en':'Permission templates','prefix':'Tpl','digits':'5'},
    {'key':'user_classification','name':'تصنيفات المستخدمين','en':'User classifications','prefix':'Cls','digits':'5'},
    {'key':'journal_entry','name':'القيود اليومية','en':'Journal entries','prefix':'Jrn','digits':'5'},
    {'key':'account','name':'الحسابات المالية','en':'Financial accounts','prefix':'Acc','digits':'5'},
    {'key':'cashbox','name':'الخزائن والحسابات البنكية','en':'Cashboxes and bank accounts','prefix':'Csh','digits':'5'},
    {'key':'cost_center','name':'مراكز التكلفة','en':'Cost centers','prefix':'Cst','digits':'5'},
    {'key':'price_list','name':'قوائم الأسعار','en':'Price lists','prefix':'Pli','digits':'5'},
    {'key':'sales_invoice','name':'فواتير البيع','en':'Sales invoices','prefix':'Siv','digits':'5'},
    {'key':'sales_order','name':'أوامر البيع','en':'Sales orders','prefix':'Sor','digits':'5'},
    {'key':'sales_delivery','name':'أذون تسليم المبيعات','en':'Sales delivery notes','prefix':'Dlv','digits':'5'},
    {'key':'sales_return','name':'مرتجعات المبيعات','en':'Sales returns','prefix':'Srt','digits':'5'},
    {'key':'quotation','name':'عروض الأسعار','en':'Quotations','prefix':'Qot','digits':'5'},
    {'key':'purchase_invoice','name':'فواتير الشراء','en':'Purchase invoices','prefix':'Piv','digits':'5'},
    {'key':'purchase_order','name':'أوامر الشراء','en':'Purchase orders','prefix':'Por','digits':'5'},
    {'key':'purchase_receipt','name':'إيصالات استلام المشتريات','en':'Purchase receipts','prefix':'Prr','digits':'5'},
    {'key':'purchase_return','name':'مرتجعات المشتريات','en':'Purchase returns','prefix':'Prt','digits':'5'},
    {'key':'cash_receipt','name':'سندات القبض','en':'Cash receipts','prefix':'Rcp','digits':'5'},
    {'key':'cash_payment','name':'سندات الصرف','en':'Cash payments','prefix':'Cpy','digits':'5'},
    {'key':'cash_transfer','name':'سندات التحويل','en':'Cash transfers','prefix':'Trf','digits':'5'},
    {'key':'cash_movement','name':'الحركات النقدية','en':'Cash movements','prefix':'Cmv','digits':'5'},
    {'key':'cash_order','name':'أوامر الخزينة','en':'Treasury orders','prefix':'Cso','digits':'5'},
    {'key':'checkbook','name':'دفاتر الشيكات','en':'Checkbooks','prefix':'Ckb','digits':'5'},
    {'key':'workspace_branch','name':'فروع النشاطات','en':'Activity branches','prefix':'Wbr','digits':'5'},
    {'key':'workspace_cash_movement','name':'حركات نقدية إدارة النشاط','en':'Workspace cash movements','prefix':'Wcm','digits':'5'},
    {'key':'workspace_customer','name':'عملاء إدارة النشاط','en':'Workspace customers','prefix':'Wcu','digits':'5'},
    {'key':'workspace_supplier','name':'موردو إدارة النشاط','en':'Workspace suppliers','prefix':'Wsu','digits':'5'},
    {'key':'workspace_department','name':'إدارات إدارة النشاط','en':'Workspace departments','prefix':'Wdp','digits':'5'},
    {'key':'workspace_employee','name':'موظفو إدارة النشاط','en':'Workspace employees','prefix':'Wem','digits':'5'},
    {'key':'workspace_warehouse','name':'مخازن النشاطات','en':'Activity warehouses','prefix':'Wwh','digits':'5'},
    {'key':'workspace_purchase','name':'مستندات شراء إدارة النشاط','en':'Workspace purchase documents','prefix':'Wpi','digits':'5'},
    {'key':'workspace_purchase_return','name':'مرتجعات شراء إدارة النشاط','en':'Workspace purchase returns','prefix':'Wpr','digits':'5'},
    {'key':'workspace_sale','name':'مستندات بيع إدارة النشاط','en':'Workspace sales documents','prefix':'Wsi','digits':'5'},
    {'key':'workspace_sale_return','name':'مرتجعات بيع إدارة النشاط','en':'Workspace sales returns','prefix':'Wsr','digits':'5'},
    {'key':'workspace_transfer','name':'تحويلات إدارة النشاط','en':'Workspace transfers','prefix':'Wtr','digits':'5'},
    {'key':'workspace_adjustment','name':'تسويات إدارة النشاط','en':'Workspace adjustments','prefix':'Wad','digits':'5'},
    {'key':'workspace_item_link','name':'ربط الأصناف بالنشاط','en':'Workspace item links','prefix':'Wil','digits':'5'},
    {'key':'fixed_asset','name':'الأصول الثابتة','en':'Fixed assets','prefix':'Ast','digits':'5'},
    {'key':'asset_category','name':'فئات الأصول','en':'Asset categories','prefix':'Aca','digits':'3'},
    {'key':'asset_depreciation_run','name':'عمليات إهلاك الأصول','en':'Asset depreciation runs','prefix':'Adr','digits':'5'},
    {'key':'asset_disposal','name':'استبعادات الأصول','en':'Asset disposals','prefix':'Adp','digits':'5'},
    {'key':'crm_activity','name':'أنشطة علاقات العملاء','en':'CRM activities','prefix':'Act','digits':'5'},
    {'key':'crm_lead','name':'العملاء المحتملون','en':'CRM leads','prefix':'Led','digits':'5'},
            {'key':'construction_project','name':'المشروعات','en':'Construction projects','prefix':'Cpj','digits':'5'},    {'key':'construction_material_request','name':'طلبات مواد المشروعات','en':'Construction material requests','prefix':'Cmr','digits':'5'},
    {'key':'construction_payment_certificate','name':'مستخلصات المشروعات','en':'Construction payment certificates','prefix':'Cpc','digits':'5'},
    {'key':'construction_site_report','name':'تقارير مواقع المشروعات','en':'Construction site reports','prefix':'Csr','digits':'5'},
    {'key':'construction_material_movement','name':'حركات مواد المشروعات','en':'Construction material movements','prefix':'Cmm','digits':'5'},
    {'key':'manufacturing_bom','name':'قوائم مكونات التصنيع','en':'Manufacturing bills of materials','prefix':'Mfb','digits':'5'},
    {'key':'manufacturing_work_center','name':'مراكز تشغيل التصنيع','en':'Manufacturing work centers','prefix':'Mwc','digits':'4'},
    {'key':'production_order','name':'أوامر الإنتاج','en':'Production orders','prefix':'Pdo','digits':'5'},
    {'key':'production_quality_check','name':'فحوص جودة الإنتاج','en':'Production quality checks','prefix':'Pqc','digits':'5'},
    {'key':'production_variance','name':'فروقات الإنتاج','en':'Production variances','prefix':'Pvr','digits':'5'},
    {'key':'service_ticket','name':'تذاكر الخدمة','en':'Service tickets','prefix':'Svt','digits':'5'},
    {'key':'service_visit','name':'زيارات الخدمة','en':'Service visits','prefix':'Svs','digits':'5'},
    {'key':'hr_contract','name':'عقود الموظفين','en':'Employee contracts','prefix':'Hct','digits':'5'},
    {'key':'hr_advance','name':'سلف الموظفين','en':'Employee advances','prefix':'Hav','digits':'5'},
    {'key':'hr_custody','name':'عهَد الموظفين','en':'Employee custodies','prefix':'Hcy','digits':'5'},
        {'key':'service_sla_policy','name':'سياسات مستوى الخدمة','en':'Service level policies','prefix':'Slp','digits':'4'},
    {'key':'business_suite_record','name':'سجلات إدارة الأنشطة','en':'Business suite records','prefix':'Bsr','digits':'5'},
  ];

  Map<String, dynamic> _codePolicyConfig(Map<String, dynamic> policy) {
    final key = (policy['key'] ?? '').toString();
    final defaults = _codePolicyDefaults[key] ?? (key == 'code_type.unit'
        ? const {'prefix':'UNT','digits':3,'inheritance':'يرث أرقام كود النشاط ثم يضاف 3 أرقام تسلسلية'}
        : const {'prefix':'Cod','digits':3});
    final rawValue = (policy['value'] ?? '').toString().trim();
    try {
      final parsed = jsonDecode(rawValue);
      if (parsed is Map) return {...defaults, ...Map<String, dynamic>.from(parsed)};
    } catch (_) {
      // Older policy rows store readable values such as "Com + 2 أرقام".
      final legacy = RegExp(r'^([A-Za-z]{3})\s*\+\s*(\d+)').firstMatch(rawValue);
      if (legacy != null) {
        return {
          ...defaults,
          'prefix': legacy.group(1)!,
          'digits': int.parse(legacy.group(2)!),
        };
      }
    }
    return Map<String, dynamic>.from(defaults);
  }
  TextEditingController _codePolicyController(Map<String, dynamic> policy, {required bool prefix}) {
    final key = (policy['key'] ?? '').toString();
    final config = _codePolicyConfig(policy);
    final value = (config[prefix ? 'prefix' : 'digits'] ?? (prefix ? 'Cod' : 3)).toString();
    final controllers = prefix ? _codePolicyPrefixControllers : _codePolicyDigitsControllers;
    return controllers.putIfAbsent(key, () => TextEditingController(text: value));
  }
  static const List<Map<String, String>> _codeParentLevels = [
    {'value':'country','label':'دولة'},
    {'value':'governorate','label':'محافظة'},
    {'value':'district','label':'حي/مركز'},
    {'value':'area','label':'منطقة/قرية'},
    {'value':'activity','label':'نشاط'},
  ];

  int _codeParentLevelDigits(String? level) {
    switch (level) {
      case 'country': return 2;
      case 'governorate': return 4;
      case 'district': return 6;
      case 'area': return 8;
      case 'activity': return 2;
      default: return 0;
    }
  }

  String _defaultCodeParentLevel(String key) {
    if (key == 'geo_code.governorate') return 'country';
    if (key == 'geo_code.district') return 'governorate';
    if (key == 'geo_code.area') return 'district';
    if (key == 'category_code.main' || key == 'code_type.unit') return 'activity';
    return 'none';
  }

  Widget _codeParentControls(
    Map<String, dynamic> config,
    void Function(String, dynamic) update, {
    required bool enabled,
  }) {
    final selected = (config['parent_level'] ?? 'none').toString();
    final inherit = config['inherit_parent_digits'] == true;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      const Text('يرتبط بـ', style: TextStyle(fontSize:9)),
      const SizedBox(width:4),
      SizedBox(width:112, height:30, child: DropdownButtonFormField<String>(
        value: selected == 'none' ? null : selected,
        isExpanded: true,
        decoration: const InputDecoration(
          hintText:'بدون مستوى سابق', isDense:true,
          contentPadding:EdgeInsets.symmetric(horizontal:5,vertical:4),
          border:OutlineInputBorder(),
        ),
        style: const TextStyle(fontSize:9,color:Colors.black87),
        items: _codeParentLevels.map((level) => DropdownMenuItem<String>(
          value:level['value'], child:Text(level['label']!, overflow:TextOverflow.ellipsis),
        )).toList(),
        onChanged: enabled ? (value) => update('parent_level', value ?? 'none') : null,
      )),
      const SizedBox(width:5),
      SizedBox(width:22,height:28,child:Checkbox(
        value:inherit && selected != 'none',
        onChanged:enabled && selected != 'none'
          ? (value) => update('inherit_parent_digits', value == true)
          : null,
        materialTapTargetSize:MaterialTapTargetSize.shrinkWrap,
        visualDensity:const VisualDensity(horizontal:-4,vertical:-4),
      )),
      const Text('وراثة الأرقام', style:TextStyle(fontSize:9)),
    ]);
  }

  Widget _codePolicyEditor(Map<String, dynamic> policy) {
    final config = _codePolicyConfig(policy);
    final prefix = (config['prefix'] ?? 'Cod').toString();
    final digits = int.tryParse((config['digits'] ?? 3).toString()) ?? 3;
    final locked = _codePolicyIsLocked((policy['key'] ?? '').toString());
    final policyKey = (policy['key'] ?? '').toString();
    config.putIfAbsent('parent_level', () => _defaultCodeParentLevel(policyKey));
    config.putIfAbsent('inherit_parent_digits', () => config['parent_level'] != 'none');
    final parentLevel = (config['parent_level'] ?? 'none').toString();
    final inheritedDigits = config['inherit_parent_digits'] == true
        ? _codeParentLevelDigits(parentLevel) : 0;
    final preview = (policyKey == 'code_type.unit' ? 'UNT' : prefix) +
        (inheritedDigits > 0 ? '01'.padLeft(inheritedDigits, '0') : '') +
        '1'.padLeft(digits.clamp(1, 12).toInt(), '0');
    void update(String field, dynamic value) {
      final next = _codePolicyConfig(policy)..[field] = value;
      policy['value'] = jsonEncode(next);
      setState(() {});
    }
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
      SizedBox(width:78,height:32,child:TextField(controller:_codePolicyController(policy,prefix:true),readOnly:!_isEditing || locked || policyKey == 'code_type.unit',textAlign:TextAlign.center,
        textAlignVertical:TextAlignVertical.center,maxLength:3,inputFormatters:[FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z]'))],style:const TextStyle(fontSize:10,fontWeight:FontWeight.w700),decoration:const InputDecoration(hintText:'ABC',counterText:'',isDense:true,constraints:BoxConstraints(minHeight:32,maxHeight:32),contentPadding:EdgeInsets.symmetric(horizontal:4,vertical:4),border:OutlineInputBorder()),onChanged:(v)=>update('prefix',v))),
      const SizedBox(width:5),
      SizedBox(width:58,height:32,child:TextField(controller:_codePolicyController(policy,prefix:false),readOnly:!_isEditing || locked,textAlign:TextAlign.center,
        textAlignVertical:TextAlignVertical.center,maxLength:2,keyboardType:TextInputType.number,inputFormatters:[FilteringTextInputFormatter.digitsOnly],style:const TextStyle(fontSize:10,fontWeight:FontWeight.w700),decoration:const InputDecoration(hintText:'3',counterText:'',isDense:true,constraints:BoxConstraints(minHeight:32,maxHeight:32),contentPadding:EdgeInsets.symmetric(horizontal:4,vertical:4),border:OutlineInputBorder()),onChanged:(v)=>update('digits',v))),
      const SizedBox(width:7),
      Expanded(child:Text(preview,textAlign:TextAlign.center,
        maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:11,fontWeight:FontWeight.w900,color:Color(0xFF3E007D)))),
      ]),
      const SizedBox(height:3),
      _codeParentControls(config, update, enabled:_isEditing && !locked && policyKey != 'code_type.unit'),
      if (policyKey == 'code_type.unit') const Text('وراثة أرقام كود النشاط إلزامية لوحدات الأصناف.', style: TextStyle(color: Color(0xFF3E007D), fontSize: 9, height: 1.2)),
      if (locked) const Text('لا يمكن التعديل بعد عمل أول كود', style: TextStyle(color: Colors.red, fontSize: 8, height: 1)),
    ]);
  }

  Map<String, dynamic> _geoCodeConfig(Map<String, dynamic> policy) {
    final key = (policy['key'] ?? '').toString();
    const defaults = <String, Map<String, dynamic>>{
      'geo_code.country': {'prefix': 'Con', 'digits': 2, 'parent_digits': 0},
      'geo_code.governorate': {'prefix': 'Gov', 'digits': 2, 'parent_digits': 2},
      'geo_code.district': {'prefix': 'Dis', 'digits': 2, 'parent_digits': 4},
      'geo_code.area': {'prefix': 'Rig', 'digits': 2, 'parent_digits': 6},
      'category_code.main': {'prefix': 'Cat', 'digits': 2, 'parent_digits': 2},
      'category_code.sub': {'prefix': 'Cat', 'digits': 2, 'parent_digits': 4},
      'category_code.secondary': {'prefix': 'Cat', 'digits': 2, 'parent_digits': 6},
      'brand_code': {'prefix': 'Bra', 'digits': 4, 'parent_digits': 0},
    };
    final fallback = defaults[key] ?? defaults['geo_code.country']!;
    try {
      final parsed = jsonDecode((policy['value'] ?? '{}').toString());
      if (parsed is Map) {
        final config = <String, dynamic>{...fallback, ...Map<String, dynamic>.from(parsed)};
        if (key.startsWith('category_code.') &&
            (config['prefix'] ?? '').toString().trim().isEmpty) {
          config['prefix'] = 'Cat';
        }
        return config;
      }
    } catch (_) {}
    return <String, dynamic>{...fallback};
  }

  Map<String, dynamic> _customerCodeConfig(Map<String, dynamic> policy) {
    try {
      final parsed = jsonDecode((policy['value'] ?? '{}').toString());
      if (parsed is Map) return Map<String, dynamic>.from(parsed);
    } catch (_) {}
    return {'prefix':'Cus','geo_digits':8,'serial_digits':4,'required':true,'apply_to_all':true};
  }

  Widget _customerCodeEditor(Map<String, dynamic> policy) {
    final config = _customerCodeConfig(policy);
    final prefix = (config['prefix'] ?? 'Cus').toString();
    final serialDigits = int.tryParse((config['serial_digits'] ?? 4).toString()) ?? 4;
    final locked = _codePolicyIsLocked('customer_code');
    void update(String key, dynamic value) {
      final next = _customerCodeConfig(policy)..[key] = value;
      next['required'] = true;
      next['apply_to_all'] = true;
      // Customer code inherits the eight-digit geographic code.
      next['geo_digits'] = 8;
      policy['value'] = jsonEncode(next);
      setState(() {});
    }
    final safeSerialDigits = serialDigits.clamp(1, 12).toInt();
    final preview = prefix + List.filled(8, '0').join() +
        '1'.padLeft(safeSerialDigits, '0');
    return Column(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(width:300,height:32,child:Row(children:[
      SizedBox(width:66,height:32,child:TextFormField(
        key:ValueKey('customer-code-prefix-$prefix'),
        initialValue:prefix,readOnly:!_isEditing || locked,maxLength:10,
        textAlign:TextAlign.center,
        textAlignVertical:TextAlignVertical.center,
        style:const TextStyle(fontSize:10,fontWeight:FontWeight.w700),
        inputFormatters:[FilteringTextInputFormatter.allow(RegExp('[a-zA-Z]'))],
        decoration:const InputDecoration(
          counterText:'',isDense:true,
          constraints:BoxConstraints(minHeight:32,maxHeight:32),
          contentPadding:EdgeInsets.symmetric(horizontal:3,vertical:4),
          border:OutlineInputBorder(),
        ),
        onChanged:(v)=>update('prefix',v),
      )),
      const SizedBox(width:4),
      SizedBox(width:48,height:32,child:TextFormField(
        key:ValueKey('customer-code-serial-$serialDigits'),
        initialValue:serialDigits.toString(),readOnly:!_isEditing || locked,maxLength:2,
        textAlign:TextAlign.center,
        textAlignVertical:TextAlignVertical.center,
        style:const TextStyle(fontSize:10,fontWeight:FontWeight.w700),
        keyboardType:TextInputType.number,
        inputFormatters:[FilteringTextInputFormatter.digitsOnly],
        decoration:const InputDecoration(
          counterText:'',isDense:true,
          constraints:BoxConstraints(minHeight:32,maxHeight:32),
          contentPadding:EdgeInsets.symmetric(horizontal:3,vertical:4),
          border:OutlineInputBorder(),
        ),
        onChanged:(v){
          final n=int.tryParse(v);
          if(n!=null&&n>=1&&n<=12)update('serial_digits',n);
        },
      )),
      const SizedBox(width:5),
      Expanded(child:Text(preview,textAlign:TextAlign.center,
        maxLines:1,overflow:TextOverflow.ellipsis,
        style:const TextStyle(fontSize:10,fontWeight:FontWeight.w900,
          color:Color(0xFF3E007D)))),
      ])),
      if (locked) const Text('لا يمكن التعديل بعد عمل أول كود', style: TextStyle(color: Colors.red, fontSize: 8, height: 1)),
    ]);
  }

  Map<String, dynamic> _itemCodeConfig(Map<String, dynamic> policy) {
    try {
      final parsed = jsonDecode((policy['value'] ?? '{}').toString());
      if (parsed is Map) return Map<String, dynamic>.from(parsed);
    } catch (_) {}
    return {'prefix':'Itm','category_digits':8,'brand_digits':4,'serial_digits':3};
  }

  Widget _itemCodeEditor(Map<String, dynamic> policy) {
    final config = _itemCodeConfig(policy);
    final prefix = (config['prefix'] ?? 'Itm').toString();
    final serialDigits = int.tryParse((config['serial_digits'] ?? 3).toString()) ?? 3;
    final locked = _codePolicyIsLocked('item_code');
    void update(String field, dynamic value) {
      final next = _itemCodeConfig(policy)..[field] = value;
      next['category_digits'] = 8;
      policy['value'] = jsonEncode(next);
      setState(() {});
    }
    // The eight digits (activity + three category levels) are inherited from the secondary category;
    // only the serial length is displayed as an editable-policy value.
    const inheritedCategoryCode = '01010101';
    final preview = '$prefix$inheritedCategoryCode${'1'.padLeft(2, '0')}${'1'.padLeft(serialDigits.clamp(1, 8).toInt(), '0')}';
    return Column(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(width:300,height:32,child:Row(children:[
      SizedBox(width:66,height:32,child:TextFormField(
        key:ValueKey('item-code-prefix-$prefix'),initialValue:prefix,readOnly:!_isEditing || locked,textAlign:TextAlign.center,
        textAlignVertical:TextAlignVertical.center,maxLength:3,
        inputFormatters:[FilteringTextInputFormatter.allow(RegExp('[a-zA-Z]'))],
        onChanged:(v)=>update('prefix',v),
        decoration:const InputDecoration(counterText:'',isDense:true,constraints:BoxConstraints(minHeight:32,maxHeight:32),contentPadding:EdgeInsets.symmetric(horizontal:3,vertical:4),border:OutlineInputBorder()),
        style:const TextStyle(fontSize:10,fontWeight:FontWeight.w700),
      )),
      const SizedBox(width:4),
      SizedBox(width:48,height:32,child:TextFormField(
        key:ValueKey('item-code-serial-$serialDigits'),initialValue:serialDigits.toString(),readOnly:!_isEditing || locked,textAlign:TextAlign.center,
        textAlignVertical:TextAlignVertical.center,maxLength:2,
        keyboardType:TextInputType.number,inputFormatters:[FilteringTextInputFormatter.digitsOnly],
        onChanged:(v){final n=int.tryParse(v);if(n!=null&&n>=1&&n<=12)update('serial_digits',n);},
        decoration:const InputDecoration(counterText:'',isDense:true,constraints:BoxConstraints(minHeight:32,maxHeight:32),contentPadding:EdgeInsets.symmetric(horizontal:3,vertical:4),border:OutlineInputBorder()),
        style:const TextStyle(fontSize:10,fontWeight:FontWeight.w700),
      )),
      const SizedBox(width:5),
      Expanded(child:Text(preview,textAlign:TextAlign.center,
        maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:10,fontWeight:FontWeight.w900,color:Color(0xFF3E007D)))),
      ])),
      if (locked) const Text('لا يمكن التعديل بعد عمل أول كود', style: TextStyle(color: Colors.red, fontSize: 8, height: 1)),
    ]);
  }

  TextEditingController _geoCodePrefixController(Map<String, dynamic> policy) {
    final key = (policy['key'] ?? '').toString();
    final prefix = (_geoCodeConfig(policy)['prefix'] ?? '').toString();
    return _geoCodePrefixControllers.putIfAbsent(
      key,
      () => TextEditingController(text: prefix),
    );
  }

  Widget _geoCodeEditor(Map<String, dynamic> policy) {
    final config = _geoCodeConfig(policy);
    final prefix = (config['prefix'] ?? '').toString();
    final key = (policy['key'] ?? '').toString();
    final digits = int.tryParse((config['digits'] ?? (key == 'brand_code' ? 4 : 2)).toString()) ?? (key == 'brand_code' ? 4 : 2);
    config.putIfAbsent('parent_level', () => _defaultCodeParentLevel(key));
    config.putIfAbsent('inherit_parent_digits', () => key != 'geo_code.country' && key != 'brand_code');
    final parentLevel = (config['parent_level'] ?? 'none').toString();
    final parentDigits = config['inherit_parent_digits'] == true
        ? _codeParentLevelDigits(parentLevel) : 0;
    final previewDigits = key == 'brand_code'
        ? '0001'
        : '01'.padLeft(parentDigits, '0') + '1'.padLeft(digits.clamp(1, 12).toInt(), '0');
    void update(String key, dynamic value) {
      final next = _geoCodeConfig(policy)..[key] = value;
      if (key == 'parent_level' && next['inherit_parent_digits'] == true) {
        next['parent_digits'] = _codeParentLevelDigits(value?.toString());
      }
      if (key == 'inherit_parent_digits') {
        next['parent_digits'] = value == true
            ? _codeParentLevelDigits((next['parent_level'] ?? 'none').toString()) : 0;
      }
      policy['value'] = jsonEncode(next);
      setState(() {});
    }
    return Column(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(width:300,height:32,child:Row(children:[
      SizedBox(width:66,height:32,child:TextFormField(
        key:ValueKey('geo-prefix-${policy['key']}'),controller:_geoCodePrefixController(policy),
        readOnly:!_isEditing || key.startsWith('category_code.'),
        textAlign:TextAlign.center,
        textAlignVertical:TextAlignVertical.center,maxLength:3,
        inputFormatters:[FilteringTextInputFormatter.allow(RegExp('[a-zA-Z]'))],
        style:const TextStyle(fontSize:10,fontWeight:FontWeight.w700),
        decoration:const InputDecoration(counterText:'',isDense:true,constraints:BoxConstraints(minHeight:32,maxHeight:32),contentPadding:EdgeInsets.symmetric(horizontal:3,vertical:4),border:OutlineInputBorder()),
        onChanged:(v)=>update('prefix',v.toUpperCase()),
      )),
      const SizedBox(width:4),
      SizedBox(width:48,height:32,child:TextFormField(
        key:ValueKey('geo-digits-${policy['key']}-$digits'),initialValue:digits.toString(),
        readOnly:true,
        textAlign:TextAlign.center,
        textAlignVertical:TextAlignVertical.center,maxLength:2,keyboardType:TextInputType.number,
        inputFormatters:[FilteringTextInputFormatter.digitsOnly],        style:const TextStyle(fontSize:10,fontWeight:FontWeight.w700),
        decoration:const InputDecoration(counterText:'',isDense:true,constraints:BoxConstraints(minHeight:32,maxHeight:32),contentPadding:EdgeInsets.symmetric(horizontal:3,vertical:4),border:OutlineInputBorder()),
        onChanged:(v){final n=int.tryParse(v);if(n!=null&&n>=1&&n<=2)update('digits',n);},
      )),      const SizedBox(width:5),
      Expanded(child:Text('$prefix$previewDigits',textAlign:TextAlign.center,
        maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:10,fontWeight:FontWeight.w900,color:Color(0xFF3E007D)))),
      ])),
      const SizedBox(height:3),
      _codeParentControls(config, update, enabled:_isEditing && !_codePolicyIsLocked(key) && key != 'geo_code.country' && key != 'brand_code'),
    ]);
  }
  Future<void> _previewCurrentTab() async {
    final current = values.values.where((p) => tabs[tab] == 'الكل' || p['category'] == tabs[tab]).toList();
    await showDialog<void>(      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('معاينة ${tabs[tab]}'),
        content: SizedBox(
          width: 520,
          child: current.isEmpty
              ? const Text('المعاينة التفصيلية متاحة من محتوى التبويب الحالي.')
              : ListView(
                  shrinkWrap: true,
                  children: current.map((p) => ListTile(
                    dense: true,
                    title: Text((p['ar'] ?? '').toString()),
                    subtitle: Text('القيمة: ${(p['value'] ?? '—').toString()}'),
                    trailing: Icon(p['enabled'] == true ? Icons.check_circle : Icons.remove_circle_outline,
                      color: p['enabled'] == true ? Colors.green : Colors.grey),
                  )).toList(),
                ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إغلاق'))],
      ),
    );
  }

  Future<List<List<String>>> _currentExportRows() async {
    final current = values.values
        .where((p) => tabs[tab] == 'الكل' || p['category'] == tabs[tab])
        .toList();
    current.sort((a, b) {
      final aCode = _programPolicyCode((a['key'] ?? '').toString());
      final bCode = _programPolicyCode((b['key'] ?? '').toString());
      if (aCode.isEmpty) return bCode.isEmpty ? 0 : 1;
      if (bCode.isEmpty) return -1;
      return aCode.compareTo(bCode);
    });

    String zeros(int count) => List.filled(count > 0 ? count : 0, '0').join();

    String codePrefix(Map<String, dynamic> policy) {
      final key = (policy['key'] ?? '').toString();
      if (key == 'customer_code') {
        return (_customerCodeConfig(policy)['prefix'] ?? 'Cus').toString();
      }
      if (key == 'item_code') {
        return (_itemCodeConfig(policy)['prefix'] ?? 'Itm').toString();
      }
      if (key.startsWith('geo_code.') || key.startsWith('category_code.') || key == 'brand_code') {
        return (_geoCodeConfig(policy)['prefix'] ?? 'Cod').toString();
      }
      if (key.startsWith('code_policy.') || key.startsWith('code_type.')) {
        return (_codePolicyConfig(policy)['prefix'] ?? 'Cod').toString();
      }
      return '';
    }

    String codeStructure(Map<String, dynamic> policy) {
      final key = (policy['key'] ?? '').toString();
      if (key == 'customer_code') {
        final config = _customerCodeConfig(policy);
        final geo = int.tryParse((config['geo_digits'] ?? 8).toString()) ?? 8;
        final serial = int.tryParse((config['serial_digits'] ?? 4).toString()) ?? 4;
        return '$geo أرقام جغرافية + $serial أرقام تسلسلية';
      }
      if (key == 'item_code') {
        final config = _itemCodeConfig(policy);
        final categories = int.tryParse((config['category_digits'] ?? 8).toString()) ?? 8;
        final brand = int.tryParse((config['brand_digits'] ?? 4).toString()) ?? 4;
        final serial = int.tryParse((config['serial_digits'] ?? 3).toString()) ?? 3;
        return '$categories أرقام فئات + $brand للبراند + $serial للتسلسل';
      }
      if (key == 'code_type.unit') return 'يرث أرقام كود النشاط بعد UNT + 3 أرقام تسلسلية';
      if (key == 'category_code.main') return 'يرث رقمَي كود النشاط + رقمَي تسلسل للفئة الرئيسية';
      if (key == 'category_code.sub') return 'يرث كود الفئة الرئيسية كاملًا + رقمَي تسلسل';
      if (key == 'category_code.secondary') return 'يرث كود الفئة الفرعية كاملًا + رقمَي تسلسل';
      if (key.startsWith('geo_code.') || key == 'brand_code') {
        final config = _geoCodeConfig(policy);
        final own = int.tryParse((config['digits'] ?? (key == 'brand_code' ? 4 : 2)).toString()) ?? (key == 'brand_code' ? 4 : 2);
        final parent = int.tryParse((config['parent_digits'] ?? 0).toString()) ?? 0;
        return parent > 0 ? '$parent أرقام موروثة + $own أرقام' : '$own أرقام';
      }
      if (key.startsWith('code_policy.') || key.startsWith('code_type.')) {
        final config = _codePolicyConfig(policy);
        final inheritance = (config['inheritance'] ?? '').toString().trim();
        if (inheritance.isNotEmpty) return inheritance;
        final digits = int.tryParse((config['digits'] ?? 3).toString()) ?? 3;
        return '$digits أرقام تسلسلية';
      }
      return (policy['value'] ?? '').toString();
    }

    String codeExample(Map<String, dynamic> policy) {
      final key = (policy['key'] ?? '').toString();
      final prefix = codePrefix(policy);
      if (key == 'customer_code') {
        final config = _customerCodeConfig(policy);
        final geo = int.tryParse((config['geo_digits'] ?? 8).toString()) ?? 8;
        final serial = int.tryParse((config['serial_digits'] ?? 4).toString()) ?? 4;
        return '$prefix${zeros(geo)}${zeros(serial > 0 ? serial - 1 : 0)}1';
      }
      if (key == 'item_code') {
        final config = _itemCodeConfig(policy);
        final categories = int.tryParse((config['category_digits'] ?? 8).toString()) ?? 8;
        final brand = int.tryParse((config['brand_digits'] ?? 4).toString()) ?? 4;
        final serial = int.tryParse((config['serial_digits'] ?? 3).toString()) ?? 3;
        return '$prefix${zeros(categories)}${zeros(brand)}${zeros(serial > 0 ? serial - 1 : 0)}1';
      }
      if (key.startsWith('category_code.')) {
        final config = _geoCodeConfig(policy);
        final parent = int.tryParse((config['parent_digits'] ?? 2).toString()) ?? 2;
        final own = int.tryParse((config['digits'] ?? 2).toString()) ?? 2;
        final segments = List.filled((parent ~/ 2), '01')..add('01'.padLeft(own, '0'));
        return '${config['prefix'] ?? 'Cat'}${segments.join()}';
      }
      if (key.startsWith('geo_code.') || key == 'brand_code') {
        final config = _geoCodeConfig(policy);
        final own = int.tryParse((config['digits'] ?? (key == 'brand_code' ? 4 : 2)).toString()) ?? (key == 'brand_code' ? 4 : 2);
        final parent = int.tryParse((config['parent_digits'] ?? 0).toString()) ?? 0;
        return '$prefix${zeros(parent + (own > 0 ? own - 1 : 0))}1';
      }
      if (key == 'code_policy.storage_location') return '${prefix}001CAI001';
      if (key == 'code_policy.section') return '${prefix}001001';
      if (key == 'code_type.unit') return 'UNT01${zeros(2)}1';
      if (key.startsWith('code_policy.') || key.startsWith('code_type.')) {
        final config = _codePolicyConfig(policy);
        final digits = int.tryParse((config['digits'] ?? 3).toString()) ?? 3;
        if (key == 'code_policy.user') return '${prefix}01${zeros(4)}1';
        return '$prefix${zeros(digits > 0 ? digits - 1 : 0)}1';
      }
      return (policy['value'] ?? '').toString();
    }

    final rows = <List<String>>[];
    if (tab == 2) {
      rows.add(['م', 'كود السياسة', 'اسم السياسة', 'البادئة', 'التركيب / عدد الخانات', 'مثال', 'مفعلة', 'على الكل', 'عدد المستخدمين']);
      for (var i = 0; i < current.length; i++) {
        final policy = current[i];
        final key = (policy['key'] ?? '').toString();
        rows.add([
          (i + 1).toString(),
          _programPolicyCode(key),
          (policy['ar'] ?? '').toString(),
          codePrefix(policy),
          codeStructure(policy),
          codeExample(policy),
          policy['enabled'] == true ? 'نعم' : 'لا',
          policy['all'] == true ? 'نعم' : 'لا',
          ((policy['user_ids'] as List?)?.length ?? 0).toString(),
        ]);
      }
    } else {
      rows.add(['م', 'كود السياسة', 'اسم السياسة', 'القيمة', 'مفعلة', 'على الكل', 'عدد المستخدمين']);
      for (var i = 0; i < current.length; i++) {
        final policy = current[i];
        final key = (policy['key'] ?? '').toString();
        final value = key == 'visual_identity.program_name'
            ? _programNameController.text
            : key == 'visual_identity.logo'
                ? (_programLogoBase64 == null ? 'غير محدد' : 'تم تحديد شعار')
                : key == 'code_generation_registry'
                    ? 'إعدادات التكويد المركزي'
                    : (key.startsWith('code_policy.') ||
                       key.startsWith('code_type.') ||
                       key == 'customer_code' ||
                       key == 'item_code' ||
                       key.startsWith('geo_code.') ||
                       key.startsWith('category_code.') ||
                       key == 'brand_code')
                        ? codeExample(policy)
                        : (policy['value'] ?? '').toString();
        rows.add([
          (i + 1).toString(),
          _programPolicyCode(key),
          (policy['ar'] ?? '').toString(),
          value,
          policy['enabled'] == true ? 'نعم' : 'لا',
          policy['all'] == true ? 'نعم' : 'لا',
          ((policy['user_ids'] as List?)?.length ?? 0).toString(),
        ]);
      }
    }

    if (rows.length <= 1) throw StateError('لا توجد بيانات في التبويب الحالي للتصدير.');
    return rows;
  }

  Future<void> _exportCurrentExcel() async {
    try {
      final rows = await _currentExportRows();
      final workbook = excel.Excel.createExcel();
      final sheet = workbook['سياسات البرنامج'];
      for (final row in rows) {
        sheet.appendRow(row.map<excel.CellValue?>((value) => excel.TextCellValue(value)).toList());
      }
      final bytes = workbook.encode();
      if (bytes == null || bytes.isEmpty) throw StateError('تعذر إنشاء ملف Excel.');
      await FileSaver.instance.saveFile(
        name: 'Silsila_Program_Policies',
        bytes: Uint8List.fromList(bytes),
        fileExtension: 'xlsx',
        mimeType: MimeType.microsoftExcel,
      );
      if (mounted) ErpCenterToast.show(context, 'تم تصدير ملف Excel بنجاح.');
    } catch (e) {
      if (mounted) ErpCenterToast.show(context, 'تعذر تصدير Excel: $e', isError: true, duration: const Duration(seconds: 3));
      rethrow;
    }
  }
  Future<Uint8List> _buildCurrentPdf() async {
    final rows = await _currentExportRows();
    final font = pw.Font.ttf(await rootBundle.load('assets/fonts/Tajawal.ttf'));
    final pdf = pw.Document();    pdf.addPage(pw.MultiPage(header: ErpPrintSupport.header, footer: ErpPrintSupport.footer, textDirection: pw.TextDirection.rtl, 
      theme: pw.ThemeData.withFont(base: font, bold: font),
      build: (_) => [
        ErpPrintSupport.text('Silsila • ${tabs[tab]}', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 10),        pw.TableHelper.fromTextArray(headers: rows.first, data: ErpPrintSupport.normalizeTable(rows.skip(1).toList())),
      ],
    ));
    return Uint8List.fromList(await pdf.save());
  }
  Future<void> _printCurrentPolicies() async {
    try {
      final bytes = await _buildCurrentPdf();
      final printed = await Printing.layoutPdf(onLayout: (_) async => bytes);
      if (printed && mounted) {
        ErpCenterToast.show(context, 'تم إرسال المستند إلى الطباعة.');
      }
    } catch (e) {
      if (mounted) ErpCenterToast.show(context, 'تعذرت الطباعة: $e', isError: true);
      rethrow;
    }
  }

  Future<void> _exportCurrentPdf() async {
    try {
      final bytes = await _buildCurrentPdf();
      await FileSaver.instance.saveFile(
        name: 'Silsila_Program_Policies',
        bytes: bytes,
        fileExtension: 'pdf',
        mimeType: MimeType.pdf,
      );
      if (mounted) ErpCenterToast.show(context, 'تم تصدير PDF بنجاح.');
    } catch (e) {
      if (mounted) ErpCenterToast.show(context, 'تعذر تصدير PDF: $e', isError: true, duration: const Duration(seconds: 3));
      rethrow;
    }
  }

  Future<void> _pickUsers(Map<String,dynamic> p) async {
    final chosen=<String>{...List<String>.from(p['user_ids'] as List)};
    final result=await showDialog<Set<String>>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,ds)=>AlertDialog(title:const Text('تحديد المستخدمين — F1'),content:SizedBox(width:480,child:Column(mainAxisSize:MainAxisSize.min,children:[Align(alignment:Alignment.centerRight,child:TextButton(onPressed:()=>ds(() { if(chosen.length==users.length){chosen.clear();}else{chosen.addAll(users.map((u)=>(u['id']??'').toString()));} }),child:const Text('تحديد الكل / إلغاء تحديد الكل'))),Flexible(child:ListView(shrinkWrap:true,children:users.map((u){final id=(u['id']??'').toString();final name=(u['name_ar']??u['user_code']??id).toString();return CheckboxListTile(dense:true,value:chosen.contains(id),title:Text(name),onChanged:(v)=>ds(() { if(v==true){chosen.add(id);}else{chosen.remove(id);} }));}).toList()))])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(ctx,chosen),child:const Text('حفظ'))])));
    if(result!=null&&mounted)setState(() { p['user_ids']=result.toList(); p['all']=false; });
  }

  static const List<String> _appearancePolicyKeys = [
    'appearance.theme_preset',
    'appearance.dark_mode',
    'appearance.language',
    'appearance.header_background',
    'appearance.screen_background',
    'appearance.header_text',
    'appearance.main_heading',
    'appearance.subheading_1',
    'appearance.subheading_2',
    'appearance.subheading_3',
    'appearance.body_text',
  ];

  Map<String, dynamic> _fontStyle(Map<String, dynamic> policy) {
    try {
      final parsed = jsonDecode((policy['value'] ?? '{}').toString());
      if (parsed is Map) return Map<String, dynamic>.from(parsed);
    } catch (_) {}
    return {'font': 'Tajawal', 'size': 10, 'bold': false, 'color': '#3E007D'};
  }

  Color _appearanceColor(String value) {
    final hex = value.trim().replaceFirst('#', '');
    try {
      return Color(int.parse(hex.length == 6 ? 'FF$hex' : hex, radix: 16));
    } catch (_) {
      return const Color(0xFFBDBDBD);
    }
  }

  Future<void> _chooseAppearanceColor(Map<String, dynamic> policy, {bool fontStyle = false}) async {
    final initial = fontStyle
        ? (_fontStyle(policy)['color'] ?? '#3E007D').toString()
        : (policy['value'] ?? '#FFFFFF').toString();
    final initialColor = _appearanceColor(initial);
    final initialHsv = HSVColor.fromColor(initialColor);
    final selected = await showDialog<Color>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) {
        HSVColor hsv = initialHsv;
        String hex = '#${initialColor.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
        Color current = initialColor;
        void update(HSVColor next) {
          hsv = next; current = hsv.toColor();
          hex = '#${current.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
          refresh(() {});
        }
        return AlertDialog(
          title: const Text('لوحة اختيار الألوان الكاملة'),
          content: SizedBox(width: 420, child: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: 170, child: Row(children: [
                SizedBox(width: 48, child: RotatedBox(quarterTurns: 3, child: Slider(
                  value: hsv.hue, min: 0, max: 360, activeColor: current,
                  onChanged: (v) => update(hsv.withHue(v)),
                ))),
                Expanded(child: LayoutBuilder(builder: (context, constraints) => GestureDetector(
                  onPanDown: (d) => update(hsv.withSaturation((d.localPosition.dx / constraints.maxWidth).clamp(0.0,1.0)).withValue((1-d.localPosition.dy / constraints.maxHeight).clamp(0.0,1.0))),
                  onPanUpdate: (d) => update(hsv.withSaturation((d.localPosition.dx / constraints.maxWidth).clamp(0.0,1.0)).withValue((1-d.localPosition.dy / constraints.maxHeight).clamp(0.0,1.0))),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.black26),
                      gradient: LinearGradient(colors: [HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor(), Colors.white]),
                    ),
                    child: DecoratedBox(decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.black]),
                    )),
                  ),
                ))),
              ])),
              const SizedBox(height: 8),
              Text('درجة اللون الحالية: $hex', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Row(children: [
                Container(width: 42, height: 34, decoration: BoxDecoration(color: current, borderRadius: BorderRadius.circular(7), border: Border.all(color: Colors.black26))),
                const SizedBox(width: 8),
                Expanded(child: TextFormField(
      textAlignVertical: TextAlignVertical.center,                  initialValue: hex, textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'كود HEX', hintText: '#3E007D'),
                  onChanged: (v) {
                    final normalized = v.startsWith('#') ? v : '#$v';
                    if (RegExp(r'^#(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$').hasMatch(normalized)) {
                      current = _appearanceColor(normalized); hsv = HSVColor.fromColor(current); hex = normalized.toUpperCase(); refresh(() {});
                    }
                  },
                )),
              ]),
              const SizedBox(height: 6),
              Slider(value: hsv.saturation, onChanged: (v) => update(hsv.withSaturation(v))),
              Slider(value: hsv.value, onChanged: (v) => update(hsv.withValue(v))),
            ],
          ))),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, current), child: const Text('اعتماد اللون')),
          ],
        );
      }),
    );
    if (selected == null || !mounted) return;
    final hex = '#${selected.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
    setState(() {
      if (fontStyle) {
        final style = _fontStyle(policy)..['color'] = hex;
        policy['value'] = jsonEncode(style);
      } else { policy['value'] = hex; }
      _appearanceColorController(policy, fontStyle: fontStyle).text = hex;
    });
  }

  TextEditingController _appearanceSizeController(Map<String, dynamic> policy) {
    final key = (policy['key'] ?? '').toString();
    final value = (_fontStyle(policy)['size'] ?? 10).toString();
    final controller = _appearanceSizeControllers.putIfAbsent(key, () => TextEditingController(text: value));
    if (controller.text != value) {
      controller.value = TextEditingValue(text: value, selection: TextSelection.collapsed(offset: value.length));
    }
    return controller;
  }

  TextEditingController _appearanceColorController(Map<String, dynamic> policy, {bool fontStyle = false}) {
    final key = (policy['key'] ?? '').toString();
    final value = fontStyle ? (_fontStyle(policy)['color'] ?? '#3E007D').toString() : (policy['value'] ?? '#FFFFFF').toString();
    final controller = _appearanceColorControllers.putIfAbsent(key, () => TextEditingController(text: value));
    if (controller.text != value) {
      controller.value = TextEditingValue(text: value, selection: TextSelection.collapsed(offset: value.length));
    }
    return controller;
  }

  Widget _appearanceColorEditor(Map<String, dynamic> policy, {bool fontStyle = false, double width = 150}) {
    final style = fontStyle ? _fontStyle(policy) : <String, dynamic>{};
    final value = (fontStyle ? style['color'] : policy['value'] ?? '#FFFFFF').toString();
    return SizedBox(width: width, height: 40, child: Row(children: [
      SizedBox(width: width - 66, height: 40, child: TextField(
      textAlignVertical: TextAlignVertical.center,
        controller: _appearanceColorController(policy, fontStyle: fontStyle),
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 9),
        decoration: const InputDecoration(isDense: true, constraints: BoxConstraints(minHeight: 32, maxHeight: 32), contentPadding: EdgeInsets.symmetric(horizontal: 2, vertical: 4), border: OutlineInputBorder()),
        onChanged: (v) => setState(() {
          if (fontStyle) {
            final next = _fontStyle(policy)..['color'] = v;
            policy['value'] = jsonEncode(next);
          } else {
            policy['value'] = v;
          }
        }),
      )),
      const SizedBox(width: 3),
      SizedBox(width: 22, height: 40, child: IconButton(
        padding: EdgeInsets.zero, visualDensity: VisualDensity.compact, tooltip: 'لوحة الألوان',
        onPressed: () => _chooseAppearanceColor(policy, fontStyle: fontStyle),
        icon: const Icon(Icons.palette_outlined, size: 17),
      )),
      const SizedBox(width: 3),
      Container(width: 4, height: 4, decoration: BoxDecoration(
        color: _appearanceColor(value), shape: BoxShape.circle, border: Border.all(color: Colors.black26),
      )),
    ]));
  }

  Widget _appearanceFontStyleEditor(Map<String, dynamic> policy) {
    final style = _fontStyle(policy);
    final font = (style['font'] ?? 'Tajawal').toString();
    final bold = style['bold'] == true;
    return SizedBox(height: 40, child: Row(children: [
      SizedBox(width: 106, height: 40, child: DropdownButtonFormField<String>(
        value: _registeredFonts.contains(font) ? font : (_registeredFonts.isEmpty ? null : _registeredFonts.first),
        isExpanded: true, isDense: true, itemHeight: 48, menuMaxHeight: 240,
        decoration: const InputDecoration(isDense: true, constraints: BoxConstraints(minHeight: 32, maxHeight: 32), contentPadding: EdgeInsets.symmetric(horizontal: 3, vertical: 4), border: OutlineInputBorder()),
        items: _registeredFonts.map((family) => DropdownMenuItem(value: family, child: Text(family, style: const TextStyle(fontSize: 9), overflow: TextOverflow.ellipsis))).toList(),
        onChanged: (v) { if (v != null) setState(() { final next = _fontStyle(policy)..['font'] = v; policy['value'] = jsonEncode(next); }); },
      )),
      const SizedBox(width: 3),
      SizedBox(width: 53, height: 40, child: TextField(
      textAlignVertical: TextAlignVertical.center,
        controller: _appearanceSizeController(policy), textAlign: TextAlign.center, keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: const TextStyle(fontSize: 9),
        decoration: const InputDecoration(isDense: true, constraints: BoxConstraints(minHeight: 32, maxHeight: 32), contentPadding: EdgeInsets.symmetric(horizontal: 2, vertical: 4), border: OutlineInputBorder()),
        onChanged: (v) => setState(() { final next = _fontStyle(policy)..['size'] = v; policy['value'] = jsonEncode(next); }),
      )),
      const SizedBox(width: 2),
      SizedBox(width: 32, height: 40, child: Tooltip(message: 'سميك', child: Checkbox(
        value: bold, onChanged: (v) => setState(() { final next = _fontStyle(policy)..['bold'] = v == true; policy['value'] = jsonEncode(next); }),
        visualDensity: const VisualDensity(horizontal: -4, vertical: -4), materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ))),
      const SizedBox(width: 3),
      _appearanceColorEditor(policy, fontStyle: true, width: 100),
    ]));  }

  Widget _buildFontsColorsGrid() {
    final rows = _appearancePolicyKeys.map((key) => values[key]).whereType<Map<String, dynamic>>().toList();
    Widget headerCell(String label, double width) => SizedBox(width: width, child: Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)));
    Widget header = Card(
      margin: const EdgeInsets.symmetric(vertical: 1, horizontal: 1), elevation: 0, color: const Color(0xFFF5EFFB),      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3), child: SizedBox(width: 1200, child: Row(children: [
        headerCell('م',34), const SizedBox(width:8), headerCell('كود السياسة',82), const SizedBox(width:8),
        headerCell('بيانات السياسة',225), const SizedBox(width:8), headerCell('القيمة / الاختيار',300), const SizedBox(width:4),
        headerCell('تفعيل',50), const SizedBox(width:4), headerCell('الكل',62), const SizedBox(width:4),
        headerCell('اختيار',44), const SizedBox(width:4), headerCell('عدد المحدد',58),
      ]))),
    );    return Scrollbar(controller: _policyVerticalController, thumbVisibility: true, scrollbarOrientation: ScrollbarOrientation.left,
      child: Scrollbar(controller: _policyHorizontalController, thumbVisibility: true, scrollbarOrientation: ScrollbarOrientation.bottom,
        child: SingleChildScrollView(controller: _policyHorizontalController, scrollDirection: Axis.horizontal,
          child: SizedBox(width: 1254, child: Column(children: [
            header,
            Expanded(child: ListView(controller: _policyVerticalController, padding: const EdgeInsets.fromLTRB(5,1,5,3), children: [
            ...List.generate(rows.length, (index) {
              final p = rows[index];              final key = (p['key'] ?? '').toString();
              Widget editor;
              if (key == 'appearance.theme_preset' || key == 'appearance.dark_mode') {
                final isTheme = key == 'appearance.theme_preset';
                final current = (p['value'] ?? (isTheme ? 'glossy' : 'false')).toString();
                editor = SizedBox(width: 150, height: 40, child: DropdownButtonFormField<String>(
                  value: current,
                  isExpanded: true, isDense: true, itemHeight: 40,
                  decoration: const InputDecoration(isDense: true, constraints: BoxConstraints(minHeight:32,maxHeight:32), contentPadding: EdgeInsets.symmetric(horizontal:6,vertical:4), border: OutlineInputBorder()),
                  items: isTheme
                    ? const [DropdownMenuItem(value:'glossy',child:Text('Glossy فاخر')),DropdownMenuItem(value:'classic',child:Text('Classic كلاسيكي'))]
                    : const [DropdownMenuItem(value:'false',child:Text('إيقاف')),DropdownMenuItem(value:'true',child:Text('تشغيل'))],
                  onChanged: (v) { if (v != null) setState(() => p['value'] = v); },
                ));
              } else if (key == 'appearance.language') {
                editor = SizedBox(width: 150, height: 40, child: DropdownButtonFormField<String>(
                  value: (p['value'] ?? 'العربية').toString(),
                  isExpanded: true, isDense: true, itemHeight: 48,
                  decoration: const InputDecoration(isDense: true, constraints: BoxConstraints(minHeight:32,maxHeight:32), contentPadding: EdgeInsets.symmetric(horizontal:6,vertical:4), border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value:'العربية', child: Text('اللغة العربية')),
                    DropdownMenuItem(value:'الإنجليزية', child: Text('اللغة الإنجليزية')),
                  ],
                  onChanged: (v) { if (v != null) setState(() => p['value'] = v); },
                ));
              } else if (key == 'appearance.header_background' || key == 'appearance.screen_background') {
                editor = _appearanceColorEditor(p, width: 150);
              } else {
                editor = _appearanceFontStyleEditor(p);
              }
              return Card(
                margin: const EdgeInsets.symmetric(vertical:1,horizontal:1), elevation:0,
                shape: RoundedRectangleBorder(side: BorderSide(color: Colors.deepPurple.withValues(alpha:.16)), borderRadius: BorderRadius.circular(6)),
                child: SizedBox(height:50, child: Padding(padding: const EdgeInsets.symmetric(horizontal:5,vertical:4),
                  child: SizedBox(width:1200, child: Row(children: [
                    SizedBox(width:34, child: Text('${index+1}', textAlign:TextAlign.center,
        style:const TextStyle(fontSize:10))),
                    const SizedBox(width:8),
                    SizedBox(width:82, child: Text(_programPolicyCode(key), textAlign:TextAlign.center,
        style:const TextStyle(fontSize:10,fontWeight:FontWeight.w700))),
                    const SizedBox(width:8),
                    SizedBox(width:225, child: Text((p['ar'] ?? '').toString(), maxLines:2, overflow:TextOverflow.ellipsis, style:const TextStyle(fontSize:10,fontWeight:FontWeight.w600))),
                    const SizedBox(width:8),
                    SizedBox(width:300, child: Align(alignment:AlignmentDirectional.centerStart, child:editor)),
                    const SizedBox(width:4),
                    SizedBox(width:50, child: Center(child: Checkbox(value:true,onChanged:null,activeColor:Colors.green,fillColor:const WidgetStatePropertyAll<Color>(Colors.green),visualDensity:const VisualDensity(horizontal:-4,vertical:-4),materialTapTargetSize:MaterialTapTargetSize.shrinkWrap))),
                    const SizedBox(width:4),
                    SizedBox(width:62, child: Center(child: Checkbox(value:true,onChanged:null,activeColor:Colors.green,fillColor:const WidgetStatePropertyAll<Color>(Colors.green),visualDensity:const VisualDensity(horizontal:-4,vertical:-4),materialTapTargetSize:MaterialTapTargetSize.shrinkWrap))),
                    const SizedBox(width:4),
                    const SizedBox(width:44),
                    const SizedBox(width:4),
                    const SizedBox(width:58, child: Text('—',textAlign:TextAlign.center,
        style:TextStyle(fontSize:9))),
                  ])),
                )),
              );
            }),
            const Padding(padding:EdgeInsets.all(6),child:Text('الخطوط المعروضة مأخوذة من الخطوط المحفوظة في إعدادات الشركة بقاعدة البيانات. يمكن تعديل القيم ثم الضغط على حفظ.',style:TextStyle(fontSize:10,color:Color(0xFF3E007D)))),
          ])),
          ])),
        ),
      ),
    );
  }

  Map<String, int> _layoutDimensions(Map<String, dynamic> policy) {
    try {
      final decoded = jsonDecode((policy['value'] ?? '').toString());
      if (decoded is Map) {
        return {
          'row_height': int.tryParse((decoded['row_height'] ?? 36).toString()) ?? 36,
          'field_height': 32,
          'column_spacing': 2,
          'vertical_spacing': 2,
        };
      }
    } catch (_) {}
    return {'row_height': 36, 'field_height': 32, 'column_spacing': 2, 'vertical_spacing': 2};
  }

  void _updateLayoutDimension(Map<String, dynamic> policy, String key, int value) {
    final dimensions = _layoutDimensions(policy);
    dimensions[key] = key == 'column_spacing' ? 2 : value;
    policy['value'] = jsonEncode(dimensions);
    setState(() {});
  }

  Widget _layoutDimensionSelector(Map<String, dynamic> policy) {
    final dimensions = _layoutDimensions(policy);
    Widget selector(String label, String key, List<int> options) => SizedBox(
      width: 140,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        DropdownButtonFormField<int>(
          value: options.contains(dimensions[key]) ? dimensions[key] : options.first,          isExpanded: true, isDense: true, itemHeight: 48,
          decoration: const InputDecoration(
            isDense: true,
            constraints: BoxConstraints(minHeight: 32, maxHeight: 32),
            contentPadding: EdgeInsets.symmetric(horizontal: 5, vertical: 4),
            border: OutlineInputBorder(),
          ),
          style: const TextStyle(fontSize: 10, color: Colors.black87),          items: options.map((v) => DropdownMenuItem<int>(value: v, child: Text('$v بكسل', maxLines: 1, overflow: TextOverflow.ellipsis))).toList(),
          onChanged: (v) { if (v != null) _updateLayoutDimension(policy, key, v); },
        ),
      ]),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,      children: [
        selector('ارتفاع الصفوف', 'row_height', [36]),
        const SizedBox(height: 3),
        selector('ارتفاع الخانات', 'field_height', [32]),
        const SizedBox(height: 3),
        selector('المسافة بين الأعمدة', 'column_spacing', [2]),
        const SizedBox(height: 3),
        selector('المسافة أعلى وأسفل الخانة', 'vertical_spacing', [2]),
      ],
    );  }

  String policySearch = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    _policyHorizontalController.dispose();
    _policyVerticalController.dispose();
    _programNameController.dispose();
    for (final controller in _appearanceColorControllers.values) { controller.dispose(); }
    for (final controller in _codePolicyPrefixControllers.values) { controller.dispose(); }
    for (final controller in _codePolicyDigitsControllers.values) { controller.dispose(); }
    for (final controller in _geoCodePrefixControllers.values) { controller.dispose(); }
    for (final controller in _appearanceSizeControllers.values) { controller.dispose(); }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = policySearch.trim().toLowerCase();
    final list = values.values.where((p) {
      if (tabs[tab] != 'الكل' && p['category'] != tabs[tab]) return false;
      if (query.isEmpty) return true;
      final ar = (p['ar'] ?? '').toString().toLowerCase();
      final en = (p['en'] ?? '').toString().toLowerCase();
      final key = (p['key'] ?? '').toString().toLowerCase();
      return ar.contains(query) || en.contains(query) || key.contains(query);
    }).toList();
    list.sort((a, b) {
      final aCode = _programPolicyCode((a['key'] ?? '').toString());
      final bCode = _programPolicyCode((b['key'] ?? '').toString());
      if (aCode.isEmpty) return bCode.isEmpty ? 0 : 1;
      if (bCode.isEmpty) return -1;
      return aCode.compareTo(bCode);
    });

    return PopScope(
      canPop: !_hasUnsavedChanges,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final shouldPop = await _onWillPop();
        if (shouldPop && mounted) Navigator.of(context).pop();
      },
      child: Column(children: [
      Container(
        color: const Color(0xFF3E007D),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Icon(Icons.policy_outlined, color: Color(0xFFFFA015), size: 23),
            const SizedBox(width: 6),
            const Expanded(child: Text('سياسات البرنامج', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 17))),
            SizedBox(width: 190, height: 40, child: TextField(
      textAlignVertical: TextAlignVertical.center,
              controller: _searchController,              style: const TextStyle(fontSize: 11),
              textInputAction: TextInputAction.search,
              onSubmitted: (v) => setState(() => policySearch = v),
              decoration: InputDecoration(
                hintText: 'ابحث باسم السياسة...',
                hintStyle: const TextStyle(fontSize: 10),
                filled: true, fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(5), borderSide: BorderSide.none),
                isDense: true,
              ),
            )),
            const SizedBox(width: 3),
            SizedBox(height: 40, child: FilledButton.tonalIcon(
              onPressed: () => setState(() => policySearch = _searchController.text),
              icon: const Icon(Icons.search, size: 15),
              label: const Text('بحث', style: TextStyle(fontSize: 11)),
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8), visualDensity: VisualDensity.compact),
            )),
          ]),
          SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
            ErpQuickTaskButton(label: 'تحديث', icon: Icons.refresh_rounded, compact: true, onPressed: loading || _hasUnsavedChanges ? null : _refreshCurrentTab),
            ErpQuickTaskButton(label: 'إضافة', icon: Icons.add_circle_outline_rounded, compact: true, onPressed: null),
            ErpQuickTaskButton(label: 'حفظ', icon: Icons.save_outlined, compact: true, onPressed: saving || !_isEditing ? null : _saveCurrentTab),
            ErpQuickTaskButton(label: 'تعديل', icon: Icons.edit_outlined, compact: true, onPressed: loading || _isEditing ? null : _editCurrentTab),
            ErpQuickTaskButton(label: 'حذف', icon: Icons.delete_outline_rounded, compact: true, onPressed: null),
            ErpQuickTaskButton(label: 'معاينة', icon: Icons.preview_outlined, compact: true, onPressed: _previewCurrentTab),
            ErpQuickTaskButton(label: 'طباعة', icon: Icons.print_outlined, compact: true, onPressed: _printCurrentPolicies),
            ErpQuickTaskButton(label: 'Excel', icon: Icons.table_view_outlined, compact: true, onPressed: _exportCurrentExcel),
            ErpQuickTaskButton(label: 'PDF', icon: Icons.picture_as_pdf_outlined, compact: true, onPressed: _exportCurrentPdf),
          ])),
        ]),
      ),      if (error != null) Padding(padding: const EdgeInsets.all(4), child: Text(error!, style: const TextStyle(color: Colors.red, fontSize: 11))),
      if (message != null) Padding(padding: const EdgeInsets.all(4), child: Text(message!, style: const TextStyle(color: Colors.green, fontSize: 11))),
      SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: List.generate(tabs.length, (i) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
        child: ChoiceChip(label: Text(tabs[i]), selected: tab == i, onSelected: (_) => _selectPolicyTab(i), visualDensity: VisualDensity.compact, materialTapTargetSize: MaterialTapTargetSize.shrinkWrap),
      )))),
      Expanded(
        child: tab == 8
                ? _buildFontsColorsGrid()                    : loading
                ? const Center(child: CircularProgressIndicator())
                : list.isEmpty
                    ? Center(child: Text(query.isEmpty ? 'لا توجد سياسات في هذه المجموعة.' : 'لا توجد سياسات تطابق البحث.', style: const TextStyle(fontSize: 12)))
                    : Scrollbar(
                      controller: _policyVerticalController,
                      thumbVisibility: true,                      scrollbarOrientation: ScrollbarOrientation.left,
                      child: Scrollbar(
                        controller: _policyHorizontalController,
                        thumbVisibility: true,
                        scrollbarOrientation: ScrollbarOrientation.bottom,
                        child: SingleChildScrollView(
                          controller: _policyHorizontalController,
                          scrollDirection: Axis.horizontal,
                          child: SizedBox(width: 1200, child: Column(children: [
                                                      Card(
                            margin: const EdgeInsets.symmetric(vertical: 1, horizontal: 1),
                            elevation: 0, color: const Color(0xFFF5EFFB),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                              child: SizedBox(width: 1254, child: Row(children: const [
                                SizedBox(width: 34, child: Text('م', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
                                SizedBox(width: 8),
                                SizedBox(width: 82, child: Text('كود السياسة', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
                                SizedBox(width: 8),
                                SizedBox(width: 225, child: Text('بيانات السياسة', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
                                SizedBox(width: 8),
                                SizedBox(width: 300, child: Text('القيمة / الاختيار', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
                                SizedBox(width: 4),
                                SizedBox(width: 50, child: Text('إلزامي', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
                                SizedBox(width: 4),
                                SizedBox(width: 50, child: Text('تفعيل', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
                                SizedBox(width: 4),
                                SizedBox(width: 62, child: Text('الكل', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
                                SizedBox(width: 4),
                                SizedBox(width: 44, child: Text('اختيار', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
                                SizedBox(width: 4),
                                SizedBox(width: 58, child: Text('عدد المحدد', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
                              ])),
                            ),
                          ),

                            Expanded(child: ListView(
                        controller: _policyVerticalController,                        padding: const EdgeInsets.fromLTRB(5, 1, 5, 3),
                        children: [
                          ...List.generate(list.length, (index) {
                            final p = list[index];
                            final mandatory = p['mandatory'] == true;
                            final all = p['all'] == true;
                            final options = (p['options'] as List?)?.cast<String>() ?? const <String>[];
                            final policyCode = _programPolicyCode((p['key'] ?? '').toString());
                            Widget checkColumn(String label, bool value, ValueChanged<bool?>? onChanged, double width) => SizedBox(
                              width: width,
                              height: 32,
                              child: Center(child: Tooltip(message: label, child: Checkbox(value: value, onChanged: onChanged, activeColor: onChanged == null && value ? Colors.green : null, fillColor: onChanged == null && value ? const WidgetStatePropertyAll<Color>(Colors.green) : null, visualDensity: const VisualDensity(horizontal: -4, vertical: -4), materialTapTargetSize: MaterialTapTargetSize.shrinkWrap))),
                            );
                            return Card(
                              margin: const EdgeInsets.symmetric(vertical: 1, horizontal: 1),
                              elevation: 0,
                              shape: RoundedRectangleBorder(side: BorderSide(color: Colors.deepPurple.withValues(alpha: 0.16)), borderRadius: BorderRadius.circular(6)),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                child: IgnorePointer(ignoring: !_isEditing, child: SizedBox(width: 1254, child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
                                  SizedBox(width: 34, child: Text((index + 1).toString(), textAlign: TextAlign.center, style: const TextStyle(fontSize: 10))),
                                  const SizedBox(width: 8),
                                  SizedBox(width: 82, child: Text(policyCode, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600))),
                                  const SizedBox(width: 8),
                                  SizedBox(width: 225, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(p['ar'].toString(), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                                                                      ])),
                                  const SizedBox(width: 8),
                                  SizedBox(width: 300, child: ((p['key'] as String).startsWith('geo_code.') || (p['key'] as String).startsWith('category_code.') || p['key'] == 'brand_code')
                                    ? _geoCodeEditor(p)
                                    : p['key'] == 'customer_code'
                                      ? _customerCodeEditor(p)
                                      : p['key'] == 'item_code'
                                      ? _itemCodeEditor(p)
                                      : p['key'] == 'code_generation_registry'
                                      ? const Text('إعدادات التكويد المركزي', style: TextStyle(fontSize:10,fontWeight:FontWeight.w600))
                                      : ((p['key'] as String) == 'activity_code' || (p['key'] as String).startsWith('code_policy.') || (p['key'] as String).startsWith('code_type.'))
                                      ? _codePolicyEditor(p)
                                      : p['key'] == 'visual_identity.program_name'
                                    ? TextField(
      textAlignVertical: TextAlignVertical.center,
                                        controller: _programNameController,
                                        maxLines: 1,
                                        style: const TextStyle(fontSize: 11),
                                        decoration: const InputDecoration(isDense: true, constraints: BoxConstraints(minHeight: 32, maxHeight: 32), contentPadding: EdgeInsets.symmetric(horizontal: 7, vertical: 5), border: OutlineInputBorder(), hintText: 'سلسلة'),
                                        onChanged: (v) => p['value'] = v,
                                      )                                    : p['key'] == 'visual_identity.logo'
                                    ? Row(children: [
                                        if (_programLogoBase64 != null) Container(width: 34, height: 34, margin: const EdgeInsetsDirectional.only(end: 5), decoration: BoxDecoration(border: Border.all(color: Colors.black12), borderRadius: BorderRadius.circular(5)), child: ClipRRect(borderRadius: BorderRadius.circular(5), child: Image.memory(base64Decode(_programLogoBase64!), fit: BoxFit.contain))),
                                        OutlinedButton.icon(onPressed: _pickProgramLogo, icon: const Icon(Icons.upload_file, size: 15), label: const Text('اختيار الشعار', style: TextStyle(fontSize: 10)), style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 7), visualDensity: VisualDensity.compact)),
                                        if (_programLogoBase64 != null) IconButton(onPressed: () => setState(() { _programLogoBase64 = null; _programLogoMime = null; p['value'] = ''; }), icon: const Icon(Icons.delete_outline, color: Colors.red, size: 18), visualDensity: VisualDensity.compact, padding: EdgeInsets.zero),
                                      ])
                                    : p['key'] == 'ui_layout_standard'
                                    ? _layoutDimensionSelector(p)
                                    : p['key'] == 'fiscal_year'
                                    ? Row(children: [
                                        Expanded(child: TextFormField(
      textAlignVertical: TextAlignVertical.center,
                                          key: ValueKey('fiscal-from-' + (p['value'] ?? '').toString()),                                          initialValue: ((p['value'] ?? '01/01 - 12/31').toString().split(' - ').first),
                                          decoration: const InputDecoration(isDense: true, constraints: BoxConstraints(minHeight: 32, maxHeight: 32), contentPadding: EdgeInsets.symmetric(horizontal: 5, vertical: 4), border: OutlineInputBorder()),
                                          style: const TextStyle(fontSize: 10),
                                          onChanged: (v) {
                                            final parts = (p['value'] ?? '01/01 - 12/31').toString().split(' - ');
                                            p['value'] = '${v.trim()} - ${parts.length > 1 ? parts[1] : '12/31'}';
                                          },
                                        )),                                        const SizedBox(width: 4),
                                        Expanded(child: TextFormField(
      textAlignVertical: TextAlignVertical.center,
                                          key: ValueKey('fiscal-to-' + (p['value'] ?? '').toString()),
                                          initialValue: ((p['value'] ?? '01/01 - 12/31').toString().split(' - ').length > 1 ? (p['value'] ?? '01/01 - 12/31').toString().split(' - ')[1] : '12/31'),
                                          decoration: const InputDecoration(isDense: true, constraints: BoxConstraints(minHeight: 32, maxHeight: 32), contentPadding: EdgeInsets.symmetric(horizontal: 5, vertical: 4), border: OutlineInputBorder()),
                                          style: const TextStyle(fontSize: 10),
                                          onChanged: (v) {
                                            final parts = (p['value'] ?? '01/01 - 12/31').toString().split(' - ');
                                            p['value'] = '${parts.first} - ${v.trim()}';
                                          },                                        )),
                                      ])
                                    : (p['key'] as String).startsWith('trader_market.') && options.isEmpty
                                      ? TextFormField(
      textAlignVertical: TextAlignVertical.center,
                                          key: ValueKey('market-policy-' + (p['value'] ?? '').toString()),
                                          initialValue: p['value']?.toString() ?? '24',
                                          decoration: const InputDecoration(isDense: true, constraints: BoxConstraints(minHeight: 32, maxHeight: 32), contentPadding: EdgeInsets.symmetric(horizontal: 5, vertical: 4), border: OutlineInputBorder()),
                                          keyboardType: TextInputType.number,
                                          style: const TextStyle(fontSize: 10),
                                          onChanged: (v) => p['value'] = v,
                                        )
                                      : p['key'] == 'supplier_bonus_variance'
                                      ? TextFormField(
      textAlignVertical: TextAlignVertical.center,
                                          key: ValueKey('variance-' + (p['value'] ?? '').toString()),
                                          initialValue: p['value']?.toString() ?? '',
                                          decoration: const InputDecoration(isDense: true, constraints: BoxConstraints(minHeight: 32, maxHeight: 32), contentPadding: EdgeInsets.symmetric(horizontal: 5, vertical: 4), border: OutlineInputBorder()),
                                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                          style: const TextStyle(fontSize: 10),
                                          onChanged: (v) => p['value'] = v,
                                        )
                                      : options.isNotEmpty
                                        ? DropdownButtonFormField<String>(
                                            value: options.contains(p['value']) ? p['value'] as String : options.first,
                                            isExpanded: true, isDense: true, itemHeight: 48,
                                            decoration: const InputDecoration(isDense: true, constraints: BoxConstraints(minHeight: 32, maxHeight: 32), contentPadding: EdgeInsets.symmetric(horizontal: 5, vertical: 4), border: OutlineInputBorder()),
                                            style: const TextStyle(fontSize: 10, color: Colors.black87),
                                            items: options.map((v) => DropdownMenuItem(value: v, child: Text(p['key']=='inventory.stocktake.valuation_basis' ? (v=='sale'?'سعر البيع':'سعر الشراء') : v, maxLines: 1, overflow: TextOverflow.ellipsis))).toList(),
                                            onChanged: (v) => setState(() => p['value'] = v),
                                          )
                                        : Text((p['value'] ?? '').toString().isEmpty ? '—' : (p['value'] ?? '').toString(), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10))),
                                  const SizedBox(width: 4),
                                  checkColumn('إلزامي', mandatory, (v) => setState(() { p['mandatory'] = v == true; if (v == true) { p['enabled'] = true; p['all'] = true; p['user_ids'] = <String>[]; } }), 50),
                                  const SizedBox(width: 4),
                                  checkColumn('تفعيل', mandatory || p['enabled'] == true, mandatory ? null : (v) => setState(() => p['enabled'] = v == true), 50),
                                  const SizedBox(width: 4),
                                  checkColumn('الكل', mandatory || all, mandatory ? null : (v) => setState(() { p['all'] = v == true; if (v == true) p['user_ids'] = <String>[]; }), 62),
                                  const SizedBox(width: 4),
                                  SizedBox(width: 44, height: 32, child: Focus(
                                    onKeyEvent: (node, event) {
                                      if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.f1 && !mandatory && !all) { _pickUsers(p); return KeyEventResult.handled; }
                                      return KeyEventResult.ignored;
                                    },
                                    child: OutlinedButton(
                                      onPressed: mandatory || all ? null : () => _pickUsers(p),
                                      style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4), visualDensity: VisualDensity.compact, tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                                      child: const Text('اختيار', textAlign: TextAlign.center, maxLines: 1, style: TextStyle(fontSize: 9, height: 1.0)),
                                    ),
                                  )),
                                  const SizedBox(width: 4),
                                  SizedBox(width: 58, child: Text(mandatory ? '—' : (p['user_ids'] as List).length.toString(), textAlign: TextAlign.center, style: const TextStyle(fontSize: 9))),
                                ]))),
                              ),
                            );
                          }),
                          if (tab == 2) ...[
                            const SizedBox(height: 6),
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              child: Text(
                                'إعدادات الأبعاد قابلة للتغيير من سياسة «المعيار الموحد لارتفاع الخانات والصفوف والمسافات بين الأعمدة»، ثم اضغط حفظ لتثبيت القيم.',
                                style: TextStyle(fontSize: 10, color: Color(0xFF3E007D), fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ],
                          )),
                          ])),
                        ),
                      ),
                    ),
      ),
    ]));
  }
}