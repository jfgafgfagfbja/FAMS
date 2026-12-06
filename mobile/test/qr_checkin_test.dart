import 'package:fams_app/core/roles.dart';
import 'package:fams_app/features/student/qr_checkin.dart';
import 'package:fams_app/features/student/self_checkin_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_portal.dart';

const _desktop = Size(1440, 900);
const _phone = Size(390, 844);
const _code = 'FAMS:12:58800123:a1b2c3d4e5f6';

/// Trang tu diem danh dang mo (null neu chua mo). Kiem tra thang du lieu trang nhan duoc:
/// doc vi tri router sau push trong bo dung test khong tin duoc (van bao "/").
SelfCheckinPage? _checkinPage(WidgetTester tester) {
  final pages = tester.widgetList<SelfCheckinPage>(find.byType(SelfCheckinPage, skipOffstage: false));
  return pages.isEmpty ? null : pages.single;
}

void main() {
  group('doc anh QR diem danh', () {
    test('duong link trong anh QR: lay so buoi va ma, ke ca ma da ma hoa', () {
      final plain = parseCheckinQr('https://fams.tail313000.ts.net/#/self-checkin/12?code=$_code')!;
      expect(plain.sessionId, 12);
      expect(plain.code, _code);

      final encoded = parseCheckinQr(
          'https://fams.tail313000.ts.net/#/self-checkin/12?code=${Uri.encodeQueryComponent(_code)}')!;
      expect(encoded.code, _code);
    });

    test('chuoi ma tran FAMS:<buoi>:<khung>:<chu ky>', () {
      final target = parseCheckinQr(' $_code ')!;
      expect(target.sessionId, 12);
      expect(target.code, _code);
    });

    test('khong phai ma diem danh thi tra null', () {
      for (final raw in [
        'https://example.com/',
        'https://fams.tail313000.ts.net/#/login',
        'https://fams.tail313000.ts.net/#/self-checkin/12',
        'https://fams.tail313000.ts.net/#/self-checkin/abc?code=x',
        'FAMS:abc:1:2',
        'xin chào',
        '123456',
      ]) {
        expect(parseCheckinQr(raw), isNull, reason: raw);
      }
    });
  });

  testWidgets('sinh vien may tinh: thanh tren co nut Quet ma QR; giang vien thi khong', (tester) async {
    await openApp(tester, Roles.student, _desktop);
    expect(find.widgetWithText(FilledButton, 'Quét mã QR'), findsOneWidget);

    await openApp(tester, Roles.lecturer, _desktop);
    expect(find.text('Quét mã QR'), findsNothing);
    expect(find.byIcon(Icons.qr_code_scanner), findsNothing);
  });

  testWidgets('sinh vien dien thoai: bieu tuong quet ma tren thanh tren', (tester) async {
    await openApp(tester, Roles.student, _phone);
    expect(find.byTooltip('Quét mã QR'), findsOneWidget);
  });

  testWidgets('quet duoc link trong anh QR: mo trang tu diem danh dung buoi, kem ma', (tester) async {
    await openApp(tester, Roles.student, _desktop);
    final context = tester.element(find.byType(Scaffold).first);
    await startQrCheckin(context, scan: (_) async => 'https://fams.tail313000.ts.net/#/self-checkin/12?code=$_code');
    // Trang tu diem danh co vong xoay cho camera chay mai: khong doi dung yen duoc.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final page = _checkinPage(tester)!;
    expect(page.sessionId, 12);
    expect(page.initialCode, _code);
  });

  testWidgets('go tay 6 chu so: tu tim buoi dang mo diem danh hom nay cua sinh vien', (tester) async {
    // FakeApi co mot buoi hom nay (phien 5) dang mo, SV chua diem danh.
    await openApp(tester, Roles.student, _desktop);
    final context = tester.element(find.byType(Scaffold).first);
    await startQrCheckin(context, scan: (_) async => '123456');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final page = _checkinPage(tester)!;
    expect(page.sessionId, 5);
    expect(page.initialCode, '123456');
  });

  testWidgets('quet nham ma khac: bao loi, khong chuyen trang', (tester) async {
    await openApp(tester, Roles.student, _desktop);
    final context = tester.element(find.byType(Scaffold).first);
    await startQrCheckin(context, scan: (_) async => 'https://example.com/khuyen-mai');
    await tester.pump();

    expect(find.text('Đây không phải mã điểm danh của FAMS.'), findsOneWidget);
    expect(_checkinPage(tester), isNull);
  });
}
