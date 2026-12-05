import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/auth_controller.dart';
import '../../core/formatters.dart';
import '../../core/roles.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import 'schedule_pdf.dart';

/// Ca hoc theo gio bat dau, giong cot "Ca hoc" cua lich tuan tren cong thong tin cua truong.
enum StudyShift {
  morning('Sáng'),
  afternoon('Chiều'),
  evening('Tối');

  const StudyShift(this.label);
  final String label;
}

/// Sang: bat dau truoc 12h. Chieu: 12h - truoc 18h. Toi: tu 18h.
StudyShift shiftOf(String startTime) {
  final hour = int.tryParse(startTime.split(':').first) ?? 0;
  if (hour < 12) return StudyShift.morning;
  if (hour < 18) return StudyShift.afternoon;
  return StudyShift.evening;
}

/// Mau cua the lich. Cong cua truong to mau theo loai lich (ly thuyet, thuc hanh...); FAMS
/// khong co du lieu do nen to theo trang thai diem danh, kem chu thich o cuoi bang.
class SlotStyle {
  const SlotStyle(this.label, this.background, {this.foreground = _ink});

  final String label;
  final Color background;
  final Color foreground;

  static const _ink = Color(0xFF14213D);
  static const notChecked = SlotStyle('Chưa điểm danh', Color(0xFFE9ECEF));
  static const notOpened = SlotStyle('Chưa mở phiên', Color(0xFFE9ECEF));
  static const open = SlotStyle('Đang mở điểm danh', Color(0xFF9AD3FF));
  static const present = SlotStyle('Có mặt', Color(0xFF6CC24A));
  static const late = SlotStyle('Đi muộn', Color(0xFFFFC861));
  static const excused = SlotStyle('Có phép', Color(0xFFFFF59A));
  static const absent = SlotStyle('Vắng', Color(0xFFE8513F), foreground: Colors.white);
  static const closed = SlotStyle('Đã điểm danh xong', Color(0xFF6CC24A));

  static List<SlotStyle> legendFor(String role) => role == Roles.student
      ? const [notChecked, open, present, late, excused, absent]
      : const [notOpened, open, closed];
}

SlotStyle slotStyle(WeekSlot slot, String role) {
  if (role == Roles.student) {
    return switch (slot.myStatus) {
      'present' || 'manual' => SlotStyle.present,
      'late' => SlotStyle.late,
      'excused' => SlotStyle.excused,
      'absent' => SlotStyle.absent,
      _ => slot.sessionStatus == 'open' ? SlotStyle.open : SlotStyle.notChecked,
    };
  }
  return switch (slot.sessionStatus) {
    'open' => SlotStyle.open,
    'closed' => SlotStyle.closed,
    _ => SlotStyle.notOpened,
  };
}

/// Lich hoc/day theo tuan: SV tu diem danh, GV mo phien/vao phien, phong ban xem ket qua.
/// Man hinh rong: bang tuan (cot = ngay, hang = ca) nhu cong thong tin cua truong.
/// Man hinh hep: danh sach theo ngay.
class WeekSchedulePage extends StatefulWidget {
  const WeekSchedulePage({super.key});

  /// Noi dung rong tu muc nay tro len thi hien dang bang tuan.
  static const gridBreakpoint = 860.0;

  @override
  State<WeekSchedulePage> createState() => _WeekSchedulePageState();
}

class _WeekSchedulePageState extends State<WeekSchedulePage> {
  DateTime _picked = dateOnly(DateTime.now());
  DateTime _monday = mondayOf(DateTime.now());
  int? _opening;

  Future<List<WeekSlot>> _load() async {
    final data = await context.read<ApiClient>().get('/schedules/week', query: {'start': isoDate(_monday)}) as List<dynamic>;
    return data.map((e) => WeekSlot.fromJson(e as Json)).toList();
  }

