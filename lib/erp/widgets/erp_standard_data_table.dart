import 'package:flutter/material.dart';

/// Shared ERP table metrics and header treatment.
///
/// New catalog screens should use this wrapper instead of setting row metrics
/// independently so the compact ERP table contract stays consistent.
///
/// Keep table-specific columns and row actions in the screen; this widget owns
/// the consistent density and visual defaults used across ERP catalogs.
class ErpStandardDataTable extends StatelessWidget {
  const ErpStandardDataTable({
    super.key,
    required this.columns,
    required this.rows,
    this.headingColor = const Color(0xFFF5EFFB),
    this.headingHeight = 36,
    this.rowHeight = 36,
    this.horizontalMargin = 2,
    this.columnSpacing = 2,
    this.dividerThickness = 0.7,
    this.headingTextStyle,
    this.dataTextStyle,
    this.checkboxHorizontalMargin,
    this.onSelectAll,
    this.showCheckboxColumn = true,
    this.sortColumnIndex,
    this.sortAscending = true,
  });

  final List<DataColumn> columns;
  final List<DataRow> rows;
  final Color headingColor;
  final double headingHeight;
  final double rowHeight;
  final double horizontalMargin;
  final double columnSpacing;
  final double dividerThickness;
  final TextStyle? headingTextStyle;
  final TextStyle? dataTextStyle;
  final double? checkboxHorizontalMargin;
  final ValueChanged<bool?>? onSelectAll;
  final bool showCheckboxColumn;
  final int? sortColumnIndex;
  final bool sortAscending;

  String _plainText(Widget widget) {
    if (widget is Text) return widget.data ?? widget.textSpan?.toPlainText() ?? '';
    if (widget is Padding) return _plainText(widget.child);
    if (widget is SizedBox) return widget.child == null ? '' : _plainText(widget.child!);
    if (widget is Align) return _plainText(widget.child);
    if (widget is Center) return _plainText(widget.child);
    if (widget is Container) return widget.child == null ? '' : _plainText(widget.child!);
    if (widget is Tooltip) return _plainText(widget.child);
    return '';
  }

  List<DataRow> _rowsInCodeOrder() {
    // Apply the shared code-order policy only when this table explicitly has
    // a code column. Event/transaction tables without a code column keep their
    // authored business order (date, sequence, hierarchy, etc.).
    final codeColumn = columns.indexWhere((column) =>
        _plainText(column.label).contains('كود') ||
        _plainText(column.label).toLowerCase().contains('code'));
    if (codeColumn < 0 || rows.length < 2) return rows;
    final sorted = List<DataRow>.of(rows);
    String codeOf(DataRow row) {
      if (codeColumn >= row.cells.length) return '';
      return _plainText(row.cells[codeColumn].child).trim();
    }
    sorted.sort((a, b) {
      final left = codeOf(a);
      final right = codeOf(b);
      final numericAware = RegExp(r'^(.*?)(\\d+)
      headingRowColor: WidgetStateProperty.all(headingColor),
      headingRowHeight: headingHeight,
      dataRowMinHeight: rowHeight,
      dataRowMaxHeight: rowHeight,
      horizontalMargin: horizontalMargin,
      columnSpacing: columnSpacing,
      dividerThickness: dividerThickness,
      headingTextStyle: headingTextStyle,
      dataTextStyle: dataTextStyle,
      checkboxHorizontalMargin: checkboxHorizontalMargin,
      onSelectAll: onSelectAll,
      showCheckboxColumn: showCheckboxColumn,
      sortColumnIndex: sortColumnIndex,
      sortAscending: sortAscending,
      columns: columns,
      rows: orderedRows,
    );
  }
}
);
      final lm = numericAware.firstMatch(left);
      final rm = numericAware.firstMatch(right);
      if (lm != null && rm != null && lm.group(1) == rm.group(1)) {
        final prefix = lm.group(1)!.compareTo(rm.group(1)!);
        if (prefix != 0) return prefix;
        final number = int.parse(lm.group(2)!).compareTo(int.parse(rm.group(2)!));
        if (number != 0) return number;
      }
      return left.compareTo(right);
    });
    return sorted;
  }

  @override
  Widget build(BuildContext context) {
    final orderedRows = _rowsInCodeOrder();
    return DataTable(
      headingRowColor: WidgetStateProperty.all(headingColor),
      headingRowHeight: headingHeight,
      dataRowMinHeight: rowHeight,
      dataRowMaxHeight: rowHeight,
      horizontalMargin: horizontalMargin,
      columnSpacing: columnSpacing,
      dividerThickness: dividerThickness,
      headingTextStyle: headingTextStyle,
      dataTextStyle: dataTextStyle,
      checkboxHorizontalMargin: checkboxHorizontalMargin,
      onSelectAll: onSelectAll,
      showCheckboxColumn: showCheckboxColumn,
      sortColumnIndex: sortColumnIndex,
      sortAscending: sortAscending,
      columns: columns,
      rows: rows,
    );
  }
}
