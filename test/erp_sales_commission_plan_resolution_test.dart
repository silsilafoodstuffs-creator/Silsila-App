import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String source;

  setUpAll(() {
    source = File('lib/erp/screens/erp_sales_targets_commissions_screen.dart')
        .readAsStringSync();
  });

  test('commission estimate resolves the same representative commission method as draft creation', () {
    expect(source, contains('String _commissionMethodForRep(Map<String,dynamic> rep)'));
    expect(source, contains("(rep['commission_type'] ?? rep['commission_plan'] ?? 'percentage')"));
    expect(source, contains('final commissionType=_commissionMethodForRep(rep);'));
  });

  test('commission plan must be active, effective, and match the method and sales basis', () {
    final start = source.indexOf('Map<String,dynamic>? _commissionPlanForRep');
    final end = source.indexOf('double _commissionEstimate', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final resolver = source.substring(start, end);

    expect(resolver, contains("plan['commission_method']==method"));
    expect(resolver, contains("plan['calculation_basis']=='sales_value'"));
    expect(resolver, contains("plan['is_active']==true"));
    expect(resolver, contains('DateTime.tryParse(fromText)'));
    expect(resolver, contains('DateTime.tryParse(toText)'));
    expect(resolver, contains('!from.isAfter(today)'));
    expect(resolver, contains('!to.isBefore(DateTime(today.year,today.month,today.day))'));
    expect(resolver, contains('return matches.length==1 ? matches.single : null;'));
    expect(resolver, isNot(contains('matches.first')));
  });

  test('draft creation and preview use the exact same resolved plan', () {
    expect(source, contains('final plan=_commissionPlanForRep(rep);'));
    expect(source, contains('final estimate=_commissionEstimate(rep,plan:plan);'));
    expect(source, contains("'plan_id':selectedPlanId"));
    expect(source, contains("status':'draft'"));
  });

  test('tiered commission uses the selected plan tiers and honors the plan cap', () {
    final start = source.indexOf('double _commissionEstimate');
    final end = source.indexOf('String get _monthKey', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final calculator = source.substring(start, end);

    expect(calculator, contains("selectedPlan['id']?.toString()"));
    expect(calculator, contains("tier['plan_id']?.toString()==planId"));
    expect(calculator, contains("selectedPlan['max_commission']"));
    expect(calculator, isNot(contains("_plans.where((p)=>p['commission_method']=='tiered').toList()")));
  });
}
