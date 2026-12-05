import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api_client.dart';
import 'common.dart';
import 'portal_table.dart';

/// Danh sach co o tim kiem + phan trang theo X-Total-Count - dung cho cac trang quan
/// ly (sinh vien, giang vien, lop, lich, phu huynh, can bo).
///
/// Co [columns] + [cells] thi hien dang bang kieu cong truong ([PortalTable], STT noi tiep
/// qua cac trang); khong thi moi dong la mot widget tu [itemBuilder].
class PagedList<T> extends StatefulWidget {
  const PagedList({
    super.key,
    required this.fetch,
    this.itemBuilder,
    this.columns,
    this.cells,
    this.onRowTap,
    this.searchHint = 'Tìm kiếm…',
    this.filters,
    this.actions,
    this.emptyMessage = 'Không có dữ liệu',
    this.emptyIcon = Icons.inbox_outlined,
    this.pageSize = 20,
    this.filterKey,
  }) : assert(itemBuilder != null || (columns != null && cells != null), 'Can itemBuilder hoac columns + cells');

  final Future<PageResult<T>> Function(String query, int offset, int limit) fetch;
  final Widget Function(BuildContext context, T item, VoidCallback reload)? itemBuilder;

  /// Cot cua bang (khong tinh cot STT tu them).
  final List<PortalColumn>? columns;

  /// Cac o cua mot dong, cung thu tu voi [columns].
  final List<Widget> Function(BuildContext context, T item, VoidCallback reload)? cells;

  /// Bam ca dong trong bang.
  final void Function(T item, VoidCallback reload)? onRowTap;
  final String searchHint;

  /// Widget bo loc them (dropdown khoa, hoc ky...) dat canh o tim kiem.
  final List<Widget>? filters;

  /// Nut thao tac (vd "Thêm") o dau danh sach; nhan ham reload de goi sau khi tao.
  final List<Widget> Function(VoidCallback reload)? actions;
  final String emptyMessage;
  final IconData emptyIcon;
  final int pageSize;

  /// Doi gia tri nay khi bo loc thay doi de tai lai tu trang dau.
  final Object? filterKey;

  @override
  State<PagedList<T>> createState() => _PagedListState<T>();
}

class _PagedListState<T> extends State<PagedList<T>> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<T> _items = [];
  int _total = 0;
  int _page = 0;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant PagedList<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filterKey != widget.filterKey) {
      _page = 0;
      _load();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.fetch(_search.text.trim(), _page * widget.pageSize, widget.pageSize);
      if (!mounted) return;
      setState(() {
        _items = result.items;
        _total = result.total;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = errorText(e);
        _loading = false;
      });
    }
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      _page = 0;
      _load();
    });
  }

  void _goToPage(int page) {
    _page = page;
    _load();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.columns != null) return _buildTable(context);
    final pageCount = (_total / widget.pageSize).ceil();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _toolbar(),
        const SizedBox(height: 12),
        if (_loading) const LinearProgressIndicator(minHeight: 2) else const SizedBox(height: 2),
        if (_error != null)
          ErrorView(message: _error!, onRetry: _load)
        else if (!_loading && _items.isEmpty)
          EmptyView(icon: widget.emptyIcon, message: widget.emptyMessage)
        else
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < _items.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  widget.itemBuilder!(context, _items[i], _load),
                ],
              ],
            ),
          ),
        if (pageCount > 1)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text('Tổng $_total · Trang ${_page + 1}/$pageCount'),
                IconButton(
                  onPressed: _page > 0 && !_loading ? () => _goToPage(_page - 1) : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                IconButton(
                  onPressed: _page + 1 < pageCount && !_loading ? () => _goToPage(_page + 1) : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _toolbar() => Wrap(
        spacing: 12,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 320,
            child: TextField(
              controller: _search,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: widget.searchHint),
            ),
          ),
          ...?widget.filters,
          ...?widget.actions?.call(_load),
        ],
      );

  Widget _buildTable(BuildContext context) {
    final pageCount = (_total / widget.pageSize).ceil();
    final first = _page * widget.pageSize;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _toolbar(),
        const SizedBox(height: 12),
        if (_loading) const LinearProgressIndicator(minHeight: 2) else const SizedBox(height: 2),
        if (_error != null)
          ErrorView(message: _error!, onRetry: _load)
        // Lan tai dau chua co gi: chi thanh tien trinh, khong nhay "Không có dữ liệu".
        else if (!(_loading && _items.isEmpty))
          PortalTable(
            columns: widget.columns!,
            rows: [for (final item in _items) widget.cells!(context, item, _load)],
            indexOffset: first,
            emptyMessage: widget.emptyMessage,
            onRowTap: widget.onRowTap == null ? null : (i) => widget.onRowTap!(_items[i], _load),
          ),
        if (_total > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text('Hiển thị ${first + 1}–${first + _items.length} / $_total', style: TextStyle(color: muted)),
                if (pageCount > 1) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Trang trước',
                    onPressed: _page > 0 && !_loading ? () => _goToPage(_page - 1) : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text('${_page + 1}/$pageCount'),
                  IconButton(
                    tooltip: 'Trang sau',
                    onPressed: _page + 1 < pageCount && !_loading ? () => _goToPage(_page + 1) : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
