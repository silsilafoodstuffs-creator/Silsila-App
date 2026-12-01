import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:data_table_2/data_table_2.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/activity_service.dart';

const _tickerPurple = Color(0xFF3E007D);

/// Fixed ticker circle. The image itself can be dragged and zoomed without
/// changing the circle's size or decorative frame.
class _TickerBrandCircle extends StatelessWidget {
  const _TickerBrandCircle({required this.bytes, this.size = 60});
  final Uint8List? bytes;
  final double size;

  @override
  Widget build(BuildContext context) {
    final innerSize = size - 10;
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(3),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: SweepGradient(colors: [
          Color(0xFFFFA015), Color(0xFFFF27C3), _tickerPurple, Color(0xFFFFA015),
        ]),
      ),
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
        clipBehavior: Clip.antiAlias,
        child: ClipOval(
          child: bytes == null
              ? const Icon(Icons.storefront_outlined, color: _tickerPurple, size: 27)
              : InteractiveViewer(
                  constrained: false,
                  panEnabled: true,
                  scaleEnabled: true,
                  panAxis: PanAxis.free,
                  minScale: 1,
                  maxScale: 5,
                  boundaryMargin: EdgeInsets.all(size / 2),
                  child: SizedBox(
                    width: innerSize,
                    height: innerSize,
                    child: Image.memory(
                      bytes!,
                      width: innerSize,
                      height: innerSize,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const Center(child: Icon(
                        Icons.storefront_outlined,
                        color: _tickerPurple,
                      )),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

class _TickerNumberCircle extends StatelessWidget {
  const _TickerNumberCircle({required this.number, this.size = 58});
  final int number;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    padding: const EdgeInsets.all(3),
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      gradient: SweepGradient(colors: [
        Color(0xFFFFA015), Color(0xFFFF27C3), _tickerPurple, Color(0xFFFFA015),
      ]),
    ),
    child: Container(
      decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
      alignment: Alignment.center,
      child: Text('$number', style: const TextStyle(
        color: _tickerPurple, fontWeight: FontWeight.w900, fontSize: 15,
      )),
    ),
  );
}

class _TickerAdsPreview extends StatefulWidget {
  const _TickerAdsPreview({required this.brands});

  final List<Map<String, dynamic>> brands;

  @override
  State<_TickerAdsPreview> createState() => _TickerAdsPreviewState();
}

class _TickerAdsPreviewState extends State<_TickerAdsPreview> {
  final ScrollController _scrollController = ScrollController();
  Timer? _timer;
  bool _autoScroll = true;
  double _speed = 0.55;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 24), (_) {
      if (!_autoScroll || !mounted || !_scrollController.hasClients ||
          (widget.brands.isEmpty ? 6 : widget.brands.length) < 2) return;
      final position = _scrollController.position;
      if (position.maxScrollExtent <= 0) return;
      final next = position.pixels + _speed;
      _scrollController.jumpTo(next >= position.maxScrollExtent ? 0 : next);
    });
  }

