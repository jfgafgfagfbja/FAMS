import 'package:fams_app/widgets/update_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// May chu gia: [tag] la ETag cua main.dart.js hien tai; [fail] gia lap mat mang.
class _Server {
  String tag = 'ban-1';
  bool fail = false;
  int calls = 0;

  Future<String?> fetch() async {
    calls++;
    if (fail) throw Exception('mat mang');
    return tag;
  }
}

const _interval = Duration(minutes: 5);
final _notice = find.textContaining('Đã có bản mới');

Future<int Function()> _open(WidgetTester tester, _Server server, {bool enabled = true}) async {
  var reloads = 0;
  await tester.pumpWidget(MaterialApp(
    builder: (context, child) => UpdateNotice(
      enabled: enabled,
      fetchTag: server.fetch,
      reload: () => reloads++,
      interval: _interval,
      child: child!,
    ),
    home: const Scaffold(body: Text('Lịch học')),
  ));
  await tester.pump();
  return () => reloads;
}

Future<void> _backToTab(WidgetTester tester) async {
  // Chuyen trang thai lan luot nhu trinh duyet: an tab roi hien lai.
  for (final state in const [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  await tester.pump();
}

void main() {
  testWidgets('cung ban thi khong bao; may chu co ban moi thi bao, bam Tai lai thi tai lai trang', (tester) async {
    final server = _Server();
    final reloads = await _open(tester, server);

    await tester.pump(_interval);
    expect(server.calls, 2);
    expect(_notice, findsNothing);

    server.tag = 'ban-2';
    await tester.pump(_interval);
    expect(_notice, findsOneWidget);
    expect(find.text('Lịch học'), findsOneWidget); // trang van dung duoc, thong bao nam tren

    await tester.tap(find.text('Tải lại'));
    expect(reloads(), 1);

    // Da biet co ban moi thi thoi hoi may chu.
    await tester.pump(_interval * 3);
    expect(server.calls, 3);
  });

  testWidgets('quay lai tab thi kiem tra ngay, khong doi het chu ky', (tester) async {
    final server = _Server();
    await _open(tester, server);
    server.tag = 'ban-2';
    await _backToTab(tester);
    expect(_notice, findsOneWidget);
  });

  testWidgets('De sau thi an thong bao, quay lai tab thi nhac lai', (tester) async {
    final server = _Server();
    await _open(tester, server);
    server.tag = 'ban-2';
    await tester.pump(_interval);

    await tester.tap(find.text('Để sau'));
    await tester.pump();
    expect(_notice, findsNothing);

    await _backToTab(tester);
    expect(_notice, findsOneWidget);
  });

  testWidgets('mat mang luc dau khong bao nham, co mang lai van so sanh dung', (tester) async {
    final server = _Server()..fail = true;
    await _open(tester, server);
    await tester.pump(_interval);
    expect(_notice, findsNothing);

    server.fail = false; // lan doc thanh cong dau tien la ban dang chay
    await tester.pump(_interval);
    expect(_notice, findsNothing);

    server.tag = 'ban-2';
    await tester.pump(_interval);
    expect(_notice, findsOneWidget);
  });

  testWidgets('ban Android/iOS (tat) thi khong hoi may chu', (tester) async {
    final server = _Server();
    await _open(tester, server, enabled: false);
    await tester.pump(_interval * 2);
    await _backToTab(tester);
    expect(server.calls, 0);
    expect(_notice, findsNothing);
  });
}
