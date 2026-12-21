import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File('supabase/migrations/20261220034617_erp_purchase_order_transition_rpc_20261220.sql').readAsStringSync();

  test('purchase order transition requires an authenticated company role and warehouse scope', () {
    expect(sql, contains('auth.uid() is null'));
    expect(sql, contains('erp_user_has_company_role'));
    expect(sql, contains('erp_user_can_access_warehouse_scope'));
    expect(sql, contains('for update'));
    expect(sql, contains('for key share'));
  });

  test('approval and cancellation validate document state, lines, payments, and downstream invoices', () {
    expect(sql, contains("v_action not in ('approve', 'cancel')"));
    expect(sql, contains("v_doc.status <> 'draft'"));
    expect(sql, contains('v_line_count = 0'));
    expect(sql, contains('v_doc.paid_total'));
    expect(sql, contains("downstream.document_type = 'invoice'"));
    expect(sql, contains("set status = 'cancelled'"));
  });

  test('client execution is restricted to authenticated users and does not post inventory or accounting', () {
    expect(sql, contains('revoke all on function public.erp_transition_purchase_order'));
    expect(sql, contains('from public, anon'));
    expect(sql, contains('to authenticated'));
    expect(sql, contains('does not post inventory or accounting'));
    expect(sql.toLowerCase(), isNot(contains('drop policy')));
    expect(sql.toLowerCase(), isNot(contains('delete from')));
  });
}
