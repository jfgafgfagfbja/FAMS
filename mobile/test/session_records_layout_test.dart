import 'package:fams_app/core/roles.dart';
import 'package:fams_app/models/models.dart';
import 'package:fams_app/widgets/app_shell.dart';
import 'package:fams_app/widgets/evidence_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'support/fake_portal.dart';

const _desktop = Size(1280, 720);
const _phone = Size(390, 844);

class _SessionApi extends FakeApi {
  _SessionApi(super.role);

  static Json _student(int id, String code, String name, Json extra) =>
      {'student_id': id, 'student_code': code, 'full_name': name, ...extra};

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    return switch (path) {
      '/sessions/26' => {
          'id': 26,
          'schedule_id': 1,
          'session_date': '2026-11-05',
          'status': 'open',
          'class_id': 1,
          'class_code': 'INT3306.1',
          'subject_name': 'Phát triển ứng dụng web',
          'room': 'E2-101',
          'start_time': '07:00:00',
          'end_time': '09:00:00',
          'lecturer_name': 'Nguyễn Văn Thử',
        },
      '/sessions/26/roster' => [
          _student(1, 'SV0001', 'Nguyễn Thị Minh Anh', {
            'status': 'present',
            'evidence_image': '/evidence/mat-file.jpg',
            'record_id': 11,
            'source': 'face',
            'checked_at': '2026-11-05T07:05:00',
            'confidence': 0.93,
            'latitude': 16.07,
            'longitude': 108.15,
            'distance_m': 12.0,
          }),
          _student(2, 'SV0002', 'Trần Văn Bình', {'status': 'absent', 'record_id': 12, 'evidence_image': '/evidence/mat-file-2.jpg'}),
          _student(3, 'SV0003', 'Lê Hoàng Phúc', {'status': 'excused', 'record_id': 13}),
          _student(4, 'SV0004', 'Phạm Thu Hà', {}),
        ],
      _ => super.get(path, query: query),
    };
  }
}

Future<void> _openRecords(WidgetTester tester, String role, Size size) async {
  await openApp(tester, role, size, api: _SessionApi(role));
  GoRouter.of(tester.element(find.byType(AppShell))).go('/sessions/26');
  await tester.pumpAndSettle();
}

const _name = 'Nguyễn Thị Minh Anh · SV0001';

void main() {
  // Vai tro co bo nut khac nhau; _SessionApi gom ca anh bang chung hong (file mat -> 404).
  for (final role in [Roles.lecturer, Roles.admin, Roles.affairs]) {
    for (final size in [_desktop, _phone]) {
      testWidgets('$role o ${size.width.toInt()}px: anh hong khong chiem cho cua ten sinh vien', (tester) async {
        await _openRecords(tester, role, size);

        expect(find.byIcon(Icons.broken_image_outlined), findsWidgets, reason: 'phai di qua nhanh anh loi');
        expect(tester.getSize(find.byType(EvidenceImage).first), const Size(46, 46));

        final title = tester.getSize(find.text(_name));
        expect(title.width, greaterThan(200), reason: 'ten bi ep con $title');
        expect(title.height, lessThanOrEqualTo(72), reason: 'ten bi xuong dong theo tung chu: $title');
      });
    }
  }

  testWidgets('man rong: nut nam cung hang voi ten, sat le phai', (tester) async {
    await _openRecords(tester, Roles.lecturer, _desktop);
    final edit = tester.getCenter(find.byTooltip('Sửa trạng thái').first);
    final name = tester.getRect(find.text(_name));
    expect(edit.dx, greaterThan(name.right));
    expect(find.ancestor(of: find.byTooltip('Sửa trạng thái').first, matching: find.byType(ListTile)), findsOneWidget);
  });

  testWidgets('man hep: nut xuong hang rieng duoi ten va van bam duoc', (tester) async {
    await _openRecords(tester, Roles.affairs, _phone);
    final approve = find.text('Duyệt có phép').first;
    expect(find.ancestor(of: approve, matching: find.byType(ListTile)), findsNothing);
    expect(tester.getTopLeft(approve).dy, greaterThan(tester.getBottomLeft(find.text('Trần Văn Bình · SV0002')).dy));
    await tester.ensureVisible(approve);
    await tester.pumpAndSettle();
    await tester.tap(approve);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
  });

  testWidgets('sinh vien chua diem danh, phien dang mo: nut xac nhan tay gui dung API', (tester) async {
    final api = _SessionApi(Roles.lecturer);
    await openApp(tester, Roles.lecturer, _phone, api: api);
    GoRouter.of(tester.element(find.byType(AppShell))).go('/sessions/26');
    await tester.pumpAndSettle();
    final manual = find.text('Xác nhận tay');
    await tester.ensureVisible(manual);
    await tester.pumpAndSettle();
    await tester.tap(manual);
    await tester.pumpAndSettle();
    expect(api.posts.single.$1, '/sessions/26/manual');
  });
}
