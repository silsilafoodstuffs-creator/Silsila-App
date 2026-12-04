import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/erp_app_asset_storage.dart';
import '../../services/activity_service.dart';
import '../services/erp_app_management_service.dart';
import '../services/erp_app_settings.dart';
import 'erp_app_ticker_ads_tab.dart';

const _adsPurple = Color(0xFF3E007D);
const _adsOrange = Color(0xFFFFA015);
const _bannerSlots = <String>['إعلان 1', 'إعلان 2', 'إعلان 3', 'إعلان 4', 'إعلان 5', 'إعلان 6', 'إعلان 7', 'إعلان 8', 'إعلان 9', 'إعلان 10'];
const _introSlot = 'إعلان البداية';
const _allActivities = 'ALL';

class ErpAppAdvertisementsScreen extends StatefulWidget {
  const ErpAppAdvertisementsScreen({
    super.key,
    required this.companyId,
    required this.appId,
  });

  final String? companyId;
  final String? appId;

  @override
  State<ErpAppAdvertisementsScreen> createState() => _ErpAppAdvertisementsScreenState();
}

class _ErpAppAdvertisementsScreenState extends State<ErpAppAdvertisementsScreen> {
  final _repository = ErpAppManagementService();
  final _storage = ErpAppAssetStorage(bucket: 'silsila-public-ads');
  final _picker = ImagePicker();
  final Map<String, Future<String>> _urls = {};
  List<ErpAppAssetRecord> _assets = const [];
  bool _loading = false;
  String? _error;
  String? _message;
  String? _busySlot;
  String _selectedActivityCode = _allActivities;
  List<Map<String, String>> _activities = const [];
  final Map<String, String> _targetTypes = {};
  final Map<String, String> _targetCodes = {};
  final Map<String, int> _durations = {};

  List<String> get _adSlots => [..._bannerSlots, _introSlot];

  String _assetTypeForSlot(String slot) =>
      _bannerSlots.contains(slot) ? 'banner_ad' : 'intro_ad';

  bool get _isGlobalScope => _selectedActivityCode == _allActivities;

