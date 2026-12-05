import 'package:flutter/material.dart';

/// Mot cot cua [PortalTable]. Co [width] thi rong co dinh, khong thi chia phan con lai theo
/// [flex] nhung khong hep hon [minWidth] (hep hon thi bang cuon ngang).
class PortalColumn {
  const PortalColumn(this.label, {this.flex = 1, this.width, this.minWidth = 90, this.align = Alignment.centerLeft});

  /// Cot so (so luong, ty le...): can phai.
  const PortalColumn.number(this.label, {this.flex = 1, this.width, this.minWidth = 70}) : align = Alignment.centerRight;

  /// Cot ngan can giua (trang thai, ngay gio, thao tac...).
  const PortalColumn.center(this.label, {this.flex = 1, this.width, this.minWidth = 90}) : align = Alignment.center;

  final String label;
  final double flex;
  final double? width;
  final double minWidth;
  final Alignment align;

  double get _min => width ?? minWidth;
}

/// Mau bang theo cong thong tin sinh vien cua truong (sinhvien.dau.edu.vn): vien manh, tieu de
/// cot xanh dam, cot STT, bam ca hang. Hep hon tong do rong toi thieu thi cuon ngang (dien
/// thoai van thay bang nhu may tinh).
class PortalTable extends StatelessWidget {
  const PortalTable({
    super.key,
    required this.columns,
    required this.rows,
    this.showIndex = true,
    this.indexOffset = 0,
    this.onRowTap,
    this.rowColor,
    this.emptyMessage = 'Không có dữ liệu.',
  });

  final List<PortalColumn> columns;

  /// Moi hang la danh sach o, cung so luong voi [columns] (khong tinh cot STT).
  final List<List<Widget>> rows;
  final bool showIndex;

  /// STT bat dau tu indexOffset + 1 (phan trang: so thu tu noi tiep qua cac trang).
  final int indexOffset;
  final void Function(int index)? onRowTap;
  final Color? Function(int index)? rowColor;
  final String emptyMessage;

  static const indexWidth = 52.0;
  static const _lightLine = Color(0xFFDDE3EA);
  static const _lightHeader = Color(0xFF1E73D2);

  double get minWidth => (showIndex ? indexWidth : 0) + columns.fold<double>(0, (sum, c) => sum + c._min);

  @override
  Widget build(BuildContext context) {
    assert(rows.every((r) => r.length == columns.length), 'Moi hang phai co ${columns.length} o');
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final line = dark ? theme.colorScheme.outlineVariant : _lightLine;
    final headerColor = dark ? const Color(0xFF7DB8F2) : _lightHeader;

    Widget header(String label) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          child: Text(label, textAlign: TextAlign.center, style: TextStyle(color: headerColor, fontWeight: FontWeight.w700, fontSize: 14)),
        );

    Widget cell(int row, Widget child, Alignment align) {
      final content = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        child: Align(alignment: align, child: DefaultTextStyle.merge(style: const TextStyle(fontSize: 13.5, height: 1.35), child: child)),
      );
      return onRowTap == null ? content : TableRowInkWell(onTap: () => onRowTap!(row), child: content);
    }

    final widths = <int, TableColumnWidth>{
      if (showIndex) 0: const FixedColumnWidth(indexWidth),
      for (var i = 0; i < columns.length; i++)
        i + (showIndex ? 1 : 0): columns[i].width != null ? FixedColumnWidth(columns[i].width!) : FlexColumnWidth(columns[i].flex),
    };

    final table = Table(
      border: TableBorder.all(color: line),
      columnWidths: widths,
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        TableRow(
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: line, width: 2))),
          children: [
            if (showIndex) header('STT'),
            for (final c in columns) header(c.label),
          ],
        ),
        for (var r = 0; r < rows.length; r++)
          TableRow(
            decoration: BoxDecoration(color: rowColor?.call(r)),
            children: [
              if (showIndex) cell(r, Text('${indexOffset + r + 1}'), Alignment.center),
              for (var i = 0; i < columns.length; i++) cell(r, rows[r][i], columns[i].align),
            ],
          ),
      ],
    );

    // Nen trang ca khi bang nam thang tren nen xam cua trang (man hinh hep, khong co khung).
    final body = ColoredBox(
      color: theme.colorScheme.surface,
      child: rows.isNotEmpty
        ? table
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              table,
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
                decoration: BoxDecoration(border: Border(left: BorderSide(color: line), right: BorderSide(color: line), bottom: BorderSide(color: line))),
                child: Text(emptyMessage, textAlign: TextAlign.center, style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
              ),
            ],
          ),
    );

    return Material(
      type: MaterialType.transparency,
      child: LayoutBuilder(
        builder: (context, constraints) =>
            constraints.maxWidth >= minWidth ? body : _HorizontalScroll(width: minWidth, child: body),
      ),
    );
  }
}

