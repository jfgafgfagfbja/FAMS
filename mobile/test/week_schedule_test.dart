import 'package:fams_app/core/formatters.dart';
import 'package:fams_app/core/roles.dart';
import 'package:fams_app/features/schedule/week_schedule_page.dart';
import 'package:fams_app/models/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'support/fake_portal.dart';

const _desktop = Size(1440, 1000);
const _phone = Size(390, 844);

/// API gia co lich tuan rieng: buoi sang hom nay dang mo diem danh, buoi chieu da co mat,
/// buoi toi bi vang (SV) hoac da dong phien (GV).
class _WeekApi extends FakeApi {
  _WeekApi(super.role);

  final weekStarts = <String?>[];

  static Json _slot(DateTime day, int id, String code, String subject, String start, String end,
          {String? session, String? mine, int? present}) =>
      {
        'date': isoDate(day),
        'weekday': day.weekday - 1,
        'schedule_id': id,
        'class_id': id,
        'class_code': code,
        'subject_name': subject,
        'room': '402',
        'start_time': start,
        'end_time': end,
        'session_id': session == null ? null : 50 + id,
        'session_status': session,
        'my_status': mine,
        'present_count': present,
        'total_count': present == null ? null : 25,
        'lecturer_name': 'Trần Mạnh Huy',
      };

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    if (path != '/schedules/week') return super.get(path, query: query);
    weekStarts.add(query?['start'] as String?);
    final today = dateOnly(DateTime.now());
    final monday = mondayOf(today);
    final other = today == monday ? monday.add(const Duration(days: 1)) : monday;
    final student = role == Roles.student;
    return [
      _slot(today, 1, 'INT3306.1', 'Phát triển ứng dụng web', '07:00:00', '09:30:00', session: 'open'),
      _slot(other, 2, 'NEP30101', 'Lập trình mạng', '13:00:00', '16:00:00',
          session: 'closed', mine: student ? 'present' : null, present: student ? null : 20),
      _slot(other, 3, 'ABC30103', 'Blockchain nâng cao', '18:30:00', '21:00:00',
          session: 'closed', mine: student ? 'absent' : null, present: student ? null : 18),
    ];
  }
}

Future<_WeekApi> _openSchedule(WidgetTester tester, String role, Size size) async {
  final api = _WeekApi(role);
  await openApp(tester, role, size, api: api);
  GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/schedule');
  await tester.pumpAndSettle();
  return api;
}

void main() {
  test('ca hoc theo gio bat dau: truoc 12h sang, 12h-18h chieu, tu 18h toi', () {
    expect(shiftOf('07:00:00'), StudyShift.morning);
    expect(shiftOf('11:59:00'), StudyShift.morning);
    expect(shiftOf('12:00:00'), StudyShift.afternoon);
    expect(shiftOf('17:10:00'), StudyShift.afternoon);
    expect(shiftOf('18:00:00'), StudyShift.evening);
  });

  testWidgets('may tinh: bang tuan theo ca, the co giang vien, mau theo trang thai, co chu thich', (tester) async {
    await _openSchedule(tester, Roles.student, _desktop);

    expect(find.byType(Table), findsOneWidget);
    for (final label in ['Ca học', 'Sáng', 'Chiều', 'Tối', 'Thứ 2', 'Chủ nhật']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('GV: Trần Mạnh Huy'), findsNWidgets(3));
    expect(find.text('Giờ: 07:00 - 09:30'), findsOneWidget);
    expect(find.text('Tự điểm danh'), findsOneWidget);

    // The nam dung hang ca: sang tren chieu, chieu tren toi.
    final morning = tester.getTopLeft(find.text('Phát triển ứng dụng web')).dy;
    final afternoon = tester.getTopLeft(find.text('Lập trình mạng')).dy;
    final evening = tester.getTopLeft(find.text('Blockchain nâng cao')).dy;
    expect(morning, lessThan(afternoon));
    expect(afternoon, lessThan(evening));
    expect(tester.getTopLeft(find.text('Chiều')).dy, lessThan(evening));

    // Chu thich mau cua sinh vien.
    for (final label in ['Chưa điểm danh', 'Đang mở điểm danh', 'Có phép']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('Có mặt'), findsNWidgets(2)); // chu thich + the buoi chieu
    expect(find.text('Vắng'), findsNWidgets(2)); // chu thich + the buoi toi
  });

  testWidgets('nut Tiep va Hien tai doi tuan dang xem', (tester) async {
    final api = await _openSchedule(tester, Roles.student, _desktop);
    final monday = mondayOf(DateTime.now());

    await tester.tap(find.byTooltip('Tuần sau'));
    await tester.pumpAndSettle();
    expect(api.weekStarts.last, isoDate(monday.add(const Duration(days: 7))));
    expect(find.text('Tự điểm danh'), findsNothing);

    await tester.tap(find.text('Hiện tại'));
    await tester.pumpAndSettle();
    expect(api.weekStarts.last, isoDate(monday));
    expect(find.text('Tự điểm danh'), findsOneWidget);
  });

  testWidgets('giang vien: buoi da dong hien so co mat, chu thich theo phien', (tester) async {
    await _openSchedule(tester, Roles.lecturer, _desktop);
    expect(find.text('20/25 có mặt'), findsOneWidget);
    expect(find.text('Đã điểm danh xong'), findsOneWidget);
    expect(find.text('Chưa mở phiên'), findsOneWidget);
  });

  testWidgets('dien thoai: cung bang tuan nhu may tinh, cuon ngang, mo len thay ngay cot hom nay', (tester) async {
    await _openSchedule(tester, Roles.student, _phone);

    expect(find.byType(Table), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is SingleChildScrollView && w.scrollDirection == Axis.horizontal),
        findsOneWidget);
    expect(find.text('GV: Trần Mạnh Huy'), findsNWidgets(3));
    expect(find.text('Đang mở điểm danh'), findsOneWidget); // chu thich mau

    // Buoi hom nay nam trong man hinh va bam duoc ngay, du hom nay la thu may trong tuan.
    final todayCard = tester.getRect(find.text('Phát triển ứng dụng web'));
    expect(todayCard.left, greaterThanOrEqualTo(0));
    expect(todayCard.right, lessThanOrEqualTo(_phone.width));
    expect(find.text('Tự điểm danh').hitTestable(), findsOneWidget);
  });
}
