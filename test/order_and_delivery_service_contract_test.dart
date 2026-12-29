import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final orderSource = File('lib/services/order_service.dart').readAsStringSync();
  final deliverySource =
      File('lib/services/delivery_service.dart').readAsStringSync();

  test('Order service exposes order statuses, payment methods and RPCs', () {
    expect(orderSource, contains("'place_supplier_order'"));
    expect(orderSource, contains("'cancel_customer_order'"));
    expect(orderSource, contains("'انتظار قبول'"));
    expect(orderSource, contains("'تنفيذ'"));
    expect(orderSource, contains("'تحميل'"));
    expect(orderSource, contains("'توصيل'"));
    expect(orderSource, contains("'تم التسليم'"));
    expect(orderSource, contains("'مُلغي'"));
    expect(orderSource, contains("'نقدي'"));
    expect(orderSource, contains("'آجل مورد'"));
    expect(orderSource, contains("'محفظة كاش'"));
    expect(orderSource, contains("'تحويل بنكي'"));
    expect(orderSource, contains("'من الرصيد'"));
  });

  test('Order service scopes customer queries to the current user', () {
    expect(orderSource, contains(".eq('customer_id', _userId)"));
    expect(orderSource, contains("from('orders')"));
    expect(orderSource, contains("from('order_items')"));
  });

  test('Order service validates inputs with Arabic messages', () {
    expect(orderSource, contains('يجب تحديد المورد.'));
    expect(orderSource, contains('لا يمكن إنشاء طلب دون منتجات.'));
    expect(orderSource, contains('طريقة الدفع غير صحيحة.'));
    expect(orderSource, contains('يجب تحديد عنوان التوصيل.'));
    expect(orderSource, contains('رقم الطلب غير صالح.'));
    expect(orderSource, contains('اتصال Supabase غير متاح.'));
    expect(orderSource, contains('يجب تسجيل الدخول قبل إنشاء الطلب.'));
  });

  test('Delivery service exposes shipping RPCs and statuses', () {
    expect(deliverySource, contains("'shipping_company_update_delivery_status'"));
    expect(deliverySource, contains("rpc('admin_list_shipping_companies'"));
    expect(deliverySource, contains("'admin_save_shipping_company'"));
    expect(deliverySource, contains("'قيد الاستلام'"));
    expect(deliverySource, contains("'في الطريق'"));
    expect(deliverySource, contains("'تم التسليم'"));
    expect(deliverySource, contains("'ملغي'"));
    expect(deliverySource, contains("'مُلغي'"));
  });

  test('Delivery service scopes deliveries to the requesting user', () {
    expect(deliverySource, contains(".eq('requested_by', _userId)"));
    expect(deliverySource, contains("from('deliveries')"));
    expect(deliverySource, contains("from('shipping_companies')"));
  });

  test('Delivery service validates inputs with Arabic messages', () {
    expect(deliverySource, contains('معرّف الشحنة مطلوب.'));
    expect(deliverySource, contains('حالة الشحنة غير مدعومة.'));
    expect(deliverySource, contains('اسم شركة الشحن مطلوب.'));
    expect(deliverySource, contains('رقم الطلب المرتبط بالشحنة غير صحيح.'));
    expect(deliverySource, contains('يرجى استكمال بيانات الشحنة والعناوين.'));
    expect(deliverySource, contains('خدمة قاعدة البيانات غير متاحة حالياً.'));
    expect(deliverySource, contains('يجب تسجيل الدخول أولاً.'));
  });

  test('Delivery creation marks status and scopes by requested_by', () {
    final insertStart = deliverySource.indexOf('createDelivery(');
    final insertEnd =
        deliverySource.indexOf('getMyDeliveries(', insertStart);
    expect(insertStart, greaterThanOrEqualTo(0));
    expect(insertEnd, greaterThan(insertStart));
    final section = deliverySource.substring(insertStart, insertEnd);
    expect(section, contains("'requested_by': _userId"));
    expect(section, contains("'status': 'قيد الاستلام'"));
    expect(section, contains('.select()'));
    expect(section, contains('.single()'));
  });
}
