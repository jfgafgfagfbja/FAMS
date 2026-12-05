import 'package:fams_app/widgets/portal_table.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _columns = [
  PortalColumn('Mã', width: 100),
  PortalColumn('Họ tên', flex: 2, minWidth: 200),
  PortalColumn.number('Sĩ số', width: 80),
];

List<List<Widget>> _rows(int n) => [
      for (var i = 0; i < n; i++) [Text('M$i'), Text('Người $i'), Text('${i * 10}')],
    ];

Future<void> _pump(WidgetTester tester, Widget table, {double width = 800}) async {
  tester.view.physicalSize = Size(width, 600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: Padding(padding: const EdgeInsets.all(8), child: table))));
}

void main() {
  testWidgets('co tieu de cot, cot STT danh so noi tiep theo indexOffset', (tester) async {
    await _pump(tester, PortalTable(columns: _columns, rows: _rows(3), indexOffset: 20));
    for (final label in ['STT', 'Mã', 'Họ tên', 'Sĩ số']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('21'), findsOneWidget);
    expect(find.text('23'), findsOneWidget);
    expect(find.text('Người 2'), findsOneWidget);
  });

  testWidgets('bam vao o bat ky trong hang thi goi onRowTap dung hang', (tester) async {
    final tapped = <int>[];
    await _pump(tester, PortalTable(columns: _columns, rows: _rows(3), onRowTap: tapped.add));
    await tester.tap(find.text('Người 1'));
    await tester.tap(find.text('20'));
    expect(tapped, [1, 2]);
  });

  testWidgets('khong co dong nao: van hien tieu de cot kem ghi chu', (tester) async {
    await _pump(tester, const PortalTable(columns: _columns, rows: [], emptyMessage: 'Chưa có lớp nào.'));
    expect(find.text('Họ tên'), findsOneWidget);
    expect(find.text('Chưa có lớp nào.'), findsOneWidget);
  });

  testWidgets('cho hep hon do rong toi thieu: bang giu do rong va cuon ngang', (tester) async {
    await _pump(tester, PortalTable(columns: _columns, rows: _rows(2)), width: 300);
    final scroll = find.byWidgetPredicate((w) => w is SingleChildScrollView && w.scrollDirection == Axis.horizontal);
    expect(scroll, findsOneWidget);
    expect(tester.getSize(find.byType(Table)).width, PortalTable.indexWidth + 100 + 200 + 80);
  });

  testWidgets('du rong thi khong cuon, cot flex gian het chieu ngang', (tester) async {
    await _pump(tester, PortalTable(columns: _columns, rows: _rows(2)), width: 1000);
    expect(find.byType(SingleChildScrollView), findsNothing);
    expect(tester.getSize(find.byType(Table)).width, 1000 - 16);
  });

  testWidgets('o rong hien gach ngang, ghi chu vien dut co noi dung', (tester) async {
    await _pump(tester, Column(children: [const CellText(''), const CellText(null), InfoNote.text('Chọn dòng để xem chi tiết')]));
    expect(find.text('—'), findsNWidgets(2));
    expect(find.text('Chọn dòng để xem chi tiết'), findsOneWidget);
  });
}