  void _goTo(DateTime day) => setState(() {
        _picked = dateOnly(day);
        _monday = mondayOf(day);
      });

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _picked,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: 'Chọn ngày trong tuần cần xem',
    );
    if (picked != null) _goTo(picked);
  }

  Future<void> _openSession(WeekSlot slot) async {
    setState(() => _opening = slot.scheduleId);
    try {
      final data = await context.read<ApiClient>().post('/sessions', data: {
        'schedule_id': slot.scheduleId,
        'session_date': isoDate(DateTime.now()),
      }) as Json;
      if (mounted) context.push('/sessions/${data['id']}/scan');
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }

  /// Xuat thoi khoa bieu tuan ra PDF: web mo hop thoai in cua trinh duyet, Android/iOS mo
  /// man in/chia se cua he dieu hanh.
  Future<void> _print(List<WeekSlot> slots) async {
    final me = context.read<AuthController>().me!;
    final owner = switch (me.role) {
      Roles.student => 'Sinh viên: ${me.fullName}${me.studentCode != null ? ' (${me.studentCode})' : ''}',
      Roles.lecturer => 'Giảng viên: ${me.fullName}${me.lecturerCode != null ? ' (${me.lecturerCode})' : ''}',
      _ => '${Roles.label(me.role)}${me.unitName != null ? ' — ${me.unitName}' : ''}: ${me.fullName}',
    };
    try {
      final fonts = await PdfFonts.load();
      await Printing.layoutPdf(
        name: 'lich-tuan-${isoDate(_monday)}.pdf',
        onLayout: (format) async => Uint8List.fromList(
          await buildWeekSchedulePdf(slots: slots, monday: _monday, owner: owner, fonts: fonts, format: format),
        ),
      );
    } catch (e) {
      if (mounted) showSnack(context, 'Không in được lịch: $e', error: true);
    }
  }

  Widget _toolbar(List<WeekSlot> slots, List<DateTime> days) {
    final blue = FilledButton.styleFrom(
      backgroundColor: AppColors.accent,
      foregroundColor: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    );
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Text(
            '${fmtDate(days.first)} – ${fmtDate(days.last)}',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        Tooltip(
          message: 'Chọn ngày',
          child: OutlinedButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.calendar_month_outlined, size: 18),
            label: Text(fmtDate(_picked)),
          ),
        ),
        FilledButton.icon(
          style: blue,
          onPressed: () => _goTo(DateTime.now()),
          icon: const Icon(Icons.today, size: 18),
          label: const Text('Hiện tại'),
        ),
        FilledButton.icon(
          style: blue,
          onPressed: slots.isEmpty ? null : () => _print(slots),
          icon: const Icon(Icons.print_outlined, size: 18),
          label: const Text('In lịch'),
        ),
        Tooltip(
          message: 'Tuần trước',
          child: FilledButton.icon(
            style: blue,
            onPressed: () => _goTo(_picked.subtract(const Duration(days: 7))),
            icon: const Icon(Icons.chevron_left, size: 20),
            label: const Text('Trở về'),
          ),
        ),
        Tooltip(
          message: 'Tuần sau',
          child: FilledButton(
            style: blue,
            onPressed: () => _goTo(_picked.add(const Duration(days: 7))),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [Text('Tiếp'), SizedBox(width: 4), Icon(Icons.chevron_right, size: 20)],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final role = context.watch<AuthController>().role;
    final today = dateOnly(DateTime.now());
    return AsyncLoader<List<WeekSlot>>(
      loadKey: _monday,
      load: _load,
      builder: (context, slots, reload) {
        final days = List.generate(7, (i) => _monday.add(Duration(days: i)));
        final emptyMessage = role == Roles.student
            ? 'Bạn chưa có lịch học trong tuần này.'
            : role == Roles.lecturer
                ? 'Bạn chưa có lịch dạy trong tuần này.'
                : 'Chưa có lịch học trong phạm vi của bạn.';
        return PageBody(
          onRefresh: reload,
          children: [
            _toolbar(slots, days),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth >= WeekSchedulePage.gridBreakpoint) {
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _WeekGrid(
                            days: days,
                            slots: slots,
                            role: role,
                            today: today,
                            openingScheduleId: _opening,
                            onOpenSession: _openSession,
                          ),
                          if (slots.isEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Text(emptyMessage, style: const TextStyle(color: AppColors.muted)),
                            ),
                          const SizedBox(height: 14),
                          _Legend(role: role),
                        ],
                      ),
                    ),
                  );
                }
                if (slots.isEmpty) return EmptyView(icon: Icons.calendar_today_outlined, message: emptyMessage);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final day in days)
                      if (slots.any((s) => dateOnly(s.date) == day)) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
                          child: Text(
                            '${weekdayLabel(day.weekday - 1)}, ${fmtDate(day)}${day == today ? ' · Hôm nay' : ''}',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: day == today ? Theme.of(context).colorScheme.primary : null,
                            ),
                          ),
                        ),
                        Card(
                          child: Column(
                            children: [
                              for (final slot in slots.where((s) => dateOnly(s.date) == day))
                                _SlotTile(
                                  slot: slot,
                                  role: role,
                                  isToday: day == today,
                                  opening: _opening == slot.scheduleId,
                                  onOpenSession: () => _openSession(slot),
                                ),
                            ],
                          ),
                        ),
                      ],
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

