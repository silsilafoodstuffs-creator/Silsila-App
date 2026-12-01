import 'package:excel/excel.dart' as excel;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/erp_excel_export_service.dart';
import '../services/erp_geographic_data_repository.dart';
import '../widgets/erp_center_toast.dart';
import '../widgets/erp_quick_task_button.dart';

/// Customer, supplier and shipping-company master data screens backed by erp_parties.
class ErpPartiesScreen extends StatefulWidget {
  const ErpPartiesScreen({super.key, this.initialCompanyId, this.initialKind = 'customer'});
  final String? initialCompanyId;
  final String initialKind;
  @override
  State<ErpPartiesScreen> createState() => _ErpPartiesScreenState();
}

class _ErpPartiesScreenState extends State<ErpPartiesScreen> {
  static const purple = Color(0xFF3E007D);
  static const countries = <String>[
    "مصر",
    "السعودية",
    "الإمارات العربية المتحدة",
    "الكويت",
    "قطر",
    "البحرين",
    "عُمان",
    "الأردن",
    "العراق",
    "لبنان",
    "سوريا",
    "فلسطين",
    "اليمن",
    "ليبيا",
    "السودان",
    "المغرب",
    "الجزائر",
    "تونس",
    "Afghanistan",
    "Albania",
    "Algeria",
    "Andorra",
    "Angola",
    "Antigua and Barbuda",
    "Argentina",
    "Armenia",
    "Australia",
    "Austria",
    "Azerbaijan",
    "Bahamas",
    "Bangladesh",
    "Barbados",
    "Belarus",
    "Belgium",
    "Belize",
    "Benin",
    "Bhutan",
    "Bolivia",
    "Bosnia and Herzegovina",
    "Botswana",
    "Brazil",
    "Brunei",
    "Bulgaria",
    "Burkina Faso",
    "Burundi",
    "Cabo Verde",
    "Cambodia",
    "Cameroon",
    "Canada",
    "Central African Republic",
    "Chad",
    "Chile",
    "China",
    "Colombia",
    "Comoros",
    "Congo (Republic of the)",
    "Costa Rica",
    "Côte d’Ivoire",
    "Croatia",
    "Cuba",
    "Cyprus",
    "Czechia",
    "Democratic Republic of the Congo",
    "Denmark",
    "Djibouti",
    "Dominica",
    "Dominican Republic",
    "Ecuador",
    "El Salvador",
    "Equatorial Guinea",
    "Eritrea",
    "Estonia",
    "Eswatini",
    "Ethiopia",
    "Fiji",
    "Finland",
    "France",
    "Gabon",
    "Gambia",
    "Georgia",
    "Germany",
    "Ghana",
    "Greece",
    "Grenada",
    "Guatemala",
    "Guinea",
    "Guinea-Bissau",
    "Guyana",
    "Haiti",
    "Honduras",
    "Hungary",
    "Iceland",
    "India",
    "Indonesia",
    "Iran",
    "Ireland",
    "Israel",
    "Italy",
    "Jamaica",
    "Japan",
    "Kazakhstan",
    "Kenya",
    "Kiribati",
    "Kyrgyzstan",
    "Laos",
    "Latvia",
    "Lesotho",
    "Liberia",
    "Liechtenstein",
    "Lithuania",
    "Luxembourg",
    "Madagascar",
    "Malawi",
    "Maldives",
    "Mali",
    "Malta",
    "Marshall Islands",
    "Mauritania",
    "Mauritius",
    "Mexico",
    "Micronesia",
    "Moldova",
    "Monaco",
    "Mongolia",
    "Montenegro",
    "Mozambique",
    "Myanmar",
    "Namibia",
    "Nauru",
    "Nepal",
    "Netherlands",
    "New Zealand",
    "Nicaragua",
    "Niger",
    "Nigeria",
    "North Korea",
    "North Macedonia",
    "Norway",
    "Palau",
    "Panama",
    "Papua New Guinea",
    "Paraguay",
    "Peru",
    "Philippines",
    "Poland",
    "Portugal",
    "Romania",
    "Russia",
    "Rwanda",
    "Saint Kitts and Nevis",
    "Saint Lucia",
    "Saint Vincent and the Grenadines",
    "Samoa",
    "San Marino",
    "Sao Tome and Principe",
    "Senegal",
    "Serbia",
    "Seychelles",
    "Sierra Leone",
    "Slovakia",
    "Slovenia",
    "Solomon Islands",
    "Somalia",
    "South Africa",
    "South Korea",
    "South Sudan",
    "Spain",
    "Suriname",
    "Sweden",
    "Switzerland",
    "Tajikistan",
    "Tanzania",
    "Thailand",
    "Timor-Leste",
    "Togo",
    "Tonga",
    "Trinidad and Tobago",
    "Turkmenistan",
    "Tuvalu",
    "Uganda",
    "Ukraine",
    "United Kingdom",
    "United States",
    "Uruguay",
    "Uzbekistan",
    "Vanuatu",
    "Vatican City",
    "Venezuela",
    "Vietnam",
    "Zambia",
    "Zimbabwe",
    "Argentina",
    "Saudi Arabia",
    "United Arab Emirates",
    "United States of America",
    "United Kingdom of Great Britain and Northern Ireland"
  ];
  SupabaseClient? get db { try { return Supabase.instance.client; } catch (_) { return null; } }
  String? companyId;
  late String kind;
  bool loading = false, saving = false, editing = false;
  String? error, message;
  List<Map<String,dynamic>> rows = [], geos = [], classifications = [], reps = [];
  List<Map<String,dynamic>> activityTypes = [], partyActivityRows = [];
  String? selectedLinkActivity, selectedLinkArea, selectedLinkClassification;
  bool savingPartyActivity = false;
  final Map<String,TextEditingController> fields = {
    for (final key in ['party_code','name_ar','name_en','address','country','geo_governorate','geo_district','geo_area','customer_type','transaction_type'])
      key: TextEditingController(text: key == 'country' ? 'مصر' : key == 'transaction_type' ? 'نقدي' : ''),
  };
  String? selectedClassification, selectedGovernorate, selectedDistrict, selectedArea, selectedRep;
  String? selectedPartyId, selectedMasterKind;
  @override
  void initState() { super.initState(); companyId=widget.initialCompanyId; kind=['supplier','shipping_company'].contains(widget.initialKind)?widget.initialKind:'customer'; _loadAll(); }
  @override
  void dispose() { for(final c in fields.values){c.dispose();} super.dispose(); }
  String s(dynamic v)=> (v??'').toString();
  Future<void> _loadAll() async {
    final client=db; final cid=companyId;
    if(client==null || cid==null || cid.trim().isEmpty){ if(mounted)setState(()=>error='يجب اختيار شركة نشطة وتسجيل الدخول أولاً.'); return; }
    setState(()=>loading=true);
    try {
      final result=await Future.wait<dynamic>([
        client.from('erp_parties').select('id,party_code,party_name,party_name_en,party_kind,country,address,governorate,district,center,area,geo_area_id,geographic_area_id,customer_type,transaction_type,sales_rep_employee_id,is_active').eq('company_id',cid).or('party_kind.eq.$kind${kind=='shipping_company'?'':',party_kind.eq.both'}').order('party_code').limit(2000),
        ErpGeographicDataRepository.fetchActive(client, cid),
        client.from('erp_party_classifications').select('id,name_ar,name_en,activity_code,classification_code').eq('company_id',cid).eq('party_kind',kind).eq('is_active',true).order('name_ar'),
        client.from('erp_employees').select('id,employee_code,full_name,job_title').eq('company_id',cid).eq('is_active',true).order('full_name'),
        client.from('activity_types').select('code,name,sort_order').eq('is_active',true).order('sort_order'),
      ]);
      if(!mounted)return;
      setState(()=>rows=(result[0] as List).map((e)=>Map<String,dynamic>.from(e)).toList());
      geos=(result[1] as List).map((e)=>Map<String,dynamic>.from(e)).toList();
      classifications=(result[2] as List).map((e)=>Map<String,dynamic>.from(e)).toList();
      reps=(result[3] as List).map((e)=>Map<String,dynamic>.from(e)).where((e){final job=s(e['job_title']).toLowerCase(); return job.contains('مندوب')||job.contains('مبيعات')||job.contains('sales representative')||job.contains('sales rep');}).toList();
      activityTypes=(result[4] as List).map((e)=>Map<String,dynamic>.from(e)).toList();
      if (mounted) setState(() { loading = false; error = null; });
      if(selectedPartyId!=null)await _loadPartyActivities(selectedPartyId!);
    } catch(e) { if (mounted) setState(() { loading = false; error = 'تعذر تحميل البيانات. تأكد من تطبيق ترحيل بيانات الأطراف: $e'; }); }
  }
  List<Map<String,dynamic>> _geoLevel(String level, [String? parent]) => geos.where((g)=>s(g['level'])==level && (parent==null ? g['parent_id']==null : s(g['parent_id'])==parent)).toList();
  Future<void> _new() async {
    setState(() { editing = true; error = null; message = null; selectedPartyId = null; selectedMasterKind = kind; partyActivityRows = []; selectedClassification = null; selectedGovernorate = null; selectedDistrict = null; selectedArea = null; selectedRep = null; });
    for(final e in fields.entries){e.value.text='';}
    fields['country']!.text='مصر'; fields['transaction_type']!.text='نقدي';
    // Leave the generated code empty: the database trigger assigns it atomically
    // during INSERT, avoiding stale previews and duplicate fallback values.
    fields['party_code']!.text='';
  }
  Future<void> _refreshCustomerCode() async {
    // The final customer code is generated by the database from the selected
    // geographic area during save; a client-side preview is not a reservation.
    if (kind == 'customer' && mounted) {
      setState(() => fields['party_code']!.text = '');
    }
  }

