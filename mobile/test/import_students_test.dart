import 'dart:typed_data';

import 'package:fams_app/core/api_client.dart';
import 'package:fams_app/core/roles.dart';
import 'package:fams_app/features/admin/import_students_dialog.dart';
import 'package:fams_app/models/models.dart';
import 'package:fams_app/widgets/common.dart';
import 'package:fams_app/widgets/form_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'support/fake_portal.dart';

/// API gia cho phan nhap danh sach: tra ket qua kiem tra theo [errorRows] (so dong loi).
class _ImportApi extends FakeApi {
  _ImportApi({this.errorRows = 0}) : super(Roles.affairs);

  final int errorRows;
  final calls = <Map<String, Object?>>[];

  @override
  Future<dynamic> postMultipart(String path, {Map<String, Object?> fields = const {}, required List<UploadFile> files}) async {
    calls.add({...fields, 'path': path, 'file': files.single.filename, 'type': files.single.contentType});
    final dryRun = fields['dry_run'] == true;
    Json row(int n, {bool bad = false}) => {
          'row': n,
          'student_code': 'SV$n',
          'full_name': 'Sinh viên $n',
          'email': 'sv$n@example.com',
          'errors': bad ? ['MSSV đã có trong hệ thống'] : <String>[],
        };
    return {
      'total': 2,
      'valid': 2 - errorRows,
      'created': !dryRun && errorRows == 0 ? 2 : 0,
      'rows': [row(2, bad: errorRows > 0), row(3, bad: errorRows > 1)],
    };
  }
}

Future<int?> _openImport(WidgetTester tester, _ImportApi api) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  int? created;
  await tester.pumpWidget(Provider<ApiClient>.value(
    value: api,
    child: MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => created = await showDialog<int>(
              context: context,
              builder: (_) => ImportStudentsDialog(
                pickFile: () async => ('danh_sach.xlsx', Uint8List.fromList([1, 2, 3])),
              ),
            ),
            child: const Text('mo'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('mo'));
  await tester.pumpAndSettle();
  return created;
}

void main() {
  testWidgets('hop thoai them/sua theo khung trang: tieu de, nut dong, 2 cot, nut Luu', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Map<String, dynamic>? values;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => values = await showFormDialog(context, title: 'Thêm sinh viên', fields: const [
              FieldSpec('student_code', 'MSSV'),
              FieldSpec('email', 'Email', kind: FieldKind.email),
              FieldSpec('full_name', 'Họ tên'),
              FieldSpec('major', 'Ngành', required: false),
            ]),
            child: const Text('mo'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('mo'));
    await tester.pumpAndSettle();

    expect(find.byType(PortalDialog), findsOneWidget);
    expect(find.byTooltip('Đóng'), findsOneWidget);
    expect(find.text('Không bắt buộc'), findsOneWidget); // o Nganh
    // Hop thoai rong: MSSV va Email nam cung mot hang.
    final mssv = tester.getTopLeft(find.widgetWithText(TextFormField, 'MSSV'));
    final email = tester.getTopLeft(find.widgetWithText(TextFormField, 'Email'));
    expect(mssv.dy, email.dy);
    expect(email.dx, greaterThan(mssv.dx));

    await tester.enterText(find.widgetWithText(TextFormField, 'MSSV'), 'SV9');
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'sv9@example.com');
    await tester.enterText(find.widgetWithText(TextFormField, 'Họ tên'), 'Sinh Viên Chín');
    await tester.tap(find.widgetWithText(FilledButton, 'Lưu'));
    await tester.pumpAndSettle();
    expect(values, {'student_code': 'SV9', 'email': 'sv9@example.com', 'full_name': 'Sinh Viên Chín', 'major': ''});
  });

  testWidgets('nhap danh sach: chon tep thi tu kiem tra, co dong loi thi khong cho nhap', (tester) async {
    final api = _ImportApi(errorRows: 1);
    await _openImport(tester, api);
    await tester.enterText(find.widgetWithText(TextField, 'Mật khẩu ban đầu'), 'matkhau123');
    await tester.tap(find.text('Chọn tệp'));
    await tester.pumpAndSettle();

    expect(api.calls.single['dry_run'], true);
    expect(api.calls.single['default_password'], 'matkhau123');
    expect(api.calls.single['type'], 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
    expect(find.text('Lỗi: 1'), findsOneWidget);
    expect(find.textContaining('MSSV đã có trong hệ thống'), findsOneWidget);
    final importButton = tester.widget<FilledButton>(find.ancestor(of: find.text('Nhập danh sách'), matching: find.byWidgetPredicate((w) => w is FilledButton)));
    expect(importButton.onPressed, isNull);
  });

  testWidgets('nhap danh sach: tat ca hop le thi nhap that va tra ve so SV da tao', (tester) async {
    final api = _ImportApi();
    int? created;
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(Provider<ApiClient>.value(
      value: api,
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => created = await showDialog<int>(
                context: context,
                builder: (_) => ImportStudentsDialog(pickFile: () async => ('ds.csv', Uint8List.fromList([65]))),
              ),
              child: const Text('mo'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('mo'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Mật khẩu ban đầu'), 'matkhau123');
    await tester.tap(find.text('Chọn tệp'));
    await tester.pumpAndSettle();
    expect(api.calls.single['type'], 'text/csv');

    await tester.tap(find.text('Nhập 2 sinh viên'));
    await tester.pumpAndSettle();
    expect(api.calls.last['dry_run'], false);
    expect(created, 2);
    expect(find.byType(ImportStudentsDialog), findsNothing);
  });

  testWidgets('trang Sinh vien cua P.CTSV co nut Nhap danh sach', (tester) async {
    await openApp(tester, Roles.affairs, const Size(1440, 900));
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/students');
    await tester.pumpAndSettle();
    expect(find.text('Thêm sinh viên'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Nhập danh sách'), findsOneWidget);
  });
}
