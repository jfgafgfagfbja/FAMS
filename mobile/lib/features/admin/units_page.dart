import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/form_dialog.dart';
import '../../widgets/pickers.dart';
import '../../widgets/portal_table.dart';

/// Quan ly don vi (Khoa, Phong Dao tao, Phong CTSV, Ban nganh) - chi admin.
class UnitsPage extends StatelessWidget {
  const UnitsPage({super.key});

  Future<bool> _edit(BuildContext context, {Unit? unit}) async {
    final api = context.read<ApiClient>();
    final creating = unit == null;
    final values = await showFormDialog(
      context,
      title: creating ? 'Thêm đơn vị' : 'Sửa đơn vị',
      fields: [
        const FieldSpec('code', 'Mã đơn vị', helper: 'VD: K-CNTT, P-DT'),
        const FieldSpec('name', 'Tên đơn vị'),
        if (creating)
          FieldSpec('type', 'Loại đơn vị', kind: FieldKind.dropdown,
              helper: 'Quyết định vai trò của cán bộ thuộc đơn vị, không đổi được sau khi tạo',
              options: [for (final t in unitTypes) (t, unitTypeLabel(t))]),
      ],
      initial: unit == null ? const {'type': 'faculty'} : {'code': unit.code, 'name': unit.name},
    );
    if (values == null || !context.mounted) return false;
    final ok = await runAction(
      context,
      () => creating ? api.post('/units', data: values) : api.patch('/units/${unit.id}', data: values),
      success: creating ? 'Đã thêm đơn vị' : 'Đã cập nhật đơn vị',
    );
    if (ok) UnitCache.invalidate();
    return ok;
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    return AsyncLoader<List<Unit>>(
      load: () => UnitCache.load(api, force: true),
      builder: (context, units, reload) {
        // Mot bang, xep theo loai don vi (Khoa truoc, roi cac phong, ban nganh).
        final sorted = [...units]..sort((a, b) {
            final byType = unitTypes.indexOf(a.type).compareTo(unitTypes.indexOf(b.type));
            return byType != 0 ? byType : a.name.compareTo(b.name);
          });
        return PageBody(
          onRefresh: reload,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: () async {
                  if (await _edit(context)) reload();
                },
                icon: const Icon(Icons.add),
                label: const Text('Thêm đơn vị'),
              ),
            ),
            const SizedBox(height: 14),
            PortalTable(
              emptyMessage: 'Chưa có đơn vị nào.',
              columns: const [
                PortalColumn('Mã đơn vị', width: 150),
                PortalColumn('Tên đơn vị', flex: 3, minWidth: 220),
                PortalColumn('Loại đơn vị', flex: 1.5, minWidth: 160),
                PortalColumn.center('Thao tác', width: 96),
              ],
              rows: [
                for (final unit in sorted)
                  [
                    CellText(unit.code, bold: true),
                    CellText(unit.name),
                    CellText(unitTypeLabel(unit.type)),
                    CellActions([
                      CellAction(
                        icon: Icons.edit_outlined,
                        tooltip: 'Sửa',
                        onPressed: () async {
                          if (await _edit(context, unit: unit)) reload();
                        },
                      ),
                      CellAction(
                        icon: Icons.delete_outline,
                        tooltip: 'Xóa',
                        color: AppColors.danger,
                        onPressed: () async {
                          final ok = await confirmDialog(context,
                              title: 'Xóa đơn vị?',
                              message: 'Chỉ xóa được khi đơn vị chưa có cán bộ, SV, GV hoặc lớp học phần.',
                              confirmLabel: 'Xóa',
                              destructive: true);
                          if (ok && context.mounted && await runAction(context, () => api.delete('/units/${unit.id}'), success: 'Đã xóa')) {
                            UnitCache.invalidate();
                            reload();
                          }
                        },
                      ),
                    ]),
                  ],
              ],
            ),
          ],
        );
      },
    );
  }
}