  void _select(Map<String,dynamic> row) {
    setState(() { editing = false; selectedPartyId = s(row['id']); selectedMasterKind = s(row['party_kind']); partyActivityRows = []; selectedClassification = classifications.where((c) => s(c['name_ar']) == s(row['customer_type'])).map((c) => s(c['id'])).firstOrNull; selectedGovernorate = geos.where((g) => s(g['name_ar']) == s(row['governorate']) && s(g['level']) == 'governorate').map((g) => s(g['id'])).firstOrNull; selectedRep = s(row['sales_rep_employee_id']).isEmpty ? null : s(row['sales_rep_employee_id']); });
    selectedLinkActivity = null;
    selectedLinkArea = null;
    selectedLinkClassification = null;
    _loadPartyActivities(s(row['id']));
    fields['party_code']!.text=s(row['party_code']); fields['name_ar']!.text=s(row['party_name']); fields['name_en']!.text=s(row['party_name_en']); fields['country']!.text=s(row['country']).isEmpty?'مصر':s(row['country']); fields['address']!.text=s(row['address']); fields['customer_type']!.text=s(row['customer_type']); fields['transaction_type']!.text=s(row['transaction_type']).isEmpty?'نقدي':s(row['transaction_type']);
    final gov=selectedGovernorate; selectedDistrict=geos.where((g)=>s(g['name_ar'])==s(row['district'])&&s(g['parent_id'])==s(gov)).map((g)=>s(g['id'])).firstOrNull;
    selectedArea=s(row['geographic_area_id']).isNotEmpty?s(row['geographic_area_id']):geos.where((g)=>s(g['name_ar'])==s(row['area'])&&s(g['parent_id'])==s(selectedDistrict)).map((g)=>s(g['id'])).firstOrNull;
    setState((){});
  }
  Future<void> _loadPartyActivities(String partyId) async {
    final client=db, cid=companyId;
    if(client==null||cid==null)return;
    try {
      final result=await client.from('erp_party_activities')
        .select('id,activity_code,party_kind,geographic_area_id,classification_id,party_activity_code,is_active')
        .eq('company_id',cid).eq('party_id',partyId).eq('party_kind',kind)
        .order('activity_code');
      if(!mounted||selectedPartyId!=partyId)return;
      setState(()=>partyActivityRows=(result as List).map((e)=>Map<String,dynamic>.from(e)).toList());
    } catch(e) {
      if(mounted)setState(()=>error='تعذر تحميل ارتباطات الأنشطة للطرف: $e');
    }
  }

