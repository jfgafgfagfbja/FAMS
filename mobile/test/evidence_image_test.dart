import 'package:fams_app/core/api_client.dart';
import 'package:fams_app/core/token_storage.dart';
import 'package:fams_app/models/models.dart';
import 'package:fams_app/widgets/attendance_views.dart';
import 'package:fams_app/widgets/evidence_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Lop co 1 buoi diem danh bang camera kem anh bang chung. Trong test moi yeu cau mang
/// deu tra 400 nen anh luon tai hong - giong anh da bi xoa/khong co tren may chu.
ClassAttendance _classWithEvidence() => ClassAttendance.fromJson({
      'class_id': 1,
      'class_code': 'INT3306.1',
      'subject_name': 'Phat trien Web',
      'semester': '2026-1',
      'lecturer_name': 'Nguyen Van Giang',
      'present': 1,
      'total_sessions': 1,
      'absent_ratio': 0.0,
      'warn_ratio': 0.2,
      'sessions': [
        {
          'session_id': 7,
          'session_date': '2026-10-09',
          'status': 'present',
          'checked_at': '2026-10-09T13:29:17',
          'confidence': 0.47,
          'evidence_image': '/evidence/2026/10/09/7_1.jpg?exp=1&sig=abc',
          'record_id': 70,
          'source': 'camera',
        },
      ],
    });

void main() {
  testWidgets('anh bang chung tai hong van giu dung o vuong nho, chu khong bi don thanh cot', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(Provider<ApiClient>.value(
      value: ApiClient(storage: TokenStorage()),
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: ClassAttendanceList(classes: [_classWithEvidence()])),
        ),
      ),
    ));
    await tester.tap(find.text('INT3306.1 — Phat trien Web'));
    await tester.pumpAndSettle();
    // Cho anh tai xong (that bai) roi ve lai voi errorBuilder.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.broken_image_outlined), findsOneWidget, reason: 'phai di qua nhanh anh hong');
    expect(tester.getSize(find.byType(EvidenceImage)), const Size(44, 44));
    final details = find.textContaining('Ghi nhận 13:29');
    expect(details, findsOneWidget);
    expect(tester.getSize(details).width, greaterThan(300));
  });
}
