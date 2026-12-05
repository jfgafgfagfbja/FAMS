import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/auth_controller.dart';
import '../../core/formatters.dart';
import '../../core/roles.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/portal_table.dart';

/// Danh sach phien diem danh trong pham vi xem (GV: lop minh day, Khoa: lop Khoa quan ly).
class SessionsPage extends StatefulWidget {
  const SessionsPage({super.key, this.classId, this.embedded = false});

  final int? classId;
  final bool embedded;

  @override
  State<SessionsPage> createState() => _SessionsPageState();
}

class _SessionsPageState extends State<SessionsPage> {
  String? _status;

  Future<List<SessionDetail>> _load() async {
    final data = await context.read<ApiClient>().get('/sessions', query: {
      'status': _status,
      'class_id': widget.classId,
      'limit': 200,
    }) as List<dynamic>;
    return data.map((e) => SessionDetail.fromJson(e as Json)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final perms = Perms(context.watch<AuthController>().role);
    final filters = SegmentedButton<String?>(
      segments: const [
        ButtonSegment(value: null, label: Text('Tất cả')),
        ButtonSegment(value: 'open', label: Text('Đang mở')),
        ButtonSegment(value: 'closed', label: Text('Đã đóng')),
      ],
      selected: {_status},
      onSelectionChanged: (value) => setState(() => _status = value.first),
    );

    void open(SessionDetail s) =>
        context.push(s.isOpen && perms.operateAttendance ? '/sessions/${s.id}/scan' : '/sessions/${s.id}');

    Widget list(List<SessionDetail> sessions) => PortalTable(
          emptyMessage: 'Chưa có phiên điểm danh nào.',
          onRowTap: (i) => open(sessions[i]),
          columns: const [
            PortalColumn('Mã lớp', width: 110),
            PortalColumn('Môn học', flex: 2, minWidth: 160),
            PortalColumn.center('Ngày', width: 110),
            PortalColumn.center('Giờ học', width: 112),
            PortalColumn('Phòng', flex: 1.2, minWidth: 100),
            PortalColumn('Giảng viên', flex: 1.6, minWidth: 140),
            PortalColumn.center('Trạng thái', width: 116),
          ],
          rows: [
            for (final s in sessions)
              [
                CellText(s.classCode, bold: true),
                CellText(s.subjectName),
                Text('${weekdayLabel(s.sessionDate.weekday - 1)}\n${fmtDate(s.sessionDate)}', textAlign: TextAlign.center),
                Text('${hhmm(s.startTime)} – ${hhmm(s.endTime)}'),
                CellText(roomLabel(s.room)),
                CellText(s.lecturerName),
                StatusChip(
                  label: s.isOpen ? 'Đang mở' : 'Đã đóng',
                  color: s.isOpen ? statusColor('open') : statusColor(null),
                  icon: s.isOpen ? Icons.videocam_outlined : Icons.task_alt,
                ),
              ],
          ],
        );

    return AsyncLoader<List<SessionDetail>>(
      loadKey: _status,
      load: _load,
      builder: (context, sessions, reload) {
        if (widget.embedded) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Align(alignment: Alignment.centerLeft, child: filters),
            const SizedBox(height: 12),
            list(sessions),
          ]);
        }
        return PageBody(
          onRefresh: reload,
          children: [Align(alignment: Alignment.centerLeft, child: filters), const SizedBox(height: 12), list(sessions)],
        );
      },
    );
  }
}
