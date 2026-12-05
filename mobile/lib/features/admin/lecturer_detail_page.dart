import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/auth_controller.dart';
import '../../core/roles.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/profile_view.dart';
import 'lecturers_page.dart';

/// Ho so 1 giang vien cho can bo (admin, P.Dao tao, Khoa); admin/P.Dao tao sua duoc.
class LecturerDetailPage extends StatelessWidget {
  const LecturerDetailPage({super.key, required this.lecturerId});

  final int lecturerId;

  @override
  Widget build(BuildContext context) {
    final perms = Perms(context.watch<AuthController>().role);
    final api = context.read<ApiClient>();
    return AsyncLoader<LecturerProfile>(
      load: () async => LecturerProfile.fromJson(await api.get('/lecturers/$lecturerId') as Json),
      builder: (context, profile, reload) => PageBody(
        onRefresh: reload,
        children: [
          lecturerProfileView(profile, actions: [
            if (perms.manageAcademic)
              FilledButton.icon(
                onPressed: () async {
                  if (await editLecturerProfile(context, lecturerId)) reload();
                },
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Sửa hồ sơ'),
              ),
          ]),
        ],
      ),
    );
  }
}
