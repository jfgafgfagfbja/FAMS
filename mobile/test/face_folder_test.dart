import 'dart:convert';
import 'dart:typed_data';

import 'package:fams_app/core/api_client.dart';
import 'package:fams_app/core/roles.dart';
import 'package:fams_app/models/models.dart';
import 'package:fams_app/widgets/app_shell.dart';
import 'package:fams_app/widgets/camera_capture.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'support/fake_portal.dart';

const _desktop = Size(1440, 1000);

/// Anh PNG 1x1 hop le cho Image.memory.
final _png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

/// Camera gia luon san sang, dem so lan chup.
class _FakeCamera extends CameraHandle {
  int shots = 0;

  @override
  bool get isReady => true;

  @override
  bool get isFront => true;

  @override
  Future<void> start({bool preferFront = true, dynamic preset}) async {}

  @override
  Future<Uint8List> capture() async {
    shots++;
    return _png;
  }

  @override
  Future<void> dispose() async {}
}

class _FaceApi extends FakeApi {
  _FaceApi(super.role, {this.mine = const [], this.pending = const []});

  final List<Json> mine;
  final List<Json> pending;

  /// Ket qua lan luot cua cac lan gui anh: null = dat, chuoi = ly do khong dat.
  final results = <String?>[];
  final uploads = <(Map<String, Object?>, String)>[];

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async => switch (path) {
        '/faces/mine' => mine,
        '/faces/pending' => pending,
        _ => super.get(path, query: query),
      };

  @override
  Future<dynamic> postMultipart(String path, {Map<String, Object?> fields = const {}, required List<UploadFile> files}) async {
    uploads.add((fields, files.single.filename));
    final error = results.isEmpty ? null : results.removeAt(0);
    return {'ok': error == null, 'message': '${files.single.filename}: ${error ?? 'Da luu anh'}'};
  }
}

Json _photo(int id, String pose, {String status = 'pending', String key = '7-a', String? image = '/evidence/x.jpg?exp=1&sig=a'}) => {
      'id': id,
      'student_id': 7,
      'student_code': 'SV0001',
      'full_name': 'Lê Thị Học',
      'status': status,
      'created_at': '2026-12-06T08:00:00',
      'pose': pose,
      'group_key': key,
      'source_image': image,
    };

Future<void> _open(WidgetTester tester, String role, _FaceApi api, String path) async {
  await openApp(tester, role, _desktop, api: api);
  GoRouter.of(tester.element(find.byType(AppShell))).go(path);
  await tester.pumpAndSettle();
}

/// Khung camera cao: cuon toi nut roi moi bam. Khong pumpAndSettle vi khung "Dang mo camera"
/// co vong xoay chay mai.
Future<void> _tapVisible(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.text(label));
  await tester.pump();
  await tester.tap(find.text(label));
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('anh bi mo: bao ly do va chup lai duoc ngay, khong phai thoat ra vao lai', (tester) async {
    final camera = _FakeCamera();
    createCameraHandle = () => camera;
    addTearDown(() => createCameraHandle = CameraHandle.new);
    final api = _FaceApi(Roles.student)..results.addAll(['Anh bi mo, hay chup lai', null, null]);
    await _open(tester, Roles.student, api, '/face');
    await tester.tap(find.text('Đăng ký khuôn mặt'));
    await tester.pump(const Duration(milliseconds: 300)); // khung "Dang mo camera" xoay mai, khong settle

    await _tapVisible(tester, 'Chụp');
    expect(find.text('Ảnh chưa đạt: Anh bi mo, hay chup lai'), findsOneWidget);
    expect(find.text('Tiếp theo'), findsNothing);
    expect(find.byWidgetPredicate((w) => w is Image && w.image is MemoryImage), findsNothing); // da hien lai camera

    // Bam thang "Chụp lại": chup ngay lan nua.
    await _tapVisible(tester, 'Chụp lại');
    expect(camera.shots, 2);
    expect(find.textContaining('Ảnh chưa đạt'), findsNothing);
    await _tapVisible(tester, 'Tiếp theo');
    expect(find.text('Nghiêng trái'), findsOneWidget);
    await _tapVisible(tester, 'Chụp');

    // Ca lan dang ky dung chung mot ma de can bo thay thanh mot ho so.
    final batches = {for (final (fields, _) in api.uploads) fields['batch']};
    expect(batches, hasLength(1));
    expect(batches.single, matches(RegExp(r'^[0-9a-f]{32}$')));
    expect([for (final (_, name) in api.uploads) name], ['front.jpg', 'front.jpg', 'left.jpg']);
  });

  testWidgets('duyet khuon mat: 3 anh mot lan dang ky la mot dong, bam vao moi hien anh', (tester) async {
    final api = _FaceApi(Roles.admin, pending: [
      _photo(1, 'front'),
      _photo(2, 'left'),
      _photo(3, 'right'),
      {..._photo(4, 'front', key: '9-b'), 'student_id': 9, 'student_code': 'SV0009', 'full_name': 'Trần Thị Khác'},
    ]);
    await _open(tester, Roles.admin, api, '/face-review');

    expect(find.text('Lê Thị Học'), findsOneWidget); // khong con 3 the rieng
    expect(find.text('3 ảnh'), findsOneWidget);
    expect(find.text('1 ảnh'), findsOneWidget);
    expect(find.text('Chụp thẳng'), findsNothing); // chua mo ho so thi khong hien anh

    await tester.tap(find.text('Lê Thị Học'));
    await tester.pumpAndSettle();
    for (final label in ['Chụp thẳng', 'Nghiêng trái', 'Nghiêng phải']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    await tester.tap(find.text('Duyệt 3 ảnh'));
    await tester.pumpAndSettle();
    expect(api.patches.single.$1, '/faces/decide');
    expect(api.patches.single.$2, {'ids': [1, 2, 3], 'approve': true, 'reason': ''});
  });

  testWidgets('tu choi ho so thi phai nhap ly do, ap cho ca ho so', (tester) async {
    final api = _FaceApi(Roles.affairs, pending: [_photo(1, 'front'), _photo(2, 'left')]);
    await _open(tester, Roles.affairs, api, '/face-review');
    await tester.tap(find.byTooltip('Mở hồ sơ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Từ chối hồ sơ'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Đeo khẩu trang');
    await tester.pump();
    await tester.tap(find.text('Xác nhận'));
    await tester.pumpAndSettle();
    expect(api.patches.single.$2, {'ids': [1, 2], 'approve': false, 'reason': 'Đeo khẩu trang'});
  });

  testWidgets('SV: moi lan dang ky mot ho so, mo ra xem 3 anh khi con cho duyet', (tester) async {
    final api = _FaceApi(Roles.student, mine: [
      _photo(3, 'right'),
      _photo(2, 'left'),
      _photo(1, 'front'),
      for (var i = 10; i < 13; i++) _photo(i, '', status: 'approved', key: '7-cu-10', image: null),
    ]);
    await _open(tester, Roles.student, api, '/face');
    expect(find.text('3 ảnh'), findsNWidgets(2));
    expect(find.text('Chờ duyệt'), findsOneWidget);
    expect(find.text('Đã duyệt'), findsOneWidget);

    await tester.tap(find.textContaining('Đăng ký lúc').first);
    await tester.pumpAndSettle();
    expect(find.text('Chụp thẳng'), findsOneWidget);
    expect(find.text('Nghiêng phải'), findsOneWidget);
    await tester.tap(find.textContaining('Đăng ký lúc').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Ảnh đã được xóa sau khi cán bộ xử lý'), findsOneWidget);
  });
}
