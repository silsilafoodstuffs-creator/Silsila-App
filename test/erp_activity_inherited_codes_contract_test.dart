import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('activity coding migration preserves durable counters and valid SQL blocks', () {
    final migration = File(
      'supabase/migrations/20261130180000_activity_inherited_master_codes.sql',
    ).readAsStringSync();

    expect(migration.contains('CREATE TABLE IF NOT EXISTS public.erp_code_sequences'), isTrue);
    expect(migration.contains('CREATE OR REPLACE FUNCTION public.erp_next_code_serial'), isTrue);
    expect(migration.contains('v_code_prefix := v_prefix || right(NEW.activity_code,2) || v_category_code || v_brand_code;'), isTrue);
    expect(migration.contains("NEW.unit_code := 'UNT'||right(v_activity,2)||lpad(v_serial::text,4,'0');"), isTrue);
    expect(migration.contains("SELECT u.company_id,'item-unit:'||u.item_id::text"), isTrue);
    expect(migration.contains('ON CONFLICT (company_id,sequence_key) DO UPDATE'), isTrue);
    expect(migration.contains('erp_prevent_party_kind_with_activity_links'), isTrue);
    expect(migration.contains("NEW.party_code:='Shp'||lpad(v_serial::text,5,'0');"), isTrue);
    expect(migration.contains('z_erp_parties_shipping_master_code'), isTrue);
    expect(migration.contains("'party-master:shipping-company'"), isTrue);
    expect(migration.contains("NEW.group_code:='Brg'||right(NEW.activity_code,2)||lpad(v_serial::text,3,'0');"), isTrue);
    expect(migration.contains("WHERE group_code ~ '^Brg[0-9]{2}[0-9]{3}$'"), isTrue);
    expect(migration.contains("WHERE brand_code ~ '^BraBrg[0-9]{2}[0-9]{3}[0-9]{4}
    expect(migration.contains('DROP CONSTRAINT IF EXISTS erp_brand_groups_code_format'), isTrue);
    expect(migration.contains("SET group_code='TMP'||replace(id::text,'-','')"), isTrue);
    expect(migration.contains("SET brand_code='TMP'||replace(id::text,'-','')"), isTrue);
    expect(migration.contains("SET unit_code='TMP'||replace(id::text,'-','')"), isTrue);
    expect(migration.contains(r"NEW.activity_code !~ '^Act[0-9]{2}$'"), isTrue);
    expect(migration.contains('WHERE a.code=NEW.activity_code AND a.is_active=true'), isTrue);
    expect(migration.contains('NEW.category_id IS NOT DISTINCT FROM OLD.category_id'), isTrue);
    expect(migration.contains('party_activity_code'), isTrue);
    expect(migration.contains('Record the revised policy structure'), isTrue);
    expect(migration.contains('DROP TRIGGER IF EXISTS a_erp_parties_geo_customer_code ON public.erp_parties;'), isTrue);
    expect(migration.trimRight().endsWith('DROP TRIGGER IF EXISTS a_erp_parties_geo_customer_code ON public.erp_parties;'), isTrue);
    expect(migration.split(r'$function$').length.isOdd, isTrue);
    expect(migration.split('CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()').length, 2);
    expect(migration.split('CREATE TABLE IF NOT EXISTS public.erp_party_activities').length, 2);
  });

  test('party screen manages activity-specific party and geography links', () {
    final screen = File('lib/erp/screens/erp_parties_screen.dart').readAsStringSync();

    expect(screen.contains("from('erp_party_activities')"), isTrue);
    expect(screen.contains("'activity_code':selectedLinkActivity"), isTrue);
    expect(screen.contains("'geographic_area_id':selectedLinkArea"), isTrue);
    expect(screen.contains("'classification_id':selectedLinkClassification"), isTrue);
    expect(screen.contains("select('id,name_ar,name_en,activity_code,classification_code')"), isTrue);
    expect(screen.contains('party_kind.eq.both'), isTrue);
    expect(screen.contains("'shipping_company'"), isTrue);
    expect(screen.contains("'بيانات شركات الشحن'"), isTrue);
    expect(screen.contains("'silsila_shipping_companies'"), isTrue);
    final dashboard = File('lib/erp/erp_dashboard_screen.dart').readAsStringSync();
    final menu = File('lib/erp/services/erp_menu_catalog.dart').readAsStringSync();
    expect(dashboard.contains("initialKind: _page == 'بيانات الموردين' ? 'supplier' : _page == 'بيانات شركات الشحن' ? 'shipping_company' : 'customer'"), isTrue);
    expect(menu.contains("'بيانات شركات الشحن'"), isTrue);
    expect(screen.contains('لا يمكن حفظ العميل دون تحديد'), isFalse);
    expect(screen.contains('المحافظة (اختياري)'), isTrue);
  });
}
"), isTrue);
    expect(migration.contains("NEW.unit_code:='UNT'||right(NEW.activity_code,2)||lpad(v_serial::text,4,'0');"), isTrue);
    expect(migration.contains("'UNT'||right(activity_code,2)||lpad(row_number() OVER ("), isTrue);
    expect(migration.contains('BrgAct'), isFalse);
    expect(migration.contains('BraBrgAct'), isFalse);
    expect(migration.contains('UNTAct'), isFalse);
    expect(migration.contains('DROP CONSTRAINT IF EXISTS erp_brand_groups_code_format'), isTrue);
    expect(migration.contains("SET group_code='TMP'||replace(id::text,'-','')"), isTrue);
    expect(migration.contains("SET brand_code='TMP'||replace(id::text,'-','')"), isTrue);
    expect(migration.contains("SET unit_code='TMP'||replace(id::text,'-','')"), isTrue);
    expect(migration.contains(r"NEW.activity_code !~ '^Act[0-9]{2}$'"), isTrue);
    expect(migration.contains('WHERE a.code=NEW.activity_code AND a.is_active=true'), isTrue);
    expect(migration.contains('NEW.category_id IS NOT DISTINCT FROM OLD.category_id'), isTrue);
    expect(migration.contains('party_activity_code'), isTrue);
    expect(migration.contains('Record the revised policy structure'), isTrue);
    expect(migration.contains('DROP TRIGGER IF EXISTS a_erp_parties_geo_customer_code ON public.erp_parties;'), isTrue);
    expect(migration.trimRight().endsWith('DROP TRIGGER IF EXISTS a_erp_parties_geo_customer_code ON public.erp_parties;'), isTrue);
    expect(migration.split(r'$function$').length.isOdd, isTrue);
    expect(migration.split('CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()').length, 2);
    expect(migration.split('CREATE TABLE IF NOT EXISTS public.erp_party_activities').length, 2);
  });

  test('party screen manages activity-specific party and geography links', () {
    final screen = File('lib/erp/screens/erp_parties_screen.dart').readAsStringSync();

    expect(screen.contains("from('erp_party_activities')"), isTrue);
    expect(screen.contains("'activity_code':selectedLinkActivity"), isTrue);
    expect(screen.contains("'geographic_area_id':selectedLinkArea"), isTrue);
    expect(screen.contains("'classification_id':selectedLinkClassification"), isTrue);
    expect(screen.contains("select('id,name_ar,name_en,activity_code,classification_code')"), isTrue);
    expect(screen.contains('party_kind.eq.both'), isTrue);
    expect(screen.contains("'shipping_company'"), isTrue);
    expect(screen.contains("'بيانات شركات الشحن'"), isTrue);
    expect(screen.contains("'silsila_shipping_companies'"), isTrue);
    final dashboard = File('lib/erp/erp_dashboard_screen.dart').readAsStringSync();
    final menu = File('lib/erp/services/erp_menu_catalog.dart').readAsStringSync();
    expect(dashboard.contains("initialKind: _page == 'بيانات الموردين' ? 'supplier' : _page == 'بيانات شركات الشحن' ? 'shipping_company' : 'customer'"), isTrue);
    expect(menu.contains("'بيانات شركات الشحن'"), isTrue);
    expect(screen.contains('لا يمكن حفظ العميل دون تحديد'), isFalse);
    expect(screen.contains('المحافظة (اختياري)'), isTrue);
  });
}
