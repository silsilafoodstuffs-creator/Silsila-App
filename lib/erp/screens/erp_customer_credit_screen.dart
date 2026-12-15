import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ErpCustomerCreditScreen extends StatefulWidget {
  const ErpCustomerCreditScreen({super.key, required this.companyId});
  final String? companyId;
  @override
  State<ErpCustomerCreditScreen> createState() => _ErpCustomerCreditScreenState();
}

class _ErpCustomerCreditScreenState extends State<ErpCustomerCreditScreen> {
  static const purple = Color(0xFF3E007D);
  List<Map<String,dynamic>> rows = [];
  String? selectedId;
  String transactionType = 'نقدي';
  final limitController = TextEditingController(text:'0');
  final daysController = TextEditingController(text:'0');
  final invoiceCountController = TextEditingController(text:'0');
  final notesController = TextEditingController();
  String creditMethod = 'full_settlement';
  bool loading = false, saving = false;
  String? error, message;
  SupabaseClient? get db { try { return Supabase.instance.client; } catch (_) { return null; } }
  String s(dynamic value) => (value ?? '').toString();
  @override
  void initState() { super.initState(); _load(); }
  @override
  void dispose() { limitController.dispose(); daysController.dispose(); invoiceCountController.dispose(); notesController.dispose(); super.dispose(); }
  Future<void> _load() async {
    final client=db; final company=widget.companyId;
    if(client==null||company==null||company.isEmpty){setState(()=>error='لا توجد شركة محددة أو جلسة دخول.');return;}
    setState(()=>loading=true);
    try {
      final data=await client.from('erp_parties').select('id,party_code,party_name,transaction_type,credit_limit,credit_days,credit_method,credit_invoice_count,credit_notes').eq('company_id',company).eq('party_kind','customer').order('party_code').limit(2000);
      if(!mounted)return;
      setState(() { rows = (data as List).map((e)=>Map<String,dynamic>.from(e)).toList(); loading = false; error = null; });
    } catch(e) { if(mounted)setState(() { loading = false; error = 'تعذر تحميل ائتمان العملاء: $e'; }); }
  }
  void _select(Map<String,dynamic> row) { setState(()=>selectedId=s(row['id'])); transactionType=s(row['transaction_type']).isEmpty?'نقدي':s(row['transaction_type']); limitController.text=s(row['credit_limit']).isEmpty?'0':s(row['credit_limit']); daysController.text=s(row['credit_days']).isEmpty?'0':s(row['credit_days']); invoiceCountController.text=s(row['credit_invoice_count']).isEmpty?'0':s(row['credit_invoice_count']); creditMethod=s(row['credit_method']).isEmpty?'full_settlement':s(row['credit_method']); notesController.text=s(row['credit_notes']); }
  Future<void> _save() async {
    final client=db; final id=selectedId; final company=widget.companyId; final limit=double.tryParse(limitController.text.trim()); final days=int.tryParse(daysController.text.trim()); final invoiceCount=int.tryParse(invoiceCountController.text.trim());
    if(client==null||id==null||company==null)return;
    if(limit==null||limit<0||days==null||days<0||invoiceCount==null||invoiceCount<0){setState(()=>error='راجع قيمة الائتمان ومدة الائتمان وعدد الفواتير. يجب أن تكون القيم غير سالبة.');return;}
    setState(() { saving = true; error = null; message = null; });
    try {
      await client.from('erp_parties').update({'transaction_type':transactionType,'credit_limit':limit,'credit_days':days,'credit_method':creditMethod,'credit_invoice_count':invoiceCount,'credit_notes':notesController.text.trim().isEmpty?null:notesController.text.trim()}).eq('id',id).eq('company_id',company).eq('party_kind','customer');
      if(!mounted)return; setState(() { saving = false; message = 'تم حفظ سياسة ائتمان العميل.'; }); await _load();
    } catch(e) { if(mounted)setState(() { saving = false; error = 'تعذر حفظ سياسة الائتمان: $e'; }); }
  }
  @override
  Widget build(BuildContext context) => Directionality(textDirection:TextDirection.rtl,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    Container(padding:const EdgeInsets.all(14),decoration:BoxDecoration(color:purple,borderRadius:BorderRadius.circular(12)),child:Row(children:[const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('ائتمان العملاء',style:TextStyle(color:Colors.white,fontSize:21,fontWeight:FontWeight.w900)),Text('تعديل نوع التعامل وحد الائتمان من هذه الشاشة فقط.',style:TextStyle(color:Colors.white70))])),OutlinedButton.icon(onPressed:loading?null:_load,icon:const Icon(Icons.refresh,color:Colors.white),label:const Text('تحديث',style:TextStyle(color:Colors.white))),const SizedBox(width:8),FilledButton.icon(onPressed:saving||selectedId==null?null:_save,icon:const Icon(Icons.save),label:const Text('حفظ'))])),
    if(error!=null)Padding(padding:const EdgeInsets.all(8),child:Text(error!,style:const TextStyle(color:Colors.red))),
    if(message!=null)Padding(padding:const EdgeInsets.all(8),child:Text(message!,style:const TextStyle(color:Colors.green))),
    if(loading||saving)const LinearProgressIndicator(),
    Expanded(child:rows.isEmpty?const Center(child:Text('لا توجد بيانات عملاء.')):ListView.separated(itemCount:rows.length,separatorBuilder:(_,__)=>const SizedBox(height:6),itemBuilder:(ctx,i){final r=rows[i];final methodLabel = const <String,String>{
      'full_settlement':'السماح بعد سداد المديونية بالكامل',
      'last_installment':'السماح في آخر دفعة حسب مدة الائتمان',
      'oldest_invoice_first':'سداد الفاتورة القديمة وبقاء الجديدة',
      'keep_last_n_invoices':'السماح ببقاء عدد محدد من الفواتير',
    }[s(r['credit_method'])] ?? '—';
    return Card(color:selectedId==s(r['id'])?const Color(0xFFF5EFFB):Colors.white,child:ListTile(isThreeLine:true,selected:selectedId==s(r['id']),onTap:()=>_select(r),leading:Text('${i+1}'),title:Text('${s(r['party_code'])} — ${s(r['party_name'])}'),subtitle:Text('نوع التعامل: ${s(r['transaction_type']).isEmpty?'نقدي':s(r['transaction_type'])} • حد الائتمان: ${s(r['credit_limit'])} • المدة: ${s(r['credit_days'])} يوم\nطريقة الائتمان: $methodLabel • عدد الفواتير: ${s(r['credit_invoice_count'])}\nملاحظات مسؤول الائتمان: ${s(r['credit_notes']).isEmpty?'لا توجد ملاحظات':s(r['credit_notes'])}',maxLines:3,overflow:TextOverflow.ellipsis),trailing:const Icon(Icons.chevron_left)));})),
    if(selectedId!=null)Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Wrap(spacing:8,runSpacing:8,children:[
        SizedBox(width:220,child:DropdownButtonFormField<String>(itemHeight:48,value:transactionType,decoration:const InputDecoration(labelText:'نوع التعامل',border:OutlineInputBorder()),items:const [DropdownMenuItem(value:'نقدي',child:Text('نقدي')),DropdownMenuItem(value:'آجل',child:Text('آجل'))],onChanged:(v)=>setState(()=>transactionType=v??transactionType))),
        SizedBox(width:220,child:TextField(controller:limitController,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'قيمة الائتمان',border:OutlineInputBorder()))),
        SizedBox(width:180,child:TextField(controller:daysController,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'مدة الائتمان بالأيام',border:OutlineInputBorder()))),
        SizedBox(width:280,child:DropdownButtonFormField<String>(itemHeight:64,value:creditMethod,decoration:const InputDecoration(labelText:'طريقة الائتمان',border:OutlineInputBorder()),items:const [
          DropdownMenuItem(value:'full_settlement',child:Text('السماح بعد سداد المديونية بالكامل')),
          DropdownMenuItem(value:'last_installment',child:Text('السماح في آخر دفعة حسب مدة الائتمان')),
          DropdownMenuItem(value:'oldest_invoice_first',child:Text('سداد الفاتورة القديمة وبقاء الجديدة')),
          DropdownMenuItem(value:'keep_last_n_invoices',child:Text('السماح ببقاء عدد محدد من الفواتير')),
        ],onChanged:(v)=>setState(()=>creditMethod=v??creditMethod))),
        SizedBox(width:200,child:TextField(controller:invoiceCountController,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'عدد الفواتير المسموح ببقائها',border:OutlineInputBorder()))),
      ]),
      const SizedBox(height:8),
      TextField(controller:notesController,maxLines:2,decoration:const InputDecoration(labelText:'ملاحظات مسؤول الائتمان',border:OutlineInputBorder())),
      const SizedBox(height:8),
      const Text('تعديل سياسة الائتمان يتم من هذه الشاشة فقط، وتُعرض بياناتها للقراءة في فاتورة البيع.',style:TextStyle(color:Colors.black54,fontSize:12)),
    ]))),
  ]));
}
