import 'package:flutter/material.dart';
import 'package:data_table_2/data_table_2.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ErpCountryMasterGrid extends StatefulWidget {
  const ErpCountryMasterGrid({super.key,required this.companyId});
  final String companyId;
  @override
  State<ErpCountryMasterGrid> createState()=>_ErpCountryMasterGridState();
}
class _ErpCountryMasterGridState extends State<ErpCountryMasterGrid>{
  final _db=Supabase.instance.client;
  final _search=TextEditingController();
  final _pageController=TextEditingController(text:'1');
  List<Map<String,dynamic>> _rows=[];
  Map<String,String> _filters={};
  Map<String,dynamic> _draft={},_newCountry={};
  String? _editing;
  bool _loading=true,_adding=false,_showInactive=true;
  int _page=0;
  static const _types=['جمهورية','مملكة','إمارة','اتحاد إمارات','سلطنة','إمبراطورية','دولة','اتحاد فيدرالي','دوقية كبرى','بدون دولة'];
  static const _fields=[
    ('full_name_ar','اسم الدولة',160),('nationality_ar','اسم الجنسية',110),
    ('level_classification','تصنيف الدولة',100),('short_ar','مختصر عربي',90),
    ('short_en','مختصر إنجليزي',75),('currency_short_en','اختصار العملة',75),
    ('currency_name_ar','اسم العملة بالعربية',120),('phone_calling_code','مفتاح الاتصال',85),
  ];
  static const _inputLabels={
    'country_code':'كود الدولة الرقمي','iso2_code':'المختصر الدولي ISO2',
    'iso3_code':'المختصر الدولي ISO3','full_name_ar':'اسم الدولة',
    'nationality_ar':'اسم الجنسية','short_ar':'المختصر العربي',
    'short_en':'المختصر الإنجليزي','currency_short_en':'مختصر العملة',
    'currency_iso_code':'رمز العملة ISO','currency_name_ar':'اسم العملة بالعربية',
    'phone_calling_code':'مفتاح الاتصال الدولي',
  };
  @override void initState(){super.initState();_load();}
  @override void dispose(){_search.dispose();_pageController.dispose();super.dispose();}
  String _s(dynamic v)=>v?.toString()??'';
  Future<void> _load() async{
    if(widget.companyId.isEmpty){if(mounted)setState(()=>_loading=false);return;}
    setState(()=>_loading=true);
    try{
      final data=await _db.from('erp_countries').select('id,company_id,country_code,country_display_code,name_ar,name_en,full_name_ar,nationality_ar,level_classification,short_ar,short_en,is_active,show_in_app,iso2_code,iso3_code,iso_numeric_code,currency_iso_code,currency_short_en,currency_name_ar,phone_calling_code').eq('company_id',widget.companyId).order('country_display_code').range(0,999);
      if(!mounted)return;
      setState((){_rows=List<Map<String,dynamic>>.from(data);_page=0;});
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر تحميل الدول: $e')));}
    finally{if(mounted)setState(()=>_loading=false);}
  }
  List<Map<String,dynamic>> get _visible{
    final q=_search.text.trim().toLowerCase();
    return _rows.where((r){
      if(!_showInactive&&r['is_active']!=true)return false;
      final codeFilter=(_filters['country_display_code']??'').toLowerCase();
      if(codeFilter.isNotEmpty&&!_s(r['country_display_code']).toLowerCase().contains(codeFilter))return false;
      for(final f in _fields){final filter=(_filters[f.$1]??'').toLowerCase();if(filter.isNotEmpty&&!_s(r[f.$1]).toLowerCase().contains(filter))return false;}
      if(q.isNotEmpty&&!_fields.any((f)=>_s(r[f.$1]).toLowerCase().contains(q))&&!_s(r['country_display_code']).toLowerCase().contains(q))return false;
      return true;
    }).toList();
  }
  void _startEdit(Map<String,dynamic> row){setState((){_editing=_s(row['id']);_draft=Map<String,dynamic>.from(row);_adding=false;});}
  Future<void> _saveEdit() async{
    if(_editing==null)return;
    final currency=_s(_draft['currency_short_en']).trim().toUpperCase();
    if(currency.length>2){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('اختصار العملة حرفان فقط.')));return;}
    try{
      await _db.from('erp_countries').update({
        'name_ar':_s(_draft['short_ar']).trim().isEmpty?_draft['name_ar']:_s(_draft['short_ar']).trim(),
        'full_name_ar':_s(_draft['full_name_ar']).trim(),'nationality_ar':_s(_draft['nationality_ar']).trim(),
        'level_classification':_draft['level_classification'],'short_ar':_s(_draft['short_ar']).trim(),
        'short_en':_s(_draft['short_en']).trim().toUpperCase(),'currency_short_en':currency,
        'currency_name_ar':_s(_draft['currency_name_ar']).trim(),'phone_calling_code':_s(_draft['phone_calling_code']).trim(),
        'is_active':_draft['is_active']==true,'show_in_app':_draft['show_in_app']==true,'updated_at':DateTime.now().toUtc().toIso8601String(),
      }).eq('id',_editing!).eq('company_id',widget.companyId);
      if(!mounted)return;setState((){_editing=null;_draft={};});await _load();
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر حفظ الدولة: $e')));}
  }
  Future<void> _saveNew() async{
    final code=_s(_newCountry['country_code']).trim(),name=_s(_newCountry['full_name_ar']).trim();
    if(!RegExp(r'^[0-9]{3}$').hasMatch(code)||name.isEmpty||_s(_newCountry['nationality_ar']).trim().isEmpty){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('الكود الرقمي 3 أرقام والاسم والجنسية مطلوبة.')));return;}
    final currency=_s(_newCountry['currency_short_en']).trim().toUpperCase();
    if(currency.length>2){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('اختصار العملة حرفان فقط.')));return;}
    final max=_rows.fold<int>(0,(m,r){final n=int.tryParse(_s(r['country_display_code']).replaceAll(RegExp(r'[^0-9]'),''))??0;return n>m?n:m;});
    try{
      await _db.from('erp_countries').insert({
        'company_id':widget.companyId,'country_code':code,'iso_numeric_code':code,
        'country_display_code':'Con'+(max+1).toString().padLeft(3,'0'),
        'iso2_code':_s(_newCountry['iso2_code']).trim().toUpperCase().isEmpty?null:_s(_newCountry['iso2_code']).trim().toUpperCase(),
        'iso3_code':_s(_newCountry['iso3_code']).trim().toUpperCase().isEmpty?null:_s(_newCountry['iso3_code']).trim().toUpperCase(),
        'currency_iso_code':_s(_newCountry['currency_iso_code']).trim().toUpperCase().isEmpty?null:_s(_newCountry['currency_iso_code']).trim().toUpperCase(),
        'name_ar':_s(_newCountry['short_ar']).trim().isEmpty?name:_s(_newCountry['short_ar']).trim(),
        'full_name_ar':name,'nationality_ar':_s(_newCountry['nationality_ar']).trim(),
        'level_classification':_newCountry['level_classification']??'جمهورية',
        'short_ar':_s(_newCountry['short_ar']).trim(),'short_en':_s(_newCountry['short_en']).trim().toUpperCase(),
        'currency_short_en':currency.isEmpty?null:currency,'currency_name_ar':_s(_newCountry['currency_name_ar']).trim(),
        'phone_calling_code':_s(_newCountry['phone_calling_code']).trim(),'is_active':true,'show_in_app':true,
      });
      if(!mounted)return;setState((){_adding=false;_newCountry={};});await _load();
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر إضافة الدولة: $e')));}
  }
  Future<void> _disable(Map<String,dynamic> row) async{
    if(_s(row['country_display_code'])=='Con001')return;
    final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('تعطيل الدولة'),content:const Text('سيتم إيقاف الدولة دون حذفها أو حذف المحافظات والعناوين والسجلات المرتبطة.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('تعطيل'))]));
    if(yes!=true)return;
    try{await _db.from('erp_countries').update({'is_active':false,'show_in_app':false,'updated_at':DateTime.now().toUtc().toIso8601String()}).eq('id',row['id']).eq('company_id',widget.companyId);await _load();}
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر تعطيل الدولة: $e')));}
  }
  Widget _input(String key,{double width=140})=>SizedBox(width:width,child:TextFormField(initialValue:_s(_draft[key]),decoration:const InputDecoration(isDense:true,border:OutlineInputBorder(),contentPadding:EdgeInsets.symmetric(horizontal:5,vertical:6)),onChanged:(v)=>_draft[key]=v));
  Widget _newInput(String key,{double width=150})=>SizedBox(width:width,child:TextField(decoration:InputDecoration(labelText:_inputLabels[key]??key,isDense:true,border:const OutlineInputBorder()),onChanged:(v)=>_newCountry[key]=v));
  Widget _task(String label,VoidCallback action)=>OutlinedButton(onPressed:action,style:OutlinedButton.styleFrom(padding:const EdgeInsets.symmetric(horizontal:9,vertical:6),visualDensity:VisualDensity.compact),child:Text(label,style:const TextStyle(fontSize:11)));
  @override Widget build(BuildContext context){
    final visible=_visible;final pages=(visible.length/100).ceil().clamp(1,999).toInt();final start=_page*100;final items=visible.skip(start).take(100).toList();
    if(_pageController.text!=(_page+1).toString())_pageController.text=(_page+1).toString();
    return Directionality(textDirection:TextDirection.rtl,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Card(color:const Color(0xFF3E007D),child:const Padding(padding:EdgeInsets.all(10),child:Text('الدول — العملة ومفتاح الاتصال والتصنيف',style:TextStyle(color:Colors.white,fontSize:18,fontWeight:FontWeight.bold)))),
      Wrap(spacing:5,runSpacing:5,children:[
        _task('تحديث',_load),_task('إضافة دولة',()=>setState(()=>_adding=!_adding)),
        _task('أول صفحة',()=>setState(()=>_page=0)),_task('السابق',()=>setState(()=>_page=(_page-1).clamp(0,pages-1).toInt())),
        _task('التالي',()=>setState(()=>_page=(_page+1).clamp(0,pages-1).toInt())),_task('آخر صفحة',()=>setState(()=>_page=pages-1)),
        _task('مسح البحث',()=>setState((){_search.clear();_page=0;})),_task('إعادة الفلاتر',()=>setState((){_filters={};_search.clear();_page=0;})),
        _task(_showInactive?'إخفاء غير النشط':'إظهار غير النشط',()=>setState((){_showInactive=!_showInactive;_page=0;})),
        _task('معاينة العدد',()=>ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('عدد الدول والسجلات: '+_rows.length.toString())))),
      ]),
      Padding(padding:const EdgeInsets.symmetric(vertical:6),child:TextField(controller:_search,decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'بحث عام في الدول',isDense:true,border:OutlineInputBorder()),onChanged:(_)=>setState(()=>_page=0))),
      if(_adding) Card(color:const Color(0xFFF8F3FC),child:Padding(padding:const EdgeInsets.all(10),child:Wrap(spacing:8,runSpacing:8,children:[
        _newInput('country_code'),_newInput('iso2_code'),_newInput('iso3_code'),_newInput('full_name_ar',width:210.0),_newInput('nationality_ar'),
        _newInput('short_ar'),_newInput('short_en'),_newInput('currency_short_en',width:100.0),_newInput('currency_iso_code',width:100),
        _newInput('currency_name_ar'),_newInput('phone_calling_code',width:100),
        DropdownButton<String>(value:_newCountry['level_classification']??'جمهورية',items:_types.map((t)=>DropdownMenuItem(value:t,child:Text(t))).toList(),onChanged:(v)=>setState(()=>_newCountry['level_classification']=v)),
        FilledButton(onPressed:_saveNew,child:const Text('حفظ الدولة')),TextButton(onPressed:()=>setState(()=>_adding=false),child:const Text('إلغاء')),
      ]))),
      Expanded(child:_loading?const Center(child:CircularProgressIndicator()):items.isEmpty?const Center(child:Text('لا توجد دول مطابقة.')):DataTable2(minWidth:1280,fixedTopRows:1,fixedLeftColumns:1,headingRowHeight:78,dataRowHeight:44,
        headingRowColor:MaterialStateProperty.all(const Color(0xFF3E007D)),
        headingTextStyle:const TextStyle(color:Colors.white,fontWeight:FontWeight.bold,fontSize:11),
        columnSpacing:12,
        columns:[
          const DataColumn(label:Text('م')),
          DataColumn(label:SizedBox(width:90,child:Column(mainAxisSize:MainAxisSize.min,children:[
            const Text('كود الدولة'),
            SizedBox(height:25,child:TextField(decoration:const InputDecoration(hintText:'بحث',isDense:true,filled:true,fillColor:Colors.white,border:OutlineInputBorder(),contentPadding:EdgeInsets.symmetric(horizontal:4)),style:const TextStyle(color:Colors.black,fontSize:10),onChanged:(v)=>setState((){_filters['country_display_code']=v;_page=0;}))),
          ]))),
          ..._fields.map((f)=>DataColumn(label:SizedBox(width:f.$3.toDouble(),child:Column(mainAxisSize:MainAxisSize.min,children:[Text(f.$2),SizedBox(height:25,child:TextField(decoration:const InputDecoration(hintText:'بحث',isDense:true,filled:true,fillColor:Colors.white,border:OutlineInputBorder(),contentPadding:EdgeInsets.symmetric(horizontal:4)),style:const TextStyle(color:Colors.black,fontSize:10),onChanged:(v)=>setState((){_filters[f.$1]=v;_page=0;})))])))),
          const DataColumn(label:Text('نشط')),const DataColumn(label:Text('يظهر بالتطبيق')),const DataColumn(label:Text('إجراءات')),
        ],
        rows:items.asMap().entries.map((entry){final i=entry.key;final r=entry.value;final isEdit=_editing==_s(r['id']);return DataRow(cells:[
          DataCell(Text((start+i+1).toString())),DataCell(Text(_s(r['country_display_code']),style:const TextStyle(color:Color(0xFF3E007D),fontWeight:FontWeight.bold))),
          ..._fields.map((f){if(f.$1=='level_classification'&&isEdit)return DataCell(DropdownButton<String>(value:_types.contains(_s(_draft[f.$1]))?_s(_draft[f.$1]):'دولة',items:_types.map((t)=>DropdownMenuItem(value:t,child:Text(t))).toList(),onChanged:(v)=>setState(()=>_draft[f.$1]=v)));return DataCell(isEdit?_input(f.$1,width:f.$3.toDouble()):SizedBox(width:f.$3.toDouble(),child:Text(_s(r[f.$1]),overflow:TextOverflow.ellipsis)));}),
          DataCell(Checkbox(value:isEdit?_draft['is_active']==true:r['is_active']==true,onChanged:isEdit?(v)=>setState(()=>_draft['is_active']=v):null)),
          DataCell(Checkbox(value:isEdit?_draft['show_in_app']==true:r['show_in_app']==true,onChanged:isEdit?(v)=>setState(()=>_draft['show_in_app']=v):null)),
          DataCell(Row(mainAxisSize:MainAxisSize.min,children:isEdit?[
            IconButton(tooltip:'حفظ',onPressed:_saveEdit,icon:const Icon(Icons.save,color:Color(0xFF3E007D),size:18)),
            IconButton(tooltip:'إلغاء',onPressed:()=>setState((){_editing=null;_draft={};}),icon:const Icon(Icons.close,size:18)),
          ]:[
            IconButton(tooltip:'تعديل',onPressed:()=>_startEdit(r),icon:const Icon(Icons.edit,color:Color(0xFFFFA015),size:18)),
            IconButton(tooltip:'تعطيل الدولة دون حذف الارتباطات',onPressed:r['is_active']==true?()=>_disable(r):null,icon:const Icon(Icons.delete_outline,color:Colors.red,size:18)),
          ])),
        ]);}).toList(),
      )),
      Padding(padding:const EdgeInsets.all(6),child:Wrap(alignment:WrapAlignment.center,crossAxisAlignment:WrapCrossAlignment.center,spacing:4,runSpacing:4,children:[
        Text('صفحة '+(_page+1).toString()+' من '+pages.toString()+'  •  '+visible.length.toString()+' سجل'),
        SizedBox(width:58,height:34,child:TextField(controller:_pageController,keyboardType:TextInputType.number,textAlign:TextAlign.center,decoration:const InputDecoration(isDense:true,border:OutlineInputBorder(),contentPadding:EdgeInsets.symmetric(horizontal:4,vertical:6)),onSubmitted:(value){final target=(int.tryParse(value.trim())??(_page+1)).clamp(1,pages);setState(()=>_page=target-1);})),
        FilledButton.tonal(onPressed:(){final target=(int.tryParse(_pageController.text.trim())??(_page+1)).clamp(1,pages);setState(()=>_page=target-1);},child:const Text('انتقال')),
        IconButton(onPressed:_page>0?()=>setState(()=>_page=0):null,icon:const Icon(Icons.first_page)),
        IconButton(onPressed:_page>0?()=>setState(()=>_page--):null,icon:const Icon(Icons.chevron_right)),
        IconButton(onPressed:_page<pages-1?()=>setState(()=>_page++):null,icon:const Icon(Icons.chevron_left)),
        IconButton(onPressed:_page<pages-1?()=>setState(()=>_page=pages-1):null,icon:const Icon(Icons.last_page)),
      ])),
    ]));
  }
}
