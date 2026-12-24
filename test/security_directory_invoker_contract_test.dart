import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final migration = File(
    'supabase/migrations/20261224024941_directory_views_security_invoker.sql',
  ).readAsStringSync();

  test('all four directory views execute with caller privileges', () {
    for (final view in [
      'customer_directory',
      'supplier_app_customer_directory',
      'supplier_directory',
      'erp_supplier_public_directory',
    ]) {
      expect(
        migration,
        contains('create or replace view public.$view with (security_invoker=true)'),
      );
    }
  });

  test('public ad and offer RPCs are invoker wrappers', () {
    for (final function in [
      'get_silsila_public_ads',
      'get_silsila_public_intro_ad',
      'get_silsila_public_ticker_ads',
      'get_silsila_public_ticker_enabled',
      'get_targeted_active_offers',
    ]) {
      final start = migration.indexOf('create or replace function public.$function');
      expect(start, isNonNegative);
      final section = migration.substring(start, migration.indexOf(r'$f$;', start) + 4);
      expect(section, contains('security invoker'));
    }
  });

  test('private helpers use fixed search paths and narrow grants', () {
    expect(migration, contains('grant usage on schema private to anon,authenticated'));
    expect(migration, contains('revoke all on function private.customer_directory_rows() from public,anon,authenticated'));
    expect(migration, contains('grant execute on function private.customer_directory_rows() to authenticated'));
    expect(migration, contains('grant execute on function private.supplier_directory_rows() to anon,authenticated'));
    expect(migration, isNot(contains('revoke all on all functions in schema private')));
  });

  test('migration does not delete data or alter Supabase Auth/RLS policies', () {
    final normalized = migration.toLowerCase();
    expect(normalized, isNot(contains('delete from')));
    expect(normalized, isNot(contains('drop policy')));
    expect(normalized, isNot(contains('alter table auth.')));
    expect(normalized, isNot(contains('drop table')));
  });
}
