import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:video_player/video_player.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'erp/screens/erp_login_gate.dart';
import 'services/trader_market_service.dart';
import 'services/order_status_service.dart';
import 'services/wallet_service.dart';
import 'services/profile_service.dart';
import 'services/notification_service.dart';
import 'services/product_service.dart';
import 'services/supplier_service.dart';
import 'services/category_service.dart';
import 'services/supplier_product_service.dart';
import 'services/offer_service.dart';
import 'services/supplier_offer_service.dart';
import 'services/story_service.dart';
import 'services/user_service.dart';
import 'services/support_service.dart';
import 'services/delivery_service.dart';
import 'services/favorite_service.dart';
import 'services/loyalty_service.dart';
import 'services/address_service.dart';
import 'services/review_service.dart';
import 'services/checkout_service.dart';
import 'services/cart_service.dart';
import 'services/activity_service.dart';
import 'services/app_language.dart';
import 'widgets/silsila_white_logo.dart';
import 'core/app_theme.dart' show SilsilaThemePresets, SilsilaThemeController;

const purple = Color(0xFF3E007D);
const orange = Color(0xFFFFA015);
const pink = Color(0xFFFF27C3);
const canvas = Color(0xFFF5EFFB);

const supabaseUrl = 'https://teitsopmhruczplwlwgn.supabase.co';
const supabaseKey =
    'sb_publishable_y6pDeQ9rLq680rS7qqirPQ_LAo5ZcTu';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Start the first frame immediately. Secure-storage reads and network
  // initialization must never block Flutter's initial render on mobile.
  unawaited(SilsilaLanguage.load());
  unawaited(SilsilaThemeController.load());
  final startupFuture = _initializeSupabase();
  runApp(SilsilaApp(startupFuture: startupFuture));
}

Future<void> _initializeSupabase() async {
  try {
    await Supabase.initialize(
      url: supabaseUrl,
      publishableKey: supabaseKey,
    );
    // Activity metadata is non-critical for the first frame; load it in the
    // background after the client is ready.
    unawaited(_loadActivityTypes());
  } catch (_) {
    // The login gate reports connection errors when the user reaches it.
  }
}

Future<void> _loadActivityTypes() async {
  try {
    final sharedActivities = await ActivityService().getActivityNames();
    // The database is the single source of truth, including an intentionally
    // empty list when all activities are hidden or inactive.
    activityTypes = List<String>.unmodifiable(sharedActivities);
  } catch (_) {
    activityTypes = const <String>[];
  }
}

SupabaseClient? get database {
  try {
    return Supabase.instance.client;
  } catch (_) {
    return null;
  }
}

List<String> activityTypes = const <String>[];
bool _startupIntroAdvertisementAttempted = false;

const egyptGovernorates = [
  'القاهرة',
  'الجيزة',
  'القليوبية',
  'الإسكندرية',
  'الشرقية',
  'الدقهلية',
  'البحيرة',
  'الغربية',
  'المنوفية',
  'كفر الشيخ',
  'دمياط',
  'بورسعيد',
  'الإسماعيلية',
  'السويس',
  'شمال سيناء',
  'جنوب سيناء',
  'بني سويف',
  'الفيوم',
  'المنيا',
  'أسيوط',
  'سوهاج',
  'قنا',
  'الأقصر',
  'أسوان',
  'البحر الأحمر',
  'الوادي الجديد',
  'مطروح',
];

const customerTypes = [
  'مستهلك نهائي',
  'محل تجزئة',
  'بقالة',
  'سوبر ماركت',
  'تاجر نصف جملة',
  'تاجر جملة',
  'تاجر جملة جملة',
  'موزع',
  'سلسلة فروع',
  'شركة أو مؤسسة',
  'مطعم أو كافيه',
  'فندق أو منشأة سياحية',
  'مصنع أو منشأة إنتاج',
  'جهة حكومية',
  'عميل آخر',
];

const supplierTypes = [
  'مصنع أو منتج',
  'وكيل معتمد',
  'مستورد',
  'موزع رئيسي',
  'تاجر جملة جملة',
  'تاجر جملة',
  'تاجر نصف جملة',
  'مورد محلي',
  'شركة توزيع',
  'مندوب شركة',
  'مورد خدمات',
  'مورد آخر',
];

const delegateTypes = [
  'مندوب مبيعات خارجي',
  'مندوب مبيعات داخلي',
  'مندوب من المنزل',
  'قائد فريق',
  'مشرف مبيعات',
  'مندوب جوكر',
  'مندوب تسليم',
  'مندوب تنسيق رفوف',
  'محصل',
  'كاشير',
  'مندوب مشتريات',
  'خدمة عملاء ومتابعة',
  'مندوب آخر',
];

const categories = [
  'سمنات',
  'زيوت',
  'مكرونات',
  'بقوليات',
  'مشروبات ساخنة',
  'مشروبات غازية',
  'جبن',
  'ألبان',
  'عصائر',
  'مقرمشات',
  'منظفات',
  'خردوات',
  'مكملات طعام',
  'مكملات حلويات',
  'معلبات',
  'ورقيات',
  'مخبوزات',
  'حلويات',
  'شيكولاتة',
  'أصناف أخرى',
];

Uint8List? _decodeDatabaseBytea(dynamic value) {
  if (value is Uint8List) return value;
  if (value is List<int>) return Uint8List.fromList(value);
  final raw = (value ?? '').toString();
  final prefixLength = raw.startsWith(r'\\x') ? 3 : raw.startsWith(r'\x') ? 2 : 0;
  if (prefixLength == 0 || raw.length <= prefixLength || (raw.length - prefixLength).isOdd) return null;
  try {
    return Uint8List.fromList(List<int>.generate((raw.length - prefixLength) ~/ 2,
      (i) => int.parse(raw.substring(prefixLength + i * 2, prefixLength + 2 + i * 2), radix: 16)));
  } catch (_) { return null; }
}

class Product {
  const Product(
    this.name,
    this.category,
    this.price,
    this.unit,
    this.icon, {
    this.id,
    this.supplierId,
    this.minQuantity = 1,
    this.imageUrl,
    this.imageBytes,
    this.subcategory,
    this.brand,
    this.packageCount = 1,
    this.smallUnit,
    this.offerPrice,
  });

  final String name;
  final String category;
  final double price;
  final String unit;
  final IconData icon;
  final String? id;
  final String? supplierId;
  final int minQuantity;
  final String? imageUrl;
  final Uint8List? imageBytes;
  final String? subcategory;
  final String? brand;
  final int packageCount;
  final String? smallUnit;
  final double? offerPrice;

  String get cartKey => id == null ? 'demo:$name' : 'product:$id';

  Product copyWith({Uint8List? imageBytes}) => Product(
    name,
    category,
    price,
    unit,
    icon,
    id: id,
    supplierId: supplierId,
    minQuantity: minQuantity,
    imageUrl: imageUrl,
    imageBytes: imageBytes ?? this.imageBytes,
    subcategory: subcategory,
    brand: brand,
    packageCount: packageCount,
    smallUnit: smallUnit,
    offerPrice: offerPrice,
  );
}

const products = [
  Product('زيت خليط 1 لتر', 'زيوت', 780, 'كرتونة', Icons.water_drop),
  Product('زيت عباد الشمس', 'زيوت', 960, 'كرتونة', Icons.water_drop),
  Product('سمن نباتي 1.5 كجم', 'سمنات', 720, 'كرتونة', Icons.breakfast_dining),
  Product('مكرونة 400 جم', 'مكرونات', 420, 'كرتونة', Icons.ramen_dining),
  Product('أرز معبأ', 'بقوليات', 950, 'شيكارة', Icons.grain),
  Product('سكر معبأ', 'بقوليات', 1100, 'شيكارة', Icons.icecream),
  Product('شاي أسود', 'مشروبات ساخنة', 840, 'كرتونة', Icons.coffee),
  Product('صلصة طماطم', 'معلبات', 360, 'كرتونة', Icons.lunch_dining),
  Product('فول معبأ', 'بقوليات', 480, 'كرتونة', Icons.rice_bowl),
  Product('عصير مانجو', 'عصائر', 540, 'كرتونة', Icons.local_drink),
  Product('مشروب غازي', 'مشروبات غازية', 300, 'كرتونة', Icons.local_drink),
  Product('بسكويت سادة', 'حلويات', 390, 'كرتونة', Icons.cookie),
  Product('رقائق بطاطس', 'مقرمشات', 450, 'كرتونة', Icons.fastfood),
  Product('لبن طويل الأجل', 'ألبان', 660, 'كرتونة', Icons.local_cafe),
  Product('جبنة مطبوخة', 'جبن', 600, 'كرتونة', Icons.dinner_dining),
  Product('منظف أرضيات', 'منظفات', 480, 'كرتونة', Icons.cleaning_services),
  Product('سائل أطباق', 'منظفات', 420, 'كرتونة', Icons.soap),
  Product('مناديل ورقية', 'ورقيات', 350, 'كرتونة', Icons.inventory_2),
  Product('خل أبيض', 'أصناف أخرى', 240, 'كرتونة', Icons.science),
  Product('عدس أصفر', 'بقوليات', 1250, 'شيكارة', Icons.grain),
];

const suppliers = [
  'سلسلة للمواد الغذائية',
  'مؤسسة الأمان للمواد الغذائية',
  'شركة الخير للتوزيع',
  'تجار المستقبل',
  'النور لتجارة الجملة',
  'الصفوة للتوريدات',
  'البركة للزيوت والسمن',
  'أولاد البلد للمكرونة والبقوليات',
  'رواد المشروبات والعصائر',
  'المخزن الاقتصادي للسوبر ماركت',
];

class SilsilaApp extends StatelessWidget {
  const SilsilaApp({super.key, required this.startupFuture});

  final Future<void> startupFuture;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([SilsilaThemeController.preset, SilsilaThemeController.mode]),
      builder: (context, _) => ValueListenableBuilder<Locale>(
      valueListenable: SilsilaLanguage.locale,
      builder: (context, currentLocale, _) => MaterialApp(
      locale: currentLocale,
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      // Enable native mouse/keyboard text selection throughout the customer
      // app and ERP, including tables, read-only labels, dialogs and warnings.
      // Keep the navigator overlay and keyboard traversal stable without
      // enabling app-wide text selection, which exposes browser selection
      // actions (Select all / external search assistants) over the interface.
      builder: (context, child) => SizedBox.expand(
        child: Overlay(
          initialEntries: [
            OverlayEntry(
              builder: (overlayContext) => FocusTraversalGroup(
                policy: WidgetOrderTraversalPolicy(),
                child: Directionality(
                  textDirection: currentLocale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
                  child: Stack(children: [
                    Positioned.fill(child: child ?? const SizedBox.shrink()),
                  ]),
                ),
              ),
            ),
          ],
        ),
      ),
      title: 'سلسلة Silsila',
      debugShowCheckedModeBanner: false,
      theme: SilsilaThemeController.resolve(ThemeData(
        useMaterial3: true,
        buttonTheme: const ButtonThemeData(height: 42, alignedDropdown: true, padding: EdgeInsets.symmetric(horizontal: 8)),
        fontFamily: 'Tajawal',
        scaffoldBackgroundColor: canvas,
        // Keep preview/read-only values legible throughout the ERP and customer app.
        disabledColor: const Color(0xFF51465D),
        textTheme: const TextTheme(
          bodyLarge: TextStyle(color: Color(0xFF241735), fontSize: 13, fontWeight: FontWeight.w500),
          bodyMedium: TextStyle(color: Color(0xFF241735), fontSize: 12, fontWeight: FontWeight.w500),
          bodySmall: TextStyle(color: Color(0xFF51465D), fontSize: 11, fontWeight: FontWeight.w500),
          titleMedium: TextStyle(color: Color(0xFF241735), fontSize: 13, fontWeight: FontWeight.w600),
          labelLarge: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        colorScheme: ColorScheme.fromSeed(
          seedColor: purple,
          primary: purple,
          secondary: orange,
          tertiary: pink,
          primaryContainer: const Color(0xFF6B2BB2),
          secondaryContainer: const Color(0xFFFFE2B4),
          surfaceTint: Colors.transparent,
        ),
        // Glossy Neon Luxury foundation: preserve Silsila's exact brand colors
        // while adding restrained luminous depth to shared app, ERP and web surfaces.
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 6,
          shadowColor: pink.withValues(alpha: 0.26),
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFE5D5F1), width: 1),
          ),
          margin: const EdgeInsets.all(4),
        ),
        popupMenuTheme: PopupMenuThemeData(
          color: Colors.white,
          elevation: 8,
          shadowColor: pink.withValues(alpha: 0.20),
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: Color(0xFFEADCF5)),
          ),
        ),
        dropdownMenuTheme: DropdownMenuThemeData(
          menuStyle: MenuStyle(
            backgroundColor: const WidgetStatePropertyAll(Colors.white),
            elevation: const WidgetStatePropertyAll(8),
            shadowColor: WidgetStatePropertyAll(pink.withValues(alpha: 0.18)),
            surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
            shape: WidgetStatePropertyAll(RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
              side: const BorderSide(color: Color(0xFFEADCF5)),
            )),
          ),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 8,
          shadowColor: pink.withValues(alpha: 0.18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFEADCF5), width: 0.8),
          ),
          titleTextStyle: const TextStyle(
            fontFamily: 'Kufam',
            color: Color(0xFF241735),
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
          contentTextStyle: const TextStyle(
            fontFamily: 'Tajawal',
            color: Color(0xFF241735),
            fontSize: 13,
          ),
        ),
        bottomSheetTheme: BottomSheetThemeData(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          modalBackgroundColor: Colors.white,
          elevation: 8,
          shadowColor: pink.withValues(alpha: 0.16),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
          ),
        ),
        chipTheme: ChipThemeData(
          backgroundColor: Colors.white,
          selectedColor: pink.withValues(alpha: 0.12),
          secondarySelectedColor: orange.withValues(alpha: 0.18),
          disabledColor: const Color(0xFFF0EDF3),
          elevation: 1,
          shadowColor: pink.withValues(alpha: 0.12),
          side: const BorderSide(color: Color(0xFFEADCF5)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          labelStyle: const TextStyle(
            fontFamily: 'Tajawal',
            color: Color(0xFF241735),
            fontSize: 12,
          ),
          secondaryLabelStyle: const TextStyle(
            fontFamily: 'Tajawal',
            color: purple,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        // Circular, modern checkbox styling shared by the customer app and ERP.
        checkboxTheme: CheckboxThemeData(
          shape: const CircleBorder(),
          side: const BorderSide(color: purple, width: 1.6),
          checkColor: WidgetStateProperty.all(Colors.white),
          fillColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (states.contains(WidgetState.selected)) return purple;
            if (states.contains(WidgetState.disabled)) return const Color(0xFFE8E1EF);
            return Colors.white;
          }),
          splashRadius: 20,
          visualDensity: VisualDensity.standard,
        ),
        hoverColor: orange.withValues(alpha: 0.10),
        splashColor: pink.withValues(alpha: 0.12),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: purple,
            foregroundColor: Colors.white,
            elevation: 3,
            shadowColor: pink.withValues(alpha: 0.30),
            animationDuration: const Duration(milliseconds: 180),
            overlayColor: orange.withValues(alpha: 0.18),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
            ),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: purple,
            foregroundColor: Colors.white,
            elevation: 2,
            shadowColor: pink.withValues(alpha: 0.24),
            animationDuration: const Duration(milliseconds: 180),
            overlayColor: orange.withValues(alpha: 0.18),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: purple,
            overlayColor: pink.withValues(alpha: 0.10),
            side: const BorderSide(color: Color(0xFFE5DDED)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: purple,
            overlayColor: pink.withValues(alpha: 0.10),
          ),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: purple,
          foregroundColor: Colors.white,
          centerTitle: true,
          elevation: 5,
          shadowColor: pink,
          surfaceTintColor: Colors.transparent,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          isDense: true,
          constraints: const BoxConstraints(minHeight: 32, maxHeight: 32),
          contentPadding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          disabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFFD8CDE3)),
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: const BorderSide(color: Color(0xFFE5DDED)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: const BorderSide(color: Color(0xFFE5DDED)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: pink, width: 1.8),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFB3261E)),
          ),
          focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFB3261E), width: 1.8),
          ),
        ),
        // Mandatory global ERP layout standard: 36px rows, 32px fields, and 2px spacing.
        dataTableTheme: const DataTableThemeData(
          headingRowHeight: 36,
          dataRowMinHeight: 36,
          dataRowMaxHeight: 36,
          horizontalMargin: 2,
          columnSpacing: 2,
          dividerThickness: 0.7,
          headingRowColor: WidgetStatePropertyAll(Color(0xFFF3E9FB)),
          headingTextStyle: TextStyle(
            color: Color(0xFF3E007D),
            fontFamily: 'Tajawal',
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
          dataTextStyle: TextStyle(
            color: Color(0xFF241735),
            fontFamily: 'Tajawal',
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
        // Shared Silsila visual language: crisp surfaces, warm interactive states,
        // and accessible contrast across customer and ERP screens.
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: Colors.white,
          indicatorColor: pink.withValues(alpha: 0.18),
          elevation: 5,
          shadowColor: pink.withValues(alpha: 0.18),
          height: 64,
          labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w500,
            color: states.contains(WidgetState.selected) ? purple : const Color(0xFF51465D),
          )),
          iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? purple : const Color(0xFF51465D),
          )),
        ),
        navigationRailTheme: NavigationRailThemeData(
          backgroundColor: Colors.white,
          indicatorColor: pink.withValues(alpha: 0.12),
          selectedIconTheme: const IconThemeData(color: purple),
          unselectedIconTheme: const IconThemeData(color: Color(0xFF51465D)),
          selectedLabelTextStyle: const TextStyle(color: purple, fontWeight: FontWeight.w800),
          unselectedLabelTextStyle: const TextStyle(color: Color(0xFF51465D)),
        ),
        drawerTheme: const DrawerThemeData(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 10,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.horizontal(left: Radius.circular(20))),
        ),
        listTileTheme: ListTileThemeData(
          iconColor: purple,
          selectedColor: purple,
          selectedTileColor: orange.withValues(alpha: 0.16),
          minVerticalPadding: 9.5,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        floatingActionButtonTheme: FloatingActionButtonThemeData(
          backgroundColor: orange,
          foregroundColor: purple,
          elevation: 3,
          hoverElevation: 5,
          focusElevation: 4,
          highlightElevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
        ),
        progressIndicatorTheme: ProgressIndicatorThemeData(
          color: orange,
          circularTrackColor: purple.withValues(alpha: 0.10),
          linearTrackColor: purple.withValues(alpha: 0.10),
        ),
        dividerTheme: const DividerThemeData(
          color: Color(0xFFE8DDF2),
          thickness: 1,
          space: 2,
        ),
        iconTheme: const IconThemeData(color: purple),
        textSelectionTheme: TextSelectionThemeData(
          cursorColor: orange,
          selectionColor: orange.withValues(alpha: 0.24),
          selectionHandleColor: purple,
        ),
        snackBarTheme: SnackBarThemeData(
          backgroundColor: purple,
          contentTextStyle: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
          actionTextColor: orange,
          behavior: SnackBarBehavior.floating,
          elevation: 4,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
        ),
      )),
      darkTheme: SilsilaThemePresets.dark(ThemeData(useMaterial3: true, fontFamily: 'Tajawal')),
      themeMode: SilsilaThemeController.mode.value,
      home: kIsWeb
          ? FutureBuilder<void>(
              future: startupFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const _StartupLoadingScreen();
                }
                return const ErpLoginGate();
              },
            )
          : Directionality(
              textDirection: SilsilaLanguage.isEnglish ? TextDirection.ltr : TextDirection.rtl,
              child: const WelcomeScreen(),
            ),
      ),
      ),
    );
  }
}

class _StartupLoadingScreen extends StatelessWidget {
  const _StartupLoadingScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: purple,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image(image: AssetImage('assets/images/silsila_logo.png'), width: 150),
            SizedBox(height: 24),
            SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: orange,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: purple,
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xFF54209A), Color(0xFF3E007D), Color(0xFF2B0755)],
          ),
        ),
        child: Stack(
          children: [
            // A quiet warehouse/modern-hypermarket watermark, drawn as
            // translucent vector icons so it remains light and never competes
            // with the Silsila identity or welcome text.
            Positioned.fill(
              child: IgnorePointer(
                child: Opacity(
                  opacity: 0.075,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      const Positioned(
                        bottom: 24,
                        child: Icon(Icons.warehouse_rounded, size: 310, color: Colors.white),
                      ),
                      Positioned(
                        bottom: 66,
                        left: 22,
                        child: Icon(Icons.inventory_2_rounded, size: 76, color: orange.withValues(alpha: .9)),
                      ),
                      Positioned(
                        bottom: 72,
                        right: 24,
                        child: Icon(Icons.inventory_2_rounded, size: 88, color: Colors.white),
                      ),
                      const Positioned(
                        bottom: 38,
                        child: Icon(Icons.shopping_cart_rounded, size: 120, color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Image.asset(
                          'assets/images/silsila_logo.png',
                          width: 158,
                          height: 158,
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) => const Icon(
                            Icons.hub_rounded,
                            size: 88,
                            color: orange,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          silsilaText('سلسلة Silsila'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 36,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            shadows: [Shadow(color: Color(0x885A20A0), blurRadius: 18)],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          silsilaText('بنربط السوق ببعضه'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                            color: orange,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          silsilaText('منصة تجارة تجمع الموردين والتجار والأنشطة المختلفة في مكان واحد.'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white70, fontSize: 15, height: 1.8),
                        ),
                        const SizedBox(height: 36),
                        SizedBox(
                          width: double.infinity,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(18),
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFFFFD27A), Color(0xFFFFA015), Color(0xFFFF7B24)],
                              ),
                              border: Border.all(color: Colors.white.withValues(alpha: .78), width: 1.2),
                              boxShadow: [
                                BoxShadow(color: orange.withValues(alpha: .42), blurRadius: 24, spreadRadius: 1),
                                BoxShadow(color: pink.withValues(alpha: .20), blurRadius: 30, offset: const Offset(0, 8)),
                                const BoxShadow(color: Color(0x55300055), blurRadius: 14, offset: Offset(0, 7)),
                              ],
                            ),
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.transparent,
                                foregroundColor: purple,
                                shadowColor: Colors.transparent,
                                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 17),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                              ),
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => const LoginScreen()),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    silsilaText('ابدأ'),
                                    style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
                                  ),
                                  const SizedBox(width: 14),
                                  const Icon(Icons.arrow_back_rounded, size: 25, weight: 800),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<List<Map<String, dynamic>>> _loadLoginUserTypes() async {
  try {
    final result = await Supabase.instance.client
      .from('erp_user_types')
      .select('name_ar,name_en,image_data,type_code,is_active,show_at_login')
      .eq('is_active', true)
      .eq('show_at_login', true)
      .order('type_code');
    return (result as List).map((row) => Map<String, dynamic>.from(row)).toList();
  } catch (_) {
    return const [];
  }
}

class EntryOptionsScreen extends StatelessWidget {
  const EntryOptionsScreen({super.key});

  void _open(BuildContext context, Widget page) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: SilsilaLanguage.isEnglish ? TextDirection.ltr : TextDirection.rtl,
          child: Scaffold(
            appBar: AppBar(title: Text(silsilaText(silsilaText('سلسلة Silsila')))),
            body: page,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: SilsilaLanguage.isEnglish ? TextDirection.ltr : TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text(silsilaText(silsilaText('ابدأ مع سلسلة')))),
        body: ListView(
          padding: const EdgeInsets.all(22),
          children: [
            const SizedBox(height: 12),
            const Icon(Icons.hub_rounded, size: 76, color: purple),
            const SizedBox(height: 12),
            Text(silsilaText(silsilaText('اختار طريقة دخولك')),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 25, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            Text(silsilaText(silsilaText('سلسلة .. بنربط السوق ببعضه')),
              textAlign: TextAlign.center,
              style: TextStyle(color: purple, fontSize: 17),
            ),
            const SizedBox(height: 26),
            _EntryOptionTile(
              icon: Icons.login_rounded,
              title: 'تسجيل الدخول',
              subtitle: 'لديك حساب بالفعل',
              onTap: () => _open(context, const LoginScreen()),
            ),
            const SizedBox(height: 12),
            Text(silsilaText(silsilaText('اختار نوع المستخدم للدخول')), textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: purple)),
            const SizedBox(height: 8),
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _loadLoginUserTypes(),
              builder: (context, snapshot) {
                final rows = snapshot.data ?? const <Map<String, dynamic>>[];
                final unique = <String, Map<String, dynamic>>{};
                for (final row in rows) {
                  final name = (row['name_ar'] ?? '').toString().trim();
                  if (name.isNotEmpty && row['is_active'] != false && row['show_at_login'] != false) {
                    unique.putIfAbsent(name, () => row);
                  }
                }
                final types = unique.values.toList()
                  ..sort((a, b) => ((a['type_code'] as num?) ?? 0).compareTo((b['type_code'] as num?) ?? 0));
                if (snapshot.connectionState == ConnectionState.waiting && types.isEmpty) {
                  return const Padding(padding: EdgeInsets.all(10), child: Center(child: CircularProgressIndicator()));
                }
                if (types.isEmpty) {
                  return Padding(padding: const EdgeInsets.all(12), child: Text(silsilaText('لا توجد أنواع مستخدمين مفعّلة للظهور في التطبيق. فعّل «يظهر في التطبيق» من شاشة أنواع المستخدمين.'), textAlign: TextAlign.center));
                }
                return Wrap(alignment: WrapAlignment.center, spacing: 9, runSpacing: 9,
                  children: types.map((row) {
                    final name = (row['name_ar'] ?? '').toString();
                    final imageData = (row['image_data'] ?? '').toString();
                    Uint8List? imageBytes;
                    if (imageData.isNotEmpty) {
                      // ERP image columns are PostgreSQL bytea hex strings
                      // (\\x...), while older app rows may store base64.
                      imageBytes = _decodeDatabaseBytea(imageData);
                      if (imageBytes == null) {
                        try {
                          imageBytes = base64Decode(imageData);
                        } catch (_) {
                          imageBytes = null;
                        }
                      }
                    }
                    return SizedBox(width: 142, child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _open(context, LoginScreen(initialAccountType: name)),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: purple.withValues(alpha: .18))),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          if (imageBytes != null)
                            ClipRRect(borderRadius: BorderRadius.circular(30), child: Image.memory(imageBytes, width: 48, height: 48, fit: BoxFit.cover))
                          else
                            CircleAvatar(radius: 24, backgroundColor: const Color(0xFFF0E8F8),
                              child: Icon(name == 'مورد' ? Icons.storefront_outlined : name == 'عميل' ? Icons.shopping_bag_outlined : name == 'مندوب' ? Icons.delivery_dining : Icons.local_shipping_outlined, color: purple)),
                          const SizedBox(height: 6),
                          Text(name, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900, color: purple)),
                          Text((row['name_en'] ?? '').toString(), textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 10, color: Colors.black54)),
                        ]),
                      ),
                    ));
                  }).toList());
              },
            ),
            const SizedBox(height: 12),
            _EntryOptionTile(
              icon: Icons.person_add_alt_1_rounded,
              title: 'إنشاء مستخدم جديد',
              subtitle: 'التسجيل كعميل',
              color: orange,
              onTap: () => _open(
                context,
                const RegisterScreen(initialAccountType: 'عميل'),
              ),
            ),
            const SizedBox(height: 12),
            _EntryOptionTile(
              icon: Icons.add_business_rounded,
              title: 'تسجيل نشاط جديد',
              subtitle: 'مورد أو مندوب أو شركة شحن أو إدارة نشاط',
              color: pink,
              onTap: () => _open(
                context,
                const RegisterScreen(initialAccountType: 'إدارة نشاط'),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => const MainShell()),
                (route) => false,
              ),
              icon: const Icon(Icons.storefront_outlined),
              label: Text(silsilaText(silsilaText('استكشاف التطبيق كزائر'))),
            ),
            const SizedBox(height: 12),
            Text(silsilaText(silsilaText('يمكنك استكشاف واجهة التطبيق كزائر. يلزم تسجيل الدخول لإتمام العمليات المرتبطة بحسابك.')),
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.black54, height: 1.6),
            ),
          ],
        ),
      ),
    );
  }
}

class _EntryOptionTile extends StatelessWidget {
  const _EntryOptionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.color = purple,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: .12),
          child: Icon(icon, color: color),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_left),
        onTap: onTap,
      ),
    );
  }
}

class _AdvertisementSlide {
  const _AdvertisementSlide({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.imageUrl,
    this.targetType = 'none',
    this.targetCode,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final String? imageUrl;
  final String targetType;
  final String? targetCode;
}

class _HomeAdvertisementsCarousel extends StatefulWidget {
  const _HomeAdvertisementsCarousel({required this.onDestinationTap, this.activityCode});
  final void Function(String targetType, String? targetCode) onDestinationTap;
  final String? activityCode;

  @override
  State<_HomeAdvertisementsCarousel> createState() => _HomeAdvertisementsCarouselState();
}

class _HomeAdvertisementsCarouselState extends State<_HomeAdvertisementsCarousel> {
  static const _fallbackAds = <_AdvertisementSlide>[
    _AdvertisementSlide(icon: Icons.hub_rounded, title: 'سلسلة Silsila', subtitle: 'بنربط السوق ببعضه'),
    _AdvertisementSlide(icon: Icons.local_shipping_rounded, title: 'توريد أسرع لتجارتك', subtitle: 'الموردون والتجار في مكان واحد'),
    _AdvertisementSlide(icon: Icons.storefront_rounded, title: 'اكتشف الموردين', subtitle: 'وسّع شبكة تعاملاتك التجارية'),
    _AdvertisementSlide(icon: Icons.local_offer_rounded, title: 'عروض التجار', subtitle: 'تابع أحدث الفرص والعروض'),
    _AdvertisementSlide(icon: Icons.shopping_basket_rounded, title: 'كل احتياجات تجارتك', subtitle: 'ابدأ رحلة الشراء مع سلسلة'),
    _AdvertisementSlide(icon: Icons.hub_rounded, title: 'سلسلة تجمع السوق', subtitle: 'كل نشاطك التجاري في مكان واحد'),
  ];

  final PageController _controller = PageController();
  Timer? _timer;
  int _index = 0;
  List<_AdvertisementSlide> _ads = _fallbackAds;
  bool _loadingAds = false;

  @override
  void didUpdateWidget(covariant _HomeAdvertisementsCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activityCode != widget.activityCode) {
      _loadingAds = false;
      _loadManagedAdvertisements();
    }
  }

  @override
  void initState() {
    super.initState();
    _loadManagedAdvertisements();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!mounted || !_controller.hasClients) return;
      final next = (_index + 1) % _ads.length;
      _controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOut,
      );
    });
  }

  Future<void> _loadManagedAdvertisements() async {
    final client = database;
    if (client == null || _loadingAds) return;
    _loadingAds = true;
    try {
      // The public feed contains only enabled slots; disabled or empty slots
      // are intentionally omitted from the carousel.
      final rows = await client.rpc('get_silsila_public_ads', params: {'p_activity_code': widget.activityCode});
      final loaded = <_AdvertisementSlide>[];
      for (final row in (rows as List).whereType<Map<String, dynamic>>()) {
        final slot = row['display_name']?.toString() ?? '';
        final path = row['storage_path']?.toString() ?? '';
        final match = RegExp(r'^إعلان (\d+)
    } catch (_) {
      // The home page remains usable until the Supabase migration is applied.
    } finally {
      _loadingAds = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 142,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          fit: StackFit.expand,
          children: [
            PageView.builder(
              controller: _controller,
              itemCount: _ads.length,
              onPageChanged: (value) => setState(() => _index = value),
              itemBuilder: (context, index) {
                final ad = _ads[index];
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => widget.onDestinationTap(ad.targetType, ad.targetCode),
                  child: ad.imageUrl != null
                      ? Image.network(
                          ad.imageUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => _fallbackSlide(ad),
                        )
                      : _fallbackSlide(ad),
                );
              },
            ),
            Positioned(
              bottom: 9,
              left: 0,
              right: 0,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_ads.length, (i) => AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _index ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: i == _index ? orange : Colors.white54,
                    borderRadius: BorderRadius.circular(8),
                  ),
                )),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _fallbackSlide(_AdvertisementSlide ad) {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [purple, Color(0xFF7026A8), Color(0xFF32105A)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(silsilaText(ad.title), style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900)),
                const SizedBox(height: 7),
                Text(silsilaText(ad.subtitle), style: const TextStyle(color: orange, fontSize: 14, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 66,
            height: 66,
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(20)),
            child: Icon(ad.icon, size: 40, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

class _HomeTickerAdsStrip extends StatefulWidget {
  const _HomeTickerAdsStrip({this.activityCode, this.onBrandTap});
  final String? activityCode;
  final ValueChanged<String>? onBrandTap;

  @override
  State<_HomeTickerAdsStrip> createState() => _HomeTickerAdsStripState();
}

class _HomeTickerAdsStripState extends State<_HomeTickerAdsStrip> {
  static const double _itemWidth = 66;
  static const double _itemGap = 4;
  static const double _circleSize = 58;
  final ScrollController _scrollController = ScrollController();
  Timer? _autoScrollTimer;
  Timer? _manualResumeTimer;
  bool _manualScrollPaused = false;
  List<Map<String, dynamic>> _ads = const [];
  int _requestVersion = 0;

  @override
  void initState() {
    super.initState();
    _load();
    _autoScrollTimer = Timer.periodic(const Duration(milliseconds: 24), (_) {
      if (!mounted || _manualScrollPaused || !_scrollController.hasClients || _ads.length < 2) return;
      final cycleExtent = _ads.length * _itemWidth;
      final position = _scrollController.position;
      if (position.pixels >= cycleExtent) {
        _scrollController.jumpTo(position.pixels - cycleExtent);
      } else {
        _scrollController.jumpTo(
          (position.pixels + .55).clamp(0.0, position.maxScrollExtent).toDouble(),
        );
      }
    });
  }

  @override
  void didUpdateWidget(covariant _HomeTickerAdsStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activityCode != widget.activityCode) _load();
  }

  Future<void> _load() async {
    final requestVersion = ++_requestVersion;
    _manualResumeTimer?.cancel();
    _manualScrollPaused = false;
    if (mounted) setState(() => _ads = const []);
    final activityCode = widget.activityCode?.trim();
    // Never briefly show the global catalogue while the selected activity
    // code is still resolving during app startup or an activity switch.
    if (activityCode == null || activityCode.isEmpty) return;
    final client = database;
    if (client == null) return;
    try {
      final rows = await client.rpc('get_silsila_public_ticker_ads', params: {
        'p_activity_code': widget.activityCode,
      });
      final loaded = (rows as List)
          .whereType<Map<String, dynamic>>()
          .where((row) => row['brand_id'] != null)
          .toList()
        ..sort((a, b) => ((a['slot_no'] as num?)?.toInt() ?? 0)
            .compareTo((b['slot_no'] as num?)?.toInt() ?? 0));
      if (!mounted || requestVersion != _requestVersion) return;
      setState(() => _ads = loaded);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scrollController.hasClients) {
          _scrollController.jumpTo(0);
        }
      });
    } catch (_) {
      // Optional ticker ads must never block the customer home screen.
    }
  }

  @override
  void dispose() {
    _autoScrollTimer?.cancel();
    _manualResumeTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_ads.isEmpty) return const SizedBox.shrink();
    final copies = _ads.length > 1
        ? (MediaQuery.of(context).size.width / (_ads.length * _itemWidth)).ceil() + 2
        : 1;
    final repeatedCount = _ads.length * copies;
    return SizedBox(
      height: 82,
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification is ScrollStartNotification &&
              notification.dragDetails != null) {
            _manualScrollPaused = true;
            _manualResumeTimer?.cancel();
          } else if (notification is ScrollEndNotification &&
              _manualScrollPaused) {
            _manualResumeTimer?.cancel();
            _manualResumeTimer = Timer(const Duration(milliseconds: 1200), () {
              _manualScrollPaused = false;
            });
          }
          return false;
        },
        child: ListView.builder(
        controller: _scrollController,
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 2),
        itemCount: repeatedCount,
        itemBuilder: (context, index) {
          final ad = _ads[index % _ads.length];
          final logo = _decodeDatabaseBytea(ad['logo_data']);
          final brandName = (ad['brand_name'] ?? '').toString().trim();
          return GestureDetector(
            onTap: brandName.isEmpty ? null : () => widget.onBrandTap?.call(brandName),
            child: SizedBox(
            width: _itemWidth,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: _itemGap),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: _circleSize,
                    height: _circleSize,
                    padding: const EdgeInsets.all(3),
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: SweepGradient(
                        colors: [orange, pink, purple, orange],
                      ),
                    ),
                    child: Container(
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                      ),
                      padding: const EdgeInsets.all(4),
                      clipBehavior: Clip.antiAlias,
                      alignment: Alignment.center,
                      child: ClipOval(
                        child: SizedBox(
                          width: 46,
                          height: 46,
                          child: logo == null
                              ? const Center(child: Icon(
                                  Icons.storefront_outlined,
                                  color: purple,
                                  size: 27,
                                ))
                              : Image.memory(
                                  logo,
                                  width: 46,
                                  height: 46,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => const Center(child: Icon(
                                    Icons.storefront_outlined,
                                    color: purple,
                                    size: 27,
                                  )),
                                ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  SizedBox(
                    width: _itemWidth,
                    child: Text(
                      brandName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 9,
                        height: 1.1,
                        fontWeight: FontWeight.w700,
                        color: purple,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ),
          );
        },
        ),
      ),
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({
    super.key,
    this.testRole,
    this.testAccountName,
    this.initialActivity,
  });

  final String? testRole;
  final String? testAccountName;
  final String? initialActivity;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int tab = 3;
  String selectedEntity = 'فئات';
  String browseSubcategory = 'الكل';
  bool listViewMode = true;
  bool showProductImages = true;
  bool enlargeCategoryImages = false;
  final Set<String> expandedCatalogCategories = <String>{};
  final Set<String> expandedCatalogSubcategories = <String>{};
  final Set<String> expandedCatalogBrands = <String>{};
  String activity = activityTypes.isNotEmpty ? activityTypes.first : 'مواد غذائية';
  String? currentActivityCode;
  OverlayEntry? _introAdEntry;
  Timer? _introAdTimer;
  VideoPlayerController? _introVideoController;
  String selectedCategory = 'الكل';
  String? adSupplierTargetId;
  String search = '';
  bool searchExpanded = false;
  String accountName = 'تاجر سلسلة';
  final favorites = <String>{};
  final favoriteService = FavoriteService();
  final cart = <String, int>{};
  final cartProducts = <String, Product>{};
  final searchController = TextEditingController();
  final GlobalKey<_MarketPostsSectionState> marketPostsKey =
      GlobalKey<_MarketPostsSectionState>();
  final productService = ProductService();
  final supplierService = SupplierService();
  final categoryService = CategoryService();
  List<String> liveCategoryNames = [];
  final Map<String, Uint8List> liveCategoryImages = <String, Uint8List>{};
  final Map<String, String> liveCategoryImageMimes = <String, String>{};
  List<Product> liveProducts = [];
  List<Map<String, dynamic>> liveSuppliers = [];
  bool loadingLiveSuppliers = false;
  bool _suppliersLoaded = false;
  List<Map<String, dynamic>> liveCustomers = [];
  bool loadingLiveCustomers = false;
  bool _customersLoaded = false;
  List<Map<String, dynamic>> liveShippingCompanies = [];
  bool loadingLiveShippingCompanies = false;
  bool _shippingCompaniesLoaded = false;
  bool _categoriesLoaded = false;
  bool _productsLoaded = false;
  bool isAdmin = false;
  bool isApprovedSupplier = false;
  int unreadNotifications = 0;
  bool loadingLiveProducts = false;
  String? productLoadMessage;

  // Real catalog data takes precedence whenever Supabase is configured.
  // Demo catalog entries are shown only in offline/demo mode, never as live inventory.
  List<Product> get allProducts =>
      liveProducts.isNotEmpty ? liveProducts : (database == null ? products : const <Product>[]);

  List<String> get visibleCategoryNames => liveCategoryNames.isNotEmpty
      ? ['الكل', ...liveCategoryNames]
      : (database == null ? categories : const <String>['الكل']);

  @override
  void dispose() {
    _closeStartupAdvertisement();
    searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialActivity != null && activityTypes.contains(widget.initialActivity)) {
      activity = widget.initialActivity!;
    }
    _loadActivityCodeAndIntroAd();
    // The home view opens on categories. Load only the catalog needed for
    // that view; supplier/customer/shipping directories are fetched on demand.
    _ensureBrowseEntityLoaded(selectedEntity);
    loadCurrentRole();
    loadFavoriteKeys();
    loadUnreadNotifications();
  }

  Future<void> _loadActivityCodeAndIntroAd() async {
    final selected = await ActivityService().findActivity(activity);
    if (!mounted) return;
    final code = selected?['code']?.toString();
    setState(() => currentActivityCode = code);
    // Popup advertising has been permanently disabled; the app opens directly.
  }

  Future<void> _handleAdDestination(String type, String? code) async {
    if (type == 'category') {
      try {
        final rows = await categoryService.getCategories(limit: 500);
        final matches = rows.where((row) =>
            (row['category_code'] ?? row['code'] ?? '').toString().trim() ==
            (code ?? '').trim()).toList();
        final match = matches.isEmpty ? null : matches.first;
        final name = match?['category_name']?.toString() ?? match?['name']?.toString();
        if (!mounted) return;
        setState(() {
          selectedEntity = 'فئات';
          selectedCategory = name ?? 'الكل';
          browseSubcategory = name ?? 'الكل';
          adSupplierTargetId = null;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() {
          selectedEntity = 'فئات';
          selectedCategory = 'الكل';
          browseSubcategory = 'الكل';
        });
      }
    } else if (type == 'supplier') {
      if (!mounted) return;
      setState(() {
        selectedEntity = 'موردين';
        browseSubcategory = 'الكل';
        adSupplierTargetId = (code ?? '').trim().isEmpty ? null : code!.trim();
        search = '';
      });
    }
  }

  Future<void> _showStartupAdvertisement(String? activityCode) async {
    if (_startupIntroAdvertisementAttempted) return;
    _startupIntroAdvertisementAttempted = true;
    final client = database;
    if (client == null) return;
    try {
      final rows = await client.rpc('get_silsila_public_intro_ad', params: {
        'p_activity_code': activityCode,
      });
      final candidates = (rows as List).whereType<Map<String, dynamic>>();
      if (candidates.isEmpty || !mounted) return;
      final row = candidates.first;
      final path = row['storage_path']?.toString() ?? '';
      final mime = row['mime_type']?.toString() ?? '';
      if (path.isEmpty) return;
      final url = client.storage.from('silsila-public-ads').getPublicUrl(path);
      final duration = ((row['duration_seconds'] as num?)?.toInt() ?? 4).clamp(1, 120).toInt();
      VideoPlayerController? video;
      if (mime == 'video/mp4' || path.toLowerCase().endsWith('.mp4')) {
        video = VideoPlayerController.networkUrl(Uri.parse(url));
        await video.initialize();
        await video.setLooping(true);
        await video.setVolume(0);
        await video.play();
        if (!mounted) { await video.dispose(); return; }
        _introVideoController = video;
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (!mounted) return;
      _introAdEntry = OverlayEntry(builder: (overlayContext) => Center(
        child: Material(
          color: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.of(overlayContext).size.width * .88,
                maxHeight: MediaQuery.of(overlayContext).size.height * .72,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (video != null)
                      AspectRatio(
                        aspectRatio: video.value.aspectRatio > 0 ? video.value.aspectRatio : 16 / 9,
                        child: VideoPlayer(video),
                      )
                    else
                      Image.network(url, fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                    if (video != null)
                      Positioned(
                        bottom: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(color: Colors.white.withValues(alpha: .94), borderRadius: BorderRadius.circular(16)),
                          child: const SilsilaWhiteLogo(height: 48),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ));
      Overlay.of(context, rootOverlay: true).insert(_introAdEntry!);
      _introAdTimer = Timer(Duration(seconds: duration), _closeStartupAdvertisement);
    } catch (_) {
      // Startup media is optional and must never block app entry.
      _closeStartupAdvertisement();
    }
  }


  void _closeStartupAdvertisement() {
    _introAdTimer?.cancel();
    _introAdTimer = null;
    _introAdEntry?.remove();
    _introAdEntry = null;
    _introVideoController?.dispose();
    _introVideoController = null;
  }

  void _ensureBrowseEntityLoaded(String entity) {
    if (database == null) return;
    switch (entity) {
      case 'فئات':
        if (!_categoriesLoaded) loadLiveCategories();
        if (!_productsLoaded && !loadingLiveProducts) loadLiveProducts();
        break;
      case 'موردين':
        if (!_suppliersLoaded && !loadingLiveSuppliers) loadLiveSuppliers();
        break;
      case 'عملاء':
        if (!_customersLoaded && !loadingLiveCustomers) loadLiveCustomers();
        break;
      case 'شركات شحن':
        if (!_shippingCompaniesLoaded && !loadingLiveShippingCompanies) {
          loadLiveShippingCompanies();
        }
        break;
    }
  }

  Future<void> _changeActivity(String nextActivity) async {
    if (nextActivity == activity) return;
    setState(() {
      activity = nextActivity;
      selectedCategory = 'الكل';
      browseSubcategory = 'الكل';
      liveProducts = [];
      liveSuppliers = [];
      liveCustomers = [];
      liveShippingCompanies = [];
      _productsLoaded = false;
      _categoriesLoaded = false;
      _suppliersLoaded = false;
      _customersLoaded = false;
      _shippingCompaniesLoaded = false;
      adSupplierTargetId = null;
      currentActivityCode = null;
    });
    _ensureBrowseEntityLoaded(selectedEntity);
    final selected = await ActivityService().findActivity(nextActivity);
    if (!mounted) return;
    setState(() => currentActivityCode = selected?['code']?.toString());
  }

  Future<void> loadUnreadNotifications() async {
    if (database?.auth.currentUser == null) {
      if (mounted) setState(() => unreadNotifications = 0);
      return;
    }
    try {
      final count = await NotificationService().getUnreadCount();
      if (mounted) setState(() => unreadNotifications = count);
    } catch (_) {
      // Keep the header usable if notifications are temporarily unavailable.
    }
  }

  Future<void> openNotifications() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: SilsilaLanguage.isEnglish ? TextDirection.ltr : TextDirection.rtl,
          child: Scaffold(
            appBar: AppBar(title: Text(silsilaText(silsilaText('الإشعارات')))),
            body: NotificationsScreen(),
          ),
        ),
      ),
    );
    await loadUnreadNotifications();
  }

  Future<void> loadFavoriteKeys() async {
    if (database?.auth.currentUser == null) return;
    try {
      final keys = await favoriteService.getFavoriteKeys();
      if (!mounted) return;
      setState(() {
        favorites.removeWhere((key) => key.startsWith('product:') || key.startsWith('supplier:'));
        favorites.addAll(keys);
      });
    } catch (_) {
      // Keep local favorites usable when the account is offline or not signed in.
    }
  }

  String favoriteLabel(String key) {
    if (key.startsWith('product:')) {
      final id = key.substring('product:'.length);
      for (final product in allProducts) {
        if (product.id?.toString() == id) return product.name;
      }
      return 'منتج محفوظ';
    }
    if (key.startsWith('supplier:')) {
      final id = key.substring('supplier:'.length);
      for (final supplier in liveSuppliers) {
        if ((supplier['id'] ?? '').toString() == id) {
          return (supplier['full_name'] ?? 'مورد محفوظ').toString();
        }
      }
      return 'مورد محفوظ';
    }
    return key;
  }

  Future<void> toggleProductFavorite(Product product) async {
    final key = product.id == null ? product.name : 'product:${product.id}';
    final next = !favorites.contains(key);
    setState(() {
      if (next) {
        favorites.add(key);
      } else {
        favorites.remove(key);
      }
    });
    if (product.id == null || database?.auth.currentUser == null) return;
    try {
      await favoriteService.setProductFavorite(productId: product.id!, favorite: next);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (next) {
          favorites.remove(key);
        } else {
          favorites.add(key);
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر حفظ المفضلة: ${e.toString()}')),
      );
    }
  }

  Future<void> toggleSupplierFavorite(String supplierId) async {
    final key = 'supplier:$supplierId';
    final next = !favorites.contains(key);
    setState(() {
      if (next) {
        favorites.add(key);
      } else {
        favorites.remove(key);
      }
    });
    if (database?.auth.currentUser == null) return;
    try {
      await favoriteService.setSupplierFavorite(supplierId: supplierId, favorite: next);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (next) {
          favorites.remove(key);
        } else {
          favorites.add(key);
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر حفظ المورد في المفضلة: ${e.toString()}')),
      );
    }
  }

  Future<void> loadLiveCategories() async {
    if (database == null) return;
    try {
      final selectedActivity = await ActivityService().findActivity(activity);
      final activityCode = selectedActivity?['code']?.toString();
      final rows = await categoryService.getCategories(
        activityType: activity,
        activityCode: activityCode,
        limit: 500,
      );
      if (!mounted) return;
      setState(() {
        _categoriesLoaded = true;
        final rootRows = rows.where((row) => row['parent_id'] == null).toList();
        liveCategoryNames = rootRows
            .map((row) => (row['name'] ?? '').toString())
            .where((name) => name.trim().isNotEmpty)
            .toSet()
            .toList();
        liveCategoryImages
          ..clear()
          ..addEntries(rootRows.map((row) => MapEntry(
              (row['name'] ?? '').toString(),
              _decodeDatabaseBytea(row['image_data']),
            )).where((entry) => entry.value != null).map((entry) => MapEntry(entry.key, entry.value!)));
        liveCategoryImageMimes
          ..clear()
          ..addEntries(rootRows
              .where((row) => (row['image_mime_type'] ?? '').toString().isNotEmpty)
              .map((row) => MapEntry(
                    (row['name'] ?? '').toString(),
                    (row['image_mime_type'] ?? '').toString(),
                  )));
        if (!visibleCategoryNames.contains(selectedCategory)) {
          selectedCategory = 'الكل';
        }
      });
    } catch (_) {
      if (mounted) setState(() => liveCategoryNames = []);
    }
  }

  Future<void> loadCurrentRole() async {
    if (widget.testRole != null) {
      if (mounted) {
        setState(() {
          isAdmin = false;
          isApprovedSupplier = widget.testRole == 'supplier';
          if (widget.testAccountName != null) {
            accountName = widget.testAccountName!;
          }
        });
      }
      return;
    }
    try {
      final profile = await ProfileService().getMyProfile();
      if (mounted) setState(() {
        isAdmin = profile?['role'] == 'admin';
        isApprovedSupplier = profile?['role'] == 'supplier' &&
            ['approved', 'active', 'مفعل', 'معتمد'].contains(profile?['account_status']);
      });
    } catch (_) {
      if (mounted) setState(() { isAdmin = false; isApprovedSupplier = false; });
    }
  }

  Future<void> loadLiveSuppliers() async {
    if (database == null) return;
    if (mounted) setState(() => loadingLiveSuppliers = true);
    try {
      final rows = await supplierService.getSuppliers(activityType: activity, limit: 100);
      if (!mounted) return;
      setState(() {
        _suppliersLoaded = true;
        liveSuppliers = rows;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => liveSuppliers = []);
    } finally {
      if (mounted) setState(() => loadingLiveSuppliers = false);
    }
  }

  Future<void> loadLiveCustomers() async {
    if (database == null) return;
    if (mounted) setState(() => loadingLiveCustomers = true);
    try {
      final rows = await database!
          .from('customer_directory')
          .select('id,full_name,activity_type,customer_type,governorate,district')
          .eq('activity_type', activity)
          .order('full_name', ascending: true)
          .limit(100);
      if (!mounted) return;
      setState(() {
        _customersLoaded = true;
        liveCustomers = List<Map<String, dynamic>>.from(rows);
      });
    } catch (_) {
      if (mounted) setState(() => liveCustomers = []);
    } finally {
      if (mounted) setState(() => loadingLiveCustomers = false);
    }
  }

  Future<void> loadLiveShippingCompanies() async {
    if (database == null) return;
    if (mounted) setState(() => loadingLiveShippingCompanies = true);
    try {
      final rows = await DeliveryService().getShippingCompanies(limit: 100);
      if (!mounted) return;
      setState(() {
        _shippingCompaniesLoaded = true;
        liveShippingCompanies = rows;
      });
    } catch (_) {
      if (mounted) setState(() => liveShippingCompanies = []);
    } finally {
      if (mounted) setState(() => loadingLiveShippingCompanies = false);
    }
  }

  Future<void> loadLiveProducts() async {
    if (database == null) return;
    if (mounted) setState(() {
      loadingLiveProducts = true;
      productLoadMessage = null;
    });
    try {
      final rows = await productService.getProducts(
        activityType: activity,
        limit: 300,
      );
      Map<String, double> activeOfferPrices = <String, double>{};
      try {
        activeOfferPrices = await OfferService().getActiveProductOfferPrices();
      } catch (_) {
        // Product browsing should remain available if offer data is unavailable.
      }
      final mapped = rows.map((row) {
        final category = (row['category'] ??
                row['category_name'] ??
                '').toString();
        final rawId = row['id'];
        final id = rawId?.toString().trim();
        final rawPrice = row['price'];
        final price = rawPrice is num
            ? rawPrice.toDouble()
            : double.tryParse(rawPrice?.toString() ?? '') ?? 0;
        final rawMin = row['min_quantity'] ?? row['minimum_quantity'];
        final minQuantity = rawMin is num
            ? rawMin.toInt()
            : int.tryParse(rawMin?.toString() ?? '') ?? 1;
        return Product(
          (row['name'] ?? '').toString(),
          category,
          price,
          (row['unit'] ?? 'كبري').toString(),
          _iconForCategory(category),
          id: (id == null || id.isEmpty) ? null : id,
          supplierId: row['supplier_id']?.toString(),
          minQuantity: minQuantity < 1 ? 1 : minQuantity,
          imageUrl: null,
          // Full-size image bytes are fetched lazily when the product group is opened.
          imageBytes: null,
          subcategory: (row['subcategory'] ?? '').toString().trim().isEmpty ? null : row['subcategory'].toString(),
          brand: (row['brand'] ?? '').toString().trim().isEmpty ? null : row['brand'].toString(),
          packageCount: (row['package_count'] is num ? (row['package_count'] as num).toInt() : int.tryParse((row['package_count'] ?? '1').toString()) ?? 1).clamp(1, 100000).toInt(),
          smallUnit: (row['small_unit'] ?? '').toString().trim().isEmpty ? null : row['small_unit'].toString(),
          offerPrice: activeOfferPrices[id ?? ''] ??
              (row['offer_price'] is num
                  ? (row['offer_price'] as num).toDouble()
                  : double.tryParse((row['offer_price'] ?? '').toString())),
        );
      }).where((p) => p.id != null && p.name.trim().isNotEmpty).toList();
      if (!mounted) return;
      setState(() {
        _productsLoaded = true;
        liveProducts = mapped;
        loadingLiveProducts = false;
        productLoadMessage = mapped.isEmpty
            ? 'لا توجد منتجات منشورة من الموردين المعتمدين حتى الآن.'
            : null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        loadingLiveProducts = false;
        productLoadMessage = 'تعذر تحميل الكتالوج الفعلي الآن؛ حدّث البيانات أو حاول لاحقًا.';
      });
    }
  }

  IconData _iconForCategory(String category) {
    if (category.contains('زيت')) return Icons.water_drop;
    if (category.contains('سمن')) return Icons.breakfast_dining;
    if (category.contains('مكرون')) return Icons.ramen_dining;
    if (category.contains('مشروب') || category.contains('عصير')) {
      return Icons.local_drink;
    }
    if (category.contains('منظف')) return Icons.cleaning_services;
    if (category.contains('ورقي')) return Icons.inventory_2;
    if (category.contains('جبن') || category.contains('ألبان')) {
      return Icons.local_cafe;
    }
    return Icons.shopping_basket;
  }

  Widget _categoryArtwork(String category, {double size = 44}) {
    final bytes = liveCategoryImages[category];
    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: SizedBox(
        width: size, height: size,
        child: bytes == null
            ? Container(color: const Color(0xFFF5EFFB), alignment: Alignment.center,
                child: Icon(_iconForCategory(category), color: purple, size: size * .52))
            : liveCategoryImageMimes[category] == 'image/svg+xml'
                ? SvgPicture.memory(bytes, fit: BoxFit.contain, width: size, height: size)
                : Image.memory(bytes, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(color: const Color(0xFFF5EFFB),
                      alignment: Alignment.center,
                      child: Icon(_iconForCategory(category), color: purple, size: size * .52))),
      ),
    );
  }

  Product? productForCartKey(String key) {
    final stored = cartProducts[key];
    if (stored != null) return stored;
    for (final product in allProducts) {
      if (product.cartKey == key) return product;
    }
    return null;
  }

  double get total {
    double value = 0;
    for (final entry in cart.entries) {
      final product = productForCartKey(entry.key);
      if (product != null) value += product.price * entry.value;
    }
    return value;
  }

  void addToCart(Product product) {
    const maxQuantityPerProduct = CartService.maxQuantityPerProduct;
    final key = product.cartKey;
    final currentQuantity = cart[key] ?? 0;
    final nextQuantity = currentQuantity == 0
        ? product.minQuantity
        : currentQuantity + 1;

    if (nextQuantity < 1 || nextQuantity > maxQuantityPerProduct) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(silsilaText(silsilaText('وصلت للحد الأقصى المسموح لكمية هذا المنتج.')))),
      );
      return;
    }

    setState(() {
      cartProducts[key] = product;
      cart[key] = nextQuantity;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('تمت إضافة ${product.name} إلى السلة'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  void openPage(String title, Widget page) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: SilsilaLanguage.isEnglish ? TextDirection.ltr : TextDirection.rtl,
          child: Scaffold(
            appBar: AppBar(title: Text(title)),
            body: page,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      OffersScreen(activityType: activity, canManage: isApprovedSupplier || isAdmin, availableProducts: allProducts),
      marketPage(),
      StoriesScreen(activityType: activity),
      homePage(),
      cartPage(),
      favoritesPage(),
    ];

    return Directionality(
      textDirection: SilsilaLanguage.isEnglish ? TextDirection.ltr : TextDirection.rtl,
      child: Scaffold(
        drawer: Drawer(
          child: SafeArea(
            child: Directionality(
              textDirection: SilsilaLanguage.isEnglish ? TextDirection.ltr : TextDirection.rtl,
              child: morePage(),
            ),
          ),
        ),
        appBar: AppBar(
          toolbarHeight: 58,
          titleSpacing: 1,
          leadingWidth: 128,
          title: Row(
            mainAxisSize: MainAxisSize.max,
            children: [
              if (searchExpanded)
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    height: 40,
                    child: TextField(
                      controller: searchController,
                      autofocus: true,
                      textInputAction: TextInputAction.search,
                      onChanged: (value) => setState(() => search = value),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'ابحث عن فئة أو صنف أو مورد أو عميل...',
                        hintStyle: const TextStyle(fontSize: 11),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(9),
                          borderSide: BorderSide(color: purple.withValues(alpha: .18)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(9),
                          borderSide: BorderSide(color: purple.withValues(alpha: .18)),
                        ),
                        suffixIcon: search.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'مسح البحث',
                                visualDensity: VisualDensity.compact,
                                constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                                padding: EdgeInsets.zero,
                                onPressed: () {
                                  searchController.clear();
                                  setState(() => search = '');
                                },
                                icon: const Icon(Icons.close, size: 17),
                              ),
                      ),
                    ),
                  ),
                ),
              IconButton(
                tooltip: 'بحث',
                visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
                constraints: const BoxConstraints.tightFor(width: 34, height: 38),
                padding: EdgeInsets.zero,
                color: Colors.white,
                icon: const Icon(Icons.search_rounded, size: 23),
                onPressed: () => setState(() {
                  searchExpanded = !searchExpanded;
                  if (!searchExpanded) {
                    searchController.clear();
                    search = '';
                  }
                }),
              ),
            ],
          ),
          leading: Builder(
            builder: (drawerContext) => Row(
              children: [
                IconButton(
                  tooltip: 'المزيد',
                  visualDensity: VisualDensity.compact,
                  color: Colors.white,
                  icon: const Icon(Icons.menu_rounded, size: 23),
                  onPressed: () => Scaffold.of(drawerContext).openDrawer(),
                ),
                const SizedBox(width: 7),
                const SilsilaWhiteLogo(width: 72, height: 42),
              ],
            ),
          ),
          actions: [
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 1, end: 1),
              child: Container(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFFFFC15A), orange, Color(0xFFE88900)],
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withValues(alpha: .72), width: 1),
                  boxShadow: [
                    BoxShadow(color: orange.withValues(alpha: .38), blurRadius: 9, spreadRadius: 1),
                  ],
                ),
                child: IconButton(
                  tooltip: 'تغيير اللغة',
                  visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
                  constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                  padding: EdgeInsets.zero,
                  onPressed: () => SilsilaLanguage.setLanguage(SilsilaLanguage.isEnglish ? 'ar' : 'en'),
                  icon: Text(
                    SilsilaLanguage.isEnglish ? 'ع' : 'EN',
                    style: const TextStyle(color: purple, fontWeight: FontWeight.w900, fontSize: 11),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'الإشعارات',
              visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
              constraints: const BoxConstraints.tightFor(width: 34, height: 38),
              padding: EdgeInsets.zero,
              onPressed: openNotifications,
              icon: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Icon(Icons.notifications_none_rounded),
                  if (unreadNotifications > 0)
                    Positioned(
                      top: -7,
                      right: -9,
                      child: Container(
                        constraints: const BoxConstraints(
                          minWidth: 17,
                          minHeight: 17,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: const BoxDecoration(
                          color: pink,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          unreadNotifications > 99
                              ? '99+'
                              : '$unreadNotifications',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'تحديث البيانات',
              visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
              constraints: const BoxConstraints.tightFor(width: 34, height: 38),
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.refresh_rounded, size: 21),
              onPressed: () {
                loadLiveProducts();
                loadLiveSuppliers();
                loadLiveCategories();
                loadUnreadNotifications();
              },
            ),
            const SizedBox(width: 2),
          ],
        ),
        body: IndexedStack(index: tab, children: pages),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Container(
            decoration: BoxDecoration(
              color: purple,
              border: const Border(top: BorderSide(color: Color(0xFF6B2BB2), width: 1)),
              boxShadow: [
                BoxShadow(
                  color: pink.withValues(alpha: .16),
                  blurRadius: 16,
                  offset: const Offset(0, -4),
                ),
                BoxShadow(
                  color: purple.withValues(alpha: .22),
                  blurRadius: 8,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
            child: Row(
              children: [
                _quickTask(Icons.local_offer_outlined, 'العروض', 0),
                _quickTask(Icons.storefront_outlined, 'سوق التجار', 1),
                _quickTask(Icons.auto_awesome_outlined, 'القصص', 2),
                _quickTask(Icons.home_rounded, 'الرئيسية', 3),
                _quickTask(
                  Icons.shopping_cart_outlined,
                  'السلة',
                  4,
                  badgeCount: cart.values.fold<int>(0, (a, b) => a + b),
                ),
                _quickTask(
                  Icons.favorite_border_rounded,
                  'المفضلة',
                  5,
                  badgeCount: favorites.length,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _quickTask(
    IconData icon,
    String label,
    int index, {
    int badgeCount = 0,
  }) {
    final selected = tab == index;
    return Expanded(
      child: Material(
        color: selected ? orange.withValues(alpha: .18) : Colors.transparent,
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: () => setState(() => tab = index),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 1),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(
                      icon,
                      size: 22,
                      color: Colors.white,
                    ),
                    if (badgeCount > 0)
                      Positioned(
                        top: -6,
                        right: -9,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          decoration: const BoxDecoration(
                            color: pink,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            badgeCount > 99 ? '99+' : '$badgeCount',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 8,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight:
                          selected ? FontWeight.bold : FontWeight.normal,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget homePage() {
    final visible = allProducts.where((p) {
      final categoryMatch =
          selectedCategory == 'الكل' || p.category == selectedCategory;
      final q = search.trim().toLowerCase();
      final searchMatch = q.isEmpty ||
          p.name.toLowerCase().contains(q) ||
          p.category.toLowerCase().contains(q) ||
          (p.brand ?? '').toLowerCase().contains(q);
      return categoryMatch && searchMatch;
    }).toList();

    const entities = <String>['فئات', 'موردين', 'عملاء', 'شركات شحن'];
    final browseSubcategories = selectedEntity == 'فئات'
        ? <String>['الكل', ...visibleCategoryNames.where((c) => c != 'الكل')]
        : selectedEntity == 'موردين'
            ? const <String>['الكل', 'شركة إنتاج', 'جملة جملة', 'جملة', 'توزيع', 'منصة']
            : selectedEntity == 'عملاء'
                ? const <String>['الكل', 'منصة', 'جملة جملة', 'جملة', 'توزيع', 'تصدير', 'سلسلة محلات', 'ماركت', 'ميني ماركت', 'كشك', 'تموين', 'مسجد/كنيسة/جمعية', 'عطارة وعلافة', 'صيدلية', 'منظفات', 'جيم/بلايستيشن', 'مستشفى/صيدلية', 'جيش/شرطة']
                : const <String>['الكل', 'شحن دولي', 'جميع المحافظات', 'قاهرة كبرى', 'شركة محدودة', 'أخرى'];
    final categoryBrowseNames = browseSubcategory == 'الكل'
        ? visibleCategoryNames.where((c) => c != 'الكل').toList()
        : visibleCategoryNames.where((c) => c == browseSubcategory).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 18),
      children: [
        if (loadingLiveProducts)
          const LinearProgressIndicator(minHeight: 2),
        _HomeAdvertisementsCarousel(activityCode: currentActivityCode, onDestinationTap: _handleAdDestination),
        const SizedBox(height: 6),
        _HomeTickerAdsStrip(
          activityCode: currentActivityCode,
          onBrandTap: (brandName) {
            setState(() {
              selectedEntity = 'فئات';
              selectedCategory = 'الكل';
              browseSubcategory = 'الكل';
              search = brandName;
              searchController.text = brandName;
              expandedCatalogBrands.clear();
            });
          },
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const SizedBox(
              width: 58,
              child: Text(
                'نوع نشاط',
                textAlign: TextAlign.right,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 9,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                  color: purple,
                ),
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: SizedBox(
                height: 43,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: activityTypes.map((type) {
                    final selected = activity == type;
                    return Padding(
                      padding: const EdgeInsetsDirectional.only(end: 7),
                      child: ChoiceChip(
                        avatar: Icon(
                          Icons.business_center_outlined,
                          size: 17,
                          color: selected ? Colors.white : purple,
                        ),
                        label: Text(type),
                        selected: selected,
                        showCheckmark: false,
                        labelStyle: TextStyle(
                          fontSize: 12,
                          color: selected ? Colors.white : purple,
                          fontWeight: FontWeight.w600,
                        ),
                        backgroundColor: Colors.white,
                        selectedColor: purple,
                        side: BorderSide(
                          color: purple.withValues(alpha: .15),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        onSelected: (_) {
                          if (activity == type) return;
                          _changeActivity(type);
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const SizedBox(
              width: 58,
              child: Text(
                'تصفح حسب',
                textAlign: TextAlign.right,
                maxLines: 1,
                style: TextStyle(fontSize: 9, height: 1.1, fontWeight: FontWeight.w700, color: purple),
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: SizedBox(
                height: 34,
                child: Row(
                  children: entities.map((entity) {
                    final selected = selectedEntity == entity;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(end: 5),
                        child: ChoiceChip(
                          label: Center(child: Text(entity, maxLines: 1, overflow: TextOverflow.ellipsis)),
                          selected: selected,
                          showCheckmark: false,
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          labelStyle: TextStyle(fontSize: 10.5, height: 1.0, color: selected ? Colors.white : purple, fontWeight: FontWeight.w700),
                          backgroundColor: Colors.white,
                          selectedColor: purple,
                          side: BorderSide(color: purple.withValues(alpha: .15)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                          onSelected: (_) {
                            setState(() {
                              selectedEntity = entity;
                              selectedCategory = 'الكل';
                              browseSubcategory = 'الكل';
                            });
                            _ensureBrowseEntityLoaded(entity);
                          },
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        SizedBox(
          height: 31,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: browseSubcategories.map((category) {
              final selected = browseSubcategory == category;
              return Padding(
                padding: const EdgeInsetsDirectional.only(end: 5),
                child: ChoiceChip(
                  label: Text(category, maxLines: 1),
                  selected: selected,
                  showCheckmark: false,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 5),
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  labelStyle: TextStyle(
                    fontSize: 10,
                    color: selected ? Colors.white : purple,
                    fontWeight: FontWeight.w600,
                  ),
                  backgroundColor: Colors.white,
                  selectedColor: orange,
                  side: BorderSide(color: purple.withValues(alpha: .12)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  onSelected: (_) => setState(() {
                    browseSubcategory = category;
                    if (selectedEntity == 'فئات') selectedCategory = category;
                  }),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 7),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 3, bottom: 5),
            child: Text(
              silsilaText('طريقة العرض'),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: purple),
            ),
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: purple.withValues(alpha: .16)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _viewModeButton(
                  icon: Icons.grid_view_rounded,
                  label: 'شبكي',
                  selected: !listViewMode,
                  onTap: () => setState(() => listViewMode = false),
                ),
                const SizedBox(width: 5),
                _viewModeButton(
                  icon: Icons.view_list_rounded,
                  label: 'قائمة',
                  selected: listViewMode,
                  onTap: () => setState(() => listViewMode = true),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 7),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: InkWell(
            borderRadius: BorderRadius.circular(9),
            onTap: () => setState(() => enlargeCategoryImages = !enlargeCategoryImages),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    enlargeCategoryImages ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                    color: enlargeCategoryImages ? purple : Colors.black45,
                    size: 18,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    enlargeCategoryImages ? 'صور مكبرة' : 'لا',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: enlargeCategoryImages ? purple : Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 13),
        if (selectedEntity == 'فئات') ...[
          _sectionTitle('فئات الأصناف', categoryBrowseNames.length),
          const SizedBox(height: 8),
          if (categoryBrowseNames.isEmpty)
            Padding(
              padding: EdgeInsets.all(20),
              child: Text(silsilaText(silsilaText('لا توجد فئات مسجلة حتى الآن.')), textAlign: TextAlign.center),
            ),
          if (listViewMode) ...[
          ...categoryBrowseNames.map((category) {
            final expanded = expandedCatalogCategories.contains(category);
            final productsInCategory = visible.where((p) => p.category == category).toList();
            return Card(
              margin: const EdgeInsets.only(bottom: 7),
              child: Column(
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => setState(() {
                      if (expanded) {
                        expandedCatalogCategories.remove(category);
                      } else {
                        expandedCatalogCategories.add(category);
                      }
                    }),
                    child: Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(10, 7, 10, 7),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(category, maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w700)),
                                const SizedBox(height: 3),
                                Text('${productsInCategory.length} صنف',
                                  style: const TextStyle(fontSize: 11, color: Colors.black54)),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          _categoryArtwork(category, size: enlargeCategoryImages ? 69 : 46),
                          const SizedBox(width: 5),
                          Icon(expanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down, color: purple),
                        ],
                      ),
                    ),
                  ),
                  if (expanded)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 12, end: 12, bottom: 10),
                      child: productsInCategory.isEmpty
                          ? Align(
                              alignment: Alignment.centerRight,
                              child: Text(silsilaText(silsilaText('لا توجد أصناف منشورة تحت هذه الفئة بعد.')), style: TextStyle(color: Colors.black54, fontSize: 12)),
                            )
: _catalogSubcategoryTree(category, productsInCategory),
                    ),
                ],
              ),
            );
          }),
          ] else ...[
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: categoryBrowseNames.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: enlargeCategoryImages ? 2.0 : 2.5,
              ),
              itemBuilder: (context, index) {
                final category = categoryBrowseNames.elementAt(index);
                final productsInCategory = visible.where((p) => p.category == category).toList();
                return Card(
                  margin: EdgeInsets.zero,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() {
                      selectedEntity = 'فئات';
                      selectedCategory = category;
                      browseSubcategory = category;
                    }),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(category, maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                                const SizedBox(height: 3),
                                Text('${productsInCategory.length} صنف',
                                  style: const TextStyle(fontSize: 10, color: Colors.black54)),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          _categoryArtwork(category, size: enlargeCategoryImages ? 63 : 42),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ],

        ] else if (selectedEntity == 'موردين') ...[
          _sectionTitle(
            'الموردون',
            database == null
                ? suppliers.where((name) => search.isEmpty || name.toLowerCase().contains(search.toLowerCase())).length
                : liveSuppliers.where((supplier) {
                    final name = (supplier['full_name'] ?? '').toString().toLowerCase();
                    return search.isEmpty || name.contains(search.toLowerCase());
                  }).length,
          ),
          if (database == null)
            Padding(
              padding: EdgeInsets.only(top: 4, bottom: 8),
              child: Text(silsilaText(silsilaText('وضع عرض تجريبي: الأسماء التالية أمثلة للواجهة وليست حسابات موردين مسجلة.')),
                style: TextStyle(color: Colors.black54, fontSize: 12),
              ),
            ),
          if (loadingLiveSuppliers)
            const LinearProgressIndicator(minHeight: 2),
          const SizedBox(height: 6),
          if (liveSuppliers.isNotEmpty)
            ...(liveSuppliers.where((supplier) {
              final name = (supplier['full_name'] ?? '').toString().toLowerCase();
              final classification = (supplier['supplier_type'] ??
                  supplier['classification_name'] ?? supplier['classification'] ?? '').toString();
              final classificationMatch = browseSubcategory == 'الكل' ||
                  classification == browseSubcategory;
              final targetMatch = adSupplierTargetId == null ||
                  (supplier['id'] ?? '').toString() == adSupplierTargetId;
              return classificationMatch && targetMatch &&
                  (search.isEmpty || name.contains(search.toLowerCase()));
            }).toList()
              ..sort((a, b) => (a['full_name'] ?? '').toString().toLowerCase()
                  .compareTo((b['full_name'] ?? '').toString().toLowerCase())))
                .map(supplierDirectoryTile)
          else if (database == null)
            ...(suppliers.where((name) =>
                search.isEmpty || name.toLowerCase().contains(search.toLowerCase())).toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())))
                .map(supplierTile)
          else if (!loadingLiveSuppliers)
            Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text(silsilaText(silsilaText('لا توجد حسابات موردين معتمدة منشورة حاليًا.')),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
        ] else if (selectedEntity == 'عملاء') ...[
          _sectionTitle('العملاء', liveCustomers.where((customer) {
            final name = (customer['full_name'] ?? '').toString().toLowerCase();
            final type = (customer['customer_type'] ?? '').toString();
            return (browseSubcategory == 'الكل' || type == browseSubcategory) &&
                (search.isEmpty || name.contains(search.toLowerCase()));
          }).length),
          if (loadingLiveCustomers) const LinearProgressIndicator(minHeight: 2),
          const SizedBox(height: 6),
          ...liveCustomers.where((customer) {
            final name = (customer['full_name'] ?? '').toString().toLowerCase();
            final type = (customer['customer_type'] ?? '').toString();
            return (browseSubcategory == 'الكل' || type == browseSubcategory) &&
                (search.isEmpty || name.contains(search.toLowerCase()));
          }).map((customer) {
            final location = [customer['governorate'], customer['district']]
                .where((v) => v != null && v.toString().trim().isNotEmpty).join(' • ');
            return Card(color: Colors.white, child: ListTile(
              leading: const CircleAvatar(backgroundColor: Color(0xFFEFE6F8), child: Icon(Icons.person_outline, color: purple)),
              title: Text((customer['full_name'] ?? 'عميل سلسلة').toString()),
              subtitle: Text([customer['customer_type'], location].where((v) => v != null && v.toString().trim().isNotEmpty).join(' • ')),
            ));
          }),
          if (!loadingLiveCustomers && liveCustomers.isEmpty)
            Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(silsilaText('لا توجد حسابات عملاء معتمدة منشورة حاليًا.')))),
        ] else ...[
          _sectionTitle('شركات الشحن', liveShippingCompanies.where((company) {
            final name = (company['name'] ?? '').toString().toLowerCase();
            final type = (company['category'] ?? company['classification'] ?? '').toString();
            return (browseSubcategory == 'الكل' || type == browseSubcategory) &&
                (search.isEmpty || name.contains(search.toLowerCase()));
          }).length),
          if (loadingLiveShippingCompanies) const LinearProgressIndicator(minHeight: 2),
          const SizedBox(height: 6),
          ...liveShippingCompanies.where((company) {
            final name = (company['name'] ?? '').toString().toLowerCase();
            final type = (company['category'] ?? company['classification'] ?? '').toString();
            return (browseSubcategory == 'الكل' || type == browseSubcategory) &&
                (search.isEmpty || name.contains(search.toLowerCase()));
          }).map((company) => Card(color: Colors.white, child: ListTile(
            leading: const CircleAvatar(backgroundColor: Color(0xFFEFE6F8), child: Icon(Icons.local_shipping_outlined, color: purple)),
            title: Text((company['name'] ?? 'شركة شحن').toString()),
            subtitle: Text((company['category'] ?? company['classification'] ?? 'شركة شحن معتمدة على سلسلة').toString()),
          ))),
          if (!loadingLiveShippingCompanies && liveShippingCompanies.isEmpty)
            Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(silsilaText('لا توجد شركات شحن نشطة مسجلة حاليًا.')))),
        ],
      ],
    );
  }

  Widget _viewModeButton({
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? purple : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: selected ? Colors.white : purple),
            const SizedBox(width: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: selected ? Colors.white : purple,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title, int count) => Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
          if (count > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: orange.withValues(alpha: .18),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text('$count', style: const TextStyle(color: purple, fontSize: 11)),
            ),
        ],
      );

  final Set<String> _productImageRequests = <String>{};

  Future<void> _loadProductImagesForProducts(List<Product> productsToShow) async {
    final pending = productsToShow.where((product) {
      final id = product.id?.trim() ?? '';
      return id.isNotEmpty &&
          product.imageBytes == null &&
          !_productImageRequests.contains(id);
    }).toList(growable: false);
    if (pending.isEmpty) return;

    final ids = pending.map((product) => product.id!).toList(growable: false);
    _productImageRequests.addAll(ids);
    try {
      final imageRows = await productService.getProductImageRowsByIds(ids);
      if (!mounted || imageRows.isEmpty) return;
      setState(() {
        liveProducts = liveProducts.map((product) {
          final raw = imageRows[product.id];
          if (raw == null || product.imageBytes != null) return product;
          final bytes = _decodeDatabaseBytea(raw);
          return bytes == null ? product : product.copyWith(imageBytes: bytes);
        }).toList(growable: false);
      });
    } catch (_) {
      // Product text, pricing, and ordering remain usable without images.
    } finally {
      _productImageRequests.removeAll(ids);
    }
  }

  Widget _catalogSubcategoryTree(String category, List<Product> items) {
    final subcategories = <String, List<Product>>{};
    for (final product in items) {
      final name = (product.subcategory ?? '').trim().isEmpty
          ? 'أصناف عامة'
          : product.subcategory!.trim();
      subcategories.putIfAbsent(name, () => <Product>[]).add(product);
    }

    return Column(
      children: subcategories.entries.map((subcategoryEntry) {
        final subcategory = subcategoryEntry.key;
        final subKey = '$category::$subcategory';
        final subExpanded = expandedCatalogSubcategories.contains(subKey);
        final brands = <String, List<Product>>{};
        for (final product in subcategoryEntry.value) {
          final brand = (product.brand ?? '').trim().isEmpty
              ? 'بدون ماركة'
              : product.brand!.trim();
          brands.putIfAbsent(brand, () => <Product>[]).add(product);
        }

        return Container(
          margin: const EdgeInsets.only(bottom: 6),
          decoration: BoxDecoration(
            color: canvas,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: purple.withValues(alpha: .10)),
          ),
          child: Column(
            children: [
              ListTile(
                dense: true,
                leading: const Icon(Icons.account_tree_outlined, color: purple, size: 19),
                title: Text(subcategory, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                subtitle: Text('فئة فرعية • ${subcategoryEntry.value.length} صنف'),
                trailing: Icon(subExpanded ? Icons.expand_less : Icons.expand_more, color: purple),
                onTap: () => setState(() {
                  if (subExpanded) {
                    expandedCatalogSubcategories.remove(subKey);
                  } else {
                    expandedCatalogSubcategories.add(subKey);
                  }
                }),
              ),
              if (subExpanded)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 10, end: 10, bottom: 8),
                  child: Column(
                    children: brands.entries.map((brandEntry) {
                      final brandKey = '$subKey::${brandEntry.key}';
                      final brandExpanded = expandedCatalogBrands.contains(brandKey);
                      return Column(
                        children: [
                          ListTile(
                            dense: true,
                            visualDensity: VisualDensity.compact,
                            leading: const Icon(Icons.sell_outlined, color: orange, size: 18),
                            title: Text(brandEntry.key, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                            subtitle: Text('${brandEntry.value.length} صنف'),
                            trailing: Icon(brandExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down, color: orange, size: 19),
                            onTap: () {
                              setState(() {
                                if (brandExpanded) {
                                  expandedCatalogBrands.remove(brandKey);
                                } else {
                                  expandedCatalogBrands.add(brandKey);
                                }
                              });
                              if (!brandExpanded) {
                                _loadProductImagesForProducts(brandEntry.value);
                              }
                            },
                          ),
                          if (brandExpanded)
                            ...brandEntry.value.map(_catalogListProduct),
                        ],
                      );
                    }).toList(),
                  ),
                ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _catalogListProduct(Product product) {
    final key = product.cartKey;
    final quantity = cart[key] ?? 0;
    final favoriteKey = product.id == null ? product.name : 'product:${product.id}';
    final favorite = favorites.contains(favoriteKey);
    return Card(
      margin: const EdgeInsets.only(bottom: 7),
      child: Padding(
        padding: const EdgeInsets.all(9),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(product.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 3),
                  if (product.brand != null)
                    Text('الماركة: ${product.brand}', style: const TextStyle(fontSize: 11, color: Colors.black54)),
                  Text(
                    '${product.unit}${product.packageCount > 1 ? ' • ${product.packageCount} ${product.smallUnit ?? 'كبري'}' : ''}',
                    style: const TextStyle(fontSize: 11, color: Colors.black54),
                  ),
                  Row(children: [
                    if (product.offerPrice != null && product.offerPrice! < product.price) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(color: orange, borderRadius: BorderRadius.circular(5)),
                        child: Text(silsilaText(silsilaText('عرض')), style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                      ),
                      const SizedBox(width: 5),
                      Text('${product.price.toStringAsFixed(2)} ج.م', style: const TextStyle(fontSize: 11, color: Colors.black54, decoration: TextDecoration.lineThrough)),
                      const SizedBox(width: 5),
                      Text('${product.offerPrice!.toStringAsFixed(2)} ج.م', style: const TextStyle(fontSize: 12, color: orange, fontWeight: FontWeight.bold)),
                    ] else
                      Text('${product.price.toStringAsFixed(2)} ج.م', style: const TextStyle(fontSize: 12, color: Colors.black87, fontWeight: FontWeight.w600)),
                  ]),
                  const SizedBox(height: 5),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _quantityControl(Icons.remove, () {
                        if (quantity <= 1) {
                          setState(() { cart.remove(key); cartProducts.remove(key); });
                        } else {
                          setState(() => cart[key] = quantity - 1);
                        }
                      }),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text('$quantity', style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      _quantityControl(Icons.add, () {
                        if (quantity == 0) {
                          addToCart(product);
                        } else if (quantity < CartService.maxQuantityPerProduct) {
                          setState(() => cart[key] = quantity + 1);
                        }
                      }),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'إضافة للسلة',
                        onPressed: () => addToCart(product),
                        icon: const Icon(Icons.add_shopping_cart, color: orange, size: 21),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'المفضلة',
                        onPressed: () => toggleProductFavorite(product),
                        icon: Icon(favorite ? Icons.favorite : Icons.favorite_border,
                          color: favorite ? pink : purple, size: 19),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (showProductImages)
              Container(
                width: 64,
                height: 64,
                margin: const EdgeInsetsDirectional.only(start: 9),
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: orange.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: product.imageBytes != null
                    ? Image.memory(product.imageBytes!, fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => Icon(product.icon, size: 31, color: purple))
                    : Icon(product.icon, size: 31, color: purple),
              ),
          ],
        ),
      ),
    );
  }

  Widget _quantityControl(IconData icon, VoidCallback onPressed) => InkWell(
    onTap: onPressed,
    borderRadius: BorderRadius.circular(7),
    child: Container(
      width: 25,
      height: 25,
      decoration: BoxDecoration(
        border: Border.all(color: purple.withValues(alpha: .25)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Icon(icon, size: 16, color: purple),
    ),
  );

  Widget favoritesPage() => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _sectionTitle('المفضلة', favorites.length),
          const SizedBox(height: 10),
          if (favorites.isEmpty)
            Padding(
              padding: EdgeInsets.all(35),
              child: Column(
                children: [
                  Icon(Icons.favorite_border, color: purple, size: 54),
                  SizedBox(height: 10),
                  Text(silsilaText(silsilaText('لم تضف منتجات أو موردين إلى المفضلة بعد.'))),
                ],
              ),
            ),
          ...favorites.map((key) => ListTile(
                leading: Icon(
                  key.startsWith('supplier:') ? Icons.storefront : Icons.favorite,
                  color: pink,
                ),
                title: Text(favoriteLabel(key)),
                subtitle: Text(key.startsWith('supplier:') ? 'مورد محفوظ' : 'صنف محفوظ'),
              )),
        ],
      );

  Widget productCard(Product product) {
    final favoriteKey = product.id == null ? product.name : 'product:${product.id}';
    final favorite = favorites.contains(favoriteKey);
    return Card(
      clipBehavior: Clip.antiAlias,
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Container(
              color: purple.withValues(alpha: .07),
              child: Stack(
                children: [
                  Center(
                    child: Icon(product.icon, size: 62, color: purple),
                  ),
                  Positioned(
                    left: 2,
                    top: 2,
                    child: IconButton(
                      onPressed: () => toggleProductFavorite(product),
                      icon: Icon(
                        favorite ? Icons.favorite : Icons.favorite_border,
                        color: favorite ? pink : purple,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              product.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              '${product.price.toStringAsFixed(0)} ج.م / ${product.unit}',
              style: const TextStyle(
                color: purple,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(6),
            child: FilledButton(
              onPressed: () => addToCart(product),
              child: Text(silsilaText(silsilaText('أضف للسلة'))),
            ),
          ),
        ],
      ),
    );
  }

  Widget supplierDirectoryTile(Map<String, dynamic> supplier) {
    final id = (supplier['id'] ?? '').toString();
    final name = (supplier['full_name'] ?? 'مورد سلسلة').toString();
    final location = [
      supplier['governorate'],
      supplier['district'],
    ].where((value) => value != null && value.toString().trim().isNotEmpty)
      .join(' • ');
    final favoriteKey = 'supplier:$id';
    final favorite = favorites.contains(favoriteKey);
    return Card(
      color: Colors.white,
      child: ListTile(
        leading: const CircleAvatar(
          backgroundColor: Color(0xFFEFE6F8),
          child: Icon(Icons.store, color: purple),
        ),
        title: Text(name),
        subtitle: Text(location.isEmpty ? 'مورد معتمد على سلسلة' : location),
        trailing: IconButton(
          icon: Icon(favorite ? Icons.favorite : Icons.favorite_border,
            color: favorite ? pink : purple),
          onPressed: () => toggleSupplierFavorite(id),
        ),
        onTap: () => openPage(
          name,
          SupplierDetailScreen(
            supplierId: id,
            fallbackName: name,
            onAddToCart: addToCart,
          ),
        ),
      ),
    );
  }

  Widget supplierTile(String name) {
    final favorite = favorites.contains(name);
    return Card(
      color: Colors.white,
      child: ListTile(
        leading: const CircleAvatar(
          backgroundColor: Color(0xFFEFE6F8),
          child: Icon(Icons.store, color: purple),
        ),
        title: Text(name),
        subtitle: Text(silsilaText(silsilaText('مورد تجريبي • تاجر جملة'))),
        trailing: IconButton(
          icon: Icon(
            favorite ? Icons.favorite : Icons.favorite_border,
            color: favorite ? pink : purple,
          ),
          onPressed: () => setState(() {
            favorite ? favorites.remove(name) : favorites.add(name);
          }),
        ),
        onTap: () => openPage(
          name,
          SimpleListPage(
            title: name,
            details:
                'بيانات المورد والأسعار والحد الأدنى للطلب تُستكمل عند تفعيل حساب المورد.',
            icon: Icons.store,
          ),
        ),
      ),
    );
  }

  Widget _marketActionButton({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onPressed,
  }) => SizedBox(
    height: 42,
    child: FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      ),
      onPressed: onPressed,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 17),
          const SizedBox(width: 4),
          Text(label, maxLines: 1, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
        ]),
      ),
    ),
  );

  Widget marketPage() => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(silsilaText(silsilaText('سوق التجار')), style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold, color: purple)),
          const SizedBox(height: 8),
          Text(silsilaText(silsilaText('طلبات شراء وعروض بيع بين التجار.'))),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: _marketActionButton(
              label: 'عايز أشتري',
              icon: Icons.shopping_basket_outlined,
              color: purple,
              onPressed: () => openMarketPost('buy'),
            )),
            const SizedBox(width: 6),
            Expanded(child: _marketActionButton(
              label: 'عايز أبيع',
              icon: Icons.sell_outlined,
              color: orange,
              onPressed: () => openMarketPost('sell'),
            )),
            const SizedBox(width: 6),
            Expanded(child: _marketActionButton(
              label: 'عايز أنقل',
              icon: Icons.local_shipping_outlined,
              color: const Color(0xFFFF27C3),
              onPressed: () => openMarketPost('transfer'),
            )),
          ]),
          const SizedBox(height: 12),
          OutlinedButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MyMarketPostsScreen())), icon: const Icon(Icons.manage_history), label: const Text('إدارة طلباتي وسجل السوق')),
          const SizedBox(height: 8),
          MarketPostsSection(key: marketPostsKey),
        ],
      );

  Future<void> openMarketPost(String type) async {
    final published = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => Directionality(
          textDirection: SilsilaLanguage.isEnglish ? TextDirection.ltr : TextDirection.rtl,
          child: Scaffold(
            appBar: AppBar(title: Text(type == 'buy' ? 'عايز أشتري' : 'عايز أبيع')),
            body: MarketPostScreen(initialType: type, availableProducts: allProducts),
          ),
        ),
      ),
    );
    if (published == true) await marketPostsKey.currentState?.refresh();
  }

  Widget cartPage() {
    final entries = cart.entries.toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(silsilaText(silsilaText('سلة المشتريات')),
          style: TextStyle(
            fontSize: 23,
            fontWeight: FontWeight.bold,
            color: purple,
          ),
        ),
        const SizedBox(height: 12),
        if (entries.isEmpty)
          Padding(
            padding: EdgeInsets.all(40),
            child: Column(
              children: [
                Icon(Icons.shopping_cart_outlined, size: 65),
                SizedBox(height: 12),
                Text(silsilaText(silsilaText('السلة فارغة'))),
              ],
            ),
          ),
        ...entries.map((entry) {
          final product = productForCartKey(entry.key) ?? Product(entry.key, '', 0, 'وحدة', Icons.shopping_basket);
          return Card(
            color: Colors.white,
            child: ListTile(
              leading: Icon(product.icon, color: purple),
              title: Text(product.name),
              subtitle: Text(
                '${product.price.toStringAsFixed(0)} ج.م × ${entry.value}',
              ),
              trailing: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  IconButton(
                    onPressed: () => setState(() {
                      if (entry.value <= product.minQuantity) {
                        cart.remove(entry.key);
                      } else {
                        cart[entry.key] = entry.value - 1;
                      }
                    }),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text('${entry.value}'),
                  IconButton(
                    onPressed: entry.value >= CartService.maxQuantityPerProduct
                        ? null
                        : () => setState(
                              () => cart[entry.key] = entry.value + 1,
                            ),
                    tooltip: 'زيادة الكمية',
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
            ),
          );
        }),
        if (entries.isNotEmpty) ...[
          Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(silsilaText(silsilaText('الإجمالي التقديري')),
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        '${total.toStringAsFixed(2)} ج.م',
                        style: const TextStyle(
                          color: purple,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    allProducts.any((p) => p.id != null) ? 'الإجمالي تقديري وقد يتغير عند تأكيد الطلب من قاعدة البيانات.' : 'الأسعار المعروضة أمثلة توضيحية وليست أسعار مورد مؤكدة.',
                    style: TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => openPage(
                        'إتمام الطلب',
                        CheckoutScreen(
                          total: total,
                          itemCount: cart.values.fold<int>(0, (a, b) => a + b),
                          items: entries.map((entry) => <String, dynamic>{
                            'product': productForCartKey(entry.key) ?? Product(entry.key, '', 0, 'وحدة', Icons.shopping_basket),
                            'quantity': entry.value,
                          }).toList(),
                          onSuccess: () { if (mounted) setState(() { cart.clear(); cartProducts.clear(); }); },
                        ),
                      ),
                      child: Text(silsilaText(silsilaText('متابعة إتمام الطلب'))),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget morePage() => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: purple,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 28,
                  backgroundColor: Colors.white,
                  child: Icon(Icons.person, color: purple, size: 34),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.testAccountName ?? accountName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'النشاط: $activity',
                        style: const TextStyle(color: Colors.white70),
                      ),
                      Text(silsilaText(silsilaText('بنربط السوق ببعضه')),
                        style: TextStyle(color: Colors.white70),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          menuItem(
            Icons.person_outline,
            'تسجيل الدخول',
            () => openPage('تسجيل الدخول', const LoginScreen()),
          ),
          menuItem(
            Icons.person_add_alt_1,
            'تسجيل نشاط جديد',
            () => openPage('تسجيل نشاط جديد', const RegisterScreen()),
          ),
          menuItem(
            Icons.forum_outlined,
            'رسائل القصص',
            () => openPage('رسائل القصص', const StoryRepliesScreen()),
          ),
          menuItem(
            Icons.receipt_long,
            'سجل طلباتي',
            () => openPage('سجل طلباتي', const MyOrdersScreen()),
          ),
          menuItem(
            Icons.support_agent,
            'الدعم والشكاوى',
            () => openPage('الدعم والشكاوى', const SupportScreen()),
          ),
          menuItem(
            Icons.local_shipping_outlined,
            'الشحن والتوصيل',
            () => openPage('الشحن والتوصيل', const DeliveryScreen()),
          ),
          menuItem(
            Icons.account_balance_wallet_outlined,
            'رصيدي ونقاطي',
            () => openPage('رصيدي ونقاطي', const WalletOverviewScreen()),
          ),
          menuItem(
            Icons.stars_outlined,
            'نقاط الولاء وأهدافي',
            () => openPage('نقاط الولاء وأهدافي', const LoyaltyOverviewScreen()),
          ),
          menuItem(
            Icons.settings_outlined,
            'إعدادات الحساب',
            () => openPage('إعدادات الحساب', const ProfileEditorScreen()),
          ),
          menuItem(
            Icons.location_on_outlined,
            'عناويني المحفوظة',
            () => openPage('عناويني المحفوظة', const AddressBookScreen()),
          ),
          if (isApprovedSupplier)
            menuItem(
              Icons.inventory_2_outlined,
              'إدارة منتجاتي',
              () => openPage('إدارة منتجاتي', const SupplierProductsScreen()),
            ),
          if (isAdmin)
            menuItem(
              Icons.admin_panel_settings_outlined,
              'مراجعة الحسابات الجديدة',
              () => openPage('مراجعة الحسابات', const AdminApprovalsScreen()),
            ),
          if (isAdmin)
            menuItem(
              Icons.account_balance_wallet,
              'مراجعة طلبات شحن المحافظ',
              () => openPage('مراجعة شحن المحافظ', const AdminTopUpReviewScreen()),
            ),
          if (isAdmin)
            menuItem(
              Icons.local_shipping,
              'إدارة شركات الشحن',
              () => openPage('إدارة شركات الشحن', const AdminShippingCompaniesScreen()),
            ),
          if (isAdmin)
            menuItem(
              Icons.support_agent,
              'إدارة تذاكر الدعم',
              () => openPage('إدارة تذاكر الدعم', const AdminSupportTicketsScreen()),
            ),
          if (isAdmin)
            menuItem(
              Icons.category_outlined,
              'إدارة أقسام المنتجات',
              () => openPage('إدارة الأقسام', const AdminCategoriesScreen()),
            ),
          menuItem(
            Icons.logout_rounded,
            'تسجيل الخروج',
            logout,
          ),
        ],
      );

  Future<void> logout() async {
    try {
      await database?.auth.signOut();
    } catch (_) {
      // العودة إلى شاشة البداية حتى لو تعذر الاتصال بالخدمة.
    }
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: SilsilaLanguage.isEnglish ? TextDirection.ltr : TextDirection.rtl,
          child: WelcomeScreen(),
        ),
      ),
      (route) => false,
    );
  }

  Widget menuItem(IconData icon, String title, VoidCallback onTap) {
    return Card(
      color: Colors.white,
      child: ListTile(
        leading: Icon(icon, color: purple),
        title: Text(title),
        trailing: const Icon(Icons.chevron_left),
        onTap: onTap,
      ),
    );
  }
}

class SupplierDetailScreen extends StatefulWidget {
  const SupplierDetailScreen({
    super.key,
    required this.supplierId,
    required this.fallbackName,
    required this.onAddToCart,
  });
  final String supplierId;
  final String fallbackName;
  final ValueChanged<Product> onAddToCart;

  @override
  State<SupplierDetailScreen> createState() => _SupplierDetailScreenState();
}

class _SupplierDetailScreenState extends State<SupplierDetailScreen> {
  final supplierService = SupplierService();
  final productService = SupplierProductService();
  final reviewService = ReviewService();
  Map<String, dynamic>? ratingSummary;
  List<Map<String, dynamic>> reviews = [];
  Map<String, dynamic>? supplier;
  Map<String, dynamic>? details;
  List<Map<String, dynamic>> products = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    loadSupplier();
  }

  Future<void> loadSupplier() async {
    try {
      final profile = await supplierService.getSupplierById(widget.supplierId);
      final supplierDetails = await supplierService.getSupplierDetails(widget.supplierId);
      final supplierProducts = await productService.getSupplierProducts(widget.supplierId);
      Map<String, dynamic>? loadedRating;
      List<Map<String, dynamic>> loadedReviews = [];
      try {
        loadedRating = await reviewService.getSupplierRating(widget.supplierId);
        loadedReviews = await reviewService.getSupplierReviews(widget.supplierId, limit: 20);
      } catch (_) {
        // Supplier and catalog remain visible if reviews are not configured yet.
      }
      if (!mounted) return;
      setState(() {
        supplier = profile;
        details = supplierDetails;
        products = supplierProducts;
        ratingSummary = loadedRating;
        reviews = loadedReviews;
        error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => error = 'تعذر تحميل بيانات المورد ومنتجاته.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Product toProduct(Map<String, dynamic> row) {
    final rawId = row['id'];
    final id = rawId?.toString().trim();
    final rawPrice = row['price'];
    final price = rawPrice is num ? rawPrice.toDouble() : double.tryParse(rawPrice?.toString() ?? '') ?? 0;
    final rawMinimum = row['min_quantity'] ?? row['minimum_quantity'];
    final minimum = rawMinimum is num ? rawMinimum.toInt() : int.tryParse(rawMinimum?.toString() ?? '') ?? 1;
    final category = (row['category'] ?? '').toString();
    return Product(
      (row['name'] ?? '').toString(),
      category,
      price,
      (row['unit'] ?? 'كبري').toString(),
      Icons.shopping_basket,
      id: (id == null || id.isEmpty) ? null : id,
      supplierId: row['supplier_id']?.toString(),
      minQuantity: minimum < 1 ? 1 : minimum,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator(color: purple));
    final name = (supplier?['full_name'] ?? widget.fallbackName).toString();
    final rating = ratingSummary?['average'] ?? details?['rating'];
    final reviewCount = ratingSummary?['count'] ?? 0;
    final minimumInvoice = details?['minimum_invoice'];
    return RefreshIndicator(
      onRefresh: loadSupplier,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.store, size: 52, color: purple),
                const SizedBox(height: 8),
                Text(name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                Text('نوع المورد: ${details?['supplier_type'] ?? supplier?['supplier_type'] ?? 'غير محدد'}'),
                Text('النشاط: ${details?['activity_type'] ?? supplier?['activity_type'] ?? 'غير محدد'}'),
                if ((supplier?['governorate'] ?? '').toString().isNotEmpty)
                  Text('المحافظة: ${supplier?['governorate']}'),
                if (details?['description'] != null && details!['description'].toString().trim().isNotEmpty)
                  Padding(padding: const EdgeInsets.only(top: 8), child: Text(details!['description'].toString())),
                if (minimumInvoice != null) Text('الحد الأدنى للفاتورة: $minimumInvoice ج.م'),
                if (details?['minimum_items'] != null) Text('الحد الأدنى للأصناف: ${details?['minimum_items']}'),
                if (rating is num) Text('التقييم: ${rating.toStringAsFixed(1)} / 5 • ${reviewCount} تقييم'),
                Text(details?['accepts_negotiation'] == true ? 'الأسعار قابلة للتفاوض' : 'راجع سياسة الأسعار مع المورد'),
                if (details?['is_verified'] == true)
                  Padding(padding: EdgeInsets.only(top: 8), child: Chip(label: Text(silsilaText(silsilaText('مورد موثّق'))))),
              ]),
            ),
          ),
          if (error != null) Padding(padding: const EdgeInsets.all(12), child: Text(error!)),
          const SizedBox(height: 8),
          Text(silsilaText(silsilaText('منتجات المورد')), style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: purple)),
          if (products.isEmpty && error == null)
            Padding(padding: EdgeInsets.all(20), child: Text(silsilaText(silsilaText('لا توجد منتجات منشورة حاليًا.')), textAlign: TextAlign.center)),
          ...products.map((row) {
            final product = toProduct(row);
            return Card(
              color: Colors.white,
              child: ListTile(
                leading: const Icon(Icons.inventory_2_outlined, color: purple),
                title: Text(product.name),
                subtitle: Text('${product.price.toStringAsFixed(2)} ج.م / ${product.unit} • الحد الأدنى ${product.minQuantity}'),
                trailing: IconButton(
                  tooltip: 'إضافة للسلة',
                  icon: const Icon(Icons.add_shopping_cart, color: orange),
                  onPressed: product.id == null ? null : () => widget.onAddToCart(product),
                ),
              ),
            );
          }),
          const SizedBox(height: 20),
          Text(silsilaText(silsilaText('آراء العملاء')), style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: purple)),
          if (reviews.isEmpty)
            Padding(padding: EdgeInsets.all(16), child: Text(silsilaText(silsilaText('لا توجد تقييمات منشورة لهذا المورد بعد.')))),
          ...reviews.map((review) => Card(
            child: ListTile(
              leading: const Icon(Icons.star, color: orange),
              title: Text('${review['rating'] ?? 0} / 5'),
              subtitle: Text((review['comment'] ?? 'بدون تعليق').toString()),
            ),
          )),
        ],
      ),
    );
  }
}

class SupplierProductsScreen extends StatefulWidget {
  const SupplierProductsScreen({super.key});

  @override
  State<SupplierProductsScreen> createState() => _SupplierProductsScreenState();
}

class _SupplierProductsScreenState extends State<SupplierProductsScreen> {
  final ImagePicker _productPicker = ImagePicker();
  XFile? selectedProductImage;
  final service = SupplierProductService();
  List<Map<String, dynamic>> products = [];
  bool loading = true;
  String? error;
  final busyIds = <String>{};

  @override
  void initState() {
    super.initState();
    loadProducts();
  }

  Future<void> loadProducts() async {
    try {
      final userId = database?.auth.currentUser?.id;
      if (userId == null) throw StateError('يجب تسجيل الدخول أولًا.');
      final rows = await service.getSupplierProducts(userId, activeOnly: false);
      if (!mounted) return;
      setState(() { products = rows; error = null; });
    } catch (_) {
      if (!mounted) return;
      setState(() { error = 'تعذر تحميل منتجاتك. تأكد من اعتماد حساب المورد وتطبيق ترحيلات Supabase.'; });
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> addProduct() async {
    final name = TextEditingController();
    final category = TextEditingController(text: 'زيوت');
    final price = TextEditingController();
    final unit = TextEditingController(text: 'كرتونة');
    final minimum = TextEditingController(text: '1');
    final stock = TextEditingController(text: '0');
    final subcategory = TextEditingController();
    final brand = TextEditingController();
    final packageCount = TextEditingController(text: '1');
    final smallUnit = TextEditingController(text: 'علبة');
    final offerPrice = TextEditingController();
    selectedProductImage = null;
    bool trackStock = false;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(silsilaText(silsilaText('إضافة منتج جديد'))),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم المنتج')),
              TextField(controller: category, decoration: const InputDecoration(labelText: 'الفئة الرئيسية')),
              TextField(controller: subcategory, decoration: const InputDecoration(labelText: 'الفئة الفرعية')),
              TextField(controller: brand, decoration: const InputDecoration(labelText: 'الماركة / البراند')),
              TextField(controller: price, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'سعر الجملة')),
              TextField(controller: unit, decoration: const InputDecoration(labelText: 'وحدة البيع الكبرى (مثال: كرتونة)')),
              TextField(controller: packageCount, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'عدد العبوات داخل الوحدة الكبرى')),
              TextField(controller: smallUnit, decoration: const InputDecoration(labelText: 'وحدة البيع الصغرى (مثال: علبة)')),
              TextField(controller: offerPrice, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'سعر العرض (اختياري)')),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      final file = await _productPicker.pickImage(source: ImageSource.gallery, imageQuality: 88, maxWidth: 1600);
                      if (file != null) setDialogState(() => selectedProductImage = file);
                    },
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(silsilaText(silsilaText('اختيار صورة'))),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final file = await _productPicker.pickImage(source: ImageSource.camera, imageQuality: 88, maxWidth: 1600);
                      if (file != null) setDialogState(() => selectedProductImage = file);
                    },
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: Text(silsilaText(silsilaText('الكاميرا'))),
                  ),
                ],
              ),
              if (selectedProductImage != null)
                Text('الصورة المختارة: ${selectedProductImage!.name}', maxLines: 1, overflow: TextOverflow.ellipsis),
              TextField(controller: minimum, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'الحد الأدنى للكمية')),
              TextField(controller: stock, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'الكمية المتاحة')),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: trackStock,
                title: Text(silsilaText(silsilaText('تتبع المخزون ومنع البيع بعد النفاد'))),
                onChanged: (value) => setDialogState(() => trackStock = value ?? false),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(silsilaText(silsilaText('إلغاء')))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(silsilaText(silsilaText('حفظ المنتج')))),
          ],
        ),
      ),
    );
    if (accepted == true) {
      try {
        final parsedPrice = num.tryParse(price.text.trim());
        final parsedMinimum = num.tryParse(minimum.text.trim());
        final parsedStock = num.tryParse(stock.text.trim()) ?? 0;
        final parsedPackageCount = int.tryParse(packageCount.text.trim()) ?? 1;
        final parsedOfferPrice = offerPrice.text.trim().isEmpty ? null : num.tryParse(offerPrice.text.trim());
        if (parsedPrice == null || parsedMinimum == null ||
            (offerPrice.text.trim().isNotEmpty && parsedOfferPrice == null)) {
          throw ArgumentError('أدخل سعرًا وحدًا أدنى صحيحين.');
        }
        final pickedImage = selectedProductImage;
        final imageBytes = pickedImage == null ? null : await pickedImage.readAsBytes();
        if (imageBytes != null && imageBytes.length > 5 * 1024 * 1024) {
          throw ArgumentError('حجم صورة المنتج يجب ألا يتجاوز 5 ميجابايت.');
        }
        final extension = pickedImage?.name.contains('.') == true
            ? pickedImage!.name.split('.').last.toLowerCase()
            : '';
        final imageMimeType = switch (extension) {
          'png' => 'image/png',
          'webp' => 'image/webp',
          'jpg' || 'jpeg' => 'image/jpeg',
          _ => imageBytes == null ? null : '',
        };
        if (imageBytes != null && (imageMimeType == null || imageMimeType.isEmpty)) {
          throw ArgumentError('صيغة الصورة غير مدعومة. استخدم JPG أو PNG أو WEBP.');
        }
        await service.createProduct(
          name: name.text,
          category: category.text,
          price: parsedPrice,
          unit: unit.text,
          minQuantity: parsedMinimum,
          stockQuantity: parsedStock,
          trackInventory: trackStock,
          subcategory: subcategory.text,
          brand: brand.text,
          packageCount: parsedPackageCount,
          smallUnit: smallUnit.text,
          imageData: imageBytes,
          imageMimeType: imageMimeType,
          offerPrice: parsedOfferPrice,
        );
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم نشر المنتج.')))));
        await loadProducts();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إضافة المنتج: $e')));
      }
    }
    name.dispose();
    category.dispose();
    price.dispose();
    unit.dispose();
    minimum.dispose();
    stock.dispose();
    subcategory.dispose();
    brand.dispose();
    packageCount.dispose();
    smallUnit.dispose();
    offerPrice.dispose();
  }

  Future<void> deactivateProduct(Map<String, dynamic> product) async {
    final rawId = product['id'];
    final id = rawId?.toString().trim();
    if (id == null || busyIds.contains(id)) return;
    setState(() => busyIds.add(id));
    try {
      await service.deactivateProduct(id);
      await loadProducts();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إيقاف المنتج: $e')));
    } finally {
      if (mounted) setState(() => busyIds.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator(color: purple));
    return RefreshIndicator(
      onRefresh: loadProducts,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(children: [
            Expanded(child: Text(silsilaText(silsilaText('منتجاتي')), style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: purple))),
            FilledButton.icon(onPressed: addProduct, icon: const Icon(Icons.add), label: Text(silsilaText(silsilaText('إضافة')))),
          ]),
          if (error != null) Padding(padding: const EdgeInsets.all(12), child: Text(error!)),
          if (products.isEmpty && error == null) Padding(padding: EdgeInsets.all(24), child: Text(silsilaText(silsilaText('لم تنشر منتجات بعد.')), textAlign: TextAlign.center)),
          ...products.map((product) {
            final rawId = product['id'];
            final id = rawId?.toString().trim();
            final active = product['is_active'] == true || product['is_available'] == true;
            final productImageBytes = _decodeDatabaseBytea(product['image_data']);
            return Card(
              color: Colors.white,
              child: ListTile(
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 54,
                    height: 54,
                    child: productImageBytes == null
                        ? const ColoredBox(
                            color: Color(0xFFF5EFFB),
                            child: Icon(Icons.inventory_2_outlined, color: purple),
                          )
                        : Image.memory(
                            productImageBytes,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined, color: purple),
                          ),
                  ),
                ),
                title: Text((product['name'] ?? '').toString()),
                subtitle: Text('${product['category'] ?? 'بدون قسم'} • ${product['price'] ?? 0} ج.م / ${product['unit'] ?? 'كبري'}'
                    '\nالحد الأدنى: ${product['min_quantity'] ?? product['minimum_quantity'] ?? 1}'
                    '\nالمخزون: ${product['track_inventory'] == true ? product['stock_quantity'] : 'غير متتبع'}'),
                isThreeLine: true,
                trailing: IconButton(
                  tooltip: active ? 'إيقاف المنتج' : 'المنتج متوقف',
                  onPressed: active && id != null && !busyIds.contains(id) ? () => deactivateProduct(product) : null,
                  icon: Icon(active ? Icons.pause_circle_outline : Icons.check_circle_outline, color: active ? orange : Colors.grey),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class DeliveryScreen extends StatefulWidget {
  const DeliveryScreen({super.key});

  @override
  State<DeliveryScreen> createState() => _DeliveryScreenState();
}

class _DeliveryScreenState extends State<DeliveryScreen> {
  final service = DeliveryService();
  final orderIdController = TextEditingController();
  final pickupController = TextEditingController();
  final deliveryController = TextEditingController();
  final notesController = TextEditingController();
  List<Map<String, dynamic>> companies = [];
  List<Map<String, dynamic>> deliveries = [];
  String? companyId;
  bool loading = true;
  bool sending = false;
  bool isShippingCompany = false;
  String? error;

  @override
  void initState() {
    super.initState();
    loadDeliveryData();
  }

  @override
  void dispose() {
    orderIdController.dispose();
    pickupController.dispose();
    deliveryController.dispose();
    notesController.dispose();
    super.dispose();
  }

  Future<void> loadDeliveryData() async {
    try {
      final profile = await ProfileService().getMyProfile();
      if ((profile?['role'] ?? '').toString() == 'shipping_company') {
        final assigned = await service.getAssignedDeliveries();
        if (!mounted) return;
        setState(() {
          isShippingCompany = true;
          companies = [];
          deliveries = assigned;
          error = null;
        });
        return;
      }
      final loadedCompanies = await service.getShippingCompanies();
      final loadedDeliveries = await service.getMyDeliveries();
      if (!mounted) return;
      setState(() {
        companies = loadedCompanies;
        deliveries = loadedDeliveries;
        if (companyId == null && companies.isNotEmpty) {
          companyId = companies.first['id']?.toString();
        }
        error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => error = 'تعذر تحميل شركات الشحن أو الشحنات السابقة.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> updateAssignedDelivery(Map<String, dynamic> delivery, String status) async {
    final id = (delivery['id'] ?? '').toString();
    if (id.isEmpty) return;
    setState(() => sending = true);
    try {
      await service.updateDeliveryStatus(deliveryId: id, status: status);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم تحديث الشحنة إلى: $status')));
      await loadDeliveryData();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تحديث الشحنة: $e')));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> submitDelivery() async {
    final orderText = orderIdController.text.trim();
    if (int.tryParse(orderText) == null ||
        (companyId ?? '').isEmpty ||
        pickupController.text.trim().isEmpty ||
        deliveryController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('أكمل رقم الطلب وشركة الشحن وعنوانَي الاستلام والتوصيل.')))));
      return;
    }
    setState(() => sending = true);
    try {
      await service.createDelivery(
        orderId: orderText,
        shippingCompanyId: companyId!,
        pickupAddress: pickupController.text,
        deliveryAddress: deliveryController.text,
        notes: notesController.text,
      );
      if (!mounted) return;
      orderIdController.clear();
      pickupController.clear();
      deliveryController.clear();
      notesController.clear();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم إرسال طلب التوصيل.')))));
      await loadDeliveryData();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إنشاء الشحنة: $e')));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator(color: purple));
    if (isShippingCompany) {
      return RefreshIndicator(
        onRefresh: loadDeliveryData,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(silsilaText(silsilaText('الشحنات المسندة لشركتك')), style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: purple)),
            if (error != null) Padding(padding: const EdgeInsets.all(12), child: Text(error!)),
            if (deliveries.isEmpty) Padding(padding: EdgeInsets.all(24), child: Text(silsilaText(silsilaText('لا توجد شحنات مسندة حاليًا.')), textAlign: TextAlign.center)),
            ...deliveries.map((delivery) {
              final status = (delivery['status'] ?? 'pending').toString();
              final nextStatus = switch (status) {
                'pending' => 'قيد الاستلام',
                'قيد الاستلام' => 'في الطريق',
                'في الطريق' => 'تم التسليم',
                _ => null,
              };
              final isClosed = status == 'تم التسليم' || status == 'ملغي' || status == 'مُلغي';
              return Card(
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('شحنة الطلب رقم ${delivery['order_id'] ?? '-'}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                    const SizedBox(height: 6),
                    Text('الحالة: $status'),
                    Text('عنوان التوصيل: ${delivery['delivery_address'] ?? 'غير محدد'}'),
                    if ((delivery['pickup_address'] ?? '').toString().isNotEmpty)
                      Text('عنوان الاستلام: ${delivery['pickup_address']}'),
                    const SizedBox(height: 10),
                    Row(children: [
                      if (nextStatus != null)
                        Expanded(child: FilledButton(
                          onPressed: sending ? null : () => updateAssignedDelivery(delivery, nextStatus),
                          child: Text(nextStatus == 'تم التسليم' ? 'تأكيد التسليم' : 'تحديث إلى $nextStatus'),
                        )),
                      if (!isClosed && status != 'pending') ...[
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: sending ? null : () => updateAssignedDelivery(delivery, 'ملغي'),
                          child: Text(silsilaText(silsilaText('إلغاء الشحنة'))),
                        ),
                      ],
                    ]),
                  ]),
                ),
              );
            }),
          ],
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(silsilaText(silsilaText('طلب شحن وتوصيل')), style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: purple)),
        if (loading) const LinearProgressIndicator(minHeight: 2),
        if (error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(error!)),
        if (companies.isEmpty && !loading)
          Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text(silsilaText(silsilaText('لا توجد شركات شحن نشطة حاليًا.')))),
        TextField(controller: orderIdController, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'رقم الطلب')),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: companies.any((company) => company['id']?.toString() == companyId) ? companyId : null,
          decoration: const InputDecoration(labelText: 'شركة الشحن'),
          items: companies.map((company) => DropdownMenuItem<String>(
            value: company['id'].toString(),
            child: Text((company['name'] ?? 'شركة شحن').toString()),
          )).toList(),
          onChanged: companies.isEmpty ? null : (value) => setState(() => companyId = value),
        ),
        const SizedBox(height: 10),
        TextField(controller: pickupController, maxLines: 2, decoration: const InputDecoration(labelText: 'عنوان الاستلام')),
        const SizedBox(height: 10),
        TextField(controller: deliveryController, maxLines: 2, decoration: const InputDecoration(labelText: 'عنوان التوصيل')),
        const SizedBox(height: 10),
        TextField(controller: notesController, decoration: const InputDecoration(labelText: 'ملاحظات (اختياري)')),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: sending || companies.isEmpty ? null : submitDelivery,
          icon: sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.local_shipping),
          label: Text(sending ? 'جارٍ إرسال الطلب...' : 'طلب التوصيل'),
        ),
        const Divider(height: 32),
        Text(silsilaText(silsilaText('شحناتي السابقة')), style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        if (!loading && deliveries.isEmpty) Padding(padding: EdgeInsets.all(16), child: Text(silsilaText(silsilaText('لا توجد شحنات سابقة.')))),
        ...deliveries.map((delivery) => Card(
          child: ListTile(
            leading: const Icon(Icons.local_shipping_outlined, color: purple),
            title: Text('طلب رقم ${delivery['order_id'] ?? '-'}'),
            subtitle: Text((delivery['delivery_address'] ?? '').toString(), maxLines: 2, overflow: TextOverflow.ellipsis),
            trailing: Text((delivery['status'] ?? 'pending').toString()),
          ),
        )),
      ],
    );
  }
}

class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  final service = SupportService();
  final subjectController = TextEditingController();
  final messageController = TextEditingController();
  final orderIdController = TextEditingController();
  String category = 'general';
  List<Map<String, dynamic>> tickets = [];
  bool loading = true;
  bool sending = false;
  String? error;

  @override
  void initState() {
    super.initState();
    loadTickets();
  }

  @override
  void dispose() {
    subjectController.dispose();
    messageController.dispose();
    orderIdController.dispose();
    super.dispose();
  }

  Future<void> loadTickets() async {
    try {
      final rows = await service.getMyTickets();
      if (!mounted) return;
      setState(() { tickets = rows; error = null; });
    } catch (_) {
      if (!mounted) return;
      setState(() { error = 'سجّل الدخول لعرض تذاكر الدعم.'; });
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> submitTicket() async {
    if (sending) return;
    if (subjectController.text.trim().isEmpty || messageController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('أدخل عنوان الشكوى والتفاصيل.')))));
      return;
    }
    final orderText = orderIdController.text.trim();
    if (orderText.isNotEmpty && int.tryParse(orderText) == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('رقم الطلب يجب أن يكون رقمًا صحيحًا.')))));
      return;
    }
    setState(() => sending = true);
    try {
      await service.createTicket(
        subject: subjectController.text,
        message: messageController.text,
        category: category,
        orderId: orderText.isEmpty ? null : orderText,
      );
      if (!mounted) return;
      subjectController.clear();
      messageController.clear();
      orderIdController.clear();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم إرسال تذكرة الدعم.')))));
      await loadTickets();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إرسال التذكرة: $e')));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(silsilaText(silsilaText('الدعم الفني والشكاوى')), style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: purple)),
        const SizedBox(height: 12),
        TextField(controller: subjectController, decoration: const InputDecoration(labelText: 'عنوان الشكوى أو الاستفسار')),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: category,
          decoration: const InputDecoration(labelText: 'نوع التذكرة'),
          items: [
            DropdownMenuItem(value: 'general', child: Text(silsilaText(silsilaText('استفسار عام')))),
            DropdownMenuItem(value: 'orders', child: Text(silsilaText(silsilaText('الطلبات')))),
            DropdownMenuItem(value: 'payments', child: Text(silsilaText(silsilaText('الدفع والمحفظة')))),
            DropdownMenuItem(value: 'account', child: Text(silsilaText(silsilaText('الحساب والتفعيل')))),
            DropdownMenuItem(value: 'technical', child: Text(silsilaText(silsilaText('مشكلة تقنية')))),
          ],
          onChanged: (value) => setState(() => category = value ?? 'general'),
        ),
        const SizedBox(height: 10),
        TextField(controller: orderIdController, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'رقم الطلب (اختياري)')),
        const SizedBox(height: 10),
        TextField(controller: messageController, minLines: 3, maxLines: 6, decoration: const InputDecoration(labelText: 'اشرح المشكلة بالتفصيل')),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: sending ? null : submitTicket,
          icon: sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send),
          label: Text(sending ? 'جارٍ الإرسال...' : 'إرسال التذكرة'),
        ),
        const Divider(height: 32),
        Text(silsilaText(silsilaText('تذاكري السابقة')), style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        if (loading) const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator(color: purple))),
        if (error != null) Padding(padding: const EdgeInsets.all(12), child: Text(error!)),
        if (!loading && tickets.isEmpty && error == null) Padding(padding: EdgeInsets.all(16), child: Text(silsilaText(silsilaText('لا توجد تذاكر سابقة.')))),
        ...tickets.map((ticket) => Card(
          child: ListTile(
            leading: const Icon(Icons.support_agent, color: purple),
            title: Text((ticket['subject'] ?? 'تذكرة دعم').toString()),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text((ticket['message'] ?? '').toString(), maxLines: 2, overflow: TextOverflow.ellipsis),
                if ((ticket['admin_reply'] ?? '').toString().trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Text(
                      'رد سلسلة: ${ticket['admin_reply']}',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: purple, fontWeight: FontWeight.w600),
                    ),
                  ),
              ],
            ),
            trailing: Text((ticket['status'] ?? 'open').toString()),
          ),
        )),
      ],
    );
  }
}

class AdminCategoriesScreen extends StatefulWidget {
  const AdminCategoriesScreen({super.key});

  @override
  State<AdminCategoriesScreen> createState() => _AdminCategoriesScreenState();
}

class _AdminCategoriesScreenState extends State<AdminCategoriesScreen> {
  final service = CategoryService();
  List<Map<String, dynamic>> categories = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    loadCategories();
  }

  Future<void> loadCategories() async {
    try {
      final rows = await service.getCategories(activeOnly: false);
      if (!mounted) return;
      setState(() { categories = rows; error = null; });
    } catch (_) {
      if (!mounted) return;
      setState(() => error = 'هذه الشاشة للمسؤول المعتمد فقط، وتحتاج صلاحيات إدارة الأقسام.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> editCategory({Map<String, dynamic>? existing}) async {
    final name = TextEditingController(text: (existing?['name'] ?? '').toString());
    final icon = TextEditingController(text: (existing?['icon'] ?? '').toString());
    final order = TextEditingController(text: (existing?['sort_order'] ?? 0).toString());
    bool active = existing?['is_active'] != false;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'إضافة قسم' : 'تعديل القسم'),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم القسم')),
            TextField(controller: icon, decoration: const InputDecoration(labelText: 'رمز القسم (اختياري)')),
            TextField(controller: order, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'ترتيب العرض')),
            CheckboxListTile(value: active, onChanged: (value) => setDialogState(() => active = value ?? true), title: Text(silsilaText(silsilaText('قسم نشط'))), contentPadding: EdgeInsets.zero),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(silsilaText(silsilaText('إلغاء')))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(silsilaText(silsilaText('حفظ')))),
          ],
        ),
      ),
    );
    if (accepted == true) {
      try {
        final sortOrder = int.tryParse(order.text.trim()) ?? 0;
        final categoryId = existing?['id'];
        if (categoryId == null) {
          await service.createCategory(
            name: name.text,
            icon: icon.text.trim().isEmpty ? null : icon.text.trim(),
            sortOrder: sortOrder,
          );
        } else {
          await service.updateCategory(
            categoryId: categoryId is int ? categoryId : int.parse(categoryId.toString()),
            name: name.text,
            icon: icon.text.trim(),
            sortOrder: sortOrder,
            isActive: active,
          );
        }
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم حفظ القسم.')))));
        await loadCategories();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حفظ القسم: $e')));
      }
    }
    name.dispose();
    icon.dispose();
    order.dispose();
  }

  Future<void> toggleCategory(Map<String, dynamic> category) async {
    final rawId = category['id'];
    final id = rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '');
    if (id == null || id <= 0) return;
    try {
      await service.updateCategory(categoryId: id, isActive: category['is_active'] != true);
      await loadCategories();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تغيير حالة القسم: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator(color: purple));
    return RefreshIndicator(
      onRefresh: loadCategories,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          Expanded(child: Text(silsilaText(silsilaText('أقسام المنتجات')), style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: purple))),
          FilledButton.icon(onPressed: () => editCategory(), icon: const Icon(Icons.add), label: Text(silsilaText(silsilaText('إضافة')))),
        ]),
        if (error != null) Padding(padding: const EdgeInsets.all(12), child: Text(error!)),
        ...categories.map((category) {
          final active = category['is_active'] == true;
          return Card(
            child: ListTile(
              leading: Icon(Icons.category_outlined, color: active ? purple : Colors.grey),
              title: Text((category['name'] ?? '').toString()),
              subtitle: Text('ترتيب العرض: ${category['sort_order'] ?? 0} • ${active ? 'نشط' : 'متوقف'}'),
              trailing: PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'edit') editCategory(existing: category);
                  if (value == 'toggle') toggleCategory(category);
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'edit', child: Text(silsilaText(silsilaText('تعديل')))),
                  PopupMenuItem(value: 'toggle', child: Text(active ? 'إيقاف' : 'تفعيل')),
                ],
              ),
            ),
          );
        }),
      ]),
    );
  }
}

class AdminSupportTicketsScreen extends StatefulWidget {
  const AdminSupportTicketsScreen({super.key});

  @override
  State<AdminSupportTicketsScreen> createState() => _AdminSupportTicketsScreenState();
}

class _AdminSupportTicketsScreenState extends State<AdminSupportTicketsScreen> {
  final service = UserService();
  List<Map<String, dynamic>> tickets = [];
  final busyIds = <String>{};
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    loadTickets();
  }

  Future<void> loadTickets() async {
    try {
      final rows = await service.getPendingSupportTickets();
      if (!mounted) return;
      setState(() { tickets = rows; error = null; });
    } catch (_) {
      if (!mounted) return;
      setState(() => error = 'هذه الشاشة متاحة للمسؤول المعتمد فقط، وتحتاج تطبيق ترحيل الدعم.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> respond(Map<String, dynamic> ticket) async {
    final id = (ticket['id'] ?? '').toString();
    if (id.isEmpty || busyIds.contains(id)) return;
    final reply = TextEditingController(text: (ticket['admin_reply'] ?? '').toString());
    String status = 'in_progress';
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(silsilaText(silsilaText('الرد على تذكرة الدعم'))),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text((ticket['subject'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text((ticket['message'] ?? '').toString()),
            const SizedBox(height: 12),
            TextField(controller: reply, maxLines: 4, decoration: const InputDecoration(labelText: 'الرد الذي سيصل للمستخدم')),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: status,
              decoration: const InputDecoration(labelText: 'حالة التذكرة'),
              items: [
                DropdownMenuItem(value: 'open', child: Text(silsilaText(silsilaText('مفتوحة')))),
                DropdownMenuItem(value: 'in_progress', child: Text(silsilaText(silsilaText('قيد المعالجة')))),
                DropdownMenuItem(value: 'resolved', child: Text(silsilaText(silsilaText('تم الحل')))),
                DropdownMenuItem(value: 'closed', child: Text(silsilaText(silsilaText('مغلقة')))),
              ],
              onChanged: (value) => setDialogState(() => status = value ?? 'in_progress'),
            ),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(silsilaText(silsilaText('إلغاء')))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(silsilaText(silsilaText('حفظ وإرسال')))),
          ],
        ),
      ),
    );
    if (accepted == true) {
      setState(() => busyIds.add(id));
      try {
        await service.updateSupportTicket(
          ticketId: id,
          status: status,
          reply: reply.text.trim().isEmpty ? null : reply.text.trim(),
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم تحديث التذكرة وإرسال الرد.')))));
        await loadTickets();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تحديث التذكرة: $e')));
      } finally {
        if (mounted) setState(() => busyIds.remove(id));
      }
    }
    reply.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator(color: purple));
    return RefreshIndicator(
      onRefresh: loadTickets,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Text(silsilaText(silsilaText('تذاكر الدعم المفتوحة')), style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: purple)),
        if (error != null) Padding(padding: const EdgeInsets.all(12), child: Text(error!)),
        if (tickets.isEmpty && error == null) Padding(padding: EdgeInsets.all(24), child: Text(silsilaText(silsilaText('لا توجد تذاكر مفتوحة.')), textAlign: TextAlign.center)),
        ...tickets.map((ticket) {
          final id = (ticket['id'] ?? '').toString();
          final date = ticket['created_at']?.toString() ?? '';
          return Card(
            color: Colors.white,
            child: ListTile(
              leading: const Icon(Icons.support_agent, color: purple),
              title: Text((ticket['subject'] ?? 'تذكرة دعم').toString()),
              subtitle: Text([
                (ticket['full_name'] ?? 'مستخدم').toString(),
                (ticket['category'] ?? 'general').toString(),
                (ticket['status'] ?? 'open').toString(),
                if (date.isNotEmpty) date.split('T').first,
              ].join(' • ')),
              trailing: IconButton(
                onPressed: busyIds.contains(id) ? null : () => respond(ticket),
                icon: const Icon(Icons.reply, color: orange),
                tooltip: 'مراجعة والرد',
              ),
              onTap: () => respond(ticket),
            ),
          );
        }),
      ]),
    );
  }
}

class AdminShippingCompaniesScreen extends StatefulWidget {
  const AdminShippingCompaniesScreen({super.key});

  @override
  State<AdminShippingCompaniesScreen> createState() => _AdminShippingCompaniesScreenState();
}

class _AdminShippingCompaniesScreenState extends State<AdminShippingCompaniesScreen> {
  final service = DeliveryService();
  List<Map<String, dynamic>> companies = [];
  bool loading = true;
  final busyIds = <String>{};
  String? error;

  @override
  void initState() {
    super.initState();
    loadCompanies();
  }

  Future<void> loadCompanies() async {
    try {
      final rows = await service.getAllShippingCompaniesForAdmin();
      if (!mounted) return;
      setState(() { companies = rows; error = null; });
    } catch (_) {
      if (!mounted) return;
      setState(() => error = 'هذه الشاشة متاحة للمسؤول المعتمد فقط، وتحتاج تطبيق ترحيل الشحن.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> editCompany({Map<String, dynamic>? company}) async {
    final name = TextEditingController(text: (company?['name'] ?? '').toString());
    final phone = TextEditingController(text: (company?['phone'] ?? '').toString());
    final profileId = TextEditingController(text: (company?['profile_id'] ?? '').toString());
    bool active = company?['is_active'] != false;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(company == null ? 'إضافة شركة شحن' : 'تعديل شركة الشحن'),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم شركة الشحن')),
            TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'رقم الهاتف')),
            TextField(controller: profileId, decoration: const InputDecoration(labelText: 'معرّف حساب شركة الشحن (UUID اختياري)')),
            CheckboxListTile(value: active, onChanged: (value) => setDialogState(() => active = value ?? true), title: Text(silsilaText(silsilaText('شركة نشطة'))), contentPadding: EdgeInsets.zero),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(silsilaText(silsilaText('إلغاء')))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(silsilaText(silsilaText('حفظ')))),
          ],
        ),
      ),
    );
    if (accepted == true) {
      try {
        await service.saveShippingCompany(
          companyId: company?['id']?.toString(),
          profileId: profileId.text.trim().isEmpty ? null : profileId.text.trim(),
          name: name.text,
          phone: phone.text,
          isActive: active,
        );
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم حفظ شركة الشحن.')))));
        await loadCompanies();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حفظ الشركة: $e')));
      }
    }
    name.dispose();
    phone.dispose();
    profileId.dispose();
  }

  Future<void> toggleCompany(Map<String, dynamic> company) async {
    final id = (company['id'] ?? '').toString();
    if (id.isEmpty || busyIds.contains(id)) return;
    setState(() => busyIds.add(id));
    try {
      await service.saveShippingCompany(
        companyId: id,
        profileId: company['profile_id']?.toString(),
        name: (company['name'] ?? '').toString(),
        phone: company['phone']?.toString(),
        isActive: company['is_active'] != true,
      );
      await loadCompanies();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تحديث الشركة: $e')));
    } finally {
      if (mounted) setState(() => busyIds.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator(color: purple));
    return RefreshIndicator(
      onRefresh: loadCompanies,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          Expanded(child: Text(silsilaText(silsilaText('شركات الشحن')), style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: purple))),
          FilledButton.icon(onPressed: () => editCompany(), icon: const Icon(Icons.add), label: Text(silsilaText(silsilaText('إضافة')))),
        ]),
        if (error != null) Padding(padding: const EdgeInsets.all(12), child: Text(error!)),
        if (companies.isEmpty && error == null) Padding(padding: EdgeInsets.all(24), child: Text(silsilaText(silsilaText('لم تتم إضافة شركات شحن بعد.')), textAlign: TextAlign.center)),
        ...companies.map((company) {
          final active = company['is_active'] == true;
          return Card(
            color: Colors.white,
            child: ListTile(
              leading: Icon(Icons.local_shipping_outlined, color: active ? purple : Colors.grey),
              title: Text((company['name'] ?? 'شركة شحن').toString()),
              subtitle: Text([
                if ((company['phone'] ?? '').toString().isNotEmpty) company['phone'].toString(),
                if ((company['profile_id'] ?? '').toString().isNotEmpty) 'حساب مرتبط',
                active ? 'نشطة' : 'متوقفة',
              ].join(' • ')),
              trailing: PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'edit') editCompany(company: company);
                  if (value == 'toggle') toggleCompany(company);
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'edit', child: Text(silsilaText(silsilaText('تعديل')))),
                  PopupMenuItem(value: 'toggle', child: Text(active ? 'إيقاف' : 'تفعيل')),
                ],
              ),
            ),
          );
        }),
      ]),
    );
  }
}

class AdminTopUpReviewScreen extends StatefulWidget {
  const AdminTopUpReviewScreen({super.key});

  @override
  State<AdminTopUpReviewScreen> createState() => _AdminTopUpReviewScreenState();
}

class _AdminTopUpReviewScreenState extends State<AdminTopUpReviewScreen> {
  final service = UserService();
  List<Map<String, dynamic>> requests = [];
  final busyIds = <String>{};
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    loadRequests();
  }

  Future<void> loadRequests() async {
    try {
      final rows = await service.getPendingTopUps();
      if (!mounted) return;
      setState(() { requests = rows; error = null; });
    } catch (_) {
      if (!mounted) return;
      setState(() { error = 'هذه الشاشة للمسؤول المعتمد فقط، وتحتاج تطبيق ترحيل مراجعة المحافظ.'; });
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> review(Map<String, dynamic> request, bool approve) async {
    final id = (request['id'] ?? '').toString();
    if (id.isEmpty || busyIds.contains(id)) return;
    setState(() => busyIds.add(id));
    try {
      await service.reviewTopUp(
        requestId: id,
        approve: approve,
        note: approve ? 'تمت مراجعة واعتماد الشحن.' : 'تم رفض طلب الشحن بعد المراجعة.',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(approve ? 'تم اعتماد الشحن وإضافة الرصيد.' : 'تم رفض طلب الشحن.'),
      ));
      await loadRequests();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذرت مراجعة الطلب: $e')),
      );
    } finally {
      if (mounted) setState(() => busyIds.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator(color: purple));
    return RefreshIndicator(
      onRefresh: loadRequests,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(silsilaText(silsilaText('طلبات شحن المحفظة')), style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: purple)),
          const SizedBox(height: 8),
          Text(silsilaText(silsilaText('لا يُضاف أي مبلغ إلى رصيد المستخدم إلا بعد الاعتماد من الإدارة.'))),
          if (error != null) Padding(padding: const EdgeInsets.all(12), child: Text(error!)),
          if (requests.isEmpty && error == null) Padding(padding: EdgeInsets.all(24), child: Text(silsilaText(silsilaText('لا توجد طلبات شحن معلقة.')), textAlign: TextAlign.center)),
          ...requests.map((request) {
            final id = (request['id'] ?? '').toString();
            final busy = busyIds.contains(id);
            final name = (request['full_name'] ?? 'مستخدم').toString();
            final amount = request['amount'] ?? 0;
            final method = (request['payment_method'] ?? '').toString();
            final reference = (request['reference'] ?? '').toString();
            final date = request['created_at']?.toString() ?? '';
            return Card(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Text('المبلغ: $amount ج.م'),
                  Text('طريقة الدفع: $method'),
                  if (reference.isNotEmpty) Text('مرجع الدفع: $reference'),
                  if (date.isNotEmpty) Text('التاريخ: ${date.split('T').first}'),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: OutlinedButton(
                      onPressed: busy ? null : () => review(request, false),
                      child: Text(silsilaText(silsilaText('رفض الطلب'))),
                    )),
                    const SizedBox(width: 10),
                    Expanded(child: FilledButton(
                      onPressed: busy ? null : () => review(request, true),
                      child: Text(busy ? 'جارٍ الحفظ...' : 'اعتماد وإضافة الرصيد'),
                    )),
                  ]),
                ]),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class AdminApprovalsScreen extends StatefulWidget {
  const AdminApprovalsScreen({super.key});

  @override
  State<AdminApprovalsScreen> createState() => _AdminApprovalsScreenState();
}

class _AdminApprovalsScreenState extends State<AdminApprovalsScreen> {
  final service = UserService();
  final profileService = ProfileService();
  List<Map<String, dynamic>> accounts = [];
  bool loading = true;
  String? error;
  final busyIds = <String>{};

  @override
  void initState() {
    super.initState();
    loadAccounts();
  }

  Future<void> loadAccounts() async {
    setState(() { loading = true; error = null; });
    try {
      final rows = await service.getPendingAccounts();
      if (!mounted) return;
      setState(() => accounts = rows);
    } catch (_) {
      if (!mounted) return;
      setState(() { accounts = []; error = 'هذه الشاشة متاحة للمسؤول المعتمد فقط، وتحتاج تطبيق ترحيلات الإدارة.'; });
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> updateStatus(Map<String, dynamic> account, String status) async {
    final id = (account['id'] ?? '').toString();
    if (id.isEmpty || busyIds.contains(id)) return;
    setState(() => busyIds.add(id));
    try {
      await profileService.updateAccountStatus(userId: id, status: status);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(status == 'approved' ? 'تم اعتماد الحساب.' : 'تم رفض الحساب.')),
      );
      await loadAccounts();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تحديث الحساب: $e')),
      );
    } finally {
      if (mounted) setState(() => busyIds.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator(color: purple));
    return RefreshIndicator(
      onRefresh: loadAccounts,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(silsilaText(silsilaText('طلبات تفعيل الحسابات')), style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: purple)),
          if (error != null) Padding(padding: const EdgeInsets.all(16), child: Text(error!, textAlign: TextAlign.center)),
          if (accounts.isEmpty && error == null)
            Padding(padding: EdgeInsets.all(28), child: Text(silsilaText(silsilaText('لا توجد حسابات معلقة للمراجعة.')), textAlign: TextAlign.center)),
          ...accounts.map((account) {
            final id = (account['id'] ?? '').toString();
            final name = (account['full_name'] ?? 'حساب جديد').toString();
            final phone = (account['phone'] ?? 'لا يوجد رقم').toString();
            final type = (account['account_type'] ?? 'غير محدد').toString();
            final activity = (account['activity_type'] ?? 'غير محدد').toString();
            final location = [account['governorate'], account['district']]
                .where((v) => v != null && v.toString().trim().isNotEmpty)
                .join(' • ');
            final busy = busyIds.contains(id);
            return Card(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Text('نوع الحساب: $type'),
                  Text('النشاط: $activity'),
                  Text('الهاتف: $phone'),
                  if (location.isNotEmpty) Text('الموقع: $location'),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: OutlinedButton(
                      onPressed: busy ? null : () => updateStatus(account, 'rejected'),
                      child: Text(silsilaText(silsilaText('رفض'))),
                    )),
                    const SizedBox(width: 10),
                    Expanded(child: FilledButton(
                      onPressed: busy ? null : () => updateStatus(account, 'approved'),
                      child: Text(busy ? 'جارٍ الحفظ...' : 'اعتماد الحساب'),
                    )),
                  ]),
                ]),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class StoriesScreen extends StatefulWidget {
  const StoriesScreen({super.key, required this.activityType});
  final String activityType;

  @override
  State<StoriesScreen> createState() => _StoriesScreenState();
}

class _StoriesScreenState extends State<StoriesScreen> {
  Timer? _storyCountdownTimer;
  final mediaUrlController = TextEditingController();
  final captionController = TextEditingController();
  final storyService = StoryService();
  final picker = ImagePicker();
  String newStoryMediaType = 'image';
  String storyFilter = 'كل';
  int durationMinutes = 60;
  XFile? selectedMedia;
  List<Map<String, dynamic>> stories = [];
  final Set<String> viewedStoryIds = <String>{};
  final Set<String> hiddenStoryIds = <String>{};
  final Set<String> favoriteStoryOwnerIds = <String>{};
  bool loading = true;
  String? error;

  Future<void> pickStoryMedia(ImageSource source) async {
    try {
      final file = newStoryMediaType == 'video'
          ? await picker.pickVideo(source: source, maxDuration: const Duration(minutes: 60))
          : await picker.pickImage(source: source, imageQuality: 88, maxWidth: 1600);
      if (file != null && mounted) setState(() => selectedMedia = file);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر فتح الكاميرا أو المعرض: $e')),
      );
    }
  }

  Future<String> uploadStoryMedia(XFile file) async {
    final client = database;
    final user = client?.auth.currentUser;
    if (client == null || user == null) throw StateError('سجّل الدخول أولًا لنشر قصة.');
    final extension = file.name.contains('.') ? file.name.split('.').last.toLowerCase() : (newStoryMediaType == 'video' ? 'mp4' : 'jpg');
    final path = '${user.id}/${DateTime.now().millisecondsSinceEpoch}.$extension';
    await client.storage.from('stories').uploadBinary(
      path,
      await file.readAsBytes(),
      fileOptions: FileOptions(
        contentType: newStoryMediaType == 'video' ? 'video/$extension' : 'image/$extension',
        upsert: false,
      ),
    );
    return client.storage.from('stories').getPublicUrl(path);
  }

  Future<void> createStory() async {
    if (database?.auth.currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('سجّل الدخول أولًا لنشر قصة.')))));
      return;
    }
    mediaUrlController.clear();
    captionController.clear();
    selectedMedia = null;
    newStoryMediaType = 'image';
    final maximumDurationMinutes = await storyService.getMaximumDurationMinutes();
    final durationOptions = <int>[
      5, 10, 15, 30, 45, 60, 90, 120, 180, 360, 720, 1440,
    ].where((minutes) => minutes <= maximumDurationMinutes).toList();
    if (durationOptions.isEmpty) durationOptions.add(maximumDurationMinutes);
    final preferredDuration = maximumDurationMinutes >= 60 ? 60 : maximumDurationMinutes;
    if (!durationOptions.contains(preferredDuration)) {
      durationOptions.add(preferredDuration);
      durationOptions.sort();
    }
    durationMinutes = preferredDuration;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(silsilaText(silsilaText('إضافة قصة'))),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'image', label: Text(silsilaText(silsilaText('صورة'))), icon: Icon(Icons.image_outlined)),
                  ButtonSegment(value: 'video', label: Text(silsilaText(silsilaText('فيديو'))), icon: Icon(Icons.video_library_outlined)),
                  ButtonSegment(value: 'text', label: Text(silsilaText(silsilaText('نص'))), icon: Icon(Icons.text_fields)),
                ],
                selected: {newStoryMediaType},
                onSelectionChanged: (values) => setDialogState(() {
                  newStoryMediaType = values.first;
                  selectedMedia = null;
                }),
              ),
              if (newStoryMediaType != 'text') ...[
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      await pickStoryMedia(ImageSource.gallery);
                      setDialogState(() {});
                    },
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(silsilaText(silsilaText('من المعرض'))),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await pickStoryMedia(ImageSource.camera);
                      setDialogState(() {});
                    },
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: Text(silsilaText(silsilaText('الكاميرا'))),
                  ),
                ]),
                if (selectedMedia != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('تم اختيار: ${selectedMedia!.name}', maxLines: 2, overflow: TextOverflow.ellipsis),
                  ),
                TextField(
                  controller: mediaUrlController,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(labelText: 'أو رابط صورة/فيديو (اختياري)'),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: captionController,
                maxLines: 3,
                decoration: InputDecoration(labelText: newStoryMediaType == 'text' ? 'نص القصة' : 'وصف مختصر (اختياري)'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                value: durationMinutes,
                decoration: const InputDecoration(labelText: 'مدة ظهور القصة'),
                items: durationOptions.map((m) => DropdownMenuItem(value: m, child: Text('$m دقيقة'))).toList(),
                onChanged: (value) => setDialogState(() => durationMinutes = value ?? 60),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(silsilaText(silsilaText('إلغاء')))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(silsilaText(silsilaText('نشر')))),
          ],
        ),
      ),
    );
    if (accepted != true) return;
    try {
      String? url;
      if (newStoryMediaType == 'text') {
        if (captionController.text.trim().isEmpty) throw ArgumentError('اكتب نص القصة أولًا.');
      } else if (selectedMedia != null) {
        url = await uploadStoryMedia(selectedMedia!);
      } else if (mediaUrlController.text.trim().isNotEmpty) {
        url = mediaUrlController.text.trim();
      } else {
        throw ArgumentError('اختر ملفًا من المعرض أو الكاميرا أو أدخل رابطًا.');
      }
      await storyService.createStory(
        mediaUrl: url ?? '',
        mediaType: newStoryMediaType,
        caption: captionController.text,
        activityType: widget.activityType,
        duration: Duration(minutes: durationMinutes),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم نشر القصة.')))));
      await loadStories();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر نشر القصة: $e')));
    }
  }

  Future<void> _replyToStory(Map<String, dynamic> story) async {
    final recipientId = (story['user_id'] ?? '').toString();
    final storyId = (story['id'] ?? '').toString();
    if (recipientId.isEmpty || storyId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تعذر تحديد صاحب القصة.')))));
      return;
    }
    final controller = TextEditingController();
    final send = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(silsilaText(silsilaText('إرسال رسالة لصاحب القصة'))),
        content: TextField(
          controller: controller,
          maxLines: 4,
          maxLength: 2000,
          decoration: const InputDecoration(hintText: 'اكتب ردك أو رسالتك...'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(silsilaText(silsilaText('إلغاء')))),
          FilledButton.icon(onPressed: () => Navigator.pop(dialogContext, true), icon: const Icon(Icons.send), label: Text(silsilaText(silsilaText('إرسال')))),
        ],
      ),
    );
    if (send == true) {
      try {
        await storyService.sendReply(storyId: storyId, recipientId: recipientId, body: controller.text);
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم إرسال الرسالة لصاحب القصة.')))));
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إرسال الرسالة: $e')));
      }
    }
    controller.dispose();
  }

  @override
  void initState() {
    super.initState();
    loadStories();
    _storyCountdownTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> loadStories() async {
    setState(() { loading = true; error = null; });
    try {
      final rows = await storyService.getActiveStories(activityType: widget.activityType);
      Set<String> viewed = <String>{};
      Set<String> hidden = <String>{};
      Set<String> favorites = <String>{};
      try { viewed = await storyService.getViewedStoryIds(); } catch (_) {}
      try { hidden = await storyService.getHiddenStoryIds(); } catch (_) {}
      try { favorites = await storyService.getFavoriteStoryOwnerIds(); } catch (_) {}
      if (!mounted) return;
      setState(() {
        stories = rows;
        viewedStoryIds..clear()..addAll(viewed);
        hiddenStoryIds..clear()..addAll(hidden);
        favoriteStoryOwnerIds..clear()..addAll(favorites);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() { stories = []; error = 'تعذر تحميل القصص حاليًا.'; });
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  void dispose() {
    _storyCountdownTimer?.cancel();
    mediaUrlController.dispose();
    captionController.dispose();
    super.dispose();
  }

  Future<void> _markViewed(String storyId) async {
    if (storyId.isEmpty) return;
    try {
      await storyService.markStoryViewed(storyId);
      if (mounted) setState(() => viewedStoryIds.add(storyId));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تسجيل مشاهدة القصة: $e')),
      );
    }
  }

  Future<void> _openStoryGroup(List<Map<String, dynamic>> group, int initialIndex) async {
    if (group.isEmpty) return;
    var current = initialIndex.clamp(0, group.length - 1);
    await _markViewed((group[current]['id'] ?? '').toString());
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, updateDialog) {
          final active = group[current];
          return Dialog.fullscreen(
            backgroundColor: Colors.black,
            child: SafeArea(
              child: Column(
                children: [
                  Row(children: [
                    IconButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      icon: const Icon(Icons.close, color: Colors.white),
                    ),
                    Expanded(child: Text(
                      (active['display_name'] ?? active['full_name'] ?? 'مستخدم سلسلة').toString(),
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                    )),
                    Text('${current + 1}/${group.length}',
                      style: const TextStyle(color: Colors.white70)),
                    const SizedBox(width: 14),
                  ]),
                  Expanded(
                    child: PageView.builder(
                      controller: PageController(initialPage: current),
                      itemCount: group.length,
                      onPageChanged: (index) {
                        current = index;
                        updateDialog(() {});
                        _markViewed((group[index]['id'] ?? '').toString());
                      },
                      itemBuilder: (context, index) {
                        final item = group[index];
                        final type = (item['media_type'] ?? 'image').toString();
                        final url = (item['media_url'] ?? '').toString();
                        final text = (item['caption'] ?? '').toString();
                        Widget media;
                        if (type == 'video' && url.isNotEmpty) {
                          media = Center(child: StoryVideoPlayer(url: url));
                        } else if (type == 'text') {
                          media = Center(child: Padding(
                            padding: const EdgeInsets.all(28),
                            child: Text(text, textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.w600)),
                          ));
                        } else if (url.isNotEmpty) {
                          media = InteractiveViewer(
                            child: Center(child: Image.network(url, fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, color: Colors.white, size: 60))),
                          );
                        } else {
                          media = const Center(child: Icon(Icons.image_outlined, color: Colors.white, size: 60));
                        }
                        return Stack(
                          children: [
                            Positioned.fill(child: media),
                            if (text.isNotEmpty && type != 'text')
                              Positioned(left: 16, right: 16, bottom: 22,
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(12)),
                                  child: Text(text, style: const TextStyle(color: Colors.white), textAlign: TextAlign.center),
                                )),
                          ],
                        );
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 20),
                    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      IconButton(
                        tooltip: 'القصة السابقة',
                        onPressed: current > 0 ? () => updateDialog(() => current--) : null,
                        icon: const Icon(Icons.chevron_left, color: Colors.white, size: 30),
                      ),
                      const Expanded(
                        child: Text('اضغط للتنقل بين الحالات', textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white70, fontSize: 11)),
                      ),
                      if ((active['user_id'] ?? '').toString() !=
                          (Supabase.instance.client.auth.currentUser?.id ?? ''))
                        IconButton(
                          tooltip: 'إرسال رد لصاحب القصة',
                          onPressed: () => _replyToStory(active),
                          icon: const Icon(Icons.reply_rounded, color: Colors.white),
                        ),
                      IconButton(
                        tooltip: 'إخفاء هذه القصة',
                        onPressed: () async {
                          final hidden = await _hideStory((active['id'] ?? '').toString());
                          if (hidden && dialogContext.mounted) Navigator.pop(dialogContext);
                        },
                        icon: const Icon(Icons.visibility_off_outlined, color: Colors.white),
                      ),
                      IconButton(
                        tooltip: 'القصة التالية',
                        onPressed: current < group.length - 1 ? () => updateDialog(() => current++) : null,
                        icon: const Icon(Icons.chevron_right, color: Colors.white, size: 30),
                      ),
                    ]),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _markStoryGroupViewed(List<Map<String, dynamic>> items) async {
    for (final item in items) {
      final id = (item['id'] ?? '').toString();
      if (id.isNotEmpty && !viewedStoryIds.contains(id)) {
        await _markViewed(id);
      }
    }
  }

  Future<bool> _hideStory(String id) async {
    if (id.isEmpty) return false;
    try {
      await storyService.hideStoryForMe(id);
      if (mounted) setState(() => hiddenStoryIds.add(id));
      return true;
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إخفاء القصة: $e')));
      return false;
    }
  }

  Future<void> _hideStoryGroup(List<Map<String, dynamic>> items) async {
    try {
      for (final item in items) {
        final id = (item['id'] ?? '').toString();
        if (id.isNotEmpty) await storyService.hideStoryForMe(id);
      }
      if (mounted) setState(() {
        hiddenStoryIds.addAll(items.map((item) => (item['id'] ?? '').toString()));
      });
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر إخفاء قصص هذا الحساب: $e')),
      );
    }
  }

  Future<void> _toggleFavoriteOwner(String ownerId) async {
    final next = !favoriteStoryOwnerIds.contains(ownerId);
    try {
      await storyService.setFavoriteStoryOwner(ownerId, next);
      if (mounted) setState(() {
        if (next) { favoriteStoryOwnerIds.add(ownerId); } else { favoriteStoryOwnerIds.remove(ownerId); }
      });
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تحديث المفضلة: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator(color: purple));
    final filtered = stories.where((story) {
      if (hiddenStoryIds.contains((story['id'] ?? '').toString())) return false;
      final role = (story['user_role'] ?? story['role'] ?? '').toString().toLowerCase();
      if (storyFilter == 'موردون') return role == 'supplier' || role == 'مورد';
      if (storyFilter == 'عملاء') return role == 'customer' || role == 'client' || role == 'عميل';
      if (storyFilter == 'شركات شحن') return role == 'shipping_company' || role == 'شركة شحن';
      return true;
    }).toList();

    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final story in filtered) {
      final owner = (story['user_id'] ?? '').toString();
      if (owner.isEmpty) continue;
      grouped.putIfAbsent(owner, () => <Map<String, dynamic>>[]).add(story);
    }
    final groups = grouped.entries.toList()
      ..sort((a, b) {
        final af = favoriteStoryOwnerIds.contains(a.key);
        final bf = favoriteStoryOwnerIds.contains(b.key);
        if (af != bf) return af ? -1 : 1;
        final au = a.value.any((s) => !viewedStoryIds.contains((s['id'] ?? '').toString()));
        final bu = b.value.any((s) => !viewedStoryIds.contains((s['id'] ?? '').toString()));
        if (au != bu) return au ? -1 : 1;
        return (b.value.first['created_at'] ?? '').toString().compareTo((a.value.first['created_at'] ?? '').toString());
      });

    return RefreshIndicator(
      onRefresh: loadStories,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(children: [
            Expanded(child: Text(silsilaText('القصص'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: purple))),
            IconButton(tooltip: 'سجل القصص', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MyStoryHistoryScreen())), icon: const Icon(Icons.history, color: purple)),
            FilledButton.icon(onPressed: createStory, icon: const Icon(Icons.add), label: Text(silsilaText('إضافة قصة'))),
          ]),
          const SizedBox(height: 10),
          Row(
            children: ['كل', 'موردون', 'عملاء', 'شركات شحن'].map((filter) => Expanded(
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 2),
                child: ChoiceChip(
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
                  padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 0),
                  label: SizedBox(
                    width: double.infinity,
                    child: Text(
                      filter,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.visible,
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ),
                  selected: storyFilter == filter,
                  selectedColor: purple,
                  labelStyle: TextStyle(color: storyFilter == filter ? Colors.white : purple),
                  onSelected: (_) => setState(() => storyFilter = filter),
                ),
              ),
            )).toList(),
          ),
          const SizedBox(height: 8),
          Text(silsilaText('تختفي القصة تلقائيًا عند انتهاء مدتها.')),
          if (error != null) Padding(padding: const EdgeInsets.all(16), child: Text(error!, textAlign: TextAlign.center)),
          if (groups.isEmpty && error == null)
            Padding(padding: const EdgeInsets.all(28), child: Text(silsilaText('لا توجد قصص نشطة حاليًا.'), textAlign: TextAlign.center)),
          if (groups.isNotEmpty)
            Column(
              children: groups.map((entry) {
                final owner = entry.key;
                final items = entry.value;
                final first = items.first;
                final allSeen = items.every((s) => viewedStoryIds.contains((s['id'] ?? '').toString()));
                final avatar = (first['avatar_url'] ?? '').toString();
                final name = (first['display_name'] ?? first['full_name'] ?? 'مستخدم سلسلة').toString();
                final latestCaption = (first['caption'] ?? '').toString().trim();
                final subtitle = latestCaption.isNotEmpty
                    ? latestCaption
                    : items.length > 1
                        ? '${items.length} قصص نشطة'
                        : (first['media_type'] == 'video' ? 'فيديو' : first['media_type'] == 'text' ? 'قصة نصية' : 'صورة');
                return Column(
                  children: [
                    InkWell(
                      onTap: () => _openStoryGroup(items, 0),
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
                        child: Row(
                          children: [
                            Stack(clipBehavior: Clip.none, children: [
                              CustomPaint(
                                painter: _StoryRingPainter(segmentCount: items.length, viewed: allSeen),
                                child: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: CircleAvatar(
                                    radius: 27,
                                    backgroundColor: orange.withValues(alpha: .16),
                                    backgroundImage: avatar.isNotEmpty ? NetworkImage(avatar) : null,
                                    child: avatar.isEmpty ? const Icon(Icons.person_outline, color: purple, size: 27) : null,
                                  ),
                                ),
                              ),
                              Positioned(
                                top: -4, right: -5,
                                child: Material(
                                  color: Colors.white, shape: const CircleBorder(),
                                  child: InkWell(
                                    customBorder: const CircleBorder(),
                                    onTap: () => _hideStoryGroup(items),
                                    child: const Padding(padding: EdgeInsets.all(3), child: Icon(Icons.close, color: Colors.red, size: 14)),
                                  ),
                                ),
                              ),
                            ]),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 3),
                                  Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'تحديد كل القصص كمقروءة',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _markStoryGroupViewed(items),
                              icon: const Icon(Icons.done, size: 19, color: Colors.grey),
                            ),
                            IconButton(
                              tooltip: 'إضافة للمفضلة',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _toggleFavoriteOwner(owner),
                              icon: Icon(
                                favoriteStoryOwnerIds.contains(owner) ? Icons.star : Icons.star_border,
                                size: 19,
                                color: favoriteStoryOwnerIds.contains(owner) ? orange : Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 1, indent: 72),
                  ],
                );
              }).toList(),
            ),
          const SizedBox(height: 8),
          Text(silsilaText('اضغط على صورة صاحب القصة لفتح الحالات. علامة الصح تجعل القصة مقروءة، وX تخفيها لديك فقط.')),
        ],
      ),
    );
  }
}

class _StoryRingPainter extends CustomPainter {
  const _StoryRingPainter({required this.segmentCount, required this.viewed});
  final int segmentCount;
  final bool viewed;

  @override
  void paint(Canvas canvas, Size size) {
    final count = segmentCount.clamp(1, 30);
    final rect = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..color = viewed ? Colors.grey.shade400 : orange;
    const full = 6.283185307179586;
    const gap = .10;
    for (var i = 0; i < count; i++) {
      canvas.drawArc(rect.deflate(1.6), -1.5707963267948966 + i * full / count,
        full / count - gap, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _StoryRingPainter oldDelegate) =>
      oldDelegate.segmentCount != segmentCount || oldDelegate.viewed != viewed;
}


class MyStoryHistoryScreen extends StatefulWidget {
  const MyStoryHistoryScreen({super.key});
  @override State<MyStoryHistoryScreen> createState()=>_MyStoryHistoryScreenState();
}
class _MyStoryHistoryScreenState extends State<MyStoryHistoryScreen>{
  final _service=StoryService(); late Future<List<Map<String,dynamic>>> _future;
  @override void initState(){super.initState();_future=_service.getMyStoryHistory();}
  Future<void> _reload()async{final f=_service.getMyStoryHistory();setState(()=>_future=f);try{await f;}catch(_){}}
  Future<void> _edit(Map<String,dynamic> story)async{
    final caption=TextEditingController(text:(story['caption']??'').toString());
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('تعديل القصة'),content:TextField(controller:caption,maxLength:300,decoration:const InputDecoration(labelText:'النص أو الوصف')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('حفظ'))]));
    if(ok!=true){caption.dispose();return;}
    try{await _service.updateStory(storyId:story['id'].toString(),caption:caption.text);await _reload();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر تعديل القصة: '+e.toString())));}caption.dispose();
  }
  Future<void> _republish(Map<String,dynamic> story)async{
    try{await _service.republishStory(story['id'].toString(),durationMinutes:60);await _reload();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر إعادة نشر القصة: '+e.toString())));}
  }
  Future<void> _delete(Map<String,dynamic> story)async{
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('حذف القصة'),content:const Text('هل تريد حذف القصة نهائيًا؟'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('حذف'))]));
    if(ok!=true)return;try{await _service.deleteStory(story['id'].toString());await _reload();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر حذف القصة: '+e.toString())));}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('سجل القصص وإدارتها'),backgroundColor:purple,foregroundColor:Colors.white,actions:[IconButton(onPressed:_reload,icon:const Icon(Icons.refresh))]),body:FutureBuilder<List<Map<String,dynamic>>>(future:_future,builder:(context,s){
    if(s.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
    if(s.hasError)return Center(child:Text('تعذر تحميل سجل القصص: '+s.error.toString()));
    final rows=s.data??[];if(rows.isEmpty)return const Center(child:Text('لا توجد قصص محفوظة.'));
    return ListView.builder(itemCount:rows.length,padding:const EdgeInsets.all(12),itemBuilder:(context,i){final story=rows[i];final expired=DateTime.tryParse((story['expires_at']??'').toString())?.isBefore(DateTime.now())??true;return Card(child:ListTile(title:Text((story['caption']??story['media_type']??'قصة').toString()),subtitle:Text(expired?'منتهية — محفوظة في السجل':'نشطة'),trailing:Wrap(spacing:0,children:[IconButton(onPressed:()=>_edit(story),icon:const Icon(Icons.edit_outlined)),IconButton(onPressed:()=>_republish(story),icon:const Icon(Icons.replay,color:purple)),IconButton(onPressed:()=>_delete(story),icon:const Icon(Icons.delete_outline,color:Colors.red))])));});
  }));
}

class StoryRepliesScreen extends StatefulWidget {
  const StoryRepliesScreen({super.key});

  @override
  State<StoryRepliesScreen> createState() => _StoryRepliesScreenState();
}

class _StoryRepliesScreenState extends State<StoryRepliesScreen> {
  final StoryService _service = StoryService();
  List<Map<String, dynamic>> _messages = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final messages = await _service.getMyReplies();
      if (!mounted) return;
      setState(() => _messages = messages);
    } catch (e) {
      if (!mounted) return;
      setState(() { _messages = []; _error = 'تعذر تحميل الرسائل. تأكد من تسجيل الدخول: $e'; });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final userId = database?.auth.currentUser?.id;
    if (_loading) return const Center(child: CircularProgressIndicator(color: purple));
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(silsilaText(silsilaText('رسائل القصص')), style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: purple)),
          if (_error != null) Padding(padding: const EdgeInsets.all(16), child: Text(_error!, textAlign: TextAlign.center)),
          if (_messages.isEmpty && _error == null)
            Padding(padding: EdgeInsets.all(24), child: Text(silsilaText(silsilaText('لا توجد رسائل حتى الآن.')), textAlign: TextAlign.center)),
          ..._messages.map((message) {
            final incoming = message['recipient_id']?.toString() == userId;
            final created = DateTime.tryParse((message['created_at'] ?? '').toString());
            return Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: (incoming ? orange : purple).withValues(alpha: .12),
                  child: Icon(incoming ? Icons.mark_email_unread_outlined : Icons.send_outlined, color: incoming ? orange : purple),
                ),
                title: Text(incoming ? 'رسالة واردة' : 'رسالتك المرسلة', style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text((message['body'] ?? '').toString()),
                isThreeLine: true,
                trailing: Text(created == null ? '' : created.toLocal().toString().substring(0, 16), style: const TextStyle(fontSize: 10)),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class StoryVideoPlayer extends StatefulWidget {
  const StoryVideoPlayer({super.key, required this.url});
  final String url;

  @override
  State<StoryVideoPlayer> createState() => _StoryVideoPlayerState();
}

class _StoryVideoPlayerState extends State<StoryVideoPlayer> {
  late final VideoPlayerController _controller;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url))
      ..initialize().then((_) {
        if (mounted) setState(() {});
      }).catchError((_) {
        if (mounted) setState(() => _failed = true);
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return const SizedBox(height: 170, child: Center(child: Icon(Icons.video_file_outlined, size: 48, color: purple)));
    }
    if (!_controller.value.isInitialized) {
      return const SizedBox(height: 170, child: Center(child: CircularProgressIndicator(color: purple)));
    }
    return AspectRatio(
      aspectRatio: _controller.value.aspectRatio > 0 ? _controller.value.aspectRatio : 16 / 9,
      child: Stack(
        alignment: Alignment.center,
        children: [
          VideoPlayer(_controller),
          IconButton.filled(
            style: IconButton.styleFrom(backgroundColor: Colors.black54, foregroundColor: Colors.white),
            iconSize: 42,
            onPressed: () => setState(() {
              if (_controller.value.isPlaying) {
                _controller.pause();
              } else {
                _controller.play();
              }
            }),
            icon: Icon(_controller.value.isPlaying ? Icons.pause_circle_filled : Icons.play_circle_fill),
          ),
        ],
      ),
    );
  }
}

class OffersScreen extends StatefulWidget {
  const OffersScreen({super.key, required this.activityType, required this.canManage, this.availableProducts = const <Product>[]});
  final String activityType;
  final bool canManage;
  final List<Product> availableProducts;

  @override
  State<OffersScreen> createState() => _OffersScreenState();
}

class _OffersScreenState extends State<OffersScreen> {
  final service = OfferService();
  final supplierService = SupplierOfferService();
  final Set<String> selectedProductIds = <String>{};
  final Map<String, TextEditingController> offerPrices = <String, TextEditingController>{};
  final Map<String, TextEditingController> minimumQuantities = <String, TextEditingController>{};
  final Map<int, Future<List<Map<String, dynamic>>>> _offerItemsCache = {};

  @override
  void dispose() {
    for (final controller in offerPrices.values) {
      controller.dispose();
    }
    for (final controller in minimumQuantities.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<String> _uploadSupplierOfferImage(XFile file) async {
    final client = database;
    final user = client?.auth.currentUser;
    if (client == null || user == null) throw StateError('سجّل الدخول أولًا لإرفاق صورة العرض.');
    final extension = file.name.contains('.') ? file.name.split('.').last.toLowerCase() : 'jpg';
    const allowed = {'jpg', 'jpeg', 'png', 'webp'};
    if (!allowed.contains(extension)) throw ArgumentError('صيغة الصورة يجب أن تكون JPG أو PNG أو WEBP.');
    final path = '${user.id}/${DateTime.now().millisecondsSinceEpoch}.$extension';
    final mime = extension == 'png' ? 'image/png' : extension == 'webp' ? 'image/webp' : 'image/jpeg';
    final bytes = await file.readAsBytes();
    if (bytes.length > 5 * 1024 * 1024) throw ArgumentError('حجم صورة العرض يجب ألا يتجاوز 5 ميجابايت.');
    await client.storage.from('supplier-offers').uploadBinary(path, bytes,
      fileOptions: FileOptions(contentType: mime, upsert: false));
    return client.storage.from('supplier-offers').getPublicUrl(path);
  }

  Future<void> createOffer() async {
    selectedProductIds.clear();
    for (final controller in offerPrices.values) { controller.dispose(); }
    offerPrices.clear();
    for (final controller in minimumQuantities.values) { controller.dispose(); }
    minimumQuantities.clear();
    final title = TextEditingController();
    final description = TextEditingController();
    final discount = TextEditingController();
    final imagePicker = ImagePicker();
    XFile? selectedImage;
    bool showProducts = true;
    final selectedGeoIds = <String>{};
    final selectedCustomerTypes = <String>{};
    final allowedCustomerTypes = <String>{};
    String magazineColor = '#FFA015';
    int durationDays = 7;
    DateTime scheduledStart = DateTime.now().add(const Duration(hours: 1));
    bool scheduleLater = false;
    final db = database;
    final userId = db?.auth.currentUser?.id ?? '';
    // Keep legacy supplier listings, then add the supplier's own ERP items.
    // ERP item IDs are stored in offer_items.erp_item_id, never in the
    // unrelated public.products foreign key.
    final offerableProducts = widget.availableProducts
        .where((product) => product.id != null && product.supplierId == userId)
        .toList();
    final erpItemIdByCartKey = <String,String>{};
    final offerItemCategoryByCartKey = <String,String>{};
    final offerItemCategories = <Map<String,dynamic>>[];
    var activityCode = widget.activityType.trim();
    if (db != null && userId.isNotEmpty) {
      try {
        String? companyId;
        try {
          final member = await db.from('erp_company_members')
              .select('company_id').eq('user_id', userId).eq('is_active', true)
              .limit(1).maybeSingle();
          companyId = member?['company_id']?.toString();
        } catch (_) {}
        if (companyId == null || companyId.isEmpty) {
          try {
            final erpUser = await db.from('erp_users')
                .select('company_id').eq('auth_user_id', userId).eq('is_active', true)
                .limit(1).maybeSingle();
            companyId = erpUser?['company_id']?.toString();
          } catch (_) {}
        }
        if (companyId != null && companyId.isNotEmpty) {
          try {
            final activityRow = await db.from('activity_types')
                .select('code').eq('name', widget.activityType).eq('is_active', true).maybeSingle();
            final resolvedCode = (activityRow?['code'] ?? '').toString().trim();
            if (resolvedCode.isNotEmpty) activityCode = resolvedCode;
          } catch (_) {}
          final categoryResult = await db.from('erp_item_categories')
              .select('id,parent_id,category_name,category_code,activity_code')
              .eq('company_id', companyId).eq('is_active', true).eq('show_in_app', true)
              .order('category_code').limit(3000);
          final categories = categoryResult.whereType<Map>()
              .map((row) => Map<String,dynamic>.from(row)).toList();
          offerItemCategories.addAll(categories);
          final categoriesById = <String,Map<String,dynamic>>{
            for (final row in categories) (row['id'] ?? '').toString(): row,
          };
          final allowedItemCategoryIds = categories.where((row) {
            final code = (row['activity_code'] ?? '').toString().trim();
            return code.isEmpty || activityCode.isEmpty || code == activityCode;
          }).map((row)=>(row['id']??'').toString()).toSet();
          const pageSize = 500;
          var offset = 0;
          while (true) {
            final page = await db.from('erp_items')
                .select('id,category_id,brand_name,item_code,item_name,base_unit,sale_price,image_url,image_data,image_mime_type')
                .eq('company_id', companyId).eq('is_active', true).eq('show_in_app', true)
                .order('item_code').range(offset, offset + pageSize - 1);
            for (final raw in page.whereType<Map>()) {
              final item = Map<String,dynamic>.from(raw);
              final categoryId = (item['category_id'] ?? '').toString();
              final category = categoriesById[categoryId];
              if (category == null || !allowedItemCategoryIds.contains(categoryId)) continue;
              final path = <Map<String,dynamic>>[];
              Map<String,dynamic>? current = category;
              final seen = <String>{};
              while (current != null && path.length < 6) {
                final currentId = (current['id'] ?? '').toString();
                if (!seen.add(currentId)) break;
                path.insert(0, current);
                final parentId = (current['parent_id'] ?? '').toString();
                current = parentId.isEmpty ? null : categoriesById[parentId];
              }
              final rootName = (path.isEmpty ? category['category_name'] : path.first['category_name']).toString();
              final subcategoryName = path.length > 1 ? (path[1]['category_name'] ?? '').toString() : '';
              final itemId = (item['id'] ?? '').toString();
              if (itemId.isEmpty) continue;
              final product = Product(
                (item['item_name'] ?? '').toString(),
                rootName,
                (item['sale_price'] as num?)?.toDouble() ?? 0,
                (item['base_unit'] ?? 'وحدة').toString(),
                Icons.inventory_2_outlined,
                id: 'erp:$itemId',
                supplierId: userId,
                minQuantity: 1,
                imageUrl: (item['image_url'] ?? '').toString().trim().isEmpty ? null : item['image_url'].toString(),
                imageBytes: _decodeDatabaseBytea(item['image_data']),
                subcategory: subcategoryName.isEmpty ? null : subcategoryName,
                brand: (item['brand_name'] ?? '').toString(),
              );
              offerableProducts.add(product);
              erpItemIdByCartKey[product.cartKey] = itemId;
              offerItemCategoryByCartKey[product.cartKey] = categoryId;
            }
            if (page.length < pageSize) break;
            offset += pageSize;
          }
          final retainedCategoryIds = <String>{};
          for (final categoryId in offerItemCategoryByCartKey.values) {
            Map<String,dynamic>? current = categoriesById[categoryId];
            final visited = <String>{};
            while (current != null) {
              final currentId = (current['id'] ?? '').toString();
              if (!visited.add(currentId)) break;
              retainedCategoryIds.add(currentId);
              final parentId = (current['parent_id'] ?? '').toString();
              current = parentId.isEmpty || parentId == 'null' ? null : categoriesById[parentId];
            }
          }
          offerItemCategories.removeWhere((row)=>
            !retainedCategoryIds.contains((row['id']??'').toString()));
        }
      } catch (_) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تحميل أصناف ERP الخاصة بالمورد. راجع صلاحية الشركة وإتاحة الأصناف للتطبيق.')),
        );
      }
    }
    List<Map<String,dynamic>> geoRows = [];
    List<Map<String,dynamic>> countRows = [];
    List<Map<String,dynamic>> categoryRows = [];
    if (db != null) {
      try {
        final activityRow = await db.from('activity_types')
            .select('code').eq('name', widget.activityType).maybeSingle();
        if (activityRow != null && (activityRow['code'] ?? '').toString().isNotEmpty) {
          activityCode = activityRow['code'].toString();
        }
        final geoPages = <Map<String,dynamic>>[];
        var geoOffset = 0;
        while (true) {
          final page = await db.rpc('get_offer_geo_tree', params: {
            'p_offset': geoOffset,
            'p_limit': 1000,
          });
          final pageRows = (page as List).whereType<Map>()
              .map((e) => Map<String,dynamic>.from(e)).toList();
          geoPages.addAll(pageRows);
          if (pageRows.length < 1000) break;
          geoOffset += 1000;
        }
        final values = await Future.wait<dynamic>([
          db.rpc('get_offer_geo_customer_counts'),
          db.rpc('get_activity_customer_categories', params: {'p_activity_type': activityCode}),
        ]);
        geoRows = geoPages;
        countRows = (values[0] as List).whereType<Map>().map((e) => Map<String,dynamic>.from(e)).toList();
        categoryRows = (values[1] as List).whereType<Map>().map((e) => Map<String,dynamic>.from(e)).toList();
        if (userId.isNotEmpty && activityCode.isNotEmpty) {
          final settings = await db.from('supplier_offer_customer_categories')
              .select('customer_category,is_active')
              .eq('supplier_id', userId).eq('activity_type', activityCode);
          allowedCustomerTypes.addAll((settings as List).whereType<Map>()
              .where((e) => e['is_active'] == true)
              .map((e) => (e['customer_category'] ?? '').toString()).where((e) => e.isNotEmpty));
        }
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تحميل بيانات الاستهداف: $e')));
      }
    }
    final geoById = <String,Map<String,dynamic>>{
      for (final row in geoRows) (row['id'] ?? '').toString(): row,
    };
    final childrenByParent = <String,List<Map<String,dynamic>>>{};
    for (final row in geoRows) {
      childrenByParent.putIfAbsent((row['parent_id'] ?? '').toString(), () => []).add(row);
    }
    Set<String> descendants(String id) {
      final result = <String>{id};
      for (final child in childrenByParent[id] ?? const <Map<String,dynamic>>[]) {
        result.addAll(descendants((child['id'] ?? '').toString()));
      }
      return result;
    }
    Map<String,String> pathOf(Map<String,dynamic> row) {
      final path = <String,String>{};
      Map<String,dynamic>? current = row;
      while (current != null) {
        path[(current['level'] ?? '').toString()] = (current['name_ar'] ?? '').toString();
        final parent = (current['parent_id'] ?? '').toString();
        current = parent.isEmpty ? null : geoById[parent];
      }
      return path;
    }
    final countsByGovernorate = <String,int>{};
    final countsByDistrict = <String,int>{};
    final countsByArea = <String,int>{};
    for (final row in countRows) {
      final governorate = (row['governorate'] ?? '').toString();
      final district = (row['district'] ?? '').toString();
      final area = (row['area'] ?? '').toString();
      final count = (row['customer_count'] as num?)?.toInt() ?? 0;
      if (governorate.isEmpty) continue;
      countsByGovernorate.update(governorate, (value) => value + count, ifAbsent: () => count);
      if (district.isNotEmpty) {
        final key = '${governorate}::${district}';
        countsByDistrict.update(key, (value) => value + count, ifAbsent: () => count);
        if (area.isNotEmpty) {
          final areaKey = '${governorate}::${district}::${area}';
          countsByArea.update(areaKey, (value) => value + count, ifAbsent: () => count);
        }
      }
    }
    int countFor(Map<String,dynamic> row) {
      final path = pathOf(row);
      final level = (row['level'] ?? '').toString();
      final governorate = path['governorate'] ?? '';
      final district = path['district'] ?? '';
      final area = path['area'] ?? '';
      if (level == 'governorate') return countsByGovernorate[governorate] ?? 0;
      if (level == 'district') return countsByDistrict['${governorate}::${district}'] ?? 0;
      return countsByArea['${governorate}::${district}::${area}'] ?? 0;
    }
    Widget geoNode(Map<String,dynamic> row, void Function(void Function()) refresh) {
      final id = (row['id'] ?? '').toString();
      final children = childrenByParent[id] ?? const <Map<String,dynamic>>[];
      return ExpansionTile(
        key: PageStorageKey<String>('offer-geo-$id'),
        tilePadding: const EdgeInsetsDirectional.only(start: 4, end: 8),
        leading: Checkbox(
          shape: const CircleBorder(),
          value: selectedGeoIds.contains(id),
          onChanged: (value) => refresh(() {
            final ids = descendants(id);
            if (value == true) { selectedGeoIds.addAll(ids); } else { selectedGeoIds.removeAll(ids); }
          }),
        ),
        title: Row(children: [
          Expanded(child: Text((row['name_ar'] ?? '').toString(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
          Text(countFor(row).toString(), style: const TextStyle(fontSize: 11, color: purple, fontWeight: FontWeight.w700)),
        ]),
        children: children.map((child) => geoNode(child, refresh)).toList(),
      );
    }
    Future<void> manageAllowedCategories(void Function(void Function()) refresh) async {
      if (db == null || userId.isEmpty || activityCode.isEmpty) return;
      final draft = Set<String>.from(allowedCustomerTypes);
      final names = categoryRows.map((r) => (r['customer_category'] ?? '').toString())
          .where((e) => e.isNotEmpty).toSet().toList()..sort();
      if (names.isEmpty) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('أضف فئات العملاء أولًا من بيانات أساسية > عملاء النشاطات.')));
        return;
      }
      final saved = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(builder: (ctx, setSettings) => AlertDialog(
          title: const Text('إعدادات فئات العملاء المسموحة للمورد'),
          content: SizedBox(width: 420, child: SingleChildScrollView(child: Theme(
            data: Theme.of(ctx).copyWith(checkboxTheme: CheckboxThemeData(shape: const CircleBorder())),
            child: Column(
            mainAxisSize: MainAxisSize.min,
            children: names.map((name) => CheckboxListTile(
              dense: true,
              value: draft.contains(name),
              title: Text(name),
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: (value) => setSettings(() {
                if (value == true) { draft.add(name); } else { draft.remove(name); }
              }),
            )).toList(),
          )))),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ الإعدادات')),
          ],
        )),
      );
      if (saved != true) return;
      try {
        for (final name in names) {
          await db.from('supplier_offer_customer_categories').upsert({
            'supplier_id': userId,
            'activity_type': activityCode,
            'customer_category': name,
            'is_active': draft.contains(name),
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          }, onConflict: 'supplier_id,activity_type,customer_category');
        }
        refresh(() {
          allowedCustomerTypes..clear()..addAll(draft);
          selectedCustomerTypes.removeWhere((e) => !allowedCustomerTypes.contains(e));
        });
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حفظ إعدادات المورد: $e')));
      }
    }

    String productSearch = '';

    // Category/brand "select all" must be saveable even when item rows were
    // never expanded, so seed every product's default price and minimum.
    for (final product in offerableProducts) {
      offerPrices.putIfAbsent(product.cartKey,
          () => TextEditingController(text: product.price.toStringAsFixed(2)));
      minimumQuantities.putIfAbsent(product.cartKey,
          () => TextEditingController(text: product.minQuantity.toString()));
    }

    List<Map<String,dynamic>> offerCategoryChildren(String parentId) =>
        offerItemCategories.where((row) => (row['parent_id'] ?? '').toString() == parentId).toList();

    List<Product> offerProductsForCategory(String categoryId) =>
        offerableProducts.where((product) => offerItemCategoryByCartKey[product.cartKey] == categoryId).toList();

    List<Product> offerDescendantProducts(String categoryId, [Set<String>? visited]) {
      final seen = visited ?? <String>{};
      if (!seen.add(categoryId)) return <Product>[];
      final result = <Product>[]..addAll(offerProductsForCategory(categoryId));
      for (final child in offerCategoryChildren(categoryId)) {
        result.addAll(offerDescendantProducts((child['id'] ?? '').toString(), seen));
      }
      return result;
    }

    Map<String,List<Product>> offerBrandGroups(List<Product> items) {
      final groups = <String,List<Product>>{};
      for (final product in items) {
        final label = (product.brand ?? '').trim().isEmpty ? 'بدون ماركة' : product.brand!.trim();
        (groups[label] ??= <Product>[]).add(product);
      }
      final keys = groups.keys.toList()
        ..sort((a,b) => a == 'بدون ماركة' ? 1 : b == 'بدون ماركة' ? -1 : a.compareTo(b));
      return {for (final key in keys) key: groups[key]!};
    }

    Widget offerProductNode(Product product, void Function(void Function()) refresh) {
      final key = product.cartKey;
      offerPrices.putIfAbsent(key, () => TextEditingController(text: product.price.toStringAsFixed(2)));
      minimumQuantities.putIfAbsent(key, () => TextEditingController(text: product.minQuantity.toString()));
      final price = double.tryParse(offerPrices[key]!.text) ?? product.price;
      final difference = product.price - price;
      final productPath = [(product.subcategory ?? '').trim(), (product.brand ?? '').trim()]
          .where((value) => value.isNotEmpty).join(' • ');
      return Container(
        margin: const EdgeInsetsDirectional.only(start:18,bottom:7),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color:Colors.white,border:Border.all(color:purple.withValues(alpha:.12)),borderRadius:BorderRadius.circular(10)),
        child: Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Row(children:[
            Checkbox(shape:const CircleBorder(),value:selectedProductIds.contains(key),onChanged:(value)=>refresh(() {
              if(value==true){selectedProductIds.add(key);}else{selectedProductIds.remove(key);}
            })),
            SizedBox(width:38,height:38,child:product.imageBytes!=null
              ? ClipRRect(borderRadius:BorderRadius.circular(7),child:Image.memory(product.imageBytes!,fit:BoxFit.cover))
              : product.imageUrl!=null
                ? ClipRRect(borderRadius:BorderRadius.circular(7),child:Image.network(product.imageUrl!,fit:BoxFit.cover,errorBuilder:(_,__,___)=>Icon(product.icon,color:purple)))
                : Icon(product.icon,color:purple)),
            const SizedBox(width:7),
            Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(product.name,style:const TextStyle(fontWeight:FontWeight.w700,fontSize:12)),
              if(productPath.isNotEmpty) Text(productPath,style:const TextStyle(fontSize:10,color:Colors.black54)),
            ])),
          ]),
          Wrap(spacing:8,runSpacing:6,crossAxisAlignment:WrapCrossAlignment.center,children:[
            SizedBox(width:132,child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              const Text('السعر الحالي عند المورد',style:TextStyle(fontSize:10,color:Colors.black54)),
              Text('${product.price.toStringAsFixed(2)} ج.م',style:const TextStyle(fontSize:12,fontWeight:FontWeight.w700)),
            ])),
            SizedBox(width:142,child:TextField(controller:offerPrices[key],keyboardType:const TextInputType.numberWithOptions(decimal:true),onChanged:(_)=>refresh((){}),decoration:const InputDecoration(isDense:true,labelText:'سعر العرض',suffixText:'ج.م'))),
            SizedBox(width:132,child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              const Text('معاينة الفرق',style:TextStyle(fontSize:10,color:Colors.black54)),
              Text('${difference>=0?'توفير':'زيادة'} ${difference.abs().toStringAsFixed(2)} ج.م',style:TextStyle(fontSize:11,color:difference>=0?Colors.green.shade700:Colors.red.shade700,fontWeight:FontWeight.w800)),
            ])),
            SizedBox(width:132,child:TextField(controller:minimumQuantities[key],keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(isDense:true,labelText:'أقل كمية'))),
          ]),
        ]),
      );
    }

    Widget offerBrandNode(String categoryId, String brand, List<Product> items, void Function(void Function()) refresh) {
      final selectedCount = items.where((product)=>selectedProductIds.contains(product.cartKey)).length;
      return ExpansionTile(
        key:PageStorageKey<String>('offer-brand-$categoryId-$brand'),
        leading:Checkbox(shape:const CircleBorder(),tristate:true,value:selectedCount==0?false:selectedCount==items.length?true:null,onChanged:(value)=>refresh(() {
          if(value==true){selectedProductIds.addAll(items.map((product)=>product.cartKey));}
          else{selectedProductIds.removeAll(items.map((product)=>product.cartKey));}
        })),
        title:Text('$brand (${items.length})',style:const TextStyle(fontWeight:FontWeight.w800,color:Color(0xFFFF27C3))),
        children:items.map((product)=>offerProductNode(product,refresh)).toList(),
      );
    }

    bool matchesOfferProduct(Product product) {
      final query = productSearch.trim().toLowerCase();
      if (query.isEmpty) return true;
      final searchable = [
        product.name,
        product.category,
        product.subcategory ?? '',
        product.brand ?? '',
      ].join(' ').toLowerCase();
      return searchable.contains(query);
    }

    Widget offerCategoryNode(Map<String,dynamic> category, int depth, void Function(void Function()) refresh) {
      final id=(category['id']??'').toString();
      final products=offerDescendantProducts(id).where(matchesOfferProduct).toList();
      if (products.isEmpty) return const SizedBox.shrink();
      final selectedCount=products.where((product)=>selectedProductIds.contains(product.cartKey)).length;
      final directGroups=offerBrandGroups(offerProductsForCategory(id).where(matchesOfferProduct).toList());
      final children=offerCategoryChildren(id)
          .where((child)=>offerDescendantProducts((child['id']??'').toString()).any(matchesOfferProduct))
          .toList();
      return Padding(
        padding:EdgeInsetsDirectional.only(start:depth*13.0),
        child:ExpansionTile(
          key:PageStorageKey<String>('offer-category-$id'),
          leading:Checkbox(shape:const CircleBorder(),tristate:true,value:selectedCount==0?false:selectedCount==products.length?true:null,onChanged:(value)=>refresh(() {
            if(value==true){selectedProductIds.addAll(products.map((product)=>product.cartKey));}
            else{selectedProductIds.removeAll(products.map((product)=>product.cartKey));}
          })),
          title:Text('${(category['category_name']??'').toString()} (${products.length})',style:TextStyle(fontWeight:FontWeight.w900,color:depth==0?purple:orange)),
          children:[
            ...directGroups.entries.map((entry)=>offerBrandNode(id,entry.key,entry.value,refresh)),
            ...children.map((child)=>offerCategoryNode(child,depth+1,refresh)),
          ],
        ),
      );
    }

    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
        title: const Text('إنشاء عرض جديد'),
        content: StatefulBuilder(builder: (context, refresh) {
          final legacyGroups = <String,List<Product>>{};
          for (final product in offerableProducts.where((product)=>
              !erpItemIdByCartKey.containsKey(product.cartKey) && matchesOfferProduct(product))) {
            legacyGroups.putIfAbsent(product.category, () => []).add(product);
          }
          final rootOfferCategories = offerItemCategories
              .where((row) { final parentId=(row['parent_id']??'').toString(); return parentId.isEmpty || !offerItemCategories.any((candidate)=>(candidate['id']??'').toString()==parentId); })
              .where((row)=>offerDescendantProducts((row['id']??'').toString()).isNotEmpty)
              .toList();
          final categoryGroups = <String,List<String>>{};
          for (final row in categoryRows) {
            final activityName = (row['activity_name'] ?? activityCode).toString();
            final name = (row['customer_category'] ?? '').toString();
            if (name.isNotEmpty) categoryGroups.putIfAbsent(activityName, () => []).add(name);
          }
          return SizedBox(width: 560, child: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: title, decoration: const InputDecoration(labelText: 'عنوان العرض / المجلة')),
              TextField(controller: description, maxLines: 3, decoration: const InputDecoration(labelText: 'تفاصيل العرض')),
              TextField(controller: discount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'نسبة الخصم (اختياري)')),
              Align(alignment: Alignment.centerRight, child: OutlinedButton.icon(
                onPressed: () => refresh(() => showProducts = !showProducts),
                icon: const Icon(Icons.account_tree_outlined, size: 18),
                label: Text(showProducts ? 'إخفاء الأصناف (${selectedProductIds.length})' : 'اختيار الأصناف (${selectedProductIds.length})'),
              )),
              if (showProducts && offerableProducts.isEmpty)
                const Padding(padding: EdgeInsets.all(10), child: Text('لا توجد أصناف نشطة ومتاحة للتطبيق في كتالوج المورد الحالي. راجع فئات الأصناف وإعداد «إظهار في التطبيق».')),
              if (showProducts) ...[
                TextField(
                  onChanged: (value) => refresh(() => productSearch = value),
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(Icons.search_rounded, color: purple, size: 20),
                    hintText: 'ابحث باسم الصنف أو الفئة أو الماركة',
                    suffixIcon: productSearch.isEmpty ? null : IconButton(
                      tooltip: 'مسح البحث',
                      onPressed: () => refresh(() => productSearch = ''),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                    filled: true,
                    fillColor: const Color(0xFFF7F3FB),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 7),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                  decoration: BoxDecoration(
                    color: purple.withValues(alpha: .07),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: purple.withValues(alpha: .12)),
                  ),
                  child: Row(children: [
                    const Icon(Icons.check_circle_outline_rounded, color: purple, size: 17),
                    const SizedBox(width: 6),
                    Expanded(child: Text('تم اختيار ${selectedProductIds.length} صنف', style: const TextStyle(color: purple, fontSize: 12, fontWeight: FontWeight.w800))),
                    if (productSearch.isNotEmpty)
                      Text('نتائج البحث: ${offerableProducts.where(matchesOfferProduct).length}', style: const TextStyle(fontSize: 11, color: Colors.black54)),
                  ]),
                ),
                const SizedBox(height: 5),
                Row(children: [
                  const Expanded(child: Text('اختر الفئة ثم الماركة أو الصنف', style: TextStyle(fontWeight: FontWeight.w800))),
                  TextButton(onPressed: () => refresh(() {
                    if (selectedProductIds.length == offerableProducts.length) {
                      selectedProductIds.clear();
                    } else {
                      selectedProductIds..clear()..addAll(offerableProducts.map((p) => p.cartKey));
                    }
                  }), child: const Text('تحديد / إلغاء الكل')),
                ]),
                Theme(data: Theme.of(context).copyWith(checkboxTheme: CheckboxThemeData(shape: const CircleBorder())),
                  child: Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                    if(rootOfferCategories.isNotEmpty)
                      ...rootOfferCategories.map((category)=>offerCategoryNode(category,0,refresh)),
                    ...legacyGroups.entries.map((group) {
                      final selectedCount=group.value.where((product)=>selectedProductIds.contains(product.cartKey)).length;
                      return ExpansionTile(
                        leading:Checkbox(shape:const CircleBorder(),tristate:true,value:selectedCount==0?false:selectedCount==group.value.length?true:null,onChanged:(value)=>refresh(() {
                          if(value==true){selectedProductIds.addAll(group.value.map((product)=>product.cartKey));}
                          else{selectedProductIds.removeAll(group.value.map((product)=>product.cartKey));}
                        })),
                        title:Text('${group.key} (${group.value.length})',style:const TextStyle(fontWeight:FontWeight.w800)),
                        children:group.value.map((product)=>offerProductNode(product,refresh)).toList(),
                      );
                    }),
                  ])),
              ],
              Row(children: [
                const Expanded(child: Text('صورة العرض', style: TextStyle(fontWeight: FontWeight.w700))),
                if (selectedImage != null) Expanded(child: Text(selectedImage!.name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.end)),
              ]),
              Row(children: [
                Expanded(child: OutlinedButton.icon(
                  onPressed: () async {
                    final file = await imagePicker.pickImage(source: ImageSource.gallery, imageQuality: 86, maxWidth: 1800);
                    if (file != null) refresh(() => selectedImage = file);
                  },
                  icon: const Icon(Icons.photo_library_outlined, size: 17),
                  label: const Text('اختيار من الجهاز'),
                )),
                const SizedBox(width: 8),
                Expanded(child: OutlinedButton.icon(
                  onPressed: () async {
                    final file = await imagePicker.pickImage(source: ImageSource.camera, imageQuality: 86, maxWidth: 1800);
                    if (file != null) refresh(() => selectedImage = file);
                  },
                  icon: const Icon(Icons.camera_alt_outlined, size: 17),
                  label: const Text('استيراد كاميرا'),
                )),
              ]),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text('استهداف مناطق (${selectedGeoIds.length})'),
                children: geoRows.isEmpty
                  ? [const Padding(padding: EdgeInsets.all(10), child: Text('لا تتوفر شجرة جغرافية في قاعدة البيانات.'))]
                  : geoRows.where((r) => (r['level'] ?? '').toString() == 'governorate').map((r) => geoNode(r, refresh)).toList(),
              ),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Row(children: [
                  const Expanded(child: Text('فئات العملاء المسموحة لهذا المورد')),
                  IconButton(tooltip: 'إعدادات المورد', onPressed: () => manageAllowedCategories(refresh),
                    icon: const Icon(Icons.settings_outlined, color: purple)),
                ]),
                children: [
                  if (categoryGroups.isEmpty)
                    const Padding(padding: EdgeInsets.all(10), child: Text('لا توجد فئات معرفة لهذا النشاط. أضفها من بيانات أساسية > عملاء النشاطات.'))
                  else Theme(
                    data: Theme.of(context).copyWith(checkboxTheme: CheckboxThemeData(shape: const CircleBorder())),
                    child: Column(children: categoryGroups.entries.map((group) => ExpansionTile(
                    tilePadding: const EdgeInsetsDirectional.only(start: 8, end: 8),
                    title: Text(group.key, style: const TextStyle(fontWeight: FontWeight.w700)),
                    children: group.value.toSet().map((name) => CheckboxListTile(
                      dense: true,
                      value: selectedCustomerTypes.contains(name),
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(name),
                      onChanged: allowedCustomerTypes.contains(name) ? (value) => refresh(() {
                        if (value == true) { selectedCustomerTypes.add(name); } else { selectedCustomerTypes.remove(name); }
                      }) : null,
                    )).toList(),
                  )).toList())),
                  if (allowedCustomerTypes.isEmpty)
                    const Padding(padding: EdgeInsets.all(8), child: Text('اضبط الفئات المسموحة من زر الإعدادات أولًا.')),
                ],
              ),
              DropdownButtonFormField<String>(
                value: magazineColor,
                decoration: const InputDecoration(labelText: 'لون مجلة العرض'),
                items: const [
                  DropdownMenuItem(value: '#FFA015', child: Text('برتقالي')),
                  DropdownMenuItem(value: '#3E007D', child: Text('بنفسجي')),
                  DropdownMenuItem(value: '#168A4A', child: Text('أخضر')),
                  DropdownMenuItem(value: '#E53935', child: Text('أحمر')),
                  DropdownMenuItem(value: '#1976D2', child: Text('أزرق')),
                ],
                onChanged: (value) => refresh(() => magazineColor = value ?? '#FFA015'),
              ),
              if (scheduleLater) ...[
                Row(children: [
                  Expanded(child: OutlinedButton.icon(
                    onPressed: () async {
                      final day = await showDatePicker(
                        context: context,
                        initialDate: scheduledStart.isBefore(DateTime.now()) ? DateTime.now() : scheduledStart,
                        firstDate: DateTime.now(),
                        lastDate: DateTime(2100),
                      );
                      if (day != null) refresh(() => scheduledStart = DateTime(
                        day.year, day.month, day.day, scheduledStart.hour, scheduledStart.minute));
                    },
                    icon: const Icon(Icons.calendar_today_outlined, size: 16),
                    label: Text('${scheduledStart.day.toString().padLeft(2,'0')}/${scheduledStart.month.toString().padLeft(2,'0')}/${scheduledStart.year}'),
                  )),
                  const SizedBox(width: 8),
                  Expanded(child: OutlinedButton.icon(
                    onPressed: () async {
                      final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(scheduledStart));
                      if (time != null) refresh(() => scheduledStart = DateTime(
                        scheduledStart.year, scheduledStart.month, scheduledStart.day, time.hour, time.minute));
                    },
                    icon: const Icon(Icons.access_time, size: 16),
                    label: Text(TimeOfDay.fromDateTime(scheduledStart).format(context)),
                  )),
                ]),
                const Align(alignment: Alignment.centerRight, child: Text('سيظهر العرض للعملاء تلقائيًا في الموعد المحدد.', style: TextStyle(fontSize: 11, color: Colors.black54))),
              ],
              DropdownButtonFormField<int>(
                value: durationDays,
                decoration: const InputDecoration(labelText: 'مدة العرض'),
                items: const [
                  DropdownMenuItem(value: 1, child: Text('يوم واحد')),
                  DropdownMenuItem(value: 7, child: Text('أسبوع')),
                  DropdownMenuItem(value: 14, child: Text('أسبوعان')),
                  DropdownMenuItem(value: 30, child: Text('شهر')),
                ],
                onChanged: (value) => refresh(() => durationDays = value ?? 7),
              ),
            ],
          )));
        }),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
          OutlinedButton.icon(
            onPressed: () async {
              final previewImageBytes = selectedImage == null ? null : await selectedImage!.readAsBytes();
              final previewItems = offerableProducts.where((p) => selectedProductIds.contains(p.cartKey)).toList();
              final preview = await showDialog<bool>(
                context: dialogContext,
                builder: (previewContext) => AlertDialog(
                  title: const Text('معاينة العرض قبل النشر'),
                  content: SizedBox(
                    width: 420,
                    child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text(title.text.trim().isEmpty ? 'مجلة عروض سلسلة' : title.text.trim(), style: const TextStyle(fontWeight: FontWeight.bold)),
                      if (description.text.trim().isNotEmpty) Text(description.text.trim()),
                      if (previewImageBytes != null) Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.memory(previewImageBytes, height: 130, fit: BoxFit.contain)),
                      ),
                      const Divider(),
                      Text('الأصناف المحددة: ${previewItems.length}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      ...previewItems.map((p) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Text('${p.name} — السعر الحالي ${p.price.toStringAsFixed(2)} ج.م — سعر العرض ${double.tryParse(offerPrices[p.cartKey]?.text ?? '')?.toStringAsFixed(2) ?? '—'} ج.م'),
                      )),
                      const Divider(),
                      Text('المناطق المستهدفة: ${selectedGeoIds.length}'),
                      Text('فئات العملاء: ${selectedCustomerTypes.join('، ')}'),
                      Text('موعد النشر: ${scheduleLater ? scheduledStart.toString().substring(0,16) : 'فورًا'}'),
                    ])),
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(previewContext, false), child: const Text('تعديل')),
                    FilledButton(onPressed: () => Navigator.pop(previewContext, true), child: const Text('حفظ ونشر')),
                  ],
                ),
              );
              if (preview == true) Navigator.pop(dialogContext, true);
            },
            icon: const Icon(Icons.visibility_outlined, size: 17),
            label: const Text('معاينة'),
          ),
          OutlinedButton.icon(
            onPressed: () => setDialogState(() => scheduleLater = !scheduleLater),
            icon: const Icon(Icons.schedule, size: 17),
            label: Text(scheduleLater ? 'إلغاء الجدولة' : 'جدولة'),
          ),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('حفظ ونشر')),
        ],
      )),
    );

    if (accepted == true) {
      try {
        if (title.text.trim().isEmpty) throw ArgumentError('أدخل عنوان العرض.');
        final discountValue = discount.text.trim().isEmpty ? null : double.tryParse(discount.text.trim());
        if (discount.text.trim().isNotEmpty && discountValue == null) throw ArgumentError('أدخل نسبة خصم صحيحة.');
        if (discountValue != null && (!discountValue.isFinite || discountValue <= 0 || discountValue > 100)) {
          throw ArgumentError('نسبة الخصم يجب أن تكون أكبر من صفر وحتى 100%.');
        }
        if (selectedCustomerTypes.isEmpty) throw ArgumentError('حدد فئات العملاء المستهدفة من الفئات المسموحة للمورد.');
        final startsAt = scheduleLater ? scheduledStart : DateTime.now();
        if (scheduleLater && !startsAt.isAfter(DateTime.now())) throw ArgumentError('موعد الجدولة يجب أن يكون في المستقبل.');
        final endsAt = startsAt.add(Duration(days: durationDays));
        final imageUrl = selectedImage == null ? null : await _uploadSupplierOfferImage(selectedImage!);
        final selectedGeoRows = geoRows.where((r) => selectedGeoIds.contains((r['id'] ?? '').toString())).toList();
        List<String> namesFor(String level) => selectedGeoRows.where((r) => (r['level'] ?? '').toString() == level)
            .map((r) => (r['name_ar'] ?? '').toString()).where((e) => e.isNotEmpty).toSet().toList();
        final geoIds = selectedGeoIds.toList();
        if (selectedProductIds.isEmpty) {
          throw ArgumentError('اختر صنفًا واحدًا على الأقل قبل نشر العرض.');
        }
        final items = <Map<String,dynamic>>[];
        for (final p in offerableProducts.where((product) => selectedProductIds.contains(product.cartKey))) {
          final price = double.tryParse(offerPrices[p.cartKey]?.text.trim() ?? '');
          if (price == null || !price.isFinite || price < 0) throw ArgumentError('سعر العرض غير صحيح للصنف ${p.name}');
          final minimum = double.tryParse(minimumQuantities[p.cartKey]?.text.trim() ?? '');
          if (minimum == null || !minimum.isFinite || minimum <= 0) throw ArgumentError('أقل كمية غير صحيحة للصنف ${p.name}');
          final erpItemId = erpItemIdByCartKey[p.cartKey];
          items.add({
            if (erpItemId != null) 'erp_item_id': erpItemId else 'product_id': p.id,
            'product_name': p.name,
            'original_price': p.price,
            'offer_price': price,
            'min_quantity': minimum,
          });
        }
        await supplierService.createOfferWithItems(
          title: title.text.trim(), items: items, description: description.text, startsAt: startsAt, endsAt: endsAt,
          imageUrl: imageUrl, activityType: widget.activityType, discountPercentage: discountValue,
          magazineColor: magazineColor, targetGovernorates: namesFor('governorate'),
          targetDistricts: namesFor('district'), targetAreas: namesFor('area'),
          targetCustomerTypes: selectedCustomerTypes.toList(), targetGeoIds: geoIds,
        );
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم حفظ العرض ${scheduleLater ? 'مجدولًا' : 'ونشره'} بنجاح. عدد الأصناف: ${selectedProductIds.length}')),
        );
        await loadOffers();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر نشر العرض: $e')));
      }
    }
    title.dispose();
    description.dispose();
    discount.dispose();
  }

  String _csvCell(Object? value) =>
      '"${(value ?? '').toString().replaceAll('"', '""')}"';

  Future<List<Map<String, dynamic>>> _offerItems(Map<String, dynamic> offer) async {
    final id = offer['id'];
    if (id is! num || database == null) return <Map<String, dynamic>>[];
    final rows = await database!.from('offer_items').select().eq('offer_id', id.toInt());
    return rows.whereType<Map>().map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<void> _exportOfferCsv(Map<String, dynamic> offer) async {
    try {
      final items = await _offerItems(offer);
      final rows = <List<Object?>>[
        ['عنوان العرض', 'الوصف', 'بداية العرض', 'نهاية العرض', 'الخصم', 'الصنف', 'السعر الأصلي', 'سعر العرض'],
      ];
      if (items.isEmpty) {
        rows.add([offer['title'], offer['description'], offer['start_at'], offer['ends_at'], offer['discount_percentage'], '', '', '']);
      } else {
        for (final item in items) {
          rows.add([offer['title'], offer['description'], offer['start_at'], offer['ends_at'], offer['discount_percentage'], item['product_name'], item['original_price'], item['offer_price']]);
        }
      }
      final csv = rows.map((row) => row.map(_csvCell).join(',')).join('\r\n');
      final bytes = Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(csv)]);
      final saved = await FilePicker.platform.saveFile(
        dialogTitle: 'تصدير بيانات العرض إلى Excel',
        fileName: 'silsila_offer_${offer['id']}.csv',
        type: FileType.custom,
        allowedExtensions: const ['csv'],
        bytes: bytes,
      );
      if (mounted && saved != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم تجهيز ملف CSV المتوافق مع Excel.')))));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تصدير Excel: $e')));
    }
  }

  Future<void> _exportOfferPdf(Map<String, dynamic> offer) async {
    try {
      final items = await _offerItems(offer);
      final fontData = await rootBundle.load('assets/fonts/Tajawal.ttf');
      final font = pw.Font.ttf(fontData);
      final doc = pw.Document();
      doc.addPage(pw.MultiPage(
        theme: pw.ThemeData.withFont(base: font, bold: font),
        build: (context) => [
          pw.Directionality(
            textDirection: pw.TextDirection.rtl,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(silsilaText(silsilaText('سلسلة Silsila - مجلة عروض')), style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 12),
                pw.Text('عنوان العرض: ${offer['title'] ?? ''}'),
                pw.Text('التفاصيل: ${offer['description'] ?? ''}'),
                pw.Text('بداية العرض: ${offer['start_at'] ?? ''}'),
                pw.Text('نهاية العرض: ${offer['ends_at'] ?? ''}'),
                pw.Text('الخصم: ${offer['discount_percentage'] ?? 0}%'),
                pw.SizedBox(height: 14),
                if (items.isNotEmpty)
                  pw.TableHelper.fromTextArray(
                    headers: ['الصنف', 'السعر الأصلي', 'سعر العرض', 'الخصم %'],
                    data: items.map((item) => [
                      item['product_name'] ?? '',
                      item['original_price'] ?? '',
                      item['offer_price'] ?? '',
                      item['discount_percentage'] ?? '',
                    ]).toList(),
                    headerStyle: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold),
                    cellStyle: pw.TextStyle(font: font),
                  ),
              ],
            ),
          ),
        ],
      ));
      await Printing.layoutPdf(onLayout: (_) async => doc.save());
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إنشاء PDF: $e')));
    }
  }

  Future<void> _deleteOffer(Map<String, dynamic> offer) async {
    final id = offer['id'];
    if (id is! num) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(silsilaText(silsilaText('حذف العرض'))),
        content: Text('هل تريد حذف العرض «${offer['title'] ?? ''}»؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(silsilaText(silsilaText('إلغاء')))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: Text(silsilaText(silsilaText('حذف'))),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await supplierService.deleteOffer(id.toInt());
      await loadOffers();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم حذف العرض.')))));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حذف العرض: $e')));
    }
  }

  Future<void> _editOffer(Map<String, dynamic> offer) async {
    final rawId = offer['id'];
    if (rawId is! num) return;
    final title = TextEditingController(text: (offer['title'] ?? '').toString());
    final description = TextEditingController(text: (offer['description'] ?? '').toString());
    final discount = TextEditingController(text: (offer['discount_percentage'] ?? offer['discount_percent'] ?? '').toString());
    final imageUrl = TextEditingController(text: (offer['image_url'] ?? '').toString());
    String listText(Object? value) => value is List ? value.map((e) => e.toString()).join(', ') : (value ?? '').toString();
    final governorates = TextEditingController(text: listText(offer['target_governorates']));
    final districts = TextEditingController(text: listText(offer['target_districts']));
    final areas = TextEditingController(text: listText(offer['target_areas']));
    final customerTypesController = TextEditingController(text: listText(offer['target_customer_types']));
    DateTime startsAt = DateTime.tryParse((offer['start_at'] ?? '').toString())?.toLocal() ?? DateTime.now();
    DateTime endsAt = DateTime.tryParse((offer['ends_at'] ?? offer['end_at'] ?? '').toString())?.toLocal() ?? DateTime.now().add(const Duration(days: 7));
    String magazineColor = (offer['magazine_color'] ?? '#FFA015').toString();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(silsilaText(silsilaText('تعديل العرض'))),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(controller: title, decoration: const InputDecoration(labelText: 'عنوان العرض')),
                TextField(controller: description, maxLines: 3, decoration: const InputDecoration(labelText: 'التفاصيل')),
                TextField(controller: discount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'نسبة الخصم')),
                TextField(controller: imageUrl, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'رابط صورة العرض')),
                DropdownButtonFormField<String>(
                  value: magazineColor,
                  decoration: const InputDecoration(labelText: 'لون مجلة العرض'),
                  items: [
                    DropdownMenuItem(value: '#FFA015', child: Text(silsilaText(silsilaText('برتقالي')))),
                    DropdownMenuItem(value: '#3E007D', child: Text(silsilaText(silsilaText('بنفسجي')))),
                    DropdownMenuItem(value: '#168A4A', child: Text(silsilaText(silsilaText('أخضر')))),
                    DropdownMenuItem(value: '#E53935', child: Text(silsilaText(silsilaText('أحمر')))),
                    DropdownMenuItem(value: '#1976D2', child: Text(silsilaText(silsilaText('أزرق')))),
                  ],
                  onChanged: (value) => setDialogState(() => magazineColor = value ?? '#FFA015'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(silsilaText(silsilaText('بداية العرض'))),
                  subtitle: Text('${startsAt.year}/${startsAt.month.toString().padLeft(2, '0')}/${startsAt.day.toString().padLeft(2, '0')}'),
                  trailing: const Icon(Icons.calendar_month, color: purple),
                  onTap: () async {
                    final value = await showDatePicker(context: context, initialDate: startsAt, firstDate: DateTime(2020), lastDate: DateTime(2100));
                    if (value != null) setDialogState(() => startsAt = DateTime(value.year, value.month, value.day, startsAt.hour, startsAt.minute));
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(silsilaText(silsilaText('نهاية العرض'))),
                  subtitle: Text('${endsAt.year}/${endsAt.month.toString().padLeft(2, '0')}/${endsAt.day.toString().padLeft(2, '0')}'),
                  trailing: const Icon(Icons.event_available, color: orange),
                  onTap: () async {
                    final value = await showDatePicker(context: context, initialDate: endsAt, firstDate: DateTime(2020), lastDate: DateTime(2100));
                    if (value != null) setDialogState(() => endsAt = DateTime(value.year, value.month, value.day, 23, 59));
                  },
                ),
                TextField(controller: governorates, decoration: const InputDecoration(labelText: 'المحافظات المستهدفة (افصل بينها بفاصلة)')),
                TextField(controller: districts, decoration: const InputDecoration(labelText: 'المراكز / الأحياء المستهدفة')),
                TextField(controller: areas, decoration: const InputDecoration(labelText: 'المناطق المستهدفة')),
                TextField(controller: customerTypesController, decoration: const InputDecoration(labelText: 'أنواع العملاء المستهدفة')),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(silsilaText(silsilaText('إلغاء')))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(silsilaText(silsilaText('حفظ التعديلات')))),
          ],
        ),
      ),
    );
    if (accepted != true) {
      title.dispose(); description.dispose(); discount.dispose(); imageUrl.dispose();
      governorates.dispose(); districts.dispose(); areas.dispose(); customerTypesController.dispose();
      return;
    }
    try {
      final discountValue = discount.text.trim().isEmpty ? null : double.tryParse(discount.text.trim());
      if (discount.text.trim().isNotEmpty && discountValue == null) throw ArgumentError('نسبة الخصم غير صحيحة.');
      List<String> parseList(String value) => value.split(',').map((v) => v.trim()).where((v) => v.isNotEmpty).toSet().toList();
      await supplierService.updateOffer(
        offerId: rawId.toInt().toString(),
        title: title.text,
        description: description.text,
        imageUrl: imageUrl.text.trim(),
        startsAt: startsAt,
        endsAt: endsAt,
        discountPercentage: discountValue,
        magazineColor: magazineColor,
        targetGovernorates: parseList(governorates.text),
        targetDistricts: parseList(districts.text),
        targetAreas: parseList(areas.text),
        targetCustomerTypes: parseList(customerTypesController.text),
      );
      await loadOffers();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم حفظ تعديلات العرض.')))));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تعديل العرض: $e')));
    } finally {
      title.dispose(); description.dispose(); discount.dispose(); imageUrl.dispose();
      governorates.dispose(); districts.dispose(); areas.dispose(); customerTypesController.dispose();
    }
  }

  List<Map<String, dynamic>> offers = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    loadOffers();
  }

  Future<void> loadOffers() async {
    setState(() { loading = true; error = null; _offerItemsCache.clear(); });
    try {
      final result = await service.getOffers(activityType: widget.activityType);
      if (!mounted) return;
      setState(() => offers = result);
    } catch (_) {
      if (!mounted) return;
      setState(() { offers = []; error = 'تعذر تحميل العروض. تأكد من الاتصال بقاعدة البيانات.'; });
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator(color: purple));
    return RefreshIndicator(
      onRefresh: loadOffers,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.local_offer_rounded, color: purple, size: 25),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        silsilaText('عروض الموردين'),
                        style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: purple),
                      ),
                    ),
                    IconButton(
                      tooltip: 'تحديث العروض',
                      onPressed: loadOffers,
                      color: purple,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                    if (widget.canManage)
                      FilledButton.icon(
                        onPressed: createOffer,
                        style: FilledButton.styleFrom(
                          backgroundColor: purple,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 42),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        icon: const Icon(Icons.add_rounded, size: 19),
                        label: const Text('إضافة عروض', style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'اختر الفئات والماركات والأصناف، ثم حدد أسعار العرض والكميات وفترة النشر.',
                  style: TextStyle(color: Colors.black.withValues(alpha: .62), fontSize: 12, height: 1.45),
                ),
                Text(
                  'النشاط: ${widget.activityType}',
                  style: const TextStyle(color: Colors.black54, fontSize: 11),
                ),
                if (!widget.canManage)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'إضافة العروض متاحة للمورد المعتمد وإدارة النظام.',
                      style: TextStyle(color: Colors.black54, fontSize: 11),
                    ),
                  ),
                const Divider(height: 18),
              ],
            ),
          ),
          if (error != null) Padding(padding: const EdgeInsets.all(16), child: Text(error!, textAlign: TextAlign.center)),
          if (offers.isEmpty && error == null)
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
                child: Column(children: [
                  const Icon(Icons.menu_book_rounded, color: purple, size: 46),
                  const SizedBox(height: 10),
                  const Text('لا توجد عروض منشورة حاليًا.', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  const SizedBox(height: 5),
                  const Text('ستظهر هنا المجلات والعروض التي تنشرها.', textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
                  if (widget.canManage) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: createOffer,
                      icon: const Icon(Icons.add),
                      label: const Text('إضافة عروض'),
                    ),
                  ],
                ]),
              ),
            ),
          ...offers.map((offer) {
            final title = (offer['title'] ?? 'عرض من المورد').toString();
            final description = (offer['description'] ?? '').toString();
            final discount = offer['discount_percentage'];
            final ends = offer['ends_at']?.toString();
            final magazineHex = (offer['magazine_color'] ?? '#FFA015').toString().replaceFirst('#', '');
            final magazineValue = int.tryParse(magazineHex, radix: 16) ?? 0xFFFFA015;
            return Card(
              color: Color(magazineValue | 0xFF000000).withValues(alpha: .09),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        color: Color(magazineValue | 0xFF000000),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: (offer['image_url'] ?? '').toString().trim().isNotEmpty
                          ? Image.network(
                              (offer['image_url'] ?? '').toString(),
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const Icon(Icons.menu_book_rounded, color: Colors.white, size: 28),
                            )
                          : const Icon(Icons.menu_book_rounded, color: Colors.white, size: 28),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(silsilaText(silsilaText('مجلة العروض')), style: TextStyle(fontSize: 11, color: Colors.black54)),
                        Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                      ],
                    )),
                    if (discount is num && discount > 0)
                      Chip(label: Text('خصم ${discount.toStringAsFixed(0)}%')),
                  ]),
                  if (description.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(description)),
                  if (offer['id'] is num)
                    FutureBuilder<List<Map<String, dynamic>>>(
                      future: _offerItemsCache.putIfAbsent(
                        (offer['id'] as num).toInt(),
                        () => service.getOfferItems((offer['id'] as num).toInt()),
                      ),
                      builder: (context, snapshot) {
                        final items = snapshot.data ?? const <Map<String, dynamic>>[];
                        if (items.isEmpty) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(silsilaText(silsilaText('أصناف العرض')), style: TextStyle(fontWeight: FontWeight.bold)),
                              ...items.map((item) {
                                final oldPrice = item['original_price'];
                                final newPrice = item['offer_price'];
                                return ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(Icons.inventory_2_outlined, color: purple),
                                  title: Text((item['product_name'] ?? '').toString()),
                                  subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Row(children: [
                                      if (oldPrice != null)
                                        Text('${oldPrice} ج.م', style: const TextStyle(decoration: TextDecoration.lineThrough, fontSize: 11, color: Colors.black54)),
                                      const SizedBox(width: 8),
                                      if (newPrice != null)
                                        Text('${newPrice} ج.م', style: const TextStyle(fontWeight: FontWeight.bold, color: orange)),
                                    ]),
                                    if (item['min_quantity'] != null)
                                      Text('أقل كمية: ${item['min_quantity']}', style: const TextStyle(fontSize: 11, color: Colors.black54)),
                                  ]),
                                );
                              }),
                            ],
                          ),
                        );
                      },
                    ),
                  if (ends != null && ends.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('ينتهي: ${ends.split('T').first}', style: const TextStyle(color: Colors.black54, fontSize: 12))),
                  if (widget.canManage) ...[
                    const Divider(height: 18),
                    Wrap(spacing: 7, children: [
                      OutlinedButton.icon(onPressed: () => _editOffer(offer), icon: const Icon(Icons.edit_outlined, size: 17), label: Text(silsilaText(silsilaText('تعديل')))),
                      OutlinedButton.icon(onPressed: () => _deleteOffer(offer), style: OutlinedButton.styleFrom(foregroundColor: Colors.red), icon: const Icon(Icons.delete_outline, size: 17), label: Text(silsilaText(silsilaText('حذف')))),
                      OutlinedButton.icon(onPressed: () => _exportOfferCsv(offer), icon: const Icon(Icons.table_view_outlined, size: 17), label: Text(silsilaText('Excel'))),
                      OutlinedButton.icon(onPressed: () => _exportOfferPdf(offer), icon: const Icon(Icons.picture_as_pdf_outlined, size: 17), label: Text(silsilaText('PDF'))),
                    ]),
                  ],
                ]),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class ClassificationScreen extends StatefulWidget {
  const ClassificationScreen({
    super.key,
    required this.title,
    required this.description,
    required this.choices,
    required this.icon,
  });

  final String title;
  final String description;
  final List<String> choices;
  final IconData icon;

  @override
  State<ClassificationScreen> createState() =>
      _ClassificationScreenState();
}

class _ClassificationScreenState extends State<ClassificationScreen> {
  String? selected;
  String search = '';

  @override
  Widget build(BuildContext context) {
    final filtered = widget.choices
        .where((e) => e.contains(search))
        .toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Icon(widget.icon, size: 54, color: purple),
              const SizedBox(height: 8),
              Text(
                widget.description,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              TextField(
                onChanged: (v) => setState(() => search = v),
                decoration: const InputDecoration(
                  hintText: 'ابحث عن تصنيف',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            children: filtered.map((choice) {
              return RadioListTile<String>(
                value: choice,
                groupValue: selected,
                activeColor: purple,
                title: Text(choice),
                onChanged: (v) => setState(() => selected = v),
              );
            }).toList(),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: selected == null
                    ? null
                    : () => Navigator.pop(context, selected),
                child: Text(silsilaText(silsilaText('اعتماد التصنيف'))),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({
    super.key,
    this.initialAccountType = 'عميل',
    this.initialActivity = 'مواد غذائية',
  });

  final String initialAccountType;
  final String initialActivity;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final formKey = GlobalKey<FormState>();
  final nameController = TextEditingController();
  final emailController = TextEditingController();
  final phoneController = TextEditingController();
  final whatsappController = TextEditingController();
  final addressController = TextEditingController();
  final landmarkController = TextEditingController();
  final districtController = TextEditingController();
  final areaController = TextEditingController();
  final passwordController = TextEditingController();
  final confirmPasswordController = TextEditingController();
  bool obscurePassword = true;
  bool obscureConfirmPassword = true;

  String activity = 'مواد غذائية';
  late String accountType;

  @override
  void initState() {
    super.initState();
    const accountTypes = {'عميل', 'مورد', 'مندوب', 'شركة شحن', 'إدارة نشاط'};
    accountType = accountTypes.contains(widget.initialAccountType)
        ? widget.initialAccountType
        : 'عميل';
    activity = activityTypes.contains(widget.initialActivity)
        ? widget.initialActivity
        : (activityTypes.isNotEmpty ? activityTypes.first : '');
  }
  String? customerType;
  String? supplierType;
  String? delegateType;
  String governorate = 'القاهرة';
  bool sameWhatsApp = true;
  bool busy = false;
  @override
  void dispose() {
    nameController.dispose();
    emailController.dispose();
    phoneController.dispose();
    whatsappController.dispose();
    addressController.dispose();
    landmarkController.dispose();
    districtController.dispose();
    areaController.dispose();
    passwordController.dispose();
    confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> register() async {
    if (!formKey.currentState!.validate()) return;

    final client = database;
    if (client == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(silsilaText(silsilaText('الاتصال بالخدمة غير متاح حاليًا.')))),
      );
      return;
    }

    final normalizedPhone = normalizePhoneForAuth(phoneController.text);
    setState(() => busy = true);
    try {
      final response = await client.auth.signUp(
        email: emailController.text.trim().toLowerCase(),
        password: passwordController.text,
        data: {
          'full_name': nameController.text.trim(),
          'contact_phone': normalizedPhone,
          'account_type': accountType,
          'activity_type': activity,
          'customer_type': customerType,
          'supplier_type': supplierType,
          'delegate_type': delegateType,
          'whatsapp_phone': sameWhatsApp
              ? normalizedPhone
              : normalizePhoneForAuth(whatsappController.text),
          'governorate': governorate,
          'district': districtController.text.trim(),
          'area': areaController.text.trim(),
          'address': addressController.text.trim(),
          'landmark': landmarkController.text.trim(),
        },
      );

      if (mounted && response.user != null && response.session == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(silsilaText(silsilaText('تم إنشاء الحساب. راجع بريدك الإلكتروني لتأكيد الحساب قبل تسجيل الدخول.'))),
          ),
        );
      } else if (mounted && response.session != null) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => MainShell(initialActivity: activity)),
          (route) => false,
        );
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(silsilaText(silsilaText('لم يكتمل إنشاء الحساب. راجع البريد الإلكتروني وكلمة المرور.')),
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(silsilaText(silsilaText('تعذر التسجيل. تحقق من البريد الإلكتروني وكلمة المرور وإعدادات البريد في Supabase.')),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Icon(Icons.person_add_alt_1, size: 54, color: purple),
        const SizedBox(height: 8),
        Text(silsilaText(silsilaText('إنشاء حساب جديد')),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        Form(
          key: formKey,
          child: Column(
            children: [
              DropdownButtonFormField<String>(
                value: activityTypes.contains(activity) ? activity : null,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'نوع النشاط',
                ),
                items: activityTypes
                    .map((e) => DropdownMenuItem(
                          value: e,
                          child: Text(e),
                        ))
                    .toList(),
                onChanged: (v) => setState(
                  () => activity = v ?? 'مواد غذائية',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: accountType,
                decoration: const InputDecoration(
                  labelText: 'نوع الحساب',
                ),
                items: [
                  DropdownMenuItem(value: 'عميل', child: Text(silsilaText(silsilaText('عميل')))),
                  DropdownMenuItem(value: 'مورد', child: Text(silsilaText(silsilaText('مورد')))),
                  DropdownMenuItem(value: 'مندوب', child: Text(silsilaText(silsilaText('مندوب')))),
                  DropdownMenuItem(
                    value: 'شركة شحن',
                    child: Text(silsilaText(silsilaText('شركة شحن'))),
                  ),
                  DropdownMenuItem(
                    value: 'إدارة نشاط',
                    child: Text(silsilaText(silsilaText('إدارة نشاط'))),
                  ),
                ],
                onChanged: (v) => setState(() {
                  accountType = v ?? 'عميل';
                  customerType = null;
                  supplierType = null;
                  delegateType = null;
                }),
              ),
              const SizedBox(height: 12),
              if (accountType == 'عميل')
                classificationDropdown(
                  'تصنيف العميل',
                  customerType,
                  customerTypes,
                  (v) => customerType = v,
                ),
              if (accountType == 'مورد')
                classificationDropdown(
                  'تصنيف المورد',
                  supplierType,
                  supplierTypes,
                  (v) => supplierType = v,
                ),
              if (accountType == 'مندوب')
                classificationDropdown(
                  'تصنيف المندوب',
                  delegateType,
                  delegateTypes,
                  (v) => delegateType = v,
                ),
              const SizedBox(height: 12),
              TextFormField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(
                  labelText: 'البريد الإلكتروني',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
                validator: (v) {
                  final value = v?.trim() ?? '';
                  return value.contains('@') && value.contains('.')
                      ? null
                      : 'أدخل بريدًا إلكترونيًا صحيحًا';
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'اسم النشاط أو صاحب الحساب',
                ),
                validator: requiredValidator,
              ),
             
              const SizedBox(height: 12),
              TextFormField(
                controller: phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'رقم الهاتف المسجل لدينا',
                  prefixIcon: Icon(Icons.phone_rounded),
                  helperText: 'أدخل رقم الهاتف بالأرقام المصرية أو الدولية',
                ),
                validator: (v) {
                  final value = v?.trim() ?? '';
                  final digits = value.replaceAll(RegExp(r'\D'), '');

                  if (value.isEmpty) {
                    return 'أدخل رقم الهاتف';
                  }

                  if (RegExp(r'[A-Za-z]').hasMatch(value)) {
                    return 'رقم الهاتف لا يجب أن يحتوي على حروف';
                  }

                  if (digits.length < 10 || digits.length > 15) {
                    return 'أدخل رقم هاتف صحيحًا من 10 إلى 15 رقمًا';
                  }

                  return null;
                },
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: sameWhatsApp,
                title: Text(silsilaText(silsilaText('رقم واتساب هو نفس رقم الهاتف'))),
                onChanged: (v) =>
                    setState(() => sameWhatsApp = v ?? true),
              ),
              if (!sameWhatsApp) ...[
                const SizedBox(height: 8),
                TextFormField(
                  controller: whatsappController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'رقم واتساب',
                    prefixIcon: Icon(Icons.phone_android_rounded),
                    helperText: 'أدخل رقم واتساب بالأرقام المصرية أو الدولية',
                  ),
                  validator: (v) {
                    final value = v?.trim() ?? '';
                    final digits = value.replaceAll(RegExp(r'\D'), '');

                    if (value.isEmpty) {
                      return 'أدخل رقم واتساب';
                    }

                    if (RegExp(r'[A-Za-z]').hasMatch(value)) {
                      return 'رقم واتساب لا يجب أن يحتوي على حروف';
                    }

                    if (digits.length < 10 || digits.length > 15) {
                      return 'أدخل رقم واتساب صحيحًا من 10 إلى 15 رقمًا';
                    }

                    return null;
                  },
                ),
              ],

             
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: governorate,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'المحافظة',
                  prefixIcon: Icon(Icons.location_on_outlined),
                ),
                items: egyptGovernorates
                    .map((item) => DropdownMenuItem(value: item, child: Text(item)))
                    .toList(),
                onChanged: (v) =>
                    setState(() => governorate = v ?? 'القاهرة'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: districtController,
                decoration: const InputDecoration(
                  labelText: 'المركز أو المدينة',
                  prefixIcon: Icon(Icons.location_city_outlined),
                ),
                validator: requiredValidator,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: areaController,
                decoration: const InputDecoration(
                  labelText: 'القرية أو الحي',
                  prefixIcon: Icon(Icons.map_outlined),
                ),
                validator: requiredValidator,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: addressController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'العنوان بالتفصيل',
                  prefixIcon: Icon(Icons.home_outlined),
                ),
                validator: requiredValidator,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: landmarkController,
                decoration: const InputDecoration(
                  labelText: 'أقرب علامة مميزة (اختياري)',
                  prefixIcon: Icon(Icons.place_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: passwordController,
                obscureText: obscurePassword,
                decoration: InputDecoration(
                  labelText: 'اكتب كلمة المرور الخاصة بك',
                  helperText:
                      '8 أحرف على الأقل مع حرف كبير وصغير ورقم ورمز',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    tooltip: obscurePassword ? 'إظهار كلمة المرور' : 'إخفاء كلمة المرور',
                    onPressed: () => setState(() => obscurePassword = !obscurePassword),
                    icon: Icon(obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  ),
                ),
                validator: (v) {
                  if (v == null || v.length < 8) {
                    return 'كلمة المرور يجب ألا تقل عن 8 أحرف';
                  }

                  if (!RegExp(r'[A-Z]').hasMatch(v) ||
                      !RegExp(r'[a-z]').hasMatch(v) ||
                      !RegExp(r'\d').hasMatch(v) ||
                      !RegExp(r'[^A-Za-z0-9]').hasMatch(v)) {
                    return 'أضف حرفًا كبيرًا وصغيرًا ورقمًا ورمزًا';
                  }

                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: confirmPasswordController,
                obscureText: obscureConfirmPassword,
                decoration: InputDecoration(
                  labelText: 'تأكيد كلمة المرور',
                  prefixIcon: const Icon(Icons.lock_reset_outlined),
                  suffixIcon: IconButton(
                    tooltip: obscureConfirmPassword ? 'إظهار كلمة المرور' : 'إخفاء كلمة المرور',
                    onPressed: () => setState(() => obscureConfirmPassword = !obscureConfirmPassword),
                    icon: Icon(obscureConfirmPassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  ),
                ),
                validator: (v) {
                  if (v == null || v.isEmpty) {
                    return 'أعد كتابة كلمة المرور';
                  }

                  if (v != passwordController.text) {
                    return 'كلمتا المرور غير متطابقتين';
                  }

                  return null;
                },
              ),

              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: busy ? null : register,
                  child: Text(busy ? 'جارٍ التسجيل...' : 'إنشاء الحساب'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(silsilaText(silsilaText('التسجيل يعتمد على البريد الإلكتروني وسياسات قاعدة البيانات؛ رقم الهاتف يُحفظ لبيانات التواصل فقط.')),
          style: TextStyle(fontSize: 12, color: Colors.black54),
        ),
      ],
    );
  }

  Widget classificationDropdown(
    String label,
    String? value,
    List<String> choices,
    ValueChanged<String?> onChanged,
  ) {
    return DropdownButtonFormField<String>(
      value: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: choices
          .map((e) => DropdownMenuItem(value: e, child: Text(e)))
          .toList(),
      onChanged: onChanged,
      validator: (v) => v == null ? 'اختر $label' : null,
    );
  }
}


/// توحيد رقم الهاتف إلى صيغة E.164 المطلوبة لمصادقة الهاتف.
/// يدعم أرقام مصر المحلية مثل 010... و02...، والأرقام الدولية.
String normalizeArabicDigits(String input) {
  return input.replaceAllMapped(
    RegExp(r'[٠-٩۰-۹]'),
    (match) {
      final code = match.group(0)!.codeUnitAt(0);
      final digit = code >= 0x0660 && code <= 0x0669
          ? code - 0x0660
          : code - 0x06F0;
      return String.fromCharCode(0x30 + digit);
    },
  );
}

String normalizePhoneForAuth(String input) {
  final asciiInput = normalizeArabicDigits(input.trim());
  final compact = asciiInput.replaceAll(RegExp(r'[\s().-]'), '');
  final digits = compact.replaceAll(RegExp(r'\D'), '');

  if (compact.startsWith('+')) return '+' + digits;
  if (digits.startsWith('00')) return '+' + digits.substring(2);
  if (digits.startsWith('20')) return '+' + digits;
  if (digits.startsWith('0') && (digits.length == 10 || digits.length == 11)) {
    return '+20' + digits.substring(1);
  }
  return '+' + digits;
}

String? requiredValidator(String? value) {
  if (value == null || value.trim().isEmpty) {
    return 'هذا الحقل مطلوب';
  }
  return null;
}

String? passwordValidator(String? value) {
  if (value == null || value.isEmpty) {
    return 'أدخل كلمة المرور';
  }

  if (value.length < 8) {
    return 'يجب ألا تقل كلمة المرور عن 8 أحرف';
  }

  if (!RegExp(r'[A-Z]').hasMatch(value)) {
    return 'أضف حرفًا إنجليزيًا كبيرًا';
  }

  if (!RegExp(r'[a-z]').hasMatch(value)) {
    return 'أضف حرفًا إنجليزيًا صغيرًا';
  }

  if (!RegExp(r'[0-9]').hasMatch(value)) {
    return 'أضف رقمًا واحدًا على الأقل';
  }

  if (!RegExp(r'[^A-Za-z0-9]').hasMatch(value)) {
    return 'أضف رمزًا خاصًا مثل @ أو #';
  }

  return null;
}


class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.initialAccountType});
  final String? initialAccountType;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final email = TextEditingController();
  final password = TextEditingController();
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  bool busy = false;
  bool obscurePassword = true;
  bool rememberEmail = false;
  String activity = activityTypes.isNotEmpty ? activityTypes.first : '';
  String accountType = 'عميل';
  String activityUserType = 'مستخدم رئيسي للنشاط';

  static const _emailKey = 'silsila_login_email';
  static const _legacyPasswordKey = 'silsila_login_password';
  static const _rememberKey = 'silsila_login_remember';

  @override
  void initState() {
    super.initState();
    if (widget.initialAccountType != null && {'مورد','عميل','مندوب','شركة شحن'}.contains(widget.initialAccountType)) {
      accountType = widget.initialAccountType!;
    }
    _loadRememberedCredentials();
  }

  Future<void> _loadRememberedCredentials() async {
    try {
      // Remove passwords stored by older versions; only the email may be remembered.
      await _secureStorage.delete(key: _legacyPasswordKey);
      final remembered = await _secureStorage.read(key: _rememberKey) == 'true';
      if (!remembered) return;
      final savedEmail = await _secureStorage.read(key: _emailKey);
      if (!mounted) return;
      setState(() {
        rememberEmail = true;
        email.text = savedEmail ?? '';
      });
    } catch (_) {
      // A device without secure-storage support can still log in normally.
    }
  }

  Future<void> _saveOrClearCredentials() async {
    try {
      await _secureStorage.delete(key: _legacyPasswordKey);
      if (rememberEmail) {
        await _secureStorage.write(key: _emailKey, value: email.text.trim().toLowerCase());
        await _secureStorage.write(key: _rememberKey, value: 'true');
      } else {
        await _secureStorage.delete(key: _emailKey);
        await _secureStorage.delete(key: _rememberKey);
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(silsilaText(silsilaText('تعذر حفظ إعداد تذكّر البريد على هذا الجهاز.')))),
      );
    }
  }

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> login() async {
    final enteredEmail = email.text.trim().toLowerCase();
    if (enteredEmail.isEmpty || !enteredEmail.contains('@') || password.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(silsilaText(silsilaText('اكتب البريد الإلكتروني الصحيح وكلمة المرور.')))),
      );
      return;
    }
    final client = database;
    if (client == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(silsilaText(silsilaText('الاتصال بالخدمة غير متاح حاليًا. حاول مرة أخرى لاحقًا.')))),
      );
      return;
    }
    setState(() => busy = true);
    try {
      await client.auth.signInWithPassword(
        email: enteredEmail,
        password: password.text,
      );
      await _saveOrClearCredentials();
      if (mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => MainShell(initialActivity: activity)),
          (route) => false,
        );
      }
    } on AuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر تسجيل الدخول: ${error.message}')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(silsilaText(silsilaText('تعذر تسجيل الدخول. راجع البريد الإلكتروني وكلمة المرور.')))),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _sendPasswordReset() async {
    final value = email.text.trim().toLowerCase();
    if (value.isEmpty || !value.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(silsilaText(silsilaText('اكتب البريد الإلكتروني أولًا لاستعادة كلمة المرور.')))),
      );
      return;
    }
    final client = database;
    if (client == null) return;
    try {
      await client.auth.resetPasswordForEmail(value);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(silsilaText(silsilaText('إذا كان البريد مسجلًا، فستصلك رسالة لاستعادة كلمة المرور.')))),
        );
      }
    } on AuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذّر إرسال رسالة الاستعادة: ${error.message}')),
        );
      }
    }
  }

  void _openPage(Widget page, String title) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: SilsilaLanguage.isEnglish ? TextDirection.ltr : TextDirection.rtl,
          child: Scaffold(
            appBar: AppBar(title: Text(title)),
            body: page,
          ),
        ),
      ),
    );
  }

  Widget _accountTypeButton({
    required String label,
    required IconData icon,
  }) {
    final selected = accountType == label;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Material(
          color: selected ? purple : Colors.white,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => accountType = label),
            child: Container(
              constraints: const BoxConstraints(minHeight: 58),
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 7),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: selected ? purple : const Color(0xFFE5DDED)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: orange, size: 17),
                  const SizedBox(width: 3),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: selected ? Colors.white : purple,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const testLoginEnabled = bool.fromEnvironment(
      'SILSILA_TEST_LOGIN',
      defaultValue: false,
    );

    return Directionality(
      textDirection: SilsilaLanguage.isEnglish ? TextDirection.ltr : TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text(silsilaText(silsilaText('تسجيل الدخول'))), centerTitle: true),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                children: [
                  Center(
                    child: SizedBox(
                      height: 100,
                      width: 250,
                      child: const SilsilaWhiteLogo(
                        width: 250,
                        height: 100,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: activityTypes.contains(activity) ? activity : null,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'نوع النشاط',
                      prefixIcon: Icon(Icons.business_center_outlined),
                    ),
                    items: activityTypes
                        .map((item) => DropdownMenuItem<String>(
                              value: item,
                              child: Text(item, overflow: TextOverflow.ellipsis),
                            ))
                        .toList(),
                    onChanged: (value) {
                      if (value != null) setState(() => activity = value);
                    },
                  ),
                  const SizedBox(height: 18),
                  Text(silsilaText(silsilaText('اختار طريقة دخولك')),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w900,
                      color: purple,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _accountTypeButton(label: 'مورد', icon: Icons.inventory_2_outlined),
                      _accountTypeButton(label: 'عميل', icon: Icons.storefront_outlined),
                      _accountTypeButton(label: 'مندوب', icon: Icons.badge_outlined),
                      _accountTypeButton(label: 'شركة شحن', icon: Icons.local_shipping_outlined),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE5DDED)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(silsilaText(silsilaText('تسجيل دخول (نشاط حالي)')),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: purple,
                          ),
                        ),
                        const SizedBox(height: 10),
                        SegmentedButton<String>(
                          segments: [
                            ButtonSegment<String>(
                              value: 'مستخدم رئيسي للنشاط',
                              label: Text(silsilaText(silsilaText('مستخدم رئيسي'))),
                              icon: Icon(Icons.admin_panel_settings_outlined),
                            ),
                            ButtonSegment<String>(
                              value: 'مستخدم فرعي للنشاط',
                              label: Text(silsilaText(silsilaText('مستخدم فرعي'))),
                              icon: Icon(Icons.person_outline),
                            ),
                          ],
                          selected: {activityUserType},
                          showSelectedIcon: false,
                          onSelectionChanged: (values) {
                            setState(() => activityUserType = values.first);
                          },
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: email,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          decoration: const InputDecoration(
                            labelText: 'البريد الإلكتروني المسجل',
                            prefixIcon: Icon(Icons.email_outlined),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: password,
                          obscureText: obscurePassword,
                          autofillHints: const [AutofillHints.password],
                          onSubmitted: (_) => busy ? null : login(),
                          decoration: InputDecoration(
                            labelText: 'اكتب كلمة المرور الخاصة بك',
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              tooltip: obscurePassword
                                  ? 'إظهار كلمة المرور'
                                  : 'إخفاء كلمة المرور',
                              onPressed: () => setState(
                                () => obscurePassword = !obscurePassword,
                              ),
                              icon: Icon(
                                obscurePassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: rememberEmail,
                          activeColor: purple,
                          title: Text(silsilaText(silsilaText('تذكر البريد الإلكتروني')),
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(silsilaText(silsilaText('يتم حفظ البريد فقط؛ لا يتم تخزين كلمة المرور على الجهاز.')),
                            style: TextStyle(fontSize: 12),
                          ),
                          onChanged: (value) => setState(
                            () => rememberEmail = value ?? false,
                          ),
                        ),
                        const SizedBox(height: 8),
                        FilledButton(
                          onPressed: busy ? null : login,
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          child: Text(
                            testLoginEnabled
                                ? 'دخول تجريبي'
                                : (busy ? 'جارٍ الدخول...' : 'دخول'),
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _sendPasswordReset,
                          child: Text(silsilaText(silsilaText('نسيت كلمة المرور؟'))),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => _openPage(
                      RegisterScreen(initialAccountType: accountType, initialActivity: activity),
                      'إنشاء مستخدم جديد',
                    ),
                    icon: const Icon(Icons.person_add_alt_1_rounded),
                    label: Text(silsilaText(silsilaText('إنشاء مستخدم جديد'))),
                  ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: () => _openPage(
                      RegisterScreen(initialAccountType: 'إدارة نشاط', initialActivity: activity),
                      'إنشاء نشاط جديد',
                    ),
                    icon: const Icon(Icons.add_business_rounded),
                    label: Text(silsilaText(silsilaText('إنشاء نشاط جديد'))),
                    style: FilledButton.styleFrom(
                      backgroundColor: orange,
                      foregroundColor: purple,
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(builder: (_) => const MainShell()),
                      (route) => false,
                    ),
                    icon: const Icon(Icons.storefront_outlined),
                    label: Text(silsilaText(silsilaText('استكشاف التطبيق كزائر'))),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class MarketPostsSection extends StatefulWidget {
  const MarketPostsSection({super.key});

  @override
  State<MarketPostsSection> createState() => _MarketPostsSectionState();
}

class _MarketPostsSectionState extends State<MarketPostsSection> {
  late Future<List<Map<String, dynamic>>> postsFuture;

  @override
  void initState() {
    super.initState();
    postsFuture = TraderMarketService().getPosts();
  }

  Future<void> refresh() async {
    final nextFuture = TraderMarketService().getPosts();
    setState(() => postsFuture = nextFuture);
    try {
      await nextFuture;
    } catch (_) {
      // يعرض FutureBuilder رسالة الخطأ وزر إعادة المحاولة.
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: postsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(28),
            child: Center(child: CircularProgressIndicator(color: purple)),
          );
        }
        if (snapshot.hasError) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const Icon(Icons.cloud_off_outlined, size: 38, color: purple),
                  const SizedBox(height: 8),
                  Text(silsilaText(silsilaText('تعذر تحميل إعلانات السوق من قاعدة البيانات.'))),
                  TextButton(
                    onPressed: refresh,
                    child: Text(silsilaText(silsilaText('إعادة المحاولة'))),
                  ),
                ],
              ),
            ),
          );
        }
        final posts = snapshot.data ?? const <Map<String, dynamic>>[];
        if (posts.isEmpty) {
          return Card(
            child: Padding(
              padding: EdgeInsets.all(22),
              child: Center(child: Text(silsilaText(silsilaText('لا توجد إعلانات منشورة حتى الآن.')))),
            ),
          );
        }
        return Column(
          children: posts.map((post) {
            final type = (post['post_type'] ?? '').toString();
            final isBuy = type == 'buy' || type == 'request';
            final color = type == 'transfer' ? const Color(0xFFFF27C3) : isBuy ? purple : orange;
            final title = (post['title'] ?? 'إعلان').toString();
            final details = (post['description'] ?? post['details'] ?? '').toString();
            final quantity = post['quantity'];
            final targetPrice = post['target_price'];
            final category = (post['category'] ?? '').toString();
            final governorate = (post['governorate'] ?? '').toString();
            final contactPhone = (post['contact_phone'] ?? '').toString();
            final ownerPhone = (post['owner_phone'] ?? '').toString();
            final displayPhone = ownerPhone.isNotEmpty ? ownerPhone : contactPhone;
            final subtitle = [
              type == 'transfer' ? 'طلب نقل' : isBuy ? 'عايز أشتري' : 'عايز أبيع',
              if (category.isNotEmpty) 'القسم: $category',
              if (quantity != null) 'الكمية: $quantity ${post['unit'] ?? ''}',
              if (targetPrice != null) 'السعر: $targetPrice جنيه',
              if (governorate.isNotEmpty) governorate,
              if ((post['owner_display_name'] ?? '').toString().isNotEmpty) 'صاحب الطلب: ${post['owner_display_name']}',
              if (displayPhone.isNotEmpty) 'الهاتف: $displayPhone',
              if ((post['owner_address'] ?? '').toString().isNotEmpty) 'العنوان: ${post['owner_address']}',
              if (contactPhone.isNotEmpty && contactPhone != displayPhone) 'للتواصل: $contactPhone',
              details,
            ].where((part) => part.toString().trim().isNotEmpty).join('\n');
            return MarketCard(
              postId: (post['id'] ?? '').toString(),
              postOwnerId: (post['user_id'] ?? '').toString(),
              expiryDate: (post['expires_at'] ?? '').toString(),
              isNegotiable: post['is_negotiable'] == true,
              title: title,
              type: type == 'transfer' ? 'عايز أنقل' : isBuy ? 'عايز أشتري' : 'عايز أبيع',
              details: subtitle,
              ownerDisplayName: (post['owner_display_name'] ?? '').toString(),
              ownerPhone: displayPhone,
              ownerAddress: (post['owner_address'] ?? '').toString(),
              publishedAt: (post['published_at'] ?? post['created_at'] ?? '').toString(),
              color: color,
            );
          }).toList(),
        );
      },
    );
  }
}

class MarketPostScreen extends StatefulWidget {
  const MarketPostScreen({
    super.key,
    this.initialType = 'buy',
    this.availableProducts = const <Product>[],
  });

  final String initialType;
  final List<Product> availableProducts;

  @override
  State<MarketPostScreen> createState() => _MarketPostScreenState();
}

class _MarketPostScreenState extends State<MarketPostScreen> {
  final Set<String> selectedProducts = <String>{};
  final List<Map<String,dynamic>> _marketCategories = [];
  final List<Map<String,dynamic>> _marketProducts = [];
  final Set<String> _expandedCategoryIds = <String>{};
  String? _marketCatalogError;
  final Set<String> _expandedBrandKeys = <String>{};
  final Map<String,TextEditingController> _productQuantities = {};
  final Map<String,TextEditingController> _productPrices = {};
  final Map<String,String> _productUnits = {};
  final Map<String,double> _productUnitFactors = {};
  final Map<String,double> _productBasePrices = {};
  final Map<String,String> _productQuality = {};
  final Set<String> _marketFavoriteIds = <String>{};
  final Set<String> _favoriteUpdatingIds = <String>{};
  Map<String,double> _marketOfferPrices = <String,double>{};
  final Map<String,bool> _productNegotiable = {};
  final Map<String,DateTime> _productExpiryDates = {};
  DateTime? _transportAt;
  bool selectAllProducts = false;

  @override
  void initState() {
    super.initState();
    type = widget.initialType;
    _loadMarketTree();
    _loadPublisherProfile();
  }
  final titleController = TextEditingController();
  final detailsController = TextEditingController();
  final quantityController = TextEditingController();
  final unitController = TextEditingController();
  final priceController = TextEditingController();
  final governorateController = TextEditingController();
  final categoryController = TextEditingController();
  final contactPhoneController = TextEditingController();
  final pickupLocationController = TextEditingController();
  final deliveryLocationController = TextEditingController();
  DateTime? expiryDate;
  bool preferGoodExpiry = true;
  bool preferNearExpiry = false;
  String transferActor = 'seller';
  String freightPayer = 'seller';
  String freightPoint = 'loading';
  bool isNegotiable = false;
  late String type;
  bool busy = false;
  Map<String,dynamic> _publisherProfile = {};
  bool get _publisherIsSupplier { final type=(_publisherProfile['account_type']??'').toString().trim().toLowerCase(); return type=='مورد'||type=='supplier'||type=='vendor'; }
  String get _publisherAccountLabel { final type=(_publisherProfile['account_type']??'').toString().trim().toLowerCase(); if(type=='مورد'||type=='supplier'||type=='vendor')return 'مورد'; if(type=='عميل'||type=='customer'||type=='client')return 'عميل'; return type.isEmpty?'حساب':(_publisherProfile['account_type']??'').toString(); }
  String get _publisherClassification { final value=(_publisherIsSupplier?_publisherProfile['supplier_type']:_publisherProfile['customer_type'])?.toString().trim()??''; return value.isEmpty?'غير مصنف':value; }

  Future<void> _loadPublisherProfile() async {
    try {
      final db = database; final id = db?.auth.currentUser?.id;
      if (db == null || id == null) return;
      final row = await db.from('profiles').select('full_name,phone,whatsapp_phone,address,governorate,district,area,account_type,customer_type,supplier_type,avatar_url').eq('id', id).maybeSingle();
      if (mounted && row != null) setState(() => _publisherProfile = Map<String,dynamic>.from(row));
    } catch (_) {}
  }

  @override
  void dispose() {
    titleController.dispose();
    detailsController.dispose();
    quantityController.dispose();
    unitController.dispose();
    priceController.dispose();
    governorateController.dispose();
    categoryController.dispose();
    contactPhoneController.dispose();
    pickupLocationController.dispose();
    deliveryLocationController.dispose();
    for (final controller in _productQuantities.values) { controller.dispose(); }
    for (final controller in _productPrices.values) { controller.dispose(); }
    super.dispose();
  }


  Future<void> _loadMarketTree() async {
    final client = database;
    if (client == null) return;
    try {
      final userId = client.auth.currentUser?.id;
      String? companyId;
      if (userId != null) {
        try {
          final member = await client.from('erp_company_members')
              .select('company_id').eq('user_id', userId).eq('is_active', true)
              .limit(1).maybeSingle();
          companyId = member?['company_id']?.toString();
        } catch (_) {}
        if (companyId == null || companyId.isEmpty) {
          try {
            final erpUser = await client.from('erp_users')
                .select('company_id').eq('auth_user_id', userId).eq('is_active', true)
                .limit(1).maybeSingle();
            companyId = erpUser?['company_id']?.toString();
          } catch (_) {}
        }
      }

      // Use the ERP catalog: the legacy public.products table is empty,
      // while ERP items and their categories are the actual supplier catalog.
      var categoryQuery = client.from('erp_item_categories')
          .select('id,category_name,parent_id,is_active,show_in_app')
          .eq('is_active', true).eq('show_in_app', true);
      if (companyId != null && companyId.isNotEmpty) {
        categoryQuery = categoryQuery.eq('company_id', companyId);
      }
      final categoryRows = await categoryQuery.order('category_name').limit(3000);

      final products = <Map<String,dynamic>>[];
      const pageSize = 500;
      var offset = 0;
      while (true) {
        var itemQuery = client.from('erp_items')
            .select('id,category_id,brand_id,brand_name,item_code,item_name,base_unit,sale_price,reorder_level,is_active,show_in_app,image_url,image_data,image_mime_type,weight_kg,length_cm,width_cm,height_cm')
            .eq('is_active', true).eq('show_in_app', true);
        if (companyId != null && companyId.isNotEmpty) {
          itemQuery = itemQuery.eq('company_id', companyId);
        }
        final page = await itemQuery.order('item_name').range(offset, offset + pageSize - 1);
        for (final raw in page.whereType<Map>()) {
          final item = Map<String,dynamic>.from(raw);
          products.add({
            'id': item['id'],
            'name': item['item_name'],
            'category_id': item['category_id'],
            'brand_id': item['brand_id'],
            'brand': item['brand_name'],
            'item_code': item['item_code'],
            'unit': item['base_unit'] ?? 'وحدة',
            'price': item['sale_price'],
            'base_price': item['sale_price'],
            'sale_price': item['sale_price'],
            'reorder_level': item['reorder_level'],
            'weight_kg': item['weight_kg'],
            'length_cm': item['length_cm'],
            'width_cm': item['width_cm'],
            'height_cm': item['height_cm'],
            'image_url': item['image_url'],
            'image_data': item['image_data'],
            'image_mime_type': item['image_mime_type'],
          });
        }
        if (page.length < pageSize) break;
        offset += pageSize;
      }
      final itemIds = products.map((product)=>(product['id']??'').toString())
          .where((id)=>id.isNotEmpty).toList();
      final unitRows = <Map<String,dynamic>>[];
      for (var start=0; start<itemIds.length; start+=200) {
        final end = start+200<itemIds.length ? start+200 : itemIds.length;
        try {
          var unitQuery = client.from('erp_item_units')
              .select('item_id,unit_name,conversion_factor,inner_quantity,unit_level,is_base_unit,is_selectable,is_implicit')
              .eq('is_active',true).eq('is_selectable',true);
          if (companyId != null && companyId.isNotEmpty) {
            unitQuery = unitQuery.eq('company_id',companyId);
          }
          final rows = await unitQuery.inFilter('item_id',itemIds.sublist(start,end));
          unitRows.addAll(rows.whereType<Map>().map((row)=>Map<String,dynamic>.from(row)));
        } catch (_) {}
      }
      final unitsByItem = <String,List<Map<String,dynamic>>>{};
      for (final row in unitRows) {
        (unitsByItem[(row['item_id']??'').toString()] ??= <Map<String,dynamic>>[]).add(row);
      }
      for (final product in products) {
        final id=(product['id']??'').toString();
        final options=(unitsByItem[id]??<Map<String,dynamic>>[])
            .where((unit)=>(unit['unit_name']??'').toString().trim().isNotEmpty)
            .toList()
          ..sort((a,b) {
            final factorCompare=((b['conversion_factor'] as num?)?.toDouble()??1)
                .compareTo((a['conversion_factor'] as num?)?.toDouble()??1);
            if(factorCompare!=0)return factorCompare;
            final aBase=a['is_base_unit']==true||(a['unit_name']??'').toString()==(product['unit']??'').toString();
            final bBase=b['is_base_unit']==true||(b['unit_name']??'').toString()==(product['unit']??'').toString();
            return aBase==bBase?0:(aBase?-1:1);
          });
        var keptBaseFactor=false;
        final uniqueOptions=<Map<String,dynamic>>[];
        for(final unit in options) {
          final factor=(unit['conversion_factor'] as num?)?.toDouble()??1;
          if(factor<=0) continue;
          if(factor==1) {
            if(keptBaseFactor)continue;
            keptBaseFactor=true;
          }
          uniqueOptions.add(unit);
        }
        if(!keptBaseFactor) {
          uniqueOptions.add({
            'unit_name':product['unit']??'وحدة',
            'conversion_factor':1,
            'inner_quantity':1,
            'is_base_unit':true,
            'is_selectable':true,
          });
        }
        if(uniqueOptions.isEmpty) {
          uniqueOptions.add({
            'unit_name':product['unit']??'وحدة',
            'conversion_factor':1,
            'inner_quantity':1,
            'is_base_unit':true,
            'is_selectable':true,
          });
        }
        for(var unitIndex=0;unitIndex<uniqueOptions.length;unitIndex++) {
          uniqueOptions[unitIndex]['display_level']=unitIndex==0?'كبرى':unitIndex==uniqueOptions.length-1?'صغرى':'وسطى';
        }
        product['units']=uniqueOptions;
      }
      Map<String,double> offerPrices=<String,double>{};
      Set<String> favoriteKeys=<String>{};
      try { offerPrices=await OfferService().getActiveProductOfferPrices(); } catch (_) {}
      try { favoriteKeys=await FavoriteService().getFavoriteKeys(); } catch (_) {}
      final favoriteIds=favoriteKeys.where((key)=>key.startsWith('product:'))
          .map((key)=>key.substring('product:'.length)).toSet();

      final categoryMaps = categoryRows.whereType<Map>().map((raw) {
        final row = Map<String,dynamic>.from(raw);
        row['name'] = row['category_name'];
        return row;
      }).toList();
      final categoriesById = <String,Map<String,dynamic>>{
        for (final row in categoryMaps) (row['id'] ?? '').toString(): row,
      };
      final visibleProducts = products.where((product) =>
        categoriesById.containsKey((product['category_id'] ?? '').toString())).toList();
      final retainedCategoryIds = <String>{};
      for (final product in visibleProducts) {
        Map<String,dynamic>? current = categoriesById[(product['category_id'] ?? '').toString()];
        final visited = <String>{};
        while (current != null) {
          final currentId = (current['id'] ?? '').toString();
          if (!visited.add(currentId)) break;
          retainedCategoryIds.add(currentId);
          final parentId = (current['parent_id'] ?? '').toString();
          current = parentId.isEmpty || parentId == 'null' ? null : categoriesById[parentId];
        }
      }
      final visibleCategories = categoryMaps.where((row) =>
        retainedCategoryIds.contains((row['id'] ?? '').toString())).toList();
      if (!mounted) return;
      setState(() {
        _marketCategories..clear()..addAll(visibleCategories);
        _marketProducts..clear()..addAll(visibleProducts);
        _marketOfferPrices = offerPrices;
        _marketFavoriteIds..clear()..addAll(favoriteIds);
        _marketCatalogError = visibleProducts.isEmpty && widget.availableProducts.isEmpty
          ? 'لا توجد أصناف نشطة ومفعّل لها «إظهار في التطبيق» في كتالوج الشركة الحالي.'
          : null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _marketCatalogError = 'تعذر تحميل كتالوج أصناف الشركة. راجع اتصال الحساب وصلاحية عرض الأصناف في التطبيق.');
    }
  }

  Uint8List? _marketImageBytes(dynamic value) {
    if (value == null) return null;
    final raw = value.toString();
    final prefix = raw.startsWith(r'\\x') ? 3 : raw.startsWith(r'\x') ? 2 : 0;
    if (prefix == 0 || raw.length <= prefix || (raw.length - prefix).isOdd) return null;
    try {
      return Uint8List.fromList(List<int>.generate(
        (raw.length - prefix) ~/ 2,
        (index) => int.parse(raw.substring(prefix + index * 2, prefix + index * 2 + 2), radix: 16),
      ));
    } catch (_) {
      return null;
    }
  }

  String? _marketCategoryParentId(Map<String,dynamic> row) {
    final value = (row['parent_id'] ?? '').toString().trim();
    return value.isEmpty || value == 'null' ? null : value;
  }
  String _marketCategoryId(Map<String,dynamic> row) => (row['id'] ?? '').toString();

  List<Map<String,dynamic>> _marketCategoryChildren(String? parentId) =>
      _marketCategories.where((row) => _marketCategoryParentId(row) == parentId).toList();

  List<Map<String,dynamic>> _marketDescendantProducts(String categoryId, [Set<String>? visited]) {
    final seen = visited ?? <String>{};
    if (!seen.add(categoryId)) return <Map<String,dynamic>>[];
    final rows = <Map<String,dynamic>>[]
      ..addAll(_marketProducts.where((product) => (product['category_id'] ?? '').toString() == categoryId));
    for (final child in _marketCategoryChildren(categoryId)) {
      rows.addAll(_marketDescendantProducts(_marketCategoryId(child), seen));
    }
    return rows;
  }

  Widget _marketCategoryNode(Map<String,dynamic> category, int depth) {
    final id = _marketCategoryId(category);
    final expanded = _expandedCategoryIds.contains(id);
    final children = _marketCategoryChildren(id);
    final products = _marketProducts.where((product) => (product['category_id'] ?? '').toString() == id).toList();
    final descendants = _marketDescendantProducts(id);
    final selectedCount = descendants.where((product) {
      final productId = (product['id'] ?? '').toString();
      final key = productId.isEmpty ? (product['name'] ?? '').toString() : productId;
      return selectedProducts.contains(key);
    }).length;
    final color = depth == 0 ? purple : depth == 1 ? orange : const Color(0xFFFF27C3);
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Padding(
        padding: EdgeInsetsDirectional.only(start: depth * 10.0),
        child: Container(
          decoration: BoxDecoration(
            color: depth == 0 ? const Color(0xFFF5EFFB) : Colors.white,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: const Color(0xFFE8DDF2)),
          ),
          child: Row(children:[
            Checkbox(
              tristate: true,
              value: selectedCount == 0 ? false : selectedCount == descendants.length ? true : null,
              onChanged: (value) => setState(() => _selectMarketProducts(descendants, value == true)),
            ),
            IconButton(
              tooltip: expanded ? 'طي الفئة' : 'فتح الفئة',
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() => expanded ? _expandedCategoryIds.remove(id) : _expandedCategoryIds.add(id)),
              icon: Icon(expanded ? Icons.expand_more : Icons.chevron_left, color: color, size: 20),
            ),
            Expanded(
              child: InkWell(
                onTap: () => setState(() => expanded ? _expandedCategoryIds.remove(id) : _expandedCategoryIds.add(id)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    '${(category['name'] ?? '').toString()} (${descendants.length})',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: depth == 0 ? 15 : 13),
                  ),
                ),
              ),
            ),
            TextButton(
              onPressed: () => setState(() => _selectMarketProducts(descendants, true)),
              child: const Text('تحديد'),
            ),
          ]),
        ),
      ),
      if(expanded)..._marketBrandGroups(products).entries.map((entry)=>_marketBrandNode(entry.key,entry.value)),
      if(expanded)...children.map((child)=>_marketCategoryNode(child,depth+1)),
    ]);
  }

  Map<String,List<Map<String,dynamic>>> _marketBrandGroups(List<Map<String,dynamic>> products) {
    final groups=<String,List<Map<String,dynamic>>>{};
    for(final product in products) { final brand=(product['brand'] ?? product['brand_name'] ?? '').toString().trim(); final label=brand.isEmpty?'بدون ماركة':brand; (groups[label] ??= <Map<String,dynamic>>[]).add(product); }
    final keys=groups.keys.toList()..sort((a,b)=>a=='بدون ماركة'?1:b=='بدون ماركة'?-1:a.compareTo(b));
    return {for(final key in keys) key:groups[key]!};
  }

  double _marketNumber(dynamic value, [double fallback = 0]) {
    if (value is num) return value.toDouble();
    return double.tryParse((value ?? '').toString()) ?? fallback;
  }

  List<Map<String,dynamic>> _marketUnitOptions(Map<String,dynamic> product) {
    final raw = product['units'];
    if (raw is List) {
      final rows = raw.whereType<Map>().map((row)=>Map<String,dynamic>.from(row)).toList();
      if (rows.isNotEmpty) return rows;
    }
    return <Map<String,dynamic>>[{
      'unit_name':product['unit']??'وحدة',
      'conversion_factor':1,
      'inner_quantity':1,
      'is_base_unit':true,
      'is_selectable':true,
    }];
  }

  void _selectMarketProducts(List<Map<String,dynamic>> products, bool selected) {
    for(final product in products) {
      final id=(product['id']??'').toString();
      final name=(product['name']??'').toString();
      final key=id.isEmpty?name:id;
      if(selected) {
        selectedProducts.add(key);
        final options=_marketUnitOptions(product);
        final defaultUnit=options.first;
        final factor=_marketNumber(defaultUnit['conversion_factor'],1);
        final originalBasePrice=_marketNumber(product['base_price']??product['price']);
        final activeOffer=_marketOfferPrices[id];
        final effectiveBasePrice=activeOffer!=null&&activeOffer>0&&activeOffer<originalBasePrice?activeOffer:originalBasePrice;
        _productQuantities.putIfAbsent(key,()=>TextEditingController(text:'1'));
        _productBasePrices[key]=effectiveBasePrice;
        _productUnitFactors[key]=factor;
        _productPrices.putIfAbsent(key,()=>TextEditingController(text:(effectiveBasePrice*factor).toStringAsFixed(2)));
        _productUnits[key]=(defaultUnit['unit_name']??product['unit']??'وحدة').toString();
        _productQuality[key]='good';
        _productNegotiable[key]=false;
      } else {
        selectedProducts.remove(key);
      }
    }
    selectAllProducts=_marketProducts.isNotEmpty&&selectedProducts.length==_marketProducts.length;
  }

  Future<void> _toggleMarketFavorite(String productId) async {
    if(productId.isEmpty||_favoriteUpdatingIds.contains(productId)) return;
    final wasFavorite=_marketFavoriteIds.contains(productId);
    setState(() {
      _favoriteUpdatingIds.add(productId);
      if(wasFavorite){_marketFavoriteIds.remove(productId);}else{_marketFavoriteIds.add(productId);}
    });
    try {
      await FavoriteService().setProductFavorite(productId:productId,favorite:!wasFavorite);
    } catch (_) {
      if(mounted) setState(() {
        if(wasFavorite){_marketFavoriteIds.add(productId);}else{_marketFavoriteIds.remove(productId);}
      });
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content:Text('تعذر تحديث المفضلة. تأكد من تسجيل الدخول.')),
      );
    } finally {
      if(mounted) setState(()=>_favoriteUpdatingIds.remove(productId));
    }
  }

  void _adjustMarketQuantity(String key, double delta) {
    final controller=_productQuantities[key];
    if(controller==null) return;
    final current=double.tryParse(controller.text.trim())??1;
    final next=(current+delta).clamp(1,999999);
    controller.text=next.toStringAsFixed(next==next.roundToDouble()?0:3);
  }

  Widget _marketBrandNode(String brand, List<Map<String,dynamic>> products) {
    final key='brand:'+brand+':'+products.map((p)=>(p['id']??'').toString()).join(',');
    final expanded=_expandedBrandKeys.contains(key);
    final selectedCount=products.where((product) {
      final id=(product['id']??'').toString();
      final productKey=id.isEmpty?(product['name']??'').toString():id;
      return selectedProducts.contains(productKey);
    }).length;
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 16),
      child: Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFFFF27C3).withValues(alpha:.045),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(children:[
            Checkbox(
              tristate: true,
              value: selectedCount==0 ? false : selectedCount==products.length ? true : null,
              onChanged: (value) => setState(() => _selectMarketProducts(products,value==true)),
            ),
            IconButton(
              tooltip: expanded ? 'طي الماركة' : 'فتح الماركة',
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() => expanded ? _expandedBrandKeys.remove(key) : _expandedBrandKeys.add(key)),
              icon: Icon(expanded?Icons.expand_more:Icons.chevron_left,color:const Color(0xFFFF27C3),size:18),
            ),
            Expanded(child: InkWell(
              onTap:()=>setState(()=>expanded?_expandedBrandKeys.remove(key):_expandedBrandKeys.add(key)),
              child: Text(brand,style:const TextStyle(color:Color(0xFFFF27C3),fontWeight:FontWeight.w800)),
            )),
            Text('$selectedCount/${products.length}',style:const TextStyle(fontSize:10,color:Colors.black54)),
            TextButton(onPressed:()=>setState(()=>_selectMarketProducts(products,true)),child:const Text('تحديد')),
          ]),
        ),
        if(expanded)...products.map(_marketProductNode),
      ]),
    );
  }

  Widget _marketProductNode(Map<String,dynamic> product) {
    final id=(product['id']??'').toString();
    final name=(product['name']??'').toString();
    final key=id.isEmpty?name:id;
    final selected=selectedProducts.contains(key);
    final imageBytes=_marketImageBytes(product['image_data']);
    final units=_marketUnitOptions(product);
    final originalBasePrice=_marketNumber(product['base_price']??product['price']);
    final offerBasePrice=_marketOfferPrices[id];
    final hasOffer=offerBasePrice!=null&&offerBasePrice>0&&offerBasePrice<originalBasePrice;
    final effectiveBasePrice=hasOffer?offerBasePrice:originalBasePrice;
    final selectedBasePrice=_productBasePrices[key]??effectiveBasePrice;
    final selectedFactor=_productUnitFactors[key]??_marketNumber(units.first['conversion_factor'],1);
    final selectedUnit=_productUnits[key]??(units.first['unit_name']??product['unit']??'وحدة').toString();
    final displayPrice=selectedBasePrice*selectedFactor;
    final enteredUnitPrice=double.tryParse(_productPrices[key]?.text.trim()??'')??displayPrice;
    final weight=_marketNumber(product['weight_kg']);
    final reorderLevel=_marketNumber(product['reorder_level']);
    final innerCount=_marketNumber(units.firstWhere(
      (unit)=>(unit['unit_name']??'').toString()==selectedUnit,
      orElse:()=>units.first,
    )['inner_quantity']??selectedFactor,selectedFactor);
    final dimensions=[
      if(_marketNumber(product['length_cm'])>0)'طول ${_marketNumber(product['length_cm']).toStringAsFixed(1)} سم',
      if(_marketNumber(product['width_cm'])>0)'عرض ${_marketNumber(product['width_cm']).toStringAsFixed(1)} سم',
      if(_marketNumber(product['height_cm'])>0)'ارتفاع ${_marketNumber(product['height_cm']).toStringAsFixed(1)} سم',
    ].join(' • ');
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Row(children:[
        Checkbox(visualDensity:VisualDensity.compact,value:selected,onChanged:(value)=>setState(()=>_selectMarketProducts([product],value==true))),
        ClipRRect(borderRadius:BorderRadius.circular(8),child:Container(width:48,height:48,color:Colors.white,child:imageBytes!=null?Image.memory(imageBytes,fit:BoxFit.cover):((product['image_url']??'').toString().trim().isEmpty?const Icon(Icons.inventory_2_outlined,color:purple):Image.network(product['image_url'].toString(),fit:BoxFit.cover,errorBuilder:(_,__,___)=>const Icon(Icons.inventory_2_outlined,color:purple))))),
        const SizedBox(width:7),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(name,style:const TextStyle(fontWeight:FontWeight.w800)),
          Text('كود: ${product['item_code']??'—'} • الوحدة الأساسية: ${product['unit']??'وحدة'}',style:const TextStyle(fontSize:10,color:Colors.black54)),
          if(weight>0||dimensions.isNotEmpty||reorderLevel>0) Text([if(weight>0)'الوزن ${weight.toStringAsFixed(2)} كجم',if(dimensions.isNotEmpty)dimensions,if(reorderLevel>0)'حد إعادة الطلب ${reorderLevel.toStringAsFixed(2)}'].join(' • '),style:const TextStyle(fontSize:10,color:Colors.black54)),
        ])),
        IconButton(tooltip:_marketFavoriteIds.contains(id)?'إزالة من المفضلة':'إضافة للمفضلة',onPressed:_favoriteUpdatingIds.contains(id)?null:()=>_toggleMarketFavorite(id),icon:Icon(_marketFavoriteIds.contains(id)?Icons.favorite:Icons.favorite_border,color:_marketFavoriteIds.contains(id)?Colors.red:purple,size:20)),
        IconButton(tooltip:selected?'إزالة من الطلب':'إضافة للطلب',onPressed:()=>setState(()=>_selectMarketProducts([product],!selected)),icon:Icon(selected?Icons.shopping_cart_checkout:Icons.add_shopping_cart,color:orange,size:21)),
      ]),
      Padding(padding:const EdgeInsetsDirectional.only(start:42,end:4,bottom:4),child:Wrap(spacing:8,runSpacing:3,crossAxisAlignment:WrapCrossAlignment.center,children:[
        if(hasOffer)Container(padding:const EdgeInsets.symmetric(horizontal:7,vertical:3),decoration:BoxDecoration(color:orange.withValues(alpha:.15),borderRadius:BorderRadius.circular(6)),child:const Text('عرض خاص',style:TextStyle(color:Color(0xFF9A5700),fontWeight:FontWeight.w800,fontSize:10))),
        Text('السعر الأساسي: ',style:const TextStyle(fontSize:10,color:Colors.black54)),
        if(hasOffer)Text('${(originalBasePrice*selectedFactor).toStringAsFixed(2)} ج.م',style:const TextStyle(fontSize:11,color:Colors.black54,decoration:TextDecoration.lineThrough)),
        Text('${(effectiveBasePrice*selectedFactor).toStringAsFixed(2)} ج.م',style:TextStyle(fontSize:12,fontWeight:FontWeight.w900,color:hasOffer?Colors.green.shade800:purple)),
        Text('سعر الوحدة الصغرى: ${effectiveBasePrice.toStringAsFixed(2)} ج.م',style:const TextStyle(fontSize:10,color:Colors.black54)),
      ])),
      if(selected)Padding(padding:const EdgeInsetsDirectional.only(start:42,bottom:9,end:4),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Wrap(spacing:8,runSpacing:7,crossAxisAlignment:WrapCrossAlignment.center,children:[
          SizedBox(width:170,child:DropdownButtonFormField<String>(
            value:units.any((unit)=>(unit['unit_name']??'').toString()==selectedUnit)?selectedUnit:(units.first['unit_name']??product['unit']??'وحدة').toString(),
            isExpanded:true,
            decoration:const InputDecoration(labelText:'الوحدة',isDense:true,border:OutlineInputBorder()),
            items:units.map((unit){
              final unitName=(unit['unit_name']??'وحدة').toString();
              final factor=_marketNumber(unit['conversion_factor'],1);
              final count=_marketNumber(unit['inner_quantity'],factor);
              final level=(unit['display_level']??'').toString();
              final label='$unitName ${level.isEmpty?'':'• $level'}${factor>1?' (${count.toStringAsFixed(count==count.roundToDouble()?0:2)} × ${product['unit']??'وحدة'})':''}';
              return DropdownMenuItem<String>(value:unitName,child:Text(label,overflow:TextOverflow.ellipsis));
            }).toList(),
            onChanged:(value){
              if(value==null)return;
              final chosen=units.firstWhere((unit)=>(unit['unit_name']??'').toString()==value,orElse:()=>units.first);
              final factor=_marketNumber(chosen['conversion_factor'],1);
              setState((){
                _productUnits[key]=value;
                _productUnitFactors[key]=factor;
                _productPrices[key]?.text=(selectedBasePrice*factor).toStringAsFixed(2);
              });
            },
          )),
          SizedBox(width:155,child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            const Text('الكمية',style:TextStyle(fontSize:10,color:Colors.black54)),
            Row(mainAxisSize:MainAxisSize.min,children:[
              IconButton(visualDensity:VisualDensity.compact,constraints:const BoxConstraints(minWidth:30,minHeight:30),padding:EdgeInsets.zero,onPressed:()=>setState(()=>_adjustMarketQuantity(key,-1)),icon:const Icon(Icons.remove_circle_outline,size:19)),
              SizedBox(width:66,child:TextField(controller:_productQuantities[key],keyboardType:const TextInputType.numberWithOptions(decimal:true),textAlign:TextAlign.center,decoration:const InputDecoration(hintText:'1',isDense:true,border:OutlineInputBorder(),contentPadding:EdgeInsets.symmetric(horizontal:4,vertical:7)))),
              IconButton(visualDensity:VisualDensity.compact,constraints:const BoxConstraints(minWidth:30,minHeight:30),padding:EdgeInsets.zero,onPressed:()=>setState(()=>_adjustMarketQuantity(key,1)),icon:const Icon(Icons.add_circle_outline,size:19)),
            ]),
          ])),
          SizedBox(width:135,child:TextField(controller:_productPrices[key],keyboardType:const TextInputType.numberWithOptions(decimal:true),onChanged:(_)=>setState((){}),decoration:const InputDecoration(labelText:'سعر الوحدة المحددة',isDense:true,border:OutlineInputBorder()))),
        ]),
        Text('عدد الوحدات الداخلية: ${innerCount.toStringAsFixed(innerCount==innerCount.roundToDouble()?0:2)} • السعر المحسوب للوحدة الصغرى: ${(enteredUnitPrice/selectedFactor).toStringAsFixed(2)} ج.م',style:const TextStyle(fontSize:10,color:Colors.black54)),
        Wrap(spacing:8,runSpacing:4,children:[
          FilterChip(label:const Text('قابل للتفاوض'),selected:_productNegotiable[key]==true,onSelected:(value)=>setState(()=>_productNegotiable[key]=value)),
          FilterChip(label:const Text('صلاحية جيدة'),selected:(_productQuality[key]??'good')=='good',onSelected:(value)=>setState(()=>_productQuality[key]=value?'good':'near_expiry')),
          FilterChip(label:const Text('صلاحية قريبة'),selected:(_productQuality[key]??'good')=='near_expiry',onSelected:(value)=>setState(()=>_productQuality[key]=value?'near_expiry':'good')),
        ]),
      ])),
      if(selected&&type=='sell'&&(_productQuality[key]??'good')=='near_expiry')ListTile(contentPadding:const EdgeInsetsDirectional.only(start:42),dense:true,title:const Text('تاريخ انتهاء الصلاحية'),subtitle:Text(_productExpiryDates[key]?.toIso8601String().split('T').first??'مطلوب عند اختيار صلاحية قريبة'),trailing:IconButton(icon:const Icon(Icons.calendar_month),onPressed:()async{final now=DateTime.now();final d=await showDatePicker(context:context,firstDate:DateTime(now.year,now.month,now.day),lastDate:DateTime(2100),initialDate:_productExpiryDates[key]??now.add(const Duration(days:30)));if(d!=null)setState(()=>_productExpiryDates[key]=d);})),
    ]);
  }
  Future<void> savePost() async {
    if (titleController.text.trim().isEmpty ||
        detailsController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(silsilaText(silsilaText('أدخل عنوان الإعلان والتفاصيل.')))),
      );
      return;
    }

    final quantityText = quantityController.text.trim();
    final priceText = priceController.text.trim();
    final contactText = contactPhoneController.text.trim();
    final normalizedContact = contactText.isEmpty ? null : normalizePhoneForAuth(contactText);
    final quantity = quantityText.isEmpty ? null : double.tryParse(quantityText);
    final targetPrice = priceText.isEmpty ? null : double.tryParse(priceText);
    if (contactText.isNotEmpty &&
        !RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(normalizedContact ?? '')) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(silsilaText(silsilaText('أدخل رقم تواصل صحيحًا أو اترك الحقل فارغًا.')))),
      );
      return;
    }
    if ((quantityText.isNotEmpty && (quantity == null || !quantity.isFinite || quantity <= 0)) ||
        (priceText.isNotEmpty && (targetPrice == null || !targetPrice.isFinite || targetPrice < 0))) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(silsilaText(silsilaText('راجع الكمية والسعر؛ يجب إدخال أرقام صحيحة.')))),
      );
      return;
    }

    final itemsData = <Map<String,dynamic>>[];
    for (final selectedKey in selectedProducts) {
      final matches = _marketProducts.where((p)=>(p['id']??'').toString()==selectedKey || ((p['id']??'').toString().isEmpty && (p['name']??'').toString()==selectedKey)).toList();
      final product = matches.isEmpty ? null : matches.first;
      final name = (product?['name'] ?? selectedKey).toString();
      final qtyText = _productQuantities[selectedKey]?.text.trim() ?? '1';
      final qty = double.tryParse(qtyText);
      final price = double.tryParse(_productPrices[selectedKey]?.text.trim() ?? '0');
      if (qty == null || !qty.isFinite || qty <= 0 || qty > 9999.999 ||
          ((qty * 1000).roundToDouble() - qty * 1000).abs() > 0.000001 ||
          price == null || !price.isFinite || price < 0) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('راجع كمية وسعر كل صنف؛ الكمية حتى 4 أرقام و3 منازل عشرية.')));
        return;
      }
      if (type == 'sell' && (_productQuality[selectedKey] ?? 'good') == 'near_expiry' && _productExpiryDates[selectedKey] == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('حدد تاريخ انتهاء الصلاحية للصنف: $name')),
        );
        return;
      }
      final unitFactor=(_productUnitFactors[selectedKey]??1).clamp(0.000001,1000000).toDouble();
      final smallUnitPrice=double.parse((price/unitFactor).toStringAsFixed(2));
      final selectedUnitName=_productUnits[selectedKey] ?? product?['unit'] ?? 'وحدة';
      final unitRows=(product?['units'] as List?)?.whereType<Map>().toList()??const <Map>[];
      final selectedUnitRow=unitRows.where((row)=>(row['unit_name']??'').toString()==selectedUnitName).toList();
      final innerQuantity=selectedUnitRow.isEmpty?unitFactor:_marketNumber(selectedUnitRow.first['inner_quantity'],unitFactor);
      final activeOffer=_marketOfferPrices[selectedKey];
      itemsData.add({
        'product_id':product?['id'],'product_name':name,'quantity':qty,
        'unit':selectedUnitName,
        'unit_factor':unitFactor,
        'base_unit_quantity':qty*unitFactor,
        'inner_quantity':innerQuantity,
        'base_unit':product?['unit'],
        'base_unit_price':smallUnitPrice,
        'small_unit_price':smallUnitPrice,
        'original_price':product==null?price:_marketNumber(product['base_price']??product['price'])*unitFactor,
        'offer_price':activeOffer==null?null:activeOffer*unitFactor,
        'is_offer':activeOffer!=null&&product!=null&&activeOffer<_marketNumber(product['base_price']??product['price']),
        'weight_kg':product?['weight_kg'],
        'price':price,
        'is_negotiable':_productNegotiable[selectedKey]??isNegotiable,
        'quality_preference':_productQuality[selectedKey]??'good',
        'expiry_condition_date':_productExpiryDates[selectedKey]?.toIso8601String().split('T').first,
      });
    }
    if (itemsData.isEmpty && selectedProducts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('اختر صنفًا واحدًا على الأقل.')));
      return;
    }
    setState(() => busy = true);
    try {
      final preview = await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
        title:Text(type=='buy'?'معاينة طلب عايز أشتري':type=='transfer'?'معاينة طلب عايز أنقل':'معاينة طلب عايز أبيع'),
        content:SizedBox(width:480,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text(titleController.text.trim(),style:const TextStyle(fontWeight:FontWeight.bold)),
          Text(detailsController.text.trim()),
          const Divider(),
          ...itemsData.map((item)=>ListTile(contentPadding:const EdgeInsets.all(0),title:Text(item['product_name'].toString()),subtitle:Text('${item['quantity']} ${item['unit']} • ${item['price']} ج.م'))),
        ]))),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('تعديل')),TextButton(onPressed:()=>Navigator.pop(ctx,null),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('تأكيد ونشر'))],
      ));
      if (preview != true) return;
      await TraderMarketService().createPost(
        title: titleController.text.trim(),
        description: [
          detailsController.text.trim(),
          if (itemsData.isNotEmpty) 'الأصناف: ' + itemsData.map((p)=>p['product_name'].toString()).join('، '),
        ].join('\n'),
        postType: type,
        activityType: 'مواد غذائية',
        quantity: itemsData.fold<double>(0,(sum,item)=>sum+(item['quantity'] as double)),
        unit: itemsData.length==1?itemsData.first['unit'] as String:null,
        targetPrice: itemsData.length==1?itemsData.first['price'] as double:targetPrice,
        governorate: governorateController.text.trim().isEmpty ? null : governorateController.text.trim(),
        category: categoryController.text.trim().isEmpty ? null : categoryController.text.trim(),
        contactPhone: (_publisherProfile['phone'] ?? '').toString().trim().isEmpty ? null : normalizePhoneForAuth((_publisherProfile['phone'] ?? '').toString()),
        durationHours: 24,
        requestedAt: type == 'transfer' ? _transportAt : null,
        itemsData: itemsData,
        qualityPreference: itemsData.any((item)=>item['quality_preference']=='near_expiry') ? 'near_expiry' : 'good',
        expiryConditionDate: null,
        sellerBuyerRole: type == 'transfer' ? transferActor : null,
        freightPayer: type == 'transfer' ? freightPayer : null,
        freightCollectionPoint: type == 'transfer' ? freightPoint : null,
        pickupLocation: pickupLocationController.text.trim(),
        deliveryLocation: deliveryLocationController.text.trim(),
        isNegotiable: isNegotiable,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تم نشر الطلب وتسجيل وقت النشر.')));
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(silsilaText(silsilaText('تعذر نشر الإعلان. تأكد من تسجيل الدخول وإعداد قاعدة البيانات.'))),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(width:double.infinity,padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:type=='buy'?purple:type=='transfer'?const Color(0xFFFF27C3):orange,borderRadius:BorderRadius.circular(14)),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Text(type=='buy'?'عايز أشتري':type=='transfer'?'عايز أنقل':'عايز أبيع',textAlign:TextAlign.center,style:const TextStyle(color:Colors.white,fontWeight:FontWeight.bold,fontSize:18)),
            const SizedBox(height:9),
            Row(crossAxisAlignment:CrossAxisAlignment.center,children:[
              ClipRRect(borderRadius:BorderRadius.circular(12),child:Container(width:58,height:58,color:Colors.white,child:(_publisherProfile['avatar_url']??'').toString().trim().isEmpty?const Icon(Icons.person,color:purple,size:34):Image.network(_publisherProfile['avatar_url'].toString(),fit:BoxFit.cover,errorBuilder:(_,__,___)=>const Icon(Icons.person,color:purple,size:34)))),
              const SizedBox(width:9),
              Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Text((_publisherProfile['full_name']??'حساب المستخدم').toString(),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w800)),
                Text([_publisherProfile['governorate'],_publisherProfile['district'],_publisherProfile['area'],_publisherProfile['address']].where((v)=>v!=null&&v.toString().trim().isNotEmpty).join(' - '),maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontSize:10)),
                Wrap(spacing:12,children:[Text('موبايل 1: '+(_publisherProfile['phone']??'—').toString(),style:const TextStyle(color:Colors.white,fontSize:10)),Text('موبايل 2: '+(_publisherProfile['whatsapp_phone']??'—').toString(),style:const TextStyle(color:Colors.white,fontSize:10))]),
              ])),
              const SizedBox(width:10),
              Column(crossAxisAlignment:CrossAxisAlignment.end,children:[
                Text(_publisherAccountLabel,style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w900)),
                Text(_publisherClassification,style:const TextStyle(color:Colors.white,fontSize:10)),
              ]),
            ]),
          ])),
          const SizedBox(height: 12),
          TextField(controller: titleController, decoration: const InputDecoration(labelText: 'عنوان الطلب')),
          const SizedBox(height: 10),
          TextField(
            controller: detailsController,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'الملاحظات أو التفاصيل'),
          ),
          if (_marketCatalogError != null) Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Text(_marketCatalogError!,style:const TextStyle(color:Colors.red,fontSize:12))),
          if (widget.availableProducts.isNotEmpty || _marketProducts.isNotEmpty || _marketCategories.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: Text(silsilaText(silsilaText('اختيار الأصناف')), style: TextStyle(fontWeight: FontWeight.bold))),
              TextButton(
                onPressed: () => setState(() {
                  selectAllProducts = !selectAllProducts;
                  selectedProducts.clear();
                  if(selectAllProducts) { if(_marketProducts.isNotEmpty) { _selectMarketProducts(_marketProducts,true); } else { selectedProducts.addAll(widget.availableProducts.map((p)=>p.name)); } }
                }),
                child: Text(selectAllProducts ? 'إلغاء تحديد الكل' : 'تحديد الكل'),
              ),
            ]),
            if (_marketCategories.isNotEmpty) ..._marketCategories.where((category) { final parentId=_marketCategoryParentId(category); return parentId==null || !_marketCategories.any((candidate)=>_marketCategoryId(candidate)==parentId); }).map((category) => _marketCategoryNode(category, 0))
            else if (_marketProducts.isNotEmpty) ..._marketProducts.map(_marketProductNode)
            else ...widget.availableProducts.map((product) => CheckboxListTile(dense:true,contentPadding:const EdgeInsets.all(0),value:selectedProducts.contains(product.name),title:Text(product.name),subtitle:Text(product.category),onChanged:(checked)=>setState((){if(checked==true){selectedProducts.add(product.name);}else{selectedProducts.remove(product.name);}selectAllProducts=selectedProducts.length==widget.availableProducts.length;}))),
          ],
          const SizedBox(height: 12),

          const SizedBox(height: 12),
          TextField(
            controller: quantityController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'الكمية (اختياري)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: unitController,
            decoration: const InputDecoration(labelText: 'وحدة القياس (كرتونة، كيلو...)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: priceController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: type == 'buy' ? 'السعر المستهدف بالجنيه (اختياري)' : 'سعر العرض بالجنيه (اختياري)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: categoryController,
            decoration: const InputDecoration(labelText: 'القسم أو الصنف (اختياري)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: governorateController,
            decoration: const InputDecoration(labelText: 'المحافظة (اختياري)'),
          ),
          const SizedBox(height: 12),
          const SizedBox(height: 8),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: isNegotiable, onChanged: (value) => setState(() => isNegotiable = value), title: Text(silsilaText(silsilaText('السعر قابل للتفاوض البسيط'))), subtitle: Text(silsilaText(silsilaText('يمكن للطرف الآخر إرسال سعر مقترح للموافقة أو الرفض أو التعديل.')))),
          if (type == 'transfer') ...[
            const SizedBox(height: 8),
            const Text('بيانات النقل', style: TextStyle(color: Color(0xFFFF27C3), fontWeight: FontWeight.bold)),
            ListTile(contentPadding:const EdgeInsets.all(0),title:const Text('موعد النقل المطلوب'),subtitle:Text(_transportAt==null?'حدد تاريخ ووقت التحميل':_transportAt!.toLocal().toString()),trailing:IconButton(icon:const Icon(Icons.schedule),onPressed:()async{final d=await showDatePicker(context:context,firstDate:DateTime.now(),lastDate:DateTime(2100),initialDate:_transportAt??DateTime.now());if(d==null||!mounted)return;final t=await showTimePicker(context:context,initialTime:TimeOfDay.fromDateTime(_transportAt??DateTime.now()));if(t!=null)setState(()=>_transportAt=DateTime(d.year,d.month,d.day,t.hour,t.minute));})),
            DropdownButtonFormField<String>(value:transferActor,decoration:const InputDecoration(labelText:'مقدم الطلب بصفته'),items:const [DropdownMenuItem(value:'seller',child:Text('البائع')),DropdownMenuItem(value:'buyer',child:Text('المشتري'))],onChanged:(v)=>setState(()=>transferActor=v??'seller')),
            DropdownButtonFormField<String>(value:freightPayer,decoration:const InputDecoration(labelText:'النولون على'),items:const [DropdownMenuItem(value:'seller',child:Text('البائع')),DropdownMenuItem(value:'buyer',child:Text('المشتري'))],onChanged:(v)=>setState(()=>freightPayer=v??'seller')),
            DropdownButtonFormField<String>(value:freightPoint,decoration:const InputDecoration(labelText:'وقت حساب النولون'),items:const [DropdownMenuItem(value:'loading',child:Text('وقت التحميل')),DropdownMenuItem(value:'unloading',child:Text('وقت التنزيل'))],onChanged:(v)=>setState(()=>freightPoint=v??'loading')),
            TextField(controller:pickupLocationController,decoration:const InputDecoration(labelText:'مكان التحميل')),
            TextField(controller:deliveryLocationController,decoration:const InputDecoration(labelText:'مكان التنزيل')),
          ],

          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy ? null : savePost,
            child: Text(busy ? 'جارٍ الحفظ...' : 'حفظ ومعاينة الطلب'),
          ),
        ],
      );
}


class MyMarketPostsScreen extends StatefulWidget {
  const MyMarketPostsScreen({super.key});
  @override State<MyMarketPostsScreen> createState() => _MyMarketPostsScreenState();
}
class _MyMarketPostsScreenState extends State<MyMarketPostsScreen> {
  final _service = TraderMarketService();
  late Future<List<Map<String,dynamic>>> _future;
  bool _admin = false;
  @override void initState() { super.initState(); _future = _load(); }
  Future<List<Map<String,dynamic>>> _load() async {
    final db = database;
    if (db == null) return [];
    final profile = await db.from('profiles').select('role,account_type').eq('id',db.auth.currentUser!.id).maybeSingle();
    _admin = profile?['role'] == 'admin' || profile?['role'] == 'super_admin' || profile?['account_type'] == 'إدارة نشاط';
    return _admin ? _service.getAllPostsForModeration() : _service.getMyPostHistory();
  }
  Future<void> _reload() async { final f=_load(); setState(()=>_future=f); try { await f; } catch (_) {} }
  Future<void> _extend(Map<String,dynamic> post) async {
    final maximumHours = await _service.getMaximumDurationHours(
      postType: (post['post_type'] ?? 'buy').toString(),
      ownerId: _admin ? (post['user_id'] ?? '').toString() : null,
    );
    final ctl=TextEditingController(text:maximumHours.toString());
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('زيادة مدة عرض الطلب'),content:TextField(controller:ctl,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:'عدد الساعات الإضافية (الحد الأقصى $maximumHours ساعة)')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('تأكيد'))]));
    final hours=int.tryParse(ctl.text.trim())??0; ctl.dispose();
    if(ok!=true)return;
    try { if (_admin) { await _service.extendPostForModeration(post['id'].toString(),hours); } else { await _service.extendPost(post['id'].toString(),hours); } await _reload(); } catch(e) { if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر تمديد الطلب: '+e.toString()))); }
  }
  Future<void> _delete(Map<String,dynamic> post) async {
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('حذف الطلب'),content:const Text('سيتم حذف الطلب نهائيًا. هل تريد المتابعة؟'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('حذف'))]));
    if(ok!=true)return;
    try { await _service.deletePost(post['id'].toString()); await _reload(); } catch(e) { if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر الحذف: '+e.toString()))); }
  }
  Future<void> _edit(Map<String,dynamic> post) async {
    final title=TextEditingController(text:(post['title']??'').toString());
    final details=TextEditingController(text:(post['description']??'').toString());
    final items=(post['items_data'] as List? ?? const []).whereType<Map>().map((e)=>Map<String,dynamic>.from(e)).toList();
    final quantities=<TextEditingController>[];
    final prices=<TextEditingController>[];
    final units=<TextEditingController>[];
    for(final item in items){
      quantities.add(TextEditingController(text:(item['quantity']??'').toString()));
      prices.add(TextEditingController(text:(item['price']??'').toString()));
      units.add(TextEditingController(text:(item['unit']??'كبري').toString()));
    }
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('تعديل طلب سوق التجار'),
      content:SizedBox(width:520,height:520,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:title,decoration:const InputDecoration(labelText:'عنوان الطلب')),
        TextField(controller:details,maxLines:3,decoration:const InputDecoration(labelText:'التفاصيل')),
        if(items.isNotEmpty)const Divider(),
        ...List.generate(items.length,(i)=>Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text((items[i]['product_name']??'صنف').toString(),style:const TextStyle(fontWeight:FontWeight.bold)),
          Row(children:[
            Expanded(child:TextField(controller:quantities[i],keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'الكمية'))),
            const SizedBox(width:6),
            Expanded(child:TextField(controller:units[i],decoration:const InputDecoration(labelText:'الوحدة'))),
            const SizedBox(width:6),
            Expanded(child:TextField(controller:prices[i],keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'السعر'))),
          ]),
        ]))),
      ]))),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('حفظ التعديل'))],
    ));
    if(ok!=true){title.dispose();details.dispose();for(final x in [...quantities,...prices,...units]){x.dispose();}return;}
    try {
      for(var i=0;i<items.length;i++){
        final q=double.tryParse(quantities[i].text.trim()),p=double.tryParse(prices[i].text.trim());
        if(q==null||!q.isFinite||q<=0||q>9999.999||((q*1000).roundToDouble()-q*1000).abs()>0.000001||p==null||!p.isFinite||p<0||units[i].text.trim().isEmpty)throw ArgumentError('راجع كمية ووحدة وسعر الصنف '+(items[i]['product_name']??'').toString());
        items[i]['quantity']=q;items[i]['price']=p;items[i]['unit']=units[i].text.trim();
      }
      if(_admin) await _service.updatePostForModeration(postId:post['id'].toString(),title:title.text,description:details.text,itemsData:items);
      else await _service.updatePostDetails(postId:post['id'].toString(),title:title.text,description:details.text,itemsData:items);
      await _reload();
    } catch(e) { if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر تعديل الطلب: '+e.toString()))); }
    title.dispose();details.dispose();for(final x in [...quantities,...prices,...units]){x.dispose();}
  }
  Future<void> _adminDelete(Map<String,dynamic> post) async {
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('حذف طلب من السوق'),content:const Text('تأكيد حذف الطلب من سوق التجار؟'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('حذف'))]));
    if(ok!=true)return;
    try{await _service.deletePostForModeration(post['id'].toString());await _reload();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر حذف الطلب: '+e.toString())));}
  }
  Future<void> _moderate(Map<String,dynamic> post,bool publish) async {
    try { await _service.moderatePost(post['id'].toString(),publish:publish); await _reload(); } catch(e) { if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر تحديث حالة الطلب: '+e.toString()))); }
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(_admin?'مراقبة سوق التجار':'إدارة طلباتي'),backgroundColor:purple,foregroundColor:Colors.white,actions:[IconButton(onPressed:_reload,icon:const Icon(Icons.refresh))]),body:FutureBuilder<List<Map<String,dynamic>>>(future:_future,builder:(context,snapshot){
    if(snapshot.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
    if(snapshot.hasError)return Center(child:Text('تعذر تحميل السجل: '+snapshot.error.toString()));
    final rows=snapshot.data??[];
    if(rows.isEmpty)return const Center(child:Text('لا توجد طلبات محفوظة في السجل.'));
    return ListView.builder(padding:const EdgeInsets.all(12),itemCount:rows.length,itemBuilder:(context,i){
      final p=rows[i], type=(p['post_type']??'').toString(), color=type=='sell'?orange:type=='transfer'?const Color(0xFFFF27C3):purple;
      final expired=DateTime.tryParse((p['expires_at']??'').toString())?.isBefore(DateTime.now())??false;
      return Card(child:Padding(padding:const EdgeInsets.all(10),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text(type=='sell'?'عايز أبيع':type=='transfer'?'عايز أنقل':'عايز أشتري',style:TextStyle(color:color,fontWeight:FontWeight.bold)),
        Text((p['title']??'').toString(),style:const TextStyle(fontWeight:FontWeight.bold)),
        Text('تاريخ النشر: '+(p['published_at']??p['created_at']??'—').toString()),
        Text(expired?'انتهت مدة العرض':'الحالة: '+(p['status']??'نشط').toString()),
        Wrap(spacing:6,children:[
          OutlinedButton(onPressed:()=>_edit(p),child:const Text('تعديل')),
          OutlinedButton(onPressed:()=>_extend(p),child:const Text('زيادة المدة / إعادة النشر')),
          if(!_admin) OutlinedButton(onPressed:()=>_delete(p),child:const Text('حذف')),
          if(_admin) FilledButton(onPressed:()=>_moderate(p,true),child:const Text('إعادة النشر')),
          if(_admin) OutlinedButton(onPressed:()=>_moderate(p,false),child:const Text('إيقاف / أرشفة')),
          if(_admin) OutlinedButton(onPressed:()=>_adminDelete(p),child:const Text('حذف نهائي')), 
        ]),
      ])));
    });
  }));
}


class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late Future<List<Map<String, dynamic>>> notificationsFuture;

  @override
  void initState() {
    super.initState();
    notificationsFuture = NotificationService().getMyNotifications();
  }

  Future<void> reload() async {
    final nextRequest = NotificationService().getMyNotifications();
    setState(() => notificationsFuture = nextRequest);

    // يظل الخطأ ظاهرًا في FutureBuilder دون استثناء غير معالج
    // عند السحب للتحديث أو الضغط على إعادة المحاولة.
    try {
      await nextRequest;
    } catch (_) {
      // يعرض FutureBuilder حالة الخطأ ورسالة إعادة المحاولة.
    }
  }

  Future<void> markRead(String id) async {
    try {
      await NotificationService().markAsRead(id);
      await reload();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(silsilaText(silsilaText('تعذر تحديث الإشعار.')))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: notificationsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: purple));
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.notifications_off_outlined, size: 56, color: purple),
                  Text(silsilaText(silsilaText('سجّل الدخول لعرض إشعارات حسابك.'))),
                  TextButton(onPressed: reload, child: Text(silsilaText(silsilaText('إعادة المحاولة')))),
                ],
              ),
            ),
          );
        }
        final notifications = snapshot.data ?? const <Map<String, dynamic>>[];
        if (notifications.isEmpty) {
          return RefreshIndicator(
            onRefresh: reload,
            child: ListView(
              children: [
                SizedBox(height: 100),
                Icon(Icons.notifications_none, size: 62, color: purple),
                SizedBox(height: 12),
                Center(child: Text(silsilaText(silsilaText('لا توجد إشعارات جديدة.')))),
              ],
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () async {
                    try {
                      await NotificationService().markAllAsRead();
                      await reload();
                    } catch (_) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(silsilaText(silsilaText('تعذر تحديث الإشعارات.')))),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.done_all),
                  label: Text(silsilaText(silsilaText('تعليم الكل كمقروء'))),
                ),
              ),
              ...notifications.map((item) {
                final id = (item['id'] ?? '').toString();
                final isRead = item['is_read'] == true;
                final title = (item['title'] ?? 'إشعار').toString();
                final body = (item['body'] ?? '').toString();
                final date = item['created_at']?.toString() ?? '';
                return Card(
                  color: isRead ? Colors.white : const Color(0xFFF3ECFA),
                  child: ListTile(
                    leading: Icon(
                      isRead ? Icons.notifications_none : Icons.notifications_active,
                      color: isRead ? Colors.blueGrey : purple,
                    ),
                    title: Text(title, style: TextStyle(fontWeight: isRead ? FontWeight.normal : FontWeight.bold)),
                    subtitle: Text([body, if (date.isNotEmpty) date.split('T').first].where((v) => v.isNotEmpty).join('\n')),
                    trailing: isRead ? null : IconButton(
                      tooltip: 'تعليم كمقروء',
                      onPressed: id.isEmpty ? null : () => markRead(id),
                      icon: const Icon(Icons.done),
                    ),
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }
}

class ProfileEditorScreen extends StatefulWidget {
  const ProfileEditorScreen({super.key});

  @override
  State<ProfileEditorScreen> createState() => _ProfileEditorScreenState();
}

class _ProfileEditorScreenState extends State<ProfileEditorScreen> {
  final formKey = GlobalKey<FormState>();
  final nameController = TextEditingController();
  final whatsappController = TextEditingController();
  final districtController = TextEditingController();
  final areaController = TextEditingController();
  final addressController = TextEditingController();
  final service = ProfileService();
  String activity = 'مواد غذائية';
  String governorate = 'القاهرة';
  bool loading = true;
  bool saving = false;
  String? loadError;

  @override
  void initState() {
    super.initState();
    loadProfile();
  }

  @override
  void dispose() {
    nameController.dispose();
    whatsappController.dispose();
    districtController.dispose();
    areaController.dispose();
    addressController.dispose();
    super.dispose();
  }

  Future<void> loadProfile() async {
    try {
      final profile = await service.getMyProfile();
      if (profile != null) {
        nameController.text = (profile['full_name'] ?? '').toString();
        whatsappController.text = (profile['whatsapp_phone'] ?? '').toString();
        districtController.text = (profile['district'] ?? '').toString();
        areaController.text = (profile['area'] ?? '').toString();
        addressController.text = (profile['address'] ?? '').toString();
        final savedActivity = (profile['activity_type'] ?? '').toString();
        if (activityTypes.contains(savedActivity)) activity = savedActivity;
        final savedGovernorate = (profile['governorate'] ?? '').toString();
        if (egyptGovernorates.contains(savedGovernorate)) {
          governorate = savedGovernorate;
        }
      }
    } catch (_) {
      loadError = 'تعذر تحميل البيانات. تأكد من تسجيل الدخول.';
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> saveProfile() async {
    if (!formKey.currentState!.validate()) return;
    setState(() => saving = true);
    try {
      await service.saveMyProfile(
        fullName: nameController.text,
        activityType: activity,
        whatsappPhone: whatsappController.text.trim().isEmpty
            ? null
            : normalizePhoneForAuth(whatsappController.text),
        governorate: governorate,
        district: districtController.text,
        area: areaController.text,
        address: addressController.text,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(silsilaText(silsilaText('تم حفظ بيانات الحساب.')))),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(silsilaText(silsilaText('تعذر حفظ البيانات. تأكد من تسجيل الدخول وصلاحيات الحساب.')))),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(child: CircularProgressIndicator(color: purple));
    }
    if (loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.person_off_outlined, size: 58, color: purple),
              Text(loadError!, textAlign: TextAlign.center),
              TextButton(onPressed: () => setState(() { loading = true; loadError = null; loadProfile(); }), child: Text(silsilaText(silsilaText('إعادة المحاولة')))),
            ],
          ),
        ),
      );
    }
    return Form(
      key: formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Icon(Icons.manage_accounts_outlined, size: 58, color: purple),
          const SizedBox(height: 8),
          Text(silsilaText(silsilaText('بيانات الحساب')), textAlign: TextAlign.center, style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
          const SizedBox(height: 18),
          TextFormField(
            controller: nameController,
            decoration: const InputDecoration(labelText: 'الاسم أو اسم النشاط'),
            validator: requiredValidator,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: activity,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'نوع النشاط'),
            items: activityTypes.map((item) => DropdownMenuItem(value: item, child: Text(item))).toList(),
            onChanged: (value) => setState(() => activity = value ?? activity),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: whatsappController,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'رقم واتساب'),
            validator: (value) {
              final input = value?.trim() ?? '';
              if (input.isEmpty) return null;
              final normalized = normalizePhoneForAuth(input);
              if (!RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(normalized)) {
                return 'أدخل رقم واتساب صحيحًا';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: governorate,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'المحافظة'),
            
                items: egyptGovernorates
                .map((item) => DropdownMenuItem(value: item, child: Text(item)))
                .toList(),
            onChanged: (value) => setState(() => governorate = value ?? governorate),
          ),
          const SizedBox(height: 12),
          TextFormField(controller: districtController, decoration: const InputDecoration(labelText: 'المركز أو المدينة')),
          const SizedBox(height: 12),
          TextFormField(controller: areaController, decoration: const InputDecoration(labelText: 'القرية أو الحي')),
          const SizedBox(height: 12),
          TextFormField(
            controller: addressController,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'العنوان بالتفصيل'),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: saving ? null : saveProfile,
            icon: const Icon(Icons.save_outlined),
            label: Text(saving ? 'جارٍ الحفظ...' : 'حفظ البيانات'),
          ),
          const SizedBox(height: 8),
          Text(silsilaText(silsilaText('تغيير نوع الحساب وحالة الاعتماد ورقم الدخول يخضع لصلاحيات النظام.')),
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.black54, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class AddressBookScreen extends StatefulWidget {
  const AddressBookScreen({super.key});

  @override
  State<AddressBookScreen> createState() => _AddressBookScreenState();
}

class _AddressBookScreenState extends State<AddressBookScreen> {
  final service = AddressService();
  List<Map<String, dynamic>> addresses = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    loadAddresses();
  }

  Future<void> loadAddresses() async {
    try {
      final rows = await service.getAddresses();
      if (!mounted) return;
      setState(() { addresses = rows; error = null; });
    } catch (_) {
      if (!mounted) return;
      setState(() => error = 'سجّل الدخول لعرض عناوينك المحفوظة.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> editAddress({Map<String, dynamic>? existing}) async {
    final title = TextEditingController(text: (existing?['title'] ?? '').toString());
    final governorate = TextEditingController(text: (existing?['governorate'] ?? '').toString());
    final district = TextEditingController(text: (existing?['district'] ?? '').toString());
    final village = TextEditingController(text: (existing?['village'] ?? '').toString());
    final landmark = TextEditingController(text: (existing?['landmark'] ?? '').toString());
    final address = TextEditingController(text: (existing?['address'] ?? '').toString());
    bool isDefault = existing?['is_default'] == true;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'إضافة عنوان جديد' : 'تعديل العنوان'),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: title, decoration: const InputDecoration(labelText: 'اسم العنوان (المنزل، المخزن...)')),
            TextField(controller: governorate, decoration: const InputDecoration(labelText: 'المحافظة')),
            TextField(controller: district, decoration: const InputDecoration(labelText: 'المركز أو المدينة')),
            TextField(controller: village, decoration: const InputDecoration(labelText: 'القرية أو الحي')),
            TextField(controller: address, maxLines: 2, decoration: const InputDecoration(labelText: 'العنوان بالتفصيل')),
            TextField(controller: landmark, decoration: const InputDecoration(labelText: 'علامة مميزة (اختياري)')),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: isDefault,
              title: Text(silsilaText(silsilaText('جعله العنوان الافتراضي'))),
              onChanged: (value) => setDialogState(() => isDefault = value ?? false),
            ),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(silsilaText(silsilaText('إلغاء')))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(silsilaText(silsilaText('حفظ العنوان')))),
          ],
        ),
      ),
    );
    if (accepted == true) {
      try {
        final args = {
          'title': title.text,
          'governorate': governorate.text,
          'district': district.text,
          'village': village.text,
          'landmark': landmark.text,
          'address': address.text,
          'isDefault': isDefault,
        };
        if (existing == null) {
          await service.addAddress(
            title: args['title'] as String,
            governorate: args['governorate'] as String,
            address: args['address'] as String,
            district: args['district'] as String,
            village: args['village'] as String,
            landmark: args['landmark'] as String,
            isDefault: args['isDefault'] as bool,
          );
        } else {
          await service.updateAddress(
            addressId: existing['id'].toString(),
            title: args['title'] as String,
            governorate: args['governorate'] as String,
            address: args['address'] as String,
            district: args['district'] as String,
            village: args['village'] as String,
            landmark: args['landmark'] as String,
            isDefault: args['isDefault'] as bool,
          );
        }
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم حفظ العنوان.')))));
        await loadAddresses();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حفظ العنوان: $e')));
      }
    }
    title.dispose();
    governorate.dispose();
    district.dispose();
    village.dispose();
    landmark.dispose();
    address.dispose();
  }

  Future<void> deleteAddress(Map<String, dynamic> item) async {
    final title = (item['title'] ?? 'هذا العنوان').toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(silsilaText(silsilaText('تأكيد الحذف'))),
        content: Text('هل ترغب في حذف العنوان "$title"؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(silsilaText(silsilaText('لا'))),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(silsilaText(silsilaText('نعم'))),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await service.deleteAddress(item['id'].toString());
      await loadAddresses();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حذف العنوان: $e')));
    }
  }

  Future<void> makeDefault(Map<String, dynamic> item) async {
    try {
      await service.setDefaultAddress(item['id'].toString());
      await loadAddresses();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تعيين العنوان الافتراضي: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator(color: purple));
    return RefreshIndicator(
      onRefresh: loadAddresses,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          Expanded(child: Text(silsilaText(silsilaText('عناويني المحفوظة')), style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: purple))),
          FilledButton.icon(onPressed: () => editAddress(), icon: const Icon(Icons.add), label: Text(silsilaText(silsilaText('إضافة')))),
        ]),
        if (error != null) Padding(padding: const EdgeInsets.all(12), child: Text(error!)),
        if (addresses.isEmpty && error == null) Padding(padding: EdgeInsets.all(24), child: Text(silsilaText(silsilaText('لم تحفظ عناوين بعد.')), textAlign: TextAlign.center)),
        ...addresses.map((item) {
          final isDefault = item['is_default'] == true;
          final subtitle = [
            item['governorate'],
            item['district'],
            item['village'],
            item['address'],
            if ((item['landmark'] ?? '').toString().isNotEmpty) 'علامة مميزة: ${item['landmark']}',
          ].where((value) => value != null && value.toString().trim().isNotEmpty).join(' • ');
          return Card(
            color: Colors.white,
            child: ListTile(
              leading: Icon(isDefault ? Icons.location_on : Icons.location_on_outlined, color: isDefault ? orange : purple),
              title: Row(children: [
                Expanded(child: Text((item['title'] ?? 'عنوان').toString())),
                if (isDefault) Chip(label: Text(silsilaText(silsilaText('افتراضي')))),
              ]),
              subtitle: Text(subtitle),
              isThreeLine: true,
              trailing: PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'edit') editAddress(existing: item);
                  if (value == 'default') makeDefault(item);
                  if (value == 'delete') deleteAddress(item);
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'edit', child: Text(silsilaText(silsilaText('تعديل')))),
                  if (!isDefault) PopupMenuItem(value: 'default', child: Text(silsilaText(silsilaText('تعيين افتراضي')))),
                  PopupMenuItem(value: 'delete', child: Text(silsilaText(silsilaText('حذف')))),
                ],
              ),
            ),
          );
        }),
      ]),
    );
  }
}

class LoyaltyOverviewScreen extends StatefulWidget {
  const LoyaltyOverviewScreen({super.key});

  @override
  State<LoyaltyOverviewScreen> createState() => _LoyaltyOverviewScreenState();
}

class _LoyaltyOverviewScreenState extends State<LoyaltyOverviewScreen> {
  final service = LoyaltyService();
  late Future<Map<String, dynamic>> dataFuture;

  @override
  void initState() {
    super.initState();
    dataFuture = loadData();
  }

  Future<Map<String, dynamic>> loadData() async {
    final results = await Future.wait([
      service.getPointsBalance(),
      service.getPointsHistory(limit: 50),
      service.getMyGoals(),
    ]);
    return {
      'balance': results[0] as int,
      'history': results[1] as List<Map<String, dynamic>>,
      'goals': results[2] as List<Map<String, dynamic>>,
    };
  }

  Future<void> reload() async {
    setState(() => dataFuture = loadData());
    await dataFuture;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: dataFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: purple));
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.stars_outlined, size: 58, color: purple),
                Text(silsilaText(silsilaText('سجّل الدخول لعرض نقاط الولاء وأهدافك.')), textAlign: TextAlign.center),
                TextButton(onPressed: reload, child: Text(silsilaText(silsilaText('إعادة المحاولة')))),
              ]),
            ),
          );
        }
        final data = snapshot.data ?? const {};
        final balance = data['balance'] as int? ?? 0;
        final history = (data['history'] as List<Map<String, dynamic>>?) ?? const [];
        final goals = (data['goals'] as List<Map<String, dynamic>>?) ?? const [];
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [purple, Color(0xFF7026A8), pink]),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(silsilaText(silsilaText('رصيد نقاط سلسلة')), style: TextStyle(color: Colors.white70)),
                const SizedBox(height: 8),
                Text('$balance نقطة', style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Text(silsilaText(silsilaText('تابع تعاملاتك وأهدافك واستفد من برنامج الولاء.')), style: TextStyle(color: Colors.white)),
              ]),
            ),
            const SizedBox(height: 20),
            Text(silsilaText(silsilaText('أهدافي')), style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
            if (goals.isEmpty)
              Card(child: Padding(padding: EdgeInsets.all(16), child: Text(silsilaText(silsilaText('ستظهر أهدافك هنا عند إضافتها إلى حسابك.'))))),
            ...goals.map((goal) {
              final title = (goal['title'] ?? goal['name'] ?? 'هدف جديد').toString();
              final current = num.tryParse((goal['current_value'] ?? 0).toString()) ?? 0;
              final target = num.tryParse((goal['target_value'] ?? goal['target'] ?? 0).toString()) ?? 0;
              final progress = service.calculateGoalProgress(currentValue: current, targetValue: target);
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(value: progress / 100, color: orange, backgroundColor: purple.withValues(alpha: .1)),
                    const SizedBox(height: 6),
                    Text('$current من $target • ${progress.toStringAsFixed(0)}%'),
                  ]),
                ),
              );
            }),
            const SizedBox(height: 20),
            Text(silsilaText(silsilaText('سجل النقاط')), style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
            if (history.isEmpty)
              Card(child: Padding(padding: EdgeInsets.all(16), child: Text(silsilaText(silsilaText('لا توجد حركات نقاط مسجلة حتى الآن.'))))),
            ...history.map((entry) {
              final points = entry['points'] ?? 0;
              final description = (entry['description'] ?? 'حركة نقاط').toString();
              final date = entry['created_at']?.toString() ?? '';
              return Card(
                child: ListTile(
                  leading: Icon(Icons.stars, color: (points is num && points < 0) ? Colors.red : orange),
                  title: Text(description),
                  subtitle: Text(date.isEmpty ? '' : date.split('T').first),
                  trailing: Text('$points نقطة', style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              );
            }),
          ]),
        );
      },
    );
  }
}

class WalletOverviewScreen extends StatefulWidget {
  const WalletOverviewScreen({super.key});

  @override
  State<WalletOverviewScreen> createState() => _WalletOverviewScreenState();
}

class _WalletOverviewScreenState extends State<WalletOverviewScreen> {
  late Future<Map<String, dynamic>> walletFuture;

  @override
  void initState() {
    super.initState();
    walletFuture = loadWallet();
  }

  Future<Map<String, dynamic>> loadWallet() async {
    final service = WalletService();
    final balance = await service.getBalance();
    final transactions = await service.getTransactions(limit: 30);
    final topUps = await service.getMyTopUpRequests(limit: 30);
    return {'balance': balance, 'transactions': transactions, 'topUps': topUps};
  }

  Future<void> reload() async {
    setState(() => walletFuture = loadWallet());
    await walletFuture;
  }

  Future<void> requestTopUp() async {
    final amountController = TextEditingController();
    final referenceController = TextEditingController();
    String method = 'تحويل بنكي';
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(silsilaText(silsilaText('طلب شحن المحفظة'))),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'مبلغ الشحن بالجنيه'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: referenceController,
                decoration: const InputDecoration(labelText: 'رقم مرجع التحويل أو الإيداع (اختياري)'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: method,
                decoration: const InputDecoration(labelText: 'طريقة الدفع'),
                items: [
                  DropdownMenuItem(value: 'تحويل بنكي', child: Text(silsilaText(silsilaText('تحويل بنكي')))),
                  DropdownMenuItem(value: 'محفظة إلكترونية', child: Text(silsilaText(silsilaText('محفظة إلكترونية')))),
                  DropdownMenuItem(value: 'إيداع نقدي', child: Text(silsilaText(silsilaText('إيداع نقدي')))),
                ],
                onChanged: (value) => setDialogState(
                  () => method = value ?? 'تحويل بنكي',
                ),
              ),
              const SizedBox(height: 8),
              Text(silsilaText(silsilaText('سيُسجل الطلب للمراجعة، ولن يتغير الرصيد قبل اعتماد الشحن.')),
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(silsilaText(silsilaText('إلغاء'))),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(silsilaText(silsilaText('إرسال الطلب'))),
            ),
          ],
        ),
      ),
    );

    if (accepted != true) {
      amountController.dispose();
      referenceController.dispose();
      return;
    }

    final amount = double.tryParse(amountController.text.trim());
    final paymentReference = referenceController.text.trim();
    amountController.dispose();
    referenceController.dispose();
    if (amount == null || !amount.isFinite || amount <= 0) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(silsilaText(silsilaText('أدخل مبلغًا صحيحًا أكبر من صفر.')))),
        );
      }
      return;
    }

    try {
      await WalletService().requestTopUp(
        amount: amount,
        paymentMethod: method,
        reference: paymentReference.isEmpty ? null : paymentReference,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(silsilaText(silsilaText('تم تسجيل طلب الشحن للمراجعة.')))),
        );
        await reload();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(silsilaText(silsilaText('تعذر إرسال طلب الشحن. سجّل الدخول وحاول مرة أخرى.')))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: walletFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: purple));
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.account_balance_wallet_outlined, size: 58, color: purple),
                  const SizedBox(height: 12),
                  Text(silsilaText(silsilaText('سجّل الدخول لعرض محفظتك ومعاملاتك.'))),
                  TextButton(onPressed: reload, child: Text(silsilaText(silsilaText('إعادة المحاولة')))),
                ],
              ),
            ),
          );
        }

        final data = snapshot.data ?? const {};
        final balance = data['balance'] as double? ?? 0;
        final transactions = (data['transactions'] as List<Map<String, dynamic>>?) ?? const [];
        final topUps = (data['topUps'] as List<Map<String, dynamic>>?) ?? const [];
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [purple, Color(0xFF7026A8)]),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(silsilaText(silsilaText('الرصيد المتاح')), style: TextStyle(color: Colors.white70)),
                    const SizedBox(height: 8),
                    Text(
                      '${balance.toStringAsFixed(2)} ج.م',
                      style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: requestTopUp,
                      icon: const Icon(Icons.add_card),
                      label: Text(silsilaText(silsilaText('طلب شحن المحفظة'))),
                      style: FilledButton.styleFrom(backgroundColor: orange, foregroundColor: purple),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Text(silsilaText(silsilaText('آخر المعاملات')), style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              if (transactions.isEmpty)
                Card(
                  child: Padding(
                    padding: EdgeInsets.all(18),
                    child: Text(silsilaText(silsilaText('لا توجد معاملات مسجلة حتى الآن.'))),
                  ),
                ),
              ...transactions.map((transaction) {
                final amount = transaction['amount'];
                final type = (transaction['transaction_type'] ?? transaction['description'] ?? 'معاملة').toString();
                final status = (transaction['status'] ?? '').toString();
                final date = transaction['created_at']?.toString() ?? '';
                return Card(
                  color: Colors.white,
                  child: ListTile(
                    leading: const Icon(Icons.swap_horiz, color: purple),
                    title: Text(type),
                    subtitle: Text([status, if (date.isNotEmpty) date.split('T').first].where((v) => v.isNotEmpty).join(' • ')),
                    trailing: Text('${amount ?? 0} ج.م', style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                );
              }),
              const SizedBox(height: 22),
              Text(silsilaText(silsilaText('طلبات الشحن وحالة المراجعة')), style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              if (topUps.isEmpty)
                Card(child: Padding(padding: EdgeInsets.all(18), child: Text(silsilaText(silsilaText('لا توجد طلبات شحن سابقة.'))))),
              ...topUps.map((request) {
                final amount = request['amount'];
                final status = (request['status'] ?? 'pending').toString();
                final method = (request['payment_method'] ?? '').toString();
                final reference = (request['reference'] ?? '').toString();
                final date = request['created_at']?.toString() ?? '';
                final note = (request['review_note'] ?? '').toString();
                final statusLabel = switch (status) {
                  'approved' => 'تم الاعتماد',
                  'rejected' => 'مرفوض',
                  'pending' => 'قيد المراجعة',
                  _ => status,
                };
                return Card(
                  color: Colors.white,
                  child: ListTile(
                    leading: Icon(
                      status == 'approved' ? Icons.check_circle_outline : status == 'rejected' ? Icons.cancel_outlined : Icons.hourglass_top,
                      color: status == 'approved' ? Colors.green : status == 'rejected' ? Colors.red : orange,
                    ),
                    title: Text('${amount ?? 0} ج.م • $statusLabel'),
                    subtitle: Text([
                      if (method.isNotEmpty) method,
                      if (reference.isNotEmpty) 'مرجع: $reference',
                      if (date.isNotEmpty) date.split('T').first,
                      if (note.isNotEmpty) note,
                    ].join(' • ')),
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }
}

class MyOrdersScreen extends StatefulWidget {
  const MyOrdersScreen({super.key});

  @override
  State<MyOrdersScreen> createState() => _MyOrdersScreenState();
}

class _MyOrdersScreenState extends State<MyOrdersScreen> {
  late Future<List<Map<String, dynamic>>> ordersFuture;

  @override
  void initState() {
    super.initState();
    ordersFuture = OrderStatusService().getMyOrders();
  }

  Future<void> reload() async {
    setState(() => ordersFuture = OrderStatusService().getMyOrders());
    await ordersFuture;
  }

  Future<void> changeSupplierOrderStatus(Map<String, dynamic> order, String nextStatus) async {
    final id = int.tryParse((order['id'] ?? '').toString());
    if (id == null) return;
    try {
      await OrderStatusService().updateOrderStatus(orderId: id, status: nextStatus);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم تحديث الطلب إلى: $nextStatus')));
      await reload();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تحديث الطلب: $e')));
    }
  }

  Future<void> cancelCustomerOrder(Map<String, dynamic> order) async {
    final id = int.tryParse((order['id'] ?? '').toString());
    if (id == null) return;
    try {
      await OrderStatusService().cancelOrder(id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم إلغاء الطلب.')))));
      await reload();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إلغاء الطلب: $e')));
    }
  }

  Future<void> reviewSupplier(Map<String, dynamic> order) async {
    final supplierId = (order['supplier_id'] ?? '').toString();
    final orderId = (order['id'] ?? '').toString();
    if (supplierId.isEmpty || orderId.isEmpty) return;
    final comment = TextEditingController();
    int rating = 5;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(silsilaText(silsilaText('تقييم المورد'))),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(silsilaText(silsilaText('كيف كانت تجربتك مع هذا المورد؟'))),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              children: List.generate(5, (index) {
                final value = index + 1;
                return IconButton(
                  onPressed: () => setDialogState(() => rating = value),
                  icon: Icon(value <= rating ? Icons.star : Icons.star_border, color: orange, size: 30),
                );
              }),
            ),
            TextField(controller: comment, maxLines: 3, decoration: const InputDecoration(labelText: 'تعليق اختياري')),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(silsilaText(silsilaText('إلغاء')))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(silsilaText(silsilaText('إرسال التقييم')))),
          ],
        ),
      ),
    );
    if (accepted == true) {
      try {
        await ReviewService().addReview(
          supplierId: supplierId,
          orderId: orderId,
          rating: rating,
          comment: comment.text,
        );
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('شكرًا لك، تم إرسال تقييمك.')))));
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إرسال التقييم: $e')));
      }
    }
    comment.dispose();
  }

  Color statusColor(String status) {
    switch (status) {
      case 'تم التسليم':
        return Colors.green;
      case 'مُلغي':
        return Colors.red;
      case 'توصيل':
        return orange;
      case 'تحميل':
      case 'تنفيذ':
        return purple;
      default:
        return Colors.blueGrey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: ordersFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: purple));
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.receipt_long, size: 56, color: purple),
                  const SizedBox(height: 12),
                  Text(silsilaText(silsilaText('سجّل الدخول لعرض طلباتك، أو تحقق من اتصال قاعدة البيانات.'))),
                  const SizedBox(height: 8),
                  TextButton(onPressed: reload, child: Text(silsilaText(silsilaText('إعادة المحاولة')))),
                ],
              ),
            ),
          );
        }
        final orders = snapshot.data ?? const <Map<String, dynamic>>[];
        if (orders.isEmpty) {
          return RefreshIndicator(
            onRefresh: reload,
            child: ListView(
              children: [
                SizedBox(height: 100),
                Icon(Icons.receipt_long_outlined, size: 62, color: purple),
                SizedBox(height: 12),
                Center(child: Text(silsilaText(silsilaText('لا توجد طلبات مسجلة حتى الآن.')))),
              ],
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: orders.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final order = orders[index];
              final status = (order['status'] ?? 'انتظار قبول').toString();
              final number = (order['order_number'] ?? order['id'] ?? '').toString();
              final total = order['total_amount'];
              final date = order['created_at']?.toString() ?? '';
              final isSupplier = order['supplier_id'] ==
                  database?.auth.currentUser?.id;
              return Card(
                color: Colors.white,
                child: ExpansionTile(
                  leading: CircleAvatar(
                    backgroundColor: statusColor(status).withValues(alpha: .12),
                    child: Icon(Icons.receipt_long, color: statusColor(status)),
                  ),
                  title: Text('طلب #$number', style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('${isSupplier ? 'طلب وارد' : 'طلبك'} • $status'),
                  trailing: const Icon(Icons.expand_more),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text('الإجمالي: ${total ?? 0} ج.م'),
                    ),
                    if (date.isNotEmpty)
                      Align(
                        alignment: Alignment.centerRight,
                        child: Text('تاريخ الطلب: ${date.split('T').first}'),
                      ),
                    if (order['payment_method'] != null)
                      Align(
                        alignment: Alignment.centerRight,
                        child: Text('الدفع: ${order['payment_method']}'),
                      ),
                    const SizedBox(height: 10),
                    FutureBuilder<List<Map<String, dynamic>>>(
                      future: OrderStatusService().getOrderItems(int.tryParse((order['id'] ?? '').toString()) ?? 0),
                      builder: (context, itemSnapshot) {
                        if (itemSnapshot.connectionState == ConnectionState.waiting) {
                          return const LinearProgressIndicator(minHeight: 2);
                        }
                        if (itemSnapshot.hasError) {
                          return Align(alignment: Alignment.centerRight, child: Text(silsilaText(silsilaText('تعذر تحميل تفاصيل الأصناف.'))));
                        }
                        final items = itemSnapshot.data ?? const <Map<String, dynamic>>[];
                        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(silsilaText(silsilaText('الأصناف')), style: TextStyle(fontWeight: FontWeight.bold)),
                          ...items.map((item) => ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text((item['product_name'] ?? 'منتج').toString()),
                            subtitle: Text('${item['quantity'] ?? 0} ${item['unit'] ?? ''} × ${item['unit_price'] ?? 0} ج.م'),
                            trailing: Text('${item['line_total'] ?? item['total_price'] ?? 0} ج.م'),
                          )),
                        ]);
                      },
                    ),
                    if (isSupplier) ...[
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        if (status == 'انتظار قبول')
                          FilledButton(onPressed: () => changeSupplierOrderStatus(order, 'تنفيذ'), child: Text(silsilaText(silsilaText('قبول الطلب')))),
                        if (status == 'تنفيذ')
                          FilledButton(onPressed: () => changeSupplierOrderStatus(order, 'تحميل'), child: Text(silsilaText(silsilaText('بدء التحميل')))),
                        if (status == 'تحميل')
                          FilledButton(onPressed: () => changeSupplierOrderStatus(order, 'توصيل'), child: Text(silsilaText(silsilaText('إرسال للتوصيل')))),
                        if (status == 'توصيل')
                          FilledButton(onPressed: () => changeSupplierOrderStatus(order, 'تم التسليم'), child: Text(silsilaText(silsilaText('تأكيد التسليم')))),
                        if (status == 'انتظار قبول' || status == 'تنفيذ')
                          OutlinedButton(onPressed: () => changeSupplierOrderStatus(order, 'مُلغي'), child: Text(silsilaText(silsilaText('إلغاء الطلب')))),
                      ]),
                    ],
                    if (!isSupplier && status == 'انتظار قبول')
                      Align(
                        alignment: Alignment.centerRight,
                        child: OutlinedButton.icon(
                          onPressed: () => cancelCustomerOrder(order),
                          icon: const Icon(Icons.cancel_outlined),
                          label: Text(silsilaText(silsilaText('إلغاء الطلب'))),
                        ),
                      ),
                    if (!isSupplier && status == 'تم التسليم')
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.icon(
                          onPressed: () => reviewSupplier(order),
                          icon: const Icon(Icons.star_outline),
                          label: Text(silsilaText(silsilaText('تقييم المورد'))),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({super.key, required this.names});

  final List<String> names;

  @override
  Widget build(BuildContext context) {
    if (names.isEmpty) {
      return Center(child: Text(silsilaText(silsilaText('لم تضف عناصر للمفضلة بعد.'))));
    }

    return ListView(
      children: names
          .map(
            (name) => ListTile(
              leading: const Icon(Icons.favorite, color: pink),
              title: Text(name),
            ),
          )
          .toList(),
    );
  }
}

class SimpleListPage extends StatelessWidget {
  const SimpleListPage({
    super.key,
    required this.title,
    required this.details,
    required this.icon,
  });

  final String title;
  final String details;
  final IconData icon;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Icon(icon, size: 64, color: purple),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          Text(details, textAlign: TextAlign.center),
        ],
      );
}

class MarketCard extends StatefulWidget {
  const MarketCard({
    super.key,
    required this.postId,
    required this.postOwnerId,
    required this.expiryDate,
    required this.isNegotiable,
    required this.title,
    required this.type,
    required this.details,
    this.ownerDisplayName = '',
    this.ownerPhone = '',
    this.ownerAddress = '',
    this.publishedAt = '',
    required this.color,
  });

  final String postId;
  final String postOwnerId;
  final String expiryDate;
  final bool isNegotiable;
  final String title;
  final String type;
  final String details;
  final String ownerDisplayName;
  final String ownerPhone;
  final String ownerAddress;
  final String publishedAt;
  final Color color;

  @override
  State<MarketCard> createState() => _MarketCardState();
}

class _MarketCardState extends State<MarketCard> {
  final TraderMarketService _service = TraderMarketService();
  final TextEditingController _negotiationPrice = TextEditingController();
  Map<String, int> _counts = const {'view': 0, 'accept': 0, 'reject': 0};
  bool _busy = false;
  bool _closed = false;
  bool _detailsExpanded = false;
  bool _hasAccepted = false;
  Timer? _expiryTicker;
  String? _negotiationStatus;
  late Future<List<Map<String, dynamic>>> _negotiationsFuture;

  @override
  void initState() {
    super.initState();
    _expiryTicker = Timer.periodic(const Duration(seconds: 30), (_) { if (mounted) setState(() {}); });
    _negotiationsFuture = _service.getNegotiations(widget.postId);
    _service.hasInteraction(widget.postId, 'accept').then((value) {
      if (mounted) setState(() => _hasAccepted = value);
    }).catchError((_) {});
    _service.getInteractionCounts(widget.postId).then((value) {
      if (mounted) setState(() => _counts = value);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _expiryTicker?.cancel();
    _negotiationPrice.dispose();
    super.dispose();
  }

  String _remainingTime() {
    final expires = DateTime.tryParse(widget.expiryDate)?.toLocal();
    if (expires == null) return 'مدة العرض: 24 ساعة';
    final remaining = expires.difference(DateTime.now());
    if (remaining.isNegative || remaining == Duration.zero) return 'انتهى وقت العرض';
    final hours = remaining.inHours;
    final minutes = remaining.inMinutes.remainder(60);
    return 'متبقي: ${hours}س ${minutes}د';
  }

  Future<void> _interact(String action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _service.recordInteraction(
        postId: widget.postId,
        interactionType: action,
      );
      final counts = await _service.getInteractionCounts(widget.postId);
      if (mounted) setState(() {
        _counts = counts;
        if (action == 'accept') _hasAccepted = true;
      });
      if (mounted && action != 'view') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(action == 'accept'
              ? 'تم تسجيل قبولك للمنشور.'
              : 'تم تسجيل رفضك للمنشور.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر تسجيل التفاعل. تأكد من تسجيل الدخول: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showNegotiationDialog() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(silsilaText(silsilaText('اقتراح سعر تفاوض'))),
        content: TextField(
          controller: _negotiationPrice,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'السعر المقترح بالجنيه',
            prefixIcon: Icon(Icons.currency_exchange),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(silsilaText(silsilaText('رجوع')))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(silsilaText(silsilaText('إرسال الاقتراح')))),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    final price = double.tryParse(_negotiationPrice.text.trim());
    if (price == null || !price.isFinite || price <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(silsilaText(silsilaText('أدخل سعر تفاوض صحيحًا أكبر من صفر.')))),
      );
      return;
    }
    try { await _service.proposeNegotiation(postId: widget.postId, proposedPrice: price); if (!mounted) return; setState(() { _negotiationStatus = 'تم إرسال اقتراح السعر: ${price.toStringAsFixed(2)} ج.م'; _negotiationsFuture = _service.getNegotiations(widget.postId); }); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم إرسال اقتراح السعر لصاحب الطلب.'))))); } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إرسال التفاوض: $e'))); }
  }

  Future<void> _respondNegotiation(Map<String, dynamic> row, String action) async {
    try {
      await _service.respondToNegotiation(
        negotiationId: (row['id'] ?? '').toString(),
        action: action,
      );
      if (!mounted) return;
      setState(() => _negotiationsFuture = _service.getNegotiations(widget.postId));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(action == 'accept' ? 'تم قبول سعر التفاوض.' : 'تم رفض سعر التفاوض.')),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تحديث التفاوض: $e')),
      );
    }
  }

  Future<void> _counterNegotiation(Map<String, dynamic> row) async {
    final controller = TextEditingController(text: (row['proposed_price'] ?? '').toString());
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(silsilaText(silsilaText('تعديل سعر التفاوض'))),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'السعر الجديد بالجنيه'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(silsilaText(silsilaText('إلغاء')))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(silsilaText(silsilaText('إرسال السعر المعدل')))),
        ],
      ),
    );
    final price = double.tryParse(controller.text.trim());
    controller.dispose();
    if (confirmed != true || price == null || !price.isFinite || price <= 0) {
      if (confirmed == true && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('أدخل سعرًا صحيحًا أكبر من صفر.')))));
      }
      return;
    }
    try {
      await _service.respondToNegotiation(
        negotiationId: (row['id'] ?? '').toString(),
        action: 'counter',
        counterPrice: price,
      );
      if (!mounted) return;
      setState(() => _negotiationsFuture = _service.getNegotiations(widget.postId));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(silsilaText(silsilaText('تم إرسال السعر المعدل للطرف الآخر.')))),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تعديل التفاوض: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_closed) return const SizedBox.shrink();
    final detailLines = widget.details.split('\n').map((line) => line.trim()).where((line) => line.isNotEmpty).toList();
    final parsed = <String, String>{};
    for (final line in detailLines) {
      final splitAt = line.indexOf(':');
      if (splitAt > 0) parsed[line.substring(0, splitAt).trim()] = line.substring(splitAt + 1).trim();
    }
    return Card(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: widget.color.withValues(alpha: .24)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsetsDirectional.fromSTEB(4, 4, 10, 4),
              decoration: BoxDecoration(
                color: widget.color,
                border: Border.all(color: widget.color),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'إغلاق هذا الطلب من القائمة',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                    padding: EdgeInsets.zero,
                    onPressed: () => setState(() => _closed = true),
                    icon: const Icon(Icons.close_rounded, size: 20, color: Colors.white),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(widget.type == 'عايز أشتري' ? 'عايز أشتري' : widget.type == 'عايز أنقل' ? 'عايز أنقل' : 'عايز أبيع',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                      Text(_remainingTime(), style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600)),
                      if (widget.publishedAt.isNotEmpty) Text('نشر: ' + widget.publishedAt.replaceFirst('T',' ').split('.').first, style: const TextStyle(color: Colors.white, fontSize: 9)),
                      if (widget.ownerDisplayName.isNotEmpty) Text(widget.ownerDisplayName, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                      if (widget.ownerPhone.isNotEmpty) Text(widget.ownerPhone, style: const TextStyle(color: Colors.white, fontSize: 10)),
                      if (widget.ownerAddress.isNotEmpty) Text(widget.ownerAddress, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 10)),
                    ]),
                  ),
                  const SizedBox(width: 34),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(widget.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 7),
            if (_negotiationStatus != null)
              Padding(
                padding: const EdgeInsets.only(top: 7),
                child: Text(_negotiationStatus!, style: const TextStyle(color: purple, fontWeight: FontWeight.w600)),
              ),
            const SizedBox(height: 9),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy ? null : () {
                      setState(() => _detailsExpanded = !_detailsExpanded);
                      _interact('view');
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: orange,
                      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 9),
                      minimumSize: const Size(0, 36),
                    ),
                    child: FittedBox(fit: BoxFit.scaleDown, child: Text('معاينة ${_counts['view'] ?? 0}')),
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: FilledButton(
                    onPressed: _busy ? null : () => _interact('accept'),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.green.shade700,
                      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 9),
                      minimumSize: const Size(0, 36),
                    ),
                    child: FittedBox(fit: BoxFit.scaleDown, child: Text('قبول ${_counts['accept'] ?? 0}')),
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: FilledButton(
                    onPressed: _busy ? null : () => _interact('reject'),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.red.shade700,
                      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 9),
                      minimumSize: const Size(0, 36),
                    ),
                    child: FittedBox(fit: BoxFit.scaleDown, child: Text('رفض ${_counts['reject'] ?? 0}')),
                  ),
                ),
              ],
            ),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() => _detailsExpanded = !_detailsExpanded),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8F4FC),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Expanded(child: Text(silsilaText(silsilaText('تفاصيل الطلب')), style: TextStyle(fontWeight: FontWeight.w700))),
                    Icon(_detailsExpanded ? Icons.keyboard_double_arrow_up : Icons.keyboard_double_arrow_down, color: purple),
                  ],
                ),
              ),
            ),
            if (_detailsExpanded) ...[
              const SizedBox(height: 8),
              if (parsed['الصنف'] != null) _detailRow('اسم الصنف', parsed['الصنف']!),
              if (parsed['الكمية'] != null) _detailRow('الكمية', parsed['الكمية']!),
              if (parsed['تاريخ الصلاحية'] != null) _detailRow('تاريخ الصلاحية', parsed['تاريخ الصلاحية']!),
              if (parsed['السعر'] != null) _detailRow('سعر العرض', parsed['السعر']!),
              if (parsed['التفاوض'] != null) _detailRow('التفاوض', parsed['التفاوض']!),
              _detailRow('تاريخ الصلاحية', widget.expiryDate.isEmpty ? 'غير محدد' : widget.expiryDate),
              _detailRow('السعر', widget.isNegotiable ? 'قابل للتفاوض البسيط' : 'السعر نهائي'),
              if (parsed.isEmpty || detailLines.any((line) => !line.contains(':')))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(widget.details, style: const TextStyle(height: 1.5)),
                ),
            ],
            if (widget.isNegotiable && _hasAccepted && widget.postOwnerId != database?.auth.currentUser?.id) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(onPressed: _busy ? null : _showNegotiationDialog, icon: const Icon(Icons.currency_exchange), label: Text(silsilaText(silsilaText('اقتراح سعر تفاوض')))),
            ],
            if (_detailsExpanded)
              FutureBuilder<List<Map<String, dynamic>>>(
                future: _negotiationsFuture,
                builder: (context, snapshot) {
                  final rows = snapshot.data ?? const <Map<String, dynamic>>[];
                  final userId = database?.auth.currentUser?.id;
                  if (rows.isEmpty) return const SizedBox.shrink();
                  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Divider(),
                    Text(silsilaText(silsilaText('سجل التفاوض')), style: TextStyle(fontWeight: FontWeight.bold, color: purple)),
                    ...rows.map((row) {
                      final pendingForMe = row['recipient_id']?.toString() == userId && row['status'] == 'pending';
                      final proposer = row['proposer_id']?.toString() == userId;
                      final price = row['proposed_price']?.toString() ?? '—';
                      final status = switch ((row['status'] ?? '').toString()) { 'accepted' => 'مقبول', 'rejected' => 'مرفوض', 'countered' => 'تم تقديم سعر مقابل', _ => 'بانتظار الرد' };
                      return Card(margin: const EdgeInsets.only(top: 6), child: Padding(padding: const EdgeInsets.all(9), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Text('${proposer ? 'اقتراحك' : 'اقتراح وارد'}: $price ج.م', style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text('الحالة: $status', style: const TextStyle(fontSize: 12, color: Colors.black54)),
                        if (pendingForMe) Wrap(spacing: 6, children: [
                          TextButton(onPressed: () => _respondNegotiation(row, 'accept'), child: Text(silsilaText(silsilaText('قبول السعر')))),
                          TextButton(onPressed: () => _respondNegotiation(row, 'reject'), child: Text(silsilaText(silsilaText('رفض')))),
                          TextButton(onPressed: () => _counterNegotiation(row), child: Text(silsilaText(silsilaText('تعديل السعر')))),
                        ]),
                      ])));
                    }),
                  ]);
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 112, child: Text(label, style: const TextStyle(color: purple, fontWeight: FontWeight.w700))),
      Expanded(child: Text(value)),
    ]),
  );
}

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key, required this.total, required this.itemCount, required this.items, required this.onSuccess});
  final double total;
  final int itemCount;
  final List<Map<String, dynamic>> items;
  final VoidCallback onSuccess;
  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}
class _CheckoutScreenState extends State<CheckoutScreen> {
  final address = TextEditingController();
  final notes = TextEditingController();
  final service = CheckoutService();
  final addressService = AddressService();
  List<Map<String, dynamic>> savedAddresses = [];
  String? selectedAddressId;
  String method = 'نقدي';
  bool busy = false;

  @override
  void initState() {
    super.initState();
    loadSavedAddresses();
  }

  Future<void> loadSavedAddresses() async {
    if (database?.auth.currentUser == null) return;
    try {
      final rows = await addressService.getAddresses();
      if (!mounted) return;
      setState(() {
        savedAddresses = rows;
        Map<String, dynamic>? preferred;
        for (final row in rows) {
          if (row['is_default'] == true) {
            preferred = row;
            break;
          }
        }
        if (preferred != null) {
          selectedAddressId = preferred['id']?.toString();
          address.text = formatAddress(preferred);
        } else if (rows.isNotEmpty && address.text.trim().isEmpty) {
          selectedAddressId = rows.first['id']?.toString();
          address.text = formatAddress(rows.first);
        }
      });
    } catch (_) {
      // Manual address entry remains available if saved addresses cannot be loaded.
    }
  }

  String formatAddress(Map<String, dynamic> item) {
    return [
      item['governorate'],
      item['district'],
      item['village'],
      item['address'],
      if ((item['landmark'] ?? '').toString().trim().isNotEmpty) 'علامة مميزة: ${item['landmark']}',
    ].where((value) => value != null && value.toString().trim().isNotEmpty).join('، ');
  }

  Future<void> openAddressBook() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: SilsilaLanguage.isEnglish ? TextDirection.ltr : TextDirection.rtl,
          child: Scaffold(
            appBar: AppBar(title: Text(silsilaText(silsilaText('عناويني المحفوظة')))),
            body: AddressBookScreen(),
          ),
        ),
      ),
    );
    await loadSavedAddresses();
  }
  @override
  void dispose() { address.dispose(); notes.dispose(); super.dispose(); }
  Future<void> send() async {
    if (database?.auth.currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('سجّل الدخول أولًا لإتمام الطلب.')))));
      return;
    }
    if (address.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('أدخل عنوان التوصيل بالتفصيل قبل تأكيد الطلب.')))));
      return;
    }
    if (widget.items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('السلة فارغة؛ أضف منتجات أولًا.')))));
      return;
    }
    final items = <CartItem>[];
    for (final row in widget.items) {
      final p = row['product'] as Product;
      if (p.id == null || (p.supplierId ?? '').isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('لا يمكن طلب المنتجات التوضيحية؛ اختر منتجًا منشورًا من مورد.')))));
        return;
      }
      items.add(CartItem(productId: p.id!, name: p.name, supplierId: p.supplierId!, category: p.category, unit: p.unit, price: p.price, minQuantity: p.minQuantity, quantity: row['quantity'] as int));
    }
    setState(() => busy = true);
    try {
      final code = {'نقدي':'cash','آجل مورد':'supplier_credit','محفظة كاش':'wallet','تحويل بنكي':'bank_transfer','من الرصيد':'account_balance'}[method]!;
      final created = await service.checkout(items: items, paymentMethod: code, deliveryAddress: address.text, notes: notes.text);
      if (!mounted) return;
      widget.onSuccess();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم إنشاء ${created.length} طلب.')));
      Navigator.pop(context);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إرسال الطلب: $e')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
    Card(child: ListTile(title: Text(silsilaText(silsilaText('عدد الوحدات'))), trailing: Text('${widget.itemCount}'))),
    Card(child: ListTile(title: Text(silsilaText(silsilaText('الإجمالي التقديري'))), trailing: Text('${widget.total.toStringAsFixed(2)} ج.م'))),
    if (savedAddresses.isNotEmpty)
      DropdownButtonFormField<String>(
        value: savedAddresses.any((item) => item['id']?.toString() == selectedAddressId) ? selectedAddressId : null,
        decoration: const InputDecoration(labelText: 'اختر عنوانًا محفوظًا'),
        items: savedAddresses.map((item) => DropdownMenuItem<String>(
          value: item['id'].toString(),
          child: Text((item['title'] ?? 'عنوان محفوظ').toString()),
        )).toList(),
        onChanged: (value) {
          Map<String, dynamic>? selected;
          for (final item in savedAddresses) {
            if (item['id']?.toString() == value) {
              selected = item;
              break;
            }
          }
          if (selected == null) return;
          setState(() {
            selectedAddressId = value;
            address.text = formatAddress(selected!);
          });
        },
      ),
    TextField(controller: address, maxLines: 2, decoration: const InputDecoration(labelText: 'عنوان التوصيل بالتفصيل')),
    Align(
      alignment: Alignment.centerRight,
      child: TextButton.icon(
        onPressed: openAddressBook,
        icon: const Icon(Icons.location_on_outlined),
        label: Text(silsilaText(silsilaText('إدارة العناوين المحفوظة'))),
      ),
    ),
    const SizedBox(height: 10),
    TextField(controller: notes, maxLines: 2, decoration: const InputDecoration(labelText: 'ملاحظات إضافية')),
    const SizedBox(height: 10),
    Text(silsilaText(silsilaText('طريقة الدفع')), style: TextStyle(fontWeight: FontWeight.bold)),
    ...['نقدي','آجل مورد','محفظة كاش','تحويل بنكي','من الرصيد'].map((v) => RadioListTile<String>(value: v, groupValue: method, title: Text(v), onChanged: (x) => setState(() => method = x ?? 'نقدي'))),
    FilledButton(onPressed: busy ? null : send, child: Text(busy ? 'جارٍ الإرسال...' : 'تأكيد وإرسال الطلب')),
    Text(silsilaText(silsilaText('يتم التحقق من السعر داخل قاعدة البيانات عند إنشاء الطلب.')), style: TextStyle(fontSize: 12, color: Colors.black54)),
  ]);
}

).firstMatch(slot);
        final slotNumber = int.tryParse(match?.group(1) ?? '');
        if (slotNumber == null || slotNumber < 1 || slotNumber > 10 || path.isEmpty) continue;
        final fallback = _fallbackAds[(slotNumber - 1) % _fallbackAds.length];
        loaded.add(_AdvertisementSlide(
          icon: fallback.icon,
          title: fallback.title,
          subtitle: fallback.subtitle,
          imageUrl: client.storage.from('silsila-public-ads').getPublicUrl(path),
          targetType: row['target_type']?.toString() ?? 'none',
          targetCode: row['target_code']?.toString(),
        ));
      }
      if (!mounted) return;
      setState(() => _ads = loaded.isEmpty ? <_AdvertisementSlide>[_fallbackAds.first] : loaded);
    } catch (_) {
      // The home page remains usable until the Supabase migration is applied.
    } finally {
      _loadingAds = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 142,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          fit: StackFit.expand,
          children: [
            PageView.builder(
              controller: _controller,
              itemCount: _ads.length,
              onPageChanged: (value) => setState(() => _index = value),
              itemBuilder: (context, index) {
                final ad = _ads[index];
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => widget.onDestinationTap(ad.targetType, ad.targetCode),
                  child: ad.imageUrl != null
                      ? Image.network(
                          ad.imageUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => _fallbackSlide(ad),
                        )
                      : _fallbackSlide(ad),
                );
              },
            ),
            Positioned(
              bottom: 9,
              left: 0,
              right: 0,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_ads.length, (i) => AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _index ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: i == _index ? orange : Colors.white54,
                    borderRadius: BorderRadius.circular(8),
                  ),
                )),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _fallbackSlide(_AdvertisementSlide ad) {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [purple, Color(0xFF7026A8), Color(0xFF32105A)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(silsilaText(ad.title), style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900)),
                const SizedBox(height: 7),
                Text(silsilaText(ad.subtitle), style: const TextStyle(color: orange, fontSize: 14, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 66,
            height: 66,
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(20)),
            child: Icon(ad.icon, size: 40, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

class _HomeTickerAdsStrip extends StatefulWidget {
  const _HomeTickerAdsStrip({this.activityCode, this.onBrandTap});
  final String? activityCode;
  final ValueChanged<String>? onBrandTap;

  @override
  State<_HomeTickerAdsStrip> createState() => _HomeTickerAdsStripState();
}

class _HomeTickerAdsStripState extends State<_HomeTickerAdsStrip> {
  static const double _itemWidth = 66;
  static const double _itemGap = 4;
  static const double _circleSize = 58;
  final ScrollController _scrollController = ScrollController();
  Timer? _autoScrollTimer;
  Timer? _manualResumeTimer;
  bool _manualScrollPaused = false;
  List<Map<String, dynamic>> _ads = const [];
  int _requestVersion = 0;

  @override
  void initState() {
    super.initState();
    _load();
    _autoScrollTimer = Timer.periodic(const Duration(milliseconds: 24), (_) {
      if (!mounted || _manualScrollPaused || !_scrollController.hasClients || _ads.length < 2) return;
      final cycleExtent = _ads.length * _itemWidth;
      final position = _scrollController.position;
      if (position.pixels >= cycleExtent) {
        _scrollController.jumpTo(position.pixels - cycleExtent);
      } else {
        _scrollController.jumpTo(
          (position.pixels + .55).clamp(0.0, position.maxScrollExtent).toDouble(),
        );
      }
    });
  }

  @override
  void didUpdateWidget(covariant _HomeTickerAdsStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activityCode != widget.activityCode) _load();
  }

  Future<void> _load() async {
    final requestVersion = ++_requestVersion;
    _manualResumeTimer?.cancel();
    _manualScrollPaused = false;
    if (mounted) setState(() => _ads = const []);
    final activityCode = widget.activityCode?.trim();
    // Never briefly show the global catalogue while the selected activity
    // code is still resolving during app startup or an activity switch.
    if (activityCode == null || activityCode.isEmpty) return;
    final client = database;
    if (client == null) return;
    try {
      final rows = await client.rpc('get_silsila_public_ticker_ads', params: {
        'p_activity_code': widget.activityCode,
      });
      final loaded = (rows as List)
          .whereType<Map<String, dynamic>>()
          .where((row) => row['brand_id'] != null)
          .toList()
        ..sort((a, b) => ((a['slot_no'] as num?)?.toInt() ?? 0)
            .compareTo((b['slot_no'] as num?)?.toInt() ?? 0));
      if (!mounted || requestVersion != _requestVersion) return;
      setState(() => _ads = loaded);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scrollController.hasClients) {
          _scrollController.jumpTo(0);
        }
      });
    } catch (_) {
      // Optional ticker ads must never block the customer home screen.
    }
  }

  @override
  void dispose() {
    _autoScrollTimer?.cancel();
    _manualResumeTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_ads.isEmpty) return const SizedBox.shrink();
    final copies = _ads.length > 1
        ? (MediaQuery.of(context).size.width / (_ads.length * _itemWidth)).ceil() + 2
        : 1;
    final repeatedCount = _ads.length * copies;
    return SizedBox(
      height: 82,
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification is ScrollStartNotification &&
              notification.dragDetails != null) {
            _manualScrollPaused = true;
            _manualResumeTimer?.cancel();
          } else if (notification is ScrollEndNotification &&
              _manualScrollPaused) {
            _manualResumeTimer?.cancel();
            _manualResumeTimer = Timer(const Duration(milliseconds: 1200), () {
              _manualScrollPaused = false;
            });
          }
          return false;
        },
        child: ListView.builder(
        controller: _scrollController,
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 2),
        itemCount: repeatedCount,
        itemBuilder: (context, index) {
          final ad = _ads[index % _ads.length];
          final logo = _decodeDatabaseBytea(ad['logo_data']);
          final brandName = (ad['brand_name'] ?? '').toString().trim();
          return GestureDetector(
            onTap: brandName.isEmpty ? null : () => widget.onBrandTap?.call(brandName),
            child: SizedBox(
            width: _itemWidth,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: _itemGap),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: _circleSize,
                    height: _circleSize,
                    padding: const EdgeInsets.all(3),
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: SweepGradient(
                        colors: [orange, pink, purple, orange],
                      ),
                    ),
                    child: Container(
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                      ),
                      padding: const EdgeInsets.all(4),
                      clipBehavior: Clip.antiAlias,
                      alignment: Alignment.center,
                      child: ClipOval(
                        child: SizedBox(
                          width: 46,
                          height: 46,
                          child: logo == null
                              ? const Center(child: Icon(
                                  Icons.storefront_outlined,
                                  color: purple,
                                  size: 27,
                                ))
                              : Image.memory(
                                  logo,
                                  width: 46,
                                  height: 46,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => const Center(child: Icon(
                                    Icons.storefront_outlined,
                                    color: purple,
                                    size: 27,
                                  )),
                                ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  SizedBox(
                    width: _itemWidth,
                    child: Text(
                      brandName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 9,
                        height: 1.1,
                        fontWeight: FontWeight.w700,
                        color: purple,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ),
          );
        },
        ),
      ),
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({
    super.key,
    this.testRole,
    this.testAccountName,
    this.initialActivity,
  });

  final String? testRole;
  final String? testAccountName;
  final String? initialActivity;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int tab = 3;
  String selectedEntity = 'فئات';
  String browseSubcategory = 'الكل';
  bool listViewMode = true;
  bool showProductImages = true;
  bool enlargeCategoryImages = false;
  final Set<String> expandedCatalogCategories = <String>{};
  final Set<String> expandedCatalogSubcategories = <String>{};
  final Set<String> expandedCatalogBrands = <String>{};
  String activity = activityTypes.isNotEmpty ? activityTypes.first : 'مواد غذائية';
  String? currentActivityCode;
  OverlayEntry? _introAdEntry;
  Timer? _introAdTimer;
  VideoPlayerController? _introVideoController;
  String selectedCategory = 'الكل';
  String? adSupplierTargetId;
  String search = '';
  bool searchExpanded = false;
  String accountName = 'تاجر سلسلة';
  final favorites = <String>{};
  final favoriteService = FavoriteService();
  final cart = <String, int>{};
  final cartProducts = <String, Product>{};
  final searchController = TextEditingController();
  final GlobalKey<_MarketPostsSectionState> marketPostsKey =
      GlobalKey<_MarketPostsSectionState>();
  final productService = ProductService();
  final supplierService = SupplierService();
  final categoryService = CategoryService();
  List<String> liveCategoryNames = [];
  final Map<String, Uint8List> liveCategoryImages = <String, Uint8List>{};
  final Map<String, String> liveCategoryImageMimes = <String, String>{};
  List<Product> liveProducts = [];
  List<Map<String, dynamic>> liveSuppliers = [];
  bool loadingLiveSuppliers = false;
  bool _suppliersLoaded = false;
  List<Map<String, dynamic>> liveCustomers = [];
  bool loadingLiveCustomers = false;
  bool _customersLoaded = false;
  List<Map<String, dynamic>> liveShippingCompanies = [];
  bool loadingLiveShippingCompanies = false;
  bool _shippingCompaniesLoaded = false;
  bool _categoriesLoaded = false;
  bool _productsLoaded = false;
  bool isAdmin = false;
  bool isApprovedSupplier = false;
  int unreadNotifications = 0;
  bool loadingLiveProducts = false;
  String? productLoadMessage;

  // Real catalog data takes precedence whenever Supabase is configured.
  // Demo catalog entries are shown only in offline/demo mode, never as live inventory.
  List<Product> get allProducts =>
      liveProducts.isNotEmpty ? liveProducts : (database == null ? products : const <Product>[]);

  List<String> get visibleCategoryNames => liveCategoryNames.isNotEmpty
      ? ['الكل', ...liveCategoryNames]
      : (database == null ? categories : const <String>['الكل']);

  @override
  void dispose() {
    _closeStartupAdvertisement();
    searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialActivity != null && activityTypes.contains(widget.initialActivity)) {
      activity = widget.initialActivity!;
    }
    _loadActivityCodeAndIntroAd();
    // The home view opens on categories. Load only the catalog needed for
    // that view; supplier/customer/shipping directories are fetched on demand.
    _ensureBrowseEntityLoaded(selectedEntity);
    loadCurrentRole();
    loadFavoriteKeys();
    loadUnreadNotifications();
  }

  Future<void> _loadActivityCodeAndIntroAd() async {
    final selected = await ActivityService().findActivity(activity);
    if (!mounted) return;
    final code = selected?['code']?.toString();
    setState(() => currentActivityCode = code);
    // Popup advertising has been permanently disabled; the app opens directly.
  }

  Future<void> _handleAdDestination(String type, String? code) async {
    if (type == 'category') {
      try {
        final rows = await categoryService.getCategories(limit: 500);
        final matches = rows.where((row) =>
            (row['category_code'] ?? row['code'] ?? '').toString().trim() ==
            (code ?? '').trim()).toList();
        final match = matches.isEmpty ? null : matches.first;
        final name = match?['category_name']?.toString() ?? match?['name']?.toString();
        if (!mounted) return;
        setState(() {
          selectedEntity = 'فئات';
          selectedCategory = name ?? 'الكل';
          browseSubcategory = name ?? 'الكل';
          adSupplierTargetId = null;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() {
          selectedEntity = 'فئات';
          selectedCategory = 'الكل';
          browseSubcategory = 'الكل';
        });
      }
    } else if (type == 'supplier') {
      if (!mounted) return;
      setState(() {
        selectedEntity = 'موردين';
        browseSubcategory = 'الكل';
        adSupplierTargetId = (code ?? '').trim().isEmpty ? null : code!.trim();
        search = '';
      });
    }
  }

  Future<void> _showStartupAdvertisement(String? activityCode) async {
    if (_startupIntroAdvertisementAttempted) return;
    _startupIntroAdvertisementAttempted = true;
    final client = database;
    if (client == null) return;
    try {
      final rows = await client.rpc('get_silsila_public_intro_ad', params: {
        'p_activity_code': activityCode,
      });
      final candidates = (rows as List).whereType<Map<String, dynamic>>();
      if (candidates.isEmpty || !mounted) return;
      final row = candidates.first;
      final path = row['storage_path']?.toString() ?? '';
      final mime = row['mime_type']?.toString() ?? '';
      if (path.isEmpty) return;
      final url = client.storage.from('silsila-public-ads').getPublicUrl(path);
      final duration = ((row['duration_seconds'] as num?)?.toInt() ?? 4).clamp(1, 120).toInt();
      VideoPlayerController? video;
      if (mime == 'video/mp4' || path.toLowerCase().endsWith('.mp4')) {
        video = VideoPlayerController.networkUrl(Uri.parse(url));
        await video.initialize();
        await video.setLooping(true);
        await video.setVolume(0);
        await video.play();
        if (!mounted) { await video.dispose(); return; }
        _introVideoController = video;
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (!mounted) return;
      _introAdEntry = OverlayEntry(builder: (overlayContext) => Center(
        child: Material(
          color: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.of(overlayContext).size.width * .88,
                maxHeight: MediaQuery.of(overlayContext).size.height * .72,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (video != null)
                      AspectRatio(
                        aspectRatio: video.value.aspectRatio > 0 ? video.value.aspectRatio : 16 / 9,
                        child: VideoPlayer(video),
                      )
                    else
                      Image.network(url, fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                    if (video != null)
                      Positioned(
                        bottom: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(color: Colors.white.withValues(alpha: .94), borderRadius: BorderRadius.circular(16)),
                          child: const SilsilaWhiteLogo(height: 48),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ));
      Overlay.of(context, rootOverlay: true).insert(_introAdEntry!);
      _introAdTimer = Timer(Duration(seconds: duration), _closeStartupAdvertisement);
    } catch (_) {
      // Startup media is optional and must never block app entry.
      _closeStartupAdvertisement();
    }
  }


  void _closeStartupAdvertisement() {
    _introAdTimer?.cancel();
    _introAdTimer = null;
    _introAdEntry?.remove();
    _introAdEntry = null;
    _introVideoController?.dispose();
    _introVideoController = null;
  }

  void _ensureBrowseEntityLoaded(String entity) {
    if (database == null) return;
    switch (entity) {
      case 'فئات':
        if (!_categoriesLoaded) loadLiveCategories();
        if (!_productsLoaded && !loadingLiveProducts) loadLiveProducts();
        break;
      case 'موردين':
        if (!_suppliersLoaded && !loadingLiveSuppliers) loadLiveSuppliers();
        break;
      case 'عملاء':
        if (!_customersLoaded && !loadingLiveCustomers) loadLiveCustomers();
        break;
      case 'شركات شحن':
        if (!_shippingCompaniesLoaded && !loadingLiveShippingCompanies) {
          loadLiveShippingCompanies();
        }
        break;
    }
  }

  Future<void> _changeActivity(String nextActivity) async {
    if (nextActivity == activity) return;
    setState(() {
      activity = nextActivity;
      selectedCategory = 'الكل';
      browseSubcategory = 'الكل';
      liveProducts = [];
      liveSuppliers = [];
      liveCustomers = [];
      liveShippingCompanies = [];
      _productsLoaded = false;
      _categoriesLoaded = false;
      _suppliersLoaded = false;
      _customersLoaded = false;
      _shippingCompaniesLoaded = false;
      adSupplierTargetId = null;
      currentActivityCode = null;
    });
    _ensureBrowseEntityLoaded(selectedEntity);
    final selected = await ActivityService().findActivity(nextActivity);
    if (!mounted) return;
    setState(() => currentActivityCode = selected?['code']?.toString());
  }

  Future<void> loadUnreadNotifications() async {
    if (database?.auth.currentUser == null) {
      if (mounted) setState(() => unreadNotifications = 0);
      return;
    }
    try {
      final count = await NotificationService().getUnreadCount();
      if (mounted) setState(() => unreadNotifications = count);
    } catch (_) {
      // Keep the header usable if notifications are temporarily unavailable.
    }
  }

  Future<void> openNotifications() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: SilsilaLanguage.isEnglish ? TextDirection.ltr : TextDirection.rtl,
          child: Scaffold(
            appBar: AppBar(title: Text(silsilaText(silsilaText('الإشعارات')))),
            body: NotificationsScreen(),
          ),
        ),
      ),
    );
    await loadUnreadNotifications();
  }

  Future<void> loadFavoriteKeys() async {
    if (database?.auth.currentUser == null) return;
    try {
      final keys = await favoriteService.getFavoriteKeys();
      if (!mounted) return;
      setState(() {
        favorites.removeWhere((key) => key.startsWith('product:') || key.startsWith('supplier:'));
        favorites.addAll(keys);
      });
    } catch (_) {
      // Keep local favorites usable when the account is offline or not signed in.
    }
  }

  String favoriteLabel(String key) {
    if (key.startsWith('product:')) {
      final id = key.substring('product:'.length);
      for (final product in allProducts) {
        if (product.id?.toString() == id) return product.name;
      }
      return 'منتج محفوظ';
    }
    if (key.startsWith('supplier:')) {
      final id = key.substring('supplier:'.length);
      for (final supplier in liveSuppliers) {
        if ((supplier['id'] ?? '').toString() == id) {
          return (supplier['full_name'] ?? 'مورد محفوظ').toString();
        }
      }
      return 'مورد محفوظ';
    }
    return key;
  }

  Future<void> toggleProductFavorite(Product product) async {
    final key = product.id == null ? product.name : 'product:${product.id}';
    final next = !favorites.contains(key);
    setState(() {
      if (next) {
        favorites.add(key);
      } else {
        favorites.remove(key);
      }
    });
    if (product.id == null || database?.auth.currentUser == null) return;
    try {
      await favoriteService.setProductFavorite(productId: product.id!, favorite: next);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (next) {
          favorites.remove(key);
        } else {
          favorites.add(key);
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر حفظ المفضلة: ${e.toString()}')),
      );
    }
  }

  Future<void> toggleSupplierFavorite(String supplierId) async {
    final key = 'supplier:$supplierId';
    final next = !favorites.contains(key);
    setState(() {
      if (next) {
        favorites.add(key);
      } else {
        favorites.remove(key);
      }
    });
    if (database?.auth.currentUser == null) return;
    try {
      await favoriteService.setSupplierFavorite(supplierId: supplierId, favorite: next);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (next) {
          favorites.remove(key);
        } else {
          favorites.add(key);
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر حفظ المورد في المفضلة: ${e.toString()}')),
      );
    }
  }

  Future<void> loadLiveCategories() async {
    if (database == null) return;
    try {
      final selectedActivity = await ActivityService().findActivity(activity);
      final activityCode = selectedActivity?['code']?.toString();
      final rows = await categoryService.getCategories(
        activityType: activity,
        activityCode: activityCode,
        limit: 500,
      );
      if (!mounted) return;
      setState(() {
        _categoriesLoaded = true;
        final rootRows = rows.where((row) => row['parent_id'] == null).toList();
        liveCategoryNames = rootRows
            .map((row) => (row['name'] ?? '').toString())
            .where((name) => name.trim().isNotEmpty)
            .toSet()
            .toList();
        liveCategoryImages
          ..clear()
          ..addEntries(rootRows.map((row) => MapEntry(
              (row['name'] ?? '').toString(),
              _decodeDatabaseBytea(row['image_data']),
            )).where((entry) => entry.value != null).map((entry) => MapEntry(entry.key, entry.value!)));
        liveCategoryImageMimes
          ..clear()
          ..addEntries(rootRows
              .where((row) => (row['image_mime_type'] ?? '').toString().isNotEmpty)
              .map((row) => MapEntry(
                    (row['name'] ?? '').toString(),
                    (row['image_mime_type'] ?? '').toString(),
                  )));
        if (!visibleCategoryNames.contains(selectedCategory)) {
          selectedCategory = 'الكل';
        }
      });
    } catch (_) {
      if (mounted) setState(() => liveCategoryNames = []);
    }
  }

  Future<void> loadCurrentRole() async {
    if (widget.testRole != null) {
      if (mounted) {
        setState(() {
          isAdmin = false;
          isApprovedSupplier = widget.testRole == 'supplier';
          if (widget.testAccountName != null) {
            accountName = widget.testAccountName!;
          }
        });
      }
      return;
    }
    try {
      final profile = await ProfileService().getMyProfile();
      if (mounted) setState(() {
        isAdmin = profile?['role'] == 'admin';
        isApprovedSupplier = profile?['role'] == 'supplier' &&
            ['approved', 'active', 'مفعل', 'معتمد'].contains(profile?['account_status']);
      });
    } catch (_) {
      if (mounted) setState(() { isAdmin = false; isApprovedSupplier = false; });
    }
  }

  Future<void> loadLiveSuppliers() async {
    if (database == null) return;
    if (mounted) setState(() => loadingLiveSuppliers = true);
    try {
      final rows = await supplierService.getSuppliers(activityType: activity, limit: 100);
      if (!mounted) return;
      setState(() {
        _suppliersLoaded = true;
        liveSuppliers = rows;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => liveSuppliers = []);
    } finally {
      if (mounted) setState(() => loadingLiveSuppliers = false);
    }
  }

  Future<void> loadLiveCustomers() async {
    if (database == null) return;
    if (mounted) setState(() => loadingLiveCustomers = true);
    try {
      final rows = await database!
          .from('customer_directory')
          .select('id,full_name,activity_type,customer_type,governorate,district')
          .eq('activity_type', activity)
          .order('full_name', ascending: true)
          .limit(100);
      if (!mounted) return;
      setState(() {
        _customersLoaded = true;
        liveCustomers = List<Map<String, dynamic>>.from(rows);
      });
    } catch (_) {
      if (mounted) setState(() => liveCustomers = []);
    } finally {
      if (mounted) setState(() => loadingLiveCustomers = false);
    }
  }

  Future<void> loadLiveShippingCompanies() async {
    if (database == null) return;
    if (mounted) setState(() => loadingLiveShippingCompanies = true);
    try {
      final rows = await DeliveryService().getShippingCompanies(limit: 100);
      if (!mounted) return;
      setState(() {
        _shippingCompaniesLoaded = true;
        liveShippingCompanies = rows;
      });
    } catch (_) {
      if (mounted) setState(() => liveShippingCompanies = []);
    } finally {
      if (mounted) setState(() => loadingLiveShippingCompanies = false);
    }
  }

  Future<void> loadLiveProducts() async {
    if (database == null) return;
    if (mounted) setState(() {
      loadingLiveProducts = true;
      productLoadMessage = null;
    });
    try {
      final rows = await productService.getProducts(
        activityType: activity,
        limit: 300,
      );
      Map<String, double> activeOfferPrices = <String, double>{};
      try {
        activeOfferPrices = await OfferService().getActiveProductOfferPrices();
      } catch (_) {
        // Product browsing should remain available if offer data is unavailable.
      }
      final mapped = rows.map((row) {
        final category = (row['category'] ??
                row['category_name'] ??
                '').toString();
        final rawId = row['id'];
        final id = rawId?.toString().trim();
        final rawPrice = row['price'];
        final price = rawPrice is num
            ? rawPrice.toDouble()
            : double.tryParse(rawPrice?.toString() ?? '') ?? 0;
        final rawMin = row['min_quantity'] ?? row['minimum_quantity'];
        final minQuantity = rawMin is num
            ? rawMin.toInt()
            : int.tryParse(rawMin?.toString() ?? '') ?? 1;
        return Product(
          (row['name'] ?? '').toString(),
          category,
          price,
          (row['unit'] ?? 'كبري').toString(),
          _iconForCategory(category),
          id: (id == null || id.isEmpty) ? null : id,
          supplierId: row['supplier_id']?.toString(),
          minQuantity: minQuantity < 1 ? 1 : minQuantity,
          imageUrl: null,
          // Full-size image bytes are fetched lazily when the product group is opened.
          imageBytes: null,
          subcategory: (row['subcategory'] ?? '').toString().trim().isEmpty ? null : row['subcategory'].toString(),
          brand: (row['brand'] ?? '').toString().trim().isEmpty ? null : row['brand'].toString(),
          packageCount: (row['package_count'] is num ? (row['package_count'] as num).toInt() : int.tryParse((row['package_count'] ?? '1').toString()) ?? 1).clamp(1, 100000).toInt(),
          smallUnit: (row['small_unit'] ?? '').toString().trim().isEmpty ? null : row['small_unit'].toString(),
          offerPrice: activeOfferPrices[id ?? ''] ??
              (row['offer_price'] is num
                  ? (row['offer_price'] as num).toDouble()
                  : double.tryParse((row['offer_price'] ?? '').toString())),
        );
      }).where((p) => p.id != null && p.name.trim().isNotEmpty).toList();
      if (!mounted) return;
      setState(() {
        _productsLoaded = true;
        liveProducts = mapped;
        loadingLiveProducts = false;
        productLoadMessage = mapped.isEmpty
            ? 'لا توجد منتجات منشورة من الموردين المعتمدين حتى الآن.'
            : null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        loadingLiveProducts = false;
        productLoadMessage = 'تعذر تحميل الكتالوج الفعلي الآن؛ حدّث البيانات أو حاول لاحقًا.';
      });
    }
  }

  IconData _iconForCategory(String category) {
    if (category.contains('زيت')) return Icons.water_drop;
    if (category.contains('سمن')) return Icons.breakfast_dining;
    if (category.contains('مكرون')) return Icons.ramen_dining;
    if (category.contains('مشروب') || category.contains('عصير')) {
      return Icons.local_drink;
    }
    if (category.contains('منظف')) return Icons.cleaning_services;
    if (category.contains('ورقي')) return Icons.inventory_2;
    if (category.contains('جبن') || category.contains('ألبان')) {
      return Icons.local_cafe;
    }
    return Icons.shopping_basket;
  }

  Widget _categoryArtwork(String category, {double size = 44}) {
    final bytes = liveCategoryImages[category];
    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: SizedBox(
        width: size, height: size,
        child: bytes == null
            ? Container(color: const Color(0xFFF5EFFB), alignment: Alignment.center,
                child: Icon(_iconForCategory(category), color: purple, size: size * .52))
            : liveCategoryImageMimes[category] == 'image/svg+xml'
                ? SvgPicture.memory(bytes, fit: BoxFit.contain, width: size, height: size)
                : Image.memory(bytes, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(color: const Color(0xFFF5EFFB),
                      alignment: Alignment.center,
                      child: Icon(_iconForCategory(category), color: purple, size: size * .52))),
      ),
    );
  }

  Product? productForCartKey(String key) {
    final stored = cartProducts[key];
    if (stored != null) return stored;
    for (final product in allProducts) {
      if (product.cartKey == key) return product;
    }
    return null;
  }

  double get total {
    double value = 0;
    for (final entry in cart.entries) {
      final product = productForCartKey(entry.key);
      if (product != null) value += product.price * entry.value;
    }
    return value;
  }

  void addToCart(Product product) {
    const maxQuantityPerProduct = CartService.maxQuantityPerProduct;
    final key = product.cartKey;
    final currentQuantity = cart[key] ?? 0;
    final nextQuantity = currentQuantity == 0
        ? product.minQuantity
        : currentQuantity + 1;

    if (nextQuantity < 1 || nextQuantity > maxQuantityPerProduct) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(silsilaText(silsilaText('وصلت للحد الأقصى المسموح لكمية هذا المنتج.')))),
      );
      return;
    }

    setState(() {
      cartProducts[key] = product;
      cart[key] = nextQuantity;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('تمت إضافة ${product.name} إلى السلة'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  void openPage(String title, Widget page) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: SilsilaLanguage.isEnglish ? TextDirection.ltr : TextDirection.rtl,
          child: Scaffold(
            appBar: AppBar(title: Text(title)),
            body: page,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      OffersScreen(activityType: activity, canManage: isApprovedSupplier || isAdmin, availableProducts: allProducts),
      marketPage(),
      StoriesScreen(activityType: activity),
      homePage(),
      cartPage(),
      favoritesPage(),
    ];

    return Directionality(
      textDirection: SilsilaLanguage.isEnglish ? TextDirection.ltr : TextDirection.rtl,
      child: Scaffold(
        drawer: Drawer(
          child: SafeArea(
            child: Directionality(
              textDirection: SilsilaLanguage.isEnglish ? TextDirection.ltr : TextDirection.rtl,
              child: morePage(),
            ),
          ),
        ),
        appBar: AppBar(
          toolbarHeight: 58,
          titleSpacing: 1,
          leadingWidth: 128,
          title: Row(
            mainAxisSize: MainAxisSize.max,
            children: [
              if (searchExpanded)
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    height: 40,
                    child: TextField(
                      controller: searchController,
                      autofocus: true,
                      textInputAction: TextInputAction.search,
                      onChanged: (value) => setState(() => search = value),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'ابحث عن فئة أو صنف أو مورد أو عميل...',
                        hintStyle: const TextStyle(fontSize: 11),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(9),
                          borderSide: BorderSide(color: purple.withValues(alpha: .18)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(9),
                          borderSide: BorderSide(color: purple.withValues(alpha: .18)),
                        ),
                        suffixIcon: search.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'مسح البحث',
                                visualDensity: VisualDensity.compact,
                                constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                                padding: EdgeInsets.zero,
                                onPressed: () {
                                  searchController.clear();
                                  setState(() => search = '');
                                },
                                icon: const Icon(Icons.close, size: 17),
                              ),
                      ),
                    ),
                  ),
                ),
              IconButton(
                tooltip: 'بحث',
                visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
                constraints: const BoxConstraints.tightFor(width: 34, height: 38),
                padding: EdgeInsets.zero,
                color: Colors.white,
                icon: const Icon(Icons.search_rounded, size: 23),
                onPressed: () => setState(() {
                  searchExpanded = !searchExpanded;
                  if (!searchExpanded) {
                    searchController.clear();
                    search = '';
                  }
                }),
              ),
            ],
          ),
          leading: Builder(
            builder: (drawerContext) => Row(
              children: [
                IconButton(
                  tooltip: 'المزيد',
                  visualDensity: VisualDensity.compact,
                  color: Colors.white,
                  icon: const Icon(Icons.menu_rounded, size: 23),
                  onPressed: () => Scaffold.of(drawerContext).openDrawer(),
                ),
                const SizedBox(width: 7),
                const SilsilaWhiteLogo(width: 72, height: 42),
              ],
            ),
          ),
          actions: [
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 1, end: 1),
              child: Container(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFFFFC15A), orange, Color(0xFFE88900)],
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withValues(alpha: .72), width: 1),
                  boxShadow: [
                    BoxShadow(color: orange.withValues(alpha: .38), blurRadius: 9, spreadRadius: 1),
                  ],
                ),
                child: IconButton(
                  tooltip: 'تغيير اللغة',
                  visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
                  constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                  padding: EdgeInsets.zero,
                  onPressed: () => SilsilaLanguage.setLanguage(SilsilaLanguage.isEnglish ? 'ar' : 'en'),
                  icon: Text(
                    SilsilaLanguage.isEnglish ? 'ع' : 'EN',
                    style: const TextStyle(color: purple, fontWeight: FontWeight.w900, fontSize: 11),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'الإشعارات',
              visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
              constraints: const BoxConstraints.tightFor(width: 34, height: 38),
              padding: EdgeInsets.zero,
              onPressed: openNotifications,
              icon: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Icon(Icons.notifications_none_rounded),
                  if (unreadNotifications > 0)
                    Positioned(
                      top: -7,
                      right: -9,
                      child: Container(
                        constraints: const BoxConstraints(
                          minWidth: 17,
                          minHeight: 17,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: const BoxDecoration(
                          color: pink,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          unreadNotifications > 99
                              ? '99+'
                              : '$unreadNotifications',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'تحديث البيانات',
              visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
              constraints: const BoxConstraints.tightFor(width: 34, height: 38),
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.refresh_rounded, size: 21),
              onPressed: () {
                loadLiveProducts();
                loadLiveSuppliers();
                loadLiveCategories();
                loadUnreadNotifications();
              },
            ),
            const SizedBox(width: 2),
          ],
        ),
        body: IndexedStack(index: tab, children: pages),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Container(
            decoration: BoxDecoration(
              color: purple,
              border: const Border(top: BorderSide(color: Color(0xFF6B2BB2), width: 1)),
              boxShadow: [
                BoxShadow(
                  color: pink.withValues(alpha: .16),
                  blurRadius: 16,
                  offset: const Offset(0, -4),
                ),
                BoxShadow(
                  color: purple.withValues(alpha: .22),
                  blurRadius: 8,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
            child: Row(
              children: [
                _quickTask(Icons.local_offer_outlined, 'العروض', 0),
                _quickTask(Icons.storefront_outlined, 'سوق التجار', 1),
                _quickTask(Icons.auto_awesome_outlined, 'القصص', 2),
                _quickTask(Icons.home_rounded, 'الرئيسية', 3),
                _quickTask(
                  Icons.shopping_cart_outlined,
                  'السلة',
                  4,
                  badgeCount: cart.values.fold<int>(0, (a, b) => a + b),
                ),
                _quickTask(
                  Icons.favorite_border_rounded,
                  'المفضلة',
                  5,
                  badgeCount: favorites.length,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _quickTask(
    IconData icon,
    String label,
    int index, {
    int badgeCount = 0,
  }) {
    final selected = tab == index;
    return Expanded(
      child: Material(
        color: selected ? orange.withValues(alpha: .18) : Colors.transparent,
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: () => setState(() => tab = index),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 1),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(
                      icon,
                      size: 22,
                      color: Colors.white,
                    ),
                    if (badgeCount > 0)
                      Positioned(
                        top: -6,
                        right: -9,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          decoration: const BoxDecoration(
                            color: pink,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            badgeCount > 99 ? '99+' : '$badgeCount',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 8,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight:
                          selected ? FontWeight.bold : FontWeight.normal,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget homePage() {
    final visible = allProducts.where((p) {
      final categoryMatch =
          selectedCategory == 'الكل' || p.category == selectedCategory;
      final q = search.trim().toLowerCase();
      final searchMatch = q.isEmpty ||
          p.name.toLowerCase().contains(q) ||
          p.category.toLowerCase().contains(q) ||
          (p.brand ?? '').toLowerCase().contains(q);
      return categoryMatch && searchMatch;
    }).toList();

    const entities = <String>['فئات', 'موردين', 'عملاء', 'شركات شحن'];
    final browseSubcategories = selectedEntity == 'فئات'
        ? <String>['الكل', ...visibleCategoryNames.where((c) => c != 'الكل')]
        : selectedEntity == 'موردين'
            ? const <String>['الكل', 'شركة إنتاج', 'جملة جملة', 'جملة', 'توزيع', 'منصة']
            : selectedEntity == 'عملاء'
                ? const <String>['الكل', 'منصة', 'جملة جملة', 'جملة', 'توزيع', 'تصدير', 'سلسلة محلات', 'ماركت', 'ميني ماركت', 'كشك', 'تموين', 'مسجد/كنيسة/جمعية', 'عطارة وعلافة', 'صيدلية', 'منظفات', 'جيم/بلايستيشن', 'مستشفى/صيدلية', 'جيش/شرطة']
                : const <String>['الكل', 'شحن دولي', 'جميع المحافظات', 'قاهرة كبرى', 'شركة محدودة', 'أخرى'];
    final categoryBrowseNames = browseSubcategory == 'الكل'
        ? visibleCategoryNames.where((c) => c != 'الكل').toList()
        : visibleCategoryNames.where((c) => c == browseSubcategory).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 18),
      children: [
        if (loadingLiveProducts)
          const LinearProgressIndicator(minHeight: 2),
        _HomeAdvertisementsCarousel(activityCode: currentActivityCode, onDestinationTap: _handleAdDestination),
        const SizedBox(height: 6),
        _HomeTickerAdsStrip(
          activityCode: currentActivityCode,
          onBrandTap: (brandName) {
            setState(() {
              selectedEntity = 'فئات';
              selectedCategory = 'الكل';
              browseSubcategory = 'الكل';
              search = brandName;
              searchController.text = brandName;
              expandedCatalogBrands.clear();
            });
          },
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const SizedBox(
              width: 58,
              child: Text(
                'نوع نشاط',
                textAlign: TextAlign.right,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 9,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                  color: purple,
                ),
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: SizedBox(
                height: 43,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: activityTypes.map((type) {
                    final selected = activity == type;
                    return Padding(
                      padding: const EdgeInsetsDirectional.only(end: 7),
                      child: ChoiceChip(
                        avatar: Icon(
                          Icons.business_center_outlined,
                          size: 17,
                          color: selected ? Colors.white : purple,
                        ),
                        label: Text(type),
                        selected: selected,
                        showCheckmark: false,
                        labelStyle: TextStyle(
                          fontSize: 12,
                          color: selected ? Colors.white : purple,
                          fontWeight: FontWeight.w600,
                        ),
                        backgroundColor: Colors.white,
                        selectedColor: purple,
                        side: BorderSide(
                          color: purple.withValues(alpha: .15),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        onSelected: (_) {
                          if (activity == type) return;
                          _changeActivity(type);
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const SizedBox(
              width: 58,
              child: Text(
                'تصفح حسب',
                textAlign: TextAlign.right,
                maxLines: 1,
                style: TextStyle(fontSize: 9, height: 1.1, fontWeight: FontWeight.w700, color: purple),
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: SizedBox(
                height: 34,
                child: Row(
                  children: entities.map((entity) {
                    final selected = selectedEntity == entity;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(end: 5),
                        child: ChoiceChip(
                          label: Center(child: Text(entity, maxLines: 1, overflow: TextOverflow.ellipsis)),
                          selected: selected,
                          showCheckmark: false,
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          labelStyle: TextStyle(fontSize: 10.5, height: 1.0, color: selected ? Colors.white : purple, fontWeight: FontWeight.w700),
                          backgroundColor: Colors.white,
                          selectedColor: purple,
                          side: BorderSide(color: purple.withValues(alpha: .15)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                          onSelected: (_) {
                            setState(() {
                              selectedEntity = entity;
                              selectedCategory = 'الكل';
                              browseSubcategory = 'الكل';
                            });
                            _ensureBrowseEntityLoaded(entity);
                          },
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        SizedBox(
          height: 31,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: browseSubcategories.map((category) {
              final selected = browseSubcategory == category;
              return Padding(
                padding: const EdgeInsetsDirectional.only(end: 5),
                child: ChoiceChip(
                  label: Text(category, maxLines: 1),
                  selected: selected,
                  showCheckmark: false,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 5),
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  labelStyle: TextStyle(
                    fontSize: 10,
                    color: selected ? Colors.white : purple,
                    fontWeight: FontWeight.w600,
                  ),
                  backgroundColor: Colors.white,
                  selectedColor: orange,
                  side: BorderSide(color: purple.withValues(alpha: .12)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  onSelected: (_) => setState(() {
                    browseSubcategory = category;
                    if (selectedEntity == 'فئات') selectedCategory = category;
                  }),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 7),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 3, bottom: 5),
            child: Text(
              silsilaText('طريقة العرض'),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: purple),
            ),
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: purple.withValues(alpha: .16)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _viewModeButton(
                  icon: Icons.grid_view_rounded,
                  label: 'شبكي',
                  selected: !listViewMode,
                  onTap: () => setState(() => listViewMode = false),
                ),
                const SizedBox(width: 5),
                _viewModeButton(
                  icon: Icons.view_list_rounded,
                  label: 'قائمة',
                  selected: listViewMode,
                  onTap: () => setState(() => listViewMode = true),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 7),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: InkWell(
            borderRadius: BorderRadius.circular(9),
            onTap: () => setState(() => enlargeCategoryImages = !enlargeCategoryImages),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    enlargeCategoryImages ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                    color: enlargeCategoryImages ? purple : Colors.black45,
                    size: 18,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    enlargeCategoryImages ? 'صور مكبرة' : 'لا',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: enlargeCategoryImages ? purple : Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 13),
        if (selectedEntity == 'فئات') ...[
          _sectionTitle('فئات الأصناف', categoryBrowseNames.length),
          const SizedBox(height: 8),
          if (categoryBrowseNames.isEmpty)
            Padding(
              padding: EdgeInsets.all(20),
              child: Text(silsilaText(silsilaText('لا توجد فئات مسجلة حتى الآن.')), textAlign: TextAlign.center),
            ),
          if (listViewMode) ...[
          ...categoryBrowseNames.map((category) {
            final expanded = expandedCatalogCategories.contains(category);
            final productsInCategory = visible.where((p) => p.category == category).toList();
            return Card(
              margin: const EdgeInsets.only(bottom: 7),
              child: Column(
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => setState(() {
                      if (expanded) {
                        expandedCatalogCategories.remove(category);
                      } else {
                        expandedCatalogCategories.add(category);
                      }
                    }),
                    child: Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(10, 7, 10, 7),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(category, maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w700)),
                                const SizedBox(height: 3),
                                Text('${productsInCategory.length} صنف',
                                  style: const TextStyle(fontSize: 11, color: Colors.black54)),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          _categoryArtwork(category, size: enlargeCategoryImages ? 69 : 46),
                          const SizedBox(width: 5),
                          Icon(expanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down, color: purple),
                        ],
                      ),
                    ),
                  ),
                  if (expanded)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 12, end: 12, bottom: 10),
                      child: productsInCategory.isEmpty
                          ? Align(
                              alignment: Alignment.centerRight,
                              child: Text(silsilaText(silsilaText('لا توجد أصناف منشورة تحت هذه الفئة بعد.')), style: TextStyle(color: Colors.black54, fontSize: 12)),
                            )
: _catalogSubcategoryTree(category, productsInCategory),
                    ),
                ],
              ),
            );
          }),
          ] else ...[
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: categoryBrowseNames.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: enlargeCategoryImages ? 2.0 : 2.5,
              ),
              itemBuilder: (context, index) {
                final category = categoryBrowseNames.elementAt(index);
                final productsInCategory = visible.where((p) => p.category == category).toList();
                return Card(
                  margin: EdgeInsets.zero,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() {
                      selectedEntity = 'فئات';
                      selectedCategory = category;
                      browseSubcategory = category;
                    }),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(category, maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                                const SizedBox(height: 3),
                                Text('${productsInCategory.length} صنف',
                                  style: const TextStyle(fontSize: 10, color: Colors.black54)),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          _categoryArtwork(category, size: enlargeCategoryImages ? 63 : 42),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ],

        ] else if (selectedEntity == 'موردين') ...[
          _sectionTitle(
            'الموردون',
            database == null
                ? suppliers.where((name) => search.isEmpty || name.toLowerCase().contains(search.toLowerCase())).length
                : liveSuppliers.where((supplier) {
                    final name = (supplier['full_name'] ?? '').toString().toLowerCase();
                    return search.isEmpty || name.contains(search.toLowerCase());
                  }).length,
          ),
          if (database == null)
            Padding(
              padding: EdgeInsets.only(top: 4, bottom: 8),
              child: Text(silsilaText(silsilaText('وضع عرض تجريبي: الأسماء التالية أمثلة للواجهة وليست حسابات موردين مسجلة.')),
                style: TextStyle(color: Colors.black54, fontSize: 12),
              ),
            ),
          if (loadingLiveSuppliers)
            const LinearProgressIndicator(minHeight: 2),
          const SizedBox(height: 6),
          if (liveSuppliers.isNotEmpty)
            ...(liveSuppliers.where((supplier) {
              final name = (supplier['full_name'] ?? '').toString().toLowerCase();
              final classification = (supplier['supplier_type'] ??
                  supplier['classification_name'] ?? supplier['classification'] ?? '').toString();
              final classificationMatch = browseSubcategory == 'الكل' ||
                  classification == browseSubcategory;
              final targetMatch = adSupplierTargetId == null ||
                  (supplier['id'] ?? '').toString() == adSupplierTargetId;
              return classificationMatch && targetMatch &&
                  (search.isEmpty || name.contains(search.toLowerCase()));
            }).toList()
              ..sort((a, b) => (a['full_name'] ?? '').toString().toLowerCase()
                  .compareTo((b['full_name'] ?? '').toString().toLowerCase())))
                .map(supplierDirectoryTile)
          else if (database == null)
            ...(suppliers.where((name) =>
                search.isEmpty || name.toLowerCase().contains(search.toLowerCase())).toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())))
                .map(supplierTile)
          else if (!loadingLiveSuppliers)
            Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text(silsilaText(silsilaText('لا توجد حسابات موردين معتمدة منشورة حاليًا.')),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
        ] else if (selectedEntity == 'عملاء') ...[
          _sectionTitle('العملاء', liveCustomers.where((customer) {
            final name = (customer['full_name'] ?? '').toString().toLowerCase();
            final type = (customer['customer_type'] ?? '').toString();
            return (browseSubcategory == 'الكل' || type == browseSubcategory) &&
                (search.isEmpty || name.contains(search.toLowerCase()));
          }).length),
          if (loadingLiveCustomers) const LinearProgressIndicator(minHeight: 2),
          const SizedBox(height: 6),
          ...liveCustomers.where((customer) {
            final name = (customer['full_name'] ?? '').toString().toLowerCase();
            final type = (customer['customer_type'] ?? '').toString();
            return (browseSubcategory == 'الكل' || type == browseSubcategory) &&
                (search.isEmpty || name.contains(search.toLowerCase()));
          }).map((customer) {
            final location = [customer['governorate'], customer['district']]
                .where((v) => v != null && v.toString().trim().isNotEmpty).join(' • ');
            return Card(color: Colors.white, child: ListTile(
              leading: const CircleAvatar(backgroundColor: Color(0xFFEFE6F8), child: Icon(Icons.person_outline, color: purple)),
              title: Text((customer['full_name'] ?? 'عميل سلسلة').toString()),
              subtitle: Text([customer['customer_type'], location].where((v) => v != null && v.toString().trim().isNotEmpty).join(' • ')),
            ));
          }),
          if (!loadingLiveCustomers && liveCustomers.isEmpty)
            Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(silsilaText('لا توجد حسابات عملاء معتمدة منشورة حاليًا.')))),
        ] else ...[
          _sectionTitle('شركات الشحن', liveShippingCompanies.where((company) {
            final name = (company['name'] ?? '').toString().toLowerCase();
            final type = (company['category'] ?? company['classification'] ?? '').toString();
            return (browseSubcategory == 'الكل' || type == browseSubcategory) &&
                (search.isEmpty || name.contains(search.toLowerCase()));
          }).length),
          if (loadingLiveShippingCompanies) const LinearProgressIndicator(minHeight: 2),
          const SizedBox(height: 6),
          ...liveShippingCompanies.where((company) {
            final name = (company['name'] ?? '').toString().toLowerCase();
            final type = (company['category'] ?? company['classification'] ?? '').toString();
            return (browseSubcategory == 'الكل' || type == browseSubcategory) &&
                (search.isEmpty || name.contains(search.toLowerCase()));
          }).map((company) => Card(color: Colors.white, child: ListTile(
            leading: const CircleAvatar(backgroundColor: Color(0xFFEFE6F8), child: Icon(Icons.local_shipping_outlined, color: purple)),
            title: Text((company['name'] ?? 'شركة شحن').toString()),
            subtitle: Text((company['category'] ?? company['classification'] ?? 'شركة شحن معتمدة على سلسلة').toString()),
          ))),
          if (!loadingLiveShippingCompanies && liveShippingCompanies.isEmpty)
            Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(silsilaText('لا توجد شركات شحن نشطة مسجلة حاليًا.')))),
        ],
      ],
    );
  }

  Widget _viewModeButton({
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? purple : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: selected ? Colors.white : purple),
            const SizedBox(width: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: selected ? Colors.white : purple,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title, int count) => Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
          if (count > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: orange.withValues(alpha: .18),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text('$count', style: const TextStyle(color: purple, fontSize: 11)),
            ),
        ],
      );

  final Set<String> _productImageRequests = <String>{};

  Future<void> _loadProductImagesForProducts(List<Product> productsToShow) async {
    final pending = productsToShow.where((product) {
      final id = product.id?.trim() ?? '';
      return id.isNotEmpty &&
          product.imageBytes == null &&
          !_productImageRequests.contains(id);
    }).toList(growable: false);
    if (pending.isEmpty) return;

    final ids = pending.map((product) => product.id!).toList(growable: false);
    _productImageRequests.addAll(ids);
    try {
      final imageRows = await productService.getProductImageRowsByIds(ids);
      if (!mounted || imageRows.isEmpty) return;
      setState(() {
        liveProducts = liveProducts.map((product) {
          final raw = imageRows[product.id];
          if (raw == null || product.imageBytes != null) return product;
          final bytes = _decodeDatabaseBytea(raw);
          return bytes == null ? product : product.copyWith(imageBytes: bytes);
        }).toList(growable: false);
      });
    } catch (_) {
      // Product text, pricing, and ordering remain usable without images.
    } finally {
      _productImageRequests.removeAll(ids);
    }
  }

  Widget _catalogSubcategoryTree(String category, List<Product> items) {
    final subcategories = <String, List<Product>>{};
    for (final product in items) {
      final name = (product.subcategory ?? '').trim().isEmpty
          ? 'أصناف عامة'
          : product.subcategory!.trim();
      subcategories.putIfAbsent(name, () => <Product>[]).add(product);
    }

    return Column(
      children: subcategories.entries.map((subcategoryEntry) {
        final subcategory = subcategoryEntry.key;
        final subKey = '$category::$subcategory';
        final subExpanded = expandedCatalogSubcategories.contains(subKey);
        final brands = <String, List<Product>>{};
        for (final product in subcategoryEntry.value) {
          final brand = (product.brand ?? '').trim().isEmpty
              ? 'بدون ماركة'
              : product.brand!.trim();
          brands.putIfAbsent(brand, () => <Product>[]).add(product);
        }

        return Container(
          margin: const EdgeInsets.only(bottom: 6),
          decoration: BoxDecoration(
            color: canvas,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: purple.withValues(alpha: .10)),
          ),
          child: Column(
            children: [
              ListTile(
                dense: true,
                leading: const Icon(Icons.account_tree_outlined, color: purple, size: 19),
                title: Text(subcategory, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                subtitle: Text('فئة فرعية • ${subcategoryEntry.value.length} صنف'),
                trailing: Icon(subExpanded ? Icons.expand_less : Icons.expand_more, color: purple),
                onTap: () => setState(() {
                  if (subExpanded) {
                    expandedCatalogSubcategories.remove(subKey);
                  } else {
                    expandedCatalogSubcategories.add(subKey);
                  }
                }),
              ),
              if (subExpanded)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 10, end: 10, bottom: 8),
                  child: Column(
                    children: brands.entries.map((brandEntry) {
                      final brandKey = '$subKey::${brandEntry.key}';
                      final brandExpanded = expandedCatalogBrands.contains(brandKey);
                      return Column(
                        children: [
                          ListTile(
                            dense: true,
                            visualDensity: VisualDensity.compact,
                            leading: const Icon(Icons.sell_outlined, color: orange, size: 18),
                            title: Text(brandEntry.key, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                            subtitle: Text('${brandEntry.value.length} صنف'),
                            trailing: Icon(brandExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down, color: orange, size: 19),
                            onTap: () {
                              setState(() {
                                if (brandExpanded) {
                                  expandedCatalogBrands.remove(brandKey);
                                } else {
                                  expandedCatalogBrands.add(brandKey);
                                }
                              });
                              if (!brandExpanded) {
                                _loadProductImagesForProducts(brandEntry.value);
                              }
                            },
                          ),
                          if (brandExpanded)
                            ...brandEntry.value.map(_catalogListProduct),
                        ],
                      );
                    }).toList(),
                  ),
                ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _catalogListProduct(Product product) {
    final key = product.cartKey;
    final quantity = cart[key] ?? 0;
    final favoriteKey = product.id == null ? product.name : 'product:${product.id}';
    final favorite = favorites.contains(favoriteKey);
    return Card(
      margin: const EdgeInsets.only(bottom: 7),
      child: Padding(
        padding: const EdgeInsets.all(9),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(product.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 3),
                  if (product.brand != null)
                    Text('الماركة: ${product.brand}', style: const TextStyle(fontSize: 11, color: Colors.black54)),
                  Text(
                    '${product.unit}${product.packageCount > 1 ? ' • ${product.packageCount} ${product.smallUnit ?? 'كبري'}' : ''}',
                    style: const TextStyle(fontSize: 11, color: Colors.black54),
                  ),
                  Row(children: [
                    if (product.offerPrice != null && product.offerPrice! < product.price) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(color: orange, borderRadius: BorderRadius.circular(5)),
                        child: Text(silsilaText(silsilaText('عرض')), style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                      ),
                      const SizedBox(width: 5),
                      Text('${product.price.toStringAsFixed(2)} ج.م', style: const TextStyle(fontSize: 11, color: Colors.black54, decoration: TextDecoration.lineThrough)),
                      const SizedBox(width: 5),
                      Text('${product.offerPrice!.toStringAsFixed(2)} ج.م', style: const TextStyle(fontSize: 12, color: orange, fontWeight: FontWeight.bold)),
                    ] else
                      Text('${product.price.toStringAsFixed(2)} ج.م', style: const TextStyle(fontSize: 12, color: Colors.black87, fontWeight: FontWeight.w600)),
                  ]),
                  const SizedBox(height: 5),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _quantityControl(Icons.remove, () {
                        if (quantity <= 1) {
                          setState(() { cart.remove(key); cartProducts.remove(key); });
                        } else {
                          setState(() => cart[key] = quantity - 1);
                        }
                      }),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text('$quantity', style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      _quantityControl(Icons.add, () {
                        if (quantity == 0) {
                          addToCart(product);
                        } else if (quantity < CartService.maxQuantityPerProduct) {
                          setState(() => cart[key] = quantity + 1);
                        }
                      }),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'إضافة للسلة',
                        onPressed: () => addToCart(product),
                        icon: const Icon(Icons.add_shopping_cart, color: orange, size: 21),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'المفضلة',
                        onPressed: () => toggleProductFavorite(product),
                        icon: Icon(favorite ? Icons.favorite : Icons.favorite_border,
                          color: favorite ? pink : purple, size: 19),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (showProductImages)
              Container(
                width: 64,
                height: 64,
                margin: const EdgeInsetsDirectional.only(start: 9),
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: orange.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: product.imageBytes != null
                    ? Image.memory(product.imageBytes!, fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => Icon(product.icon, size: 31, color: purple))
                    : Icon(product.icon, size: 31, color: purple),
              ),
          ],
        ),
      ),
    );
  }

  Widget _quantityControl(IconData icon, VoidCallback onPressed) => InkWell(
    onTap: onPressed,
    borderRadius: BorderRadius.circular(7),
    child: Container(
      width: 25,
      height: 25,
      decoration: BoxDecoration(
        border: Border.all(color: purple.withValues(alpha: .25)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Icon(icon, size: 16, color: purple),
    ),
  );

  Widget favoritesPage() => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _sectionTitle('المفضلة', favorites.length),
          const SizedBox(height: 10),
          if (favorites.isEmpty)
            Padding(
              padding: EdgeInsets.all(35),
              child: Column(
                children: [
                  Icon(Icons.favorite_border, color: purple, size: 54),
                  SizedBox(height: 10),
                  Text(silsilaText(silsilaText('لم تضف منتجات أو موردين إلى المفضلة بعد.'))),
                ],
              ),
            ),
          ...favorites.map((key) => ListTile(
                leading: Icon(
                  key.startsWith('supplier:') ? Icons.storefront : Icons.favorite,
                  color: pink,
                ),
                title: Text(favoriteLabel(key)),
                subtitle: Text(key.startsWith('supplier:') ? 'مورد محفوظ' : 'صنف محفوظ'),
              )),
        ],
      );

  Widget productCard(Product product) {
    final favoriteKey = product.id == null ? product.name : 'product:${product.id}';
    final favorite = favorites.contains(favoriteKey);
    return Card(
      clipBehavior: Clip.antiAlias,
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Container(
              color: purple.withValues(alpha: .07),
              child: Stack(
                children: [
                  Center(
                    child: Icon(product.icon, size: 62, color: purple),
                  ),
                  Positioned(
                    left: 2,
                    top: 2,
                    child: IconButton(
                      onPressed: () => toggleProductFavorite(product),
                      icon: Icon(
                        favorite ? Icons.favorite : Icons.favorite_border,
                        color: favorite ? pink : purple,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              product.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              '${product.price.toStringAsFixed(0)} ج.م / ${product.unit}',
              style: const TextStyle(
                color: purple,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(6),
            child: FilledButton(
              onPressed: () => addToCart(product),
              child: Text(silsilaText(silsilaText('أضف للسلة'))),
            ),
          ),
        ],
      ),
    );
  }

  Widget supplierDirectoryTile(Map<String, dynamic> supplier) {
    final id = (supplier['id'] ?? '').toString();
    final name = (supplier['full_name'] ?? 'مورد سلسلة').toString();
    final location = [
      supplier['governorate'],
      supplier['district'],
    ].where((value) => value != null && value.toString().trim().isNotEmpty)
      .join(' • ');
    final favoriteKey = 'supplier:$id';
    final favorite = favorites.contains(favoriteKey);
    return Card(
      color: Colors.white,
      child: ListTile(
        leading: const CircleAvatar(
          backgroundColor: Color(0xFFEFE6F8),
          child: Icon(Icons.store, color: purple),
        ),
        title: Text(name),
        subtitle: Text(location.isEmpty ? 'مورد معتمد على سلسلة' : location),
        trailing: IconButton(
          icon: Icon(favorite ? Icons.favorite : Icons.favorite_border,
            color: favorite ? pink : purple),
          onPressed: () => toggleSupplierFavorite(id),
        ),
        onTap: () => openPage(
          name,
          SupplierDetailScreen(
            supplierId: id,
            fallbackName: name,
            onAddToCart: addToCart,
          ),
        ),
      ),
    );
  }

  Widget supplierTile(String name) {
    final favorite = favorites.contains(name);
    return Card(
      color: Colors.white,
      child: ListTile(
        leading: const CircleAvatar(
          backgroundColor: Color(0xFFEFE6F8),
          child: Icon(Icons.store, color: purple),
        ),
        title: Text(name),
        subtitle: Text(silsilaText(silsilaText('مورد تجريبي • تاجر جملة'))),
        trailing: IconButton(
          icon: Icon(
            favorite ? Icons.favorite : Icons.favorite_border,
            color: favorite ? pink : purple,
          ),
          onPressed: () => setState(() {
            favorite ? favorites.remove(name) : favorites.add(name);
          }),
        ),
        onTap: () => openPage(
          name,
          SimpleListPage(
            title: name,
            details:
                'بيانات المورد والأسعار والحد الأدنى للطلب تُستكمل عند تفعيل حساب المورد.',
            icon: Icons.store,
          ),
        ),
      ),
    );
  }

  Widget _marketActionButton({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onPressed,
  }) => SizedBox(
    height: 42,
    child: FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      ),
      onPressed: onPressed,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 17),
          const SizedBox(width: 4),
          Text(label, maxLines: 1, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
        ]),
      ),
    ),
  );

  Widget marketPage() => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(silsilaText(silsilaText('سوق التجار')), style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold, color: purple)),
          const SizedBox(height: 8),
          Text(silsilaText(silsilaText('طلبات شراء وعروض بيع بين التجار.'))),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: _marketActionButton(
              label: 'عايز أشتري',
              icon: Icons.shopping_basket_outlined,
              color: purple,
              onPressed: () => openMarketPost('buy'),
            )),
            const SizedBox(width: 6),
            Expanded(child: _marketActionButton(
              label: 'عايز أبيع',
              icon: Icons.sell_outlined,
              color: orange,
              onPressed: () => openMarketPost('sell'),
            )),
            const SizedBox(width: 6),
            Expanded(child: _marketActionButton(
              label: 'عايز أنقل',
              icon: Icons.local_shipping_outlined,
              color: const Color(0xFFFF27C3),
              onPressed: () => openMarketPost('transfer'),
            )),
          ]),
          const SizedBox(height: 12),
          OutlinedButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MyMarketPostsScreen())), icon: const Icon(Icons.manage_history), label: const Text('إدارة طلباتي وسجل السوق')),
          const SizedBox(height: 8),
          MarketPostsSection(key: marketPostsKey),
        ],
      );

  Future<void> openMarketPost(String type) async {
    final published = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => Directionality(
          textDirection: SilsilaLanguage.isEnglish ? TextDirection.ltr : TextDirection.rtl,
          child: Scaffold(
            appBar: AppBar(title: Text(type == 'buy' ? 'عايز أشتري' : 'عايز أبيع')),
            body: MarketPostScreen(initialType: type, availableProducts: allProducts),
          ),
        ),
      ),
    );
    if (published == true) await marketPostsKey.currentState?.refresh();
  }

  Widget cartPage() {
    final entries = cart.entries.toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(silsilaText(silsilaText('سلة المشتريات')),
          style: TextStyle(
            fontSize: 23,
            fontWeight: FontWeight.bold,
            color: purple,
          ),
        ),
        const SizedBox(height: 12),
        if (entries.isEmpty)
          Padding(
            padding: EdgeInsets.all(40),
            child: Column(
              children: [
                Icon(Icons.shopping_cart_outlined, size: 65),
                SizedBox(height: 12),
                Text(silsilaText(silsilaText('السلة فارغة'))),
              ],
            ),
          ),
        ...entries.map((entry) {
          final product = productForCartKey(entry.key) ?? Product(entry.key, '', 0, 'وحدة', Icons.shopping_basket);
          return Card(
            color: Colors.white,
            child: ListTile(
              leading: Icon(product.icon, color: purple),
              title: Text(product.name),
              subtitle: Text(
                '${product.price.toStringAsFixed(0)} ج.م × ${entry.value}',
              ),
              trailing: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  IconButton(
                    onPressed: () => setState(() {
                      if (entry.value <= product.minQuantity) {
                        cart.remove(entry.key);
                      } else {
                        cart[entry.key] = entry.value - 1;
                      }
                    }),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text('${entry.value}'),
                  IconButton(
                    onPressed: entry.value >= CartService.maxQuantityPerProduct
                        ? null
                        : () => setState(
                              () => cart[entry.key] = entry.value + 1,
                            ),
                    tooltip: 'زيادة الكمية',
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
            ),
          );
        }),
        if (entries.isNotEmpty) ...[
          Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(silsilaText(silsilaText('الإجمالي التقديري')),
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        '${total.toStringAsFixed(2)} ج.م',
                        style: const TextStyle(
                          color: purple,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    allProducts.any((p) => p.id != null) ? 'الإجمالي تقديري وقد يتغير عند تأكيد الطلب من قاعدة البيانات.' : 'الأسعار المعروضة أمثلة توضيحية وليست أسعار مورد مؤكدة.',
                    style: TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => openPage(
                        'إتمام الطلب',
                        CheckoutScreen(
                          total: total,
                          itemCount: cart.values.fold<int>(0, (a, b) => a + b),
                          items: entries.map((entry) => <String, dynamic>{
                            'product': productForCartKey(entry.key) ?? Product(entry.key, '', 0, 'وحدة', Icons.shopping_basket),
                            'quantity': entry.value,
                          }).toList(),
                          onSuccess: () { if (mounted) setState(() { cart.clear(); cartProducts.clear(); }); },
                        ),
                      ),
                      child: Text(silsilaText(silsilaText('متابعة إتمام الطلب'))),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget morePage() => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: purple,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 28,
                  backgroundColor: Colors.white,
                  child: Icon(Icons.person, color: purple, size: 34),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.testAccountName ?? accountName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'النشاط: $activity',
                        style: const TextStyle(color: Colors.white70),
                      ),
                      Text(silsilaText(silsilaText('بنربط السوق ببعضه')),
                        style: TextStyle(color: Colors.white70),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          menuItem(
            Icons.person_outline,
            'تسجيل الدخول',
            () => openPage('تسجيل الدخول', const LoginScreen()),
          ),
          menuItem(
            Icons.person_add_alt_1,
            'تسجيل نشاط جديد',
            () => openPage('تسجيل نشاط جديد', const RegisterScreen()),
          ),
          menuItem(
            Icons.forum_outlined,
            'رسائل القصص',
            () => openPage('رسائل القصص', const StoryRepliesScreen()),
          ),
          menuItem(
            Icons.receipt_long,
            'سجل طلباتي',
            () => openPage('سجل طلباتي', const MyOrdersScreen()),
          ),
          menuItem(
            Icons.support_agent,
            'الدعم والشكاوى',
            () => openPage('الدعم والشكاوى', const SupportScreen()),
          ),
          menuItem(
            Icons.local_shipping_outlined,
            'الشحن والتوصيل',
            () => openPage('الشحن والتوصيل', const DeliveryScreen()),
          ),
          menuItem(
            Icons.account_balance_wallet_outlined,
            'رصيدي ونقاطي',
            () => openPage('رصيدي ونقاطي', const WalletOverviewScreen()),
          ),
          menuItem(
            Icons.stars_outlined,
            'نقاط الولاء وأهدافي',
            () => openPage('نقاط الولاء وأهدافي', const LoyaltyOverviewScreen()),
          ),
          menuItem(
            Icons.settings_outlined,
            'إعدادات الحساب',
            () => openPage('إعدادات الحساب', const ProfileEditorScreen()),
          ),
          menuItem(
            Icons.location_on_outlined,
            'عناويني المحفوظة',
            () => openPage('عناويني المحفوظة', const AddressBookScreen()),
          ),
          if (isApprovedSupplier)
            menuItem(
              Icons.inventory_2_outlined,
              'إدارة منتجاتي',
              () => openPage('إدارة منتجاتي', const SupplierProductsScreen()),
            ),
          if (isAdmin)
            menuItem(
              Icons.admin_panel_settings_outlined,
              'مراجعة الحسابات الجديدة',
              () => openPage('مراجعة الحسابات', const AdminApprovalsScreen()),
            ),
          if (isAdmin)
            menuItem(
              Icons.account_balance_wallet,
              'مراجعة طلبات شحن المحافظ',
              () => openPage('مراجعة شحن المحافظ', const AdminTopUpReviewScreen()),
            ),
          if (isAdmin)
            menuItem(
              Icons.local_shipping,
              'إدارة شركات الشحن',
              () => openPage('إدارة شركات الشحن', const AdminShippingCompaniesScreen()),
            ),
          if (isAdmin)
            menuItem(
              Icons.support_agent,
              'إدارة تذاكر الدعم',
              () => openPage('إدارة تذاكر الدعم', const AdminSupportTicketsScreen()),
            ),
          if (isAdmin)
            menuItem(
              Icons.category_outlined,
              'إدارة أقسام المنتجات',
              () => openPage('إدارة الأقسام', const AdminCategoriesScreen()),
            ),
          menuItem(
            Icons.logout_rounded,
            'تسجيل الخروج',
            logout,
          ),
        ],
      );

  Future<void> logout() async {
    try {
      await database?.auth.signOut();
    } catch (_) {
      // العودة إلى شاشة البداية حتى لو تعذر الاتصال بالخدمة.
    }
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: SilsilaLanguage.isEnglish ? TextDirection.ltr : TextDirection.rtl,
          child: WelcomeScreen(),
        ),
      ),
      (route) => false,
    );
  }

  Widget menuItem(IconData icon, String title, VoidCallback onTap) {
    return Card(
      color: Colors.white,
      child: ListTile(
        leading: Icon(icon, color: purple),
        title: Text(title),
        trailing: const Icon(Icons.chevron_left),
        onTap: onTap,
      ),
    );
  }
}

class SupplierDetailScreen extends StatefulWidget {
  const SupplierDetailScreen({
    super.key,
    required this.supplierId,
    required this.fallbackName,
    required this.onAddToCart,
  });
  final String supplierId;
  final String fallbackName;
  final ValueChanged<Product> onAddToCart;

  @override
  State<SupplierDetailScreen> createState() => _SupplierDetailScreenState();
}

class _SupplierDetailScreenState extends State<SupplierDetailScreen> {
  final supplierService = SupplierService();
  final productService = SupplierProductService();
  final reviewService = ReviewService();
  Map<String, dynamic>? ratingSummary;
  List<Map<String, dynamic>> reviews = [];
  Map<String, dynamic>? supplier;
  Map<String, dynamic>? details;
  List<Map<String, dynamic>> products = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    loadSupplier();
  }

  Future<void> loadSupplier() async {
    try {
      final profile = await supplierService.getSupplierById(widget.supplierId);
      final supplierDetails = await supplierService.getSupplierDetails(widget.supplierId);
      final supplierProducts = await productService.getSupplierProducts(widget.supplierId);
      Map<String, dynamic>? loadedRating;
      List<Map<String, dynamic>> loadedReviews = [];
      try {
        loadedRating = await reviewService.getSupplierRating(widget.supplierId);
        loadedReviews = await reviewService.getSupplierReviews(widget.supplierId, limit: 20);
      } catch (_) {
        // Supplier and catalog remain visible if reviews are not configured yet.
      }
      if (!mounted) return;
      setState(() {
        supplier = profile;
        details = supplierDetails;
        products = supplierProducts;
        ratingSummary = loadedRating;
        reviews = loadedReviews;
        error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => error = 'تعذر تحميل بيانات المورد ومنتجاته.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Product toProduct(Map<String, dynamic> row) {
    final rawId = row['id'];
    final id = rawId?.toString().trim();
    final rawPrice = row['price'];
    final price = rawPrice is num ? rawPrice.toDouble() : double.tryParse(rawPrice?.toString() ?? '') ?? 0;
    final rawMinimum = row['min_quantity'] ?? row['minimum_quantity'];
    final minimum = rawMinimum is num ? rawMinimum.toInt() : int.tryParse(rawMinimum?.toString() ?? '') ?? 1;
    final category = (row['category'] ?? '').toString();
    return Product(
      (row['name'] ?? '').toString(),
      category,
      price,
      (row['unit'] ?? 'كبري').toString(),
      Icons.shopping_basket,
      id: (id == null || id.isEmpty) ? null : id,
      supplierId: row['supplier_id']?.toString(),
      minQuantity: minimum < 1 ? 1 : minimum,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator(color: purple));
    final name = (supplier?['full_name'] ?? widget.fallbackName).toString();
    final rating = ratingSummary?['average'] ?? details?['rating'];
    final reviewCount = ratingSummary?['count'] ?? 0;
    final minimumInvoice = details?['minimum_invoice'];
    return RefreshIndicator(
      onRefresh: loadSupplier,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.store, size: 52, color: purple),
                const SizedBox(height: 8),
                Text(name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                Text('نوع المورد: ${details?['supplier_type'] ?? supplier?['supplier_type'] ?? 'غير محدد'}'),
                Text('النشاط: ${details?['activity_type'] ?? supplier?['activity_type'] ?? 'غير محدد'}'),
                if ((supplier?['governorate'] ?? '').toString().isNotEmpty)
                  Text('المحافظة: ${supplier?['governorate']}'),
                if (details?['description'] != null && details!['description'].toString().trim().isNotEmpty)
                  Padding(padding: const EdgeInsets.only(top: 8), child: Text(details!['description'].toString())),
                if (minimumInvoice != null) Text('الحد الأدنى للفاتورة: $minimumInvoice ج.م'),
                if (details?['minimum_items'] != null) Text('الحد الأدنى للأصناف: ${details?['minimum_items']}'),
                if (rating is num) Text('التقييم: ${rating.toStringAsFixed(1)} / 5 • ${reviewCount} تقييم'),
                Text(details?['accepts_negotiation'] == true ? 'الأسعار قابلة للتفاوض' : 'راجع سياسة الأسعار مع المورد'),
                if (details?['is_verified'] == true)
                  Padding(padding: EdgeInsets.only(top: 8), child: Chip(label: Text(silsilaText(silsilaText('مورد موثّق'))))),
              ]),
            ),
          ),
          if (error != null) Padding(padding: const EdgeInsets.all(12), child: Text(error!)),
          const SizedBox(height: 8),
          Text(silsilaText(silsilaText('منتجات المورد')), style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: purple)),
          if (products.isEmpty && error == null)
            Padding(padding: EdgeInsets.all(20), child: Text(silsilaText(silsilaText('لا توجد منتجات منشورة حاليًا.')), textAlign: TextAlign.center)),
          ...products.map((row) {
            final product = toProduct(row);
            return Card(
              color: Colors.white,
              child: ListTile(
                leading: const Icon(Icons.inventory_2_outlined, color: purple),
                title: Text(product.name),
                subtitle: Text('${product.price.toStringAsFixed(2)} ج.م / ${product.unit} • الحد الأدنى ${product.minQuantity}'),
                trailing: IconButton(
                  tooltip: 'إضافة للسلة',
                  icon: const Icon(Icons.add_shopping_cart, color: orange),
                  onPressed: product.id == null ? null : () => widget.onAddToCart(product),
                ),
              ),
            );
          }),
          const SizedBox(height: 20),
          Text(silsilaText(silsilaText('آراء العملاء')), style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: purple)),
          if (reviews.isEmpty)
            Padding(padding: EdgeInsets.all(16), child: Text(silsilaText(silsilaText('لا توجد تقييمات منشورة لهذا المورد بعد.')))),
          ...reviews.map((review) => Card(
            child: ListTile(
              leading: const Icon(Icons.star, color: orange),
              title: Text('${review['rating'] ?? 0} / 5'),
              subtitle: Text((review['comment'] ?? 'بدون تعليق').toString()),
            ),
          )),
        ],
      ),
    );
  }
}

class SupplierProductsScreen extends StatefulWidget {
  const SupplierProductsScreen({super.key});

  @override
  State<SupplierProductsScreen> createState() => _SupplierProductsScreenState();
}

class _SupplierProductsScreenState extends State<SupplierProductsScreen> {
  final ImagePicker _productPicker = ImagePicker();
  XFile? selectedProductImage;
  final service = SupplierProductService();
  List<Map<String, dynamic>> products = [];
  bool loading = true;
  String? error;
  final busyIds = <String>{};

  @override
  void initState() {
    super.initState();
    loadProducts();
  }

  Future<void> loadProducts() async {
    try {
      final userId = database?.auth.currentUser?.id;
      if (userId == null) throw StateError('يجب تسجيل الدخول أولًا.');
      final rows = await service.getSupplierProducts(userId, activeOnly: false);
      if (!mounted) return;
      setState(() { products = rows; error = null; });
    } catch (_) {
      if (!mounted) return;
      setState(() { error = 'تعذر تحميل منتجاتك. تأكد من اعتماد حساب المورد وتطبيق ترحيلات Supabase.'; });
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> addProduct() async {
    final name = TextEditingController();
    final category = TextEditingController(text: 'زيوت');
    final price = TextEditingController();
    final unit = TextEditingController(text: 'كرتونة');
    final minimum = TextEditingController(text: '1');
    final stock = TextEditingController(text: '0');
    final subcategory = TextEditingController();
    final brand = TextEditingController();
    final packageCount = TextEditingController(text: '1');
    final smallUnit = TextEditingController(text: 'علبة');
    final offerPrice = TextEditingController();
    selectedProductImage = null;
    bool trackStock = false;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(silsilaText(silsilaText('إضافة منتج جديد'))),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم المنتج')),
              TextField(controller: category, decoration: const InputDecoration(labelText: 'الفئة الرئيسية')),
              TextField(controller: subcategory, decoration: const InputDecoration(labelText: 'الفئة الفرعية')),
              TextField(controller: brand, decoration: const InputDecoration(labelText: 'الماركة / البراند')),
              TextField(controller: price, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'سعر الجملة')),
              TextField(controller: unit, decoration: const InputDecoration(labelText: 'وحدة البيع الكبرى (مثال: كرتونة)')),
              TextField(controller: packageCount, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'عدد العبوات داخل الوحدة الكبرى')),
              TextField(controller: smallUnit, decoration: const InputDecoration(labelText: 'وحدة البيع الصغرى (مثال: علبة)')),
              TextField(controller: offerPrice, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'سعر العرض (اختياري)')),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      final file = await _productPicker.pickImage(source: ImageSource.gallery, imageQuality: 88, maxWidth: 1600);
                      if (file != null) setDialogState(() => selectedProductImage = file);
                    },
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(silsilaText(silsilaText('اختيار صورة'))),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final file = await _productPicker.pickImage(source: ImageSource.camera, imageQuality: 88, maxWidth: 1600);
                      if (file != null) setDialogState(() => selectedProductImage = file);
                    },
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: Text(silsilaText(silsilaText('الكاميرا'))),
                  ),
                ],
              ),
              if (selectedProductImage != null)
                Text('الصورة المختارة: ${selectedProductImage!.name}', maxLines: 1, overflow: TextOverflow.ellipsis),
              TextField(controller: minimum, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'الحد الأدنى للكمية')),
              TextField(controller: stock, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'الكمية المتاحة')),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: trackStock,
                title: Text(silsilaText(silsilaText('تتبع المخزون ومنع البيع بعد النفاد'))),
                onChanged: (value) => setDialogState(() => trackStock = value ?? false),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(silsilaText(silsilaText('إلغاء')))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(silsilaText(silsilaText('حفظ المنتج')))),
          ],
        ),
      ),
    );
    if (accepted == true) {
      try {
        final parsedPrice = num.tryParse(price.text.trim());
        final parsedMinimum = num.tryParse(minimum.text.trim());
        final parsedStock = num.tryParse(stock.text.trim()) ?? 0;
        final parsedPackageCount = int.tryParse(packageCount.text.trim()) ?? 1;
        final parsedOfferPrice = offerPrice.text.trim().isEmpty ? null : num.tryParse(offerPrice.text.trim());
        if (parsedPrice == null || parsedMinimum == null ||
            (offerPrice.text.trim().isNotEmpty && parsedOfferPrice == null)) {
          throw ArgumentError('أدخل سعرًا وحدًا أدنى صحيحين.');
        }
        final pickedImage = selectedProductImage;
        final imageBytes = pickedImage == null ? null : await pickedImage.readAsBytes();
        if (imageBytes != null && imageBytes.length > 5 * 1024 * 1024) {
          throw ArgumentError('حجم صورة المنتج يجب ألا يتجاوز 5 ميجابايت.');
        }
        final extension = pickedImage?.name.contains('.') == true
            ? pickedImage!.name.split('.').last.toLowerCase()
            : '';
        final imageMimeType = switch (extension) {
          'png' => 'image/png',
          'webp' => 'image/webp',
          'jpg' || 'jpeg' => 'image/jpeg',
          _ => imageBytes == null ? null : '',
        };
        if (imageBytes != null && (imageMimeType == null || imageMimeType.isEmpty)) {
          throw ArgumentError('صيغة الصورة غير مدعومة. استخدم JPG أو PNG أو WEBP.');
        }
        await service.createProduct(
          name: name.text,
          category: category.text,
          price: parsedPrice,
          unit: unit.text,
          minQuantity: parsedMinimum,
          stockQuantity: parsedStock,
          trackInventory: trackStock,
          subcategory: subcategory.text,
          brand: brand.text,
          packageCount: parsedPackageCount,
          smallUnit: smallUnit.text,
          imageData: imageBytes,
          imageMimeType: imageMimeType,
          offerPrice: parsedOfferPrice,
        );
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم نشر المنتج.')))));
        await loadProducts();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إضافة المنتج: $e')));
      }
    }
    name.dispose();
    category.dispose();
    price.dispose();
    unit.dispose();
    minimum.dispose();
    stock.dispose();
    subcategory.dispose();
    brand.dispose();
    packageCount.dispose();
    smallUnit.dispose();
    offerPrice.dispose();
  }

  Future<void> deactivateProduct(Map<String, dynamic> product) async {
    final rawId = product['id'];
    final id = rawId?.toString().trim();
    if (id == null || busyIds.contains(id)) return;
    setState(() => busyIds.add(id));
    try {
      await service.deactivateProduct(id);
      await loadProducts();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إيقاف المنتج: $e')));
    } finally {
      if (mounted) setState(() => busyIds.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator(color: purple));
    return RefreshIndicator(
      onRefresh: loadProducts,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(children: [
            Expanded(child: Text(silsilaText(silsilaText('منتجاتي')), style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: purple))),
            FilledButton.icon(onPressed: addProduct, icon: const Icon(Icons.add), label: Text(silsilaText(silsilaText('إضافة')))),
          ]),
          if (error != null) Padding(padding: const EdgeInsets.all(12), child: Text(error!)),
          if (products.isEmpty && error == null) Padding(padding: EdgeInsets.all(24), child: Text(silsilaText(silsilaText('لم تنشر منتجات بعد.')), textAlign: TextAlign.center)),
          ...products.map((product) {
            final rawId = product['id'];
            final id = rawId?.toString().trim();
            final active = product['is_active'] == true || product['is_available'] == true;
            final productImageBytes = _decodeDatabaseBytea(product['image_data']);
            return Card(
              color: Colors.white,
              child: ListTile(
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 54,
                    height: 54,
                    child: productImageBytes == null
                        ? const ColoredBox(
                            color: Color(0xFFF5EFFB),
                            child: Icon(Icons.inventory_2_outlined, color: purple),
                          )
                        : Image.memory(
                            productImageBytes,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined, color: purple),
                          ),
                  ),
                ),
                title: Text((product['name'] ?? '').toString()),
                subtitle: Text('${product['category'] ?? 'بدون قسم'} • ${product['price'] ?? 0} ج.م / ${product['unit'] ?? 'كبري'}'
                    '\nالحد الأدنى: ${product['min_quantity'] ?? product['minimum_quantity'] ?? 1}'
                    '\nالمخزون: ${product['track_inventory'] == true ? product['stock_quantity'] : 'غير متتبع'}'),
                isThreeLine: true,
                trailing: IconButton(
                  tooltip: active ? 'إيقاف المنتج' : 'المنتج متوقف',
                  onPressed: active && id != null && !busyIds.contains(id) ? () => deactivateProduct(product) : null,
                  icon: Icon(active ? Icons.pause_circle_outline : Icons.check_circle_outline, color: active ? orange : Colors.grey),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class DeliveryScreen extends StatefulWidget {
  const DeliveryScreen({super.key});

  @override
  State<DeliveryScreen> createState() => _DeliveryScreenState();
}

class _DeliveryScreenState extends State<DeliveryScreen> {
  final service = DeliveryService();
  final orderIdController = TextEditingController();
  final pickupController = TextEditingController();
  final deliveryController = TextEditingController();
  final notesController = TextEditingController();
  List<Map<String, dynamic>> companies = [];
  List<Map<String, dynamic>> deliveries = [];
  String? companyId;
  bool loading = true;
  bool sending = false;
  bool isShippingCompany = false;
  String? error;

  @override
  void initState() {
    super.initState();
    loadDeliveryData();
  }

  @override
  void dispose() {
    orderIdController.dispose();
    pickupController.dispose();
    deliveryController.dispose();
    notesController.dispose();
    super.dispose();
  }

  Future<void> loadDeliveryData() async {
    try {
      final profile = await ProfileService().getMyProfile();
      if ((profile?['role'] ?? '').toString() == 'shipping_company') {
        final assigned = await service.getAssignedDeliveries();
        if (!mounted) return;
        setState(() {
          isShippingCompany = true;
          companies = [];
          deliveries = assigned;
          error = null;
        });
        return;
      }
      final loadedCompanies = await service.getShippingCompanies();
      final loadedDeliveries = await service.getMyDeliveries();
      if (!mounted) return;
      setState(() {
        companies = loadedCompanies;
        deliveries = loadedDeliveries;
        if (companyId == null && companies.isNotEmpty) {
          companyId = companies.first['id']?.toString();
        }
        error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => error = 'تعذر تحميل شركات الشحن أو الشحنات السابقة.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> updateAssignedDelivery(Map<String, dynamic> delivery, String status) async {
    final id = (delivery['id'] ?? '').toString();
    if (id.isEmpty) return;
    setState(() => sending = true);
    try {
      await service.updateDeliveryStatus(deliveryId: id, status: status);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم تحديث الشحنة إلى: $status')));
      await loadDeliveryData();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تحديث الشحنة: $e')));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> submitDelivery() async {
    final orderText = orderIdController.text.trim();
    if (int.tryParse(orderText) == null ||
        (companyId ?? '').isEmpty ||
        pickupController.text.trim().isEmpty ||
        deliveryController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('أكمل رقم الطلب وشركة الشحن وعنوانَي الاستلام والتوصيل.')))));
      return;
    }
    setState(() => sending = true);
    try {
      await service.createDelivery(
        orderId: orderText,
        shippingCompanyId: companyId!,
        pickupAddress: pickupController.text,
        deliveryAddress: deliveryController.text,
        notes: notesController.text,
      );
      if (!mounted) return;
      orderIdController.clear();
      pickupController.clear();
      deliveryController.clear();
      notesController.clear();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم إرسال طلب التوصيل.')))));
      await loadDeliveryData();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إنشاء الشحنة: $e')));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator(color: purple));
    if (isShippingCompany) {
      return RefreshIndicator(
        onRefresh: loadDeliveryData,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(silsilaText(silsilaText('الشحنات المسندة لشركتك')), style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: purple)),
            if (error != null) Padding(padding: const EdgeInsets.all(12), child: Text(error!)),
            if (deliveries.isEmpty) Padding(padding: EdgeInsets.all(24), child: Text(silsilaText(silsilaText('لا توجد شحنات مسندة حاليًا.')), textAlign: TextAlign.center)),
            ...deliveries.map((delivery) {
              final status = (delivery['status'] ?? 'pending').toString();
              final nextStatus = switch (status) {
                'pending' => 'قيد الاستلام',
                'قيد الاستلام' => 'في الطريق',
                'في الطريق' => 'تم التسليم',
                _ => null,
              };
              final isClosed = status == 'تم التسليم' || status == 'ملغي' || status == 'مُلغي';
              return Card(
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('شحنة الطلب رقم ${delivery['order_id'] ?? '-'}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                    const SizedBox(height: 6),
                    Text('الحالة: $status'),
                    Text('عنوان التوصيل: ${delivery['delivery_address'] ?? 'غير محدد'}'),
                    if ((delivery['pickup_address'] ?? '').toString().isNotEmpty)
                      Text('عنوان الاستلام: ${delivery['pickup_address']}'),
                    const SizedBox(height: 10),
                    Row(children: [
                      if (nextStatus != null)
                        Expanded(child: FilledButton(
                          onPressed: sending ? null : () => updateAssignedDelivery(delivery, nextStatus),
                          child: Text(nextStatus == 'تم التسليم' ? 'تأكيد التسليم' : 'تحديث إلى $nextStatus'),
                        )),
                      if (!isClosed && status != 'pending') ...[
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: sending ? null : () => updateAssignedDelivery(delivery, 'ملغي'),
                          child: Text(silsilaText(silsilaText('إلغاء الشحنة'))),
                        ),
                      ],
                    ]),
                  ]),
                ),
              );
            }),
          ],
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(silsilaText(silsilaText('طلب شحن وتوصيل')), style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: purple)),
        if (loading) const LinearProgressIndicator(minHeight: 2),
        if (error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(error!)),
        if (companies.isEmpty && !loading)
          Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text(silsilaText(silsilaText('لا توجد شركات شحن نشطة حاليًا.')))),
        TextField(controller: orderIdController, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'رقم الطلب')),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: companies.any((company) => company['id']?.toString() == companyId) ? companyId : null,
          decoration: const InputDecoration(labelText: 'شركة الشحن'),
          items: companies.map((company) => DropdownMenuItem<String>(
            value: company['id'].toString(),
            child: Text((company['name'] ?? 'شركة شحن').toString()),
          )).toList(),
          onChanged: companies.isEmpty ? null : (value) => setState(() => companyId = value),
        ),
        const SizedBox(height: 10),
        TextField(controller: pickupController, maxLines: 2, decoration: const InputDecoration(labelText: 'عنوان الاستلام')),
        const SizedBox(height: 10),
        TextField(controller: deliveryController, maxLines: 2, decoration: const InputDecoration(labelText: 'عنوان التوصيل')),
        const SizedBox(height: 10),
        TextField(controller: notesController, decoration: const InputDecoration(labelText: 'ملاحظات (اختياري)')),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: sending || companies.isEmpty ? null : submitDelivery,
          icon: sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.local_shipping),
          label: Text(sending ? 'جارٍ إرسال الطلب...' : 'طلب التوصيل'),
        ),
        const Divider(height: 32),
        Text(silsilaText(silsilaText('شحناتي السابقة')), style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        if (!loading && deliveries.isEmpty) Padding(padding: EdgeInsets.all(16), child: Text(silsilaText(silsilaText('لا توجد شحنات سابقة.')))),
        ...deliveries.map((delivery) => Card(
          child: ListTile(
            leading: const Icon(Icons.local_shipping_outlined, color: purple),
            title: Text('طلب رقم ${delivery['order_id'] ?? '-'}'),
            subtitle: Text((delivery['delivery_address'] ?? '').toString(), maxLines: 2, overflow: TextOverflow.ellipsis),
            trailing: Text((delivery['status'] ?? 'pending').toString()),
          ),
        )),
      ],
    );
  }
}

class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  final service = SupportService();
  final subjectController = TextEditingController();
  final messageController = TextEditingController();
  final orderIdController = TextEditingController();
  String category = 'general';
  List<Map<String, dynamic>> tickets = [];
  bool loading = true;
  bool sending = false;
  String? error;

  @override
  void initState() {
    super.initState();
    loadTickets();
  }

  @override
  void dispose() {
    subjectController.dispose();
    messageController.dispose();
    orderIdController.dispose();
    super.dispose();
  }

  Future<void> loadTickets() async {
    try {
      final rows = await service.getMyTickets();
      if (!mounted) return;
      setState(() { tickets = rows; error = null; });
    } catch (_) {
      if (!mounted) return;
      setState(() { error = 'سجّل الدخول لعرض تذاكر الدعم.'; });
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> submitTicket() async {
    if (sending) return;
    if (subjectController.text.trim().isEmpty || messageController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('أدخل عنوان الشكوى والتفاصيل.')))));
      return;
    }
    final orderText = orderIdController.text.trim();
    if (orderText.isNotEmpty && int.tryParse(orderText) == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('رقم الطلب يجب أن يكون رقمًا صحيحًا.')))));
      return;
    }
    setState(() => sending = true);
    try {
      await service.createTicket(
        subject: subjectController.text,
        message: messageController.text,
        category: category,
        orderId: orderText.isEmpty ? null : orderText,
      );
      if (!mounted) return;
      subjectController.clear();
      messageController.clear();
      orderIdController.clear();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم إرسال تذكرة الدعم.')))));
      await loadTickets();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إرسال التذكرة: $e')));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(silsilaText(silsilaText('الدعم الفني والشكاوى')), style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: purple)),
        const SizedBox(height: 12),
        TextField(controller: subjectController, decoration: const InputDecoration(labelText: 'عنوان الشكوى أو الاستفسار')),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: category,
          decoration: const InputDecoration(labelText: 'نوع التذكرة'),
          items: [
            DropdownMenuItem(value: 'general', child: Text(silsilaText(silsilaText('استفسار عام')))),
            DropdownMenuItem(value: 'orders', child: Text(silsilaText(silsilaText('الطلبات')))),
            DropdownMenuItem(value: 'payments', child: Text(silsilaText(silsilaText('الدفع والمحفظة')))),
            DropdownMenuItem(value: 'account', child: Text(silsilaText(silsilaText('الحساب والتفعيل')))),
            DropdownMenuItem(value: 'technical', child: Text(silsilaText(silsilaText('مشكلة تقنية')))),
          ],
          onChanged: (value) => setState(() => category = value ?? 'general'),
        ),
        const SizedBox(height: 10),
        TextField(controller: orderIdController, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'رقم الطلب (اختياري)')),
        const SizedBox(height: 10),
        TextField(controller: messageController, minLines: 3, maxLines: 6, decoration: const InputDecoration(labelText: 'اشرح المشكلة بالتفصيل')),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: sending ? null : submitTicket,
          icon: sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send),
          label: Text(sending ? 'جارٍ الإرسال...' : 'إرسال التذكرة'),
        ),
        const Divider(height: 32),
        Text(silsilaText(silsilaText('تذاكري السابقة')), style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        if (loading) const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator(color: purple))),
        if (error != null) Padding(padding: const EdgeInsets.all(12), child: Text(error!)),
        if (!loading && tickets.isEmpty && error == null) Padding(padding: EdgeInsets.all(16), child: Text(silsilaText(silsilaText('لا توجد تذاكر سابقة.')))),
        ...tickets.map((ticket) => Card(
          child: ListTile(
            leading: const Icon(Icons.support_agent, color: purple),
            title: Text((ticket['subject'] ?? 'تذكرة دعم').toString()),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text((ticket['message'] ?? '').toString(), maxLines: 2, overflow: TextOverflow.ellipsis),
                if ((ticket['admin_reply'] ?? '').toString().trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Text(
                      'رد سلسلة: ${ticket['admin_reply']}',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: purple, fontWeight: FontWeight.w600),
                    ),
                  ),
              ],
            ),
            trailing: Text((ticket['status'] ?? 'open').toString()),
          ),
        )),
      ],
    );
  }
}

class AdminCategoriesScreen extends StatefulWidget {
  const AdminCategoriesScreen({super.key});

  @override
  State<AdminCategoriesScreen> createState() => _AdminCategoriesScreenState();
}

class _AdminCategoriesScreenState extends State<AdminCategoriesScreen> {
  final service = CategoryService();
  List<Map<String, dynamic>> categories = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    loadCategories();
  }

  Future<void> loadCategories() async {
    try {
      final rows = await service.getCategories(activeOnly: false);
      if (!mounted) return;
      setState(() { categories = rows; error = null; });
    } catch (_) {
      if (!mounted) return;
      setState(() => error = 'هذه الشاشة للمسؤول المعتمد فقط، وتحتاج صلاحيات إدارة الأقسام.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> editCategory({Map<String, dynamic>? existing}) async {
    final name = TextEditingController(text: (existing?['name'] ?? '').toString());
    final icon = TextEditingController(text: (existing?['icon'] ?? '').toString());
    final order = TextEditingController(text: (existing?['sort_order'] ?? 0).toString());
    bool active = existing?['is_active'] != false;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'إضافة قسم' : 'تعديل القسم'),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم القسم')),
            TextField(controller: icon, decoration: const InputDecoration(labelText: 'رمز القسم (اختياري)')),
            TextField(controller: order, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'ترتيب العرض')),
            CheckboxListTile(value: active, onChanged: (value) => setDialogState(() => active = value ?? true), title: Text(silsilaText(silsilaText('قسم نشط'))), contentPadding: EdgeInsets.zero),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(silsilaText(silsilaText('إلغاء')))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(silsilaText(silsilaText('حفظ')))),
          ],
        ),
      ),
    );
    if (accepted == true) {
      try {
        final sortOrder = int.tryParse(order.text.trim()) ?? 0;
        final categoryId = existing?['id'];
        if (categoryId == null) {
          await service.createCategory(
            name: name.text,
            icon: icon.text.trim().isEmpty ? null : icon.text.trim(),
            sortOrder: sortOrder,
          );
        } else {
          await service.updateCategory(
            categoryId: categoryId is int ? categoryId : int.parse(categoryId.toString()),
            name: name.text,
            icon: icon.text.trim(),
            sortOrder: sortOrder,
            isActive: active,
          );
        }
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم حفظ القسم.')))));
        await loadCategories();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حفظ القسم: $e')));
      }
    }
    name.dispose();
    icon.dispose();
    order.dispose();
  }

  Future<void> toggleCategory(Map<String, dynamic> category) async {
    final rawId = category['id'];
    final id = rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '');
    if (id == null || id <= 0) return;
    try {
      await service.updateCategory(categoryId: id, isActive: category['is_active'] != true);
      await loadCategories();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تغيير حالة القسم: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator(color: purple));
    return RefreshIndicator(
      onRefresh: loadCategories,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          Expanded(child: Text(silsilaText(silsilaText('أقسام المنتجات')), style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: purple))),
          FilledButton.icon(onPressed: () => editCategory(), icon: const Icon(Icons.add), label: Text(silsilaText(silsilaText('إضافة')))),
        ]),
        if (error != null) Padding(padding: const EdgeInsets.all(12), child: Text(error!)),
        ...categories.map((category) {
          final active = category['is_active'] == true;
          return Card(
            child: ListTile(
              leading: Icon(Icons.category_outlined, color: active ? purple : Colors.grey),
              title: Text((category['name'] ?? '').toString()),
              subtitle: Text('ترتيب العرض: ${category['sort_order'] ?? 0} • ${active ? 'نشط' : 'متوقف'}'),
              trailing: PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'edit') editCategory(existing: category);
                  if (value == 'toggle') toggleCategory(category);
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'edit', child: Text(silsilaText(silsilaText('تعديل')))),
                  PopupMenuItem(value: 'toggle', child: Text(active ? 'إيقاف' : 'تفعيل')),
                ],
              ),
            ),
          );
        }),
      ]),
    );
  }
}

class AdminSupportTicketsScreen extends StatefulWidget {
  const AdminSupportTicketsScreen({super.key});

  @override
  State<AdminSupportTicketsScreen> createState() => _AdminSupportTicketsScreenState();
}

class _AdminSupportTicketsScreenState extends State<AdminSupportTicketsScreen> {
  final service = UserService();
  List<Map<String, dynamic>> tickets = [];
  final busyIds = <String>{};
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    loadTickets();
  }

  Future<void> loadTickets() async {
    try {
      final rows = await service.getPendingSupportTickets();
      if (!mounted) return;
      setState(() { tickets = rows; error = null; });
    } catch (_) {
      if (!mounted) return;
      setState(() => error = 'هذه الشاشة متاحة للمسؤول المعتمد فقط، وتحتاج تطبيق ترحيل الدعم.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> respond(Map<String, dynamic> ticket) async {
    final id = (ticket['id'] ?? '').toString();
    if (id.isEmpty || busyIds.contains(id)) return;
    final reply = TextEditingController(text: (ticket['admin_reply'] ?? '').toString());
    String status = 'in_progress';
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(silsilaText(silsilaText('الرد على تذكرة الدعم'))),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text((ticket['subject'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text((ticket['message'] ?? '').toString()),
            const SizedBox(height: 12),
            TextField(controller: reply, maxLines: 4, decoration: const InputDecoration(labelText: 'الرد الذي سيصل للمستخدم')),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: status,
              decoration: const InputDecoration(labelText: 'حالة التذكرة'),
              items: [
                DropdownMenuItem(value: 'open', child: Text(silsilaText(silsilaText('مفتوحة')))),
                DropdownMenuItem(value: 'in_progress', child: Text(silsilaText(silsilaText('قيد المعالجة')))),
                DropdownMenuItem(value: 'resolved', child: Text(silsilaText(silsilaText('تم الحل')))),
                DropdownMenuItem(value: 'closed', child: Text(silsilaText(silsilaText('مغلقة')))),
              ],
              onChanged: (value) => setDialogState(() => status = value ?? 'in_progress'),
            ),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(silsilaText(silsilaText('إلغاء')))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(silsilaText(silsilaText('حفظ وإرسال')))),
          ],
        ),
      ),
    );
    if (accepted == true) {
      setState(() => busyIds.add(id));
      try {
        await service.updateSupportTicket(
          ticketId: id,
          status: status,
          reply: reply.text.trim().isEmpty ? null : reply.text.trim(),
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم تحديث التذكرة وإرسال الرد.')))));
        await loadTickets();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تحديث التذكرة: $e')));
      } finally {
        if (mounted) setState(() => busyIds.remove(id));
      }
    }
    reply.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator(color: purple));
    return RefreshIndicator(
      onRefresh: loadTickets,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Text(silsilaText(silsilaText('تذاكر الدعم المفتوحة')), style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: purple)),
        if (error != null) Padding(padding: const EdgeInsets.all(12), child: Text(error!)),
        if (tickets.isEmpty && error == null) Padding(padding: EdgeInsets.all(24), child: Text(silsilaText(silsilaText('لا توجد تذاكر مفتوحة.')), textAlign: TextAlign.center)),
        ...tickets.map((ticket) {
          final id = (ticket['id'] ?? '').toString();
          final date = ticket['created_at']?.toString() ?? '';
          return Card(
            color: Colors.white,
            child: ListTile(
              leading: const Icon(Icons.support_agent, color: purple),
              title: Text((ticket['subject'] ?? 'تذكرة دعم').toString()),
              subtitle: Text([
                (ticket['full_name'] ?? 'مستخدم').toString(),
                (ticket['category'] ?? 'general').toString(),
                (ticket['status'] ?? 'open').toString(),
                if (date.isNotEmpty) date.split('T').first,
              ].join(' • ')),
              trailing: IconButton(
                onPressed: busyIds.contains(id) ? null : () => respond(ticket),
                icon: const Icon(Icons.reply, color: orange),
                tooltip: 'مراجعة والرد',
              ),
              onTap: () => respond(ticket),
            ),
          );
        }),
      ]),
    );
  }
}

class AdminShippingCompaniesScreen extends StatefulWidget {
  const AdminShippingCompaniesScreen({super.key});

  @override
  State<AdminShippingCompaniesScreen> createState() => _AdminShippingCompaniesScreenState();
}

class _AdminShippingCompaniesScreenState extends State<AdminShippingCompaniesScreen> {
  final service = DeliveryService();
  List<Map<String, dynamic>> companies = [];
  bool loading = true;
  final busyIds = <String>{};
  String? error;

  @override
  void initState() {
    super.initState();
    loadCompanies();
  }

  Future<void> loadCompanies() async {
    try {
      final rows = await service.getAllShippingCompaniesForAdmin();
      if (!mounted) return;
      setState(() { companies = rows; error = null; });
    } catch (_) {
      if (!mounted) return;
      setState(() => error = 'هذه الشاشة متاحة للمسؤول المعتمد فقط، وتحتاج تطبيق ترحيل الشحن.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> editCompany({Map<String, dynamic>? company}) async {
    final name = TextEditingController(text: (company?['name'] ?? '').toString());
    final phone = TextEditingController(text: (company?['phone'] ?? '').toString());
    final profileId = TextEditingController(text: (company?['profile_id'] ?? '').toString());
    bool active = company?['is_active'] != false;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(company == null ? 'إضافة شركة شحن' : 'تعديل شركة الشحن'),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم شركة الشحن')),
            TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'رقم الهاتف')),
            TextField(controller: profileId, decoration: const InputDecoration(labelText: 'معرّف حساب شركة الشحن (UUID اختياري)')),
            CheckboxListTile(value: active, onChanged: (value) => setDialogState(() => active = value ?? true), title: Text(silsilaText(silsilaText('شركة نشطة'))), contentPadding: EdgeInsets.zero),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(silsilaText(silsilaText('إلغاء')))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(silsilaText(silsilaText('حفظ')))),
          ],
        ),
      ),
    );
    if (accepted == true) {
      try {
        await service.saveShippingCompany(
          companyId: company?['id']?.toString(),
          profileId: profileId.text.trim().isEmpty ? null : profileId.text.trim(),
          name: name.text,
          phone: phone.text,
          isActive: active,
        );
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم حفظ شركة الشحن.')))));
        await loadCompanies();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حفظ الشركة: $e')));
      }
    }
    name.dispose();
    phone.dispose();
    profileId.dispose();
  }

  Future<void> toggleCompany(Map<String, dynamic> company) async {
    final id = (company['id'] ?? '').toString();
    if (id.isEmpty || busyIds.contains(id)) return;
    setState(() => busyIds.add(id));
    try {
      await service.saveShippingCompany(
        companyId: id,
        profileId: company['profile_id']?.toString(),
        name: (company['name'] ?? '').toString(),
        phone: company['phone']?.toString(),
        isActive: company['is_active'] != true,
      );
      await loadCompanies();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تحديث الشركة: $e')));
    } finally {
      if (mounted) setState(() => busyIds.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator(color: purple));
    return RefreshIndicator(
      onRefresh: loadCompanies,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          Expanded(child: Text(silsilaText(silsilaText('شركات الشحن')), style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: purple))),
          FilledButton.icon(onPressed: () => editCompany(), icon: const Icon(Icons.add), label: Text(silsilaText(silsilaText('إضافة')))),
        ]),
        if (error != null) Padding(padding: const EdgeInsets.all(12), child: Text(error!)),
        if (companies.isEmpty && error == null) Padding(padding: EdgeInsets.all(24), child: Text(silsilaText(silsilaText('لم تتم إضافة شركات شحن بعد.')), textAlign: TextAlign.center)),
        ...companies.map((company) {
          final active = company['is_active'] == true;
          return Card(
            color: Colors.white,
            child: ListTile(
              leading: Icon(Icons.local_shipping_outlined, color: active ? purple : Colors.grey),
              title: Text((company['name'] ?? 'شركة شحن').toString()),
              subtitle: Text([
                if ((company['phone'] ?? '').toString().isNotEmpty) company['phone'].toString(),
                if ((company['profile_id'] ?? '').toString().isNotEmpty) 'حساب مرتبط',
                active ? 'نشطة' : 'متوقفة',
              ].join(' • ')),
              trailing: PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'edit') editCompany(company: company);
                  if (value == 'toggle') toggleCompany(company);
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'edit', child: Text(silsilaText(silsilaText('تعديل')))),
                  PopupMenuItem(value: 'toggle', child: Text(active ? 'إيقاف' : 'تفعيل')),
                ],
              ),
            ),
          );
        }),
      ]),
    );
  }
}

class AdminTopUpReviewScreen extends StatefulWidget {
  const AdminTopUpReviewScreen({super.key});

  @override
  State<AdminTopUpReviewScreen> createState() => _AdminTopUpReviewScreenState();
}

class _AdminTopUpReviewScreenState extends State<AdminTopUpReviewScreen> {
  final service = UserService();
  List<Map<String, dynamic>> requests = [];
  final busyIds = <String>{};
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    loadRequests();
  }

  Future<void> loadRequests() async {
    try {
      final rows = await service.getPendingTopUps();
      if (!mounted) return;
      setState(() { requests = rows; error = null; });
    } catch (_) {
      if (!mounted) return;
      setState(() { error = 'هذه الشاشة للمسؤول المعتمد فقط، وتحتاج تطبيق ترحيل مراجعة المحافظ.'; });
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> review(Map<String, dynamic> request, bool approve) async {
    final id = (request['id'] ?? '').toString();
    if (id.isEmpty || busyIds.contains(id)) return;
    setState(() => busyIds.add(id));
    try {
      await service.reviewTopUp(
        requestId: id,
        approve: approve,
        note: approve ? 'تمت مراجعة واعتماد الشحن.' : 'تم رفض طلب الشحن بعد المراجعة.',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(approve ? 'تم اعتماد الشحن وإضافة الرصيد.' : 'تم رفض طلب الشحن.'),
      ));
      await loadRequests();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذرت مراجعة الطلب: $e')),
      );
    } finally {
      if (mounted) setState(() => busyIds.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator(color: purple));
    return RefreshIndicator(
      onRefresh: loadRequests,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(silsilaText(silsilaText('طلبات شحن المحفظة')), style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: purple)),
          const SizedBox(height: 8),
          Text(silsilaText(silsilaText('لا يُضاف أي مبلغ إلى رصيد المستخدم إلا بعد الاعتماد من الإدارة.'))),
          if (error != null) Padding(padding: const EdgeInsets.all(12), child: Text(error!)),
          if (requests.isEmpty && error == null) Padding(padding: EdgeInsets.all(24), child: Text(silsilaText(silsilaText('لا توجد طلبات شحن معلقة.')), textAlign: TextAlign.center)),
          ...requests.map((request) {
            final id = (request['id'] ?? '').toString();
            final busy = busyIds.contains(id);
            final name = (request['full_name'] ?? 'مستخدم').toString();
            final amount = request['amount'] ?? 0;
            final method = (request['payment_method'] ?? '').toString();
            final reference = (request['reference'] ?? '').toString();
            final date = request['created_at']?.toString() ?? '';
            return Card(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Text('المبلغ: $amount ج.م'),
                  Text('طريقة الدفع: $method'),
                  if (reference.isNotEmpty) Text('مرجع الدفع: $reference'),
                  if (date.isNotEmpty) Text('التاريخ: ${date.split('T').first}'),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: OutlinedButton(
                      onPressed: busy ? null : () => review(request, false),
                      child: Text(silsilaText(silsilaText('رفض الطلب'))),
                    )),
                    const SizedBox(width: 10),
                    Expanded(child: FilledButton(
                      onPressed: busy ? null : () => review(request, true),
                      child: Text(busy ? 'جارٍ الحفظ...' : 'اعتماد وإضافة الرصيد'),
                    )),
                  ]),
                ]),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class AdminApprovalsScreen extends StatefulWidget {
  const AdminApprovalsScreen({super.key});

  @override
  State<AdminApprovalsScreen> createState() => _AdminApprovalsScreenState();
}

class _AdminApprovalsScreenState extends State<AdminApprovalsScreen> {
  final service = UserService();
  final profileService = ProfileService();
  List<Map<String, dynamic>> accounts = [];
  bool loading = true;
  String? error;
  final busyIds = <String>{};

  @override
  void initState() {
    super.initState();
    loadAccounts();
  }

  Future<void> loadAccounts() async {
    setState(() { loading = true; error = null; });
    try {
      final rows = await service.getPendingAccounts();
      if (!mounted) return;
      setState(() => accounts = rows);
    } catch (_) {
      if (!mounted) return;
      setState(() { accounts = []; error = 'هذه الشاشة متاحة للمسؤول المعتمد فقط، وتحتاج تطبيق ترحيلات الإدارة.'; });
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> updateStatus(Map<String, dynamic> account, String status) async {
    final id = (account['id'] ?? '').toString();
    if (id.isEmpty || busyIds.contains(id)) return;
    setState(() => busyIds.add(id));
    try {
      await profileService.updateAccountStatus(userId: id, status: status);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(status == 'approved' ? 'تم اعتماد الحساب.' : 'تم رفض الحساب.')),
      );
      await loadAccounts();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تحديث الحساب: $e')),
      );
    } finally {
      if (mounted) setState(() => busyIds.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator(color: purple));
    return RefreshIndicator(
      onRefresh: loadAccounts,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(silsilaText(silsilaText('طلبات تفعيل الحسابات')), style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: purple)),
          if (error != null) Padding(padding: const EdgeInsets.all(16), child: Text(error!, textAlign: TextAlign.center)),
          if (accounts.isEmpty && error == null)
            Padding(padding: EdgeInsets.all(28), child: Text(silsilaText(silsilaText('لا توجد حسابات معلقة للمراجعة.')), textAlign: TextAlign.center)),
          ...accounts.map((account) {
            final id = (account['id'] ?? '').toString();
            final name = (account['full_name'] ?? 'حساب جديد').toString();
            final phone = (account['phone'] ?? 'لا يوجد رقم').toString();
            final type = (account['account_type'] ?? 'غير محدد').toString();
            final activity = (account['activity_type'] ?? 'غير محدد').toString();
            final location = [account['governorate'], account['district']]
                .where((v) => v != null && v.toString().trim().isNotEmpty)
                .join(' • ');
            final busy = busyIds.contains(id);
            return Card(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Text('نوع الحساب: $type'),
                  Text('النشاط: $activity'),
                  Text('الهاتف: $phone'),
                  if (location.isNotEmpty) Text('الموقع: $location'),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: OutlinedButton(
                      onPressed: busy ? null : () => updateStatus(account, 'rejected'),
                      child: Text(silsilaText(silsilaText('رفض'))),
                    )),
                    const SizedBox(width: 10),
                    Expanded(child: FilledButton(
                      onPressed: busy ? null : () => updateStatus(account, 'approved'),
                      child: Text(busy ? 'جارٍ الحفظ...' : 'اعتماد الحساب'),
                    )),
                  ]),
                ]),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class StoriesScreen extends StatefulWidget {
  const StoriesScreen({super.key, required this.activityType});
  final String activityType;

  @override
  State<StoriesScreen> createState() => _StoriesScreenState();
}

class _StoriesScreenState extends State<StoriesScreen> {
  Timer? _storyCountdownTimer;
  final mediaUrlController = TextEditingController();
  final captionController = TextEditingController();
  final storyService = StoryService();
  final picker = ImagePicker();
  String newStoryMediaType = 'image';
  String storyFilter = 'كل';
  int durationMinutes = 60;
  XFile? selectedMedia;
  List<Map<String, dynamic>> stories = [];
  final Set<String> viewedStoryIds = <String>{};
  final Set<String> hiddenStoryIds = <String>{};
  final Set<String> favoriteStoryOwnerIds = <String>{};
  bool loading = true;
  String? error;

  Future<void> pickStoryMedia(ImageSource source) async {
    try {
      final file = newStoryMediaType == 'video'
          ? await picker.pickVideo(source: source, maxDuration: const Duration(minutes: 60))
          : await picker.pickImage(source: source, imageQuality: 88, maxWidth: 1600);
      if (file != null && mounted) setState(() => selectedMedia = file);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر فتح الكاميرا أو المعرض: $e')),
      );
    }
  }

  Future<String> uploadStoryMedia(XFile file) async {
    final client = database;
    final user = client?.auth.currentUser;
    if (client == null || user == null) throw StateError('سجّل الدخول أولًا لنشر قصة.');
    final extension = file.name.contains('.') ? file.name.split('.').last.toLowerCase() : (newStoryMediaType == 'video' ? 'mp4' : 'jpg');
    final path = '${user.id}/${DateTime.now().millisecondsSinceEpoch}.$extension';
    await client.storage.from('stories').uploadBinary(
      path,
      await file.readAsBytes(),
      fileOptions: FileOptions(
        contentType: newStoryMediaType == 'video' ? 'video/$extension' : 'image/$extension',
        upsert: false,
      ),
    );
    return client.storage.from('stories').getPublicUrl(path);
  }

  Future<void> createStory() async {
    if (database?.auth.currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('سجّل الدخول أولًا لنشر قصة.')))));
      return;
    }
    mediaUrlController.clear();
    captionController.clear();
    selectedMedia = null;
    newStoryMediaType = 'image';
    final maximumDurationMinutes = await storyService.getMaximumDurationMinutes();
    final durationOptions = <int>[
      5, 10, 15, 30, 45, 60, 90, 120, 180, 360, 720, 1440,
    ].where((minutes) => minutes <= maximumDurationMinutes).toList();
    if (durationOptions.isEmpty) durationOptions.add(maximumDurationMinutes);
    final preferredDuration = maximumDurationMinutes >= 60 ? 60 : maximumDurationMinutes;
    if (!durationOptions.contains(preferredDuration)) {
      durationOptions.add(preferredDuration);
      durationOptions.sort();
    }
    durationMinutes = preferredDuration;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(silsilaText(silsilaText('إضافة قصة'))),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'image', label: Text(silsilaText(silsilaText('صورة'))), icon: Icon(Icons.image_outlined)),
                  ButtonSegment(value: 'video', label: Text(silsilaText(silsilaText('فيديو'))), icon: Icon(Icons.video_library_outlined)),
                  ButtonSegment(value: 'text', label: Text(silsilaText(silsilaText('نص'))), icon: Icon(Icons.text_fields)),
                ],
                selected: {newStoryMediaType},
                onSelectionChanged: (values) => setDialogState(() {
                  newStoryMediaType = values.first;
                  selectedMedia = null;
                }),
              ),
              if (newStoryMediaType != 'text') ...[
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      await pickStoryMedia(ImageSource.gallery);
                      setDialogState(() {});
                    },
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(silsilaText(silsilaText('من المعرض'))),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await pickStoryMedia(ImageSource.camera);
                      setDialogState(() {});
                    },
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: Text(silsilaText(silsilaText('الكاميرا'))),
                  ),
                ]),
                if (selectedMedia != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('تم اختيار: ${selectedMedia!.name}', maxLines: 2, overflow: TextOverflow.ellipsis),
                  ),
                TextField(
                  controller: mediaUrlController,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(labelText: 'أو رابط صورة/فيديو (اختياري)'),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: captionController,
                maxLines: 3,
                decoration: InputDecoration(labelText: newStoryMediaType == 'text' ? 'نص القصة' : 'وصف مختصر (اختياري)'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                value: durationMinutes,
                decoration: const InputDecoration(labelText: 'مدة ظهور القصة'),
                items: durationOptions.map((m) => DropdownMenuItem(value: m, child: Text('$m دقيقة'))).toList(),
                onChanged: (value) => setDialogState(() => durationMinutes = value ?? 60),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(silsilaText(silsilaText('إلغاء')))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(silsilaText(silsilaText('نشر')))),
          ],
        ),
      ),
    );
    if (accepted != true) return;
    try {
      String? url;
      if (newStoryMediaType == 'text') {
        if (captionController.text.trim().isEmpty) throw ArgumentError('اكتب نص القصة أولًا.');
      } else if (selectedMedia != null) {
        url = await uploadStoryMedia(selectedMedia!);
      } else if (mediaUrlController.text.trim().isNotEmpty) {
        url = mediaUrlController.text.trim();
      } else {
        throw ArgumentError('اختر ملفًا من المعرض أو الكاميرا أو أدخل رابطًا.');
      }
      await storyService.createStory(
        mediaUrl: url ?? '',
        mediaType: newStoryMediaType,
        caption: captionController.text,
        activityType: widget.activityType,
        duration: Duration(minutes: durationMinutes),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم نشر القصة.')))));
      await loadStories();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر نشر القصة: $e')));
    }
  }

  Future<void> _replyToStory(Map<String, dynamic> story) async {
    final recipientId = (story['user_id'] ?? '').toString();
    final storyId = (story['id'] ?? '').toString();
    if (recipientId.isEmpty || storyId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تعذر تحديد صاحب القصة.')))));
      return;
    }
    final controller = TextEditingController();
    final send = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(silsilaText(silsilaText('إرسال رسالة لصاحب القصة'))),
        content: TextField(
          controller: controller,
          maxLines: 4,
          maxLength: 2000,
          decoration: const InputDecoration(hintText: 'اكتب ردك أو رسالتك...'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(silsilaText(silsilaText('إلغاء')))),
          FilledButton.icon(onPressed: () => Navigator.pop(dialogContext, true), icon: const Icon(Icons.send), label: Text(silsilaText(silsilaText('إرسال')))),
        ],
      ),
    );
    if (send == true) {
      try {
        await storyService.sendReply(storyId: storyId, recipientId: recipientId, body: controller.text);
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم إرسال الرسالة لصاحب القصة.')))));
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إرسال الرسالة: $e')));
      }
    }
    controller.dispose();
  }

  @override
  void initState() {
    super.initState();
    loadStories();
    _storyCountdownTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> loadStories() async {
    setState(() { loading = true; error = null; });
    try {
      final rows = await storyService.getActiveStories(activityType: widget.activityType);
      Set<String> viewed = <String>{};
      Set<String> hidden = <String>{};
      Set<String> favorites = <String>{};
      try { viewed = await storyService.getViewedStoryIds(); } catch (_) {}
      try { hidden = await storyService.getHiddenStoryIds(); } catch (_) {}
      try { favorites = await storyService.getFavoriteStoryOwnerIds(); } catch (_) {}
      if (!mounted) return;
      setState(() {
        stories = rows;
        viewedStoryIds..clear()..addAll(viewed);
        hiddenStoryIds..clear()..addAll(hidden);
        favoriteStoryOwnerIds..clear()..addAll(favorites);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() { stories = []; error = 'تعذر تحميل القصص حاليًا.'; });
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  void dispose() {
    _storyCountdownTimer?.cancel();
    mediaUrlController.dispose();
    captionController.dispose();
    super.dispose();
  }

  Future<void> _markViewed(String storyId) async {
    if (storyId.isEmpty) return;
    try {
      await storyService.markStoryViewed(storyId);
      if (mounted) setState(() => viewedStoryIds.add(storyId));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تسجيل مشاهدة القصة: $e')),
      );
    }
  }

  Future<void> _openStoryGroup(List<Map<String, dynamic>> group, int initialIndex) async {
    if (group.isEmpty) return;
    var current = initialIndex.clamp(0, group.length - 1);
    await _markViewed((group[current]['id'] ?? '').toString());
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, updateDialog) {
          final active = group[current];
          return Dialog.fullscreen(
            backgroundColor: Colors.black,
            child: SafeArea(
              child: Column(
                children: [
                  Row(children: [
                    IconButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      icon: const Icon(Icons.close, color: Colors.white),
                    ),
                    Expanded(child: Text(
                      (active['display_name'] ?? active['full_name'] ?? 'مستخدم سلسلة').toString(),
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                    )),
                    Text('${current + 1}/${group.length}',
                      style: const TextStyle(color: Colors.white70)),
                    const SizedBox(width: 14),
                  ]),
                  Expanded(
                    child: PageView.builder(
                      controller: PageController(initialPage: current),
                      itemCount: group.length,
                      onPageChanged: (index) {
                        current = index;
                        updateDialog(() {});
                        _markViewed((group[index]['id'] ?? '').toString());
                      },
                      itemBuilder: (context, index) {
                        final item = group[index];
                        final type = (item['media_type'] ?? 'image').toString();
                        final url = (item['media_url'] ?? '').toString();
                        final text = (item['caption'] ?? '').toString();
                        Widget media;
                        if (type == 'video' && url.isNotEmpty) {
                          media = Center(child: StoryVideoPlayer(url: url));
                        } else if (type == 'text') {
                          media = Center(child: Padding(
                            padding: const EdgeInsets.all(28),
                            child: Text(text, textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.w600)),
                          ));
                        } else if (url.isNotEmpty) {
                          media = InteractiveViewer(
                            child: Center(child: Image.network(url, fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, color: Colors.white, size: 60))),
                          );
                        } else {
                          media = const Center(child: Icon(Icons.image_outlined, color: Colors.white, size: 60));
                        }
                        return Stack(
                          children: [
                            Positioned.fill(child: media),
                            if (text.isNotEmpty && type != 'text')
                              Positioned(left: 16, right: 16, bottom: 22,
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(12)),
                                  child: Text(text, style: const TextStyle(color: Colors.white), textAlign: TextAlign.center),
                                )),
                          ],
                        );
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 20),
                    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      IconButton(
                        tooltip: 'القصة السابقة',
                        onPressed: current > 0 ? () => updateDialog(() => current--) : null,
                        icon: const Icon(Icons.chevron_left, color: Colors.white, size: 30),
                      ),
                      const Expanded(
                        child: Text('اضغط للتنقل بين الحالات', textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white70, fontSize: 11)),
                      ),
                      if ((active['user_id'] ?? '').toString() !=
                          (Supabase.instance.client.auth.currentUser?.id ?? ''))
                        IconButton(
                          tooltip: 'إرسال رد لصاحب القصة',
                          onPressed: () => _replyToStory(active),
                          icon: const Icon(Icons.reply_rounded, color: Colors.white),
                        ),
                      IconButton(
                        tooltip: 'إخفاء هذه القصة',
                        onPressed: () async {
                          final hidden = await _hideStory((active['id'] ?? '').toString());
                          if (hidden && dialogContext.mounted) Navigator.pop(dialogContext);
                        },
                        icon: const Icon(Icons.visibility_off_outlined, color: Colors.white),
                      ),
                      IconButton(
                        tooltip: 'القصة التالية',
                        onPressed: current < group.length - 1 ? () => updateDialog(() => current++) : null,
                        icon: const Icon(Icons.chevron_right, color: Colors.white, size: 30),
                      ),
                    ]),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _markStoryGroupViewed(List<Map<String, dynamic>> items) async {
    for (final item in items) {
      final id = (item['id'] ?? '').toString();
      if (id.isNotEmpty && !viewedStoryIds.contains(id)) {
        await _markViewed(id);
      }
    }
  }

  Future<bool> _hideStory(String id) async {
    if (id.isEmpty) return false;
    try {
      await storyService.hideStoryForMe(id);
      if (mounted) setState(() => hiddenStoryIds.add(id));
      return true;
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إخفاء القصة: $e')));
      return false;
    }
  }

  Future<void> _hideStoryGroup(List<Map<String, dynamic>> items) async {
    try {
      for (final item in items) {
        final id = (item['id'] ?? '').toString();
        if (id.isNotEmpty) await storyService.hideStoryForMe(id);
      }
      if (mounted) setState(() {
        hiddenStoryIds.addAll(items.map((item) => (item['id'] ?? '').toString()));
      });
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر إخفاء قصص هذا الحساب: $e')),
      );
    }
  }

  Future<void> _toggleFavoriteOwner(String ownerId) async {
    final next = !favoriteStoryOwnerIds.contains(ownerId);
    try {
      await storyService.setFavoriteStoryOwner(ownerId, next);
      if (mounted) setState(() {
        if (next) { favoriteStoryOwnerIds.add(ownerId); } else { favoriteStoryOwnerIds.remove(ownerId); }
      });
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تحديث المفضلة: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator(color: purple));
    final filtered = stories.where((story) {
      if (hiddenStoryIds.contains((story['id'] ?? '').toString())) return false;
      final role = (story['user_role'] ?? story['role'] ?? '').toString().toLowerCase();
      if (storyFilter == 'موردون') return role == 'supplier' || role == 'مورد';
      if (storyFilter == 'عملاء') return role == 'customer' || role == 'client' || role == 'عميل';
      if (storyFilter == 'شركات شحن') return role == 'shipping_company' || role == 'شركة شحن';
      return true;
    }).toList();

    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final story in filtered) {
      final owner = (story['user_id'] ?? '').toString();
      if (owner.isEmpty) continue;
      grouped.putIfAbsent(owner, () => <Map<String, dynamic>>[]).add(story);
    }
    final groups = grouped.entries.toList()
      ..sort((a, b) {
        final af = favoriteStoryOwnerIds.contains(a.key);
        final bf = favoriteStoryOwnerIds.contains(b.key);
        if (af != bf) return af ? -1 : 1;
        final au = a.value.any((s) => !viewedStoryIds.contains((s['id'] ?? '').toString()));
        final bu = b.value.any((s) => !viewedStoryIds.contains((s['id'] ?? '').toString()));
        if (au != bu) return au ? -1 : 1;
        return (b.value.first['created_at'] ?? '').toString().compareTo((a.value.first['created_at'] ?? '').toString());
      });

    return RefreshIndicator(
      onRefresh: loadStories,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(children: [
            Expanded(child: Text(silsilaText('القصص'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: purple))),
            IconButton(tooltip: 'سجل القصص', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MyStoryHistoryScreen())), icon: const Icon(Icons.history, color: purple)),
            FilledButton.icon(onPressed: createStory, icon: const Icon(Icons.add), label: Text(silsilaText('إضافة قصة'))),
          ]),
          const SizedBox(height: 10),
          Row(
            children: ['كل', 'موردون', 'عملاء', 'شركات شحن'].map((filter) => Expanded(
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 2),
                child: ChoiceChip(
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
                  padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 0),
                  label: SizedBox(
                    width: double.infinity,
                    child: Text(
                      filter,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.visible,
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ),
                  selected: storyFilter == filter,
                  selectedColor: purple,
                  labelStyle: TextStyle(color: storyFilter == filter ? Colors.white : purple),
                  onSelected: (_) => setState(() => storyFilter = filter),
                ),
              ),
            )).toList(),
          ),
          const SizedBox(height: 8),
          Text(silsilaText('تختفي القصة تلقائيًا عند انتهاء مدتها.')),
          if (error != null) Padding(padding: const EdgeInsets.all(16), child: Text(error!, textAlign: TextAlign.center)),
          if (groups.isEmpty && error == null)
            Padding(padding: const EdgeInsets.all(28), child: Text(silsilaText('لا توجد قصص نشطة حاليًا.'), textAlign: TextAlign.center)),
          if (groups.isNotEmpty)
            Column(
              children: groups.map((entry) {
                final owner = entry.key;
                final items = entry.value;
                final first = items.first;
                final allSeen = items.every((s) => viewedStoryIds.contains((s['id'] ?? '').toString()));
                final avatar = (first['avatar_url'] ?? '').toString();
                final name = (first['display_name'] ?? first['full_name'] ?? 'مستخدم سلسلة').toString();
                final latestCaption = (first['caption'] ?? '').toString().trim();
                final subtitle = latestCaption.isNotEmpty
                    ? latestCaption
                    : items.length > 1
                        ? '${items.length} قصص نشطة'
                        : (first['media_type'] == 'video' ? 'فيديو' : first['media_type'] == 'text' ? 'قصة نصية' : 'صورة');
                return Column(
                  children: [
                    InkWell(
                      onTap: () => _openStoryGroup(items, 0),
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
                        child: Row(
                          children: [
                            Stack(clipBehavior: Clip.none, children: [
                              CustomPaint(
                                painter: _StoryRingPainter(segmentCount: items.length, viewed: allSeen),
                                child: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: CircleAvatar(
                                    radius: 27,
                                    backgroundColor: orange.withValues(alpha: .16),
                                    backgroundImage: avatar.isNotEmpty ? NetworkImage(avatar) : null,
                                    child: avatar.isEmpty ? const Icon(Icons.person_outline, color: purple, size: 27) : null,
                                  ),
                                ),
                              ),
                              Positioned(
                                top: -4, right: -5,
                                child: Material(
                                  color: Colors.white, shape: const CircleBorder(),
                                  child: InkWell(
                                    customBorder: const CircleBorder(),
                                    onTap: () => _hideStoryGroup(items),
                                    child: const Padding(padding: EdgeInsets.all(3), child: Icon(Icons.close, color: Colors.red, size: 14)),
                                  ),
                                ),
                              ),
                            ]),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 3),
                                  Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'تحديد كل القصص كمقروءة',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _markStoryGroupViewed(items),
                              icon: const Icon(Icons.done, size: 19, color: Colors.grey),
                            ),
                            IconButton(
                              tooltip: 'إضافة للمفضلة',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _toggleFavoriteOwner(owner),
                              icon: Icon(
                                favoriteStoryOwnerIds.contains(owner) ? Icons.star : Icons.star_border,
                                size: 19,
                                color: favoriteStoryOwnerIds.contains(owner) ? orange : Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 1, indent: 72),
                  ],
                );
              }).toList(),
            ),
          const SizedBox(height: 8),
          Text(silsilaText('اضغط على صورة صاحب القصة لفتح الحالات. علامة الصح تجعل القصة مقروءة، وX تخفيها لديك فقط.')),
        ],
      ),
    );
  }
}

class _StoryRingPainter extends CustomPainter {
  const _StoryRingPainter({required this.segmentCount, required this.viewed});
  final int segmentCount;
  final bool viewed;

  @override
  void paint(Canvas canvas, Size size) {
    final count = segmentCount.clamp(1, 30);
    final rect = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..color = viewed ? Colors.grey.shade400 : orange;
    const full = 6.283185307179586;
    const gap = .10;
    for (var i = 0; i < count; i++) {
      canvas.drawArc(rect.deflate(1.6), -1.5707963267948966 + i * full / count,
        full / count - gap, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _StoryRingPainter oldDelegate) =>
      oldDelegate.segmentCount != segmentCount || oldDelegate.viewed != viewed;
}


class MyStoryHistoryScreen extends StatefulWidget {
  const MyStoryHistoryScreen({super.key});
  @override State<MyStoryHistoryScreen> createState()=>_MyStoryHistoryScreenState();
}
class _MyStoryHistoryScreenState extends State<MyStoryHistoryScreen>{
  final _service=StoryService(); late Future<List<Map<String,dynamic>>> _future;
  @override void initState(){super.initState();_future=_service.getMyStoryHistory();}
  Future<void> _reload()async{final f=_service.getMyStoryHistory();setState(()=>_future=f);try{await f;}catch(_){}}
  Future<void> _edit(Map<String,dynamic> story)async{
    final caption=TextEditingController(text:(story['caption']??'').toString());
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('تعديل القصة'),content:TextField(controller:caption,maxLength:300,decoration:const InputDecoration(labelText:'النص أو الوصف')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('حفظ'))]));
    if(ok!=true){caption.dispose();return;}
    try{await _service.updateStory(storyId:story['id'].toString(),caption:caption.text);await _reload();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر تعديل القصة: '+e.toString())));}caption.dispose();
  }
  Future<void> _republish(Map<String,dynamic> story)async{
    try{await _service.republishStory(story['id'].toString(),durationMinutes:60);await _reload();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر إعادة نشر القصة: '+e.toString())));}
  }
  Future<void> _delete(Map<String,dynamic> story)async{
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('حذف القصة'),content:const Text('هل تريد حذف القصة نهائيًا؟'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('حذف'))]));
    if(ok!=true)return;try{await _service.deleteStory(story['id'].toString());await _reload();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر حذف القصة: '+e.toString())));}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('سجل القصص وإدارتها'),backgroundColor:purple,foregroundColor:Colors.white,actions:[IconButton(onPressed:_reload,icon:const Icon(Icons.refresh))]),body:FutureBuilder<List<Map<String,dynamic>>>(future:_future,builder:(context,s){
    if(s.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
    if(s.hasError)return Center(child:Text('تعذر تحميل سجل القصص: '+s.error.toString()));
    final rows=s.data??[];if(rows.isEmpty)return const Center(child:Text('لا توجد قصص محفوظة.'));
    return ListView.builder(itemCount:rows.length,padding:const EdgeInsets.all(12),itemBuilder:(context,i){final story=rows[i];final expired=DateTime.tryParse((story['expires_at']??'').toString())?.isBefore(DateTime.now())??true;return Card(child:ListTile(title:Text((story['caption']??story['media_type']??'قصة').toString()),subtitle:Text(expired?'منتهية — محفوظة في السجل':'نشطة'),trailing:Wrap(spacing:0,children:[IconButton(onPressed:()=>_edit(story),icon:const Icon(Icons.edit_outlined)),IconButton(onPressed:()=>_republish(story),icon:const Icon(Icons.replay,color:purple)),IconButton(onPressed:()=>_delete(story),icon:const Icon(Icons.delete_outline,color:Colors.red))])));});
  }));
}

class StoryRepliesScreen extends StatefulWidget {
  const StoryRepliesScreen({super.key});

  @override
  State<StoryRepliesScreen> createState() => _StoryRepliesScreenState();
}

class _StoryRepliesScreenState extends State<StoryRepliesScreen> {
  final StoryService _service = StoryService();
  List<Map<String, dynamic>> _messages = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final messages = await _service.getMyReplies();
      if (!mounted) return;
      setState(() => _messages = messages);
    } catch (e) {
      if (!mounted) return;
      setState(() { _messages = []; _error = 'تعذر تحميل الرسائل. تأكد من تسجيل الدخول: $e'; });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final userId = database?.auth.currentUser?.id;
    if (_loading) return const Center(child: CircularProgressIndicator(color: purple));
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(silsilaText(silsilaText('رسائل القصص')), style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: purple)),
          if (_error != null) Padding(padding: const EdgeInsets.all(16), child: Text(_error!, textAlign: TextAlign.center)),
          if (_messages.isEmpty && _error == null)
            Padding(padding: EdgeInsets.all(24), child: Text(silsilaText(silsilaText('لا توجد رسائل حتى الآن.')), textAlign: TextAlign.center)),
          ..._messages.map((message) {
            final incoming = message['recipient_id']?.toString() == userId;
            final created = DateTime.tryParse((message['created_at'] ?? '').toString());
            return Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: (incoming ? orange : purple).withValues(alpha: .12),
                  child: Icon(incoming ? Icons.mark_email_unread_outlined : Icons.send_outlined, color: incoming ? orange : purple),
                ),
                title: Text(incoming ? 'رسالة واردة' : 'رسالتك المرسلة', style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text((message['body'] ?? '').toString()),
                isThreeLine: true,
                trailing: Text(created == null ? '' : created.toLocal().toString().substring(0, 16), style: const TextStyle(fontSize: 10)),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class StoryVideoPlayer extends StatefulWidget {
  const StoryVideoPlayer({super.key, required this.url});
  final String url;

  @override
  State<StoryVideoPlayer> createState() => _StoryVideoPlayerState();
}

class _StoryVideoPlayerState extends State<StoryVideoPlayer> {
  late final VideoPlayerController _controller;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url))
      ..initialize().then((_) {
        if (mounted) setState(() {});
      }).catchError((_) {
        if (mounted) setState(() => _failed = true);
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return const SizedBox(height: 170, child: Center(child: Icon(Icons.video_file_outlined, size: 48, color: purple)));
    }
    if (!_controller.value.isInitialized) {
      return const SizedBox(height: 170, child: Center(child: CircularProgressIndicator(color: purple)));
    }
    return AspectRatio(
      aspectRatio: _controller.value.aspectRatio > 0 ? _controller.value.aspectRatio : 16 / 9,
      child: Stack(
        alignment: Alignment.center,
        children: [
          VideoPlayer(_controller),
          IconButton.filled(
            style: IconButton.styleFrom(backgroundColor: Colors.black54, foregroundColor: Colors.white),
            iconSize: 42,
            onPressed: () => setState(() {
              if (_controller.value.isPlaying) {
                _controller.pause();
              } else {
                _controller.play();
              }
            }),
            icon: Icon(_controller.value.isPlaying ? Icons.pause_circle_filled : Icons.play_circle_fill),
          ),
        ],
      ),
    );
  }
}

class OffersScreen extends StatefulWidget {
  const OffersScreen({super.key, required this.activityType, required this.canManage, this.availableProducts = const <Product>[]});
  final String activityType;
  final bool canManage;
  final List<Product> availableProducts;

  @override
  State<OffersScreen> createState() => _OffersScreenState();
}

class _OffersScreenState extends State<OffersScreen> {
  final service = OfferService();
  final supplierService = SupplierOfferService();
  final Set<String> selectedProductIds = <String>{};
  final Map<String, TextEditingController> offerPrices = <String, TextEditingController>{};
  final Map<String, TextEditingController> minimumQuantities = <String, TextEditingController>{};
  final Map<int, Future<List<Map<String, dynamic>>>> _offerItemsCache = {};

  @override
  void dispose() {
    for (final controller in offerPrices.values) {
      controller.dispose();
    }
    for (final controller in minimumQuantities.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<String> _uploadSupplierOfferImage(XFile file) async {
    final client = database;
    final user = client?.auth.currentUser;
    if (client == null || user == null) throw StateError('سجّل الدخول أولًا لإرفاق صورة العرض.');
    final extension = file.name.contains('.') ? file.name.split('.').last.toLowerCase() : 'jpg';
    const allowed = {'jpg', 'jpeg', 'png', 'webp'};
    if (!allowed.contains(extension)) throw ArgumentError('صيغة الصورة يجب أن تكون JPG أو PNG أو WEBP.');
    final path = '${user.id}/${DateTime.now().millisecondsSinceEpoch}.$extension';
    final mime = extension == 'png' ? 'image/png' : extension == 'webp' ? 'image/webp' : 'image/jpeg';
    final bytes = await file.readAsBytes();
    if (bytes.length > 5 * 1024 * 1024) throw ArgumentError('حجم صورة العرض يجب ألا يتجاوز 5 ميجابايت.');
    await client.storage.from('supplier-offers').uploadBinary(path, bytes,
      fileOptions: FileOptions(contentType: mime, upsert: false));
    return client.storage.from('supplier-offers').getPublicUrl(path);
  }

  Future<void> createOffer() async {
    selectedProductIds.clear();
    for (final controller in offerPrices.values) { controller.dispose(); }
    offerPrices.clear();
    for (final controller in minimumQuantities.values) { controller.dispose(); }
    minimumQuantities.clear();
    final title = TextEditingController();
    final description = TextEditingController();
    final discount = TextEditingController();
    final imagePicker = ImagePicker();
    XFile? selectedImage;
    bool showProducts = true;
    final selectedGeoIds = <String>{};
    final selectedCustomerTypes = <String>{};
    final allowedCustomerTypes = <String>{};
    String magazineColor = '#FFA015';
    int durationDays = 7;
    DateTime scheduledStart = DateTime.now().add(const Duration(hours: 1));
    bool scheduleLater = false;
    final db = database;
    final userId = db?.auth.currentUser?.id ?? '';
    // Keep legacy supplier listings, then add the supplier's own ERP items.
    // ERP item IDs are stored in offer_items.erp_item_id, never in the
    // unrelated public.products foreign key.
    final offerableProducts = widget.availableProducts
        .where((product) => product.id != null && product.supplierId == userId)
        .toList();
    final erpItemIdByCartKey = <String,String>{};
    final offerItemCategoryByCartKey = <String,String>{};
    final offerItemCategories = <Map<String,dynamic>>[];
    var activityCode = widget.activityType.trim();
    if (db != null && userId.isNotEmpty) {
      try {
        String? companyId;
        try {
          final member = await db.from('erp_company_members')
              .select('company_id').eq('user_id', userId).eq('is_active', true)
              .limit(1).maybeSingle();
          companyId = member?['company_id']?.toString();
        } catch (_) {}
        if (companyId == null || companyId.isEmpty) {
          try {
            final erpUser = await db.from('erp_users')
                .select('company_id').eq('auth_user_id', userId).eq('is_active', true)
                .limit(1).maybeSingle();
            companyId = erpUser?['company_id']?.toString();
          } catch (_) {}
        }
        if (companyId != null && companyId.isNotEmpty) {
          try {
            final activityRow = await db.from('activity_types')
                .select('code').eq('name', widget.activityType).eq('is_active', true).maybeSingle();
            final resolvedCode = (activityRow?['code'] ?? '').toString().trim();
            if (resolvedCode.isNotEmpty) activityCode = resolvedCode;
          } catch (_) {}
          final categoryResult = await db.from('erp_item_categories')
              .select('id,parent_id,category_name,category_code,activity_code')
              .eq('company_id', companyId).eq('is_active', true).eq('show_in_app', true)
              .order('category_code').limit(3000);
          final categories = categoryResult.whereType<Map>()
              .map((row) => Map<String,dynamic>.from(row)).toList();
          offerItemCategories.addAll(categories);
          final categoriesById = <String,Map<String,dynamic>>{
            for (final row in categories) (row['id'] ?? '').toString(): row,
          };
          final allowedItemCategoryIds = categories.where((row) {
            final code = (row['activity_code'] ?? '').toString().trim();
            return code.isEmpty || activityCode.isEmpty || code == activityCode;
          }).map((row)=>(row['id']??'').toString()).toSet();
          const pageSize = 500;
          var offset = 0;
          while (true) {
            final page = await db.from('erp_items')
                .select('id,category_id,brand_name,item_code,item_name,base_unit,sale_price,image_url,image_data,image_mime_type')
                .eq('company_id', companyId).eq('is_active', true).eq('show_in_app', true)
                .order('item_code').range(offset, offset + pageSize - 1);
            for (final raw in page.whereType<Map>()) {
              final item = Map<String,dynamic>.from(raw);
              final categoryId = (item['category_id'] ?? '').toString();
              final category = categoriesById[categoryId];
              if (category == null || !allowedItemCategoryIds.contains(categoryId)) continue;
              final path = <Map<String,dynamic>>[];
              Map<String,dynamic>? current = category;
              final seen = <String>{};
              while (current != null && path.length < 6) {
                final currentId = (current['id'] ?? '').toString();
                if (!seen.add(currentId)) break;
                path.insert(0, current);
                final parentId = (current['parent_id'] ?? '').toString();
                current = parentId.isEmpty ? null : categoriesById[parentId];
              }
              final rootName = (path.isEmpty ? category['category_name'] : path.first['category_name']).toString();
              final subcategoryName = path.length > 1 ? (path[1]['category_name'] ?? '').toString() : '';
              final itemId = (item['id'] ?? '').toString();
              if (itemId.isEmpty) continue;
              final product = Product(
                (item['item_name'] ?? '').toString(),
                rootName,
                (item['sale_price'] as num?)?.toDouble() ?? 0,
                (item['base_unit'] ?? 'وحدة').toString(),
                Icons.inventory_2_outlined,
                id: 'erp:$itemId',
                supplierId: userId,
                minQuantity: 1,
                imageUrl: (item['image_url'] ?? '').toString().trim().isEmpty ? null : item['image_url'].toString(),
                imageBytes: _decodeDatabaseBytea(item['image_data']),
                subcategory: subcategoryName.isEmpty ? null : subcategoryName,
                brand: (item['brand_name'] ?? '').toString(),
              );
              offerableProducts.add(product);
              erpItemIdByCartKey[product.cartKey] = itemId;
              offerItemCategoryByCartKey[product.cartKey] = categoryId;
            }
            if (page.length < pageSize) break;
            offset += pageSize;
          }
          final retainedCategoryIds = <String>{};
          for (final categoryId in offerItemCategoryByCartKey.values) {
            Map<String,dynamic>? current = categoriesById[categoryId];
            final visited = <String>{};
            while (current != null) {
              final currentId = (current['id'] ?? '').toString();
              if (!visited.add(currentId)) break;
              retainedCategoryIds.add(currentId);
              final parentId = (current['parent_id'] ?? '').toString();
              current = parentId.isEmpty || parentId == 'null' ? null : categoriesById[parentId];
            }
          }
          offerItemCategories.removeWhere((row)=>
            !retainedCategoryIds.contains((row['id']??'').toString()));
        }
      } catch (_) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تحميل أصناف ERP الخاصة بالمورد. راجع صلاحية الشركة وإتاحة الأصناف للتطبيق.')),
        );
      }
    }
    List<Map<String,dynamic>> geoRows = [];
    List<Map<String,dynamic>> countRows = [];
    List<Map<String,dynamic>> categoryRows = [];
    if (db != null) {
      try {
        final activityRow = await db.from('activity_types')
            .select('code').eq('name', widget.activityType).maybeSingle();
        if (activityRow != null && (activityRow['code'] ?? '').toString().isNotEmpty) {
          activityCode = activityRow['code'].toString();
        }
        final geoPages = <Map<String,dynamic>>[];
        var geoOffset = 0;
        while (true) {
          final page = await db.rpc('get_offer_geo_tree', params: {
            'p_offset': geoOffset,
            'p_limit': 1000,
          });
          final pageRows = (page as List).whereType<Map>()
              .map((e) => Map<String,dynamic>.from(e)).toList();
          geoPages.addAll(pageRows);
          if (pageRows.length < 1000) break;
          geoOffset += 1000;
        }
        final values = await Future.wait<dynamic>([
          db.rpc('get_offer_geo_customer_counts'),
          db.rpc('get_activity_customer_categories', params: {'p_activity_type': activityCode}),
        ]);
        geoRows = geoPages;
        countRows = (values[0] as List).whereType<Map>().map((e) => Map<String,dynamic>.from(e)).toList();
        categoryRows = (values[1] as List).whereType<Map>().map((e) => Map<String,dynamic>.from(e)).toList();
        if (userId.isNotEmpty && activityCode.isNotEmpty) {
          final settings = await db.from('supplier_offer_customer_categories')
              .select('customer_category,is_active')
              .eq('supplier_id', userId).eq('activity_type', activityCode);
          allowedCustomerTypes.addAll((settings as List).whereType<Map>()
              .where((e) => e['is_active'] == true)
              .map((e) => (e['customer_category'] ?? '').toString()).where((e) => e.isNotEmpty));
        }
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تحميل بيانات الاستهداف: $e')));
      }
    }
    final geoById = <String,Map<String,dynamic>>{
      for (final row in geoRows) (row['id'] ?? '').toString(): row,
    };
    final childrenByParent = <String,List<Map<String,dynamic>>>{};
    for (final row in geoRows) {
      childrenByParent.putIfAbsent((row['parent_id'] ?? '').toString(), () => []).add(row);
    }
    Set<String> descendants(String id) {
      final result = <String>{id};
      for (final child in childrenByParent[id] ?? const <Map<String,dynamic>>[]) {
        result.addAll(descendants((child['id'] ?? '').toString()));
      }
      return result;
    }
    Map<String,String> pathOf(Map<String,dynamic> row) {
      final path = <String,String>{};
      Map<String,dynamic>? current = row;
      while (current != null) {
        path[(current['level'] ?? '').toString()] = (current['name_ar'] ?? '').toString();
        final parent = (current['parent_id'] ?? '').toString();
        current = parent.isEmpty ? null : geoById[parent];
      }
      return path;
    }
    final countsByGovernorate = <String,int>{};
    final countsByDistrict = <String,int>{};
    final countsByArea = <String,int>{};
    for (final row in countRows) {
      final governorate = (row['governorate'] ?? '').toString();
      final district = (row['district'] ?? '').toString();
      final area = (row['area'] ?? '').toString();
      final count = (row['customer_count'] as num?)?.toInt() ?? 0;
      if (governorate.isEmpty) continue;
      countsByGovernorate.update(governorate, (value) => value + count, ifAbsent: () => count);
      if (district.isNotEmpty) {
        final key = '${governorate}::${district}';
        countsByDistrict.update(key, (value) => value + count, ifAbsent: () => count);
        if (area.isNotEmpty) {
          final areaKey = '${governorate}::${district}::${area}';
          countsByArea.update(areaKey, (value) => value + count, ifAbsent: () => count);
        }
      }
    }
    int countFor(Map<String,dynamic> row) {
      final path = pathOf(row);
      final level = (row['level'] ?? '').toString();
      final governorate = path['governorate'] ?? '';
      final district = path['district'] ?? '';
      final area = path['area'] ?? '';
      if (level == 'governorate') return countsByGovernorate[governorate] ?? 0;
      if (level == 'district') return countsByDistrict['${governorate}::${district}'] ?? 0;
      return countsByArea['${governorate}::${district}::${area}'] ?? 0;
    }
    Widget geoNode(Map<String,dynamic> row, void Function(void Function()) refresh) {
      final id = (row['id'] ?? '').toString();
      final children = childrenByParent[id] ?? const <Map<String,dynamic>>[];
      return ExpansionTile(
        key: PageStorageKey<String>('offer-geo-$id'),
        tilePadding: const EdgeInsetsDirectional.only(start: 4, end: 8),
        leading: Checkbox(
          shape: const CircleBorder(),
          value: selectedGeoIds.contains(id),
          onChanged: (value) => refresh(() {
            final ids = descendants(id);
            if (value == true) { selectedGeoIds.addAll(ids); } else { selectedGeoIds.removeAll(ids); }
          }),
        ),
        title: Row(children: [
          Expanded(child: Text((row['name_ar'] ?? '').toString(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
          Text(countFor(row).toString(), style: const TextStyle(fontSize: 11, color: purple, fontWeight: FontWeight.w700)),
        ]),
        children: children.map((child) => geoNode(child, refresh)).toList(),
      );
    }
    Future<void> manageAllowedCategories(void Function(void Function()) refresh) async {
      if (db == null || userId.isEmpty || activityCode.isEmpty) return;
      final draft = Set<String>.from(allowedCustomerTypes);
      final names = categoryRows.map((r) => (r['customer_category'] ?? '').toString())
          .where((e) => e.isNotEmpty).toSet().toList()..sort();
      if (names.isEmpty) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('أضف فئات العملاء أولًا من بيانات أساسية > عملاء النشاطات.')));
        return;
      }
      final saved = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(builder: (ctx, setSettings) => AlertDialog(
          title: const Text('إعدادات فئات العملاء المسموحة للمورد'),
          content: SizedBox(width: 420, child: SingleChildScrollView(child: Theme(
            data: Theme.of(ctx).copyWith(checkboxTheme: CheckboxThemeData(shape: const CircleBorder())),
            child: Column(
            mainAxisSize: MainAxisSize.min,
            children: names.map((name) => CheckboxListTile(
              dense: true,
              value: draft.contains(name),
              title: Text(name),
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: (value) => setSettings(() {
                if (value == true) { draft.add(name); } else { draft.remove(name); }
              }),
            )).toList(),
          )))),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ الإعدادات')),
          ],
        )),
      );
      if (saved != true) return;
      try {
        for (final name in names) {
          await db.from('supplier_offer_customer_categories').upsert({
            'supplier_id': userId,
            'activity_type': activityCode,
            'customer_category': name,
            'is_active': draft.contains(name),
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          }, onConflict: 'supplier_id,activity_type,customer_category');
        }
        refresh(() {
          allowedCustomerTypes..clear()..addAll(draft);
          selectedCustomerTypes.removeWhere((e) => !allowedCustomerTypes.contains(e));
        });
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حفظ إعدادات المورد: $e')));
      }
    }

    String productSearch = '';

    // Category/brand "select all" must be saveable even when item rows were
    // never expanded, so seed every product's default price and minimum.
    for (final product in offerableProducts) {
      offerPrices.putIfAbsent(product.cartKey,
          () => TextEditingController(text: product.price.toStringAsFixed(2)));
      minimumQuantities.putIfAbsent(product.cartKey,
          () => TextEditingController(text: product.minQuantity.toString()));
    }

    List<Map<String,dynamic>> offerCategoryChildren(String parentId) =>
        offerItemCategories.where((row) => (row['parent_id'] ?? '').toString() == parentId).toList();

    List<Product> offerProductsForCategory(String categoryId) =>
        offerableProducts.where((product) => offerItemCategoryByCartKey[product.cartKey] == categoryId).toList();

    List<Product> offerDescendantProducts(String categoryId, [Set<String>? visited]) {
      final seen = visited ?? <String>{};
      if (!seen.add(categoryId)) return <Product>[];
      final result = <Product>[]..addAll(offerProductsForCategory(categoryId));
      for (final child in offerCategoryChildren(categoryId)) {
        result.addAll(offerDescendantProducts((child['id'] ?? '').toString(), seen));
      }
      return result;
    }

    Map<String,List<Product>> offerBrandGroups(List<Product> items) {
      final groups = <String,List<Product>>{};
      for (final product in items) {
        final label = (product.brand ?? '').trim().isEmpty ? 'بدون ماركة' : product.brand!.trim();
        (groups[label] ??= <Product>[]).add(product);
      }
      final keys = groups.keys.toList()
        ..sort((a,b) => a == 'بدون ماركة' ? 1 : b == 'بدون ماركة' ? -1 : a.compareTo(b));
      return {for (final key in keys) key: groups[key]!};
    }

    Widget offerProductNode(Product product, void Function(void Function()) refresh) {
      final key = product.cartKey;
      offerPrices.putIfAbsent(key, () => TextEditingController(text: product.price.toStringAsFixed(2)));
      minimumQuantities.putIfAbsent(key, () => TextEditingController(text: product.minQuantity.toString()));
      final price = double.tryParse(offerPrices[key]!.text) ?? product.price;
      final difference = product.price - price;
      final productPath = [(product.subcategory ?? '').trim(), (product.brand ?? '').trim()]
          .where((value) => value.isNotEmpty).join(' • ');
      return Container(
        margin: const EdgeInsetsDirectional.only(start:18,bottom:7),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color:Colors.white,border:Border.all(color:purple.withValues(alpha:.12)),borderRadius:BorderRadius.circular(10)),
        child: Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Row(children:[
            Checkbox(shape:const CircleBorder(),value:selectedProductIds.contains(key),onChanged:(value)=>refresh(() {
              if(value==true){selectedProductIds.add(key);}else{selectedProductIds.remove(key);}
            })),
            SizedBox(width:38,height:38,child:product.imageBytes!=null
              ? ClipRRect(borderRadius:BorderRadius.circular(7),child:Image.memory(product.imageBytes!,fit:BoxFit.cover))
              : product.imageUrl!=null
                ? ClipRRect(borderRadius:BorderRadius.circular(7),child:Image.network(product.imageUrl!,fit:BoxFit.cover,errorBuilder:(_,__,___)=>Icon(product.icon,color:purple)))
                : Icon(product.icon,color:purple)),
            const SizedBox(width:7),
            Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(product.name,style:const TextStyle(fontWeight:FontWeight.w700,fontSize:12)),
              if(productPath.isNotEmpty) Text(productPath,style:const TextStyle(fontSize:10,color:Colors.black54)),
            ])),
          ]),
          Wrap(spacing:8,runSpacing:6,crossAxisAlignment:WrapCrossAlignment.center,children:[
            SizedBox(width:132,child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              const Text('السعر الحالي عند المورد',style:TextStyle(fontSize:10,color:Colors.black54)),
              Text('${product.price.toStringAsFixed(2)} ج.م',style:const TextStyle(fontSize:12,fontWeight:FontWeight.w700)),
            ])),
            SizedBox(width:142,child:TextField(controller:offerPrices[key],keyboardType:const TextInputType.numberWithOptions(decimal:true),onChanged:(_)=>refresh((){}),decoration:const InputDecoration(isDense:true,labelText:'سعر العرض',suffixText:'ج.م'))),
            SizedBox(width:132,child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              const Text('معاينة الفرق',style:TextStyle(fontSize:10,color:Colors.black54)),
              Text('${difference>=0?'توفير':'زيادة'} ${difference.abs().toStringAsFixed(2)} ج.م',style:TextStyle(fontSize:11,color:difference>=0?Colors.green.shade700:Colors.red.shade700,fontWeight:FontWeight.w800)),
            ])),
            SizedBox(width:132,child:TextField(controller:minimumQuantities[key],keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(isDense:true,labelText:'أقل كمية'))),
          ]),
        ]),
      );
    }

    Widget offerBrandNode(String categoryId, String brand, List<Product> items, void Function(void Function()) refresh) {
      final selectedCount = items.where((product)=>selectedProductIds.contains(product.cartKey)).length;
      return ExpansionTile(
        key:PageStorageKey<String>('offer-brand-$categoryId-$brand'),
        leading:Checkbox(shape:const CircleBorder(),tristate:true,value:selectedCount==0?false:selectedCount==items.length?true:null,onChanged:(value)=>refresh(() {
          if(value==true){selectedProductIds.addAll(items.map((product)=>product.cartKey));}
          else{selectedProductIds.removeAll(items.map((product)=>product.cartKey));}
        })),
        title:Text('$brand (${items.length})',style:const TextStyle(fontWeight:FontWeight.w800,color:Color(0xFFFF27C3))),
        children:items.map((product)=>offerProductNode(product,refresh)).toList(),
      );
    }

    bool matchesOfferProduct(Product product) {
      final query = productSearch.trim().toLowerCase();
      if (query.isEmpty) return true;
      final searchable = [
        product.name,
        product.category,
        product.subcategory ?? '',
        product.brand ?? '',
      ].join(' ').toLowerCase();
      return searchable.contains(query);
    }

    Widget offerCategoryNode(Map<String,dynamic> category, int depth, void Function(void Function()) refresh) {
      final id=(category['id']??'').toString();
      final products=offerDescendantProducts(id).where(matchesOfferProduct).toList();
      if (products.isEmpty) return const SizedBox.shrink();
      final selectedCount=products.where((product)=>selectedProductIds.contains(product.cartKey)).length;
      final directGroups=offerBrandGroups(offerProductsForCategory(id).where(matchesOfferProduct).toList());
      final children=offerCategoryChildren(id)
          .where((child)=>offerDescendantProducts((child['id']??'').toString()).any(matchesOfferProduct))
          .toList();
      return Padding(
        padding:EdgeInsetsDirectional.only(start:depth*13.0),
        child:ExpansionTile(
          key:PageStorageKey<String>('offer-category-$id'),
          leading:Checkbox(shape:const CircleBorder(),tristate:true,value:selectedCount==0?false:selectedCount==products.length?true:null,onChanged:(value)=>refresh(() {
            if(value==true){selectedProductIds.addAll(products.map((product)=>product.cartKey));}
            else{selectedProductIds.removeAll(products.map((product)=>product.cartKey));}
          })),
          title:Text('${(category['category_name']??'').toString()} (${products.length})',style:TextStyle(fontWeight:FontWeight.w900,color:depth==0?purple:orange)),
          children:[
            ...directGroups.entries.map((entry)=>offerBrandNode(id,entry.key,entry.value,refresh)),
            ...children.map((child)=>offerCategoryNode(child,depth+1,refresh)),
          ],
        ),
      );
    }

    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
        title: const Text('إنشاء عرض جديد'),
        content: StatefulBuilder(builder: (context, refresh) {
          final legacyGroups = <String,List<Product>>{};
          for (final product in offerableProducts.where((product)=>
              !erpItemIdByCartKey.containsKey(product.cartKey) && matchesOfferProduct(product))) {
            legacyGroups.putIfAbsent(product.category, () => []).add(product);
          }
          final rootOfferCategories = offerItemCategories
              .where((row) { final parentId=(row['parent_id']??'').toString(); return parentId.isEmpty || !offerItemCategories.any((candidate)=>(candidate['id']??'').toString()==parentId); })
              .where((row)=>offerDescendantProducts((row['id']??'').toString()).isNotEmpty)
              .toList();
          final categoryGroups = <String,List<String>>{};
          for (final row in categoryRows) {
            final activityName = (row['activity_name'] ?? activityCode).toString();
            final name = (row['customer_category'] ?? '').toString();
            if (name.isNotEmpty) categoryGroups.putIfAbsent(activityName, () => []).add(name);
          }
          return SizedBox(width: 560, child: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: title, decoration: const InputDecoration(labelText: 'عنوان العرض / المجلة')),
              TextField(controller: description, maxLines: 3, decoration: const InputDecoration(labelText: 'تفاصيل العرض')),
              TextField(controller: discount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'نسبة الخصم (اختياري)')),
              Align(alignment: Alignment.centerRight, child: OutlinedButton.icon(
                onPressed: () => refresh(() => showProducts = !showProducts),
                icon: const Icon(Icons.account_tree_outlined, size: 18),
                label: Text(showProducts ? 'إخفاء الأصناف (${selectedProductIds.length})' : 'اختيار الأصناف (${selectedProductIds.length})'),
              )),
              if (showProducts && offerableProducts.isEmpty)
                const Padding(padding: EdgeInsets.all(10), child: Text('لا توجد أصناف نشطة ومتاحة للتطبيق في كتالوج المورد الحالي. راجع فئات الأصناف وإعداد «إظهار في التطبيق».')),
              if (showProducts) ...[
                TextField(
                  onChanged: (value) => refresh(() => productSearch = value),
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(Icons.search_rounded, color: purple, size: 20),
                    hintText: 'ابحث باسم الصنف أو الفئة أو الماركة',
                    suffixIcon: productSearch.isEmpty ? null : IconButton(
                      tooltip: 'مسح البحث',
                      onPressed: () => refresh(() => productSearch = ''),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                    filled: true,
                    fillColor: const Color(0xFFF7F3FB),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 7),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                  decoration: BoxDecoration(
                    color: purple.withValues(alpha: .07),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: purple.withValues(alpha: .12)),
                  ),
                  child: Row(children: [
                    const Icon(Icons.check_circle_outline_rounded, color: purple, size: 17),
                    const SizedBox(width: 6),
                    Expanded(child: Text('تم اختيار ${selectedProductIds.length} صنف', style: const TextStyle(color: purple, fontSize: 12, fontWeight: FontWeight.w800))),
                    if (productSearch.isNotEmpty)
                      Text('نتائج البحث: ${offerableProducts.where(matchesOfferProduct).length}', style: const TextStyle(fontSize: 11, color: Colors.black54)),
                  ]),
                ),
                const SizedBox(height: 5),
                Row(children: [
                  const Expanded(child: Text('اختر الفئة ثم الماركة أو الصنف', style: TextStyle(fontWeight: FontWeight.w800))),
                  TextButton(onPressed: () => refresh(() {
                    if (selectedProductIds.length == offerableProducts.length) {
                      selectedProductIds.clear();
                    } else {
                      selectedProductIds..clear()..addAll(offerableProducts.map((p) => p.cartKey));
                    }
                  }), child: const Text('تحديد / إلغاء الكل')),
                ]),
                Theme(data: Theme.of(context).copyWith(checkboxTheme: CheckboxThemeData(shape: const CircleBorder())),
                  child: Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                    if(rootOfferCategories.isNotEmpty)
                      ...rootOfferCategories.map((category)=>offerCategoryNode(category,0,refresh)),
                    ...legacyGroups.entries.map((group) {
                      final selectedCount=group.value.where((product)=>selectedProductIds.contains(product.cartKey)).length;
                      return ExpansionTile(
                        leading:Checkbox(shape:const CircleBorder(),tristate:true,value:selectedCount==0?false:selectedCount==group.value.length?true:null,onChanged:(value)=>refresh(() {
                          if(value==true){selectedProductIds.addAll(group.value.map((product)=>product.cartKey));}
                          else{selectedProductIds.removeAll(group.value.map((product)=>product.cartKey));}
                        })),
                        title:Text('${group.key} (${group.value.length})',style:const TextStyle(fontWeight:FontWeight.w800)),
                        children:group.value.map((product)=>offerProductNode(product,refresh)).toList(),
                      );
                    }),
                  ])),
              ],
              Row(children: [
                const Expanded(child: Text('صورة العرض', style: TextStyle(fontWeight: FontWeight.w700))),
                if (selectedImage != null) Expanded(child: Text(selectedImage!.name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.end)),
              ]),
              Row(children: [
                Expanded(child: OutlinedButton.icon(
                  onPressed: () async {
                    final file = await imagePicker.pickImage(source: ImageSource.gallery, imageQuality: 86, maxWidth: 1800);
                    if (file != null) refresh(() => selectedImage = file);
                  },
                  icon: const Icon(Icons.photo_library_outlined, size: 17),
                  label: const Text('اختيار من الجهاز'),
                )),
                const SizedBox(width: 8),
                Expanded(child: OutlinedButton.icon(
                  onPressed: () async {
                    final file = await imagePicker.pickImage(source: ImageSource.camera, imageQuality: 86, maxWidth: 1800);
                    if (file != null) refresh(() => selectedImage = file);
                  },
                  icon: const Icon(Icons.camera_alt_outlined, size: 17),
                  label: const Text('استيراد كاميرا'),
                )),
              ]),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text('استهداف مناطق (${selectedGeoIds.length})'),
                children: geoRows.isEmpty
                  ? [const Padding(padding: EdgeInsets.all(10), child: Text('لا تتوفر شجرة جغرافية في قاعدة البيانات.'))]
                  : geoRows.where((r) => (r['level'] ?? '').toString() == 'governorate').map((r) => geoNode(r, refresh)).toList(),
              ),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Row(children: [
                  const Expanded(child: Text('فئات العملاء المسموحة لهذا المورد')),
                  IconButton(tooltip: 'إعدادات المورد', onPressed: () => manageAllowedCategories(refresh),
                    icon: const Icon(Icons.settings_outlined, color: purple)),
                ]),
                children: [
                  if (categoryGroups.isEmpty)
                    const Padding(padding: EdgeInsets.all(10), child: Text('لا توجد فئات معرفة لهذا النشاط. أضفها من بيانات أساسية > عملاء النشاطات.'))
                  else Theme(
                    data: Theme.of(context).copyWith(checkboxTheme: CheckboxThemeData(shape: const CircleBorder())),
                    child: Column(children: categoryGroups.entries.map((group) => ExpansionTile(
                    tilePadding: const EdgeInsetsDirectional.only(start: 8, end: 8),
                    title: Text(group.key, style: const TextStyle(fontWeight: FontWeight.w700)),
                    children: group.value.toSet().map((name) => CheckboxListTile(
                      dense: true,
                      value: selectedCustomerTypes.contains(name),
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(name),
                      onChanged: allowedCustomerTypes.contains(name) ? (value) => refresh(() {
                        if (value == true) { selectedCustomerTypes.add(name); } else { selectedCustomerTypes.remove(name); }
                      }) : null,
                    )).toList(),
                  )).toList())),
                  if (allowedCustomerTypes.isEmpty)
                    const Padding(padding: EdgeInsets.all(8), child: Text('اضبط الفئات المسموحة من زر الإعدادات أولًا.')),
                ],
              ),
              DropdownButtonFormField<String>(
                value: magazineColor,
                decoration: const InputDecoration(labelText: 'لون مجلة العرض'),
                items: const [
                  DropdownMenuItem(value: '#FFA015', child: Text('برتقالي')),
                  DropdownMenuItem(value: '#3E007D', child: Text('بنفسجي')),
                  DropdownMenuItem(value: '#168A4A', child: Text('أخضر')),
                  DropdownMenuItem(value: '#E53935', child: Text('أحمر')),
                  DropdownMenuItem(value: '#1976D2', child: Text('أزرق')),
                ],
                onChanged: (value) => refresh(() => magazineColor = value ?? '#FFA015'),
              ),
              if (scheduleLater) ...[
                Row(children: [
                  Expanded(child: OutlinedButton.icon(
                    onPressed: () async {
                      final day = await showDatePicker(
                        context: context,
                        initialDate: scheduledStart.isBefore(DateTime.now()) ? DateTime.now() : scheduledStart,
                        firstDate: DateTime.now(),
                        lastDate: DateTime(2100),
                      );
                      if (day != null) refresh(() => scheduledStart = DateTime(
                        day.year, day.month, day.day, scheduledStart.hour, scheduledStart.minute));
                    },
                    icon: const Icon(Icons.calendar_today_outlined, size: 16),
                    label: Text('${scheduledStart.day.toString().padLeft(2,'0')}/${scheduledStart.month.toString().padLeft(2,'0')}/${scheduledStart.year}'),
                  )),
                  const SizedBox(width: 8),
                  Expanded(child: OutlinedButton.icon(
                    onPressed: () async {
                      final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(scheduledStart));
                      if (time != null) refresh(() => scheduledStart = DateTime(
                        scheduledStart.year, scheduledStart.month, scheduledStart.day, time.hour, time.minute));
                    },
                    icon: const Icon(Icons.access_time, size: 16),
                    label: Text(TimeOfDay.fromDateTime(scheduledStart).format(context)),
                  )),
                ]),
                const Align(alignment: Alignment.centerRight, child: Text('سيظهر العرض للعملاء تلقائيًا في الموعد المحدد.', style: TextStyle(fontSize: 11, color: Colors.black54))),
              ],
              DropdownButtonFormField<int>(
                value: durationDays,
                decoration: const InputDecoration(labelText: 'مدة العرض'),
                items: const [
                  DropdownMenuItem(value: 1, child: Text('يوم واحد')),
                  DropdownMenuItem(value: 7, child: Text('أسبوع')),
                  DropdownMenuItem(value: 14, child: Text('أسبوعان')),
                  DropdownMenuItem(value: 30, child: Text('شهر')),
                ],
                onChanged: (value) => refresh(() => durationDays = value ?? 7),
              ),
            ],
          )));
        }),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
          OutlinedButton.icon(
            onPressed: () async {
              final previewImageBytes = selectedImage == null ? null : await selectedImage!.readAsBytes();
              final previewItems = offerableProducts.where((p) => selectedProductIds.contains(p.cartKey)).toList();
              final preview = await showDialog<bool>(
                context: dialogContext,
                builder: (previewContext) => AlertDialog(
                  title: const Text('معاينة العرض قبل النشر'),
                  content: SizedBox(
                    width: 420,
                    child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text(title.text.trim().isEmpty ? 'مجلة عروض سلسلة' : title.text.trim(), style: const TextStyle(fontWeight: FontWeight.bold)),
                      if (description.text.trim().isNotEmpty) Text(description.text.trim()),
                      if (previewImageBytes != null) Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.memory(previewImageBytes, height: 130, fit: BoxFit.contain)),
                      ),
                      const Divider(),
                      Text('الأصناف المحددة: ${previewItems.length}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      ...previewItems.map((p) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Text('${p.name} — السعر الحالي ${p.price.toStringAsFixed(2)} ج.م — سعر العرض ${double.tryParse(offerPrices[p.cartKey]?.text ?? '')?.toStringAsFixed(2) ?? '—'} ج.م'),
                      )),
                      const Divider(),
                      Text('المناطق المستهدفة: ${selectedGeoIds.length}'),
                      Text('فئات العملاء: ${selectedCustomerTypes.join('، ')}'),
                      Text('موعد النشر: ${scheduleLater ? scheduledStart.toString().substring(0,16) : 'فورًا'}'),
                    ])),
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(previewContext, false), child: const Text('تعديل')),
                    FilledButton(onPressed: () => Navigator.pop(previewContext, true), child: const Text('حفظ ونشر')),
                  ],
                ),
              );
              if (preview == true) Navigator.pop(dialogContext, true);
            },
            icon: const Icon(Icons.visibility_outlined, size: 17),
            label: const Text('معاينة'),
          ),
          OutlinedButton.icon(
            onPressed: () => setDialogState(() => scheduleLater = !scheduleLater),
            icon: const Icon(Icons.schedule, size: 17),
            label: Text(scheduleLater ? 'إلغاء الجدولة' : 'جدولة'),
          ),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('حفظ ونشر')),
        ],
      )),
    );

    if (accepted == true) {
      try {
        if (title.text.trim().isEmpty) throw ArgumentError('أدخل عنوان العرض.');
        final discountValue = discount.text.trim().isEmpty ? null : double.tryParse(discount.text.trim());
        if (discount.text.trim().isNotEmpty && discountValue == null) throw ArgumentError('أدخل نسبة خصم صحيحة.');
        if (discountValue != null && (!discountValue.isFinite || discountValue <= 0 || discountValue > 100)) {
          throw ArgumentError('نسبة الخصم يجب أن تكون أكبر من صفر وحتى 100%.');
        }
        if (selectedCustomerTypes.isEmpty) throw ArgumentError('حدد فئات العملاء المستهدفة من الفئات المسموحة للمورد.');
        final startsAt = scheduleLater ? scheduledStart : DateTime.now();
        if (scheduleLater && !startsAt.isAfter(DateTime.now())) throw ArgumentError('موعد الجدولة يجب أن يكون في المستقبل.');
        final endsAt = startsAt.add(Duration(days: durationDays));
        final imageUrl = selectedImage == null ? null : await _uploadSupplierOfferImage(selectedImage!);
        final selectedGeoRows = geoRows.where((r) => selectedGeoIds.contains((r['id'] ?? '').toString())).toList();
        List<String> namesFor(String level) => selectedGeoRows.where((r) => (r['level'] ?? '').toString() == level)
            .map((r) => (r['name_ar'] ?? '').toString()).where((e) => e.isNotEmpty).toSet().toList();
        final geoIds = selectedGeoIds.toList();
        if (selectedProductIds.isEmpty) {
          throw ArgumentError('اختر صنفًا واحدًا على الأقل قبل نشر العرض.');
        }
        final items = <Map<String,dynamic>>[];
        for (final p in offerableProducts.where((product) => selectedProductIds.contains(product.cartKey))) {
          final price = double.tryParse(offerPrices[p.cartKey]?.text.trim() ?? '');
          if (price == null || !price.isFinite || price < 0) throw ArgumentError('سعر العرض غير صحيح للصنف ${p.name}');
          final minimum = double.tryParse(minimumQuantities[p.cartKey]?.text.trim() ?? '');
          if (minimum == null || !minimum.isFinite || minimum <= 0) throw ArgumentError('أقل كمية غير صحيحة للصنف ${p.name}');
          final erpItemId = erpItemIdByCartKey[p.cartKey];
          items.add({
            if (erpItemId != null) 'erp_item_id': erpItemId else 'product_id': p.id,
            'product_name': p.name,
            'original_price': p.price,
            'offer_price': price,
            'min_quantity': minimum,
          });
        }
        await supplierService.createOfferWithItems(
          title: title.text.trim(), items: items, description: description.text, startsAt: startsAt, endsAt: endsAt,
          imageUrl: imageUrl, activityType: widget.activityType, discountPercentage: discountValue,
          magazineColor: magazineColor, targetGovernorates: namesFor('governorate'),
          targetDistricts: namesFor('district'), targetAreas: namesFor('area'),
          targetCustomerTypes: selectedCustomerTypes.toList(), targetGeoIds: geoIds,
        );
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم حفظ العرض ${scheduleLater ? 'مجدولًا' : 'ونشره'} بنجاح. عدد الأصناف: ${selectedProductIds.length}')),
        );
        await loadOffers();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر نشر العرض: $e')));
      }
    }
    title.dispose();
    description.dispose();
    discount.dispose();
  }

  String _csvCell(Object? value) =>
      '"${(value ?? '').toString().replaceAll('"', '""')}"';

  Future<List<Map<String, dynamic>>> _offerItems(Map<String, dynamic> offer) async {
    final id = offer['id'];
    if (id is! num || database == null) return <Map<String, dynamic>>[];
    final rows = await database!.from('offer_items').select().eq('offer_id', id.toInt());
    return rows.whereType<Map>().map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<void> _exportOfferCsv(Map<String, dynamic> offer) async {
    try {
      final items = await _offerItems(offer);
      final rows = <List<Object?>>[
        ['عنوان العرض', 'الوصف', 'بداية العرض', 'نهاية العرض', 'الخصم', 'الصنف', 'السعر الأصلي', 'سعر العرض'],
      ];
      if (items.isEmpty) {
        rows.add([offer['title'], offer['description'], offer['start_at'], offer['ends_at'], offer['discount_percentage'], '', '', '']);
      } else {
        for (final item in items) {
          rows.add([offer['title'], offer['description'], offer['start_at'], offer['ends_at'], offer['discount_percentage'], item['product_name'], item['original_price'], item['offer_price']]);
        }
      }
      final csv = rows.map((row) => row.map(_csvCell).join(',')).join('\r\n');
      final bytes = Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(csv)]);
      final saved = await FilePicker.platform.saveFile(
        dialogTitle: 'تصدير بيانات العرض إلى Excel',
        fileName: 'silsila_offer_${offer['id']}.csv',
        type: FileType.custom,
        allowedExtensions: const ['csv'],
        bytes: bytes,
      );
      if (mounted && saved != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم تجهيز ملف CSV المتوافق مع Excel.')))));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تصدير Excel: $e')));
    }
  }

  Future<void> _exportOfferPdf(Map<String, dynamic> offer) async {
    try {
      final items = await _offerItems(offer);
      final fontData = await rootBundle.load('assets/fonts/Tajawal.ttf');
      final font = pw.Font.ttf(fontData);
      final doc = pw.Document();
      doc.addPage(pw.MultiPage(
        theme: pw.ThemeData.withFont(base: font, bold: font),
        build: (context) => [
          pw.Directionality(
            textDirection: pw.TextDirection.rtl,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(silsilaText(silsilaText('سلسلة Silsila - مجلة عروض')), style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 12),
                pw.Text('عنوان العرض: ${offer['title'] ?? ''}'),
                pw.Text('التفاصيل: ${offer['description'] ?? ''}'),
                pw.Text('بداية العرض: ${offer['start_at'] ?? ''}'),
                pw.Text('نهاية العرض: ${offer['ends_at'] ?? ''}'),
                pw.Text('الخصم: ${offer['discount_percentage'] ?? 0}%'),
                pw.SizedBox(height: 14),
                if (items.isNotEmpty)
                  pw.TableHelper.fromTextArray(
                    headers: ['الصنف', 'السعر الأصلي', 'سعر العرض', 'الخصم %'],
                    data: items.map((item) => [
                      item['product_name'] ?? '',
                      item['original_price'] ?? '',
                      item['offer_price'] ?? '',
                      item['discount_percentage'] ?? '',
                    ]).toList(),
                    headerStyle: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold),
                    cellStyle: pw.TextStyle(font: font),
                  ),
              ],
            ),
          ),
        ],
      ));
      await Printing.layoutPdf(onLayout: (_) async => doc.save());
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إنشاء PDF: $e')));
    }
  }

  Future<void> _deleteOffer(Map<String, dynamic> offer) async {
    final id = offer['id'];
    if (id is! num) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(silsilaText(silsilaText('حذف العرض'))),
        content: Text('هل تريد حذف العرض «${offer['title'] ?? ''}»؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(silsilaText(silsilaText('إلغاء')))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: Text(silsilaText(silsilaText('حذف'))),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await supplierService.deleteOffer(id.toInt());
      await loadOffers();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم حذف العرض.')))));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حذف العرض: $e')));
    }
  }

  Future<void> _editOffer(Map<String, dynamic> offer) async {
    final rawId = offer['id'];
    if (rawId is! num) return;
    final title = TextEditingController(text: (offer['title'] ?? '').toString());
    final description = TextEditingController(text: (offer['description'] ?? '').toString());
    final discount = TextEditingController(text: (offer['discount_percentage'] ?? offer['discount_percent'] ?? '').toString());
    final imageUrl = TextEditingController(text: (offer['image_url'] ?? '').toString());
    String listText(Object? value) => value is List ? value.map((e) => e.toString()).join(', ') : (value ?? '').toString();
    final governorates = TextEditingController(text: listText(offer['target_governorates']));
    final districts = TextEditingController(text: listText(offer['target_districts']));
    final areas = TextEditingController(text: listText(offer['target_areas']));
    final customerTypesController = TextEditingController(text: listText(offer['target_customer_types']));
    DateTime startsAt = DateTime.tryParse((offer['start_at'] ?? '').toString())?.toLocal() ?? DateTime.now();
    DateTime endsAt = DateTime.tryParse((offer['ends_at'] ?? offer['end_at'] ?? '').toString())?.toLocal() ?? DateTime.now().add(const Duration(days: 7));
    String magazineColor = (offer['magazine_color'] ?? '#FFA015').toString();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(silsilaText(silsilaText('تعديل العرض'))),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(controller: title, decoration: const InputDecoration(labelText: 'عنوان العرض')),
                TextField(controller: description, maxLines: 3, decoration: const InputDecoration(labelText: 'التفاصيل')),
                TextField(controller: discount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'نسبة الخصم')),
                TextField(controller: imageUrl, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'رابط صورة العرض')),
                DropdownButtonFormField<String>(
                  value: magazineColor,
                  decoration: const InputDecoration(labelText: 'لون مجلة العرض'),
                  items: [
                    DropdownMenuItem(value: '#FFA015', child: Text(silsilaText(silsilaText('برتقالي')))),
                    DropdownMenuItem(value: '#3E007D', child: Text(silsilaText(silsilaText('بنفسجي')))),
                    DropdownMenuItem(value: '#168A4A', child: Text(silsilaText(silsilaText('أخضر')))),
                    DropdownMenuItem(value: '#E53935', child: Text(silsilaText(silsilaText('أحمر')))),
                    DropdownMenuItem(value: '#1976D2', child: Text(silsilaText(silsilaText('أزرق')))),
                  ],
                  onChanged: (value) => setDialogState(() => magazineColor = value ?? '#FFA015'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(silsilaText(silsilaText('بداية العرض'))),
                  subtitle: Text('${startsAt.year}/${startsAt.month.toString().padLeft(2, '0')}/${startsAt.day.toString().padLeft(2, '0')}'),
                  trailing: const Icon(Icons.calendar_month, color: purple),
                  onTap: () async {
                    final value = await showDatePicker(context: context, initialDate: startsAt, firstDate: DateTime(2020), lastDate: DateTime(2100));
                    if (value != null) setDialogState(() => startsAt = DateTime(value.year, value.month, value.day, startsAt.hour, startsAt.minute));
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(silsilaText(silsilaText('نهاية العرض'))),
                  subtitle: Text('${endsAt.year}/${endsAt.month.toString().padLeft(2, '0')}/${endsAt.day.toString().padLeft(2, '0')}'),
                  trailing: const Icon(Icons.event_available, color: orange),
                  onTap: () async {
                    final value = await showDatePicker(context: context, initialDate: endsAt, firstDate: DateTime(2020), lastDate: DateTime(2100));
                    if (value != null) setDialogState(() => endsAt = DateTime(value.year, value.month, value.day, 23, 59));
                  },
                ),
                TextField(controller: governorates, decoration: const InputDecoration(labelText: 'المحافظات المستهدفة (افصل بينها بفاصلة)')),
                TextField(controller: districts, decoration: const InputDecoration(labelText: 'المراكز / الأحياء المستهدفة')),
                TextField(controller: areas, decoration: const InputDecoration(labelText: 'المناطق المستهدفة')),
                TextField(controller: customerTypesController, decoration: const InputDecoration(labelText: 'أنواع العملاء المستهدفة')),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(silsilaText(silsilaText('إلغاء')))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(silsilaText(silsilaText('حفظ التعديلات')))),
          ],
        ),
      ),
    );
    if (accepted != true) {
      title.dispose(); description.dispose(); discount.dispose(); imageUrl.dispose();
      governorates.dispose(); districts.dispose(); areas.dispose(); customerTypesController.dispose();
      return;
    }
    try {
      final discountValue = discount.text.trim().isEmpty ? null : double.tryParse(discount.text.trim());
      if (discount.text.trim().isNotEmpty && discountValue == null) throw ArgumentError('نسبة الخصم غير صحيحة.');
      List<String> parseList(String value) => value.split(',').map((v) => v.trim()).where((v) => v.isNotEmpty).toSet().toList();
      await supplierService.updateOffer(
        offerId: rawId.toInt().toString(),
        title: title.text,
        description: description.text,
        imageUrl: imageUrl.text.trim(),
        startsAt: startsAt,
        endsAt: endsAt,
        discountPercentage: discountValue,
        magazineColor: magazineColor,
        targetGovernorates: parseList(governorates.text),
        targetDistricts: parseList(districts.text),
        targetAreas: parseList(areas.text),
        targetCustomerTypes: parseList(customerTypesController.text),
      );
      await loadOffers();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم حفظ تعديلات العرض.')))));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تعديل العرض: $e')));
    } finally {
      title.dispose(); description.dispose(); discount.dispose(); imageUrl.dispose();
      governorates.dispose(); districts.dispose(); areas.dispose(); customerTypesController.dispose();
    }
  }

  List<Map<String, dynamic>> offers = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    loadOffers();
  }

  Future<void> loadOffers() async {
    setState(() { loading = true; error = null; _offerItemsCache.clear(); });
    try {
      final result = await service.getOffers(activityType: widget.activityType);
      if (!mounted) return;
      setState(() => offers = result);
    } catch (_) {
      if (!mounted) return;
      setState(() { offers = []; error = 'تعذر تحميل العروض. تأكد من الاتصال بقاعدة البيانات.'; });
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator(color: purple));
    return RefreshIndicator(
      onRefresh: loadOffers,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.local_offer_rounded, color: purple, size: 25),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        silsilaText('عروض الموردين'),
                        style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: purple),
                      ),
                    ),
                    IconButton(
                      tooltip: 'تحديث العروض',
                      onPressed: loadOffers,
                      color: purple,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                    if (widget.canManage)
                      FilledButton.icon(
                        onPressed: createOffer,
                        style: FilledButton.styleFrom(
                          backgroundColor: purple,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 42),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        icon: const Icon(Icons.add_rounded, size: 19),
                        label: const Text('إضافة عروض', style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'اختر الفئات والماركات والأصناف، ثم حدد أسعار العرض والكميات وفترة النشر.',
                  style: TextStyle(color: Colors.black.withValues(alpha: .62), fontSize: 12, height: 1.45),
                ),
                Text(
                  'النشاط: ${widget.activityType}',
                  style: const TextStyle(color: Colors.black54, fontSize: 11),
                ),
                if (!widget.canManage)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'إضافة العروض متاحة للمورد المعتمد وإدارة النظام.',
                      style: TextStyle(color: Colors.black54, fontSize: 11),
                    ),
                  ),
                const Divider(height: 18),
              ],
            ),
          ),
          if (error != null) Padding(padding: const EdgeInsets.all(16), child: Text(error!, textAlign: TextAlign.center)),
          if (offers.isEmpty && error == null)
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
                child: Column(children: [
                  const Icon(Icons.menu_book_rounded, color: purple, size: 46),
                  const SizedBox(height: 10),
                  const Text('لا توجد عروض منشورة حاليًا.', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  const SizedBox(height: 5),
                  const Text('ستظهر هنا المجلات والعروض التي تنشرها.', textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
                  if (widget.canManage) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: createOffer,
                      icon: const Icon(Icons.add),
                      label: const Text('إضافة عروض'),
                    ),
                  ],
                ]),
              ),
            ),
          ...offers.map((offer) {
            final title = (offer['title'] ?? 'عرض من المورد').toString();
            final description = (offer['description'] ?? '').toString();
            final discount = offer['discount_percentage'];
            final ends = offer['ends_at']?.toString();
            final magazineHex = (offer['magazine_color'] ?? '#FFA015').toString().replaceFirst('#', '');
            final magazineValue = int.tryParse(magazineHex, radix: 16) ?? 0xFFFFA015;
            return Card(
              color: Color(magazineValue | 0xFF000000).withValues(alpha: .09),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        color: Color(magazineValue | 0xFF000000),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: (offer['image_url'] ?? '').toString().trim().isNotEmpty
                          ? Image.network(
                              (offer['image_url'] ?? '').toString(),
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const Icon(Icons.menu_book_rounded, color: Colors.white, size: 28),
                            )
                          : const Icon(Icons.menu_book_rounded, color: Colors.white, size: 28),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(silsilaText(silsilaText('مجلة العروض')), style: TextStyle(fontSize: 11, color: Colors.black54)),
                        Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                      ],
                    )),
                    if (discount is num && discount > 0)
                      Chip(label: Text('خصم ${discount.toStringAsFixed(0)}%')),
                  ]),
                  if (description.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(description)),
                  if (offer['id'] is num)
                    FutureBuilder<List<Map<String, dynamic>>>(
                      future: _offerItemsCache.putIfAbsent(
                        (offer['id'] as num).toInt(),
                        () => service.getOfferItems((offer['id'] as num).toInt()),
                      ),
                      builder: (context, snapshot) {
                        final items = snapshot.data ?? const <Map<String, dynamic>>[];
                        if (items.isEmpty) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(silsilaText(silsilaText('أصناف العرض')), style: TextStyle(fontWeight: FontWeight.bold)),
                              ...items.map((item) {
                                final oldPrice = item['original_price'];
                                final newPrice = item['offer_price'];
                                return ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(Icons.inventory_2_outlined, color: purple),
                                  title: Text((item['product_name'] ?? '').toString()),
                                  subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Row(children: [
                                      if (oldPrice != null)
                                        Text('${oldPrice} ج.م', style: const TextStyle(decoration: TextDecoration.lineThrough, fontSize: 11, color: Colors.black54)),
                                      const SizedBox(width: 8),
                                      if (newPrice != null)
                                        Text('${newPrice} ج.م', style: const TextStyle(fontWeight: FontWeight.bold, color: orange)),
                                    ]),
                                    if (item['min_quantity'] != null)
                                      Text('أقل كمية: ${item['min_quantity']}', style: const TextStyle(fontSize: 11, color: Colors.black54)),
                                  ]),
                                );
                              }),
                            ],
                          ),
                        );
                      },
                    ),
                  if (ends != null && ends.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('ينتهي: ${ends.split('T').first}', style: const TextStyle(color: Colors.black54, fontSize: 12))),
                  if (widget.canManage) ...[
                    const Divider(height: 18),
                    Wrap(spacing: 7, children: [
                      OutlinedButton.icon(onPressed: () => _editOffer(offer), icon: const Icon(Icons.edit_outlined, size: 17), label: Text(silsilaText(silsilaText('تعديل')))),
                      OutlinedButton.icon(onPressed: () => _deleteOffer(offer), style: OutlinedButton.styleFrom(foregroundColor: Colors.red), icon: const Icon(Icons.delete_outline, size: 17), label: Text(silsilaText(silsilaText('حذف')))),
                      OutlinedButton.icon(onPressed: () => _exportOfferCsv(offer), icon: const Icon(Icons.table_view_outlined, size: 17), label: Text(silsilaText('Excel'))),
                      OutlinedButton.icon(onPressed: () => _exportOfferPdf(offer), icon: const Icon(Icons.picture_as_pdf_outlined, size: 17), label: Text(silsilaText('PDF'))),
                    ]),
                  ],
                ]),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class ClassificationScreen extends StatefulWidget {
  const ClassificationScreen({
    super.key,
    required this.title,
    required this.description,
    required this.choices,
    required this.icon,
  });

  final String title;
  final String description;
  final List<String> choices;
  final IconData icon;

  @override
  State<ClassificationScreen> createState() =>
      _ClassificationScreenState();
}

class _ClassificationScreenState extends State<ClassificationScreen> {
  String? selected;
  String search = '';

  @override
  Widget build(BuildContext context) {
    final filtered = widget.choices
        .where((e) => e.contains(search))
        .toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Icon(widget.icon, size: 54, color: purple),
              const SizedBox(height: 8),
              Text(
                widget.description,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              TextField(
                onChanged: (v) => setState(() => search = v),
                decoration: const InputDecoration(
                  hintText: 'ابحث عن تصنيف',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            children: filtered.map((choice) {
              return RadioListTile<String>(
                value: choice,
                groupValue: selected,
                activeColor: purple,
                title: Text(choice),
                onChanged: (v) => setState(() => selected = v),
              );
            }).toList(),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: selected == null
                    ? null
                    : () => Navigator.pop(context, selected),
                child: Text(silsilaText(silsilaText('اعتماد التصنيف'))),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({
    super.key,
    this.initialAccountType = 'عميل',
    this.initialActivity = 'مواد غذائية',
  });

  final String initialAccountType;
  final String initialActivity;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final formKey = GlobalKey<FormState>();
  final nameController = TextEditingController();
  final emailController = TextEditingController();
  final phoneController = TextEditingController();
  final whatsappController = TextEditingController();
  final addressController = TextEditingController();
  final landmarkController = TextEditingController();
  final districtController = TextEditingController();
  final areaController = TextEditingController();
  final passwordController = TextEditingController();
  final confirmPasswordController = TextEditingController();
  bool obscurePassword = true;
  bool obscureConfirmPassword = true;

  String activity = 'مواد غذائية';
  late String accountType;

  @override
  void initState() {
    super.initState();
    const accountTypes = {'عميل', 'مورد', 'مندوب', 'شركة شحن', 'إدارة نشاط'};
    accountType = accountTypes.contains(widget.initialAccountType)
        ? widget.initialAccountType
        : 'عميل';
    activity = activityTypes.contains(widget.initialActivity)
        ? widget.initialActivity
        : (activityTypes.isNotEmpty ? activityTypes.first : '');
  }
  String? customerType;
  String? supplierType;
  String? delegateType;
  String governorate = 'القاهرة';
  bool sameWhatsApp = true;
  bool busy = false;
  @override
  void dispose() {
    nameController.dispose();
    emailController.dispose();
    phoneController.dispose();
    whatsappController.dispose();
    addressController.dispose();
    landmarkController.dispose();
    districtController.dispose();
    areaController.dispose();
    passwordController.dispose();
    confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> register() async {
    if (!formKey.currentState!.validate()) return;

    final client = database;
    if (client == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(silsilaText(silsilaText('الاتصال بالخدمة غير متاح حاليًا.')))),
      );
      return;
    }

    final normalizedPhone = normalizePhoneForAuth(phoneController.text);
    setState(() => busy = true);
    try {
      final response = await client.auth.signUp(
        email: emailController.text.trim().toLowerCase(),
        password: passwordController.text,
        data: {
          'full_name': nameController.text.trim(),
          'contact_phone': normalizedPhone,
          'account_type': accountType,
          'activity_type': activity,
          'customer_type': customerType,
          'supplier_type': supplierType,
          'delegate_type': delegateType,
          'whatsapp_phone': sameWhatsApp
              ? normalizedPhone
              : normalizePhoneForAuth(whatsappController.text),
          'governorate': governorate,
          'district': districtController.text.trim(),
          'area': areaController.text.trim(),
          'address': addressController.text.trim(),
          'landmark': landmarkController.text.trim(),
        },
      );

      if (mounted && response.user != null && response.session == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(silsilaText(silsilaText('تم إنشاء الحساب. راجع بريدك الإلكتروني لتأكيد الحساب قبل تسجيل الدخول.'))),
          ),
        );
      } else if (mounted && response.session != null) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => MainShell(initialActivity: activity)),
          (route) => false,
        );
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(silsilaText(silsilaText('لم يكتمل إنشاء الحساب. راجع البريد الإلكتروني وكلمة المرور.')),
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(silsilaText(silsilaText('تعذر التسجيل. تحقق من البريد الإلكتروني وكلمة المرور وإعدادات البريد في Supabase.')),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Icon(Icons.person_add_alt_1, size: 54, color: purple),
        const SizedBox(height: 8),
        Text(silsilaText(silsilaText('إنشاء حساب جديد')),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        Form(
          key: formKey,
          child: Column(
            children: [
              DropdownButtonFormField<String>(
                value: activityTypes.contains(activity) ? activity : null,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'نوع النشاط',
                ),
                items: activityTypes
                    .map((e) => DropdownMenuItem(
                          value: e,
                          child: Text(e),
                        ))
                    .toList(),
                onChanged: (v) => setState(
                  () => activity = v ?? 'مواد غذائية',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: accountType,
                decoration: const InputDecoration(
                  labelText: 'نوع الحساب',
                ),
                items: [
                  DropdownMenuItem(value: 'عميل', child: Text(silsilaText(silsilaText('عميل')))),
                  DropdownMenuItem(value: 'مورد', child: Text(silsilaText(silsilaText('مورد')))),
                  DropdownMenuItem(value: 'مندوب', child: Text(silsilaText(silsilaText('مندوب')))),
                  DropdownMenuItem(
                    value: 'شركة شحن',
                    child: Text(silsilaText(silsilaText('شركة شحن'))),
                  ),
                  DropdownMenuItem(
                    value: 'إدارة نشاط',
                    child: Text(silsilaText(silsilaText('إدارة نشاط'))),
                  ),
                ],
                onChanged: (v) => setState(() {
                  accountType = v ?? 'عميل';
                  customerType = null;
                  supplierType = null;
                  delegateType = null;
                }),
              ),
              const SizedBox(height: 12),
              if (accountType == 'عميل')
                classificationDropdown(
                  'تصنيف العميل',
                  customerType,
                  customerTypes,
                  (v) => customerType = v,
                ),
              if (accountType == 'مورد')
                classificationDropdown(
                  'تصنيف المورد',
                  supplierType,
                  supplierTypes,
                  (v) => supplierType = v,
                ),
              if (accountType == 'مندوب')
                classificationDropdown(
                  'تصنيف المندوب',
                  delegateType,
                  delegateTypes,
                  (v) => delegateType = v,
                ),
              const SizedBox(height: 12),
              TextFormField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(
                  labelText: 'البريد الإلكتروني',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
                validator: (v) {
                  final value = v?.trim() ?? '';
                  return value.contains('@') && value.contains('.')
                      ? null
                      : 'أدخل بريدًا إلكترونيًا صحيحًا';
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'اسم النشاط أو صاحب الحساب',
                ),
                validator: requiredValidator,
              ),
             
              const SizedBox(height: 12),
              TextFormField(
                controller: phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'رقم الهاتف المسجل لدينا',
                  prefixIcon: Icon(Icons.phone_rounded),
                  helperText: 'أدخل رقم الهاتف بالأرقام المصرية أو الدولية',
                ),
                validator: (v) {
                  final value = v?.trim() ?? '';
                  final digits = value.replaceAll(RegExp(r'\D'), '');

                  if (value.isEmpty) {
                    return 'أدخل رقم الهاتف';
                  }

                  if (RegExp(r'[A-Za-z]').hasMatch(value)) {
                    return 'رقم الهاتف لا يجب أن يحتوي على حروف';
                  }

                  if (digits.length < 10 || digits.length > 15) {
                    return 'أدخل رقم هاتف صحيحًا من 10 إلى 15 رقمًا';
                  }

                  return null;
                },
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: sameWhatsApp,
                title: Text(silsilaText(silsilaText('رقم واتساب هو نفس رقم الهاتف'))),
                onChanged: (v) =>
                    setState(() => sameWhatsApp = v ?? true),
              ),
              if (!sameWhatsApp) ...[
                const SizedBox(height: 8),
                TextFormField(
                  controller: whatsappController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'رقم واتساب',
                    prefixIcon: Icon(Icons.phone_android_rounded),
                    helperText: 'أدخل رقم واتساب بالأرقام المصرية أو الدولية',
                  ),
                  validator: (v) {
                    final value = v?.trim() ?? '';
                    final digits = value.replaceAll(RegExp(r'\D'), '');

                    if (value.isEmpty) {
                      return 'أدخل رقم واتساب';
                    }

                    if (RegExp(r'[A-Za-z]').hasMatch(value)) {
                      return 'رقم واتساب لا يجب أن يحتوي على حروف';
                    }

                    if (digits.length < 10 || digits.length > 15) {
                      return 'أدخل رقم واتساب صحيحًا من 10 إلى 15 رقمًا';
                    }

                    return null;
                  },
                ),
              ],

             
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: governorate,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'المحافظة',
                  prefixIcon: Icon(Icons.location_on_outlined),
                ),
                items: egyptGovernorates
                    .map((item) => DropdownMenuItem(value: item, child: Text(item)))
                    .toList(),
                onChanged: (v) =>
                    setState(() => governorate = v ?? 'القاهرة'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: districtController,
                decoration: const InputDecoration(
                  labelText: 'المركز أو المدينة',
                  prefixIcon: Icon(Icons.location_city_outlined),
                ),
                validator: requiredValidator,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: areaController,
                decoration: const InputDecoration(
                  labelText: 'القرية أو الحي',
                  prefixIcon: Icon(Icons.map_outlined),
                ),
                validator: requiredValidator,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: addressController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'العنوان بالتفصيل',
                  prefixIcon: Icon(Icons.home_outlined),
                ),
                validator: requiredValidator,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: landmarkController,
                decoration: const InputDecoration(
                  labelText: 'أقرب علامة مميزة (اختياري)',
                  prefixIcon: Icon(Icons.place_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: passwordController,
                obscureText: obscurePassword,
                decoration: InputDecoration(
                  labelText: 'اكتب كلمة المرور الخاصة بك',
                  helperText:
                      '8 أحرف على الأقل مع حرف كبير وصغير ورقم ورمز',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    tooltip: obscurePassword ? 'إظهار كلمة المرور' : 'إخفاء كلمة المرور',
                    onPressed: () => setState(() => obscurePassword = !obscurePassword),
                    icon: Icon(obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  ),
                ),
                validator: (v) {
                  if (v == null || v.length < 8) {
                    return 'كلمة المرور يجب ألا تقل عن 8 أحرف';
                  }

                  if (!RegExp(r'[A-Z]').hasMatch(v) ||
                      !RegExp(r'[a-z]').hasMatch(v) ||
                      !RegExp(r'\d').hasMatch(v) ||
                      !RegExp(r'[^A-Za-z0-9]').hasMatch(v)) {
                    return 'أضف حرفًا كبيرًا وصغيرًا ورقمًا ورمزًا';
                  }

                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: confirmPasswordController,
                obscureText: obscureConfirmPassword,
                decoration: InputDecoration(
                  labelText: 'تأكيد كلمة المرور',
                  prefixIcon: const Icon(Icons.lock_reset_outlined),
                  suffixIcon: IconButton(
                    tooltip: obscureConfirmPassword ? 'إظهار كلمة المرور' : 'إخفاء كلمة المرور',
                    onPressed: () => setState(() => obscureConfirmPassword = !obscureConfirmPassword),
                    icon: Icon(obscureConfirmPassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  ),
                ),
                validator: (v) {
                  if (v == null || v.isEmpty) {
                    return 'أعد كتابة كلمة المرور';
                  }

                  if (v != passwordController.text) {
                    return 'كلمتا المرور غير متطابقتين';
                  }

                  return null;
                },
              ),

              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: busy ? null : register,
                  child: Text(busy ? 'جارٍ التسجيل...' : 'إنشاء الحساب'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(silsilaText(silsilaText('التسجيل يعتمد على البريد الإلكتروني وسياسات قاعدة البيانات؛ رقم الهاتف يُحفظ لبيانات التواصل فقط.')),
          style: TextStyle(fontSize: 12, color: Colors.black54),
        ),
      ],
    );
  }

  Widget classificationDropdown(
    String label,
    String? value,
    List<String> choices,
    ValueChanged<String?> onChanged,
  ) {
    return DropdownButtonFormField<String>(
      value: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: choices
          .map((e) => DropdownMenuItem(value: e, child: Text(e)))
          .toList(),
      onChanged: onChanged,
      validator: (v) => v == null ? 'اختر $label' : null,
    );
  }
}


/// توحيد رقم الهاتف إلى صيغة E.164 المطلوبة لمصادقة الهاتف.
/// يدعم أرقام مصر المحلية مثل 010... و02...، والأرقام الدولية.
String normalizeArabicDigits(String input) {
  return input.replaceAllMapped(
    RegExp(r'[٠-٩۰-۹]'),
    (match) {
      final code = match.group(0)!.codeUnitAt(0);
      final digit = code >= 0x0660 && code <= 0x0669
          ? code - 0x0660
          : code - 0x06F0;
      return String.fromCharCode(0x30 + digit);
    },
  );
}

String normalizePhoneForAuth(String input) {
  final asciiInput = normalizeArabicDigits(input.trim());
  final compact = asciiInput.replaceAll(RegExp(r'[\s().-]'), '');
  final digits = compact.replaceAll(RegExp(r'\D'), '');

  if (compact.startsWith('+')) return '+' + digits;
  if (digits.startsWith('00')) return '+' + digits.substring(2);
  if (digits.startsWith('20')) return '+' + digits;
  if (digits.startsWith('0') && (digits.length == 10 || digits.length == 11)) {
    return '+20' + digits.substring(1);
  }
  return '+' + digits;
}

String? requiredValidator(String? value) {
  if (value == null || value.trim().isEmpty) {
    return 'هذا الحقل مطلوب';
  }
  return null;
}

String? passwordValidator(String? value) {
  if (value == null || value.isEmpty) {
    return 'أدخل كلمة المرور';
  }

  if (value.length < 8) {
    return 'يجب ألا تقل كلمة المرور عن 8 أحرف';
  }

  if (!RegExp(r'[A-Z]').hasMatch(value)) {
    return 'أضف حرفًا إنجليزيًا كبيرًا';
  }

  if (!RegExp(r'[a-z]').hasMatch(value)) {
    return 'أضف حرفًا إنجليزيًا صغيرًا';
  }

  if (!RegExp(r'[0-9]').hasMatch(value)) {
    return 'أضف رقمًا واحدًا على الأقل';
  }

  if (!RegExp(r'[^A-Za-z0-9]').hasMatch(value)) {
    return 'أضف رمزًا خاصًا مثل @ أو #';
  }

  return null;
}


class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.initialAccountType});
  final String? initialAccountType;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final email = TextEditingController();
  final password = TextEditingController();
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  bool busy = false;
  bool obscurePassword = true;
  bool rememberEmail = false;
  String activity = activityTypes.isNotEmpty ? activityTypes.first : '';
  String accountType = 'عميل';
  String activityUserType = 'مستخدم رئيسي للنشاط';

  static const _emailKey = 'silsila_login_email';
  static const _legacyPasswordKey = 'silsila_login_password';
  static const _rememberKey = 'silsila_login_remember';

  @override
  void initState() {
    super.initState();
    if (widget.initialAccountType != null && {'مورد','عميل','مندوب','شركة شحن'}.contains(widget.initialAccountType)) {
      accountType = widget.initialAccountType!;
    }
    _loadRememberedCredentials();
  }

  Future<void> _loadRememberedCredentials() async {
    try {
      // Remove passwords stored by older versions; only the email may be remembered.
      await _secureStorage.delete(key: _legacyPasswordKey);
      final remembered = await _secureStorage.read(key: _rememberKey) == 'true';
      if (!remembered) return;
      final savedEmail = await _secureStorage.read(key: _emailKey);
      if (!mounted) return;
      setState(() {
        rememberEmail = true;
        email.text = savedEmail ?? '';
      });
    } catch (_) {
      // A device without secure-storage support can still log in normally.
    }
  }

  Future<void> _saveOrClearCredentials() async {
    try {
      await _secureStorage.delete(key: _legacyPasswordKey);
      if (rememberEmail) {
        await _secureStorage.write(key: _emailKey, value: email.text.trim().toLowerCase());
        await _secureStorage.write(key: _rememberKey, value: 'true');
      } else {
        await _secureStorage.delete(key: _emailKey);
        await _secureStorage.delete(key: _rememberKey);
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(silsilaText(silsilaText('تعذر حفظ إعداد تذكّر البريد على هذا الجهاز.')))),
      );
    }
  }

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> login() async {
    final enteredEmail = email.text.trim().toLowerCase();
    if (enteredEmail.isEmpty || !enteredEmail.contains('@') || password.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(silsilaText(silsilaText('اكتب البريد الإلكتروني الصحيح وكلمة المرور.')))),
      );
      return;
    }
    final client = database;
    if (client == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(silsilaText(silsilaText('الاتصال بالخدمة غير متاح حاليًا. حاول مرة أخرى لاحقًا.')))),
      );
      return;
    }
    setState(() => busy = true);
    try {
      await client.auth.signInWithPassword(
        email: enteredEmail,
        password: password.text,
      );
      await _saveOrClearCredentials();
      if (mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => MainShell(initialActivity: activity)),
          (route) => false,
        );
      }
    } on AuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر تسجيل الدخول: ${error.message}')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(silsilaText(silsilaText('تعذر تسجيل الدخول. راجع البريد الإلكتروني وكلمة المرور.')))),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _sendPasswordReset() async {
    final value = email.text.trim().toLowerCase();
    if (value.isEmpty || !value.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(silsilaText(silsilaText('اكتب البريد الإلكتروني أولًا لاستعادة كلمة المرور.')))),
      );
      return;
    }
    final client = database;
    if (client == null) return;
    try {
      await client.auth.resetPasswordForEmail(value);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(silsilaText(silsilaText('إذا كان البريد مسجلًا، فستصلك رسالة لاستعادة كلمة المرور.')))),
        );
      }
    } on AuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذّر إرسال رسالة الاستعادة: ${error.message}')),
        );
      }
    }
  }

  void _openPage(Widget page, String title) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: SilsilaLanguage.isEnglish ? TextDirection.ltr : TextDirection.rtl,
          child: Scaffold(
            appBar: AppBar(title: Text(title)),
            body: page,
          ),
        ),
      ),
    );
  }

  Widget _accountTypeButton({
    required String label,
    required IconData icon,
  }) {
    final selected = accountType == label;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Material(
          color: selected ? purple : Colors.white,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => accountType = label),
            child: Container(
              constraints: const BoxConstraints(minHeight: 58),
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 7),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: selected ? purple : const Color(0xFFE5DDED)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: orange, size: 17),
                  const SizedBox(width: 3),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: selected ? Colors.white : purple,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const testLoginEnabled = bool.fromEnvironment(
      'SILSILA_TEST_LOGIN',
      defaultValue: false,
    );

    return Directionality(
      textDirection: SilsilaLanguage.isEnglish ? TextDirection.ltr : TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text(silsilaText(silsilaText('تسجيل الدخول'))), centerTitle: true),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                children: [
                  Center(
                    child: SizedBox(
                      height: 100,
                      width: 250,
                      child: const SilsilaWhiteLogo(
                        width: 250,
                        height: 100,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: activityTypes.contains(activity) ? activity : null,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'نوع النشاط',
                      prefixIcon: Icon(Icons.business_center_outlined),
                    ),
                    items: activityTypes
                        .map((item) => DropdownMenuItem<String>(
                              value: item,
                              child: Text(item, overflow: TextOverflow.ellipsis),
                            ))
                        .toList(),
                    onChanged: (value) {
                      if (value != null) setState(() => activity = value);
                    },
                  ),
                  const SizedBox(height: 18),
                  Text(silsilaText(silsilaText('اختار طريقة دخولك')),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w900,
                      color: purple,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _accountTypeButton(label: 'مورد', icon: Icons.inventory_2_outlined),
                      _accountTypeButton(label: 'عميل', icon: Icons.storefront_outlined),
                      _accountTypeButton(label: 'مندوب', icon: Icons.badge_outlined),
                      _accountTypeButton(label: 'شركة شحن', icon: Icons.local_shipping_outlined),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE5DDED)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(silsilaText(silsilaText('تسجيل دخول (نشاط حالي)')),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: purple,
                          ),
                        ),
                        const SizedBox(height: 10),
                        SegmentedButton<String>(
                          segments: [
                            ButtonSegment<String>(
                              value: 'مستخدم رئيسي للنشاط',
                              label: Text(silsilaText(silsilaText('مستخدم رئيسي'))),
                              icon: Icon(Icons.admin_panel_settings_outlined),
                            ),
                            ButtonSegment<String>(
                              value: 'مستخدم فرعي للنشاط',
                              label: Text(silsilaText(silsilaText('مستخدم فرعي'))),
                              icon: Icon(Icons.person_outline),
                            ),
                          ],
                          selected: {activityUserType},
                          showSelectedIcon: false,
                          onSelectionChanged: (values) {
                            setState(() => activityUserType = values.first);
                          },
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: email,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          decoration: const InputDecoration(
                            labelText: 'البريد الإلكتروني المسجل',
                            prefixIcon: Icon(Icons.email_outlined),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: password,
                          obscureText: obscurePassword,
                          autofillHints: const [AutofillHints.password],
                          onSubmitted: (_) => busy ? null : login(),
                          decoration: InputDecoration(
                            labelText: 'اكتب كلمة المرور الخاصة بك',
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              tooltip: obscurePassword
                                  ? 'إظهار كلمة المرور'
                                  : 'إخفاء كلمة المرور',
                              onPressed: () => setState(
                                () => obscurePassword = !obscurePassword,
                              ),
                              icon: Icon(
                                obscurePassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: rememberEmail,
                          activeColor: purple,
                          title: Text(silsilaText(silsilaText('تذكر البريد الإلكتروني')),
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(silsilaText(silsilaText('يتم حفظ البريد فقط؛ لا يتم تخزين كلمة المرور على الجهاز.')),
                            style: TextStyle(fontSize: 12),
                          ),
                          onChanged: (value) => setState(
                            () => rememberEmail = value ?? false,
                          ),
                        ),
                        const SizedBox(height: 8),
                        FilledButton(
                          onPressed: busy ? null : login,
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          child: Text(
                            testLoginEnabled
                                ? 'دخول تجريبي'
                                : (busy ? 'جارٍ الدخول...' : 'دخول'),
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _sendPasswordReset,
                          child: Text(silsilaText(silsilaText('نسيت كلمة المرور؟'))),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => _openPage(
                      RegisterScreen(initialAccountType: accountType, initialActivity: activity),
                      'إنشاء مستخدم جديد',
                    ),
                    icon: const Icon(Icons.person_add_alt_1_rounded),
                    label: Text(silsilaText(silsilaText('إنشاء مستخدم جديد'))),
                  ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: () => _openPage(
                      RegisterScreen(initialAccountType: 'إدارة نشاط', initialActivity: activity),
                      'إنشاء نشاط جديد',
                    ),
                    icon: const Icon(Icons.add_business_rounded),
                    label: Text(silsilaText(silsilaText('إنشاء نشاط جديد'))),
                    style: FilledButton.styleFrom(
                      backgroundColor: orange,
                      foregroundColor: purple,
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(builder: (_) => const MainShell()),
                      (route) => false,
                    ),
                    icon: const Icon(Icons.storefront_outlined),
                    label: Text(silsilaText(silsilaText('استكشاف التطبيق كزائر'))),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class MarketPostsSection extends StatefulWidget {
  const MarketPostsSection({super.key});

  @override
  State<MarketPostsSection> createState() => _MarketPostsSectionState();
}

class _MarketPostsSectionState extends State<MarketPostsSection> {
  late Future<List<Map<String, dynamic>>> postsFuture;

  @override
  void initState() {
    super.initState();
    postsFuture = TraderMarketService().getPosts();
  }

  Future<void> refresh() async {
    final nextFuture = TraderMarketService().getPosts();
    setState(() => postsFuture = nextFuture);
    try {
      await nextFuture;
    } catch (_) {
      // يعرض FutureBuilder رسالة الخطأ وزر إعادة المحاولة.
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: postsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(28),
            child: Center(child: CircularProgressIndicator(color: purple)),
          );
        }
        if (snapshot.hasError) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const Icon(Icons.cloud_off_outlined, size: 38, color: purple),
                  const SizedBox(height: 8),
                  Text(silsilaText(silsilaText('تعذر تحميل إعلانات السوق من قاعدة البيانات.'))),
                  TextButton(
                    onPressed: refresh,
                    child: Text(silsilaText(silsilaText('إعادة المحاولة'))),
                  ),
                ],
              ),
            ),
          );
        }
        final posts = snapshot.data ?? const <Map<String, dynamic>>[];
        if (posts.isEmpty) {
          return Card(
            child: Padding(
              padding: EdgeInsets.all(22),
              child: Center(child: Text(silsilaText(silsilaText('لا توجد إعلانات منشورة حتى الآن.')))),
            ),
          );
        }
        return Column(
          children: posts.map((post) {
            final type = (post['post_type'] ?? '').toString();
            final isBuy = type == 'buy' || type == 'request';
            final color = type == 'transfer' ? const Color(0xFFFF27C3) : isBuy ? purple : orange;
            final title = (post['title'] ?? 'إعلان').toString();
            final details = (post['description'] ?? post['details'] ?? '').toString();
            final quantity = post['quantity'];
            final targetPrice = post['target_price'];
            final category = (post['category'] ?? '').toString();
            final governorate = (post['governorate'] ?? '').toString();
            final contactPhone = (post['contact_phone'] ?? '').toString();
            final ownerPhone = (post['owner_phone'] ?? '').toString();
            final displayPhone = ownerPhone.isNotEmpty ? ownerPhone : contactPhone;
            final subtitle = [
              type == 'transfer' ? 'طلب نقل' : isBuy ? 'عايز أشتري' : 'عايز أبيع',
              if (category.isNotEmpty) 'القسم: $category',
              if (quantity != null) 'الكمية: $quantity ${post['unit'] ?? ''}',
              if (targetPrice != null) 'السعر: $targetPrice جنيه',
              if (governorate.isNotEmpty) governorate,
              if ((post['owner_display_name'] ?? '').toString().isNotEmpty) 'صاحب الطلب: ${post['owner_display_name']}',
              if (displayPhone.isNotEmpty) 'الهاتف: $displayPhone',
              if ((post['owner_address'] ?? '').toString().isNotEmpty) 'العنوان: ${post['owner_address']}',
              if (contactPhone.isNotEmpty && contactPhone != displayPhone) 'للتواصل: $contactPhone',
              details,
            ].where((part) => part.toString().trim().isNotEmpty).join('\n');
            return MarketCard(
              postId: (post['id'] ?? '').toString(),
              postOwnerId: (post['user_id'] ?? '').toString(),
              expiryDate: (post['expires_at'] ?? '').toString(),
              isNegotiable: post['is_negotiable'] == true,
              title: title,
              type: type == 'transfer' ? 'عايز أنقل' : isBuy ? 'عايز أشتري' : 'عايز أبيع',
              details: subtitle,
              ownerDisplayName: (post['owner_display_name'] ?? '').toString(),
              ownerPhone: displayPhone,
              ownerAddress: (post['owner_address'] ?? '').toString(),
              publishedAt: (post['published_at'] ?? post['created_at'] ?? '').toString(),
              color: color,
            );
          }).toList(),
        );
      },
    );
  }
}

class MarketPostScreen extends StatefulWidget {
  const MarketPostScreen({
    super.key,
    this.initialType = 'buy',
    this.availableProducts = const <Product>[],
  });

  final String initialType;
  final List<Product> availableProducts;

  @override
  State<MarketPostScreen> createState() => _MarketPostScreenState();
}

class _MarketPostScreenState extends State<MarketPostScreen> {
  final Set<String> selectedProducts = <String>{};
  final List<Map<String,dynamic>> _marketCategories = [];
  final List<Map<String,dynamic>> _marketProducts = [];
  final Set<String> _expandedCategoryIds = <String>{};
  String? _marketCatalogError;
  final Set<String> _expandedBrandKeys = <String>{};
  final Map<String,TextEditingController> _productQuantities = {};
  final Map<String,TextEditingController> _productPrices = {};
  final Map<String,String> _productUnits = {};
  final Map<String,double> _productUnitFactors = {};
  final Map<String,double> _productBasePrices = {};
  final Map<String,String> _productQuality = {};
  final Set<String> _marketFavoriteIds = <String>{};
  final Set<String> _favoriteUpdatingIds = <String>{};
  Map<String,double> _marketOfferPrices = <String,double>{};
  final Map<String,bool> _productNegotiable = {};
  final Map<String,DateTime> _productExpiryDates = {};
  DateTime? _transportAt;
  bool selectAllProducts = false;

  @override
  void initState() {
    super.initState();
    type = widget.initialType;
    _loadMarketTree();
    _loadPublisherProfile();
  }
  final titleController = TextEditingController();
  final detailsController = TextEditingController();
  final quantityController = TextEditingController();
  final unitController = TextEditingController();
  final priceController = TextEditingController();
  final governorateController = TextEditingController();
  final categoryController = TextEditingController();
  final contactPhoneController = TextEditingController();
  final pickupLocationController = TextEditingController();
  final deliveryLocationController = TextEditingController();
  DateTime? expiryDate;
  bool preferGoodExpiry = true;
  bool preferNearExpiry = false;
  String transferActor = 'seller';
  String freightPayer = 'seller';
  String freightPoint = 'loading';
  bool isNegotiable = false;
  late String type;
  bool busy = false;
  Map<String,dynamic> _publisherProfile = {};
  bool get _publisherIsSupplier { final type=(_publisherProfile['account_type']??'').toString().trim().toLowerCase(); return type=='مورد'||type=='supplier'||type=='vendor'; }
  String get _publisherAccountLabel { final type=(_publisherProfile['account_type']??'').toString().trim().toLowerCase(); if(type=='مورد'||type=='supplier'||type=='vendor')return 'مورد'; if(type=='عميل'||type=='customer'||type=='client')return 'عميل'; return type.isEmpty?'حساب':(_publisherProfile['account_type']??'').toString(); }
  String get _publisherClassification { final value=(_publisherIsSupplier?_publisherProfile['supplier_type']:_publisherProfile['customer_type'])?.toString().trim()??''; return value.isEmpty?'غير مصنف':value; }

  Future<void> _loadPublisherProfile() async {
    try {
      final db = database; final id = db?.auth.currentUser?.id;
      if (db == null || id == null) return;
      final row = await db.from('profiles').select('full_name,phone,whatsapp_phone,address,governorate,district,area,account_type,customer_type,supplier_type,avatar_url').eq('id', id).maybeSingle();
      if (mounted && row != null) setState(() => _publisherProfile = Map<String,dynamic>.from(row));
    } catch (_) {}
  }

  @override
  void dispose() {
    titleController.dispose();
    detailsController.dispose();
    quantityController.dispose();
    unitController.dispose();
    priceController.dispose();
    governorateController.dispose();
    categoryController.dispose();
    contactPhoneController.dispose();
    pickupLocationController.dispose();
    deliveryLocationController.dispose();
    for (final controller in _productQuantities.values) { controller.dispose(); }
    for (final controller in _productPrices.values) { controller.dispose(); }
    super.dispose();
  }


  Future<void> _loadMarketTree() async {
    final client = database;
    if (client == null) return;
    try {
      final userId = client.auth.currentUser?.id;
      String? companyId;
      if (userId != null) {
        try {
          final member = await client.from('erp_company_members')
              .select('company_id').eq('user_id', userId).eq('is_active', true)
              .limit(1).maybeSingle();
          companyId = member?['company_id']?.toString();
        } catch (_) {}
        if (companyId == null || companyId.isEmpty) {
          try {
            final erpUser = await client.from('erp_users')
                .select('company_id').eq('auth_user_id', userId).eq('is_active', true)
                .limit(1).maybeSingle();
            companyId = erpUser?['company_id']?.toString();
          } catch (_) {}
        }
      }

      // Use the ERP catalog: the legacy public.products table is empty,
      // while ERP items and their categories are the actual supplier catalog.
      var categoryQuery = client.from('erp_item_categories')
          .select('id,category_name,parent_id,is_active,show_in_app')
          .eq('is_active', true).eq('show_in_app', true);
      if (companyId != null && companyId.isNotEmpty) {
        categoryQuery = categoryQuery.eq('company_id', companyId);
      }
      final categoryRows = await categoryQuery.order('category_name').limit(3000);

      final products = <Map<String,dynamic>>[];
      const pageSize = 500;
      var offset = 0;
      while (true) {
        var itemQuery = client.from('erp_items')
            .select('id,category_id,brand_id,brand_name,item_code,item_name,base_unit,sale_price,reorder_level,is_active,show_in_app,image_url,image_data,image_mime_type,weight_kg,length_cm,width_cm,height_cm')
            .eq('is_active', true).eq('show_in_app', true);
        if (companyId != null && companyId.isNotEmpty) {
          itemQuery = itemQuery.eq('company_id', companyId);
        }
        final page = await itemQuery.order('item_name').range(offset, offset + pageSize - 1);
        for (final raw in page.whereType<Map>()) {
          final item = Map<String,dynamic>.from(raw);
          products.add({
            'id': item['id'],
            'name': item['item_name'],
            'category_id': item['category_id'],
            'brand_id': item['brand_id'],
            'brand': item['brand_name'],
            'item_code': item['item_code'],
            'unit': item['base_unit'] ?? 'وحدة',
            'price': item['sale_price'],
            'base_price': item['sale_price'],
            'sale_price': item['sale_price'],
            'reorder_level': item['reorder_level'],
            'weight_kg': item['weight_kg'],
            'length_cm': item['length_cm'],
            'width_cm': item['width_cm'],
            'height_cm': item['height_cm'],
            'image_url': item['image_url'],
            'image_data': item['image_data'],
            'image_mime_type': item['image_mime_type'],
          });
        }
        if (page.length < pageSize) break;
        offset += pageSize;
      }
      final itemIds = products.map((product)=>(product['id']??'').toString())
          .where((id)=>id.isNotEmpty).toList();
      final unitRows = <Map<String,dynamic>>[];
      for (var start=0; start<itemIds.length; start+=200) {
        final end = start+200<itemIds.length ? start+200 : itemIds.length;
        try {
          var unitQuery = client.from('erp_item_units')
              .select('item_id,unit_name,conversion_factor,inner_quantity,unit_level,is_base_unit,is_selectable,is_implicit')
              .eq('is_active',true).eq('is_selectable',true);
          if (companyId != null && companyId.isNotEmpty) {
            unitQuery = unitQuery.eq('company_id',companyId);
          }
          final rows = await unitQuery.inFilter('item_id',itemIds.sublist(start,end));
          unitRows.addAll(rows.whereType<Map>().map((row)=>Map<String,dynamic>.from(row)));
        } catch (_) {}
      }
      final unitsByItem = <String,List<Map<String,dynamic>>>{};
      for (final row in unitRows) {
        (unitsByItem[(row['item_id']??'').toString()] ??= <Map<String,dynamic>>[]).add(row);
      }
      for (final product in products) {
        final id=(product['id']??'').toString();
        final options=(unitsByItem[id]??<Map<String,dynamic>>[])
            .where((unit)=>(unit['unit_name']??'').toString().trim().isNotEmpty)
            .toList()
          ..sort((a,b) {
            final factorCompare=((b['conversion_factor'] as num?)?.toDouble()??1)
                .compareTo((a['conversion_factor'] as num?)?.toDouble()??1);
            if(factorCompare!=0)return factorCompare;
            final aBase=a['is_base_unit']==true||(a['unit_name']??'').toString()==(product['unit']??'').toString();
            final bBase=b['is_base_unit']==true||(b['unit_name']??'').toString()==(product['unit']??'').toString();
            return aBase==bBase?0:(aBase?-1:1);
          });
        var keptBaseFactor=false;
        final uniqueOptions=<Map<String,dynamic>>[];
        for(final unit in options) {
          final factor=(unit['conversion_factor'] as num?)?.toDouble()??1;
          if(factor<=0) continue;
          if(factor==1) {
            if(keptBaseFactor)continue;
            keptBaseFactor=true;
          }
          uniqueOptions.add(unit);
        }
        if(!keptBaseFactor) {
          uniqueOptions.add({
            'unit_name':product['unit']??'وحدة',
            'conversion_factor':1,
            'inner_quantity':1,
            'is_base_unit':true,
            'is_selectable':true,
          });
        }
        if(uniqueOptions.isEmpty) {
          uniqueOptions.add({
            'unit_name':product['unit']??'وحدة',
            'conversion_factor':1,
            'inner_quantity':1,
            'is_base_unit':true,
            'is_selectable':true,
          });
        }
        for(var unitIndex=0;unitIndex<uniqueOptions.length;unitIndex++) {
          uniqueOptions[unitIndex]['display_level']=unitIndex==0?'كبرى':unitIndex==uniqueOptions.length-1?'صغرى':'وسطى';
        }
        product['units']=uniqueOptions;
      }
      Map<String,double> offerPrices=<String,double>{};
      Set<String> favoriteKeys=<String>{};
      try { offerPrices=await OfferService().getActiveProductOfferPrices(); } catch (_) {}
      try { favoriteKeys=await FavoriteService().getFavoriteKeys(); } catch (_) {}
      final favoriteIds=favoriteKeys.where((key)=>key.startsWith('product:'))
          .map((key)=>key.substring('product:'.length)).toSet();

      final categoryMaps = categoryRows.whereType<Map>().map((raw) {
        final row = Map<String,dynamic>.from(raw);
        row['name'] = row['category_name'];
        return row;
      }).toList();
      final categoriesById = <String,Map<String,dynamic>>{
        for (final row in categoryMaps) (row['id'] ?? '').toString(): row,
      };
      final visibleProducts = products.where((product) =>
        categoriesById.containsKey((product['category_id'] ?? '').toString())).toList();
      final retainedCategoryIds = <String>{};
      for (final product in visibleProducts) {
        Map<String,dynamic>? current = categoriesById[(product['category_id'] ?? '').toString()];
        final visited = <String>{};
        while (current != null) {
          final currentId = (current['id'] ?? '').toString();
          if (!visited.add(currentId)) break;
          retainedCategoryIds.add(currentId);
          final parentId = (current['parent_id'] ?? '').toString();
          current = parentId.isEmpty || parentId == 'null' ? null : categoriesById[parentId];
        }
      }
      final visibleCategories = categoryMaps.where((row) =>
        retainedCategoryIds.contains((row['id'] ?? '').toString())).toList();
      if (!mounted) return;
      setState(() {
        _marketCategories..clear()..addAll(visibleCategories);
        _marketProducts..clear()..addAll(visibleProducts);
        _marketOfferPrices = offerPrices;
        _marketFavoriteIds..clear()..addAll(favoriteIds);
        _marketCatalogError = visibleProducts.isEmpty && widget.availableProducts.isEmpty
          ? 'لا توجد أصناف نشطة ومفعّل لها «إظهار في التطبيق» في كتالوج الشركة الحالي.'
          : null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _marketCatalogError = 'تعذر تحميل كتالوج أصناف الشركة. راجع اتصال الحساب وصلاحية عرض الأصناف في التطبيق.');
    }
  }

  Uint8List? _marketImageBytes(dynamic value) {
    if (value == null) return null;
    final raw = value.toString();
    final prefix = raw.startsWith(r'\\x') ? 3 : raw.startsWith(r'\x') ? 2 : 0;
    if (prefix == 0 || raw.length <= prefix || (raw.length - prefix).isOdd) return null;
    try {
      return Uint8List.fromList(List<int>.generate(
        (raw.length - prefix) ~/ 2,
        (index) => int.parse(raw.substring(prefix + index * 2, prefix + index * 2 + 2), radix: 16),
      ));
    } catch (_) {
      return null;
    }
  }

  String? _marketCategoryParentId(Map<String,dynamic> row) {
    final value = (row['parent_id'] ?? '').toString().trim();
    return value.isEmpty || value == 'null' ? null : value;
  }
  String _marketCategoryId(Map<String,dynamic> row) => (row['id'] ?? '').toString();

  List<Map<String,dynamic>> _marketCategoryChildren(String? parentId) =>
      _marketCategories.where((row) => _marketCategoryParentId(row) == parentId).toList();

  List<Map<String,dynamic>> _marketDescendantProducts(String categoryId, [Set<String>? visited]) {
    final seen = visited ?? <String>{};
    if (!seen.add(categoryId)) return <Map<String,dynamic>>[];
    final rows = <Map<String,dynamic>>[]
      ..addAll(_marketProducts.where((product) => (product['category_id'] ?? '').toString() == categoryId));
    for (final child in _marketCategoryChildren(categoryId)) {
      rows.addAll(_marketDescendantProducts(_marketCategoryId(child), seen));
    }
    return rows;
  }

  Widget _marketCategoryNode(Map<String,dynamic> category, int depth) {
    final id = _marketCategoryId(category);
    final expanded = _expandedCategoryIds.contains(id);
    final children = _marketCategoryChildren(id);
    final products = _marketProducts.where((product) => (product['category_id'] ?? '').toString() == id).toList();
    final descendants = _marketDescendantProducts(id);
    final selectedCount = descendants.where((product) {
      final productId = (product['id'] ?? '').toString();
      final key = productId.isEmpty ? (product['name'] ?? '').toString() : productId;
      return selectedProducts.contains(key);
    }).length;
    final color = depth == 0 ? purple : depth == 1 ? orange : const Color(0xFFFF27C3);
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Padding(
        padding: EdgeInsetsDirectional.only(start: depth * 10.0),
        child: Container(
          decoration: BoxDecoration(
            color: depth == 0 ? const Color(0xFFF5EFFB) : Colors.white,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: const Color(0xFFE8DDF2)),
          ),
          child: Row(children:[
            Checkbox(
              tristate: true,
              value: selectedCount == 0 ? false : selectedCount == descendants.length ? true : null,
              onChanged: (value) => setState(() => _selectMarketProducts(descendants, value == true)),
            ),
            IconButton(
              tooltip: expanded ? 'طي الفئة' : 'فتح الفئة',
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() => expanded ? _expandedCategoryIds.remove(id) : _expandedCategoryIds.add(id)),
              icon: Icon(expanded ? Icons.expand_more : Icons.chevron_left, color: color, size: 20),
            ),
            Expanded(
              child: InkWell(
                onTap: () => setState(() => expanded ? _expandedCategoryIds.remove(id) : _expandedCategoryIds.add(id)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    '${(category['name'] ?? '').toString()} (${descendants.length})',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: depth == 0 ? 15 : 13),
                  ),
                ),
              ),
            ),
            TextButton(
              onPressed: () => setState(() => _selectMarketProducts(descendants, true)),
              child: const Text('تحديد'),
            ),
          ]),
        ),
      ),
      if(expanded)..._marketBrandGroups(products).entries.map((entry)=>_marketBrandNode(entry.key,entry.value)),
      if(expanded)...children.map((child)=>_marketCategoryNode(child,depth+1)),
    ]);
  }

  Map<String,List<Map<String,dynamic>>> _marketBrandGroups(List<Map<String,dynamic>> products) {
    final groups=<String,List<Map<String,dynamic>>>{};
    for(final product in products) { final brand=(product['brand'] ?? product['brand_name'] ?? '').toString().trim(); final label=brand.isEmpty?'بدون ماركة':brand; (groups[label] ??= <Map<String,dynamic>>[]).add(product); }
    final keys=groups.keys.toList()..sort((a,b)=>a=='بدون ماركة'?1:b=='بدون ماركة'?-1:a.compareTo(b));
    return {for(final key in keys) key:groups[key]!};
  }

  double _marketNumber(dynamic value, [double fallback = 0]) {
    if (value is num) return value.toDouble();
    return double.tryParse((value ?? '').toString()) ?? fallback;
  }

  List<Map<String,dynamic>> _marketUnitOptions(Map<String,dynamic> product) {
    final raw = product['units'];
    if (raw is List) {
      final rows = raw.whereType<Map>().map((row)=>Map<String,dynamic>.from(row)).toList();
      if (rows.isNotEmpty) return rows;
    }
    return <Map<String,dynamic>>[{
      'unit_name':product['unit']??'وحدة',
      'conversion_factor':1,
      'inner_quantity':1,
      'is_base_unit':true,
      'is_selectable':true,
    }];
  }

  void _selectMarketProducts(List<Map<String,dynamic>> products, bool selected) {
    for(final product in products) {
      final id=(product['id']??'').toString();
      final name=(product['name']??'').toString();
      final key=id.isEmpty?name:id;
      if(selected) {
        selectedProducts.add(key);
        final options=_marketUnitOptions(product);
        final defaultUnit=options.first;
        final factor=_marketNumber(defaultUnit['conversion_factor'],1);
        final originalBasePrice=_marketNumber(product['base_price']??product['price']);
        final activeOffer=_marketOfferPrices[id];
        final effectiveBasePrice=activeOffer!=null&&activeOffer>0&&activeOffer<originalBasePrice?activeOffer:originalBasePrice;
        _productQuantities.putIfAbsent(key,()=>TextEditingController(text:'1'));
        _productBasePrices[key]=effectiveBasePrice;
        _productUnitFactors[key]=factor;
        _productPrices.putIfAbsent(key,()=>TextEditingController(text:(effectiveBasePrice*factor).toStringAsFixed(2)));
        _productUnits[key]=(defaultUnit['unit_name']??product['unit']??'وحدة').toString();
        _productQuality[key]='good';
        _productNegotiable[key]=false;
      } else {
        selectedProducts.remove(key);
      }
    }
    selectAllProducts=_marketProducts.isNotEmpty&&selectedProducts.length==_marketProducts.length;
  }

  Future<void> _toggleMarketFavorite(String productId) async {
    if(productId.isEmpty||_favoriteUpdatingIds.contains(productId)) return;
    final wasFavorite=_marketFavoriteIds.contains(productId);
    setState(() {
      _favoriteUpdatingIds.add(productId);
      if(wasFavorite){_marketFavoriteIds.remove(productId);}else{_marketFavoriteIds.add(productId);}
    });
    try {
      await FavoriteService().setProductFavorite(productId:productId,favorite:!wasFavorite);
    } catch (_) {
      if(mounted) setState(() {
        if(wasFavorite){_marketFavoriteIds.add(productId);}else{_marketFavoriteIds.remove(productId);}
      });
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content:Text('تعذر تحديث المفضلة. تأكد من تسجيل الدخول.')),
      );
    } finally {
      if(mounted) setState(()=>_favoriteUpdatingIds.remove(productId));
    }
  }

  void _adjustMarketQuantity(String key, double delta) {
    final controller=_productQuantities[key];
    if(controller==null) return;
    final current=double.tryParse(controller.text.trim())??1;
    final next=(current+delta).clamp(1,999999);
    controller.text=next.toStringAsFixed(next==next.roundToDouble()?0:3);
  }

  Widget _marketBrandNode(String brand, List<Map<String,dynamic>> products) {
    final key='brand:'+brand+':'+products.map((p)=>(p['id']??'').toString()).join(',');
    final expanded=_expandedBrandKeys.contains(key);
    final selectedCount=products.where((product) {
      final id=(product['id']??'').toString();
      final productKey=id.isEmpty?(product['name']??'').toString():id;
      return selectedProducts.contains(productKey);
    }).length;
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 16),
      child: Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFFFF27C3).withValues(alpha:.045),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(children:[
            Checkbox(
              tristate: true,
              value: selectedCount==0 ? false : selectedCount==products.length ? true : null,
              onChanged: (value) => setState(() => _selectMarketProducts(products,value==true)),
            ),
            IconButton(
              tooltip: expanded ? 'طي الماركة' : 'فتح الماركة',
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() => expanded ? _expandedBrandKeys.remove(key) : _expandedBrandKeys.add(key)),
              icon: Icon(expanded?Icons.expand_more:Icons.chevron_left,color:const Color(0xFFFF27C3),size:18),
            ),
            Expanded(child: InkWell(
              onTap:()=>setState(()=>expanded?_expandedBrandKeys.remove(key):_expandedBrandKeys.add(key)),
              child: Text(brand,style:const TextStyle(color:Color(0xFFFF27C3),fontWeight:FontWeight.w800)),
            )),
            Text('$selectedCount/${products.length}',style:const TextStyle(fontSize:10,color:Colors.black54)),
            TextButton(onPressed:()=>setState(()=>_selectMarketProducts(products,true)),child:const Text('تحديد')),
          ]),
        ),
        if(expanded)...products.map(_marketProductNode),
      ]),
    );
  }

  Widget _marketProductNode(Map<String,dynamic> product) {
    final id=(product['id']??'').toString();
    final name=(product['name']??'').toString();
    final key=id.isEmpty?name:id;
    final selected=selectedProducts.contains(key);
    final imageBytes=_marketImageBytes(product['image_data']);
    final units=_marketUnitOptions(product);
    final originalBasePrice=_marketNumber(product['base_price']??product['price']);
    final offerBasePrice=_marketOfferPrices[id];
    final hasOffer=offerBasePrice!=null&&offerBasePrice>0&&offerBasePrice<originalBasePrice;
    final effectiveBasePrice=hasOffer?offerBasePrice:originalBasePrice;
    final selectedBasePrice=_productBasePrices[key]??effectiveBasePrice;
    final selectedFactor=_productUnitFactors[key]??_marketNumber(units.first['conversion_factor'],1);
    final selectedUnit=_productUnits[key]??(units.first['unit_name']??product['unit']??'وحدة').toString();
    final displayPrice=selectedBasePrice*selectedFactor;
    final enteredUnitPrice=double.tryParse(_productPrices[key]?.text.trim()??'')??displayPrice;
    final weight=_marketNumber(product['weight_kg']);
    final reorderLevel=_marketNumber(product['reorder_level']);
    final innerCount=_marketNumber(units.firstWhere(
      (unit)=>(unit['unit_name']??'').toString()==selectedUnit,
      orElse:()=>units.first,
    )['inner_quantity']??selectedFactor,selectedFactor);
    final dimensions=[
      if(_marketNumber(product['length_cm'])>0)'طول ${_marketNumber(product['length_cm']).toStringAsFixed(1)} سم',
      if(_marketNumber(product['width_cm'])>0)'عرض ${_marketNumber(product['width_cm']).toStringAsFixed(1)} سم',
      if(_marketNumber(product['height_cm'])>0)'ارتفاع ${_marketNumber(product['height_cm']).toStringAsFixed(1)} سم',
    ].join(' • ');
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Row(children:[
        Checkbox(visualDensity:VisualDensity.compact,value:selected,onChanged:(value)=>setState(()=>_selectMarketProducts([product],value==true))),
        ClipRRect(borderRadius:BorderRadius.circular(8),child:Container(width:48,height:48,color:Colors.white,child:imageBytes!=null?Image.memory(imageBytes,fit:BoxFit.cover):((product['image_url']??'').toString().trim().isEmpty?const Icon(Icons.inventory_2_outlined,color:purple):Image.network(product['image_url'].toString(),fit:BoxFit.cover,errorBuilder:(_,__,___)=>const Icon(Icons.inventory_2_outlined,color:purple))))),
        const SizedBox(width:7),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(name,style:const TextStyle(fontWeight:FontWeight.w800)),
          Text('كود: ${product['item_code']??'—'} • الوحدة الأساسية: ${product['unit']??'وحدة'}',style:const TextStyle(fontSize:10,color:Colors.black54)),
          if(weight>0||dimensions.isNotEmpty||reorderLevel>0) Text([if(weight>0)'الوزن ${weight.toStringAsFixed(2)} كجم',if(dimensions.isNotEmpty)dimensions,if(reorderLevel>0)'حد إعادة الطلب ${reorderLevel.toStringAsFixed(2)}'].join(' • '),style:const TextStyle(fontSize:10,color:Colors.black54)),
        ])),
        IconButton(tooltip:_marketFavoriteIds.contains(id)?'إزالة من المفضلة':'إضافة للمفضلة',onPressed:_favoriteUpdatingIds.contains(id)?null:()=>_toggleMarketFavorite(id),icon:Icon(_marketFavoriteIds.contains(id)?Icons.favorite:Icons.favorite_border,color:_marketFavoriteIds.contains(id)?Colors.red:purple,size:20)),
        IconButton(tooltip:selected?'إزالة من الطلب':'إضافة للطلب',onPressed:()=>setState(()=>_selectMarketProducts([product],!selected)),icon:Icon(selected?Icons.shopping_cart_checkout:Icons.add_shopping_cart,color:orange,size:21)),
      ]),
      Padding(padding:const EdgeInsetsDirectional.only(start:42,end:4,bottom:4),child:Wrap(spacing:8,runSpacing:3,crossAxisAlignment:WrapCrossAlignment.center,children:[
        if(hasOffer)Container(padding:const EdgeInsets.symmetric(horizontal:7,vertical:3),decoration:BoxDecoration(color:orange.withValues(alpha:.15),borderRadius:BorderRadius.circular(6)),child:const Text('عرض خاص',style:TextStyle(color:Color(0xFF9A5700),fontWeight:FontWeight.w800,fontSize:10))),
        Text('السعر الأساسي: ',style:const TextStyle(fontSize:10,color:Colors.black54)),
        if(hasOffer)Text('${(originalBasePrice*selectedFactor).toStringAsFixed(2)} ج.م',style:const TextStyle(fontSize:11,color:Colors.black54,decoration:TextDecoration.lineThrough)),
        Text('${(effectiveBasePrice*selectedFactor).toStringAsFixed(2)} ج.م',style:TextStyle(fontSize:12,fontWeight:FontWeight.w900,color:hasOffer?Colors.green.shade800:purple)),
        Text('سعر الوحدة الصغرى: ${effectiveBasePrice.toStringAsFixed(2)} ج.م',style:const TextStyle(fontSize:10,color:Colors.black54)),
      ])),
      if(selected)Padding(padding:const EdgeInsetsDirectional.only(start:42,bottom:9,end:4),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Wrap(spacing:8,runSpacing:7,crossAxisAlignment:WrapCrossAlignment.center,children:[
          SizedBox(width:170,child:DropdownButtonFormField<String>(
            value:units.any((unit)=>(unit['unit_name']??'').toString()==selectedUnit)?selectedUnit:(units.first['unit_name']??product['unit']??'وحدة').toString(),
            isExpanded:true,
            decoration:const InputDecoration(labelText:'الوحدة',isDense:true,border:OutlineInputBorder()),
            items:units.map((unit){
              final unitName=(unit['unit_name']??'وحدة').toString();
              final factor=_marketNumber(unit['conversion_factor'],1);
              final count=_marketNumber(unit['inner_quantity'],factor);
              final level=(unit['display_level']??'').toString();
              final label='$unitName ${level.isEmpty?'':'• $level'}${factor>1?' (${count.toStringAsFixed(count==count.roundToDouble()?0:2)} × ${product['unit']??'وحدة'})':''}';
              return DropdownMenuItem<String>(value:unitName,child:Text(label,overflow:TextOverflow.ellipsis));
            }).toList(),
            onChanged:(value){
              if(value==null)return;
              final chosen=units.firstWhere((unit)=>(unit['unit_name']??'').toString()==value,orElse:()=>units.first);
              final factor=_marketNumber(chosen['conversion_factor'],1);
              setState((){
                _productUnits[key]=value;
                _productUnitFactors[key]=factor;
                _productPrices[key]?.text=(selectedBasePrice*factor).toStringAsFixed(2);
              });
            },
          )),
          SizedBox(width:155,child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            const Text('الكمية',style:TextStyle(fontSize:10,color:Colors.black54)),
            Row(mainAxisSize:MainAxisSize.min,children:[
              IconButton(visualDensity:VisualDensity.compact,constraints:const BoxConstraints(minWidth:30,minHeight:30),padding:EdgeInsets.zero,onPressed:()=>setState(()=>_adjustMarketQuantity(key,-1)),icon:const Icon(Icons.remove_circle_outline,size:19)),
              SizedBox(width:66,child:TextField(controller:_productQuantities[key],keyboardType:const TextInputType.numberWithOptions(decimal:true),textAlign:TextAlign.center,decoration:const InputDecoration(hintText:'1',isDense:true,border:OutlineInputBorder(),contentPadding:EdgeInsets.symmetric(horizontal:4,vertical:7)))),
              IconButton(visualDensity:VisualDensity.compact,constraints:const BoxConstraints(minWidth:30,minHeight:30),padding:EdgeInsets.zero,onPressed:()=>setState(()=>_adjustMarketQuantity(key,1)),icon:const Icon(Icons.add_circle_outline,size:19)),
            ]),
          ])),
          SizedBox(width:135,child:TextField(controller:_productPrices[key],keyboardType:const TextInputType.numberWithOptions(decimal:true),onChanged:(_)=>setState((){}),decoration:const InputDecoration(labelText:'سعر الوحدة المحددة',isDense:true,border:OutlineInputBorder()))),
        ]),
        Text('عدد الوحدات الداخلية: ${innerCount.toStringAsFixed(innerCount==innerCount.roundToDouble()?0:2)} • السعر المحسوب للوحدة الصغرى: ${(enteredUnitPrice/selectedFactor).toStringAsFixed(2)} ج.م',style:const TextStyle(fontSize:10,color:Colors.black54)),
        Wrap(spacing:8,runSpacing:4,children:[
          FilterChip(label:const Text('قابل للتفاوض'),selected:_productNegotiable[key]==true,onSelected:(value)=>setState(()=>_productNegotiable[key]=value)),
          FilterChip(label:const Text('صلاحية جيدة'),selected:(_productQuality[key]??'good')=='good',onSelected:(value)=>setState(()=>_productQuality[key]=value?'good':'near_expiry')),
          FilterChip(label:const Text('صلاحية قريبة'),selected:(_productQuality[key]??'good')=='near_expiry',onSelected:(value)=>setState(()=>_productQuality[key]=value?'near_expiry':'good')),
        ]),
      ])),
      if(selected&&type=='sell'&&(_productQuality[key]??'good')=='near_expiry')ListTile(contentPadding:const EdgeInsetsDirectional.only(start:42),dense:true,title:const Text('تاريخ انتهاء الصلاحية'),subtitle:Text(_productExpiryDates[key]?.toIso8601String().split('T').first??'مطلوب عند اختيار صلاحية قريبة'),trailing:IconButton(icon:const Icon(Icons.calendar_month),onPressed:()async{final now=DateTime.now();final d=await showDatePicker(context:context,firstDate:DateTime(now.year,now.month,now.day),lastDate:DateTime(2100),initialDate:_productExpiryDates[key]??now.add(const Duration(days:30)));if(d!=null)setState(()=>_productExpiryDates[key]=d);})),
    ]);
  }
  Future<void> savePost() async {
    if (titleController.text.trim().isEmpty ||
        detailsController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(silsilaText(silsilaText('أدخل عنوان الإعلان والتفاصيل.')))),
      );
      return;
    }

    final quantityText = quantityController.text.trim();
    final priceText = priceController.text.trim();
    final contactText = contactPhoneController.text.trim();
    final normalizedContact = contactText.isEmpty ? null : normalizePhoneForAuth(contactText);
    final quantity = quantityText.isEmpty ? null : double.tryParse(quantityText);
    final targetPrice = priceText.isEmpty ? null : double.tryParse(priceText);
    if (contactText.isNotEmpty &&
        !RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(normalizedContact ?? '')) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(silsilaText(silsilaText('أدخل رقم تواصل صحيحًا أو اترك الحقل فارغًا.')))),
      );
      return;
    }
    if ((quantityText.isNotEmpty && (quantity == null || !quantity.isFinite || quantity <= 0)) ||
        (priceText.isNotEmpty && (targetPrice == null || !targetPrice.isFinite || targetPrice < 0))) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(silsilaText(silsilaText('راجع الكمية والسعر؛ يجب إدخال أرقام صحيحة.')))),
      );
      return;
    }

    final itemsData = <Map<String,dynamic>>[];
    for (final selectedKey in selectedProducts) {
      final matches = _marketProducts.where((p)=>(p['id']??'').toString()==selectedKey || ((p['id']??'').toString().isEmpty && (p['name']??'').toString()==selectedKey)).toList();
      final product = matches.isEmpty ? null : matches.first;
      final name = (product?['name'] ?? selectedKey).toString();
      final qtyText = _productQuantities[selectedKey]?.text.trim() ?? '1';
      final qty = double.tryParse(qtyText);
      final price = double.tryParse(_productPrices[selectedKey]?.text.trim() ?? '0');
      if (qty == null || !qty.isFinite || qty <= 0 || qty > 9999.999 ||
          ((qty * 1000).roundToDouble() - qty * 1000).abs() > 0.000001 ||
          price == null || !price.isFinite || price < 0) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('راجع كمية وسعر كل صنف؛ الكمية حتى 4 أرقام و3 منازل عشرية.')));
        return;
      }
      if (type == 'sell' && (_productQuality[selectedKey] ?? 'good') == 'near_expiry' && _productExpiryDates[selectedKey] == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('حدد تاريخ انتهاء الصلاحية للصنف: $name')),
        );
        return;
      }
      final unitFactor=(_productUnitFactors[selectedKey]??1).clamp(0.000001,1000000).toDouble();
      final smallUnitPrice=double.parse((price/unitFactor).toStringAsFixed(2));
      final selectedUnitName=_productUnits[selectedKey] ?? product?['unit'] ?? 'وحدة';
      final unitRows=(product?['units'] as List?)?.whereType<Map>().toList()??const <Map>[];
      final selectedUnitRow=unitRows.where((row)=>(row['unit_name']??'').toString()==selectedUnitName).toList();
      final innerQuantity=selectedUnitRow.isEmpty?unitFactor:_marketNumber(selectedUnitRow.first['inner_quantity'],unitFactor);
      final activeOffer=_marketOfferPrices[selectedKey];
      itemsData.add({
        'product_id':product?['id'],'product_name':name,'quantity':qty,
        'unit':selectedUnitName,
        'unit_factor':unitFactor,
        'base_unit_quantity':qty*unitFactor,
        'inner_quantity':innerQuantity,
        'base_unit':product?['unit'],
        'base_unit_price':smallUnitPrice,
        'small_unit_price':smallUnitPrice,
        'original_price':product==null?price:_marketNumber(product['base_price']??product['price'])*unitFactor,
        'offer_price':activeOffer==null?null:activeOffer*unitFactor,
        'is_offer':activeOffer!=null&&product!=null&&activeOffer<_marketNumber(product['base_price']??product['price']),
        'weight_kg':product?['weight_kg'],
        'price':price,
        'is_negotiable':_productNegotiable[selectedKey]??isNegotiable,
        'quality_preference':_productQuality[selectedKey]??'good',
        'expiry_condition_date':_productExpiryDates[selectedKey]?.toIso8601String().split('T').first,
      });
    }
    if (itemsData.isEmpty && selectedProducts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('اختر صنفًا واحدًا على الأقل.')));
      return;
    }
    setState(() => busy = true);
    try {
      final preview = await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
        title:Text(type=='buy'?'معاينة طلب عايز أشتري':type=='transfer'?'معاينة طلب عايز أنقل':'معاينة طلب عايز أبيع'),
        content:SizedBox(width:480,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text(titleController.text.trim(),style:const TextStyle(fontWeight:FontWeight.bold)),
          Text(detailsController.text.trim()),
          const Divider(),
          ...itemsData.map((item)=>ListTile(contentPadding:const EdgeInsets.all(0),title:Text(item['product_name'].toString()),subtitle:Text('${item['quantity']} ${item['unit']} • ${item['price']} ج.م'))),
        ]))),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('تعديل')),TextButton(onPressed:()=>Navigator.pop(ctx,null),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('تأكيد ونشر'))],
      ));
      if (preview != true) return;
      await TraderMarketService().createPost(
        title: titleController.text.trim(),
        description: [
          detailsController.text.trim(),
          if (itemsData.isNotEmpty) 'الأصناف: ' + itemsData.map((p)=>p['product_name'].toString()).join('، '),
        ].join('\n'),
        postType: type,
        activityType: 'مواد غذائية',
        quantity: itemsData.fold<double>(0,(sum,item)=>sum+(item['quantity'] as double)),
        unit: itemsData.length==1?itemsData.first['unit'] as String:null,
        targetPrice: itemsData.length==1?itemsData.first['price'] as double:targetPrice,
        governorate: governorateController.text.trim().isEmpty ? null : governorateController.text.trim(),
        category: categoryController.text.trim().isEmpty ? null : categoryController.text.trim(),
        contactPhone: (_publisherProfile['phone'] ?? '').toString().trim().isEmpty ? null : normalizePhoneForAuth((_publisherProfile['phone'] ?? '').toString()),
        durationHours: 24,
        requestedAt: type == 'transfer' ? _transportAt : null,
        itemsData: itemsData,
        qualityPreference: itemsData.any((item)=>item['quality_preference']=='near_expiry') ? 'near_expiry' : 'good',
        expiryConditionDate: null,
        sellerBuyerRole: type == 'transfer' ? transferActor : null,
        freightPayer: type == 'transfer' ? freightPayer : null,
        freightCollectionPoint: type == 'transfer' ? freightPoint : null,
        pickupLocation: pickupLocationController.text.trim(),
        deliveryLocation: deliveryLocationController.text.trim(),
        isNegotiable: isNegotiable,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تم نشر الطلب وتسجيل وقت النشر.')));
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(silsilaText(silsilaText('تعذر نشر الإعلان. تأكد من تسجيل الدخول وإعداد قاعدة البيانات.'))),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(width:double.infinity,padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:type=='buy'?purple:type=='transfer'?const Color(0xFFFF27C3):orange,borderRadius:BorderRadius.circular(14)),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Text(type=='buy'?'عايز أشتري':type=='transfer'?'عايز أنقل':'عايز أبيع',textAlign:TextAlign.center,style:const TextStyle(color:Colors.white,fontWeight:FontWeight.bold,fontSize:18)),
            const SizedBox(height:9),
            Row(crossAxisAlignment:CrossAxisAlignment.center,children:[
              ClipRRect(borderRadius:BorderRadius.circular(12),child:Container(width:58,height:58,color:Colors.white,child:(_publisherProfile['avatar_url']??'').toString().trim().isEmpty?const Icon(Icons.person,color:purple,size:34):Image.network(_publisherProfile['avatar_url'].toString(),fit:BoxFit.cover,errorBuilder:(_,__,___)=>const Icon(Icons.person,color:purple,size:34)))),
              const SizedBox(width:9),
              Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Text((_publisherProfile['full_name']??'حساب المستخدم').toString(),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w800)),
                Text([_publisherProfile['governorate'],_publisherProfile['district'],_publisherProfile['area'],_publisherProfile['address']].where((v)=>v!=null&&v.toString().trim().isNotEmpty).join(' - '),maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontSize:10)),
                Wrap(spacing:12,children:[Text('موبايل 1: '+(_publisherProfile['phone']??'—').toString(),style:const TextStyle(color:Colors.white,fontSize:10)),Text('موبايل 2: '+(_publisherProfile['whatsapp_phone']??'—').toString(),style:const TextStyle(color:Colors.white,fontSize:10))]),
              ])),
              const SizedBox(width:10),
              Column(crossAxisAlignment:CrossAxisAlignment.end,children:[
                Text(_publisherAccountLabel,style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w900)),
                Text(_publisherClassification,style:const TextStyle(color:Colors.white,fontSize:10)),
              ]),
            ]),
          ])),
          const SizedBox(height: 12),
          TextField(controller: titleController, decoration: const InputDecoration(labelText: 'عنوان الطلب')),
          const SizedBox(height: 10),
          TextField(
            controller: detailsController,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'الملاحظات أو التفاصيل'),
          ),
          if (_marketCatalogError != null) Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Text(_marketCatalogError!,style:const TextStyle(color:Colors.red,fontSize:12))),
          if (widget.availableProducts.isNotEmpty || _marketProducts.isNotEmpty || _marketCategories.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: Text(silsilaText(silsilaText('اختيار الأصناف')), style: TextStyle(fontWeight: FontWeight.bold))),
              TextButton(
                onPressed: () => setState(() {
                  selectAllProducts = !selectAllProducts;
                  selectedProducts.clear();
                  if(selectAllProducts) { if(_marketProducts.isNotEmpty) { _selectMarketProducts(_marketProducts,true); } else { selectedProducts.addAll(widget.availableProducts.map((p)=>p.name)); } }
                }),
                child: Text(selectAllProducts ? 'إلغاء تحديد الكل' : 'تحديد الكل'),
              ),
            ]),
            if (_marketCategories.isNotEmpty) ..._marketCategories.where((category) { final parentId=_marketCategoryParentId(category); return parentId==null || !_marketCategories.any((candidate)=>_marketCategoryId(candidate)==parentId); }).map((category) => _marketCategoryNode(category, 0))
            else if (_marketProducts.isNotEmpty) ..._marketProducts.map(_marketProductNode)
            else ...widget.availableProducts.map((product) => CheckboxListTile(dense:true,contentPadding:const EdgeInsets.all(0),value:selectedProducts.contains(product.name),title:Text(product.name),subtitle:Text(product.category),onChanged:(checked)=>setState((){if(checked==true){selectedProducts.add(product.name);}else{selectedProducts.remove(product.name);}selectAllProducts=selectedProducts.length==widget.availableProducts.length;}))),
          ],
          const SizedBox(height: 12),

          const SizedBox(height: 12),
          TextField(
            controller: quantityController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'الكمية (اختياري)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: unitController,
            decoration: const InputDecoration(labelText: 'وحدة القياس (كرتونة، كيلو...)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: priceController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: type == 'buy' ? 'السعر المستهدف بالجنيه (اختياري)' : 'سعر العرض بالجنيه (اختياري)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: categoryController,
            decoration: const InputDecoration(labelText: 'القسم أو الصنف (اختياري)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: governorateController,
            decoration: const InputDecoration(labelText: 'المحافظة (اختياري)'),
          ),
          const SizedBox(height: 12),
          const SizedBox(height: 8),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: isNegotiable, onChanged: (value) => setState(() => isNegotiable = value), title: Text(silsilaText(silsilaText('السعر قابل للتفاوض البسيط'))), subtitle: Text(silsilaText(silsilaText('يمكن للطرف الآخر إرسال سعر مقترح للموافقة أو الرفض أو التعديل.')))),
          if (type == 'transfer') ...[
            const SizedBox(height: 8),
            const Text('بيانات النقل', style: TextStyle(color: Color(0xFFFF27C3), fontWeight: FontWeight.bold)),
            ListTile(contentPadding:const EdgeInsets.all(0),title:const Text('موعد النقل المطلوب'),subtitle:Text(_transportAt==null?'حدد تاريخ ووقت التحميل':_transportAt!.toLocal().toString()),trailing:IconButton(icon:const Icon(Icons.schedule),onPressed:()async{final d=await showDatePicker(context:context,firstDate:DateTime.now(),lastDate:DateTime(2100),initialDate:_transportAt??DateTime.now());if(d==null||!mounted)return;final t=await showTimePicker(context:context,initialTime:TimeOfDay.fromDateTime(_transportAt??DateTime.now()));if(t!=null)setState(()=>_transportAt=DateTime(d.year,d.month,d.day,t.hour,t.minute));})),
            DropdownButtonFormField<String>(value:transferActor,decoration:const InputDecoration(labelText:'مقدم الطلب بصفته'),items:const [DropdownMenuItem(value:'seller',child:Text('البائع')),DropdownMenuItem(value:'buyer',child:Text('المشتري'))],onChanged:(v)=>setState(()=>transferActor=v??'seller')),
            DropdownButtonFormField<String>(value:freightPayer,decoration:const InputDecoration(labelText:'النولون على'),items:const [DropdownMenuItem(value:'seller',child:Text('البائع')),DropdownMenuItem(value:'buyer',child:Text('المشتري'))],onChanged:(v)=>setState(()=>freightPayer=v??'seller')),
            DropdownButtonFormField<String>(value:freightPoint,decoration:const InputDecoration(labelText:'وقت حساب النولون'),items:const [DropdownMenuItem(value:'loading',child:Text('وقت التحميل')),DropdownMenuItem(value:'unloading',child:Text('وقت التنزيل'))],onChanged:(v)=>setState(()=>freightPoint=v??'loading')),
            TextField(controller:pickupLocationController,decoration:const InputDecoration(labelText:'مكان التحميل')),
            TextField(controller:deliveryLocationController,decoration:const InputDecoration(labelText:'مكان التنزيل')),
          ],

          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy ? null : savePost,
            child: Text(busy ? 'جارٍ الحفظ...' : 'حفظ ومعاينة الطلب'),
          ),
        ],
      );
}


class MyMarketPostsScreen extends StatefulWidget {
  const MyMarketPostsScreen({super.key});
  @override State<MyMarketPostsScreen> createState() => _MyMarketPostsScreenState();
}
class _MyMarketPostsScreenState extends State<MyMarketPostsScreen> {
  final _service = TraderMarketService();
  late Future<List<Map<String,dynamic>>> _future;
  bool _admin = false;
  @override void initState() { super.initState(); _future = _load(); }
  Future<List<Map<String,dynamic>>> _load() async {
    final db = database;
    if (db == null) return [];
    final profile = await db.from('profiles').select('role,account_type').eq('id',db.auth.currentUser!.id).maybeSingle();
    _admin = profile?['role'] == 'admin' || profile?['role'] == 'super_admin' || profile?['account_type'] == 'إدارة نشاط';
    return _admin ? _service.getAllPostsForModeration() : _service.getMyPostHistory();
  }
  Future<void> _reload() async { final f=_load(); setState(()=>_future=f); try { await f; } catch (_) {} }
  Future<void> _extend(Map<String,dynamic> post) async {
    final maximumHours = await _service.getMaximumDurationHours(
      postType: (post['post_type'] ?? 'buy').toString(),
      ownerId: _admin ? (post['user_id'] ?? '').toString() : null,
    );
    final ctl=TextEditingController(text:maximumHours.toString());
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('زيادة مدة عرض الطلب'),content:TextField(controller:ctl,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:'عدد الساعات الإضافية (الحد الأقصى $maximumHours ساعة)')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('تأكيد'))]));
    final hours=int.tryParse(ctl.text.trim())??0; ctl.dispose();
    if(ok!=true)return;
    try { if (_admin) { await _service.extendPostForModeration(post['id'].toString(),hours); } else { await _service.extendPost(post['id'].toString(),hours); } await _reload(); } catch(e) { if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر تمديد الطلب: '+e.toString()))); }
  }
  Future<void> _delete(Map<String,dynamic> post) async {
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('حذف الطلب'),content:const Text('سيتم حذف الطلب نهائيًا. هل تريد المتابعة؟'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('حذف'))]));
    if(ok!=true)return;
    try { await _service.deletePost(post['id'].toString()); await _reload(); } catch(e) { if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر الحذف: '+e.toString()))); }
  }
  Future<void> _edit(Map<String,dynamic> post) async {
    final title=TextEditingController(text:(post['title']??'').toString());
    final details=TextEditingController(text:(post['description']??'').toString());
    final items=(post['items_data'] as List? ?? const []).whereType<Map>().map((e)=>Map<String,dynamic>.from(e)).toList();
    final quantities=<TextEditingController>[];
    final prices=<TextEditingController>[];
    final units=<TextEditingController>[];
    for(final item in items){
      quantities.add(TextEditingController(text:(item['quantity']??'').toString()));
      prices.add(TextEditingController(text:(item['price']??'').toString()));
      units.add(TextEditingController(text:(item['unit']??'كبري').toString()));
    }
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('تعديل طلب سوق التجار'),
      content:SizedBox(width:520,height:520,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:title,decoration:const InputDecoration(labelText:'عنوان الطلب')),
        TextField(controller:details,maxLines:3,decoration:const InputDecoration(labelText:'التفاصيل')),
        if(items.isNotEmpty)const Divider(),
        ...List.generate(items.length,(i)=>Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text((items[i]['product_name']??'صنف').toString(),style:const TextStyle(fontWeight:FontWeight.bold)),
          Row(children:[
            Expanded(child:TextField(controller:quantities[i],keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'الكمية'))),
            const SizedBox(width:6),
            Expanded(child:TextField(controller:units[i],decoration:const InputDecoration(labelText:'الوحدة'))),
            const SizedBox(width:6),
            Expanded(child:TextField(controller:prices[i],keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'السعر'))),
          ]),
        ]))),
      ]))),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('حفظ التعديل'))],
    ));
    if(ok!=true){title.dispose();details.dispose();for(final x in [...quantities,...prices,...units]){x.dispose();}return;}
    try {
      for(var i=0;i<items.length;i++){
        final q=double.tryParse(quantities[i].text.trim()),p=double.tryParse(prices[i].text.trim());
        if(q==null||!q.isFinite||q<=0||q>9999.999||((q*1000).roundToDouble()-q*1000).abs()>0.000001||p==null||!p.isFinite||p<0||units[i].text.trim().isEmpty)throw ArgumentError('راجع كمية ووحدة وسعر الصنف '+(items[i]['product_name']??'').toString());
        items[i]['quantity']=q;items[i]['price']=p;items[i]['unit']=units[i].text.trim();
      }
      if(_admin) await _service.updatePostForModeration(postId:post['id'].toString(),title:title.text,description:details.text,itemsData:items);
      else await _service.updatePostDetails(postId:post['id'].toString(),title:title.text,description:details.text,itemsData:items);
      await _reload();
    } catch(e) { if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر تعديل الطلب: '+e.toString()))); }
    title.dispose();details.dispose();for(final x in [...quantities,...prices,...units]){x.dispose();}
  }
  Future<void> _adminDelete(Map<String,dynamic> post) async {
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('حذف طلب من السوق'),content:const Text('تأكيد حذف الطلب من سوق التجار؟'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('حذف'))]));
    if(ok!=true)return;
    try{await _service.deletePostForModeration(post['id'].toString());await _reload();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر حذف الطلب: '+e.toString())));}
  }
  Future<void> _moderate(Map<String,dynamic> post,bool publish) async {
    try { await _service.moderatePost(post['id'].toString(),publish:publish); await _reload(); } catch(e) { if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر تحديث حالة الطلب: '+e.toString()))); }
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(_admin?'مراقبة سوق التجار':'إدارة طلباتي'),backgroundColor:purple,foregroundColor:Colors.white,actions:[IconButton(onPressed:_reload,icon:const Icon(Icons.refresh))]),body:FutureBuilder<List<Map<String,dynamic>>>(future:_future,builder:(context,snapshot){
    if(snapshot.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
    if(snapshot.hasError)return Center(child:Text('تعذر تحميل السجل: '+snapshot.error.toString()));
    final rows=snapshot.data??[];
    if(rows.isEmpty)return const Center(child:Text('لا توجد طلبات محفوظة في السجل.'));
    return ListView.builder(padding:const EdgeInsets.all(12),itemCount:rows.length,itemBuilder:(context,i){
      final p=rows[i], type=(p['post_type']??'').toString(), color=type=='sell'?orange:type=='transfer'?const Color(0xFFFF27C3):purple;
      final expired=DateTime.tryParse((p['expires_at']??'').toString())?.isBefore(DateTime.now())??false;
      return Card(child:Padding(padding:const EdgeInsets.all(10),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text(type=='sell'?'عايز أبيع':type=='transfer'?'عايز أنقل':'عايز أشتري',style:TextStyle(color:color,fontWeight:FontWeight.bold)),
        Text((p['title']??'').toString(),style:const TextStyle(fontWeight:FontWeight.bold)),
        Text('تاريخ النشر: '+(p['published_at']??p['created_at']??'—').toString()),
        Text(expired?'انتهت مدة العرض':'الحالة: '+(p['status']??'نشط').toString()),
        Wrap(spacing:6,children:[
          OutlinedButton(onPressed:()=>_edit(p),child:const Text('تعديل')),
          OutlinedButton(onPressed:()=>_extend(p),child:const Text('زيادة المدة / إعادة النشر')),
          if(!_admin) OutlinedButton(onPressed:()=>_delete(p),child:const Text('حذف')),
          if(_admin) FilledButton(onPressed:()=>_moderate(p,true),child:const Text('إعادة النشر')),
          if(_admin) OutlinedButton(onPressed:()=>_moderate(p,false),child:const Text('إيقاف / أرشفة')),
          if(_admin) OutlinedButton(onPressed:()=>_adminDelete(p),child:const Text('حذف نهائي')), 
        ]),
      ])));
    });
  }));
}


class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late Future<List<Map<String, dynamic>>> notificationsFuture;

  @override
  void initState() {
    super.initState();
    notificationsFuture = NotificationService().getMyNotifications();
  }

  Future<void> reload() async {
    final nextRequest = NotificationService().getMyNotifications();
    setState(() => notificationsFuture = nextRequest);

    // يظل الخطأ ظاهرًا في FutureBuilder دون استثناء غير معالج
    // عند السحب للتحديث أو الضغط على إعادة المحاولة.
    try {
      await nextRequest;
    } catch (_) {
      // يعرض FutureBuilder حالة الخطأ ورسالة إعادة المحاولة.
    }
  }

  Future<void> markRead(String id) async {
    try {
      await NotificationService().markAsRead(id);
      await reload();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(silsilaText(silsilaText('تعذر تحديث الإشعار.')))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: notificationsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: purple));
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.notifications_off_outlined, size: 56, color: purple),
                  Text(silsilaText(silsilaText('سجّل الدخول لعرض إشعارات حسابك.'))),
                  TextButton(onPressed: reload, child: Text(silsilaText(silsilaText('إعادة المحاولة')))),
                ],
              ),
            ),
          );
        }
        final notifications = snapshot.data ?? const <Map<String, dynamic>>[];
        if (notifications.isEmpty) {
          return RefreshIndicator(
            onRefresh: reload,
            child: ListView(
              children: [
                SizedBox(height: 100),
                Icon(Icons.notifications_none, size: 62, color: purple),
                SizedBox(height: 12),
                Center(child: Text(silsilaText(silsilaText('لا توجد إشعارات جديدة.')))),
              ],
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () async {
                    try {
                      await NotificationService().markAllAsRead();
                      await reload();
                    } catch (_) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(silsilaText(silsilaText('تعذر تحديث الإشعارات.')))),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.done_all),
                  label: Text(silsilaText(silsilaText('تعليم الكل كمقروء'))),
                ),
              ),
              ...notifications.map((item) {
                final id = (item['id'] ?? '').toString();
                final isRead = item['is_read'] == true;
                final title = (item['title'] ?? 'إشعار').toString();
                final body = (item['body'] ?? '').toString();
                final date = item['created_at']?.toString() ?? '';
                return Card(
                  color: isRead ? Colors.white : const Color(0xFFF3ECFA),
                  child: ListTile(
                    leading: Icon(
                      isRead ? Icons.notifications_none : Icons.notifications_active,
                      color: isRead ? Colors.blueGrey : purple,
                    ),
                    title: Text(title, style: TextStyle(fontWeight: isRead ? FontWeight.normal : FontWeight.bold)),
                    subtitle: Text([body, if (date.isNotEmpty) date.split('T').first].where((v) => v.isNotEmpty).join('\n')),
                    trailing: isRead ? null : IconButton(
                      tooltip: 'تعليم كمقروء',
                      onPressed: id.isEmpty ? null : () => markRead(id),
                      icon: const Icon(Icons.done),
                    ),
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }
}

class ProfileEditorScreen extends StatefulWidget {
  const ProfileEditorScreen({super.key});

  @override
  State<ProfileEditorScreen> createState() => _ProfileEditorScreenState();
}

class _ProfileEditorScreenState extends State<ProfileEditorScreen> {
  final formKey = GlobalKey<FormState>();
  final nameController = TextEditingController();
  final whatsappController = TextEditingController();
  final districtController = TextEditingController();
  final areaController = TextEditingController();
  final addressController = TextEditingController();
  final service = ProfileService();
  String activity = 'مواد غذائية';
  String governorate = 'القاهرة';
  bool loading = true;
  bool saving = false;
  String? loadError;

  @override
  void initState() {
    super.initState();
    loadProfile();
  }

  @override
  void dispose() {
    nameController.dispose();
    whatsappController.dispose();
    districtController.dispose();
    areaController.dispose();
    addressController.dispose();
    super.dispose();
  }

  Future<void> loadProfile() async {
    try {
      final profile = await service.getMyProfile();
      if (profile != null) {
        nameController.text = (profile['full_name'] ?? '').toString();
        whatsappController.text = (profile['whatsapp_phone'] ?? '').toString();
        districtController.text = (profile['district'] ?? '').toString();
        areaController.text = (profile['area'] ?? '').toString();
        addressController.text = (profile['address'] ?? '').toString();
        final savedActivity = (profile['activity_type'] ?? '').toString();
        if (activityTypes.contains(savedActivity)) activity = savedActivity;
        final savedGovernorate = (profile['governorate'] ?? '').toString();
        if (egyptGovernorates.contains(savedGovernorate)) {
          governorate = savedGovernorate;
        }
      }
    } catch (_) {
      loadError = 'تعذر تحميل البيانات. تأكد من تسجيل الدخول.';
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> saveProfile() async {
    if (!formKey.currentState!.validate()) return;
    setState(() => saving = true);
    try {
      await service.saveMyProfile(
        fullName: nameController.text,
        activityType: activity,
        whatsappPhone: whatsappController.text.trim().isEmpty
            ? null
            : normalizePhoneForAuth(whatsappController.text),
        governorate: governorate,
        district: districtController.text,
        area: areaController.text,
        address: addressController.text,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(silsilaText(silsilaText('تم حفظ بيانات الحساب.')))),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(silsilaText(silsilaText('تعذر حفظ البيانات. تأكد من تسجيل الدخول وصلاحيات الحساب.')))),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(child: CircularProgressIndicator(color: purple));
    }
    if (loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.person_off_outlined, size: 58, color: purple),
              Text(loadError!, textAlign: TextAlign.center),
              TextButton(onPressed: () => setState(() { loading = true; loadError = null; loadProfile(); }), child: Text(silsilaText(silsilaText('إعادة المحاولة')))),
            ],
          ),
        ),
      );
    }
    return Form(
      key: formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Icon(Icons.manage_accounts_outlined, size: 58, color: purple),
          const SizedBox(height: 8),
          Text(silsilaText(silsilaText('بيانات الحساب')), textAlign: TextAlign.center, style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
          const SizedBox(height: 18),
          TextFormField(
            controller: nameController,
            decoration: const InputDecoration(labelText: 'الاسم أو اسم النشاط'),
            validator: requiredValidator,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: activity,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'نوع النشاط'),
            items: activityTypes.map((item) => DropdownMenuItem(value: item, child: Text(item))).toList(),
            onChanged: (value) => setState(() => activity = value ?? activity),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: whatsappController,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'رقم واتساب'),
            validator: (value) {
              final input = value?.trim() ?? '';
              if (input.isEmpty) return null;
              final normalized = normalizePhoneForAuth(input);
              if (!RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(normalized)) {
                return 'أدخل رقم واتساب صحيحًا';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: governorate,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'المحافظة'),
            
                items: egyptGovernorates
                .map((item) => DropdownMenuItem(value: item, child: Text(item)))
                .toList(),
            onChanged: (value) => setState(() => governorate = value ?? governorate),
          ),
          const SizedBox(height: 12),
          TextFormField(controller: districtController, decoration: const InputDecoration(labelText: 'المركز أو المدينة')),
          const SizedBox(height: 12),
          TextFormField(controller: areaController, decoration: const InputDecoration(labelText: 'القرية أو الحي')),
          const SizedBox(height: 12),
          TextFormField(
            controller: addressController,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'العنوان بالتفصيل'),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: saving ? null : saveProfile,
            icon: const Icon(Icons.save_outlined),
            label: Text(saving ? 'جارٍ الحفظ...' : 'حفظ البيانات'),
          ),
          const SizedBox(height: 8),
          Text(silsilaText(silsilaText('تغيير نوع الحساب وحالة الاعتماد ورقم الدخول يخضع لصلاحيات النظام.')),
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.black54, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class AddressBookScreen extends StatefulWidget {
  const AddressBookScreen({super.key});

  @override
  State<AddressBookScreen> createState() => _AddressBookScreenState();
}

class _AddressBookScreenState extends State<AddressBookScreen> {
  final service = AddressService();
  List<Map<String, dynamic>> addresses = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    loadAddresses();
  }

  Future<void> loadAddresses() async {
    try {
      final rows = await service.getAddresses();
      if (!mounted) return;
      setState(() { addresses = rows; error = null; });
    } catch (_) {
      if (!mounted) return;
      setState(() => error = 'سجّل الدخول لعرض عناوينك المحفوظة.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> editAddress({Map<String, dynamic>? existing}) async {
    final title = TextEditingController(text: (existing?['title'] ?? '').toString());
    final governorate = TextEditingController(text: (existing?['governorate'] ?? '').toString());
    final district = TextEditingController(text: (existing?['district'] ?? '').toString());
    final village = TextEditingController(text: (existing?['village'] ?? '').toString());
    final landmark = TextEditingController(text: (existing?['landmark'] ?? '').toString());
    final address = TextEditingController(text: (existing?['address'] ?? '').toString());
    bool isDefault = existing?['is_default'] == true;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'إضافة عنوان جديد' : 'تعديل العنوان'),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: title, decoration: const InputDecoration(labelText: 'اسم العنوان (المنزل، المخزن...)')),
            TextField(controller: governorate, decoration: const InputDecoration(labelText: 'المحافظة')),
            TextField(controller: district, decoration: const InputDecoration(labelText: 'المركز أو المدينة')),
            TextField(controller: village, decoration: const InputDecoration(labelText: 'القرية أو الحي')),
            TextField(controller: address, maxLines: 2, decoration: const InputDecoration(labelText: 'العنوان بالتفصيل')),
            TextField(controller: landmark, decoration: const InputDecoration(labelText: 'علامة مميزة (اختياري)')),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: isDefault,
              title: Text(silsilaText(silsilaText('جعله العنوان الافتراضي'))),
              onChanged: (value) => setDialogState(() => isDefault = value ?? false),
            ),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(silsilaText(silsilaText('إلغاء')))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(silsilaText(silsilaText('حفظ العنوان')))),
          ],
        ),
      ),
    );
    if (accepted == true) {
      try {
        final args = {
          'title': title.text,
          'governorate': governorate.text,
          'district': district.text,
          'village': village.text,
          'landmark': landmark.text,
          'address': address.text,
          'isDefault': isDefault,
        };
        if (existing == null) {
          await service.addAddress(
            title: args['title'] as String,
            governorate: args['governorate'] as String,
            address: args['address'] as String,
            district: args['district'] as String,
            village: args['village'] as String,
            landmark: args['landmark'] as String,
            isDefault: args['isDefault'] as bool,
          );
        } else {
          await service.updateAddress(
            addressId: existing['id'].toString(),
            title: args['title'] as String,
            governorate: args['governorate'] as String,
            address: args['address'] as String,
            district: args['district'] as String,
            village: args['village'] as String,
            landmark: args['landmark'] as String,
            isDefault: args['isDefault'] as bool,
          );
        }
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم حفظ العنوان.')))));
        await loadAddresses();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حفظ العنوان: $e')));
      }
    }
    title.dispose();
    governorate.dispose();
    district.dispose();
    village.dispose();
    landmark.dispose();
    address.dispose();
  }

  Future<void> deleteAddress(Map<String, dynamic> item) async {
    final title = (item['title'] ?? 'هذا العنوان').toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(silsilaText(silsilaText('تأكيد الحذف'))),
        content: Text('هل ترغب في حذف العنوان "$title"؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(silsilaText(silsilaText('لا'))),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(silsilaText(silsilaText('نعم'))),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await service.deleteAddress(item['id'].toString());
      await loadAddresses();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حذف العنوان: $e')));
    }
  }

  Future<void> makeDefault(Map<String, dynamic> item) async {
    try {
      await service.setDefaultAddress(item['id'].toString());
      await loadAddresses();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تعيين العنوان الافتراضي: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator(color: purple));
    return RefreshIndicator(
      onRefresh: loadAddresses,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          Expanded(child: Text(silsilaText(silsilaText('عناويني المحفوظة')), style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: purple))),
          FilledButton.icon(onPressed: () => editAddress(), icon: const Icon(Icons.add), label: Text(silsilaText(silsilaText('إضافة')))),
        ]),
        if (error != null) Padding(padding: const EdgeInsets.all(12), child: Text(error!)),
        if (addresses.isEmpty && error == null) Padding(padding: EdgeInsets.all(24), child: Text(silsilaText(silsilaText('لم تحفظ عناوين بعد.')), textAlign: TextAlign.center)),
        ...addresses.map((item) {
          final isDefault = item['is_default'] == true;
          final subtitle = [
            item['governorate'],
            item['district'],
            item['village'],
            item['address'],
            if ((item['landmark'] ?? '').toString().isNotEmpty) 'علامة مميزة: ${item['landmark']}',
          ].where((value) => value != null && value.toString().trim().isNotEmpty).join(' • ');
          return Card(
            color: Colors.white,
            child: ListTile(
              leading: Icon(isDefault ? Icons.location_on : Icons.location_on_outlined, color: isDefault ? orange : purple),
              title: Row(children: [
                Expanded(child: Text((item['title'] ?? 'عنوان').toString())),
                if (isDefault) Chip(label: Text(silsilaText(silsilaText('افتراضي')))),
              ]),
              subtitle: Text(subtitle),
              isThreeLine: true,
              trailing: PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'edit') editAddress(existing: item);
                  if (value == 'default') makeDefault(item);
                  if (value == 'delete') deleteAddress(item);
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'edit', child: Text(silsilaText(silsilaText('تعديل')))),
                  if (!isDefault) PopupMenuItem(value: 'default', child: Text(silsilaText(silsilaText('تعيين افتراضي')))),
                  PopupMenuItem(value: 'delete', child: Text(silsilaText(silsilaText('حذف')))),
                ],
              ),
            ),
          );
        }),
      ]),
    );
  }
}

class LoyaltyOverviewScreen extends StatefulWidget {
  const LoyaltyOverviewScreen({super.key});

  @override
  State<LoyaltyOverviewScreen> createState() => _LoyaltyOverviewScreenState();
}

class _LoyaltyOverviewScreenState extends State<LoyaltyOverviewScreen> {
  final service = LoyaltyService();
  late Future<Map<String, dynamic>> dataFuture;

  @override
  void initState() {
    super.initState();
    dataFuture = loadData();
  }

  Future<Map<String, dynamic>> loadData() async {
    final results = await Future.wait([
      service.getPointsBalance(),
      service.getPointsHistory(limit: 50),
      service.getMyGoals(),
    ]);
    return {
      'balance': results[0] as int,
      'history': results[1] as List<Map<String, dynamic>>,
      'goals': results[2] as List<Map<String, dynamic>>,
    };
  }

  Future<void> reload() async {
    setState(() => dataFuture = loadData());
    await dataFuture;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: dataFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: purple));
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.stars_outlined, size: 58, color: purple),
                Text(silsilaText(silsilaText('سجّل الدخول لعرض نقاط الولاء وأهدافك.')), textAlign: TextAlign.center),
                TextButton(onPressed: reload, child: Text(silsilaText(silsilaText('إعادة المحاولة')))),
              ]),
            ),
          );
        }
        final data = snapshot.data ?? const {};
        final balance = data['balance'] as int? ?? 0;
        final history = (data['history'] as List<Map<String, dynamic>>?) ?? const [];
        final goals = (data['goals'] as List<Map<String, dynamic>>?) ?? const [];
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [purple, Color(0xFF7026A8), pink]),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(silsilaText(silsilaText('رصيد نقاط سلسلة')), style: TextStyle(color: Colors.white70)),
                const SizedBox(height: 8),
                Text('$balance نقطة', style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Text(silsilaText(silsilaText('تابع تعاملاتك وأهدافك واستفد من برنامج الولاء.')), style: TextStyle(color: Colors.white)),
              ]),
            ),
            const SizedBox(height: 20),
            Text(silsilaText(silsilaText('أهدافي')), style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
            if (goals.isEmpty)
              Card(child: Padding(padding: EdgeInsets.all(16), child: Text(silsilaText(silsilaText('ستظهر أهدافك هنا عند إضافتها إلى حسابك.'))))),
            ...goals.map((goal) {
              final title = (goal['title'] ?? goal['name'] ?? 'هدف جديد').toString();
              final current = num.tryParse((goal['current_value'] ?? 0).toString()) ?? 0;
              final target = num.tryParse((goal['target_value'] ?? goal['target'] ?? 0).toString()) ?? 0;
              final progress = service.calculateGoalProgress(currentValue: current, targetValue: target);
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(value: progress / 100, color: orange, backgroundColor: purple.withValues(alpha: .1)),
                    const SizedBox(height: 6),
                    Text('$current من $target • ${progress.toStringAsFixed(0)}%'),
                  ]),
                ),
              );
            }),
            const SizedBox(height: 20),
            Text(silsilaText(silsilaText('سجل النقاط')), style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
            if (history.isEmpty)
              Card(child: Padding(padding: EdgeInsets.all(16), child: Text(silsilaText(silsilaText('لا توجد حركات نقاط مسجلة حتى الآن.'))))),
            ...history.map((entry) {
              final points = entry['points'] ?? 0;
              final description = (entry['description'] ?? 'حركة نقاط').toString();
              final date = entry['created_at']?.toString() ?? '';
              return Card(
                child: ListTile(
                  leading: Icon(Icons.stars, color: (points is num && points < 0) ? Colors.red : orange),
                  title: Text(description),
                  subtitle: Text(date.isEmpty ? '' : date.split('T').first),
                  trailing: Text('$points نقطة', style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              );
            }),
          ]),
        );
      },
    );
  }
}

class WalletOverviewScreen extends StatefulWidget {
  const WalletOverviewScreen({super.key});

  @override
  State<WalletOverviewScreen> createState() => _WalletOverviewScreenState();
}

class _WalletOverviewScreenState extends State<WalletOverviewScreen> {
  late Future<Map<String, dynamic>> walletFuture;

  @override
  void initState() {
    super.initState();
    walletFuture = loadWallet();
  }

  Future<Map<String, dynamic>> loadWallet() async {
    final service = WalletService();
    final balance = await service.getBalance();
    final transactions = await service.getTransactions(limit: 30);
    final topUps = await service.getMyTopUpRequests(limit: 30);
    return {'balance': balance, 'transactions': transactions, 'topUps': topUps};
  }

  Future<void> reload() async {
    setState(() => walletFuture = loadWallet());
    await walletFuture;
  }

  Future<void> requestTopUp() async {
    final amountController = TextEditingController();
    final referenceController = TextEditingController();
    String method = 'تحويل بنكي';
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(silsilaText(silsilaText('طلب شحن المحفظة'))),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'مبلغ الشحن بالجنيه'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: referenceController,
                decoration: const InputDecoration(labelText: 'رقم مرجع التحويل أو الإيداع (اختياري)'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: method,
                decoration: const InputDecoration(labelText: 'طريقة الدفع'),
                items: [
                  DropdownMenuItem(value: 'تحويل بنكي', child: Text(silsilaText(silsilaText('تحويل بنكي')))),
                  DropdownMenuItem(value: 'محفظة إلكترونية', child: Text(silsilaText(silsilaText('محفظة إلكترونية')))),
                  DropdownMenuItem(value: 'إيداع نقدي', child: Text(silsilaText(silsilaText('إيداع نقدي')))),
                ],
                onChanged: (value) => setDialogState(
                  () => method = value ?? 'تحويل بنكي',
                ),
              ),
              const SizedBox(height: 8),
              Text(silsilaText(silsilaText('سيُسجل الطلب للمراجعة، ولن يتغير الرصيد قبل اعتماد الشحن.')),
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(silsilaText(silsilaText('إلغاء'))),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(silsilaText(silsilaText('إرسال الطلب'))),
            ),
          ],
        ),
      ),
    );

    if (accepted != true) {
      amountController.dispose();
      referenceController.dispose();
      return;
    }

    final amount = double.tryParse(amountController.text.trim());
    final paymentReference = referenceController.text.trim();
    amountController.dispose();
    referenceController.dispose();
    if (amount == null || !amount.isFinite || amount <= 0) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(silsilaText(silsilaText('أدخل مبلغًا صحيحًا أكبر من صفر.')))),
        );
      }
      return;
    }

    try {
      await WalletService().requestTopUp(
        amount: amount,
        paymentMethod: method,
        reference: paymentReference.isEmpty ? null : paymentReference,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(silsilaText(silsilaText('تم تسجيل طلب الشحن للمراجعة.')))),
        );
        await reload();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(silsilaText(silsilaText('تعذر إرسال طلب الشحن. سجّل الدخول وحاول مرة أخرى.')))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: walletFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: purple));
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.account_balance_wallet_outlined, size: 58, color: purple),
                  const SizedBox(height: 12),
                  Text(silsilaText(silsilaText('سجّل الدخول لعرض محفظتك ومعاملاتك.'))),
                  TextButton(onPressed: reload, child: Text(silsilaText(silsilaText('إعادة المحاولة')))),
                ],
              ),
            ),
          );
        }

        final data = snapshot.data ?? const {};
        final balance = data['balance'] as double? ?? 0;
        final transactions = (data['transactions'] as List<Map<String, dynamic>>?) ?? const [];
        final topUps = (data['topUps'] as List<Map<String, dynamic>>?) ?? const [];
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [purple, Color(0xFF7026A8)]),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(silsilaText(silsilaText('الرصيد المتاح')), style: TextStyle(color: Colors.white70)),
                    const SizedBox(height: 8),
                    Text(
                      '${balance.toStringAsFixed(2)} ج.م',
                      style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: requestTopUp,
                      icon: const Icon(Icons.add_card),
                      label: Text(silsilaText(silsilaText('طلب شحن المحفظة'))),
                      style: FilledButton.styleFrom(backgroundColor: orange, foregroundColor: purple),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Text(silsilaText(silsilaText('آخر المعاملات')), style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              if (transactions.isEmpty)
                Card(
                  child: Padding(
                    padding: EdgeInsets.all(18),
                    child: Text(silsilaText(silsilaText('لا توجد معاملات مسجلة حتى الآن.'))),
                  ),
                ),
              ...transactions.map((transaction) {
                final amount = transaction['amount'];
                final type = (transaction['transaction_type'] ?? transaction['description'] ?? 'معاملة').toString();
                final status = (transaction['status'] ?? '').toString();
                final date = transaction['created_at']?.toString() ?? '';
                return Card(
                  color: Colors.white,
                  child: ListTile(
                    leading: const Icon(Icons.swap_horiz, color: purple),
                    title: Text(type),
                    subtitle: Text([status, if (date.isNotEmpty) date.split('T').first].where((v) => v.isNotEmpty).join(' • ')),
                    trailing: Text('${amount ?? 0} ج.م', style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                );
              }),
              const SizedBox(height: 22),
              Text(silsilaText(silsilaText('طلبات الشحن وحالة المراجعة')), style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              if (topUps.isEmpty)
                Card(child: Padding(padding: EdgeInsets.all(18), child: Text(silsilaText(silsilaText('لا توجد طلبات شحن سابقة.'))))),
              ...topUps.map((request) {
                final amount = request['amount'];
                final status = (request['status'] ?? 'pending').toString();
                final method = (request['payment_method'] ?? '').toString();
                final reference = (request['reference'] ?? '').toString();
                final date = request['created_at']?.toString() ?? '';
                final note = (request['review_note'] ?? '').toString();
                final statusLabel = switch (status) {
                  'approved' => 'تم الاعتماد',
                  'rejected' => 'مرفوض',
                  'pending' => 'قيد المراجعة',
                  _ => status,
                };
                return Card(
                  color: Colors.white,
                  child: ListTile(
                    leading: Icon(
                      status == 'approved' ? Icons.check_circle_outline : status == 'rejected' ? Icons.cancel_outlined : Icons.hourglass_top,
                      color: status == 'approved' ? Colors.green : status == 'rejected' ? Colors.red : orange,
                    ),
                    title: Text('${amount ?? 0} ج.م • $statusLabel'),
                    subtitle: Text([
                      if (method.isNotEmpty) method,
                      if (reference.isNotEmpty) 'مرجع: $reference',
                      if (date.isNotEmpty) date.split('T').first,
                      if (note.isNotEmpty) note,
                    ].join(' • ')),
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }
}

class MyOrdersScreen extends StatefulWidget {
  const MyOrdersScreen({super.key});

  @override
  State<MyOrdersScreen> createState() => _MyOrdersScreenState();
}

class _MyOrdersScreenState extends State<MyOrdersScreen> {
  late Future<List<Map<String, dynamic>>> ordersFuture;

  @override
  void initState() {
    super.initState();
    ordersFuture = OrderStatusService().getMyOrders();
  }

  Future<void> reload() async {
    setState(() => ordersFuture = OrderStatusService().getMyOrders());
    await ordersFuture;
  }

  Future<void> changeSupplierOrderStatus(Map<String, dynamic> order, String nextStatus) async {
    final id = int.tryParse((order['id'] ?? '').toString());
    if (id == null) return;
    try {
      await OrderStatusService().updateOrderStatus(orderId: id, status: nextStatus);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم تحديث الطلب إلى: $nextStatus')));
      await reload();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تحديث الطلب: $e')));
    }
  }

  Future<void> cancelCustomerOrder(Map<String, dynamic> order) async {
    final id = int.tryParse((order['id'] ?? '').toString());
    if (id == null) return;
    try {
      await OrderStatusService().cancelOrder(id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم إلغاء الطلب.')))));
      await reload();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إلغاء الطلب: $e')));
    }
  }

  Future<void> reviewSupplier(Map<String, dynamic> order) async {
    final supplierId = (order['supplier_id'] ?? '').toString();
    final orderId = (order['id'] ?? '').toString();
    if (supplierId.isEmpty || orderId.isEmpty) return;
    final comment = TextEditingController();
    int rating = 5;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(silsilaText(silsilaText('تقييم المورد'))),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(silsilaText(silsilaText('كيف كانت تجربتك مع هذا المورد؟'))),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              children: List.generate(5, (index) {
                final value = index + 1;
                return IconButton(
                  onPressed: () => setDialogState(() => rating = value),
                  icon: Icon(value <= rating ? Icons.star : Icons.star_border, color: orange, size: 30),
                );
              }),
            ),
            TextField(controller: comment, maxLines: 3, decoration: const InputDecoration(labelText: 'تعليق اختياري')),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(silsilaText(silsilaText('إلغاء')))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(silsilaText(silsilaText('إرسال التقييم')))),
          ],
        ),
      ),
    );
    if (accepted == true) {
      try {
        await ReviewService().addReview(
          supplierId: supplierId,
          orderId: orderId,
          rating: rating,
          comment: comment.text,
        );
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('شكرًا لك، تم إرسال تقييمك.')))));
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إرسال التقييم: $e')));
      }
    }
    comment.dispose();
  }

  Color statusColor(String status) {
    switch (status) {
      case 'تم التسليم':
        return Colors.green;
      case 'مُلغي':
        return Colors.red;
      case 'توصيل':
        return orange;
      case 'تحميل':
      case 'تنفيذ':
        return purple;
      default:
        return Colors.blueGrey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: ordersFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: purple));
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.receipt_long, size: 56, color: purple),
                  const SizedBox(height: 12),
                  Text(silsilaText(silsilaText('سجّل الدخول لعرض طلباتك، أو تحقق من اتصال قاعدة البيانات.'))),
                  const SizedBox(height: 8),
                  TextButton(onPressed: reload, child: Text(silsilaText(silsilaText('إعادة المحاولة')))),
                ],
              ),
            ),
          );
        }
        final orders = snapshot.data ?? const <Map<String, dynamic>>[];
        if (orders.isEmpty) {
          return RefreshIndicator(
            onRefresh: reload,
            child: ListView(
              children: [
                SizedBox(height: 100),
                Icon(Icons.receipt_long_outlined, size: 62, color: purple),
                SizedBox(height: 12),
                Center(child: Text(silsilaText(silsilaText('لا توجد طلبات مسجلة حتى الآن.')))),
              ],
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: orders.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final order = orders[index];
              final status = (order['status'] ?? 'انتظار قبول').toString();
              final number = (order['order_number'] ?? order['id'] ?? '').toString();
              final total = order['total_amount'];
              final date = order['created_at']?.toString() ?? '';
              final isSupplier = order['supplier_id'] ==
                  database?.auth.currentUser?.id;
              return Card(
                color: Colors.white,
                child: ExpansionTile(
                  leading: CircleAvatar(
                    backgroundColor: statusColor(status).withValues(alpha: .12),
                    child: Icon(Icons.receipt_long, color: statusColor(status)),
                  ),
                  title: Text('طلب #$number', style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('${isSupplier ? 'طلب وارد' : 'طلبك'} • $status'),
                  trailing: const Icon(Icons.expand_more),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text('الإجمالي: ${total ?? 0} ج.م'),
                    ),
                    if (date.isNotEmpty)
                      Align(
                        alignment: Alignment.centerRight,
                        child: Text('تاريخ الطلب: ${date.split('T').first}'),
                      ),
                    if (order['payment_method'] != null)
                      Align(
                        alignment: Alignment.centerRight,
                        child: Text('الدفع: ${order['payment_method']}'),
                      ),
                    const SizedBox(height: 10),
                    FutureBuilder<List<Map<String, dynamic>>>(
                      future: OrderStatusService().getOrderItems(int.tryParse((order['id'] ?? '').toString()) ?? 0),
                      builder: (context, itemSnapshot) {
                        if (itemSnapshot.connectionState == ConnectionState.waiting) {
                          return const LinearProgressIndicator(minHeight: 2);
                        }
                        if (itemSnapshot.hasError) {
                          return Align(alignment: Alignment.centerRight, child: Text(silsilaText(silsilaText('تعذر تحميل تفاصيل الأصناف.'))));
                        }
                        final items = itemSnapshot.data ?? const <Map<String, dynamic>>[];
                        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(silsilaText(silsilaText('الأصناف')), style: TextStyle(fontWeight: FontWeight.bold)),
                          ...items.map((item) => ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text((item['product_name'] ?? 'منتج').toString()),
                            subtitle: Text('${item['quantity'] ?? 0} ${item['unit'] ?? ''} × ${item['unit_price'] ?? 0} ج.م'),
                            trailing: Text('${item['line_total'] ?? item['total_price'] ?? 0} ج.م'),
                          )),
                        ]);
                      },
                    ),
                    if (isSupplier) ...[
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        if (status == 'انتظار قبول')
                          FilledButton(onPressed: () => changeSupplierOrderStatus(order, 'تنفيذ'), child: Text(silsilaText(silsilaText('قبول الطلب')))),
                        if (status == 'تنفيذ')
                          FilledButton(onPressed: () => changeSupplierOrderStatus(order, 'تحميل'), child: Text(silsilaText(silsilaText('بدء التحميل')))),
                        if (status == 'تحميل')
                          FilledButton(onPressed: () => changeSupplierOrderStatus(order, 'توصيل'), child: Text(silsilaText(silsilaText('إرسال للتوصيل')))),
                        if (status == 'توصيل')
                          FilledButton(onPressed: () => changeSupplierOrderStatus(order, 'تم التسليم'), child: Text(silsilaText(silsilaText('تأكيد التسليم')))),
                        if (status == 'انتظار قبول' || status == 'تنفيذ')
                          OutlinedButton(onPressed: () => changeSupplierOrderStatus(order, 'مُلغي'), child: Text(silsilaText(silsilaText('إلغاء الطلب')))),
                      ]),
                    ],
                    if (!isSupplier && status == 'انتظار قبول')
                      Align(
                        alignment: Alignment.centerRight,
                        child: OutlinedButton.icon(
                          onPressed: () => cancelCustomerOrder(order),
                          icon: const Icon(Icons.cancel_outlined),
                          label: Text(silsilaText(silsilaText('إلغاء الطلب'))),
                        ),
                      ),
                    if (!isSupplier && status == 'تم التسليم')
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.icon(
                          onPressed: () => reviewSupplier(order),
                          icon: const Icon(Icons.star_outline),
                          label: Text(silsilaText(silsilaText('تقييم المورد'))),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({super.key, required this.names});

  final List<String> names;

  @override
  Widget build(BuildContext context) {
    if (names.isEmpty) {
      return Center(child: Text(silsilaText(silsilaText('لم تضف عناصر للمفضلة بعد.'))));
    }

    return ListView(
      children: names
          .map(
            (name) => ListTile(
              leading: const Icon(Icons.favorite, color: pink),
              title: Text(name),
            ),
          )
          .toList(),
    );
  }
}

class SimpleListPage extends StatelessWidget {
  const SimpleListPage({
    super.key,
    required this.title,
    required this.details,
    required this.icon,
  });

  final String title;
  final String details;
  final IconData icon;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Icon(icon, size: 64, color: purple),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          Text(details, textAlign: TextAlign.center),
        ],
      );
}

class MarketCard extends StatefulWidget {
  const MarketCard({
    super.key,
    required this.postId,
    required this.postOwnerId,
    required this.expiryDate,
    required this.isNegotiable,
    required this.title,
    required this.type,
    required this.details,
    this.ownerDisplayName = '',
    this.ownerPhone = '',
    this.ownerAddress = '',
    this.publishedAt = '',
    required this.color,
  });

  final String postId;
  final String postOwnerId;
  final String expiryDate;
  final bool isNegotiable;
  final String title;
  final String type;
  final String details;
  final String ownerDisplayName;
  final String ownerPhone;
  final String ownerAddress;
  final String publishedAt;
  final Color color;

  @override
  State<MarketCard> createState() => _MarketCardState();
}

class _MarketCardState extends State<MarketCard> {
  final TraderMarketService _service = TraderMarketService();
  final TextEditingController _negotiationPrice = TextEditingController();
  Map<String, int> _counts = const {'view': 0, 'accept': 0, 'reject': 0};
  bool _busy = false;
  bool _closed = false;
  bool _detailsExpanded = false;
  bool _hasAccepted = false;
  Timer? _expiryTicker;
  String? _negotiationStatus;
  late Future<List<Map<String, dynamic>>> _negotiationsFuture;

  @override
  void initState() {
    super.initState();
    _expiryTicker = Timer.periodic(const Duration(seconds: 30), (_) { if (mounted) setState(() {}); });
    _negotiationsFuture = _service.getNegotiations(widget.postId);
    _service.hasInteraction(widget.postId, 'accept').then((value) {
      if (mounted) setState(() => _hasAccepted = value);
    }).catchError((_) {});
    _service.getInteractionCounts(widget.postId).then((value) {
      if (mounted) setState(() => _counts = value);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _expiryTicker?.cancel();
    _negotiationPrice.dispose();
    super.dispose();
  }

  String _remainingTime() {
    final expires = DateTime.tryParse(widget.expiryDate)?.toLocal();
    if (expires == null) return 'مدة العرض: 24 ساعة';
    final remaining = expires.difference(DateTime.now());
    if (remaining.isNegative || remaining == Duration.zero) return 'انتهى وقت العرض';
    final hours = remaining.inHours;
    final minutes = remaining.inMinutes.remainder(60);
    return 'متبقي: ${hours}س ${minutes}د';
  }

  Future<void> _interact(String action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _service.recordInteraction(
        postId: widget.postId,
        interactionType: action,
      );
      final counts = await _service.getInteractionCounts(widget.postId);
      if (mounted) setState(() {
        _counts = counts;
        if (action == 'accept') _hasAccepted = true;
      });
      if (mounted && action != 'view') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(action == 'accept'
              ? 'تم تسجيل قبولك للمنشور.'
              : 'تم تسجيل رفضك للمنشور.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر تسجيل التفاعل. تأكد من تسجيل الدخول: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showNegotiationDialog() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(silsilaText(silsilaText('اقتراح سعر تفاوض'))),
        content: TextField(
          controller: _negotiationPrice,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'السعر المقترح بالجنيه',
            prefixIcon: Icon(Icons.currency_exchange),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(silsilaText(silsilaText('رجوع')))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(silsilaText(silsilaText('إرسال الاقتراح')))),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    final price = double.tryParse(_negotiationPrice.text.trim());
    if (price == null || !price.isFinite || price <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(silsilaText(silsilaText('أدخل سعر تفاوض صحيحًا أكبر من صفر.')))),
      );
      return;
    }
    try { await _service.proposeNegotiation(postId: widget.postId, proposedPrice: price); if (!mounted) return; setState(() { _negotiationStatus = 'تم إرسال اقتراح السعر: ${price.toStringAsFixed(2)} ج.م'; _negotiationsFuture = _service.getNegotiations(widget.postId); }); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('تم إرسال اقتراح السعر لصاحب الطلب.'))))); } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إرسال التفاوض: $e'))); }
  }

  Future<void> _respondNegotiation(Map<String, dynamic> row, String action) async {
    try {
      await _service.respondToNegotiation(
        negotiationId: (row['id'] ?? '').toString(),
        action: action,
      );
      if (!mounted) return;
      setState(() => _negotiationsFuture = _service.getNegotiations(widget.postId));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(action == 'accept' ? 'تم قبول سعر التفاوض.' : 'تم رفض سعر التفاوض.')),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تحديث التفاوض: $e')),
      );
    }
  }

  Future<void> _counterNegotiation(Map<String, dynamic> row) async {
    final controller = TextEditingController(text: (row['proposed_price'] ?? '').toString());
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(silsilaText(silsilaText('تعديل سعر التفاوض'))),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'السعر الجديد بالجنيه'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(silsilaText(silsilaText('إلغاء')))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(silsilaText(silsilaText('إرسال السعر المعدل')))),
        ],
      ),
    );
    final price = double.tryParse(controller.text.trim());
    controller.dispose();
    if (confirmed != true || price == null || !price.isFinite || price <= 0) {
      if (confirmed == true && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('أدخل سعرًا صحيحًا أكبر من صفر.')))));
      }
      return;
    }
    try {
      await _service.respondToNegotiation(
        negotiationId: (row['id'] ?? '').toString(),
        action: 'counter',
        counterPrice: price,
      );
      if (!mounted) return;
      setState(() => _negotiationsFuture = _service.getNegotiations(widget.postId));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(silsilaText(silsilaText('تم إرسال السعر المعدل للطرف الآخر.')))),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تعديل التفاوض: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_closed) return const SizedBox.shrink();
    final detailLines = widget.details.split('\n').map((line) => line.trim()).where((line) => line.isNotEmpty).toList();
    final parsed = <String, String>{};
    for (final line in detailLines) {
      final splitAt = line.indexOf(':');
      if (splitAt > 0) parsed[line.substring(0, splitAt).trim()] = line.substring(splitAt + 1).trim();
    }
    return Card(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: widget.color.withValues(alpha: .24)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsetsDirectional.fromSTEB(4, 4, 10, 4),
              decoration: BoxDecoration(
                color: widget.color,
                border: Border.all(color: widget.color),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'إغلاق هذا الطلب من القائمة',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                    padding: EdgeInsets.zero,
                    onPressed: () => setState(() => _closed = true),
                    icon: const Icon(Icons.close_rounded, size: 20, color: Colors.white),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(widget.type == 'عايز أشتري' ? 'عايز أشتري' : widget.type == 'عايز أنقل' ? 'عايز أنقل' : 'عايز أبيع',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                      Text(_remainingTime(), style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600)),
                      if (widget.publishedAt.isNotEmpty) Text('نشر: ' + widget.publishedAt.replaceFirst('T',' ').split('.').first, style: const TextStyle(color: Colors.white, fontSize: 9)),
                      if (widget.ownerDisplayName.isNotEmpty) Text(widget.ownerDisplayName, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                      if (widget.ownerPhone.isNotEmpty) Text(widget.ownerPhone, style: const TextStyle(color: Colors.white, fontSize: 10)),
                      if (widget.ownerAddress.isNotEmpty) Text(widget.ownerAddress, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 10)),
                    ]),
                  ),
                  const SizedBox(width: 34),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(widget.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 7),
            if (_negotiationStatus != null)
              Padding(
                padding: const EdgeInsets.only(top: 7),
                child: Text(_negotiationStatus!, style: const TextStyle(color: purple, fontWeight: FontWeight.w600)),
              ),
            const SizedBox(height: 9),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy ? null : () {
                      setState(() => _detailsExpanded = !_detailsExpanded);
                      _interact('view');
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: orange,
                      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 9),
                      minimumSize: const Size(0, 36),
                    ),
                    child: FittedBox(fit: BoxFit.scaleDown, child: Text('معاينة ${_counts['view'] ?? 0}')),
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: FilledButton(
                    onPressed: _busy ? null : () => _interact('accept'),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.green.shade700,
                      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 9),
                      minimumSize: const Size(0, 36),
                    ),
                    child: FittedBox(fit: BoxFit.scaleDown, child: Text('قبول ${_counts['accept'] ?? 0}')),
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: FilledButton(
                    onPressed: _busy ? null : () => _interact('reject'),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.red.shade700,
                      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 9),
                      minimumSize: const Size(0, 36),
                    ),
                    child: FittedBox(fit: BoxFit.scaleDown, child: Text('رفض ${_counts['reject'] ?? 0}')),
                  ),
                ),
              ],
            ),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() => _detailsExpanded = !_detailsExpanded),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8F4FC),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Expanded(child: Text(silsilaText(silsilaText('تفاصيل الطلب')), style: TextStyle(fontWeight: FontWeight.w700))),
                    Icon(_detailsExpanded ? Icons.keyboard_double_arrow_up : Icons.keyboard_double_arrow_down, color: purple),
                  ],
                ),
              ),
            ),
            if (_detailsExpanded) ...[
              const SizedBox(height: 8),
              if (parsed['الصنف'] != null) _detailRow('اسم الصنف', parsed['الصنف']!),
              if (parsed['الكمية'] != null) _detailRow('الكمية', parsed['الكمية']!),
              if (parsed['تاريخ الصلاحية'] != null) _detailRow('تاريخ الصلاحية', parsed['تاريخ الصلاحية']!),
              if (parsed['السعر'] != null) _detailRow('سعر العرض', parsed['السعر']!),
              if (parsed['التفاوض'] != null) _detailRow('التفاوض', parsed['التفاوض']!),
              _detailRow('تاريخ الصلاحية', widget.expiryDate.isEmpty ? 'غير محدد' : widget.expiryDate),
              _detailRow('السعر', widget.isNegotiable ? 'قابل للتفاوض البسيط' : 'السعر نهائي'),
              if (parsed.isEmpty || detailLines.any((line) => !line.contains(':')))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(widget.details, style: const TextStyle(height: 1.5)),
                ),
            ],
            if (widget.isNegotiable && _hasAccepted && widget.postOwnerId != database?.auth.currentUser?.id) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(onPressed: _busy ? null : _showNegotiationDialog, icon: const Icon(Icons.currency_exchange), label: Text(silsilaText(silsilaText('اقتراح سعر تفاوض')))),
            ],
            if (_detailsExpanded)
              FutureBuilder<List<Map<String, dynamic>>>(
                future: _negotiationsFuture,
                builder: (context, snapshot) {
                  final rows = snapshot.data ?? const <Map<String, dynamic>>[];
                  final userId = database?.auth.currentUser?.id;
                  if (rows.isEmpty) return const SizedBox.shrink();
                  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Divider(),
                    Text(silsilaText(silsilaText('سجل التفاوض')), style: TextStyle(fontWeight: FontWeight.bold, color: purple)),
                    ...rows.map((row) {
                      final pendingForMe = row['recipient_id']?.toString() == userId && row['status'] == 'pending';
                      final proposer = row['proposer_id']?.toString() == userId;
                      final price = row['proposed_price']?.toString() ?? '—';
                      final status = switch ((row['status'] ?? '').toString()) { 'accepted' => 'مقبول', 'rejected' => 'مرفوض', 'countered' => 'تم تقديم سعر مقابل', _ => 'بانتظار الرد' };
                      return Card(margin: const EdgeInsets.only(top: 6), child: Padding(padding: const EdgeInsets.all(9), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Text('${proposer ? 'اقتراحك' : 'اقتراح وارد'}: $price ج.م', style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text('الحالة: $status', style: const TextStyle(fontSize: 12, color: Colors.black54)),
                        if (pendingForMe) Wrap(spacing: 6, children: [
                          TextButton(onPressed: () => _respondNegotiation(row, 'accept'), child: Text(silsilaText(silsilaText('قبول السعر')))),
                          TextButton(onPressed: () => _respondNegotiation(row, 'reject'), child: Text(silsilaText(silsilaText('رفض')))),
                          TextButton(onPressed: () => _counterNegotiation(row), child: Text(silsilaText(silsilaText('تعديل السعر')))),
                        ]),
                      ])));
                    }),
                  ]);
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 112, child: Text(label, style: const TextStyle(color: purple, fontWeight: FontWeight.w700))),
      Expanded(child: Text(value)),
    ]),
  );
}

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key, required this.total, required this.itemCount, required this.items, required this.onSuccess});
  final double total;
  final int itemCount;
  final List<Map<String, dynamic>> items;
  final VoidCallback onSuccess;
  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}
class _CheckoutScreenState extends State<CheckoutScreen> {
  final address = TextEditingController();
  final notes = TextEditingController();
  final service = CheckoutService();
  final addressService = AddressService();
  List<Map<String, dynamic>> savedAddresses = [];
  String? selectedAddressId;
  String method = 'نقدي';
  bool busy = false;

  @override
  void initState() {
    super.initState();
    loadSavedAddresses();
  }

  Future<void> loadSavedAddresses() async {
    if (database?.auth.currentUser == null) return;
    try {
      final rows = await addressService.getAddresses();
      if (!mounted) return;
      setState(() {
        savedAddresses = rows;
        Map<String, dynamic>? preferred;
        for (final row in rows) {
          if (row['is_default'] == true) {
            preferred = row;
            break;
          }
        }
        if (preferred != null) {
          selectedAddressId = preferred['id']?.toString();
          address.text = formatAddress(preferred);
        } else if (rows.isNotEmpty && address.text.trim().isEmpty) {
          selectedAddressId = rows.first['id']?.toString();
          address.text = formatAddress(rows.first);
        }
      });
    } catch (_) {
      // Manual address entry remains available if saved addresses cannot be loaded.
    }
  }

  String formatAddress(Map<String, dynamic> item) {
    return [
      item['governorate'],
      item['district'],
      item['village'],
      item['address'],
      if ((item['landmark'] ?? '').toString().trim().isNotEmpty) 'علامة مميزة: ${item['landmark']}',
    ].where((value) => value != null && value.toString().trim().isNotEmpty).join('، ');
  }

  Future<void> openAddressBook() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: SilsilaLanguage.isEnglish ? TextDirection.ltr : TextDirection.rtl,
          child: Scaffold(
            appBar: AppBar(title: Text(silsilaText(silsilaText('عناويني المحفوظة')))),
            body: AddressBookScreen(),
          ),
        ),
      ),
    );
    await loadSavedAddresses();
  }
  @override
  void dispose() { address.dispose(); notes.dispose(); super.dispose(); }
  Future<void> send() async {
    if (database?.auth.currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('سجّل الدخول أولًا لإتمام الطلب.')))));
      return;
    }
    if (address.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('أدخل عنوان التوصيل بالتفصيل قبل تأكيد الطلب.')))));
      return;
    }
    if (widget.items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('السلة فارغة؛ أضف منتجات أولًا.')))));
      return;
    }
    final items = <CartItem>[];
    for (final row in widget.items) {
      final p = row['product'] as Product;
      if (p.id == null || (p.supplierId ?? '').isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(silsilaText(silsilaText('لا يمكن طلب المنتجات التوضيحية؛ اختر منتجًا منشورًا من مورد.')))));
        return;
      }
      items.add(CartItem(productId: p.id!, name: p.name, supplierId: p.supplierId!, category: p.category, unit: p.unit, price: p.price, minQuantity: p.minQuantity, quantity: row['quantity'] as int));
    }
    setState(() => busy = true);
    try {
      final code = {'نقدي':'cash','آجل مورد':'supplier_credit','محفظة كاش':'wallet','تحويل بنكي':'bank_transfer','من الرصيد':'account_balance'}[method]!;
      final created = await service.checkout(items: items, paymentMethod: code, deliveryAddress: address.text, notes: notes.text);
      if (!mounted) return;
      widget.onSuccess();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم إنشاء ${created.length} طلب.')));
      Navigator.pop(context);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إرسال الطلب: $e')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
    Card(child: ListTile(title: Text(silsilaText(silsilaText('عدد الوحدات'))), trailing: Text('${widget.itemCount}'))),
    Card(child: ListTile(title: Text(silsilaText(silsilaText('الإجمالي التقديري'))), trailing: Text('${widget.total.toStringAsFixed(2)} ج.م'))),
    if (savedAddresses.isNotEmpty)
      DropdownButtonFormField<String>(
        value: savedAddresses.any((item) => item['id']?.toString() == selectedAddressId) ? selectedAddressId : null,
        decoration: const InputDecoration(labelText: 'اختر عنوانًا محفوظًا'),
        items: savedAddresses.map((item) => DropdownMenuItem<String>(
          value: item['id'].toString(),
          child: Text((item['title'] ?? 'عنوان محفوظ').toString()),
        )).toList(),
        onChanged: (value) {
          Map<String, dynamic>? selected;
          for (final item in savedAddresses) {
            if (item['id']?.toString() == value) {
              selected = item;
              break;
            }
          }
          if (selected == null) return;
          setState(() {
            selectedAddressId = value;
            address.text = formatAddress(selected!);
          });
        },
      ),
    TextField(controller: address, maxLines: 2, decoration: const InputDecoration(labelText: 'عنوان التوصيل بالتفصيل')),
    Align(
      alignment: Alignment.centerRight,
      child: TextButton.icon(
        onPressed: openAddressBook,
        icon: const Icon(Icons.location_on_outlined),
        label: Text(silsilaText(silsilaText('إدارة العناوين المحفوظة'))),
      ),
    ),
    const SizedBox(height: 10),
    TextField(controller: notes, maxLines: 2, decoration: const InputDecoration(labelText: 'ملاحظات إضافية')),
    const SizedBox(height: 10),
    Text(silsilaText(silsilaText('طريقة الدفع')), style: TextStyle(fontWeight: FontWeight.bold)),
    ...['نقدي','آجل مورد','محفظة كاش','تحويل بنكي','من الرصيد'].map((v) => RadioListTile<String>(value: v, groupValue: method, title: Text(v), onChanged: (x) => setState(() => method = x ?? 'نقدي'))),
    FilledButton(onPressed: busy ? null : send, child: Text(busy ? 'جارٍ الإرسال...' : 'تأكيد وإرسال الطلب')),
    Text(silsilaText(silsilaText('يتم التحقق من السعر داخل قاعدة البيانات عند إنشاء الطلب.')), style: TextStyle(fontSize: 12, color: Colors.black54)),
  ]);
}

