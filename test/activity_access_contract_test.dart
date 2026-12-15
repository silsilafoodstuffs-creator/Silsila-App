import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final home = File('lib/main.dart').readAsStringSync();
  final users = File('lib/erp/screens/erp_user_admin_screen.dart').readAsStringSync();
  final activities = File('lib/erp/screens/erp_activity_types_screen.dart').readAsStringSync();
  final migration = File('supabase/migrations/20261202003900_erp_user_activity_scope.sql').readAsStringSync();

  test('home activity selector appears directly before the advertisement carousel', () {
    expect(home.indexOf("'نوع نشاط'"), lessThan(home.indexOf('_HomeAdvertisementsCarousel(activityCode: currentActivityCode')));
  });

  test('home limits non-admin activity choices to active app-visible user assignments', () {
    expect(home, contains("select('primary_activity_code,allowed_activity_codes')"));
    expect(home, contains("allowedCodes.contains(code)"));
    expect(home, contains(".eq('is_active', true)"));
    expect(home, contains(".eq('show_in_app', true)"));
    expect(home, contains('if (isAdmin)'));
  });

  test('main category images retain the enlarged-image option', () {
    expect(home, contains('enlargeCategoryImages ? 92 : 46'));
    expect(home, contains('bool enlargeCategoryImages = false;'));
  });

  test('user administration supports multiple activities and one primary activity', () {
    expect(users, contains('allowed_activity_codes'));
    expect(users, contains('primary_activity_code'));
    expect(users, contains('_openUserActivities(row)'));
    expect(users, contains('CheckboxListTile'));
    expect(users, contains('Radio<String>'));
    expect(users, contains('if (isAdminUser) ...optionCodes'));
    expect(users, contains('onChanged: isAdminUser ? null'));
    expect(users, contains('SelectableText(_s(row[codeField])'));
  });

  test('activity master already exposes active and app-visible checkboxes', () {
    expect(activities, contains("DataColumn(label: Text('نشط'))"));
    expect(activities, contains("DataColumn(label: Text('يظهر في التطبيق'))"));
    expect(activities, contains("Checkbox(shape: const CircleBorder()"));
  });

  test('user activity scope schema is persisted in Supabase migration', () {
    expect(migration, contains('primary_activity_code text'));
    expect(migration, contains("allowed_activity_codes text[] not null default '{}'::text[]"));
  });
}
