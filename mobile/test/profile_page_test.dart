import 'package:fams_app/core/roles.dart';
import 'package:fams_app/widgets/app_shell.dart';
import 'package:fams_app/widgets/dashboard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'support/fake_portal.dart';

const _desktop = Size(1440, 900);
const _phone = Size(390, 844);

Future<FakeApi> _openProfile(WidgetTester tester, String role, {Size size = _desktop, FakeApi? api}) async {
  final fake = api ?? FakeApi(role);
  await openApp(tester, role, size, api: fake);
  GoRouter.of(tester.element(find.byType(AppShell))).go('/profile');
  await tester.pumpAndSettle();
  return fake;
}

/// "Nhan: gia tri" nam trong cung mot Text.rich.
Finder _field(String label, String value) => find.text('$label: $value', findRichText: true);

/// Can bo mo ho so SV 7 / GV 3 (cung du lieu gia voi trang tu xem).
class _StaffApi extends FakeApi {
  _StaffApi(super.role);

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async => switch (path) {
        '/students/7/profile' => studentProfile,
        '/lecturers/3' => lecturerProfile,
        _ => super.get(path, query: query),
      };
}

Future<FakeApi> _openStaffPage(WidgetTester tester, String role, String path) async {
  final api = _StaffApi(role);
  await openApp(tester, role, _desktop, api: api);
  GoRouter.of(tester.element(find.byType(AppShell))).go(path);
  await tester.pumpAndSettle();
  return api;
}