  bool get _ready =>
      (widget.companyId ?? '').trim().isNotEmpty &&
      (widget.appId ?? '').trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _loadActivities();
    _load();
  }

  @override
  void didUpdateWidget(covariant ErpAppAdvertisementsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.companyId != widget.companyId || oldWidget.appId != widget.appId) {
      _urls.clear();
      _load();
    }
  }

  Future<void> _loadActivities() async {
    final rows = await ActivityService().getActivities();
    if (!mounted) return;
    setState(() {
      _activities = rows.map((row) => <String, String>{
        'code': row['code']?.toString() ?? '',
        'name': row['name']?.toString() ?? '',
      }).where((row) => row['code']!.isNotEmpty && row['name']!.isNotEmpty).toList();
      if (_selectedActivityCode != _allActivities && !_activities.any((a) => a['code'] == _selectedActivityCode)) {
        _selectedActivityCode = _allActivities;
      }
    });
  }

  Future<void> _load() async {
    if (!_ready) {
      if (mounted) setState(() {
        _loading = false;
        _error = 'اختر شركة نشطة واحفظ سجل تطبيق سلسلة أولًا من إدارة التطبيقات.';
      });
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      final records = await _repository.listAssets(appId: widget.appId!, limit: 300);
      if (!mounted) return;
      setState(() {
        _assets = records.where((record) => record.assetType == 'banner_ad' || record.assetType == 'intro_ad').toList();
        for (final record in records) {
          final key = _keyFor(record.displayName, record.activityCode);
          _targetTypes[key] = record.targetType;
          _targetCodes[key] = record.targetCode ?? '';
          _durations[key] = record.durationSeconds;
        }
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'تعذر تحميل الإعلانات. تأكد من تطبيق تحديث قاعدة البيانات وصلاحيات التخزين: $error';
      });
    }
  }

  String? get _scopeCode => _isGlobalScope ? null : _selectedActivityCode;

  String _keyFor(String slot, String? activityCode) => '${activityCode ?? _allActivities}::$slot';

  ErpAppAssetRecord? _forSlot(String slot, {bool globalOnly = false}) {
    final wantedCode = globalOnly ? null : _scopeCode;
    for (final asset in _assets) {
      if (asset.displayName == slot && asset.activityCode == wantedCode) return asset;
    }
    return null;
  }

  ErpAppAssetRecord? _effectiveSlot(String slot) =>
      _forSlot(slot) ?? (_isGlobalScope ? null : _forSlot(slot, globalOnly: true));

  Future<String> _signedUrl(String path) {
    return _urls.putIfAbsent(path, () => _storage.createSignedImageUrl(storagePath: path));
  }

  Future<void> _chooseImage(String slot, {required bool camera, bool video = false}) async {
    if (!_ready || _busySlot != null) return;
    setState(() { _busySlot = slot; _error = null; _message = null; });
    String? newPath;
    var registered = false;
    try {
      String fileName;
      Uint8List bytes;
      String mime;
      if (video) {
        if (camera) {
          final picked = await _picker.pickVideo(
            source: ImageSource.camera,
            maxDuration: const Duration(seconds: 15),
          );
          if (picked == null) return;
          fileName = picked.name;
          bytes = await picked.readAsBytes();
        } else {
          final result = await FilePicker.platform.pickFiles(
            type: FileType.video,
            allowMultiple: false,
            withData: true,
          );
          if (result == null || result.files.isEmpty) return;
          final picked = result.files.single;
          if (picked.bytes == null || picked.bytes!.isEmpty) {
            throw StateError('تعذر قراءة الفيديو؛ اختر الملف مرة أخرى.');
          }
          fileName = picked.name;
          bytes = picked.bytes!;
        }
        mime = 'video/mp4';
      } else if (camera) {
        final image = await _picker.pickImage(
          source: ImageSource.camera,
          imageQuality: 92,
          maxWidth: 2400,
        );
        if (image == null) return;
        bytes = await image.readAsBytes();
        fileName = image.name.isEmpty ? '$slot.jpg' : image.name;
        mime = _mimeFor(fileName);
      } else {
        final result = await FilePicker.platform.pickFiles(
          type: FileType.image,
          allowMultiple: false,
          withData: true,
        );
        if (result == null || result.files.isEmpty) return;
        final file = result.files.single;
        if (file.bytes == null || file.bytes!.isEmpty) {
          throw StateError('تعذر قراءة الصورة؛ اختر الملف مرة أخرى.');
        }
        fileName = file.name;
        bytes = file.bytes!;
        mime = _mimeFor(fileName);
      }
      if (video) {
        newPath = await _storage.uploadVideo(
          companyId: widget.companyId!, appId: widget.appId!, fileName: fileName,
          bytes: bytes, assetType: 'intro_ad',
        );
      } else {
        if (bytes.length > 8 * 1024 * 1024) {
          throw ArgumentError('الحد الأقصى لحجم الصورة 8 ميجابايت.');
        }
        newPath = await _storage.uploadImage(
        companyId: widget.companyId!,
        appId: widget.appId!,
        fileName: fileName,
        bytes: bytes,
        contentType: mime,
          assetType: _assetTypeForSlot(slot),
        );
      }
      final old = _forSlot(slot);
      await _repository.registerAsset(ErpAppAssetRecord(
        appId: widget.appId!,
        assetType: _assetTypeForSlot(slot),
        activityCode: _scopeCode,
        storagePath: newPath,
        displayName: slot,
        mimeType: mime,
        fileSizeBytes: bytes.length,
        altText: 'إعلان سلسلة - $slot',
        targetType: _targetTypes[_keyFor(slot, _scopeCode)] ?? 'none',
        targetCode: (_targetCodes[_keyFor(slot, _scopeCode)] ?? '').trim().isEmpty ? null : _targetCodes[_keyFor(slot, _scopeCode)]!.trim(),
        durationSeconds: _durations[_keyFor(slot, _scopeCode)] ?? (slot == _introSlot ? 4 : 2),
      ));
      registered = true;
      // The new image is registered first. Only then remove the previous slot image.
      if (old != null && old.id != null) {
        await _repository.deleteAssetRecord(assetId: old.id!);
        try {
          await _storage.deleteImage(
            companyId: widget.companyId!,
            appId: widget.appId!,
            storagePath: old.storagePath,
          );
        } catch (_) {
          // The new slot is already active; a stale old object is safe to clean up later.
        }
      }
      _urls.clear();
      if (!mounted) return;
      setState(() => _message = 'تم حفظ $slot بنجاح. سيظهر الإعلان في واجهة التطبيق بعد تحديث بياناته.');
      await _load();
    } catch (error) {
      if (newPath != null && !registered) {
        try {
          await _storage.deleteImage(companyId: widget.companyId!, appId: widget.appId!, storagePath: newPath);
        } catch (_) {}
      }
      if (registered) {
        _urls.clear();
        await _load();
      }
      if (mounted) setState(() => _error = registered
          ? 'تم حفظ الإعلان الجديد، لكن تعذر تنظيف الإعلان السابق: $error'
          : 'تعذر حفظ $slot: $error');
    } finally {
      if (mounted) setState(() => _busySlot = null);
    }
  }

  String _mimeFor(String fileName) {
    final ext = fileName.split('.').last.toLowerCase();
    switch (ext) {
      case 'jpg':
      case 'jpeg': return 'image/jpeg';
      case 'png': return 'image/png';
      case 'webp': return 'image/webp';
      case 'gif': return 'image/gif';
      case 'mp4': return 'video/mp4';
      default: throw ArgumentError('الصيغ المدعومة JPG وPNG وWEBP وGIF، وفيديو MP4 لإعلان البداية.');
    }
  }

  Future<void> _setSlotEnabled(ErpAppAssetRecord asset, bool enabled) async {
    if (asset.id == null || _busySlot != null) return;
    final slot = asset.displayName;
    setState(() { _busySlot = slot; _error = null; _message = null; });
    try {
      await _repository.setAssetEnabled(assetId: asset.id!, enabled: enabled);
      if (mounted) setState(() => _message = enabled ? 'تم تفعيل $slot ليظهر في التطبيق.' : 'تم إيقاف $slot دون حذف الإعلان.');
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = 'تعذر تغيير حالة $slot: $error');
    } finally {
      if (mounted) setState(() => _busySlot = null);
    }
  }

  Future<void> _saveMetadata(String slot, ErpAppAssetRecord asset) async {
    if (asset.id == null || _busySlot != null) return;
    setState(() { _busySlot = slot; _error = null; _message = null; });
    try {
      final key = _keyFor(slot, asset.activityCode);
      final type = _targetTypes[key] ?? asset.targetType;
      final code = (_targetCodes[key] ?? asset.targetCode ?? '').trim();
      final duration = _durations[key] ?? asset.durationSeconds;
      if (type != 'none' && code.isEmpty) throw ArgumentError('اكتب كود الفئة أو المورد قبل الحفظ.');
      await _repository.updateAssetRecord(assetId: asset.id!, asset: ErpAppAssetRecord(
        id: asset.id, appId: asset.appId, assetType: asset.assetType,
        storagePath: asset.storagePath, displayName: asset.displayName,
        entityId: asset.entityId, mimeType: asset.mimeType,
        fileSizeBytes: asset.fileSizeBytes, altText: asset.altText,
        targetType: type, targetCode: type == 'none' ? null : code,
        durationSeconds: duration, activityCode: asset.activityCode,
        isEnabled: asset.isEnabled,
      ));
      if (mounted) setState(() => _message = 'تم حفظ إعدادات $slot.');
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = 'تعذر حفظ إعدادات الإعلان: $error');
    } finally {
      if (mounted) setState(() => _busySlot = null);
    }
  }

  Future<void> _deleteSlot(String slot) async {
    final old = _forSlot(slot);
    if (old == null || old.id == null || _busySlot != null) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('حذف $slot'),
        content: const Text('هل تريد إزالة هذا الإعلان من واجهة التطبيق؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No / لا')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Yes / نعم، احذف الإعلان'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    setState(() { _busySlot = slot; _error = null; _message = null; });
    try {
      await _repository.deleteAssetRecord(assetId: old.id!);
      await _storage.deleteImage(companyId: widget.companyId!, appId: widget.appId!, storagePath: old.storagePath);
      _urls.remove(old.storagePath);
      if (mounted) setState(() => _message = 'تم حذف $slot.');
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = 'تعذر حذف الإعلان: $error');
    } finally {
      if (mounted) setState(() => _busySlot = null);
    }
  }

  Widget _notice(String value, Color color) => Container(
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: color.withValues(alpha: .08), borderRadius: BorderRadius.circular(10), border: Border.all(color: color.withValues(alpha: .35))),
    child: Text(value, style: TextStyle(color: color, height: 1.5)),
  );

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Material(
            color: Colors.white,
            child: TabBar(
              isScrollable: true,
              labelColor: _adsPurple,
              unselectedLabelColor: Colors.black54,
              indicatorColor: _adsOrange,
              tabs: const [
                Tab(text: 'إعلانات بوسترات التمرير'),
                Tab(text: 'إعلانات شريط التمرير'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                SingleChildScrollView(child: _buildPosterTab()),
                ErpAppTickerAdsTab(companyId: widget.companyId, appId: widget.appId),
              ],
            ),
          ),
        ],
      ),
    );
  }


  Future<void> _openAdsWhatsApp() async {
    final uri = Uri.parse('https://wa.me/201019617100');
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        setState(() => _error = 'تعذر فتح واتساب. تواصل معنا على 01019617100.');
      }
    } catch (error) {
      if (mounted) setState(() => _error = 'تعذر فتح واتساب: $error');
    }
  }

  Widget _buildAdCard(String slot) {
    final asset = _forSlot(slot);
    final effectiveAsset = asset ?? _effectiveSlot(slot);
    final inherited = asset == null && effectiveAsset != null;
    final key = _keyFor(slot, _scopeCode);
    final busy = _busySlot == slot;
    final targetType = _targetTypes[key] ?? asset?.targetType ?? 'none';

    final Widget preview = AspectRatio(
      aspectRatio: 16 / 9,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: effectiveAsset == null
            ? Container(
                color: const Color(0xFFF5EFFB),
                padding: const EdgeInsets.all(8),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Image.asset('assets/images/silsila_logo.png', height: 34, fit: BoxFit.contain),
                    const SizedBox(height: 5),
                    const Text('ضع إعلانك هنا', style: TextStyle(color: _adsPurple, fontWeight: FontWeight.w900, fontSize: 13)),
                    const SizedBox(height: 2),
                    const Text('سلسلة .. بنربط السوق ببعضه', textAlign: TextAlign.center, style: TextStyle(color: Colors.black54, fontSize: 10)),
                    const SizedBox(height: 4),
                    InkWell(
                      onTap: _openAdsWhatsApp,
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.chat, color: Color(0xFF25D366), size: 14),
                          SizedBox(width: 3),
                          Text('01019617100', style: TextStyle(color: _adsPurple, fontWeight: FontWeight.w800, fontSize: 10)),
                        ],
                      ),
                    ),
                  ],
                ),
              )
            : effectiveAsset.mimeType == 'video/mp4'
                ? Container(
                    color: const Color(0xFFF4EFF9),
                    child: const Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.play_circle_outline, color: _adsPurple, size: 36),
                        Text('فيديو MP4 محفوظ', style: TextStyle(color: _adsPurple, fontSize: 11)),
                      ]),
                    ),
                  )
                : FutureBuilder<String>(
                    future: _signedUrl(effectiveAsset.storagePath),
                    builder: (context, snap) {
                      if (snap.hasError) {
                        return const Center(child: Icon(Icons.broken_image_outlined));
                      }
                      if (!snap.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      return Image.network(
                        snap.data!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            const Center(child: Icon(Icons.broken_image_outlined)),
                      );
                    },
                  ),
      ),
    );

    final editor = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Expanded(child: Text(slot, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: _adsPurple))),
          Text(
            asset != null ? 'محفوظ لهذا النشاط' : inherited ? 'موروث من كل الأنشطة' : 'غير محدد',
            style: TextStyle(
              color: asset != null ? Colors.green : inherited ? _adsOrange : Colors.black54,
              fontWeight: FontWeight.w700,
              fontSize: 11,
            ),
          ),
        ]),
        const SizedBox(height: 7),
        CheckboxListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: asset?.isEnabled ?? effectiveAsset?.isEnabled ?? true,
          title: const Text('يظهر في التطبيق', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
          subtitle: inherited ? const Text('إعداد الإعلان الموروث يُدار من نطاق كل الأنشطة') : asset == null ? const Text('ارفع الإعلان أولًا لتفعيل أو إيقاف ظهوره') : null,
          onChanged: asset == null || asset.id == null || _busySlot != null
              ? null
              : (value) => _setSlotEnabled(asset, value ?? false),
        ),
        DropdownButtonFormField<String>(
          itemHeight: 44,
          value: targetType,
          decoration: const InputDecoration(
            labelText: 'التوجه عند الضغط على الصورة',
            border: OutlineInputBorder(),
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 9, vertical: 8),
          ),
          items: const [
            DropdownMenuItem(value: 'none', child: Text('بدون توجيه')),
            DropdownMenuItem(value: 'category', child: Text('فتح فئة أصناف')),
            DropdownMenuItem(value: 'supplier', child: Text('فتح مورد')),
          ],
          onChanged: _busySlot != null ? null : (value) => setState(() => _targetTypes[key] = value ?? 'none'),
        ),
        const SizedBox(height: 7),
        TextFormField(
      textAlignVertical: TextAlignVertical.center,
          key: ValueKey('target-code-$key'),
          initialValue: _targetCodes[key] ?? asset?.targetCode ?? '',
          decoration: InputDecoration(
            labelText: targetType == 'category' ? 'كود الفئة' : targetType == 'supplier' ? 'كود المورد / معرّف حساب المورد' : 'كود الوجهة (اختياري)',
            hintText: 'اختياري عند اختيار بدون توجيه',
            border: const OutlineInputBorder(),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
          ),
          onChanged: (value) => _targetCodes[key] = value,
        ),
        if (slot == _introSlot) ...[
          const SizedBox(height: 7),
          TextFormField(
      textAlignVertical: TextAlignVertical.center,
            key: ValueKey('duration-$key'),
            initialValue: (_durations[key] ?? asset?.durationSeconds ?? (slot == _introSlot ? 4 : 5)).toString(),
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: slot == _introSlot ? 'مدة فيديو / صورة البداية بالثواني' : 'مدة ظهور الإعلان المنبثق بالثواني',
              border: const OutlineInputBorder(),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
            ),
            onChanged: (value) => _durations[key] = int.tryParse(value) ?? 5,
          ),
        ],
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            FilledButton.icon(
              onPressed: !_ready || _busySlot != null ? null : () => _chooseImage(slot, camera: false),
              icon: const Icon(Icons.folder_open_outlined, size: 17),
              label: Text(slot == _introSlot ? 'صورة من الجهاز' : 'استيراد صورة'),
              style: FilledButton.styleFrom(backgroundColor: _adsPurple, visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8)),
            ),
            OutlinedButton.icon(
              onPressed: !_ready || _busySlot != null ? null : () => _chooseImage(slot, camera: true),
              icon: const Icon(Icons.photo_camera_outlined, size: 17),
              label: const Text('الكاميرا'),
              style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8)),
            ),
            if (slot == _introSlot) ...[
              FilledButton.icon(
                onPressed: !_ready || _busySlot != null ? null : () => _chooseImage(slot, camera: false, video: true),
                icon: const Icon(Icons.video_library_outlined, size: 17),
                label: const Text('فيديو MP4'),
                style: FilledButton.styleFrom(backgroundColor: _adsOrange, foregroundColor: _adsPurple, visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8)),
              ),
              OutlinedButton.icon(
                onPressed: !_ready || _busySlot != null ? null : () => _chooseImage(slot, camera: true, video: true),
                icon: const Icon(Icons.videocam_outlined, size: 17),
                label: const Text('تصوير فيديو'),
                style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8)),
              ),
            ],
            if (asset != null)
              OutlinedButton.icon(
                onPressed: _busySlot != null ? null : () => _saveMetadata(slot, asset),
                icon: const Icon(Icons.save_outlined, size: 17),
                label: const Text('حفظ الإعدادات'),
                style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8)),
              ),
            if (asset != null)
              TextButton.icon(
                onPressed: _busySlot != null ? null : () => _deleteSlot(slot),
                icon: const Icon(Icons.delete_outline, color: Colors.red, size: 17),
                label: const Text('حذف', style: TextStyle(color: Colors.red)),
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8)),
              ),
            if (busy) const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
          ],
        ),
      ],
    );

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 9),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: BorderSide(color: Colors.grey.shade300),
      ),
      child: Padding(
        padding: const EdgeInsets.all(9),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 560) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [preview, const SizedBox(height: 8), editor],
              );
            }
            // RTL row: first child is the image on the right; controls remain on the left.
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 184, child: preview),
                const SizedBox(width: 12),
                Expanded(child: editor),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildPosterTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Container(
            width: 48, height: 48,
            decoration: BoxDecoration(color: _adsPurple.withValues(alpha: .09), borderRadius: BorderRadius.circular(14)),
            child: const Icon(Icons.view_carousel_outlined, color: _adsPurple),
          ),
          const SizedBox(width: 12),
          const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('إدارة إعلانات التطبيق', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: _adsPurple)),
            SizedBox(height: 4),
            Text('بوسترات التمرير من الإعلان 1 إلى 10، مع إمكانية تفعيل أو إيقاف كل إعلان بشكل مستقل. ويظل إعلان البداية منفصلًا ويظهر عند بدء التطبيق، أما خانة «إعلان منبثق» فقط فهي الملغاة.', style: TextStyle(color: Colors.black54, height: 1.4)),
          ])),
          IconButton(tooltip: 'تحديث الإعلانات', onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh)),
        ]),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(itemHeight: 40, 
          value: _selectedActivityCode,
          decoration: const InputDecoration(labelText: 'نطاق عرض الإعلانات حسب النشاط', border: OutlineInputBorder(), isDense: true),
          items: [
            const DropdownMenuItem(value: _allActivities, child: Text('كل الأنشطة (الإعلانات العامة)')),
            ..._activities.map((a) => DropdownMenuItem(value: a['code'], child: Text('${a['name']} — ${a['code']}'))),
          ],
          onChanged: _loading || _busySlot != null ? null : (value) {
            setState(() { _selectedActivityCode = value ?? _allActivities; _message = null; _error = null; });
            _load();
          },
        ),
        const SizedBox(height: 14),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: Colors.grey.shade300)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Text(_isGlobalScope
              ? 'هذه الإعلانات عامة لكل الأنشطة. عند اختيار نشاط محدد يمكنك رفع إعلانات خاصة به؛ وتكون لها الأولوية، ثم تُستكمل الخانات الناقصة من النطاق العام. يمكنك إيقاف أي إعلان دون حذفه.'
              : 'هذه الإعلانات مخصصة للنشاط المحدد. ما ترفعه هنا يتقدم على الإعلان العام، وأي خانات غير محددة تُستكمل تلقائيًا من الإعلانات العامة. إعداد التفعيل مستقل لكل إعلان محفوظ في نطاقه.',
              style: const TextStyle(height: 1.6)),
          ),
        ),
        if (_message != null) _notice(_message!, Colors.green),
        if (_error != null) _notice(_error!, Colors.red),
        const SizedBox(height: 12),
        if (_loading) const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()))
        else ..._adSlots.map(_buildAdCard),
      ],
    );
  }
}