  Future<void> _savePartyActivity() async {
    final client=db, cid=companyId, partyId=selectedPartyId;
    if(client==null||cid==null||partyId==null)return;
    if(selectedLinkActivity==null||selectedLinkArea==null){
      setState(()=>error='اختر النشاط والمنطقة الجغرافية قبل إضافة الارتباط.');
      return;
    }
    final master=rows.where((r)=>s(r['id'])==partyId).firstOrNull;
    final masterKind=s(master?['party_kind']);
    if(masterKind.isNotEmpty&&masterKind!='both'&&masterKind!=kind){
      setState(()=>error='نوع الطرف الرئيسي لا يسمح بإنشاء هذا الارتباط.');
      return;
    }
    setState(()=>savingPartyActivity=true);
    try {
      await client.from('erp_party_activities').upsert({
        'company_id':cid,'party_id':partyId,'party_kind':kind,
        'activity_code':selectedLinkActivity,'geographic_area_id':selectedLinkArea,
        'classification_id':selectedLinkClassification,
      },onConflict:'company_id,party_id,activity_code,party_kind');
      await _loadPartyActivities(partyId);
      if(mounted)setState(()=>savingPartyActivity=false);
    } catch(e) {
      if(mounted)setState(()=>savingPartyActivity=false);
      if(mounted)setState(()=>error='تعذر حفظ ارتباط النشاط: $e');
    }
  }

  Future<void> _togglePartyActivity(Map<String,dynamic> link) async {
    final client=db, cid=companyId;
    if(client==null||cid==null)return;
    try {
      await client.from('erp_party_activities')
        .update({'is_active':!(link['is_active']==true)})
        .eq('company_id',cid).eq('id',s(link['id']));
      if(selectedPartyId!=null)await _loadPartyActivities(selectedPartyId!);
    } catch(e) {
      if(mounted)setState(()=>error='تعذر تحديث حالة ارتباط النشاط: $e');
    }
  }

