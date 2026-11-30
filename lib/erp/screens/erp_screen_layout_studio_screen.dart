import 'package:flutter/material.dart';
import '../widgets/erp_screen_frame.dart';
import '../services/erp_screen_layout_profiles.dart';
import '../services/erp_studio_repository.dart';
import '../services/erp_menu_catalog.dart';
import '../services/erp_operational_documents_repository.dart';
import 'erp_operational_documents_screen.dart';

const _purple = Color(0xFF3E007D);
const _orange = Color(0xFFFFA015);
const _pink = Color(0xFFFF27C3);

class ErpScreenLayoutStudioScreen extends StatefulWidget {
  const ErpScreenLayoutStudioScreen({super.key, this.companyId, this.availableScreens = const <String>[]});
  final String? companyId;
  final List<String> availableScreens;
  @override
  State<ErpScreenLayoutStudioScreen> createState() => _ErpScreenLayoutStudioScreenState();
}

class _ErpScreenLayoutStudioScreenState extends State<ErpScreenLayoutStudioScreen> {
  final _repository = ErpStudioRepository();
  String? _syncMessage;
  static const _defaultScreen = 'كل الشاشات - الإعداد الافتراضي';
  static const _fallbackScreens = <String>[
    'فئات الأصناف', 'دليل الأصناف', 'بيانات المخازن', 'سياسات البرنامج',
    'بيانات الشركة', 'المستخدمين', 'الملخص التنفيذي', 'شاشة المبيعات',
    'شاشة المشتريات', 'شاشة الحسابات المالية', 'شاشة الموارد البشرية',
  ];
  static const _views = <String, String>{
    'tree': 'شجرة', 'table': 'جدول بيانات', 'grid': 'شبكي - بطاقات', 'split': 'تقسيم جانبي',
  };
  static const _positions = <String, String>{
    'top': 'أعلى الشاشة', 'below_title': 'أسفل العنوان', 'above_content': 'قبل المحتوى',
    'right': 'يمين الشاشة', 'left': 'يسار الشاشة', 'bottom': 'أسفل الشاشة', 'hidden': 'مخفي',
  };

  String _mainModule = 'مبيعات';
  String _subMenu = 'حركات';
  String _tab = 'بيانات الفاتورة';
  String _screen = 'فاتورة بيع';
  String _view = 'table';
  String _tabsPosition = 'below_title';
  String _tasksPosition = 'below_title';
  String _datePosition = 'below_title';
  String _imagesPosition = 'right';
  String _scrollPosition = 'right';
  String _gridStyle = 'compact';
  String _themePreset = 'glossy_neon_luxury';
  String _headerStyle = 'glossy';
  String _buttonStyle = 'glossy';
  String _tableStyle = 'glass';
  String _treeStyle = 'neon';
  double _rowHeight = 36;
  double _spacing = 5;
  String _fontFamily = 'Tajawal';
  String _iconPreset = 'rounded';
  List<String> _salesActionOrder = ["تحديث","حفظ","إضافة","تعديل","حذف","معاينة","طباعة","استيراد Excel","تصدير Excel","طباعة PDF"];
  List<String> _salesFieldOrder = ["مصدر المستند","نوع البيع / السداد","المخزن","اسم العميل","مندوب المبيعات"];
  double _contentWidth = 100;
  double _cornerRadius = 12;
  Color _primary = _purple;
  Color _accent = _pink;
  bool _showTitle = true, _showTabs = true, _showTasks = true, _showDate = true;
  bool _showFooter = true, _showImages = true, _showSidebar = false, _showScroll = true;
  bool _loading = true;
  bool _previewRequested = false;
  Map<String, dynamic> _profiles = {};

  List<String> get _mainModules => ErpMenuCatalog.modules.keys.toList();
  List<String> get _subMenus => (ErpMenuCatalog.modules[_mainModule]?.keys ?? const <String>['بيانات أساسية','حركات','تقارير']).toList();
  List<String> get _menuScreens {
    final menuScreens = ErpMenuCatalog.modules[_mainModule]?[_subMenu];
    final screens = menuScreens != null && menuScreens.isNotEmpty
        ? menuScreens.toList()
        : widget.availableScreens.isNotEmpty ? widget.availableScreens : _fallbackScreens;
    return <String>[...screens, _defaultScreen];
  }
  List<String> get _tabs => _screen == 'فاتورة بيع'
      ? const ['بيانات الفاتورة','الأصناف','الخصومات والملاحظات','الملخص','الفواتير السابقة']
      : const ['الرئيسية','البيانات','التفاصيل','المرفقات'];
  String get _profileKey => _screen == _defaultScreen ? '*' : _screen;

