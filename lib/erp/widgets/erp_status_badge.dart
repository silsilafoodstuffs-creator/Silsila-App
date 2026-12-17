import 'package:flutter/material.dart';

/// Consistent semantic status pill for ERP records and workflow states.
class ErpStatusBadge extends StatelessWidget {
  const ErpStatusBadge({super.key, required this.value, this.compact = false});

  final String value;
  final bool compact;

  Color get _color {
    final status = value.trim().toLowerCase();
    if (['نشط', 'فعال', 'مفعل', 'active', 'enabled', 'completed', 'complete',
      'مكتمل', 'تم', 'مرحّل', 'posted', 'fulfilled', 'approved', 'مقبول'].contains(status)) {
      return const Color(0xFF16865B);
    }
    if (['ملغي', 'ملغى', 'مرفوض', 'cancelled', 'canceled', 'rejected', 'failed',
      'فشل', 'متأخر', 'overdue', 'open', 'مفتوح'].contains(status)) {
      return const Color(0xFFC53B48);
    }
    if (['قيد الانتظار', 'معلق', 'pending', 'waiting', 'partial', 'جزئي',
      'قيد المراجعة', 'تحت المراجعة'].contains(status)) {
      return const Color(0xFFC17A16);
    }
    if (['غير مفعل', 'غير نشط', 'معطل', 'موقوف', 'مسودة', 'draft',
      'inactive', 'disabled', 'off', 'مغلق'].contains(status)) {
      return const Color(0xFF73717C);
    }
    return const Color(0xFF65429A);
  }

  @override
  Widget build(BuildContext context) {
    final color = _color;
    return AnimatedContainer(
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
    );
  }
}
