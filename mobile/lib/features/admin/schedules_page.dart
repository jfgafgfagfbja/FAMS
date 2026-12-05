import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/auth_controller.dart';
import '../../core/formatters.dart';
import '../../core/roles.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/paged_list.dart';
import '../../widgets/portal_table.dart';
import 'class_detail_page.dart';

/// Toan bo lich hoc trong pham vi (P.DT/admin quan ly; P.CTSV/Khoa xem).
class SchedulesPage extends StatelessWidget {
  const SchedulesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final perms = Perms(context.watch<AuthController>().role);
    final api = context.read<ApiClient>();
    return PageBody(
      children: [
        PagedList<ScheduleItem>(
          searchHint: 'Tìm theo mã lớp, tên môn hoặc phòng',
          emptyMessage: 'Chưa có lịch học nào.',
          emptyIcon: Icons.calendar_month_outlined,
          fetch: (q, offset, limit) async {
            final page = await api.getPage('/schedules', query: {'q': q, 'offset': offset, 'limit': limit});
            return PageResult(page.items.map(ScheduleItem.fromJson).toList(), page.total);
          },
          actions: (reload) => [
            if (perms.editClasses)
              FilledButton.icon(
                onPressed: () async {
                  final classes = (await api.getPage('/classes')).items.map(ClassInfo.fromJson).toList();
                  if (!context.mounted) return;
                  if (await editSchedule(context, classId: null, classChoices: classes)) reload();
                },
                icon: const Icon(Icons.add),
                label: const Text('Thêm lịch học'),
              ),
          ],
          onRowTap: (s, _) => context.push('/classes/${s.classId}'),
          columns: [
            const PortalColumn('Mã lớp', width: 130),
            const PortalColumn('Môn học', flex: 2, minWidth: 190),
            const PortalColumn.center('Thứ', width: 90),
            const PortalColumn.center('Giờ học', width: 120),
            const PortalColumn('Phòng', flex: 1.2, minWidth: 110),
            const PortalColumn('Địa điểm điểm danh', flex: 1.6, minWidth: 160),
            PortalColumn.center(perms.editClasses ? 'Thao tác' : 'Chi tiết', width: 80),
          ],
          cells: (context, s, reload) => [
            CellText(s.classCode, bold: true),
            CellText(s.subjectName),
            CellText(weekdayLabel(s.weekday)),
            CellText('${hhmm(s.startTime)} – ${hhmm(s.endTime)}'),
            CellText(roomLabel(s.room)),
            CellText(s.locationName ?? 'Địa điểm mặc định'),
            perms.editClasses
                ? CellAction(
                    icon: Icons.edit_outlined,
                    tooltip: 'Sửa',
                    onPressed: () async {
                      if (await editSchedule(context, classId: s.classId, schedule: s)) reload();
                    },
                  )
                : CellAction(icon: Icons.open_in_new, tooltip: 'Xem lớp', onPressed: () => context.push('/classes/${s.classId}')),
          ],
        ),
      ],
    );
  }
}
