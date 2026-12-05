import 'package:fams_app/core/api_client.dart';
import 'package:fams_app/core/auth_controller.dart';
import 'package:fams_app/core/token_storage.dart';
import 'package:fams_app/features/auth/login_page.dart';
import 'package:fams_app/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  Widget wrap(Widget child) {
    final api = ApiClient(storage: TokenStorage());
    return MultiProvider(
      providers: [
        Provider<ApiClient>.value(value: api),
        ChangeNotifierProvider(create: (_) => AuthController(api)),
      ],
      child: MaterialApp(home: child),
    );
  }

  Future<void> setSize(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('login form validates email and password before calling API', (tester) async {
    await tester.pumpWidget(wrap(const LoginPage()));

    expect(find.text('FAMS'), findsOneWidget);
    // Man hinh hep: anh truong o tren nen nut dang nhap nam duoi, phai cuon toi.
    final button = find.widgetWithText(FilledButton, 'ĐĂNG NHẬP');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();

    expect(find.text('Nhập email hợp lệ'), findsOneWidget);
    expect(find.text('Vui lòng nhập mật khẩu'), findsOneWidget);
  });

  for (final (name, size, wide) in [
    ('máy tính', const Size(1366, 768), true),
    ('điện thoại', const Size(390, 844), false),
  ]) {
    testWidgets('login page lays out school header, campus slides and form on $name', (tester) async {
      await setSize(tester, size);
      await tester.pumpWidget(wrap(const LoginPage()));
      await tester.pump();

      expect(find.text('TRƯỜNG ĐẠI HỌC KIẾN TRÚC ĐÀ NẴNG'), findsOneWidget);
      expect(find.text('ĐĂNG NHẬP HỆ THỐNG'), findsOneWidget);
      expect(find.byType(PageView), findsOneWidget);
      expect(find.byTooltip('Ảnh tiếp theo'), findsOneWidget);

      // May tinh: anh ben trai, khung dang nhap ben phai. Dien thoai: anh o tren.
      final slides = tester.getRect(find.byType(PageView));
      final button = tester.getRect(find.widgetWithText(FilledButton, 'ĐĂNG NHẬP'));
      if (wide) {
        expect(button.left, greaterThan(slides.right));
      } else {
        expect(button.top, greaterThan(slides.bottom));
      }

      // Bam mui ten thi sang anh tiep theo.
      await tester.tap(find.byTooltip('Ảnh tiếp theo'));
      await tester.pumpAndSettle();
      expect(tester.widget<PageView>(find.byType(PageView)).controller!.page, 1);
    });
  }

  testWidgets('campus slides advance on their own every few seconds', (tester) async {
    await tester.pumpWidget(wrap(const LoginPage()));
    final controller = tester.widget<PageView>(find.byType(PageView)).controller!;
    expect(controller.page, 0);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(controller.page, 1);
  });

  testWidgets('StatusChip shows Vietnamese attendance labels', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Column(children: [StatusChip.attendance('late'), StatusChip.attendance(null)])),
    ));
    expect(find.text('Muộn'), findsOneWidget);
    expect(find.text('Chưa điểm danh'), findsOneWidget);
  });
}