  Map<String, dynamic> get _current => Map<String, dynamic>.from(_profiles[_profileKey] is Map
      ? _profiles[_profileKey] as Map : _profiles['*'] is Map ? _profiles['*'] as Map : <String,dynamic>{});

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await ErpScreenLayoutProfiles.load(companyId: widget.companyId);
      final company = widget.companyId;
      if (company != null && company.trim().isNotEmpty) {
        try {
          final remote = await _repository.loadLayoutProfiles(company);
          await ErpScreenLayoutProfiles.mergeRemote(remote, companyId: company);
        } catch (error) {
          _syncMessage = 'تعذر تحميل التخطيطات المركزية؛ تم الاحتفاظ بالنسخ المحلية: $error';
        }
      }
      _profiles = Map<String, dynamic>.from(ErpScreenLayoutProfiles.profiles.value);
      _apply(_current);
    } catch (_) {
      // Keep usable defaults if local preferences are unavailable.
    }
    if (mounted) setState(() => _loading = false);
  }

  void _selectThemePreset(String value) {
    setState(() {
      _themePreset = value;
      switch (value) {
        case 'neon_purple':
          _primary = const Color(0xFF6A00F5);
          _accent = const Color(0xFFFF27C3);
          break;
        case 'glass_orange':
          _primary = const Color(0xFF8A3B00);
          _accent = _orange;
          break;
        case 'platinum':
          _primary = const Color(0xFF475569);
          _accent = const Color(0xFFB08D57);
          break;
        case 'royal_violet':
          _primary = _purple;
          _accent = const Color(0xFFFF27C3);
          break;
        case 'classic':
          _primary = _purple;
          _accent = _orange;
          break;
        default:
          _primary = _purple;
          _accent = const Color(0xFFFF27C3);
      }
    });
  }

  void _apply(Map<String, dynamic> value) {
    _view = value['view'] as String? ?? 'table';
    _tabsPosition = value['tabsPosition'] as String? ?? 'below_title';
    _tasksPosition = value['tasksPosition'] as String? ?? 'below_title';
    _datePosition = value['datePosition'] as String? ?? 'below_title';
    _imagesPosition = value['imagesPosition'] as String? ?? 'right';
    _scrollPosition = value['scrollPosition'] as String? ?? 'right';
    _gridStyle = value['gridStyle'] as String? ?? 'compact';
    _themePreset = value['themePreset'] as String? ?? 'glossy_neon_luxury';
    _headerStyle = value['headerStyle'] as String? ?? 'glossy';
    _buttonStyle = value['buttonStyle'] as String? ?? 'glossy';
    _tableStyle = value['tableStyle'] as String? ?? 'glass';
    _treeStyle = value['treeStyle'] as String? ?? 'neon';
    _rowHeight = 36;
    _spacing = (value['spacing'] as num?)?.toDouble() ?? 5;
    _fontFamily = value['fontFamily'] as String? ?? 'Tajawal';
    _iconPreset = value['iconPreset'] as String? ?? 'rounded';
    final savedActions = value['salesActionOrder'];
    if (savedActions is List) _salesActionOrder = savedActions.map((item) => item.toString()).where((item) => ["تحديث","حفظ","إضافة","تعديل","حذف","معاينة","طباعة","استيراد Excel","تصدير Excel","طباعة PDF"].contains(item)).toList();
    if (_salesActionOrder.length != 10) _salesActionOrder = ["تحديث","حفظ","إضافة","تعديل","حذف","معاينة","طباعة","استيراد Excel","تصدير Excel","طباعة PDF"];
    final savedFields = value['salesFieldOrder'];
    if (savedFields is List) _salesFieldOrder = savedFields.map((item) => item.toString()).where((item) => ["مصدر المستند","نوع البيع / السداد","المخزن","اسم العميل","مندوب المبيعات"].contains(item)).toList();
    if (_salesFieldOrder.length != 5) _salesFieldOrder = ["مصدر المستند","نوع البيع / السداد","المخزن","اسم العميل","مندوب المبيعات"];
    _contentWidth = (value['contentWidth'] as num?)?.toDouble() ?? 100;
    _cornerRadius = (value['cornerRadius'] as num?)?.toDouble() ?? 12;
    _showTitle = value['showTitle'] as bool? ?? true;
    _showTabs = value['showTabs'] as bool? ?? true;
    _showTasks = value['showTasks'] as bool? ?? true;
    _showDate = value['showDate'] as bool? ?? true;
    _showFooter = value['showFooter'] as bool? ?? true;
    _showImages = value['showImages'] as bool? ?? true;
    _showSidebar = value['showSidebar'] as bool? ?? false;
    _showScroll = value['showScroll'] as bool? ?? true;
    _primary = Color((value['primary'] as int?) ?? _purple.toARGB32());
    _accent = Color((value['accent'] as int?) ?? _pink.toARGB32());
  }

  Map<String, dynamic> _serialize() => <String,dynamic>{
    'view':_view, 'tabsPosition':_tabsPosition, 'tasksPosition':_tasksPosition,
    'datePosition':_datePosition, 'imagesPosition':_imagesPosition,
    'scrollPosition':_scrollPosition, 'gridStyle':_gridStyle,
    'themePreset':_themePreset, 'headerStyle':_headerStyle,
    'buttonStyle':_buttonStyle, 'tableStyle':_tableStyle, 'treeStyle':_treeStyle,
    'rowHeight':_rowHeight, 'spacing':_spacing, 'columnSpacing':2, 'fontFamily':_fontFamily, 'iconPreset':_iconPreset, 'salesActionOrder':_salesActionOrder, 'salesFieldOrder':_salesFieldOrder, 'contentWidth':_contentWidth,
    'cornerRadius':_cornerRadius, 'showTitle':_showTitle, 'showTabs':_showTabs,
    'showTasks':_showTasks, 'showDate':_showDate, 'showFooter':_showFooter,
    'showImages':_showImages, 'showSidebar':_showSidebar, 'showScroll':_showScroll,
    'primary':_primary.toARGB32(), 'accent':_accent.toARGB32(),
  };

  Future<void> _save() async {
    final company = widget.companyId;
    await ErpScreenLayoutProfiles.save(_profileKey, _serialize(), companyId: company);
    if (company != null && company.trim().isNotEmpty) {
      try {
        await _repository.saveLayoutProfile(companyId: company, profileKey: _profileKey, profile: _serialize());
        await ErpScreenLayoutProfiles.markSynced(_profileKey, companyId: company);
        _syncMessage = 'تم حفظ التخطيط محلياً ومركزياً.';
      } catch (error) {
        _syncMessage = 'حُفظ التخطيط محلياً، والمزامنة المركزية معلقة: $error';
      }
    } else {
      _syncMessage = 'تم حفظ التخطيط محلياً؛ اختر شركة نشطة للمزامنة المركزية.';
    }
    if (!mounted) return;
    setState(() => _profiles = Map<String, dynamic>.from(ErpScreenLayoutProfiles.profiles.value));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_syncMessage!)));
  }

  Future<void> _reset() async {
    final company = widget.companyId;
    if (company != null && company.trim().isNotEmpty) {
      try {
        await _repository.deleteLayoutProfile(companyId: company, profileKey: _profileKey);
      } catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حذف النسخة المركزية: $error'), backgroundColor: Colors.red));
        return;
      }
    }
    await ErpScreenLayoutProfiles.reset(_profileKey, companyId: company);
    if (!mounted) return;
    setState(() { _profiles = Map<String, dynamic>.from(ErpScreenLayoutProfiles.profiles.value); _apply(_current); });
  }

  Future<void> _syncPendingProfiles() async {
    final company = widget.companyId;
    if (company == null || company.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('يجب اختيار شركة نشطة للمزامنة المركزية.')));
      return;
    }
    try {
      final pending = ErpScreenLayoutProfiles.pendingProfiles(companyId: company);
      var synced = 0;
      final errors = <String>[];
      for (final entry in pending.entries) {
        try {
          await _repository.saveLayoutProfile(companyId: company, profileKey: entry.key, profile: entry.value);
          await ErpScreenLayoutProfiles.markSynced(entry.key, companyId: company);
          synced++;
        } catch (error) {
          errors.add('${entry.key}: $error');
        }
      }
      if (!mounted) return;
      setState(() => _syncMessage = errors.isEmpty
          ? 'تمت مزامنة $synced تخطيط.'
          : 'تمت مزامنة $synced، وتعذرت مزامنة ${errors.length}.');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_syncMessage!)));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('فشلت المزامنة: $error'), backgroundColor: Colors.red));
    }
  }

  Widget _section(String title, IconData icon, List<Widget> children) => Card(
    elevation: 1, margin: const EdgeInsets.only(bottom: 10),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: Color(0xFFECE7F2))),
    child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children:[Icon(icon,color:_purple,size:19),const SizedBox(width:8),Text(title,style:const TextStyle(fontWeight:FontWeight.w900,color:_purple,fontSize:14))]),
      const SizedBox(height:8), ...children,
    ])),
  );

  Widget _choice(String label, String value, List<String> keys, Map<String,String> labels, ValueChanged<String?> onChanged) =>
    Padding(padding: const EdgeInsets.symmetric(vertical:3), child: Row(children:[
      SizedBox(width:150,child:Text(label,style:const TextStyle(fontSize:12,fontWeight:FontWeight.w700))),
      Expanded(child:DropdownButtonFormField<String>(
        value:value, isExpanded:true, isDense:true,
        decoration:const InputDecoration(border:OutlineInputBorder(),contentPadding:EdgeInsets.symmetric(horizontal:9,vertical:8)),
        items:keys.map((k)=>DropdownMenuItem(value:k,child:Text(labels[k]??k,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:12)))).toList(),
        onChanged:onChanged,
      )),
    ]));

  Widget _headerChoice(String label, String value, List<String> keys, ValueChanged<String?> onChanged) =>
    SizedBox(
      width: 190,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(label,style:const TextStyle(fontSize:11,fontWeight:FontWeight.w800)),
        const SizedBox(height:3),
        DropdownMenu<String>(
          key:ValueKey('$label:$value'),
          width:190,
          menuHeight:320,
          initialSelection: keys.contains(value) ? value : (keys.isEmpty ? null : keys.first),
          enableFilter:true,
          enableSearch:true,
          filterCallback:(entries,filter){
            final query=filter.trim().toLowerCase();
            if(query.isEmpty || query==value.toLowerCase()) return entries;
            return entries.where((entry)=>entry.label.toLowerCase().contains(query)).toList();
          },
          requestFocusOnTap:true,
          textStyle:const TextStyle(fontSize:11),
          inputDecorationTheme:const InputDecorationTheme(
            isDense:true,
            contentPadding:EdgeInsets.symmetric(horizontal:8,vertical:7),
            constraints:const BoxConstraints(minHeight:32,maxHeight:32),
            border:OutlineInputBorder(),
          ),
          dropdownMenuEntries:keys.map((key)=>DropdownMenuEntry<String>(value:key,label:key)).toList(),
          onSelected:onChanged,
        ),
      ]),
    );

  Widget _toggle(String label, bool value, ValueChanged<bool> onChanged) => SizedBox(
    width: 190, child: CheckboxListTile(
      dense:true, contentPadding:EdgeInsets.zero, controlAffinity:ListTileControlAffinity.leading,
      activeColor:_purple, value:value, onChanged:(v)=>onChanged(v==true),
      title:Text(label,style:const TextStyle(fontSize:12,fontWeight:FontWeight.w600)),
    ));

  Widget _slider(String label, double value, double min, double max, String suffix, ValueChanged<double> onChanged) =>
    Padding(padding:const EdgeInsets.symmetric(vertical:3),child:Row(children:[
      SizedBox(width:150,child:Text(label,style:const TextStyle(fontSize:12,fontWeight:FontWeight.w700))),
      Expanded(child:Slider(value:value,min:min,max:max,divisions:(max-min).round(),activeColor:_purple,onChanged:onChanged)),
      SizedBox(width:52,child:Text('${value.toStringAsFixed(0)}$suffix',textAlign:TextAlign.end,style:const TextStyle(fontSize:11))),
    ]));

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection:TextDirection.rtl,
    child:ErpScreenFrame(
      title:'استوديو تخطيط الشاشات',
      subtitle:'تخصيص تخطيط الواجهات مع الحفاظ على وظائف كل شاشة',
      icon:Icons.dashboard_customize_outlined,
      actions:[
        ElevatedButton.icon(onPressed:_loading?null:_save,icon:const Icon(Icons.save_outlined),label:const Text('حفظ الإعدادات')),
        const SizedBox(width:6),
        OutlinedButton.icon(onPressed:_loading?null:_syncPendingProfiles,icon:const Icon(Icons.cloud_sync_outlined),label:const Text('مزامنة التخطيطات')),
        const SizedBox(width:6),
        OutlinedButton.icon(onPressed:_loading?null:_reset,icon:const Icon(Icons.restart_alt),label:const Text('استعادة الافتراضي')),
      ],
      footer:Text(_syncMessage ?? 'التخطيطات تحفظ محلياً وتتم مزامنتها مركزياً عند توفر الاتصال وصلاحية مدير الشركة. إعدادات الألوان والكثافة تطبق على صفحات ERP؛ خيارات إظهار عناصر العنوان تعمل مع الإطار الموحد.'),
      child:_loading?const Center(child:CircularProgressIndicator()):SingleChildScrollView(
        padding:const EdgeInsets.all(4),
        child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          _section('استحضار الشاشة من هيكل البرنامج',Icons.account_tree_outlined,[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                _headerChoice('القائمة الرئيسية',_mainModule,_mainModules,(v){
                  if(v==null)return;
                  setState((){_mainModule=v;_subMenu=_subMenus.first;_screen=_menuScreens.first;_tab=_tabs.first;_apply(_current);});
                }),
                const SizedBox(width:8),
                _headerChoice('القائمة الفرعية',_subMenu,_subMenus,(v){
                  if(v==null)return;
                  setState(()=>_subMenu=v);
                  final nextScreens=_menuScreens;
                  setState((){_screen=nextScreens.first;_tab=_tabs.first;_apply(_current);});
                }),
                const SizedBox(width:8),
                _headerChoice('الشاشة',_screen,_menuScreens,(v){
                  if(v==null)return;
                  setState((){_screen=v;_tab=_tabs.first;_apply(_current);});
                }),
                const SizedBox(width:8),
                _headerChoice('التبويب',_tab,_tabs,(v)=>setState(()=>_tab=v??_tab)),
                const SizedBox(width:8),
                ElevatedButton.icon(onPressed:()=>setState(()=>_previewRequested=true),icon:const Icon(Icons.visibility_outlined),label:const Text('عرض')),
                const SizedBox(width:6),
                OutlinedButton.icon(
                  onPressed: _screen == 'فاتورة بيع' ? () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => ErpOperationalDocumentsScreen(
                      kind: ErpOperationalKind.sales,
                      initialDocumentType: 'invoice',
                      previewOnly: true,
                      initialTab: _tabs.indexOf(_tab).clamp(0, 4).toInt(),
                    ),
                  )) : null,
                  icon: const Icon(Icons.open_in_new_rounded),
                  label: const Text('معاينة فاتورة البيع الأصلية'),
                ),
              ]),
            ),
            const Text('اختر المسار من القوائم الأربع ثم اضغط عرض لاستحضار نموذج معاينة الشاشة والتبويب المحددين.',style:TextStyle(fontSize:11,color:Colors.black54)),
          ]),
          _section('مكتبة الأنماط الاحترافية',Icons.auto_awesome,[
            _choice('الثيم العام',_themePreset,
              ['glossy_neon_luxury','neon_purple','glass_orange','platinum','royal_violet','classic'],
              {'glossy_neon_luxury':'Glossy Neon Luxury','neon_purple':'Neon Purple','glass_orange':'Glass Orange','platinum':'Platinum','royal_violet':'Royal Violet','classic':'Classic'},
              (v){if(v!=null)_selectThemePreset(v);}),
            _choice('ستايل الهيدر',_headerStyle,['glossy','glass','neon','minimal'],
              {'glossy':'Glossy فاخر','glass':'Glass زجاجي','neon':'Neon مضيء','minimal':'Minimal بسيط'},
              (v)=>setState(()=>_headerStyle=v??_headerStyle)),
            _choice('ستايل الأزرار',_buttonStyle,['glossy','glass','neon','pill','outline'],
              {'glossy':'Glossy لامع','glass':'Glass شفاف','neon':'Neon مضيء','pill':'Pill دائري','outline':'Outline محدد'},
              (v)=>setState(()=>_buttonStyle=v??_buttonStyle)),
            _choice('ستايل الجداول',_tableStyle,['glass','neon','minimal','outlined'],
              {'glass':'Glass زجاجي','neon':'Neon مضيء','minimal':'Minimal هادئ','outlined':'Outlined بحدود'},
              (v)=>setState(()=>_tableStyle=v??_tableStyle)),
            _choice('ستايل الأشجار',_treeStyle,['neon','nested_cards','compact','outlined'],
              {'neon':'Neon متوهج','nested_cards':'Nested Cards متداخل','compact':'Compact مضغوط','outlined':'Outlined محدد'},
              (v)=>setState(()=>_treeStyle=v??_treeStyle)),
            const Text('تؤثر الاختيارات على إطار الشاشة ومكونات Material المشتركة. تحريك التبويبات وشريط المهام يعمل في الإطار الموحد؛ تغيير بنية Grid/Tree أو نقل التاريخ والصور داخل شاشة مخصصة يحتاج Adapter للشاشة.',style:TextStyle(fontSize:11,color:Colors.black54)),
          ]),
          _section('طريقة عرض البيانات',Icons.view_quilt_outlined,[
            _choice('خط الشاشة',_fontFamily,['Tajawal','Kufam'],{'Tajawal':'Tajawal','Kufam':'Kufam'},(v)=>setState(()=>_fontFamily=v??_fontFamily)),
            _choice('شكل الأيقونات',_iconPreset,['rounded','outline'],{'rounded':'دائرية ممتلئة','outline':'خطية Outline'},(v)=>setState(()=>_iconPreset=v??_iconPreset)),
            _choice('نمط العرض',_view,_views.keys.toList(),_views,(v)=>setState(()=>_view=v??_view)),
            _choice('شكل Grid Data',_gridStyle,['compact','comfortable','striped','outlined'],{'compact':'مضغوط','comfortable':'مريح','striped':'صفوف متبادلة','outlined':'حدود كاملة'},(v)=>setState(()=>_gridStyle=v??_gridStyle)),
            _toggle('إظهار الشريط الجانبي',_showSidebar,(v)=>setState(()=>_showSidebar=v)),
          ]),
          _section('ترتيب أزرار فاتورة البيع',Icons.swap_vert,[
            const Text('اسحب العناصر لتغيير ترتيب ظهور الأزرار في الهيدر الفعلي لفاتورة البيع.',style:TextStyle(fontSize:11,color:Colors.black54)),
            const SizedBox(height:6),
            ReorderableListView(
              shrinkWrap:true,
              physics:const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles:false,
              onReorder:(oldIndex,newIndex)=>setState((){
                if(newIndex>oldIndex)newIndex--;
                final item=_salesActionOrder.removeAt(oldIndex);
                _salesActionOrder.insert(newIndex,item);
              }),
              children:[
                for(var index=0;index<_salesActionOrder.length;index++)
                  ListTile(
                    key:ValueKey('sales-action-${_salesActionOrder[index]}'),
                    dense:true,
                    visualDensity:VisualDensity.compact,
                    leading:const Icon(Icons.drag_indicator,color:_purple),
                    title:Text(_salesActionOrder[index],style:const TextStyle(fontSize:12,fontWeight:FontWeight.w700)),
                    trailing:ReorderableDragStartListener(index:index,child:const Icon(Icons.drag_handle)),
                  ),
              ],
            ),
          ]),
          _section('ترتيب خانات بيانات فاتورة البيع',Icons.view_agenda_outlined,[
            const Text('اسحب الخانات لتغيير ترتيب ظهورها في منطقة بيانات المستند والعميل.',style:TextStyle(fontSize:11,color:Colors.black54)),
            const SizedBox(height:6),
            ReorderableListView(
              shrinkWrap:true,
              physics:const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles:false,
              onReorder:(oldIndex,newIndex)=>setState((){
                if(newIndex>oldIndex)newIndex--;
                final item=_salesFieldOrder.removeAt(oldIndex);
                _salesFieldOrder.insert(newIndex,item);
              }),
              children:[
                for(var index=0;index<_salesFieldOrder.length;index++)
                  ListTile(
                    key:ValueKey('sales-field-${_salesFieldOrder[index]}'),
                    dense:true,
                    visualDensity:VisualDensity.compact,
                    leading:const Icon(Icons.drag_indicator,color:_purple),
                    title:Text(_salesFieldOrder[index],style:const TextStyle(fontSize:12,fontWeight:FontWeight.w700)),
                    trailing:ReorderableDragStartListener(index:index,child:const Icon(Icons.drag_handle)),
                  ),
              ],
            ),
          ]),
          _section('مواضع عناصر الشاشة',Icons.open_with,[
            _choice('مكان التبويبات',_tabsPosition,_positions.keys.toList(),_positions,(v)=>setState(()=>_tabsPosition=v??_tabsPosition)),
            _choice('مكان أزرار المهام',_tasksPosition,['top','below_title','bottom','hidden'],{'top':'أعلى الشاشة','below_title':'أسفل العنوان','bottom':'أسفل الشاشة','hidden':'مخفي'},(v)=>setState(()=>_tasksPosition=v??_tasksPosition)),
            _choice('مكان التاريخ والفلاتر الزمنية',_datePosition,_positions.keys.toList(),_positions,(v)=>setState(()=>_datePosition=v??_datePosition)),
            _choice('مكان الصور',_imagesPosition,_positions.keys.toList(),_positions,(v)=>setState(()=>_imagesPosition=v??_imagesPosition)),
            _choice('مكان شريط التمرير',_scrollPosition,['right','left','hidden'],{'right':'يمين المحتوى','left':'يسار المحتوى','hidden':'مخفي'},(v)=>setState(()=>_scrollPosition=v??_scrollPosition)),
          ]),
          _section('إظهار وإخفاء المكونات',Icons.visibility_outlined,[
            Wrap(spacing:8,runSpacing:0,children:[
              _toggle('العنوان',_showTitle,(v)=>setState(()=>_showTitle=v)),
              _toggle('التبويبات',_showTabs,(v)=>setState(()=>_showTabs=v)),
              _toggle('أزرار المهام',_showTasks,(v)=>setState(()=>_showTasks=v)),
              _toggle('التاريخ',_showDate,(v)=>setState(()=>_showDate=v)),
              _toggle('التذييل ومعلومات الصفحة',_showFooter,(v)=>setState(()=>_showFooter=v)),
              _toggle('الصور',_showImages,(v)=>setState(()=>_showImages=v)),
              _toggle('أشرطة التمرير',_showScroll,(v)=>setState(()=>_showScroll=v)),
            ]),
          ]),
          _section('الأبعاد والمسافات',Icons.aspect_ratio,[
            const Padding(padding:EdgeInsets.symmetric(vertical:3),child:Row(children:[SizedBox(width:150,child:Text('معيار ارتفاع الصف والخانة',style:TextStyle(fontSize:12,fontWeight:FontWeight.w700))),Expanded(child:Text('صف 36 px • خانة 32 px • ثابت حسب سياسة البرنامج',style:TextStyle(fontSize:11,color:Colors.black54)))])),
            _slider('المسافة بين العناصر',_spacing,0,20,' px',(v)=>setState(()=>_spacing=v)),
            const Padding(padding:EdgeInsets.symmetric(vertical:3),child:Row(children:[SizedBox(width:150,child:Text('المسافة بين أعمدة الجريد',style:TextStyle(fontSize:12,fontWeight:FontWeight.w700))),Expanded(child:Text('2 px • معيار موحد ثابت',style:TextStyle(fontSize:11,color:Colors.black54)))])),
            _slider('عرض منطقة المحتوى',_contentWidth,60,100,'%',(v)=>setState(()=>_contentWidth=v)),
            _slider('استدارة الزوايا',_cornerRadius,0,24,' px',(v)=>setState(()=>_cornerRadius=v)),
          ]),
          _section('ألوان الواجهة',Icons.palette_outlined,[
            Wrap(spacing:8,children:[
              for(final entry in <String,Color>{'البنفسجي':_purple,'البرتقالي':_orange,'الوردي':const Color(0xFFFF27C3),'أزرق':const Color(0xFF1976D2),'رمادي داكن':const Color(0xFF424242)}.entries)
                ChoiceChip(label:Text(entry.key),selected:_primary==entry.value,onSelected:(_)=>setState(()=>_primary=entry.value),selectedColor:entry.value.withValues(alpha:.18),side:BorderSide(color:entry.value)),
            ]),
            const SizedBox(height:6),
            Row(children:[const Text('لون التمييز: ',style:TextStyle(fontSize:12,fontWeight:FontWeight.w700)),Container(width:24,height:24,decoration:BoxDecoration(color:_accent,borderRadius:BorderRadius.circular(6))),const SizedBox(width:8),Text('#${_accent.toARGB32().toRadixString(16).substring(2).toUpperCase()}',style:const TextStyle(fontSize:11))]),
            Wrap(spacing:6,children:[
              for(final c in const [Color(0xFFFFA015),Color(0xFFFF27C3),Color(0xFF1976D2),Color(0xFF26A69A),Color(0xFF6D4C41)])
                InkWell(onTap:()=>setState(()=>_accent=c),child:Container(width:25,height:25,decoration:BoxDecoration(color:c,shape:BoxShape.circle,border:Border.all(color:Colors.black12)))),
            ]),
          ]),
          if(_previewRequested) _section('معاينة فورية للتخطيط',Icons.preview_outlined,[
            Container(
              padding:const EdgeInsets.all(10),
              decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(_cornerRadius),border:Border.all(color:_primary.withValues(alpha:.35)),boxShadow:const [BoxShadow(color:Color(0x10000000),blurRadius:5)]),
              child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                if(_showTitle)Text(_screen,style:TextStyle(color:_primary,fontWeight:FontWeight.w900,fontSize:17)),
                Text('$_mainModule  /  $_subMenu  /  $_tab',style:TextStyle(color:_primary.withValues(alpha:.75),fontSize:10,fontWeight:FontWeight.w700)),
                if(_showTabs)Padding(padding:const EdgeInsets.symmetric(vertical:5),child:Wrap(spacing:5,children:['بيانات','حركات','تقارير'].map((t)=>Chip(label:Text(t),backgroundColor:_primary.withValues(alpha:.10),side:BorderSide(color:_primary))).toList())),
                if(_showTasks)Wrap(spacing:5,children:['تحديث','إضافة','حفظ','تعديل','حذف','معاينة','طباعة','Excel','PDF'].map((t)=>Container(padding:const EdgeInsets.symmetric(horizontal:9,vertical:6),decoration:BoxDecoration(color:_accent.withValues(alpha:.16),borderRadius:BorderRadius.circular(7)),child:Text(t,style:const TextStyle(fontSize:10)))).toList()),
                const SizedBox(height:8),
                Container(height:36,alignment:Alignment.centerRight,padding:const EdgeInsets.symmetric(horizontal:8),color:_primary.withValues(alpha:.06),child:Text(_screen == 'فاتورة بيع' ? 'معاينة فاتورة البيع • تبويب $_tab • ${_views[_view]} • ${_gridStyle}' : 'معاينة $_screen • تبويب $_tab • ${_views[_view]} • ${_gridStyle}',style:const TextStyle(fontSize:11))),
                if(_showImages)const Align(alignment:Alignment.centerLeft,child:Icon(Icons.image_outlined,size:30,color:Colors.black38)),
                if(_showFooter)const Text('معلومات الصفحة • إجمالي السجلات • حالة التحميل',style:TextStyle(fontSize:10,color:Colors.black54)),
              ]),
            ),
          ]),
        ]),
      ),
    ),
  );
}