/// Bang rong hon cho co san: giu do rong toi thieu va cuon ngang, thanh cuon luon hien.
class _HorizontalScroll extends StatefulWidget {
  const _HorizontalScroll({required this.width, required this.child});

  final double width;
  final Widget child;

  @override
  State<_HorizontalScroll> createState() => _HorizontalScrollState();
}

class _HorizontalScrollState extends State<_HorizontalScroll> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scrollbar(
      controller: _controller,
      thumbVisibility: true,
      child: SingleChildScrollView(
        controller: _controller,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.only(bottom: 12),
        child: SizedBox(width: widget.width, child: widget.child),
      ),
    );
  }
}

/// O chu trong bang: rong thi hien gach ngang cho de doc.
class CellText extends StatelessWidget {
  const CellText(this.value, {super.key, this.bold = false, this.color, this.maxLines});

  final String? value;
  final bool bold;
  final Color? color;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final text = value == null || value!.trim().isEmpty ? '—' : value!;
    return Text(
      text,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: TextStyle(fontWeight: bold ? FontWeight.w600 : null, color: color),
    );
  }
}

/// Nut icon nho trong cot "Thao tác".
class CellAction extends StatelessWidget {
  const CellAction({super.key, required this.icon, required this.tooltip, required this.onPressed, this.color});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 19),
      color: color ?? Theme.of(context).colorScheme.onSurfaceVariant,
      style: cellButtonStyle,
    );
  }
}

/// Nut trong o bang dung dung 34x34: tren Android/iOS (ca trinh duyet dien thoai) Flutter mac
/// dinh noi vung bam cua nut icon ra 48x48, lam cot "Thao tác" tran.
final cellButtonStyle = IconButton.styleFrom(
  minimumSize: const Size(34, 34),
  maximumSize: const Size(34, 34),
  padding: EdgeInsets.zero,
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
);

/// Nut "..." mo menu thao tac khac trong o bang, cung co voi [CellAction].
class CellMenu<T> extends StatelessWidget {
  const CellMenu({super.key, required this.items, required this.onSelected, this.tooltip = 'Thao tác khác'});

  final List<PopupMenuEntry<T>> items;
  final void Function(T value) onSelected;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<T>(
      tooltip: tooltip,
      onSelected: onSelected,
      itemBuilder: (context) => items,
      style: cellButtonStyle,
      padding: EdgeInsets.zero,
      icon: Icon(Icons.more_vert, size: 19, color: Theme.of(context).colorScheme.onSurfaceVariant),
    );
  }
}

/// Hang cac nut [CellAction] trong mot o; cot hep hon thi xuong dong thay vi tran.
class CellActions extends StatelessWidget {
  const CellActions(this.children, {super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Wrap(alignment: WrapAlignment.center, children: children);
}

/// O ghi chu vien dut nen xanh nhat, nhu dong "Chọn dòng để xem thêm thông tin" cua cong truong.
class InfoNote extends StatelessWidget {
  const InfoNote({super.key, required this.child, this.icon = Icons.info_outline});

  /// Ghi chu chi co mot doan chu.
  InfoNote.text(String text, {super.key, this.icon = Icons.info_outline}) : child = Text(text);

  final Widget child;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final border = dark ? Theme.of(context).colorScheme.outline : const Color(0xFF9FC6D8);
    return CustomPaint(
      foregroundPainter: _DashedBorder(color: border),
      child: Container(
        color: dark ? const Color(0x1429B6F6) : const Color(0xFFEFFAFD),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: dark ? const Color(0xFF7DB8F2) : const Color(0xFF1E73D2)),
            const SizedBox(width: 10),
            Expanded(child: DefaultTextStyle.merge(style: const TextStyle(fontSize: 13.5, height: 1.4), child: child)),
          ],
        ),
      ),
    );
  }
}

class _DashedBorder extends CustomPainter {
  const _DashedBorder({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    const dash = 4.0;
    const gap = 3.0;
    void line(Offset from, Offset to) {
      final length = (to - from).distance;
      final direction = (to - from) / length;
      for (var d = 0.0; d < length; d += dash + gap) {
        final end = d + dash > length ? length : d + dash;
        canvas.drawLine(from + direction * d, from + direction * end, paint);
      }
    }

    final w = size.width - 0.5;
    final h = size.height - 0.5;
    line(const Offset(0.5, 0.5), Offset(w, 0.5));
    line(Offset(w, 0.5), Offset(w, h));
    line(Offset(w, h), Offset(0.5, h));
    line(Offset(0.5, h), const Offset(0.5, 0.5));
  }

  @override
  bool shouldRepaint(_DashedBorder oldDelegate) => oldDelegate.color != color;
}
