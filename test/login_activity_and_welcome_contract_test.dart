import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final app = File('lib/main.dart').readAsStringSync();
  final erpLogin = File('lib/erp/screens/erp_login_gate.dart').readAsStringSync();
  final language = File('lib/services/app_language.dart').readAsStringSync();

  test('LoginScreen remembers email and password securely when Remember me is enabled', () {
    expect(app, contains("static const _passwordKey = 'silsila_login_password';"));
    expect(app, contains("final savedPassword = await _secureStorage.read(key: _passwordKey);"));
    expect(app, contains("await _secureStorage.write(key: _passwordKey, value: password.text);"));
    expect(app, contains("await _secureStorage.delete(key: _passwordKey);"));
    expect(app, contains("title: Text(silsilaText('تذكرني'),"));
    expect(app, contains("onChanged: (value) => _setRememberMe(value ?? false)"));
    expect(app, isNot(contains('يتم حفظ البريد فقط')));
    expect(app, isNot(contains('تسجيل دخول (نشاط حالي)')));
  });

  test('ERP login removes primary and secondary user choices and remembers credentials', () {
    expect(erpLogin, isNot(contains('مستخدم رئيسي')));
    expect(erpLogin, isNot(contains('مستخدم فرعي')));
    expect(erpLogin, isNot(contains('SegmentedButton<String>')));
    expect(erpLogin, contains("'activity_user_type': 'مستخدم'"));
    expect(erpLogin, contains("write(key: _savedPasswordKey, value: _password.text)"));
    expect(erpLogin, contains("title: Text(silsilaText('تذكرني')"));
    expect(erpLogin, contains("getActivities(includeHidden: false)"));
    expect(erpLogin, isNot(contains('استكشاف التطبيق كزائر')));
  });

  test('app administrators can sign in regardless of the selected account type', () {
    expect(app, contains('Resolve ERP administrator identity independently'));
    expect(app, contains("if (!isAdminAccount && normalize(registeredType)"));
    expect(app, contains("if (!isAdminAccount && registeredActivity.isNotEmpty"));
    expect(erpLogin, contains("email == 'attymanatty@gmail.com'"));
    expect(erpLogin, contains("final isAdmin = isPrimaryAdminEmail ||"));
    expect(app, contains("== 'attymanatty@gmail.com'"));
    expect(app, contains("admin = primaryAdminEmail ||"));
    expect(app, contains("final primaryAdminEmail = (authResponse.user!.email ?? '').trim().toLowerCase()"));
    expect(app, contains("isAdminAccount = isAdminAccount || primaryAdminEmail ||"));
    expect(app, contains("استكشاف التطبيق كزائر"));
  });

  test('guest preview remains in the app and administrators can browse the full activity master', () {
    expect(app, contains("getActivityNames(includeHidden: false)"));
    expect(app, contains("canBrowseAllActivities ? <String>['الكل', ...allowedNames]"));
    expect(app, contains("if (isAdmin || authId == null)"));
    expect(erpLogin, contains("getActivities(includeHidden: false)"));
    expect(app, contains("if (isAdmin || authId == null) {\n      allowedNames = List<String>.from(activityTypes);"));
    expect(app, contains("canBrowseAllActivities ? <String>['الكل', ...allowedNames]"));
    expect(app, contains("includeHidden: false"));
    expect(app, contains('includeHidden: isAdmin'));
  });

  test('second welcome screen uses the transparent Silsila logo on full purple with Start', () {
    final start = app.indexOf('class WelcomeScreen extends StatelessWidget');
    final end = app.indexOf('\nFuture<List<Map<String, dynamic>>> _loadLoginUserTypes', start + 20);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final welcome = app.substring(start, end);
    expect(welcome, contains('backgroundColor: purple'));
    expect(welcome, contains('SilsilaTransparentLogo('));
    expect(welcome, isNot(contains('NetworkImage')));
    expect(welcome, contains("silsilaText('تجارتك اليومية تبدأ من هنا')"));
    expect(welcome, contains("silsilaText('ابدأ')"));
    expect(welcome.indexOf('SilsilaTransparentLogo'), lessThan(welcome.indexOf("silsilaText('ابدأ')")));
    expect(welcome, contains('minHeight: constraints.maxHeight - 40'));
    expect(welcome, contains('mainAxisAlignment: MainAxisAlignment.center'));
    expect(welcome, contains('height: compact ? 175 : 195'));
    expect(welcome, contains('height: 60'));
    expect(welcome, contains("backgroundColor: orange"));
  });

  test('login translations use the Remember me wording and plain sign-in title', () {
    expect(language, contains('"تذكرني": "Remember me"'));
    expect(language, contains('"تسجيل دخول": "Sign in"'));
    expect(language, isNot(contains('"تسجيل دخول (نشاط حالي)"')));
  });
}