  @override
  void didUpdateWidget(covariant _TickerAdsPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.brands.length != widget.brands.length &&
        _scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  Uint8List? _bytes(dynamic value) {
    if (value == null) return null;
    final raw = value.toString();
    final hex = raw.startsWith(r'\x') ? raw.substring(2) : raw;
    if (hex.isEmpty || hex.length.isOdd) return null;
    try {
      return Uint8List.fromList(List<int>.generate(
        hex.length ~/ 2,
        (index) => int.parse(hex.substring(index * 2, index * 2 + 2), radix: 16),
      ));
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: const Color(0xFFFAF8FC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE4D9EF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            const Expanded(
              child: Text('معاينة تفاعلية لشريط البراندات',
                style: TextStyle(color: _tickerPurple, fontWeight: FontWeight.w900)),
            ),
            const Text('تمرير تلقائي', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
            Switch.adaptive(
              value: _autoScroll,
              activeColor: _tickerPurple,
              onChanged: (value) => setState(() => _autoScroll = value),
            ),
          ]),
          Row(children: [
            const Text('السرعة', style: TextStyle(fontSize: 11, color: _tickerPurple, fontWeight: FontWeight.w700)),
            Expanded(
              child: Slider(
                value: _speed,
                min: 0.2,
                max: 2.0,
                divisions: 18,
                activeColor: _tickerPurple,
                onChanged: (value) => setState(() => _speed = value),
              ),
            ),
            SizedBox(width: 34, child: Text(_speed.toStringAsFixed(1), textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700))),
          ]),
          const Text(
            'اسحب الشعار داخل دائرته لتحريكه، واستخدم إصبعين للتكبير أو التصغير دون تغيير حجم الدائرة. اسحب خارج الدوائر لتحريك الشريط.',
            style: TextStyle(fontSize: 10, color: Colors.black54),
          ),
          const SizedBox(height: 7),
          SizedBox(
            height: 100,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: SizedBox(
                      width: MediaQuery.sizeOf(context).width - 64,
                      height: 94,
                      child: NotificationListener<UserScrollNotification>(
                        onNotification: (notification) {
                          if (notification.direction != ScrollDirection.idle && _autoScroll) {
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (mounted) setState(() => _autoScroll = false);
                            });
                          }
                          return false;
                        },
                        child: ListView.builder(
                          controller: _scrollController,
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          itemCount: widget.brands.isEmpty ? 6 : widget.brands.length,
                          itemBuilder: (context, index) {
                            final brand = widget.brands.isEmpty ? <String, dynamic>{} : widget.brands[index];
                            final bytes = _bytes(brand['logo_data']);
                            final name = (brand['brand_name'] ?? (widget.brands.isEmpty ? 'براند' : '')).toString();
                            return SizedBox(
                              width: 78,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.start,
                                children: [
                                  _TickerBrandCircle(bytes: bytes),
                                  const SizedBox(height: 3),
                                  SizedBox(width: 74, child: Text(name, maxLines: 1,
                                    overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                                    style: const TextStyle(fontSize: 9, color: _tickerPurple, fontWeight: FontWeight.w700))),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class ErpAppTickerAdsTab extends StatefulWidget {
  const ErpAppTickerAdsTab({
    super.key,
    required this.companyId,
    required this.appId,
  });

  final String? companyId;
  final String? appId;

  @override
  State<ErpAppTickerAdsTab> createState() => _ErpAppTickerAdsTabState();
}

class _ErpAppTickerAdsTabState extends State<ErpAppTickerAdsTab> {
  final _search = TextEditingController();
  List<Map<String, dynamic>> _brands = [];
  List<Map<String, String>> _activities = [];
  String _activityCode = 'ALL';
  bool _loading = false;
  bool _tickerEnabled = true;
  bool _savingTickerEnabled = false;
  String? _error;

  SupabaseClient get _db => Supabase.instance.client;
  String _s(dynamic value) => (value ?? '').toString();


  bool get _ready =>
      (widget.companyId ?? '').trim().isNotEmpty &&
      (widget.appId ?? '').trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _loadActivities();
    _loadTickerSetting();
    _load();
  }

  @override
  void didUpdateWidget(covariant ErpAppTickerAdsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.companyId != widget.companyId ||
        oldWidget.appId != widget.appId) {
      _loadTickerSetting();
      _load();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadActivities() async {
    try {
      final rows = await ActivityService().getActivities();
      if (!mounted) return;
      setState(() {
        _activities = rows.map((row) => <String, String>{
          'code': _s(row['code']),
          'name': _s(row['name']),
        }).where((row) =>
          row['code']!.isNotEmpty && row['name']!.isNotEmpty).toList();
      });
    } catch (_) {
      // Global scope remains usable if the activity catalogue is unavailable.
    }
  }

  Future<void> _loadTickerSetting() async {
    if (!_ready) return;
    try {
      final row = await _db.from('erp_managed_apps')
          .select('ticker_enabled')
          .eq('id', widget.appId!.trim())
          .eq('company_id', widget.companyId!.trim())
          .maybeSingle();
      if (!mounted) return;
      setState(() => _tickerEnabled = row?['ticker_enabled'] != false);
    } catch (error) {
      if (mounted) setState(() => _error = 'تعذر قراءة إعداد ظهور شريط البراندات: $error');
    }
  }

  Future<void> _setTickerEnabled(bool enabled) async {
    if (!_ready || _savingTickerEnabled) return;
    final previous = _tickerEnabled;
    setState(() { _tickerEnabled = enabled; _savingTickerEnabled = true; _error = null; });
    try {
      final result = await _db.from('erp_managed_apps')
          .update({'ticker_enabled': enabled})
          .eq('id', widget.appId!.trim())
          .eq('company_id', widget.companyId!.trim())
          .select('ticker_enabled')
          .maybeSingle();
      if (result == null || result['ticker_enabled'] != enabled) {
        throw StateError('لم يتم تأكيد حفظ إعداد الظهور.');
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _tickerEnabled = previous;
          _error = 'تعذر حفظ إعداد ظهور شريط البراندات: $error';
        });
      }
    } finally {
      if (mounted) setState(() => _savingTickerEnabled = false);
    }
  }

  Future<void> _load() async {
    if (!_ready) {
      if (mounted) setState(() => _error =
          'اختر شركة نشطة واحفظ سجل تطبيق سلسلة أولًا من إدارة التطبيقات.');
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      final result = await _db.from('erp_brands')
          .select('id,brand_code,brand_name,brand_name_en,logo_data,logo_mime_type,is_active,show_in_app,activity_code,display_order')
          .eq('company_id', widget.companyId!.trim())
          .eq('is_active', true)
          .eq('is_system', false)
          .eq('show_in_app', true)
          .order('display_order')
          .order('brand_code');
      var brandRows = List<Map<String, dynamic>>.from(result);
      if (_activityCode != 'ALL') {
        brandRows = brandRows.where((brand) => _s(brand['activity_code']) == _activityCode).toList();
      }
      if (!mounted) return;
      setState(() {
        _brands = brandRows;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'تعذر تحميل البراندات الظاهرة في التطبيق. تأكد من تطبيق تحديث قاعدة البيانات: $error';
      });
    }
  }

  List<Map<String, dynamic>> get _visibleBrands {
    final term = _search.text.trim().toLowerCase();
    if (term.isEmpty) return _brands;
    return _brands.where((brand) =>
      _s(brand['brand_name']).toLowerCase().contains(term) ||
      _s(brand['brand_name_en']).toLowerCase().contains(term) ||
      _s(brand['brand_code']).toLowerCase().contains(term)
    ).toList();
  }

  Uint8List? _logoBytes(dynamic value) {
    if (value == null) return null;
    final raw = value.toString();
    final hex = raw.startsWith(r'\x') ? raw.substring(2) : raw;
    if (hex.isEmpty || hex.length.isOdd) return null;
    try {
      return Uint8List.fromList(List<int>.generate(
        hex.length ~/ 2,
        (index) => int.parse(hex.substring(index * 2, index * 2 + 2), radix: 16),
      ));
    } catch (_) {
      return null;
    }
  }

  Future<void> _refresh() async => _load();

  Future<void> _changeActivity(String nextCode) async {
    if (nextCode == _activityCode) return;
    if (!mounted) return;
    setState(() => _activityCode = nextCode);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final brands = _visibleBrands;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Row(children: [
              const Icon(Icons.view_carousel_outlined, color: _tickerPurple),
              const SizedBox(width: 8),
              const Expanded(child: Text(
                'إعلانات شريط التمرير',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: _tickerPurple),
              )),
              const Text('يظهر في التطبيق', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
              Switch.adaptive(
                value: _tickerEnabled,
                activeColor: _tickerPurple,
                onChanged: _savingTickerEnabled ? null : _setTickerEnabled,
              ),
              IconButton(
                tooltip: 'تحديث',
                onPressed: _loading ? null : _refresh,
                icon: const Icon(Icons.refresh),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: DropdownButtonFormField<String>(
              value: _activityCode,
              isDense: true,
              decoration: const InputDecoration(
                labelText: 'نطاق الإعلانات حسب النشاط',
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem(
                  value: 'ALL',
                  child: Text('كل الأنشطة (إعلان عام)'),
                ),
                ..._activities.map((activity) => DropdownMenuItem(
                  value: activity['code'],
                  child: Text('${activity['name']} — ${activity['code']}'),
                )),
              ],
              onChanged: _loading ? null : (value) =>
                  _changeActivity(value ?? 'ALL'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: TextField(
      textAlignVertical: TextAlignVertical.center,
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'ابحث باسم البراند العربي أو الإنجليزي أو كوده',
                prefixIcon: Icon(Icons.search, color: _tickerPurple),
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Text(
              'يظهر شريط الدوائر مع كل نشاط حتى عند عدم وجود براندات؛ وعند عدم وجود براندات نشطة تظهر دوائر افتراضية. يمكنك إخفاء الشريط بالكامل من مفتاح «يظهر في التطبيق». ترتيب البراندات حسب شاشة بيانات البراندات.',
              style: TextStyle(color: Colors.grey.shade700, height: 1.4),
            ),
          ),
          if (!_tickerEnabled)
            const Padding(padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6), child: Text('شريط البراندات مخفي حاليًا عن التطبيق.', style: TextStyle(color: Colors.deepOrange, fontWeight: FontWeight.w700))),
          _TickerAdsPreview(brands: _brands),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(10),
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : brands.isEmpty
                    ? Center(
                        child: Text(
                          _search.text.trim().isEmpty
                              ? 'لا توجد براندات نشطة لعرضها في هذا النطاق.'
                              : 'لا توجد براندات مطابقة للبحث.',
                          textAlign: TextAlign.center,
                        ),
                      )
                    : DataTable2(
                        minWidth: 470,
                        fixedTopRows: 1,
                        columnSpacing: 2,
                        horizontalMargin: 2,
                        headingRowHeight: 42,
                        dataRowHeight: 70,
                        showCheckboxColumn: false,
                        headingRowColor: WidgetStateProperty.all(
                          const Color(0xFFF5EFFB),
                        ),
                        columns: const [
                          DataColumn2(
                            label: Text('الصورة'),
                            size: ColumnSize.S,
                            fixedWidth: 68,
                          ),
                          DataColumn2(
                            label: Text('م'),
                            size: ColumnSize.S,
                            fixedWidth: 64,
                          ),
                          DataColumn2(
                            label: Text('كود البراند'),
                            size: ColumnSize.M,
                            fixedWidth: 90,
                          ),
                          DataColumn2(
                            label: Text('معاينة دائرية'),
                            size: ColumnSize.S,
                            fixedWidth: 78,
                          ),
                          DataColumn2(
                            label: Text('اسم البراند'),
                            size: ColumnSize.L,
                          ),
                        ],
                        rows: brands.asMap().entries.map((entry) {
                          final rowIndex = entry.key + 1;
                          final brand = entry.value;
                          final bytes = _logoBytes(brand['logo_data']);
                          return DataRow(cells: [
                            DataCell(
                              Center(child: _TickerBrandCircle(bytes: bytes, size: 58)),
                            ),
                            DataCell(
                              Center(child: _TickerNumberCircle(number: rowIndex, size: 58)),
                            ),
                            DataCell(
                              Text(
                                _s(brand['brand_code']),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            DataCell(
                              Center(
                                child: _TickerBrandCircle(
                                  bytes: bytes,
                                  size: 58,
                                ),
                              ),
                            ),
                            DataCell(
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _s(brand['brand_name']),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  if (_s(brand['brand_name_en']).trim().isNotEmpty)
                                    Text(
                                      _s(brand['brand_name_en']),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 10,
                                        color: Colors.black54,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ]);
                        }).toList(),
                      ),
          ),
        ],
      ),
    );
  }
}
