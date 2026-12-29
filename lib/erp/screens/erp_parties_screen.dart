import 'package:excel/excel.dart' as excel;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/erp_excel_export_service.dart';
import '../services/erp_geographic_data_repository.dart';
import '../widgets/erp_center_toast.dart';
import '../widgets/erp_quick_task_button.dart';
import 'erp_supplier_item_catalog_dialog.dart';

/// Separate customer/supplier master data screens backed by erp_parties.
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
  List<Map<String,dynamic>> availableSuppliers = [];
  List<Map<String,dynamic>> availableCustomers = [];
  List<Map<String,dynamic>> registeredSupplierProfiles = [];
  List<Map<String,dynamic>> registeredCustomerProfiles = [];
  final Set<String> selectedSupplierIds = <String>{};
  bool isGeneralCustomer = false;
  String? selectedLinkedProfileId;
  final Map<String,TextEditingController> fields = {
    for (final key in ['party_code','name_ar','name_en','address','country','geo_governorate','geo_district','geo_area','customer_type','transaction_type','minimum_invoice','maximum_invoice','logo_url'])
      key: TextEditingController(text: key == 'country' ? 'مصر' : key == 'transaction_type' ? 'نقدي' : ''),
  };
  String? selectedClassification, selectedGovernorate, selectedDistrict, selectedArea, selectedRep;
  String? selectedPartyId;
  String selectedPricePolicy = 'fixed';
  bool supplierShowAllItems = false;
  bool supplierInStockOnly = false;
  @override
  void initState() { super.initState(); companyId=widget.initialCompanyId; kind=widget.initialKind=='supplier'?'supplier':'customer'; _loadAll(); }
  @override
  void dispose() { for(final c in fields.values){c.dispose();} super.dispose(); }
  String s(dynamic v)=> (v??'').toString();
  Future<void> _loadAll() async {
    final client = db;
    if (client == null) {
      if (mounted) setState(() => error = 'Supabase غير مهيأ؛ تعذر تحميل بيانات الموردين.');
      return;
    }

    setState(() { loading = true; error = null; });
    try {
      // The dashboard normally supplies the company id. Resolve the active
      // company as a safe fallback so this screen never silently queries with
      // a null/stale company context.
      var cid = companyId?.trim() ?? '';
      if (cid.isEmpty) {
        final activeCompany = await client
            .from('erp_companies')
            .select('id')
            .eq('is_active', true)
            .order('created_at')
            .limit(1)
            .maybeSingle();
        cid = s(activeCompany?['id']);
        if (cid.isNotEmpty) companyId = cid;
      }
      if (cid.isEmpty) {
        throw StateError('لم يتم العثور على شركة نشطة لعرض بيانات الموردين.');
      }

      // Load the master records independently from optional lookup lists.
      // A missing classification/geography/employee lookup must not blank the
      // actual supplier records.
      final partyQuery = client
          .from('erp_parties')
          .select('id,party_code,party_name,party_name_en,party_kind,country,address,governorate,district,center,area,geo_area_id,geographic_area_id,customer_type,business_classification,is_general_customer,linked_profile_id,activity_code,show_in_app,transaction_type,sales_rep_employee_id,is_active,minimum_invoice,maximum_invoice,price_policy,logo_url')
          .eq('company_id', cid);
      final partyResponse = kind == 'supplier'
          ? await partyQuery.inFilter('party_kind', ['supplier', 'both']).order('party_code').limit(2000)
          : await partyQuery.inFilter('party_kind', ['customer', 'both']).order('party_code').limit(2000);
      final loadedRows = (partyResponse as List)
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final loadedSuppliers = kind == 'customer'
          ? (await client.from('erp_parties')
              .select('id,party_code,party_name')
              .eq('company_id', cid)
              .inFilter('party_kind', ['supplier', 'both'])
              .eq('is_active', true)
              .order('party_name')
              .limit(2000))
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      final loadedCustomers = kind == 'supplier'
          ? (await client.from('erp_parties')
              .select('id,party_code,party_name,phone,customer_type,is_general_customer,linked_profile_id,is_active,activity_code,governorate,district')
              .eq('company_id', cid)
              .inFilter('party_kind', ['customer', 'both'])
              .eq('is_active', true)
              .order('party_name')
              .limit(3000))
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      final loadedSupplierProfiles = kind == 'customer'
          ? (await client.from('profiles')
              .select('id,full_name,activity_type,account_status')
              .eq('role', 'supplier')
              .inFilter('account_status', ['approved', 'active', 'مفعل', 'معتمد'])
              .order('full_name')
              .limit(2000))
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      final loadedCustomerProfiles = kind == 'customer'
          ? (await client.from('profiles')
              .select('id,full_name,phone,activity_type,customer_type,account_status')
              .eq('role', 'customer')
              .order('full_name')
              .limit(2000))
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];

      Future<List<Map<String, dynamic>>> safeLookup(
        Future<dynamic> Function() load,
      ) async {
        try {
          final value = await load();
          return (value as List)
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        } catch (_) {
          return <Map<String, dynamic>>[];
        }
      }

      final lookups = await Future.wait<List<Map<String, dynamic>>>([
        safeLookup(() => ErpGeographicDataRepository.fetchActive(client, cid)),
        safeLookup(() => client.from('erp_party_classifications')
            .select('id,name_ar,name_en')
            .eq('company_id', cid)
            .eq('party_kind', kind)
            .eq('is_active', true)
            .order('name_ar')),
        safeLookup(() => client.from('erp_employees')
            .select('id,employee_code,full_name,job_title')
            .eq('company_id', cid)
            .eq('is_active', true)
            .order('full_name')),
      ]);

      if (!mounted) return;
      setState(() {
        rows = loadedRows;
        availableSuppliers = loadedSuppliers;
        availableCustomers = loadedCustomers;
        registeredSupplierProfiles = loadedSupplierProfiles;
        registeredCustomerProfiles = loadedCustomerProfiles;
        geos = lookups[0];
        classifications = lookups[1];
        reps = lookups[2].where((e) {
          final job = s(e['job_title']).toLowerCase();
          return job.contains('مندوب') ||
              job.contains('مبيعات') ||
              job.contains('sales representative') ||
              job.contains('sales rep');
        }).toList();

        if (kind == 'supplier') {
          const supplierClassificationOrder = [
            'تاجر جملة جملة',
            'تاجر جملة',
            'شركة تصنيع',
            'موزع معتمد',
            'مندوب شركة',
            'مستورد',
          ];
          classifications.sort((a, b) {
            final aIndex = supplierClassificationOrder.indexOf(s(a['name_ar']));
            final bIndex = supplierClassificationOrder.indexOf(s(b['name_ar']));
            if (aIndex < 0 && bIndex < 0) return s(a['name_ar']).compareTo(s(b['name_ar']));
            if (aIndex < 0) return 1;
            if (bIndex < 0) return -1;
            return aIndex.compareTo(bIndex);
          });
        }
        loading = false;
        error = null;
      });
    } catch (e) {
      if (mounted) setState(() {
        loading = false;
        error = 'تعذر تحميل بيانات ${kind == 'supplier' ? 'الموردين' : 'العملاء'}: $e';
      });
    }
  }
  List<Map<String,dynamic>> _geoLevel(String level, [String? parent]) => geos.where((g)=>s(g['level'])==level && (parent==null ? g['parent_id']==null : s(g['parent_id'])==parent)).toList();
  Future<void> _new() async {
    setState(() { editing = true; error = null; message = null; selectedPartyId = null; selectedClassification = null; selectedGovernorate = null; selectedDistrict = null; selectedArea = null; selectedRep = null; selectedPricePolicy = 'fixed'; supplierShowAllItems = true; supplierInStockOnly = false; isGeneralCustomer = false; selectedLinkedProfileId = null; selectedSupplierIds.clear(); });
    for(final e in fields.entries){e.value.text='';}
    fields['country']!.text='مصر'; fields['transaction_type']!.text='نقدي';
    fields['party_code']!.text=await _nextCode();
  }
  Future<String> _nextCode() async {
    if (kind == 'customer') return '';
    final client = db;
    final cid = companyId;
    if (client == null || cid == null || cid.isEmpty) return '';
    try {
      final preview = await client.rpc('erp_preview_next_central_code', params: {
        'p_company_id': cid,
        'p_entity_key': kind == 'customer' ? 'customer' : 'supplier',
      });
      return preview.toString();
    } catch (_) { return kind == 'customer' ? 'Cus00001' : 'Sup00001'; }
  }
  Future<void> _refreshCustomerCode() async {
    final areaId = selectedArea;
    if (kind != 'customer' || areaId == null || companyId == null) return;
    try {
      final value = await db!.rpc('erp_preview_next_customer_geo_code', params: {
        'p_company_id': companyId,
        'p_geo_area_id': areaId,
      });
      if (mounted && selectedArea == areaId) {
        setState(() => fields['party_code']!.text = value.toString());
      }
    } catch (e) {
      if (mounted && selectedArea == areaId) {
        setState(() => error = 'تعذر معاينة كود العميل للمنطقة المحددة: $e');
      }
    }
  }

  void _select(Map<String,dynamic> row) {
    setState(() { editing = false; selectedPartyId = s(row['id']); isGeneralCustomer = row['is_general_customer'] == true; selectedLinkedProfileId = s(row['linked_profile_id']).isEmpty ? null : s(row['linked_profile_id']); selectedSupplierIds.clear(); selectedClassification = classifications.where((c) => s(c['name_ar']) == s(kind == 'supplier' ? row['business_classification'] : row['customer_type'])).map((c) => s(c['id'])).firstOrNull; selectedGovernorate = geos.where((g) => s(g['name_ar']) == s(row['governorate']) && s(g['level']) == 'governorate').map((g) => s(g['id'])).firstOrNull; selectedRep = s(row['sales_rep_employee_id']).isEmpty ? null : s(row['sales_rep_employee_id']); });
    fields['party_code']!.text=s(row['party_code']); fields['name_ar']!.text=s(row['party_name']); fields['name_en']!.text=s(row['party_name_en']); fields['country']!.text=s(row['country']).isEmpty?'مصر':s(row['country']); fields['address']!.text=s(row['address']); fields['customer_type']!.text=s(kind == 'supplier' ? row['business_classification'] : row['customer_type']); fields['transaction_type']!.text=s(row['transaction_type']).isEmpty?'نقدي':s(row['transaction_type']); fields['minimum_invoice']!.text=s(row['minimum_invoice']); fields['maximum_invoice']!.text=s(row['maximum_invoice']); fields['logo_url']!.text=s(row['logo_url']); selectedPricePolicy = s(row['price_policy']) == 'negotiable' ? 'negotiable' : 'fixed';
    final gov=selectedGovernorate; selectedDistrict=geos.where((g)=>s(g['name_ar'])==s(row['district'])&&s(g['parent_id'])==s(gov)).map((g)=>s(g['id'])).firstOrNull;
    selectedArea=s(row['geographic_area_id']).isNotEmpty?s(row['geographic_area_id']):geos.where((g)=>s(g['name_ar'])==s(row['area'])&&s(g['parent_id'])==s(selectedDistrict)).map((g)=>s(g['id'])).firstOrNull;
    setState((){});
    if (kind == 'supplier') {
      _loadSupplierCatalogSettings(s(row['id']));
    } else {
      _loadCustomerSupplierAssignments(s(row['id']));
    }
  }
  Future<void> _loadCustomerSupplierAssignments(String customerId) async {
    final client = db;
    final cid = companyId;
    if (client == null || cid == null || customerId.isEmpty) return;
    try {
      final rows = await client.from('erp_customer_supplier_assignments')
          .select('supplier_party_id,supplier_profile_id')
          .eq('company_id', cid)
          .eq('customer_party_id', customerId);
      if (!mounted || selectedPartyId != customerId) return;
      setState(() {
        selectedSupplierIds
          ..clear()
          ..addAll((rows as List).map((row) {
            final partyId = s(row['supplier_party_id']);
            final profileId = s(row['supplier_profile_id']);
            if (partyId.isNotEmpty) return 'party:$partyId';
            if (profileId.isNotEmpty) return 'profile:$profileId';
            return '';
          }).where((id) => id.isNotEmpty));
      });
    } catch (e) {
      if (mounted) setState(() => error = 'تعذر تحميل الموردين المخصصين للعميل: $e');
    }
  }
  Future<void> _showSupplierPicker() async {
    final temp = Set<String>.from(selectedSupplierIds);
    final search = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) {
          final q = search.text.trim().toLowerCase();
          final options = <Map<String, dynamic>>[
            ...availableSuppliers.map((supplier) => {
              ...supplier,
              'target_key': 'party:${s(supplier['id'])}',
              'target_label': s(supplier['party_name']),
              'target_subtitle': s(supplier['party_code']),
            }),
            ...registeredSupplierProfiles.map((profile) => {
              ...profile,
              'target_key': 'profile:${s(profile['id'])}',
              'target_label': s(profile['full_name']),
              'target_subtitle': 'حساب مورد مسجل في التطبيق',
            }),
          ];
          final filtered = options.where((supplier) =>
            s(supplier['target_label']).toLowerCase().contains(q) ||
            s(supplier['target_subtitle']).toLowerCase().contains(q)).toList();
          return AlertDialog(
            title: const Text('تحديد الموردين'),
            content: SizedBox(
              width: 520,
              height: 460,
              child: Column(children: [
                TextField(
                  controller: search,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    labelText: 'بحث باسم المورد أو الكود',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) => refresh(() {}),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: filtered.isEmpty
                    ? const Center(child: Text('لا يوجد موردون مطابقون.'))
                    : ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (_, index) {
                          final supplier = filtered[index];
                          final targetKey = s(supplier['target_key']);
                          return CheckboxListTile(
                            dense: true,
                            value: temp.contains(targetKey),
                            title: Text(s(supplier['target_label'])),
                            subtitle: Text(s(supplier['target_subtitle'])),
                            onChanged: (value) => refresh(() {
                              if (value == true) { temp.add(targetKey); } else { temp.remove(targetKey); }
                            }),
                          );
                        },
                      ),
                ),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
              FilledButton(
                onPressed: () {
                  setState(() { selectedSupplierIds..clear()..addAll(temp); });
                  Navigator.pop(dialogContext);
                },
                child: const Text('اعتماد الاختيار'),
              ),
            ],
          );
        },
      ),
    );
    search.dispose();
  }
  Future<void> _showSupplierCustomers(Map<String, dynamic> supplier) async {
    final client = db;
    final cid = companyId;
    final supplierId = s(supplier['id']);
    final supplierProfileId = s(supplier['linked_profile_id']);
    if (client == null || cid == null || supplierId.isEmpty) return;
    try {
      final assignedIds = <String>{};
      final byParty = await client.from('erp_customer_supplier_assignments')
          .select('customer_party_id')
          .eq('company_id', cid)
          .eq('supplier_party_id', supplierId);
      assignedIds.addAll((byParty as List)
          .map((row) => s(row['customer_party_id']))
          .where((id) => id.isNotEmpty));
      if (supplierProfileId.isNotEmpty) {
        final byProfile = await client.from('erp_customer_supplier_assignments')
            .select('customer_party_id')
            .eq('company_id', cid)
            .eq('supplier_profile_id', supplierProfileId);
        assignedIds.addAll((byProfile as List)
            .map((row) => s(row['customer_party_id']))
            .where((id) => id.isNotEmpty));
      }
      final supplierActivity = s(supplier['activity_code']);
      final visible = availableCustomers.where((customer) {
        final activity = s(customer['activity_code']);
        final sameActivity = supplierActivity.isEmpty || activity.isEmpty || supplierActivity == activity;
        return sameActivity &&
            (customer['is_general_customer'] == true || assignedIds.contains(s(customer['id'])));
      }).toList()
        ..sort((a, b) => s(a['party_name']).compareTo(s(b['party_name'])));
      final search = TextEditingController();
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, refresh) {
            final term = search.text.trim().toLowerCase();
            final filtered = visible.where((customer) =>
              s(customer['party_name']).toLowerCase().contains(term) ||
              s(customer['party_code']).toLowerCase().contains(term) ||
              s(customer['phone']).toLowerCase().contains(term)).toList();
            return AlertDialog(
              title: Text('عملاء ${s(supplier['party_name'])}'),
              content: SizedBox(
                width: 560,
                height: 480,
                child: Column(children: [
                  TextField(
                    controller: search,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      labelText: 'بحث باسم العميل أو الكود أو الهاتف',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => refresh(() {}),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text('إجمالي العملاء المتاحين: ${visible.length}',
                      style: const TextStyle(fontWeight: FontWeight.w800, color: purple)),
                  ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: filtered.isEmpty
                      ? const Center(child: Text('لا يوجد عملاء عامون أو مخصصون لهذا المورد.'))
                      : ListView.separated(
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (_, index) {
                            final customer = filtered[index];
                            final registered = s(customer['linked_profile_id']).isNotEmpty;
                            final general = customer['is_general_customer'] == true;
                            return ListTile(
                              dense: true,
                              leading: Icon(registered ? Icons.verified_user_outlined : Icons.person_outline,
                                color: registered ? Colors.green.shade700 : Colors.black45),
                              title: Text(s(customer['party_name'])),
                              subtitle: Text([
                                s(customer['party_code']),
                                general ? 'عميل عام' : 'عميل خاص بهذا المورد',
                                registered ? 'مسجل في التطبيق' : 'غير مسجل في التطبيق',
                              ].where((value) => value.isNotEmpty).join(' • ')),
                              trailing: Icon(general ? Icons.public : Icons.lock_outline, color: purple, size: 18),
                            );
                          },
                        ),
                  ),
                ]),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إغلاق')),
              ],
            );
          },
        ),
      );
      search.dispose();
    } catch (e) {
      if (mounted) ErpCenterToast.show(context, 'تعذر تحميل عملاء المورد: $e',
        isError: true, duration: const Duration(seconds: 4));
    }
  }

  Future<void> _loadSupplierCatalogSettings(String supplierId) async {
    final client = db;
    final cid = companyId;
    if (client == null || cid == null || supplierId.isEmpty) return;
    try {
      final setting = await client.from('erp_supplier_item_settings')
          .select('selection_mode,stock_only')
          .eq('company_id', cid)
          .eq('supplier_id', supplierId)
          .maybeSingle();
      if (!mounted || selectedPartyId != supplierId) return;
      final inStock = setting?['stock_only'] == true;
      setState(() {
        supplierInStockOnly = inStock;
        supplierShowAllItems = !inStock;
      });
    } catch (e) {
      if (mounted) setState(() => error = 'تعذر تحميل إعداد عرض أصناف المورد: $e');
    }
  }
  Future<void> _save() async {
    final client=db; if(client==null||companyId==null)return;
    if(fields['name_ar']!.text.trim().isEmpty){setState(()=>error='الاسم العربي مطلوب.');return;}
    if (kind == 'customer' && (selectedGovernorate == null || selectedDistrict == null || selectedArea == null)) {
      setState(() => error = 'لا يمكن حفظ العميل دون تحديد المحافظة والمركز/الحي والمنطقة؛ كود العميل يُولد تلقائيًا من هذا التقسيم.');
      return;
    }
    double? parseInvoice(String key) {
      final raw = fields[key]!.text.trim();
      return raw.isEmpty ? null : double.tryParse(raw);
    }
    final minimumInvoice = parseInvoice('minimum_invoice');
    final maximumInvoice = parseInvoice('maximum_invoice');
    if (kind == 'supplier') {
      if ((fields['minimum_invoice']!.text.trim().isNotEmpty && minimumInvoice == null) ||
          (fields['maximum_invoice']!.text.trim().isNotEmpty && maximumInvoice == null)) {
        setState(() => error = 'أدخل قيمة رقمية صحيحة لحدود الفاتورة.');
        return;
      }
      if (minimumInvoice != null && maximumInvoice != null && maximumInvoice < minimumInvoice) {
        setState(() => error = 'أقصى قيمة للفاتورة لا يمكن أن تقل عن أقل قيمة.');
        return;
      }
    }
    setState(() { saving = true; error = null; message = null; });
    final gov=geos.where((g)=>s(g['id'])==selectedGovernorate).firstOrNull;
    final dist=geos.where((g)=>s(g['id'])==selectedDistrict).firstOrNull;
    final area=geos.where((g)=>s(g['id'])==selectedArea).firstOrNull;
    final cls=classifications.where((c)=>s(c['id'])==selectedClassification).firstOrNull;
    final payload=<String,dynamic>{
      'company_id':companyId,'party_code':selectedPartyId==null?(kind=='customer'?'':fields['party_code']!.text.trim()):fields['party_code']!.text.trim(),'party_name':fields['name_ar']!.text.trim(),
      'party_name_en':fields['name_en']!.text.trim().isEmpty?null:fields['name_en']!.text.trim(),'party_kind':kind,
      'country':fields['country']!.text.trim().isEmpty?'مصر':fields['country']!.text.trim(),'address':fields['address']!.text.trim().isEmpty?null:fields['address']!.text.trim(),
      'governorate':gov==null?null:s(gov['name_ar']),'district':dist==null?null:s(dist['name_ar']),'area':area==null?null:s(area['name_ar']),'geographic_area_id':kind=='customer'?selectedArea:null,
      'customer_type':kind=='customer' && cls!=null?s(cls['name_ar']):null,
      if (kind == 'customer') 'is_general_customer': isGeneralCustomer,
      if (kind == 'customer') 'linked_profile_id': selectedLinkedProfileId,
      'business_classification':kind=='supplier' && cls!=null?s(cls['name_ar']):null,
      'transaction_type':kind=='customer'?(fields['transaction_type']!.text.isEmpty?'نقدي':fields['transaction_type']!.text):null,
      'sales_rep_employee_id':selectedRep,
      if (kind == 'supplier') 'minimum_invoice': minimumInvoice,
      if (kind == 'supplier') 'maximum_invoice': maximumInvoice,
      if (kind == 'supplier') 'price_policy': selectedPricePolicy,
      if (kind == 'supplier') 'logo_url': fields['logo_url']!.text.trim().isEmpty ? null : fields['logo_url']!.text.trim(),
    };
    try{
      var savedPartyId = selectedPartyId ?? '';
      if(selectedPartyId==null){
        payload['transaction_type']=kind=='customer'?'نقدي':null;
        final inserted = await client.from('erp_parties').insert(payload).select('id').single();
        savedPartyId = s(inserted['id']);
      } else {
        payload.remove('transaction_type');
        await client.from('erp_parties').update(payload).eq('id',selectedPartyId!).eq('company_id',companyId!);
      }
      if (kind == 'customer' && savedPartyId.isNotEmpty) {
        await client.from('erp_customer_supplier_assignments')
            .delete()
            .eq('company_id', companyId!)
            .eq('customer_party_id', savedPartyId);
        if (!isGeneralCustomer && selectedSupplierIds.isNotEmpty) {
          await client.from('erp_customer_supplier_assignments').insert(
            selectedSupplierIds.map((target) {
              if (target.startsWith('profile:')) {
                return {
                  'company_id': companyId,
                  'customer_party_id': savedPartyId,
                  'supplier_profile_id': target.substring('profile:'.length),
                };
              }
              return {
                'company_id': companyId,
                'customer_party_id': savedPartyId,
                'supplier_party_id': target.substring('party:'.length),
              };
            }).toList(),
          );
        }
      }
      if (kind == 'supplier' && savedPartyId.isNotEmpty) {
        await client.from('erp_supplier_item_settings').upsert({
          'company_id': companyId,
          'supplier_id': savedPartyId,
          'stock_only': supplierInStockOnly,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }, onConflict: 'company_id,supplier_id');
      }
      if (!mounted) return; setState(() { saving = false; editing = false; message = 'تم حفظ بيانات ${kind == 'customer' ? 'العميل' : 'المورد'} بنجاح.'; }); await _loadAll();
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
        throw StateError('استخدم قالب تصدير العملاء أو الموردين نفسه؛ يلزم الاسم والكود أو معرف السجل.');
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
            'customer_type': kind == 'customer' ? value(row, 'التصنيف') : null,
            'business_classification': kind == 'supplier' ? value(row, 'التصنيف') : null,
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
          fileName: kind == 'customer' ? 'silsila_failed_customers' : 'silsila_failed_suppliers',
          sheets: {'الصفوف الفاشلة': failed},
          columns: {'الصفوف الفاشلة': {'رقم الصف': 'row', 'الكود': 'party_code', 'الاسم': 'party_name', 'سبب الفشل': 'reason'}},
        );
      }
      await _loadAll();
      if (mounted) setState(() => message = 'اكتمل الاستيراد: أضيف ${inserted}، حُدّث ${updated}، تكرر وتُجاوز ${duplicates}، فشل ${failed.length}. تم تنزيل ملف منفصل بالأخطاء إن وجدت.');
    } catch (e) {
      if (mounted) setState(() => error = 'تعذر استيراد بيانات ${kind == 'customer' ? 'العملاء' : 'الموردين'}: $e');
    }
  }

  Future<void> _exportParties() async {
    try {
      await exportErpExcel(
        fileName: kind == 'customer' ? 'silsila_customers' : 'silsila_suppliers',
        sheets: {'العملاء والموردون': rows},
        columns: {'العملاء والموردون': {
          'معرف السجل (لا تعدله)': 'id',
          'الكود': 'party_code',
          'الاسم بالعربية': 'party_name',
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
      if (mounted) ErpCenterToast.show(context, 'تم تصدير ${rows.length} سجلًا من بيانات ${kind == 'customer' ? 'العملاء' : 'الموردين'} الفعلية.');
    } catch (e) {
      if (mounted) ErpCenterToast.show(context, 'تعذر تصدير البيانات: $e', isError: true, duration: const Duration(seconds: 3));
    }
  }

  Future<void> _manageClassifications() async {
    final controller = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('تصنيفات ${kind == 'customer' ? 'العملاء' : 'الموردين'}'),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
      textAlignVertical: TextAlignVertical.center,
                controller: controller,
                decoration: const InputDecoration(labelText: 'اسم التصنيف بالعربية'),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: classifications
                    .map((item) => Chip(label: Text(s(item['name_ar']))))
                    .toList(),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () async {
              if (controller.text.trim().isEmpty) return;
              try {
                await db!.from('erp_party_classifications').insert({
                  'company_id': companyId,
                  'party_kind': kind,
                  'name_ar': controller.text.trim(),
                  'is_active': true,
                });
                if (ctx.mounted) Navigator.pop(ctx);
                await _loadAll();
              } catch (e) {
                if (ctx.mounted) {
                  ErpCenterToast.show(ctx, 'تعذر حفظ التصنيف: $e', isError: true, duration: const Duration(seconds: 3));
                }
              }
            },
            child: const Text('إضافة'),
          ),
        ],
      ),
    );
    controller.dispose();
  }
  Future<void> _map() async {
    final address=[fields['country']!.text,geos.where((g)=>s(g['id'])==selectedGovernorate).map((g)=>s(g['name_ar'])).firstOrNull,geos.where((g)=>s(g['id'])==selectedDistrict).map((g)=>s(g['name_ar'])).firstOrNull,geos.where((g)=>s(g['id'])==selectedArea).map((g)=>s(g['name_ar'])).firstOrNull,fields['address']!.text].where((e)=>e!=null&&e.toString().trim().isNotEmpty).join(' ');
    final uri=Uri.https('www.google.com','/maps/search/',{'api':'1','query':address});
    if(!await launchUrl(uri,mode:LaunchMode.platformDefault)&&mounted)setState(()=>error='تعذر فتح خرائط Google.');
  }
  Widget _text(String key,String label,{bool enabled=true})=>TextField(
      textAlignVertical: TextAlignVertical.center,controller:fields[key],enabled:editing&&enabled,readOnly:key=='party_code',
      keyboardType: key == 'minimum_invoice' || key == 'maximum_invoice'
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      decoration:InputDecoration(labelText:label,helperText:key=='party_code'?'تلقائي وفق سياسات التكويد':null,prefixIcon:key=='party_code'?const Icon(Icons.auto_awesome):null,isDense:true,border:const OutlineInputBorder(),contentPadding:const EdgeInsets.symmetric(horizontal:9,vertical:10)));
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
                Expanded(child: Text(s(kind == 'supplier' ? row['business_classification'] : row['customer_type']))),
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
            if (kind == 'customer')
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  s(row['linked_profile_id']).isNotEmpty ? 'مسجل في التطبيق' : 'غير مسجل في التطبيق',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: s(row['linked_profile_id']).isNotEmpty ? Colors.green.shade700 : Colors.black54,
                  ),
                ),
              ),
            if (kind == 'supplier') Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(spacing: 10, runSpacing: 4, children: [
                Text('أقل فاتورة: ${s(row['minimum_invoice']).isEmpty ? 'غير محدد' : s(row['minimum_invoice']) + ' ج.م'}'),
                Text('أقصى فاتورة: ${s(row['maximum_invoice']).isEmpty ? 'غير محدد' : s(row['maximum_invoice']) + ' ج.م'}'),
                Text(
                  s(row['price_policy']) == 'negotiable' ? 'التفاوض: مسموح' : 'التفاوض: الأسعار نهائية',
                  style: TextStyle(
                    color: s(row['price_policy']) == 'negotiable' ? Colors.green : Colors.black54,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ]),
            ),
            if (kind == 'supplier') Align(alignment: Alignment.centerLeft, child: Wrap(spacing: 8, runSpacing: 6, children: [
              OutlinedButton.icon(
                onPressed: () => showDialog<void>(context: context, builder: (_) => _SupplierCatalogPreviewDialog(companyId: companyId ?? '', supplierId: s(row['id']), supplierName: s(row['party_name']))),
                icon: const Icon(Icons.visibility_outlined), label: const Text('عرض الأصناف'),
              ),
              OutlinedButton.icon(
                onPressed: () => showDialog<void>(context: context, builder: (_) => ErpSupplierItemCatalogDialog(companyId: companyId ?? '', supplierId: s(row['id']), supplierName: s(row['party_name']))),
                icon: const Icon(Icons.tune_outlined), label: const Text('إعداد أصناف المورد'),
              ),
              OutlinedButton.icon(
                onPressed: () => _showSupplierCustomers(row),
                icon: const Icon(Icons.people_outline), label: const Text('عملاء المورد'),
              ),
            ])),
          ],
        ),
      ),
    );
  }
  @override
  Widget build(BuildContext context){
    final title=kind=='customer'?'بيانات العملاء':'بيانات الموردين';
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
        Row(children:[Expanded(child:_text('party_code','كود ${kind=='customer'?'العميل':'المورد'} (إنجليزي + أرقام)',enabled:kind!='customer')),Expanded(flex:2,child:_text('name_ar','الاسم بالعربية *')),Expanded(child:_drop(label:'التصنيف',value:selectedClassification,items:classifications.map((c)=>DropdownMenuItem(value:s(c['id']),child:Text(s(c['name_ar'])))).toList(),onChanged:(v)=>setState(()=>selectedClassification=v))) ]),
        const SizedBox(height:8),
        Row(children:[Expanded(child:_drop(label:'الدولة',value:fields['country']!.text.isEmpty?'مصر':fields['country']!.text,items:countries.map((c)=>DropdownMenuItem(value:c,child:Text(c))).toList(),onChanged:(v)=>setState(()=>fields['country']!.text=v??'مصر'))),Expanded(child:_geoDrop('governorate','المحافظة',selectedGovernorate,(v) => setState(() { selectedGovernorate = v; selectedDistrict = null; selectedArea = null; }))),Expanded(child:_geoDrop('district','مركز / حي',selectedDistrict,(v) => setState(() { selectedDistrict = v; selectedArea = null; }),selectedGovernorate)),Expanded(child:_geoDrop('area','منطقة / قرية',selectedArea,(v){ setState(()=>selectedArea=v); _refreshCustomerCode(); },selectedDistrict)),Expanded(flex:2,child:_text('address','العنوان')),IconButton(tooltip:'فتح خرائط Google',onPressed:_map,icon:const Icon(Icons.map_outlined,color:purple))]),
        if (kind == 'customer') ...[
          const SizedBox(height: 8),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text('عميل عام', style: TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: const Text('يكون متاحًا لكل موردي النشاط'),
                  value: isGeneralCustomer,
                  onChanged: editing ? (value) => setState(() {
                    isGeneralCustomer = value == true;
                    if (isGeneralCustomer) selectedSupplierIds.clear();
                  }) : null,
                ),
                DropdownButtonFormField<String>(
                  value: selectedLinkedProfileId ?? '',
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'حساب العميل المسجل في التطبيق',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('غير مرتبط بحساب مسجل')),
                    ...registeredCustomerProfiles.map((profile) => DropdownMenuItem(
                      value: s(profile['id']),
                      child: Text('${s(profile['full_name'])} • ${s(profile['account_status'])}'),
                    )),
                  ],
                  onChanged: editing ? (value) => setState(() {
                    selectedLinkedProfileId = (value == null || value.isEmpty) ? null : value;
                  }) : null,
                ),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(child: Text(
                    isGeneralCustomer ? 'هذا العميل متاح لجميع الموردين.' : 'عميل خاص • ${selectedSupplierIds.length} مورد محدد',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: purple),
                  )),
                  OutlinedButton.icon(
                    onPressed: editing && !isGeneralCustomer ? _showSupplierPicker : null,
                    icon: const Icon(Icons.store_mall_directory_outlined),
                    label: const Text('تحديد الموردين'),
                  ),
                ]),
              ]),
            ),
          ),
        ],
        if (kind == 'supplier') ...[
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: _text('logo_url', 'رابط صورة / شعار المورد')),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 12, runSpacing: 4, children: [
            SizedBox(width: 340, child: CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('السماح بعرض كل أصناف المورد في التطبيق', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
              value: supplierShowAllItems,
              onChanged: editing ? (value) => setState(() {
                supplierShowAllItems = value == true;
                if (supplierShowAllItems) supplierInStockOnly = false;
              }) : null,
            )),
            SizedBox(width: 320, child: CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('عرض الأصناف التي بها رصيد فقط', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
              value: supplierInStockOnly,
              onChanged: editing ? (value) => setState(() {
                supplierInStockOnly = value == true;
                if (supplierInStockOnly) supplierShowAllItems = false;
              }) : null,
            )),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(child: _text('minimum_invoice', 'أقل قيمة فاتورة (ج.م)')),
            const SizedBox(width: 8),
            Expanded(child: _text('maximum_invoice', 'أقصى قيمة فاتورة (ج.م)')),
            const SizedBox(width: 8),
            Expanded(child: _drop(
              label: 'التفاوض',
              value: selectedPricePolicy,
              items: const [
                DropdownMenuItem(value: 'fixed', child: Text('أسعار نهائية')),
                DropdownMenuItem(value: 'negotiable', child: Text('مسموح')),
              ],
              onChanged: (value) => setState(() => selectedPricePolicy = value ?? 'fixed'),
            )),
          ]),
        ],
        const SizedBox(height:8),
        Row(children:[Expanded(child:_drop(label:'نوع العميل',value:fields['transaction_type']!.text,items:const [DropdownMenuItem(value:'نقدي',child:Text('نقدي')),DropdownMenuItem(value:'آجل',child:Text('آجل')),DropdownMenuItem(value:'بيع مباشر',child:Text('بيع مباشر'))],onChanged:null)),Expanded(child:_drop(label:'مندوب المبيعات',value:selectedRep,items:reps.map((r)=>DropdownMenuItem(value:s(r['id']),child:Text('${s(r['employee_code'])} - ${s(r['full_name'])}'))).toList(),onChanged:(v)=>setState(()=>selectedRep=v))),const Spacer()]),
        const Align(alignment:Alignment.centerRight,child:Text('نوع التعامل يبدأ «نقدي» ولا يُعدّل من هذه الشاشة؛ التغيير من شاشة ائتمان العملاء.',style:TextStyle(fontSize:12,color:Colors.deepOrange))),
      ]))),
      const SizedBox(height:8),
      Container(padding:const EdgeInsets.symmetric(vertical:8,horizontal:10),color:const Color(0xFFF5EFFB),child:const Row(children:[SizedBox(width:38,child:Text('م',style:TextStyle(fontWeight:FontWeight.bold))),Expanded(child:Text('الكود',style:TextStyle(fontWeight:FontWeight.bold))),Expanded(flex:2,child:Text('الاسم عربي',style:TextStyle(fontWeight:FontWeight.bold))),Expanded(child:Text('التصنيف',style:TextStyle(fontWeight:FontWeight.bold)))])),
      Expanded(child:loading&&rows.isEmpty?const Center(child:CircularProgressIndicator()):rows.isEmpty?const Center(child:Text('لا توجد بيانات حتى الآن. اضغط «إضافة» لإنشاء سجل جديد.')):ListView.builder(itemCount:rows.length,itemBuilder:(ctx,i)=>_partyCard(rows[i],i))),
    ]));
  }
}



