import 'package:flutter/material.dart';

/// Shared semantic state pill for ERP records and workflow statuses.
class ErpStatusBadge extends StatelessWidget {
  const ErpStatusBadge({
    super.key,
    required this.value,
    this.compact = false,
  });

  final String value;
  final bool compact;

  Color get _color {
    final status = value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    const success = <String>{
      'نشط', 'نشطة', 'فعال', 'فعالة', 'مفعل', 'مفعلة', 'active', 'enabled', 'completed', 'complete',
      'مكتمل', 'تم', 'مرحّل', 'مرحل', 'posted', 'fulfilled', 'approved',
      'مقبول', 'معتمد', 'paid', 'مدفوع', 'processed', 'تمت المعالجة',
    };
    const danger = <String>{
      'ملغي', 'ملغى', 'ملغية', 'ملغاة', 'مرفوض', 'مرفوضة', 'cancelled', 'canceled', 'rejected',
      'failed', 'فشل', 'متأخر', 'overdue', 'expired', 'منتهي', 'محذوف',
    };
    const warning = <String>{
      'قيد الانتظار', 'معلق', 'pending', 'waiting', 'partial', 'جزئي',
      'قيد المراجعة', 'تحت المراجعة', 'قيد المعالجة', 'processing',
    };
    const neutral = <String>{
      'غير مفعل', 'غير مفعلة', 'غير نشط', 'غير نشطة', 'معطل', 'معطلة', 'موقوف', 'موقوفة', 'مسودة', 'draft',
      'inactive', 'disabled', 'off', 'مغلق', 'closed',
    };
    if (success.contains(status)) return const Color(0xFF16865B);
    if (danger.contains(status)) return const Color(0xFFC53B48);
    if (warning.contains(status)) return const Color(0xFFC17A16);
    if (neutral.contains(status)) return const Color(0xFF73717C);
    // Open is an in-progress state, not a failure.
    if (status == 'open' || status == 'مفتوح' || status == 'قيد التنفيذ') {
      return const Color(0xFF65429A);
    }
    return const Color(0xFF65429A);
  }

  @override
  Widget build(BuildContext context) {
    final color = _color;
    return Semantics(
      label: 'الحالة: $value',
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 10,
          vertical: compact ? 3 : 4,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .10),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: color.withValues(alpha: .28)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: compact ? 6 : 7,
              height: compact ? 6 : 7,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
            Text(
              value,
              style: TextStyle(
                fontFamily: 'Tajawal',
                color: color,
                fontSize: compact ? 10 : 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