/// Tieu de man tu diem danh: lop, phong va khu vuc GPS phai dung trong.
String selfCheckinTitle(WeekSlot slot) {
  final area = slot.locationName == null
      ? ''
      : '\nĐiểm danh trong phạm vi ${distanceLabel(slot.locationRadiusM)} quanh ${slot.locationName}';
  return '${slot.classCode} — ${slot.subjectName} · ${roomLabel(slot.room)}$area';
}

/// Nut hanh dong cua mot buoi: SV tu diem danh; GV mo phien, vao phien; phong ban xem ket qua.
/// compact: ban nho dat trong the cua bang tuan.
Widget? slotAction(
  BuildContext context, {
  required WeekSlot slot,
  required String role,
  required bool isToday,
  required bool opening,
  required VoidCallback onOpenSession,
  bool compact = false,
}) {
  final small = compact
      ? const ButtonStyle(
          visualDensity: VisualDensity.compact,
          padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10, vertical: 6)),
          minimumSize: WidgetStatePropertyAll(Size(0, 32)),
        )
      : null;

  if (role == Roles.student) {
    if (slot.myStatus != null) {
      return compact
          ? Text(attendanceStatusLabel(slot.myStatus), style: const TextStyle(fontWeight: FontWeight.w800))
          : StatusChip.attendance(slot.myStatus);
    }
    if (isToday && slot.sessionStatus == 'open') {
      return FilledButton.icon(
        style: small,
        onPressed: () => context.push('/self-checkin/${slot.sessionId}', extra: selfCheckinTitle(slot)),
        icon: const Icon(Icons.camera_alt_outlined, size: 18),
        label: const Text('Tự điểm danh'),
      );
    }
    return null;
  }

  if (slot.sessionStatus == 'open') {
    final canScan = Perms(role).operateAttendance;
    return FilledButton.tonalIcon(
      style: small,
      onPressed: () => context.push(canScan ? '/sessions/${slot.sessionId}/scan' : '/sessions/${slot.sessionId}'),
      icon: const Icon(Icons.fiber_manual_record, size: 12),
      label: const Text('Đang điểm danh'),
    );
  }
  if (slot.sessionStatus == 'closed') {
    return OutlinedButton(
      style: compact
          ? small!.copyWith(backgroundColor: const WidgetStatePropertyAll(Colors.white))
          : null,
      onPressed: () => context.push('/sessions/${slot.sessionId}'),
      child: Text('${slot.presentCount ?? 0}/${slot.totalCount ?? 0} có mặt'),
    );
  }
  if (role == Roles.lecturer && isToday && slot.openFrom != null) {
    if (nowWithin(slot.openFrom!, slot.endTime)) {
      return FilledButton(
        style: small,
        onPressed: opening ? null : onOpenSession,
        child: Text(opening ? 'Đang mở…' : 'Mở phiên'),
      );
    }
    if (nowBefore(slot.openFrom!)) return Text('Mở từ ${hhmm(slot.openFrom)}');
  }
  return null;
}

/// Bang tuan: cot dau la ca hoc, 7 cot ngay; moi buoi hoc la mot the mau trong o (ngay, ca).
class _WeekGrid extends StatelessWidget {
  const _WeekGrid({
    required this.days,
    required this.slots,
    required this.role,
    required this.today,
    required this.openingScheduleId,
    required this.onOpenSession,
  });

  final List<DateTime> days;
  final List<WeekSlot> slots;
  final String role;
  final DateTime today;
  final int? openingScheduleId;
  final void Function(WeekSlot slot) onOpenSession;

  static const _line = Color(0xFFDDE3EA);
  static const _shiftBackground = Color(0xFFFFFBD6);
  static const _todayBackground = Color(0xFFF2F8FF);
  static const _headerColor = Color(0xFF1E73D2);

