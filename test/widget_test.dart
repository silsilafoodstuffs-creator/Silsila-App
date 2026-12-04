import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:silsila_app/main.dart';
import 'package:silsila_app/services/app_language.dart';
import 'package:silsila_app/widgets/silsila_white_logo.dart';
import 'package:silsila_app/widgets/silsila_transparent_logo.dart';

void main() {
  testWidgets('welcome screen displays Silsila branding and primary action',
      (tester) async {
    await tester.pumpWidget(SilsilaApp(startupFuture: Future<void>.value()));
    await tester.pump();

    expect(find.text('سلسلة Silsila'), findsOneWidget);
    expect(find.text('بنربط السوق ببعضه'), findsOneWidget);
    expect(find.text('ابدأ'), findsOneWidget);
    expect(find.byType(SilsilaTransparentLogo), findsOneWidget);
    final welcomeScaffold = tester.widget<Scaffold>(
      find.ancestor(
        of: find.text('ابدأ'),
        matching: find.byType(Scaffold),
      ).first,
    );
    final welcomeContainer = tester.widget<Container>(
      find.descendant(
        of: find.byWidget(welcomeScaffold),
        matching: find.byType(Container),
      ).first,
    );
    final welcomeDecoration = welcomeContainer.decoration! as BoxDecoration;
    expect(welcomeDecoration.color, isNull);
    expect(welcomeDecoration.gradient, isA<LinearGradient>());
    expect(
      (welcomeDecoration.gradient! as LinearGradient).colors,
      contains(const Color(0xFF3E007D)),
    );
  });

  testWidgets('English selection translates app labels and switches layout direction',
      (tester) async {
    SilsilaLanguage.locale.value = const Locale('en');
    await tester.pumpWidget(SilsilaApp(startupFuture: Future<void>.value()));
    await tester.pump();

    expect(SilsilaLanguage.isEnglish, isTrue);
    expect(silsilaText('نوع النشاط'), 'Business activity');
    expect(find.text('ابدأ'), findsOneWidget);
    final direction = tester.widget<Directionality>(
      find.ancestor(
        of: find.text('ابدأ'),
        matching: find.byType(Directionality),
      ).first,
    );
    expect(direction.textDirection, TextDirection.ltr);

    SilsilaLanguage.locale.value = const Locale('ar');
    await tester.pump();
  });

  testWidgets('primary action uses the Silsila color identity',
      (tester) async {
    await tester.pumpWidget(SilsilaApp(startupFuture: Future<void>.value()));
    await tester.pump();

    final context = tester.element(find.text('ابدأ'));
    final theme = Theme.of(context);

    expect(theme.colorScheme.primary, const Color(0xFF3E007D));
    expect(theme.colorScheme.secondary, const Color(0xFFFFA015));
    expect(theme.textTheme.bodyMedium?.fontFamily, 'Tajawal');
    expect(theme.floatingActionButtonTheme.backgroundColor,
        const Color(0xFFFFA015));
    expect(theme.snackBarTheme.backgroundColor, const Color(0xFF3E007D));
    expect(theme.progressIndicatorTheme.color, const Color(0xFFFFA015));
    expect(theme.listTileTheme.selectedTileColor, isNotNull);
    expect(theme.scaffoldBackgroundColor, const Color(0xFFF5EFFB));
    expect(theme.cardTheme.elevation, greaterThanOrEqualTo(5));
    expect(theme.cardTheme.shadowColor?.withValues(alpha: 1), const Color(0xFFFF27C3));
    expect(theme.appBarTheme.elevation, greaterThanOrEqualTo(5));
    expect(theme.dataTableTheme.dataRowMinHeight, 36);
    expect(theme.dataTableTheme.dataRowMaxHeight, 36);
    expect(theme.dataTableTheme.columnSpacing, 2);
  });

  testWidgets('white surfaces render the white-background Silsila logo',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        backgroundColor: Colors.white,
        body: Center(child: SilsilaWhiteLogo(width: 48, height: 48)),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byType(Image), findsOneWidget);
    final logoImage = tester.widget<Image>(find.byType(Image));
    expect(
      logoImage.image,
      anyOf(isA<MemoryImage>(), isA<AssetImage>()),
    );
  });

  testWidgets('login screen uses the white-background Silsila logo variant',
      (tester) async {
    await tester.pumpWidget(SilsilaApp(startupFuture: Future<void>.value()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ابدأ'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('تسجيل الدخول'));
    await tester.pumpAndSettle();

    expect(find.byType(SilsilaWhiteLogo), findsOneWidget);
    expect(find.text('Get Started'), findsNothing);
  });

  testWidgets('login flow requests email and password, not phone OTP',
      (tester) async {
    await tester.pumpWidget(SilsilaApp(startupFuture: Future<void>.value()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ابدأ'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('تسجيل الدخول'));
    await tester.pumpAndSettle();

    expect(find.text('البريد الإلكتروني المسجل'), findsOneWidget);
    expect(find.text('اكتب كلمة المرور الخاصة بك'), findsOneWidget);
    expect(find.text('رقم الهاتف المسجل'), findsNothing);
    expect(find.text('إرسال رمز التحقق'), findsNothing);
  });
}