  Future<void> _save() async {
    final client=db; if(client==null||companyId==null)return;
    if(fields['name_ar']!.text.trim().isEmpty){setState(()=>error='الاسم العربي مطلوب.');return;}
    if(selectedPartyId!=null&&selectedMasterKind!=null&&selectedMasterKind!='both'){
      final otherKind=kind=='customer'?'supplier':'customer';
      try{
        final linked=await client.from('erp_party_activities').select('id')
          .eq('company_id',companyId!).eq('party_id',selectedPartyId!).eq('party_kind',otherKind).limit(1);
        if((linked as List).isNotEmpty){
          setState(()=>error='لا يمكن تحويل الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ احتفظ بصفة «عميل ومورد».');
          return;
        }
      }catch(e){
        setState(()=>error='تعذر التحقق من ارتباطات الطرف قبل تغيير صفته: $e');
        return;
      }
    }
    setState(() { saving = true; error = null; message = null; });
    final gov=geos.where((g)=>s(g['id'])==selectedGovernorate).firstOrNull;
    final dist=geos.where((g)=>s(g['id'])==selectedDistrict).firstOrNull;
    final area=geos.where((g)=>s(g['id'])==selectedArea).firstOrNull;
    final cls=classifications.where((c)=>s(c['id'])==selectedClassification).firstOrNull;
    final existingParty=selectedPartyId==null?null:rows.where((r)=>s(r['id'])==selectedPartyId).firstOrNull;
    final payload=<String,dynamic>{
      'company_id':companyId,'party_code':selectedPartyId==null?'':fields['party_code']!.text.trim(),'party_name':fields['name_ar']!.text.trim(),
      'party_name_en':fields['name_en']!.text.trim().isEmpty?null:fields['name_en']!.text.trim(),'party_kind':selectedMasterKind??kind,
      'country':fields['country']!.text.trim().isEmpty?'مصر':fields['country']!.text.trim(),'address':fields['address']!.text.trim().isEmpty?null:fields['address']!.text.trim(),
      'governorate':kind=='customer'?(gov==null?null:s(gov['name_ar'])):existingParty?['governorate'],
      'district':kind=='customer'?(dist==null?null:s(dist['name_ar'])):existingParty?['district'],
      'area':kind=='customer'?(area==null?null:s(area['name_ar'])):existingParty?['area'],
      'geographic_area_id':kind=='customer'?selectedArea:existingParty?['geographic_area_id'],
      'customer_type':kind=='customer'?(cls==null?null:s(cls['name_ar'])):existingParty?['customer_type'],
      'transaction_type':kind=='customer'?(fields['transaction_type']!.text.isEmpty?'نقدي':fields['transaction_type']!.text):null,
      'sales_rep_employee_id':kind=='customer'?selectedRep:existingParty?['sales_rep_employee_id'],
    };
    try{
      if(selectedPartyId==null){payload['transaction_type']=kind=='customer'?'نقدي':null;await client.from('erp_parties').insert(payload);}
      else{payload.remove('transaction_type'); payload.remove('party_code'); await client.from('erp_parties').update(payload).eq('id',selectedPartyId!).eq('company_id',companyId!);}
      if (!mounted) return; setState(() { saving = false; editing = false; message = 'تم حفظ بيانات ${kind == 'customer' ? 'العميل' : kind == 'supplier' ? 'المورد' : 'شركة الشحن'} بنجاح.'; }); await _loadAll();
    } catch(e) { if (mounted) setState(() { saving = false; error = 'فشل الحفظ: $e'; }); }
  }
  Future<void> _importPartiesExcel() async {
    final client = db;
    final cid = companyId;
    if (client == null || cid == null || cid.trim().isEmpty) {
      setState(() => error = 'اختر الشركة النشطة أولًا قبل الاستيراد.');
      return;
    }
    if (editing || saving || loading) {
      setState(() => error = 'احفظ التعديلات الحالية وانتظر انتهاء التحميل قبل الاستيراد.');
      return;
    }
    try {
      final picked = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: const ['xlsx'], withData: true);
      if (picked == null || picked.files.isEmpty) return;
      final bytes = picked.files.single.bytes;
      if (bytes == null || bytes.isEmpty) throw StateError('تعذر قراءة ملف Excel.');
      final book = excel.Excel.decodeBytes(bytes);
      final sheet = book.tables.values.firstWhere((s) => s.rows.isNotEmpty, orElse: () => throw StateError('ملف Excel فارغ.'));
      final rawHeaders = sheet.rows.first.map((cell) => (cell?.value?.toString() ?? '').trim()).toList();
      final headerIndex = <String, int>{for (var i = 0; i < rawHeaders.length; i++) rawHeaders[i]: i};
      int col(String label) => headerIndex[label] ?? -1;
      String value(List<excel.Data?> row, String label) {
        final index = col(label);
        return index >= 0 && index < row.length ? (row[index]?.value?.toString().trim() ?? '') : '';
      }
      if (col('الاسم بالعربية') < 0 || (col('الكود') < 0 && col('معرف السجل (لا تعدله)') < 0)) {
        throw StateError('استخدم قالب التصدير نفسه؛ يلزم الاسم والكود أو معرف السجل.');
      }
      final seen = <String>{};
      final failed = <Map<String, dynamic>>[];
      var inserted = 0, updated = 0, duplicates = 0;
      var rowNumber = 1;
      for (final row in sheet.rows.skip(1)) {
        rowNumber++;
        final name = value(row, 'الاسم بالعربية');
        final code = value(row, 'الكود');
        final id = value(row, 'معرف السجل (لا تعدله)');
        if (name.isEmpty && code.isEmpty && id.isEmpty) continue;
        if (id.isEmpty && code.isEmpty) {
          failed.add({'row': rowNumber, 'party_code': code, 'party_name': name, 'reason': 'معرف السجل أو الكود مطلوب لمنع تكرار البيانات'});
          continue;
        }
        final identity = id.isNotEmpty ? 'id:$id' : 'code:$code';
        if (!seen.add(identity)) { duplicates++; continue; }
        if (name.isEmpty) {
          failed.add({'row': rowNumber, 'party_code': code, 'party_name': name, 'reason': 'الاسم بالعربية مطلوب'});
          continue;
        }
        try {
          final payload = <String, dynamic>{
            'company_id': cid,
            'party_kind': kind,
            'party_code': code,
            'party_name': name,
            'party_name_en': value(row, 'الاسم بالإنجليزية'),
            'customer_type': value(row, 'التصنيف'),
            'transaction_type': value(row, 'نوع التعامل').isEmpty ? 'نقدي' : value(row, 'نوع التعامل'),
            'country': value(row, 'الدولة').isEmpty ? 'مصر' : value(row, 'الدولة'),
            'governorate': value(row, 'المحافظة'),
            'district': value(row, 'المركز / الحي'),
            'area': value(row, 'المنطقة'),
            'address': value(row, 'العنوان'),
            'sales_rep_employee_id': value(row, 'معرف مندوب المبيعات').isEmpty ? null : value(row, 'معرف مندوب المبيعات'),
            'is_active': !['false', '0', 'غير نشط'].contains(value(row, 'نشط').toLowerCase()),
          };
          dynamic existing;
          if (id.isNotEmpty) {
            final matches = await client.from('erp_parties').select('id').eq('company_id', cid).eq('party_kind', kind).eq('id', id).limit(1);
            if ((matches as List).isNotEmpty) existing = matches.first;
          }
          if (existing == null && code.isNotEmpty) {
            final matches = await client.from('erp_parties').select('id').eq('company_id', cid).eq('party_kind', kind).eq('party_code', code).limit(1);
            if ((matches as List).isNotEmpty) existing = matches.first;
          }
          if (existing != null) {
            await client.from('erp_parties').update(payload..remove('party_code')).eq('company_id', cid).eq('party_kind', kind).eq('id', existing['id']);
            updated++;
          } else {
            if (code.isNotEmpty) payload['party_code'] = code;
            else payload.remove('party_code');
            await client.from('erp_parties').insert(payload);
            inserted++;
          }
        } catch (e) {
          failed.add({'row': rowNumber, 'party_code': code, 'party_name': name, 'reason': e.toString()});
        }
      }
      if (failed.isNotEmpty) {
        await exportErpExcel(
          fileName: kind == 'customer' ? 'silsila_failed_customers' : kind == 'supplier' ? 'silsila_failed_suppliers' : 'silsila_failed_shipping_companies',
          sheets: {'الصفوف الفاشلة': failed},
          columns: {'الصفوف الفاشلة': {'رقم الصف': 'row', 'الكود': 'party_code', 'الاسم': 'party_name', 'سبب الفشل': 'reason'}},
        );
      }
      await _loadAll();
      if (mounted) setState(() => message = 'اكتمل الاستيراد: أضيف ${inserted}، حُدّث ${updated}، تكرر وتُجاوز ${duplicates}، فشل ${failed.length}. تم تنزيل ملف منفصل بالأخطاء إن وجدت.');
    } catch (e) {
      if (mounted) setState(() => error = 'تعذر استيراد البيانات: $e');
    }
  }

  Future<void> _exportParties() async {
    try {
      final sheetName=kind=='customer'?'العملاء':kind=='supplier'?'الموردون':'شركات الشحن';
      await exportErpExcel(
        fileName: kind == 'customer' ? 'silsila_customers' : kind == 'supplier' ? 'silsila_suppliers' : 'silsila_shipping_companies',
        sheets: {sheetName: rows},
        columns: {sheetName: {
          'معرف السجل (لا تعدله)': 'id',
          'الكود': 'party_code',
          'الاسم بالعربية': 'party_name',
          'الاسم بالإنجليزية': 'party_name_en',
          'النوع': 'party_kind',
          'التصنيف': 'customer_type',
          'نوع التعامل': 'transaction_type',
          'الدولة': 'country',
          'المحافظة': 'governorate',
          'المركز / الحي': 'district',
          'المنطقة': 'area',
          'العنوان': 'address',
          'معرف مندوب المبيعات': 'sales_rep_employee_id',
          'نشط': 'is_active',
        }},
      );
      if (mounted) ErpCenterToast.show(context, 'تم تصدير ${rows.length} سجلًا من بيانات ${kind == 'customer' ? 'العملاء' : kind == 'supplier' ? 'الموردين' : 'شركات الشحن'} الفعلية.');
    } catch (e) {
      if (mounted) ErpCenterToast.show(context, 'تعذر تصدير البيانات: $e', isError: true, duration: const Duration(seconds: 3));
    }
  }

  Future<void> _manageClassifications() async {
    String? selectedActivity = activityTypes.isEmpty ? null : s(activityTypes.first['code']);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('تصنيفات ${kind == 'customer' ? 'العملاء' : kind == 'supplier' ? 'الموردين' : 'شركات الشحن'} حسب النشاط'),
          content: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value:selectedActivity,
                  decoration:const InputDecoration(labelText:'النشاط',border:OutlineInputBorder(),isDense:true),
                  items:activityTypes.map((a)=>DropdownMenuItem(value:s(a['code']),child:Text(s(a['code'])+' - '+s(a['name'])))).toList(),
                  onChanged:(v)=>setDialogState(()=>selectedActivity=v),
                ),
                const SizedBox(height:10),
                Flexible(
                  child:ListView(
                    shrinkWrap:true,
                    children:classifications.map((item){
                      final assigned=s(item['activity_code']).isNotEmpty;
                      final activityName=activityTypes.where((a)=>s(a['code'])==s(item['activity_code'])).map((a)=>s(a['name'])).firstOrNull??'غير محدد';
                      return ListTile(
                        dense:true,
                        title:Text(s(item['name_ar'])),
                        subtitle:Text(assigned?'$activityName • ${s(item['classification_code'])}':'تصنيف قديم — يحتاج إسناد نشاط'),
                        trailing:!assigned?TextButton(
                          onPressed:selectedActivity==null?null:()async{
                            try{
                              await db!.from('erp_party_classifications').update({'activity_code':selectedActivity}).eq('company_id',companyId!).eq('id',s(item['id']));
                              await _loadAll();
                              if(ctx.mounted)setDialogState((){});
                            }catch(e){
                              if(ctx.mounted)ErpCenterToast.show(ctx,'تعذر إسناد التصنيف للنشاط: $e',isError:true,duration:const Duration(seconds:3));
                            }
                          },
                          child:const Text('إسناد للنشاط'),
                        ):null,
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('إغلاق')),
            FilledButton(
              onPressed:selectedActivity==null?null:()async{
                final controller=TextEditingController();
                final name=await showDialog<String>(
                  context:ctx,
                  builder:(nameContext)=>AlertDialog(
                    title:const Text('إضافة تصنيف'),
                    content:TextField(controller:controller,autofocus:true,decoration:const InputDecoration(labelText:'اسم التصنيف بالعربية')),
                    actions:[
                      TextButton(onPressed:()=>Navigator.pop(nameContext),child:const Text('إلغاء')),
                      FilledButton(onPressed:()=>Navigator.pop(nameContext,controller.text.trim()),child:const Text('إضافة')),
                    ],
                  ),
                );
                final trimmedName=name?.trim()??'';
                controller.dispose();
                if(trimmedName.isEmpty)return;
                try{
                  await db!.from('erp_party_classifications').insert({
                    'company_id':companyId,'party_kind':kind,'activity_code':selectedActivity,
                    'name_ar':trimmedName,'is_active':true,
                  });
                  await _loadAll();
                  if(ctx.mounted)ErpCenterToast.show(ctx,'تم إنشاء التصنيف بكود تلقائي.',duration:const Duration(seconds:3));
                }catch(e){
                  if(ctx.mounted)ErpCenterToast.show(ctx,'تعذر حفظ التصنيف: $e',isError:true,duration:const Duration(seconds:3));
                }
              },
              child:const Text('إضافة تصنيف'),
            ),
          ],
        ),
      ),
    );
  }
  Future<void> _map() async {
    final address=[fields['country']!.text,geos.where((g)=>s(g['id'])==selectedGovernorate).map((g)=>s(g['name_ar'])).firstOrNull,geos.where((g)=>s(g['id'])==selectedDistrict).map((g)=>s(g['name_ar'])).firstOrNull,geos.where((g)=>s(g['id'])==selectedArea).map((g)=>s(g['name_ar'])).firstOrNull,fields['address']!.text].where((e)=>e!=null&&e.toString().trim().isNotEmpty).join(' ');
    final uri=Uri.https('www.google.com','/maps/search/',{'api':'1','query':address});
    if(!await launchUrl(uri,mode:LaunchMode.platformDefault)&&mounted)setState(()=>error='تعذر فتح خرائط Google.');
  }
  Widget _text(String key,String label,{bool enabled=true})=>TextField(controller:fields[key],enabled:editing&&enabled,readOnly:key=='party_code',decoration:InputDecoration(labelText:label,helperText:key=='party_code'?'تلقائي وفق سياسات التكويد':null,prefixIcon:key=='party_code'?const Icon(Icons.auto_awesome):null,isDense:true,border:const OutlineInputBorder(),contentPadding:const EdgeInsets.symmetric(horizontal:9,vertical:10)));
  Widget _drop({required String label,required String? value,required List<DropdownMenuItem<String>> items,required ValueChanged<String?>? onChanged})=>DropdownButtonFormField<String>(itemHeight: 48, value:items.any((e)=>e.value==value)?value:null,isExpanded:true,decoration:InputDecoration(labelText:label,isDense:true,border:const OutlineInputBorder(),contentPadding:const EdgeInsets.symmetric(horizontal:9,vertical:10)),items:items,onChanged:editing?onChanged:null);
  Widget _geoDrop(String level,String label,String? value,ValueChanged<String?> change,[String? parent])=>_drop(label:label,value:value,items:_geoLevel(level,parent).map((g)=>DropdownMenuItem(value:s(g['id']),child:Text(s(g['name_ar']),overflow:TextOverflow.ellipsis))).toList(),onChanged:change);
  Widget _partyCard(Map<String, dynamic> row, int index) {
    final location = [row['governorate'], row['district'], row['area']]
        .where((value) => value != null && s(value).isNotEmpty)
        .join(' / ');
    final repName = reps
        .where((rep) => s(rep['id']) == s(row['sales_rep_employee_id']))
        .map((rep) => s(rep['full_name']))
        .firstOrNull ?? '—';
    return InkWell(
      onTap: () => _select(row),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: selectedPartyId == s(row['id']) ? const Color(0xFFF5EFFB) : Colors.white,
          border: Border.all(color: const Color(0xFFE1D9EA)),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Row(
              children: [
                SizedBox(width: 38, child: Text('${index + 1}', textAlign: TextAlign.center)),
                Expanded(child: Text(s(row['party_code']), style: const TextStyle(fontWeight: FontWeight.bold))),
                Expanded(flex: 2, child: Text(s(row['party_name']))),
                Expanded(flex: 2, child: Text(s(row['party_name_en']))),
                Expanded(child: Text(s(row['customer_type']))),
              ],
            ),
            const Divider(height: 12),
            Row(
              children: [
                Expanded(child: Text(s(row['country']).isEmpty ? 'مصر' : s(row['country']))),
                Expanded(flex: 2, child: Text(location)),
                Expanded(flex: 2, child: Text(s(row['address']))),
                IconButton(
                  tooltip: 'فتح الموقع على الخريطة',
                  onPressed: () => launchUrl(Uri.https(
                    'www.google.com',
                    '/maps/search/',
                    {'api': '1', 'query': [row['country'], row['governorate'], row['district'], row['area'], row['address']].where((value) => value != null && s(value).isNotEmpty).join(' ')},
                  )),
                  icon: const Icon(Icons.map_outlined, color: purple),
                ),
              ],
            ),
            const Divider(height: 12),
            Row(
              children: [
                Expanded(child: Text('نوع التعامل: ${s(row['transaction_type']).isEmpty ? 'نقدي' : s(row['transaction_type'])}')),
                Expanded(child: Text('المندوب: $repName')),
              ],
            ),
          ],
        ),
      ),
    );
  }
  @override
  Widget build(BuildContext context){
    final title=kind=='customer'?'بيانات العملاء':kind=='supplier'?'بيانات الموردين':'بيانات شركات الشحن';
    return Directionality(textDirection:TextDirection.rtl,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Container(padding:const EdgeInsets.all(14),decoration:BoxDecoration(color:purple,borderRadius:BorderRadius.circular(12)),child:Row(children:[Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:const TextStyle(color:Colors.white,fontSize:21,fontWeight:FontWeight.w900)),const Text('بطاقات منظمة في جدول بثلاثة صفوف لكل سجل',style:TextStyle(color:Colors.white70))])),Wrap(spacing:5,runSpacing:4,children:[
        ErpQuickTaskButton(label:'تحديث',icon:Icons.refresh_rounded,onPressed:loading?null:_loadAll),
        ErpQuickTaskButton(label:'إضافة',icon:Icons.add_circle_outline,onPressed:editing?null:_new),
        ErpQuickTaskButton(label:'حفظ',icon:Icons.save_outlined,onPressed:!editing||saving?null:_save),
        ErpQuickTaskButton(label:'تعديل',icon:Icons.edit_outlined,onPressed:selectedPartyId==null||editing?null:()=>setState(()=>editing=true)),
        ErpQuickTaskButton(label:'تصنيفات',icon:Icons.category_outlined,onPressed:_manageClassifications),
        ErpQuickTaskButton(label:'استيراد Excel',icon:Icons.file_upload_outlined,onPressed:loading||saving||editing?null:_importPartiesExcel),
        ErpQuickTaskButton(label:'تصدير Excel',icon:Icons.file_download_outlined,onPressed:loading||editing?null:_exportParties),
      ]) ])),
      if(error!=null)Padding(padding:const EdgeInsets.all(8),child:Text(error!,style:const TextStyle(color:Colors.red))),
      if(message!=null)Padding(padding:const EdgeInsets.all(8),child:Text(message!,style:const TextStyle(color:Colors.green))),
      if(loading||saving)const LinearProgressIndicator(),
      if(editing)Card(child:Padding(padding:const EdgeInsets.all(10),child:Column(children:[
        Row(children:[
          Expanded(child:_text('party_code','الكود الرئيسي',enabled:false)),
          Expanded(child:DropdownButtonFormField<String>(
            value:selectedMasterKind??kind,
            decoration:const InputDecoration(labelText:'صفة الطرف',isDense:true,border:OutlineInputBorder()),
            items:const [
              DropdownMenuItem(value:'customer',child:Text('عميل')),
              DropdownMenuItem(value:'supplier',child:Text('مورد')),
              DropdownMenuItem(value:'both',child:Text('عميل ومورد')),
              DropdownMenuItem(value:'shipping_company',child:Text('شركة شحن')),
            ] .where((item)=>kind=='shipping_company'?item.value=='shipping_company':item.value=='both'||item.value==kind).toList(),
            onChanged:(v)=>setState(()=>selectedMasterKind=v),
          )),
          Expanded(flex:2,child:_text('name_ar','الاسم بالعربية *')),
          Expanded(flex:2,child:_text('name_en','الاسم بالإنجليزية')),
          Expanded(child:_drop(label:kind=='customer'?'تصنيف العميل':kind=='supplier'?'تصنيف المورد':'تصنيف شركة الشحن',value:selectedClassification,items:classifications.map((c)=>DropdownMenuItem(value:s(c['id']),child:Text(s(c['name_ar'])))).toList(),onChanged:(v)=>setState(()=>selectedClassification=v)))
        ]),
        const SizedBox(height:8),
        Row(children:[Expanded(child:_drop(label:'الدولة',value:fields['country']!.text.isEmpty?'مصر':fields['country']!.text,items:countries.map((c)=>DropdownMenuItem(value:c,child:Text(c))).toList(),onChanged:(v)=>setState(()=>fields['country']!.text=v??'مصر'))),Expanded(child:_geoDrop('governorate','المحافظة (اختياري)',selectedGovernorate,(v) => setState(() { selectedGovernorate = v; selectedDistrict = null; selectedArea = null; }))),Expanded(child:_geoDrop('district','مركز / حي (اختياري)',selectedDistrict,(v) => setState(() { selectedDistrict = v; selectedArea = null; }),selectedGovernorate)),Expanded(child:_geoDrop('area','منطقة / قرية (اختياري)',selectedArea,(v){ setState(()=>selectedArea=v); _refreshCustomerCode(); },selectedDistrict)),Expanded(flex:2,child:_text('address','العنوان')),IconButton(tooltip:'فتح خرائط Google',onPressed:_map,icon:const Icon(Icons.map_outlined,color:purple))]),
        const SizedBox(height:8),
        if(kind=='customer')Row(children:[Expanded(child:_drop(label:'نوع التعامل',value:fields['transaction_type']!.text,items:const [DropdownMenuItem(value:'نقدي',child:Text('نقدي')),DropdownMenuItem(value:'آجل',child:Text('آجل')),DropdownMenuItem(value:'بيع مباشر',child:Text('بيع مباشر'))],onChanged:null)),Expanded(child:_drop(label:'مندوب المبيعات',value:selectedRep,items:reps.map((r)=>DropdownMenuItem(value:s(r['id']),child:Text('${s(r['employee_code'])} - ${s(r['full_name'])}'))).toList(),onChanged:(v)=>setState(()=>selectedRep=v))),const Spacer()]),
        if(kind=='customer')const Align(alignment:Alignment.centerRight,child:Text('نوع التعامل يبدأ «نقدي» ولا يُعدّل من هذه الشاشة؛ التغيير من شاشة ائتمان العملاء.',style:TextStyle(fontSize:12,color:Colors.deepOrange))),
      ]))),
      if(selectedPartyId!=null) Padding(
        padding:const EdgeInsets.only(top:8),
        child:Container(
          padding:const EdgeInsets.all(10),
          decoration:BoxDecoration(border:Border.all(color:const Color(0xFFD8C9E8)),borderRadius:BorderRadius.circular(10)),
          child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            const Text('أنشطة الطرف ومناطقه وتصنيفاته',style:TextStyle(fontWeight:FontWeight.bold,color:purple)),
            const SizedBox(height:8),
            Row(children:[
              Expanded(child:DropdownButtonFormField<String>(
                value:selectedLinkActivity,decoration:const InputDecoration(labelText:'النشاط',isDense:true,border:OutlineInputBorder()),
                items:activityTypes.map((a)=>DropdownMenuItem(value:s(a['code']),child:Text(s(a['code'])+' - '+s(a['name'])))).toList(),
                onChanged:(v){setState((){selectedLinkActivity=v;selectedLinkClassification=null;});},
              )),
              const SizedBox(width:6),
              Expanded(flex:2,child:DropdownButtonFormField<String>(
                value:selectedLinkArea,decoration:const InputDecoration(labelText:'المنطقة الجغرافية',isDense:true,border:OutlineInputBorder()),
                items:geos.where((g)=>s(g['level'])=='area'&&g['is_active']==true).map((g)=>DropdownMenuItem(
                  value:s(g['id']),child:Text(s(g['name_ar'])+' ('+s(g['hierarchical_code'])+')',overflow:TextOverflow.ellipsis)
                )).toList(),
                onChanged:(v)=>setState(()=>selectedLinkArea=v),
              )),
              const SizedBox(width:6),
              Expanded(child:DropdownButtonFormField<String>(
                value:selectedLinkClassification,decoration:const InputDecoration(labelText:'تصنيف النشاط',isDense:true,border:OutlineInputBorder()),
                items:classifications.where((cl)=>s(cl['activity_code'])==selectedLinkActivity).map((cl)=>DropdownMenuItem(
                  value:s(cl['id']),child:Text(s(cl['classification_code'])+' '+s(cl['name_ar']),overflow:TextOverflow.ellipsis)
                )).toList(),
                onChanged:(v)=>setState(()=>selectedLinkClassification=v),
              )),
              const SizedBox(width:6),
              FilledButton.icon(onPressed:savingPartyActivity?null:_savePartyActivity,icon:const Icon(Icons.add),label:const Text('ربط النشاط')),
            ]),
            const SizedBox(height:8),
            if(partyActivityRows.isEmpty) const Text('لا توجد ارتباطات أنشطة مسجلة لهذا الطرف بعد.')
            else Wrap(spacing:6,runSpacing:6,children:partyActivityRows.map((link){
              final activity=activityTypes.where((a)=>s(a['code'])==s(link['activity_code'])).map((a)=>s(a['name'])).firstOrNull??s(link['activity_code']);
              final area=geos.where((g)=>s(g['id'])==s(link['geographic_area_id'])).map((g)=>s(g['name_ar'])).firstOrNull??'—';
              final classification=classifications.where((cl)=>s(cl['id'])==s(link['classification_id'])).map((cl)=>s(cl['name_ar'])).firstOrNull??'بدون تصنيف';
              return Chip(
                avatar:Icon(link['is_active']==true?Icons.link:Icons.link_off,size:16),
                label:Text(s(link['party_activity_code'])+' • '+activity+' • '+area+' • '+classification),
                onDeleted:()=>_togglePartyActivity(link),
                deleteIcon:Icon(link['is_active']==true?Icons.pause_circle_outline:Icons.play_circle_outline),
              );
            }).toList()),
          ]),
        ),
      ),
      const SizedBox(height:8),
      Container(padding:const EdgeInsets.symmetric(vertical:8,horizontal:10),color:const Color(0xFFF5EFFB),child:const Row(children:[SizedBox(width:38,child:Text('م',style:TextStyle(fontWeight:FontWeight.bold))),Expanded(child:Text('الكود',style:TextStyle(fontWeight:FontWeight.bold))),Expanded(flex:2,child:Text('الاسم عربي',style:TextStyle(fontWeight:FontWeight.bold))),Expanded(flex:2,child:Text('الاسم إنجليزي',style:TextStyle(fontWeight:FontWeight.bold))),Expanded(child:Text('التصنيف',style:TextStyle(fontWeight:FontWeight.bold)))])),
      Expanded(child:loading&&rows.isEmpty?const Center(child:CircularProgressIndicator()):rows.isEmpty?const Center(child:Text('لا توجد بيانات حتى الآن. اضغط «إضافة» لإنشاء سجل جديد.')):ListView.builder(itemCount:rows.length,itemBuilder:(ctx,i)=>_partyCard(rows[i],i))),
    ]));
  }
}

extension _FirstOrNull<T> on Iterable<T> { T? get firstOrNull => isEmpty ? null : first; }
