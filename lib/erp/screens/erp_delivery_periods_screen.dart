import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ErpDeliveryPeriodsScreen extends StatefulWidget {
  const ErpDeliveryPeriodsScreen({super.key,required this.companyId});
  final String? companyId;
  @override State<ErpDeliveryPeriodsScreen> createState()=>_ErpDeliveryPeriodsScreenState();
}

class _ErpDeliveryPeriodsScreenState extends State<ErpDeliveryPeriodsScreen>{
  final _db=Supabase.instance.client;
  final _search=TextEditingController();
  List<Map<String,dynamic>> _rows=[];
  bool _loading=true,_saving=false;
  String? _error,_message;
  static const _purple=Color(0xFF3E007D),_orange=Color(0xFFFFA015);
  String _s(dynamic v)=>(v??'').toString();
  @override void initState(){super.initState();_load();}
  @override void dispose(){_search.dispose();super.dispose();}
  Future<void> _load() async{
    final company=(widget.companyId??'').trim();
    if(company.isEmpty){setState(()=>_error='اختر الشركة أولًا.');return;}
    setState(()=>_loading=true);
    try{
      final data=await _db.from('erp_delivery_periods').select('*').eq('company_id',company).order('starts_at');
      if(!mounted)return;setState(()=>_rows=(data as List).map((x)=>Map<String,dynamic>.from(x)).toList());
    }catch(e){if(mounted)setState(()=>_error='تعذر تحميل فترات التوصيل: $e');}
    finally{if(mounted)setState(()=>_loading=false);}
  }
  TimeOfDay _time(String value){final p=value.split(':');return TimeOfDay(hour:int.tryParse(p[0])??8,minute:p.length>1?int.tryParse(p[1])??0:0);}
  String _format(TimeOfDay value)=>value.hour.toString().padLeft(2,'0')+':'+value.minute.toString().padLeft(2,'0')+':00';
  Future<void> _edit([Map<String,dynamic>? row]) async{
    final code=TextEditingController(text:_s(row?['period_code']));
    final name=TextEditingController(text:_s(row?['period_name']));
    var start=_time(_s(row?['starts_at']).isEmpty?'08:00':_s(row?['starts_at']));
    var end=_time(_s(row?['ends_at']).isEmpty?'12:00':_s(row?['ends_at']));
    var active=row?['is_active']!=false;
    await showDialog<void>(context:context,builder:(dialog)=>StatefulBuilder(builder:(context,setDialog)=>AlertDialog(
      title:Text(row==null?'إضافة فترة توصيل':'تعديل فترة توصيل'),
      content:SizedBox(width:460,child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:code,decoration:const InputDecoration(labelText:'كود الفترة')),
        const SizedBox(height:8),TextField(controller:name,decoration:const InputDecoration(labelText:'اسم الفترة')),
        const SizedBox(height:8),
        Row(children:[
          Expanded(child:OutlinedButton.icon(onPressed:()async{final v=await showTimePicker(context:context,initialTime:start);if(v!=null)setDialog(()=>start=v);},icon:const Icon(Icons.access_time),label:Text('من ${start.format(context)}'))),
          const SizedBox(width:8),
          Expanded(child:OutlinedButton.icon(onPressed:()async{final v=await showTimePicker(context:context,initialTime:end);if(v!=null)setDialog(()=>end=v);},icon:const Icon(Icons.access_time),label:Text('إلى ${end.format(context)}'))),
        ]),
        CheckboxListTile(value:active,contentPadding:EdgeInsets.zero,title:const Text('نشطة'),onChanged:(v)=>setDialog(()=>active=v??false)),
      ])),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إلغاء')),
        FilledButton(onPressed:()async{
          if(code.text.trim().isEmpty||name.text.trim().isEmpty||start.hour*60+start.minute>=end.hour*60+end.minute){setState(()=>_error='أدخل كودًا واسمًا صحيحين واجعل وقت النهاية بعد البداية.');return;}
          setState(()=>_saving=true);
          try{
            final payload={'company_id':widget.companyId,'period_code':code.text.trim(),'period_name':name.text.trim(),'starts_at':_format(start),'ends_at':_format(end),'is_active':active,'updated_at':DateTime.now().toUtc().toIso8601String()};
            if(row==null){await _db.from('erp_delivery_periods').insert(payload);}else{await _db.from('erp_delivery_periods').update(payload).eq('id',_s(row['id'])).eq('company_id',widget.companyId!);}
            if(!mounted)return;Navigator.pop(dialog);setState(()=>_message='تم حفظ فترة التوصيل.');await _load();
          }catch(e){if(mounted)setState(()=>_error='تعذر حفظ الفترة: $e');}
          finally{if(mounted)setState(()=>_saving=false);}
        },child:Text(_saving?'جارٍ الحفظ...':'حفظ')),
      ],
    )));
  }
  @override Widget build(BuildContext context){
    final visible=_rows.where((r)=>('${_s(r['period_code'])} ${_s(r['period_name'])}').toLowerCase().contains(_search.text.toLowerCase())).toList();
    return Directionality(textDirection:TextDirection.rtl,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Card(color:_purple,child:Padding(padding:const EdgeInsets.all(12),child:Row(children:[
        const Icon(Icons.schedule,color:_orange,size:28),const SizedBox(width:10),
        const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('فترات التوصيل',style:TextStyle(color:Colors.white,fontSize:20,fontWeight:FontWeight.w900)),Text('تحديد الفترات المتاحة لاختيارها داخل فاتورة البيع',style:TextStyle(color:Colors.white70,fontSize:12))])),
        FilledButton.icon(style:FilledButton.styleFrom(backgroundColor:_orange,foregroundColor:Colors.black87),onPressed:_saving?null:()=>_edit(),icon:const Icon(Icons.add),label:const Text('إضافة فترة')),
        IconButton(onPressed:_load,icon:const Icon(Icons.refresh,color:Colors.white)),
      ]))),
      if(_error!=null)Padding(padding:const EdgeInsets.all(8),child:Text(_error!,style:const TextStyle(color:Colors.red))),
      if(_message!=null)Padding(padding:const EdgeInsets.all(8),child:Text(_message!,style:const TextStyle(color:Colors.green))),
      Padding(padding:const EdgeInsets.all(8),child:TextField(controller:_search,decoration:const InputDecoration(prefixIcon:Icon(Icons.search),labelText:'بحث بالكود أو اسم الفترة',border:OutlineInputBorder()),onChanged:(_)=>setState((){}))),
      Expanded(child:_loading?const Center(child:CircularProgressIndicator()):visible.isEmpty?const Center(child:Text('لا توجد فترات توصيل مسجلة.')):ListView.separated(itemCount:visible.length,separatorBuilder:(_,__)=>const Divider(height:1),itemBuilder:(context,index){final row=visible[index];return ListTile(
        leading:CircleAvatar(backgroundColor:row['is_active']==true?const Color(0xFFEDE4F6):const Color(0xFFECECEC),child:Text('${index+1}',style:const TextStyle(color:_purple,fontWeight:FontWeight.bold))),
        title:Text(_s(row['period_name']),style:const TextStyle(fontWeight:FontWeight.w800)),
        subtitle:Text('${_s(row['period_code'])} • ${_s(row['starts_at']).substring(0,5)} – ${_s(row['ends_at']).substring(0,5)}'),
        trailing:Row(mainAxisSize:MainAxisSize.min,children:[Text(row['is_active']==true?'نشطة':'غير نشطة'),IconButton(onPressed:()=>_edit(row),icon:const Icon(Icons.edit_outlined,color:_purple))]),
      );})),
    ]));
  }
}
