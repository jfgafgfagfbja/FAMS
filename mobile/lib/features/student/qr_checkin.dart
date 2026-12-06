import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/formatters.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/qr_scanner.dart';
import '../schedule/week_schedule_page.dart';

/// Buoi va ma doc duoc tu anh QR diem danh.
class CheckinTarget {
  const CheckinTarget(this.sessionId, this.code);

  final int sessionId;
  final String code;
}

/// Tien to chuoi ma trong anh QR (QR_PREFIX o backend/app/services/checkin_code_service.py).
const _qrPrefix = 'FAMS';

/// Doc noi dung anh QR diem danh. Anh QR co hai dang (xem _qr_content o backend):
/// - duong link `https://<may chu>/#/self-checkin/<buoi>?code=<ma>` khi may chu co dia chi cong khai;
/// - chuoi ma tran `FAMS:<buoi>:<khung gio>:<chu ky>` khi chay tren may.
/// Chi lay so buoi va ma ra de mo trang trong ung dung, khong mo duong link nao ca; ma
/// co dung hay khong do backend kiem tra. Khong phai ma FAMS thi tra null.
CheckinTarget? parseCheckinQr(String raw) {
  final text = raw.trim();
  final parts = text.split(':');
  if (parts.length == 4 && parts[0] == _qrPrefix) {
    final id = int.tryParse(parts[1]);
    return id == null ? null : CheckinTarget(id, text);
  }
  final uri = Uri.tryParse(text);
  if (uri == null || !uri.hasScheme) return null;
  // Router dung hash: phan sau dau # moi la duong dan trong ung dung.
  final inner = Uri.tryParse(uri.fragment);
  if (inner == null) return null;
  final segments = inner.pathSegments;
  final code = inner.queryParameters['code'];
  if (segments.length != 2 || segments[0] != 'self-checkin' || code == null || code.isEmpty) return null;
  final id = int.tryParse(segments[1]);
  return id == null ? null : CheckinTarget(id, code);
}

bool _isSixDigits(String text) => RegExp(r'^\d{6}$').hasMatch(text.trim());

/// Nut "Quet ma QR" cua sinh vien: quet ma dang chieu trong phong roi mo thang trang tu
/// diem danh cua dung buoi, kem san ma.
///
/// Go tay 6 chu so thi ma khong chua so buoi: lay cac buoi cua SV dang mo diem danh hom nay,
/// mot buoi thi vao thang, nhieu buoi thi cho chon.
Future<void> startQrCheckin(BuildContext context, {Future<String?> Function(BuildContext)? scan}) async {
  final raw = await (scan ?? scanCheckinCode)(context);
  if (raw == null || !context.mounted) return;

  final target = parseCheckinQr(raw);
  if (target != null) {
    context.push('/self-checkin/${target.sessionId}?code=${Uri.encodeQueryComponent(target.code)}');
    return;
  }
  if (!_isSixDigits(raw)) {
    showSnack(context, 'Đây không phải mã điểm danh của FAMS.', error: true);
    return;
  }

  final List<WeekSlot> open;
  try {
    final today = dateOnly(DateTime.now());
    final data = await context.read<ApiClient>().get('/schedules/week', query: {'start': isoDate(today)}) as List<dynamic>;
    open = data
        .map((e) => WeekSlot.fromJson(e as Json))
        .where((s) => dateOnly(s.date) == today && s.sessionStatus == 'open' && s.sessionId != null && s.myStatus == null)
        .toList();
  } catch (e) {
    if (context.mounted) showSnack(context, errorText(e), error: true);
    return;
  }
  if (!context.mounted) return;
  if (open.isEmpty) {
    showSnack(context, 'Hiện không có buổi nào của bạn đang mở điểm danh.', error: true);
    return;
  }
  final slot = open.length == 1
      ? open.first
      : await showDialog<WeekSlot>(
          context: context,
          builder: (context) => SimpleDialog(
            title: const Text('Mã này dùng cho buổi nào?'),
            children: [
              for (final s in open)
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, s),
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${s.classCode} — ${s.subjectName}'),
                    subtitle: Text('${hhmm(s.startTime)} - ${hhmm(s.endTime)} · ${roomLabel(s.room)}'),
                  ),
                ),
            ],
          ),
        );
  if (slot == null || !context.mounted) return;
  context.push('/self-checkin/${slot.sessionId}?code=${raw.trim()}', extra: selfCheckinTitle(slot));
}

/// Nut quet ma tren thanh tren cung, chi hien cho sinh vien.
/// compact: bieu tuong (thanh tren dien thoai); khong compact: nut co chu (may tinh).
class QrCheckinButton extends StatelessWidget {
  const QrCheckinButton({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return IconButton(
        tooltip: 'Quét mã QR',
        onPressed: () => startQrCheckin(context),
        icon: const Icon(Icons.qr_code_scanner),
      );
    }
    return Tooltip(
      message: 'Quét mã QR đang chiếu trong phòng để điểm danh',
      child: FilledButton.tonalIcon(
        onPressed: () => startQrCheckin(context),
        icon: const Icon(Icons.qr_code_scanner, size: 20),
        label: const Text('Quét mã QR'),
      ),
    );
  }
}