  Widget _header(String title, String? subtitle, {bool highlight = false}) {
    return Container(
      color: highlight ? const Color(0xFFE3F0FF) : const Color(0xFFF7F9FB),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: const TextStyle(color: _headerColor, fontWeight: FontWeight.w800, fontSize: 15)),
          if (subtitle != null)
            Text(subtitle, style: const TextStyle(color: _headerColor, fontWeight: FontWeight.w800, fontSize: 14.5)),
          if (highlight)
            const Text('Hôm nay', style: TextStyle(color: AppColors.muted, fontSize: 11.5, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Table(
      border: TableBorder.all(color: _line),
      columnWidths: const {0: FixedColumnWidth(78)},
      defaultColumnWidth: const FlexColumnWidth(),
      defaultVerticalAlignment: TableCellVerticalAlignment.top,
      children: [
        TableRow(
          children: [
            TableCell(
              verticalAlignment: TableCellVerticalAlignment.fill,
              child: _header('Ca học', null),
            ),
            for (final day in days)
              TableCell(
                verticalAlignment: TableCellVerticalAlignment.intrinsicHeight,
                child: _header(weekdayLabel(day.weekday - 1), fmtDate(day), highlight: day == today),
              ),
          ],
        ),
        for (final shift in StudyShift.values)
          TableRow(
            children: [
              TableCell(
                verticalAlignment: TableCellVerticalAlignment.fill,
                child: Container(
                  color: _shiftBackground,
                  alignment: Alignment.center,
                  child: Text(shift.label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                ),
              ),
              // intrinsicHeight: moi o cao bang o cao nhat trong hang (o fill khong gop vao
              // chieu cao hang, ca hang fill thi hang cao 0), nen nen cot hom nay phu kin hang.
              for (final day in days)
                TableCell(
                  verticalAlignment: TableCellVerticalAlignment.intrinsicHeight,
                  child: Container(
                    color: day == today ? _todayBackground : null,
                    constraints: const BoxConstraints(minHeight: 120),
                    padding: const EdgeInsets.all(6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final slot in slots.where((s) => dateOnly(s.date) == day && shiftOf(s.startTime) == shift))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: _SlotCard(
                              slot: slot,
                              role: role,
                              isToday: day == today,
                              opening: openingScheduleId == slot.scheduleId,
                              onOpenSession: () => onOpenSession(slot),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// The mot buoi hoc trong bang tuan, theo cach trinh bay cua cong thong tin cua truong.
class _SlotCard extends StatelessWidget {
  const _SlotCard({
    required this.slot,
    required this.role,
    required this.isToday,
    required this.opening,
    required this.onOpenSession,
  });

  final WeekSlot slot;
  final String role;
  final bool isToday;
  final bool opening;
  final VoidCallback onOpenSession;

  @override
  Widget build(BuildContext context) {
    final style = slotStyle(slot, role);
    final text = TextStyle(color: style.foreground, fontSize: 13, height: 1.35);
    final action = slotAction(
      context,
      slot: slot,
      role: role,
      isToday: isToday,
      opening: opening,
      onOpenSession: onOpenSession,
      compact: true,
    );
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.black.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(slot.subjectName, style: text.copyWith(fontWeight: FontWeight.w800, fontSize: 14)),
          Text(slot.classCode, style: text),
          Text('Giờ: ${hhmm(slot.startTime)} - ${hhmm(slot.endTime)}', style: text),
          Text(roomLabel(slot.room), style: text),
          if (slot.lecturerName != null) Text('GV: ${slot.lecturerName}', style: text),
          if (action != null) ...[
            const SizedBox(height: 6),
            DefaultTextStyle.merge(
              style: TextStyle(color: style.foreground),
              child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: action),
            ),
          ],
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.role});

  final String role;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 20,
      runSpacing: 8,
      children: [
        for (final s in SlotStyle.legendFor(role))
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 18,
                decoration: BoxDecoration(
                  color: s.background,
                  borderRadius: BorderRadius.circular(2),
                  border: Border.all(color: Colors.black.withValues(alpha: 0.12)),
                ),
              ),
              const SizedBox(width: 8),
              Text(s.label, style: const TextStyle(color: AppColors.muted)),
            ],
          ),
      ],
    );
  }
}

class _SlotTile extends StatelessWidget {
  const _SlotTile({
    required this.slot,
    required this.role,
    required this.isToday,
    required this.opening,
    required this.onOpenSession,
  });

  final WeekSlot slot;
  final String role;
  final bool isToday;
  final bool opening;
  final VoidCallback onOpenSession;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: SizedBox(
        width: 54,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(hhmm(slot.startTime), maxLines: 1, style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(hhmm(slot.endTime), maxLines: 1, style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
      title: Text('${slot.classCode} — ${slot.subjectName}'),
      subtitle: Text([
        roomLabel(slot.room),
        ?slot.locationName,
        if (slot.lecturerName != null) 'GV: ${slot.lecturerName}',
      ].join(' · ')),
      trailing: slotAction(
        context,
        slot: slot,
        role: role,
        isToday: isToday,
        opening: opening,
        onOpenSession: onOpenSession,
      ),
    );
  }
}
