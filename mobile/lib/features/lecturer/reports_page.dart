import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/api_client.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/dashboard.dart';
import '../../widgets/portal_table.dart';

/// Bao cao chuyen can theo lop: thong ke tung SV, loc SV canh bao, xuat Excel.
class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key, this.initialClassId});

  final int? initialClassId;

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  late int? _classId = widget.initialClassId;
  bool _onlyWarnings = false;
  bool _exporting = false;

  Future<List<ClassInfo>> _loadClasses() async {
    final page = await context.read<ApiClient>().getPage('/classes');
    final classes = page.items.map(ClassInfo.fromJson).toList();
    if (_classId == null && classes.isNotEmpty) _classId = classes.first.id;
    return classes;
  }

  Future<void> _export(ClassInfo clazz) async {
    setState(() => _exporting = true);
    try {
      final bytes = await context.read<ApiClient>().getBytes('/reports/attendance/export', query: {
        'class_id': clazz.id,
        'semester': clazz.semester,
      });
      final filename = 'diemdanh_${clazz.classCode}_${clazz.semester}.xlsx';
      await SharePlus.instance.share(ShareParams(
        files: [XFile.fromData(bytes, name: filename, mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')],
        fileNameOverrides: [filename],
        subject: 'Báo cáo điểm danh ${clazz.classCode}',
      ));
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AsyncLoader<List<ClassInfo>>(
      load: _loadClasses,
      builder: (context, classes, _) {
        if (classes.isEmpty) {
          return const EmptyView(icon: Icons.class_outlined, message: 'Không có lớp học phần nào trong phạm vi của bạn.');
        }
        final clazz = classes.firstWhere((c) => c.id == _classId, orElse: () => classes.first);
        return PageBody(
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 380,
                  child: DropdownButtonFormField<int>(
                    initialValue: clazz.id,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Lớp học phần'),
                    items: [
                      for (final c in classes)
                        DropdownMenuItem(value: c.id, child: Text('${c.classCode} — ${c.subjectName} (${formatSemester(c.semester)})', overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (v) => setState(() => _classId = v),
                  ),
                ),
                FilterChip(label: const Text('Chỉ SV cảnh báo'), selected: _onlyWarnings, onSelected: (v) => setState(() => _onlyWarnings = v)),
                FilledButton.icon(
                  onPressed: _exporting ? null : () => _export(clazz),
                  icon: const Icon(Icons.file_download_outlined),
                  label: Text(_exporting ? 'Đang xuất…' : 'Xuất Excel'),
                ),
                OutlinedButton.icon(
                  onPressed: () => context.push('/classes/${clazz.id}'),
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Chi tiết lớp'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            AsyncLoader<List<ClassStatRow>>(
              loadKey: clazz.id,
              load: () async {
                final data = await context.read<ApiClient>().get('/reports/attendance/${clazz.id}') as List<dynamic>;
                return data.map((e) => ClassStatRow.fromJson(e as Json)).toList();
              },
              builder: (context, rows, _) {
                final visible = _onlyWarnings ? rows.where((r) => r.warning).toList() : rows;
                // So buoi da dong cua lop = so buoi nhieu nhat ma mot SV co ban ghi.
                final sessions = rows.fold<int>(0, (m, r) => r.totalSessions > m ? r.totalSessions : m);
                final records = rows.fold<int>(0, (sum, r) => sum + r.totalSessions);
                final attended = rows.fold<int>(0, (sum, r) => sum + r.present + r.manual + r.late);
                final warnings = rows.where((r) => r.warning).length;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ResponsiveGrid(
                      minItemWidth: 200,
                      maxColumns: 4,
                      spacing: kCardGap,
                      children: [
                        DashTile(label: 'Sĩ số lớp', value: '${clazz.studentCount ?? rows.length}', icon: Icons.groups_outlined),
                        DashTile(label: 'Buổi đã điểm danh', value: '$sessions', icon: Icons.event_available_outlined, tone: TileTone.blue),
                        DashTile(
                          label: 'Tỉ lệ có mặt (kể cả muộn)',
                          value: records == 0 ? '—' : percent(attended / records),
                          icon: Icons.fact_check_outlined,
                          tone: TileTone.blue,
                        ),
                        DashTile(label: 'SV vượt ngưỡng vắng', value: '$warnings', icon: Icons.warning_amber_rounded, tone: TileTone.amber),
                      ],
                    ),
                    const SizedBox(height: 18),
                    PortalTable(
                      emptyMessage: rows.isEmpty ? 'Lớp chưa có buổi điểm danh nào đã đóng.' : 'Không có sinh viên vượt ngưỡng vắng.',
                      rowColor: (i) => visible[i].warning ? AppColors.danger.withValues(alpha: 0.07) : null,
                      columns: const [
                        PortalColumn('MSSV', width: 130),
                        PortalColumn('Họ tên', flex: 2, minWidth: 200),
                        PortalColumn.number('Có mặt', width: 80),
                        PortalColumn.number('Muộn', width: 72),
                        PortalColumn.number('Vắng', width: 72),
                        PortalColumn.number('Có phép', width: 84),
                        PortalColumn.number('% vắng', width: 86),
                        PortalColumn.center('Cảnh báo', width: 120),
                      ],
                      rows: [
                        for (final r in visible)
                          [
                            CellText(r.studentCode),
                            CellText(r.fullName, bold: true),
                            Text('${r.present + r.manual}'),
                            Text('${r.late}'),
                            Text('${r.absent}'),
                            Text('${r.excused}'),
                            Text(percent(r.absentRatio), style: TextStyle(color: r.warning ? AppColors.danger : null, fontWeight: FontWeight.w600)),
                            r.warning ? const StatusChip(label: 'Vượt ngưỡng', color: AppColors.danger) : const Text('—'),
                          ],
                      ],
                    ),
                  ],
                );
              },
            ),
          ],
        );
      },
    );
  }
}
