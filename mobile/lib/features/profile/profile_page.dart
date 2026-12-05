import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/auth_controller.dart';
import '../../core/roles.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/form_dialog.dart';
import '../../widgets/portal_table.dart';
import '../../widgets/profile_view.dart';
import '../../widgets/user_avatar.dart';

/// Trang "Thông tin cá nhân" cua SV / GV, theo trang "Thông tin sinh viên" cua cong truong.
/// Can bo nhap phan hoc van/cong tac; nguoi dung chi tu sua phan lien lac.
class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final role = context.watch<AuthController>().role;
    final api = context.read<ApiClient>();
    final settings = OutlinedButton.icon(
      onPressed: () => context.go('/account'),
      icon: const Icon(Icons.settings_outlined),
      label: const Text('Tài khoản & giao diện'),
    );

    if (role == Roles.lecturer) {
      return AsyncLoader<LecturerProfile>(
        load: () async => LecturerProfile.fromJson(await api.get('/lecturers/me') as Json),
        builder: (context, profile, reload) => PageBody(
          onRefresh: reload,
          children: [
            InfoNote.text('Thông tin công tác (học hàm, học vị, chức vụ…) do Phòng Đào tạo cập nhật. '
                'Bạn tự sửa được số điện thoại và phòng làm việc.'),
            const SizedBox(height: 14),
            lecturerProfileView(profile, avatarAction: AvatarEditButton(hasAvatar: profile.avatarUrl != null, onChanged: reload), actions: [
              FilledButton.icon(
                onPressed: () async {
                  final values = await showFormDialog(
                    context,
                    title: 'Sửa thông tin liên lạc',
                    fields: const [
                      FieldSpec('phone', 'Điện thoại', required: false),
                      FieldSpec('office', 'Phòng làm việc', required: false, helper: 'VD: Phòng 304, nhà A'),
                    ],
                    initial: {'phone': profile.phone, 'office': profile.office},
                  );
                  if (values == null || !context.mounted) return;
                  if (await runAction(context, () => api.patch('/lecturers/me/contact', data: values), success: 'Đã cập nhật thông tin liên lạc')) {
                    reload();
                  }
                },
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Sửa thông tin liên lạc'),
              ),
              settings,
            ]),
          ],
        ),
      );
    }

    return AsyncLoader<StudentProfile>(
      load: () async => StudentProfile.fromJson(await api.get('/students/me/profile') as Json),
      builder: (context, profile, reload) => PageBody(
        onRefresh: reload,
        children: [
          InfoNote.text('Thông tin học vấn và cá nhân do Phòng Công tác sinh viên cập nhật. '
              'Bạn tự sửa được số điện thoại và địa chỉ liên hệ; thông tin khác sai thì liên hệ Phòng Công tác sinh viên.'),
          const SizedBox(height: 14),
          studentProfileView(
            profile,
            avatarAction: AvatarEditButton(
              hasAvatar: profile.avatarUrl != null,
              isStudent: true,
              facePhotoAvailable: profile.facePhotoAvailable,
              onChanged: reload,
            ),
            actions: [
            FilledButton.icon(
              onPressed: () async {
                final values = await showFormDialog(
                  context,
                  title: 'Sửa thông tin liên lạc',
                  fields: const [
                    FieldSpec('phone', 'Điện thoại', required: false),
                    FieldSpec('contact_address', 'Địa chỉ liên hệ', required: false),
                  ],
                  initial: {'phone': profile.phone, 'contact_address': profile.contactAddress},
                );
                if (values == null || !context.mounted) return;
                if (await runAction(context, () => api.patch('/students/me/contact', data: values), success: 'Đã cập nhật thông tin liên lạc')) {
                  reload();
                }
              },
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Sửa thông tin liên lạc'),
            ),
            settings,
          ]),
        ],
      ),
    );
  }
}