class _SupplierCatalogPreviewDialog extends StatefulWidget {
  const _SupplierCatalogPreviewDialog({required this.companyId, required this.supplierId, required this.supplierName});
  final String companyId;
  final String supplierId;
  final String supplierName;

  @override
  State<_SupplierCatalogPreviewDialog> createState() => _SupplierCatalogPreviewDialogState();
}

class _SupplierCatalogPreviewDialogState extends State<_SupplierCatalogPreviewDialog> {
  final db = Supabase.instance.client;
  bool loading = true;
  String error = '';
  List<Map<String, dynamic>> items = [];
  final Map<String, double> available = {};
  final Map<String, double> onHand = {};

  String s(dynamic value) => (value ?? '').toString();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { loading = true; error = ''; });
    try {
      final results = await Future.wait<dynamic>([
        db.from('erp_items')
            .select('id,item_code,item_name,image_url,is_active,show_in_app,category_id')
            .eq('company_id', widget.companyId)
            .eq('is_active', true)
            .eq('show_in_app', true)
            .order('item_code')
            .limit(5000),
        db.from('erp_supplier_item_settings')
            .select('selection_mode,stock_only')
            .eq('company_id', widget.companyId)
            .eq('supplier_id', widget.supplierId)
            .maybeSingle(),
        db.from('erp_supplier_item_links')
            .select('item_id,is_active')
            .eq('company_id', widget.companyId)
            .eq('supplier_id', widget.supplierId)
            .eq('is_active', true),
        db.from('erp_supplier_category_rules')
            .select('category_id')
            .eq('company_id', widget.companyId)
            .eq('supplier_id', widget.supplierId),
        db.from('erp_item_categories')
            .select('id')
            .eq('company_id', widget.companyId)
            .eq('is_active', true)
            .eq('show_in_app', true)
            .limit(3000),
        db.from('erp_v_inventory_item_stock_status')
            .select('item_id,available_quantity,quantity_on_hand')
            .eq('company_id', widget.companyId)
            .limit(10000),
      ]);
      final setting = results[1] as Map<String, dynamic>?;
      final allMode = s(setting?['selection_mode']) == 'all';
      final stockOnly = setting?['stock_only'] == true;
      final linkedIds = (results[2] as List)
          .map((e) => s((e as Map)['item_id']))
          .toSet();
      final selectedCategoryIds = (results[3] as List)
          .map((e) => s((e as Map)['category_id']))
          .toSet();
      final visibleCategoryIds = (results[4] as List)
          .map((e) => s((e as Map)['id']))
          .toSet();
      available.clear();
      onHand.clear();
      for (final raw in results[5] as List) {
        final row = Map<String, dynamic>.from(raw);
        final id = s(row['item_id']);
        available[id] = (available[id] ?? 0) + ((row['available_quantity'] as num?)?.toDouble() ?? 0);
        onHand[id] = (onHand[id] ?? 0) + ((row['quantity_on_hand'] as num?)?.toDouble() ?? 0);
      }
      items = (results[0] as List)
          .map((e) => Map<String, dynamic>.from(e))
          .where((item) {
            final itemId = s(item['id']);
            final categoryId = s(item['category_id']);
            return visibleCategoryIds.contains(categoryId) &&
                (allMode ||
                    linkedIds.contains(itemId) ||
                    selectedCategoryIds.contains(categoryId)) &&
                (!stockOnly || (onHand[itemId] ?? 0) > 0);
          })
          .toList();
      if (mounted) setState(() { loading = false; });
    } catch (e) {
      if (mounted) setState(() { loading = false; error = 'تعذر تحميل كتالوج المورد: $e'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final availableCount = items.where((item) => (available[s(item['id'])] ?? 0) > 0).length;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: Text('أصناف المورد: ${widget.supplierName}', style: const TextStyle(color: Color(0xFF3E007D), fontWeight: FontWeight.w900)),
        content: SizedBox(
          width: 760,
          height: 620,
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : error.isNotEmpty
                  ? Center(child: Text(error, style: const TextStyle(color: Colors.red)))
                  : items.isEmpty
                      ? const Center(child: Text('لا توجد أصناف محددة للعرض لهذا المورد.'))
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(
                              spacing: 8,
                              children: [
                                Chip(label: Text('إجمالي الأصناف: ${items.length}')),
                                Chip(backgroundColor: const Color(0xFFE5F5E9), label: Text('متوفر: $availableCount')),
                                Chip(backgroundColor: const Color(0xFFF1F1F1), label: Text('غير متوفر: ${items.length - availableCount}')),
                              ],
                            ),
                            const Divider(),
                            Expanded(
                              child: ListView.separated(
                                itemCount: items.length,
                                separatorBuilder: (_, __) => const Divider(height: 1),
                                itemBuilder: (context, index) {
                                  final item = items[index];
                                  final id = s(item['id']);
                                  final qty = available[id] ?? 0;
                                  final inStock = qty > 0;
                                  final imageUrl = s(item['image_url']);
                                  Widget picture = Container(
                                    width: 68,
                                    height: 68,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(color: const Color(0xFFF3F3F3), borderRadius: BorderRadius.circular(9)),
                                    child: const Icon(Icons.inventory_2_outlined, color: Colors.grey, size: 30),
                                  );
                                  if (imageUrl.isNotEmpty) {
                                    picture = ClipRRect(
                                      borderRadius: BorderRadius.circular(9),
                                      child: Image.network(
                                        imageUrl,
                                        width: 68,
                                        height: 68,
                                        fit: BoxFit.contain,
                                        errorBuilder: (_, __, ___) => Container(
                                          width: 68,
                                          height: 68,
                                          color: const Color(0xFFF3F3F3),
                                          child: const Icon(Icons.image_not_supported_outlined, color: Colors.grey),
                                        ),
                                      ),
                                    );
                                  }
                                  if (!inStock) {
                                    picture = ColorFiltered(
                                      colorFilter: const ColorFilter.matrix(<double>[
                                        0.2126, 0.7152, 0.0722, 0, 0,
                                        0.2126, 0.7152, 0.0722, 0, 0,
                                        0.2126, 0.7152, 0.0722, 0, 0,
                                        0, 0, 0, 1, 0,
                                      ]),
                                      child: Opacity(opacity: 0.58, child: picture),
                                    );
                                  }
                                  return Opacity(
                                    opacity: inStock ? 1 : 0.62,
                                    child: ListTile(
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                                      leading: picture,
                                      title: Text(s(item['item_name']), style: TextStyle(fontWeight: FontWeight.w700, color: inStock ? Colors.black87 : Colors.grey.shade600)),
                                      subtitle: Text(s(item['item_code']), style: TextStyle(color: inStock ? Colors.black54 : Colors.grey)),
                                      trailing: Text(
                                        inStock ? 'متوفر' : 'غير متوفر',
                                        style: TextStyle(fontWeight: FontWeight.bold, color: inStock ? Colors.green.shade700 : Colors.grey.shade600),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
        ),
        actions: [
          TextButton(onPressed: loading ? null : _load, child: const Text('تحديث')),
          FilledButton(onPressed: () => Navigator.pop(context), child: const Text('إغلاق')),
        ],
      ),
    );
  }
}

extension _FirstOrNull<T> on Iterable<T> { T? get firstOrNull => isEmpty ? null : first; }
