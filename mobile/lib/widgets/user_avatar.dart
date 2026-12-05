import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/auth_controller.dart';
import 'common.dart';

/// Anh dai dien tron: anh nguoi dung tai len (URL co chu ky) hoac chu cai dau cua ten.
class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.name, this.url, this.radius = 20});

  final String name;
  final String? url;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final initial = name.trim().isEmpty ? '?' : name.trim().split(RegExp(r'\s+')).last.characters.first.toUpperCase();
    final fallback = CircleAvatar(
      radius: radius,
      backgroundColor: colors.primaryContainer,
      foregroundColor: colors.onPrimaryContainer,
      child: Text(initial, style: TextStyle(fontSize: radius * 0.8, fontWeight: FontWeight.w600)),
    );
    final src = url == null || url!.isEmpty ? '' : context.read<ApiClient>().mediaUrl(url);
    if (src.isEmpty) return fallback;
    return ClipOval(
      child: SizedBox.square(
        dimension: radius * 2,
        child: Image.network(src, fit: BoxFit.cover, errorBuilder: (context, error, stack) => fallback),
      ),
    );
  }
}

/// Nut may anh canh anh dai dien: tai anh len, (SV) lay anh dang ky khuon mat con cho duyet,
/// xoa anh. Doi xong thi nap lai thong tin tai khoan (anh o thanh tren) va goi [onChanged].
class AvatarEditButton extends StatelessWidget {
  const AvatarEditButton({
    super.key,
    required this.hasAvatar,
    this.isStudent = false,
    this.facePhotoAvailable = false,
    this.onChanged,
  });

  final bool hasAvatar;
  final bool isStudent;
  final bool facePhotoAvailable;
  final VoidCallback? onChanged;

  Future<void> _done(BuildContext context, bool ok) async {
    if (!ok || !context.mounted) return;
    await context.read<AuthController>().reloadMe();
    onChanged?.call();
  }

  Future<void> _upload(BuildContext context) async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty || !context.mounted) return;
    final file = files.first;
    final bytes = await file.readAsBytes();
    if (!context.mounted) return;
    final ok = await runAction(
      context,
      () => context.read<ApiClient>().postMultipart('/auth/me/avatar', files: [UploadFile('image', bytes, file.name)]),
      success: 'Đã cập nhật ảnh đại diện',
    );
    if (context.mounted) await _done(context, ok);
  }

  Future<void> _fromFace(BuildContext context) async {
    final ok = await runAction(
      context,
      () => context.read<ApiClient>().post('/auth/me/avatar/from-face'),
      success: 'Đã dùng ảnh đăng ký khuôn mặt làm ảnh đại diện',
    );
    if (context.mounted) await _done(context, ok);
  }

  Future<void> _remove(BuildContext context) async {
    final confirmed = await confirmDialog(context, title: 'Xóa ảnh đại diện?', message: 'Ảnh sẽ bị xóa khỏi máy chủ.', confirmLabel: 'Xóa', destructive: true);
    if (!confirmed || !context.mounted) return;
    final ok = await runAction(context, () => context.read<ApiClient>().delete('/auth/me/avatar'), success: 'Đã xóa ảnh đại diện');
    if (context.mounted) await _done(context, ok);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return PopupMenuButton<String>(
      tooltip: 'Đổi ảnh đại diện',
      onSelected: (value) => switch (value) {
        'upload' => _upload(context),
        'face' => _fromFace(context),
        _ => _remove(context),
      },
      itemBuilder: (context) => [
        const PopupMenuItem(value: 'upload', child: ListTile(leading: Icon(Icons.upload_outlined), title: Text('Tải ảnh lên'))),
        if (isStudent)
          PopupMenuItem(
            value: 'face',
            enabled: facePhotoAvailable,
            child: ListTile(
              leading: const Icon(Icons.face_outlined),
              title: const Text('Dùng ảnh đăng ký khuôn mặt'),
              subtitle: facePhotoAvailable ? null : const Text('Chỉ khi ảnh còn chờ duyệt — duyệt xong ảnh bị xóa'),
            ),
          ),
        if (hasAvatar)
          const PopupMenuItem(value: 'remove', child: ListTile(leading: Icon(Icons.delete_outline), title: Text('Xóa ảnh đại diện'))),
      ],
      child: Material(
        color: colors.primary,
        shape: CircleBorder(side: BorderSide(color: colors.surface, width: 2)),
        child: const Padding(padding: EdgeInsets.all(7), child: Icon(Icons.photo_camera_outlined, size: 18, color: Colors.white)),
      ),
    );
  }
}