void main() {
  testWidgets('sinh vien: ho so theo muc hoc van, ca nhan, gia dinh nhu cong truong', (tester) async {
    await _openProfile(tester, Roles.student);

    for (final title in ['Thông tin học vấn', 'Thông tin cá nhân', 'Quan hệ gia đình']) {
      expect(find.text(title), findsOneWidget, reason: title);
    }
    expect(_field('MSSV', 'SV0001'), findsOneWidget);
    expect(_field('Giới tính', 'Nam'), findsOneWidget);
    expect(_field('Lớp học', '23CT1'), findsOneWidget);
    expect(_field('Trạng thái', 'Đang học'), findsOneWidget);
    expect(_field('Ngày sinh', '15/01/2005'), findsOneWidget);
    expect(_field('Địa chỉ liên hệ', '—'), findsOneWidget); // o trong
    expect(find.text('Nguyễn Văn Phụ'), findsOneWidget); // phu huynh da lien ket
  });

  testWidgets('sinh vien chi sua dien thoai va dia chi, gui dung endpoint', (tester) async {
    final api = await _openProfile(tester, Roles.student);
    await tester.tap(find.text('Sửa thông tin liên lạc'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextFormField, 'Lớp học'), findsNothing);
    await tester.enterText(find.widgetWithText(TextFormField, 'Địa chỉ liên hệ'), 'Ký túc xá trường');
    await tester.tap(find.widgetWithText(FilledButton, 'Lưu'));
    await tester.pumpAndSettle();

    expect(api.patches.single.$1, '/students/me/contact');
    expect(api.patches.single.$2, {'phone': '0900000001', 'contact_address': 'Ký túc xá trường'});
  });

  testWidgets('ho so chua nhap gi: hien gach ngang va ghi chu chua co phu huynh', (tester) async {
    final api = FakeApi(Roles.student)
      ..studentProfile = {'id': 7, 'student_code': 'SV0001', 'full_name': 'Nguyễn Văn Thử', 'study_status': 'studying', 'parents': []};
    await _openProfile(tester, Roles.student, api: api);
    expect(_field('Ngày sinh', '—'), findsOneWidget);
    expect(_field('Giới tính', '—'), findsOneWidget);
    expect(find.text('Chưa có tài khoản phụ huynh nào được liên kết.'), findsOneWidget);
  });

  testWidgets('giang vien: hoc ham hoc vi, sua lien lac gui dung endpoint', (tester) async {
    final api = await _openProfile(tester, Roles.lecturer);
    expect(find.text('Thông tin công tác'), findsOneWidget);
    expect(find.text('PGS.TS'), findsOneWidget);
    expect(_field('Học vị', 'Tiến sĩ (TS)'), findsOneWidget);
    expect(_field('Chức vụ', 'Trưởng bộ môn'), findsOneWidget);

    await tester.tap(find.text('Sửa thông tin liên lạc'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Phòng làm việc'), 'Phòng 304 nhà A');
    await tester.tap(find.widgetWithText(FilledButton, 'Lưu'));
    await tester.pumpAndSettle();
    expect(api.patches.single.$1, '/lecturers/me/contact');
    expect(api.patches.single.$2, {'phone': '0236000003', 'office': 'Phòng 304 nhà A'});
  });

  testWidgets('trang chu: Xem chi tiet o the thong tin mo trang Ho so', (tester) async {
    await openApp(tester, Roles.student, _desktop);
    await tester.tap(find.descendant(of: find.byType(ProfileCard), matching: find.text('Xem chi tiết')));
    await tester.pumpAndSettle();
    expect(find.text('Thông tin học vấn'), findsOneWidget);
  });

  testWidgets('P.CTSV: chi tiet SV co ho so, Sua ho so dien san ngay sinh va gui YYYY-MM-DD', (tester) async {
    final api = await _openStaffPage(tester, Roles.affairs, '/students/7');
    expect(find.text('Thông tin học vấn'), findsOneWidget);
    expect(find.text('Nguyễn Văn Phụ'), findsOneWidget);

    await tester.tap(find.text('Sửa hồ sơ'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextFormField, '15/01/2005'), findsOneWidget); // o ngay hien dd/MM/yyyy
    await tester.enterText(find.widgetWithText(TextFormField, 'Lớp học'), '23CT2');
    await tester.tap(find.widgetWithText(FilledButton, 'Lưu'));
    await tester.pumpAndSettle();

    final (path, data) = api.patches.single;
    expect(path, '/students/7');
    final body = data as Map<String, dynamic>;
    expect(body['class_name'], '23CT2');
    expect(body['date_of_birth'], '2005-01-15');
    expect(body['enrolled_on'], '2023-09-05');
    expect(body['gender'], 'male');
  });

  testWidgets('admin: bam dong giang vien mo ho so, co nut Sua ho so', (tester) async {
    await _openStaffPage(tester, Roles.admin, '/lecturers/3');
    expect(find.text('PGS.TS'), findsOneWidget);
    expect(find.text('Thông tin công tác'), findsOneWidget);
    expect(find.text('Sửa hồ sơ'), findsOneWidget);
  });

  testWidgets('anh dai dien: SV lay anh dang ky khuon mat con cho duyet, roi xoa anh', (tester) async {
    final api = FakeApi(Roles.student)
      ..studentProfile = {
        ...FakeApi(Roles.student).studentProfile,
        'avatar_url': '/evidence/avatars/1/anh.jpg?exp=1&sig=x',
        'face_photo_available': true,
      };
    await _openProfile(tester, Roles.student, api: api);

    await tester.tap(find.byTooltip('Đổi ảnh đại diện'));
    await tester.pumpAndSettle();
    expect(find.text('Tải ảnh lên'), findsOneWidget);
    await tester.tap(find.text('Dùng ảnh đăng ký khuôn mặt'));
    await tester.pumpAndSettle();
    expect(api.posts.last.$1, '/auth/me/avatar/from-face');

    await tester.tap(find.byTooltip('Đổi ảnh đại diện'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xóa ảnh đại diện'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Xóa'));
    await tester.pumpAndSettle();
    expect(api.deletes, ['/auth/me/avatar']);
  });

  testWidgets('anh dai dien: anh khuon mat da duyet (bi xoa) thi muc lay anh bi khoa', (tester) async {
    final api = await _openProfile(tester, Roles.student); // face_photo_available mac dinh false
    await tester.tap(find.byTooltip('Đổi ảnh đại diện'));
    await tester.pumpAndSettle();
    expect(find.text('Chỉ khi ảnh còn chờ duyệt — duyệt xong ảnh bị xóa'), findsOneWidget);
    expect(find.text('Xóa ảnh đại diện'), findsNothing); // chua co anh
    await tester.tap(find.text('Dùng ảnh đăng ký khuôn mặt'));
    await tester.pumpAndSettle();
    expect(api.posts, isEmpty);
  });

  testWidgets('anh dai dien: giang vien chi tai len, khong co muc anh khuon mat', (tester) async {
    await _openProfile(tester, Roles.lecturer);
    await tester.tap(find.byTooltip('Đổi ảnh đại diện'));
    await tester.pumpAndSettle();
    expect(find.text('Tải ảnh lên'), findsOneWidget);
    expect(find.text('Dùng ảnh đăng ký khuôn mặt'), findsNothing);
  });

  testWidgets('dien thoai: SV van co thanh duoi 5 muc, co muc Ho so, trang hien mot cot', (tester) async {
    await _openProfile(tester, Roles.student, size: _phone);
    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(bar.destinations.length, 5);
    expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('Hồ sơ')), findsOneWidget);
    expect(find.text('Thông tin học vấn'), findsOneWidget);
  });
}
