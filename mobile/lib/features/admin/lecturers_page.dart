import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/auth_controller.dart';
import '../../core/formatters.dart';
import '../../core/roles.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/form_dialog.dart';
import '../../widgets/paged_list.dart';
import '../../widgets/portal_table.dart';
import '../../widgets/reset_password.dart';
import '../../widgets/pickers.dart';
import 'students_page.dart';

/// Can bo (admin/P.Dao tao) sua toan bo ho so GV: thong tin chung + cong tac + lien lac.
/// Doc ho so moi nhat truoc vi danh sach chi co thong tin chung.
Future<bool> editLecturerProfile(BuildContext context, int lecturerId) async {
  final api = context.read<ApiClient>();
  final LecturerProfile profile;
  final List<(Object?, String)> faculties;
  try {
    profile = LecturerProfile.fromJson(await api.get('/lecturers/$lecturerId') as Json);
    faculties = await facultyOptions(api);
  } catch (e) {
    if (context.mounted) showSnack(context, errorText(e), error: true);
    return false;
  }
  if (!context.mounted) return false;
  final l = profile.lecturer;
  final values = await showFormDialog(
    context,
    title: 'Sửa hồ sơ giảng viên',
    fields: [
      const FieldSpec('full_name', 'Họ tên'),
      FieldSpec('gender', 'Giới tính', kind: FieldKind.dropdown, required: false, options: genderOptions),
      FieldSpec('faculty_id', 'Khoa', kind: FieldKind.dropdown, required: false, options: faculties),
      const FieldSpec('department', 'Bộ môn', required: false),
      FieldSpec('academic_rank', 'Học hàm', kind: FieldKind.dropdown, required: false, options: academicRankOptions),
      FieldSpec('degree', 'Học vị', kind: FieldKind.dropdown, required: false, options: degreeOptions),
      const FieldSpec('position', 'Chức vụ', required: false, helper: 'VD: Trưởng bộ môn'),
      const FieldSpec('phone', 'Điện thoại', required: false),
      const FieldSpec('office', 'Phòng làm việc', required: false),
    ],
    initial: {
      'full_name': l.fullName,
      'gender': profile.gender,
      'faculty_id': l.facultyId,
      'department': l.department,
      'academic_rank': profile.academicRank,
      'degree': profile.degree,
      'position': profile.position,
      'phone': profile.phone,
      'office': profile.office,
    },
  );
  if (values == null || !context.mounted) return false;
  return runAction(context, () => api.patch('/lecturers/$lecturerId', data: values), success: 'Đã cập nhật hồ sơ giảng viên');
}

class LecturersPage extends StatefulWidget {
  const LecturersPage({super.key});

  @override
  State<LecturersPage> createState() => _LecturersPageState();
}

class _LecturersPageState extends State<LecturersPage> {
  int? _facultyId;

  /// Them giang vien moi (thong tin chung); ho so cong tac sua sau o "Sửa hồ sơ".
  Future<bool> _create(BuildContext context) async {
    final api = context.read<ApiClient>();
    final faculties = await facultyOptions(api);
    if (!context.mounted) return false;
    final values = await showFormDialog(
      context,
      title: 'Thêm giảng viên',
      fields: [
        const FieldSpec('lecturer_code', 'Mã giảng viên'),
        const FieldSpec('email', 'Email', kind: FieldKind.email),
        const FieldSpec('password', 'Mật khẩu ban đầu', kind: FieldKind.password, minLength: 6),
        const FieldSpec('full_name', 'Họ tên'),
        const FieldSpec('department', 'Bộ môn', required: false),
        FieldSpec('faculty_id', 'Khoa', kind: FieldKind.dropdown, required: false, options: faculties),
      ],
    );
    if (values == null || !context.mounted) return false;
    return runAction(context, () => api.post('/lecturers', data: values), success: 'Đã thêm giảng viên');
  }

  @override
  Widget build(BuildContext context) {
    final role = context.watch<AuthController>().role;
    final perms = Perms(role);
    final api = context.read<ApiClient>();
    return PageBody(
      children: [
        PagedList<Lecturer>(
          filterKey: _facultyId,
          searchHint: 'Tìm theo mã hoặc họ tên',
          emptyMessage: 'Không có giảng viên nào.',
          emptyIcon: Icons.co_present_outlined,
          fetch: (q, offset, limit) async {
            final page = await api.getPage('/lecturers', query: {'q': q, 'faculty_id': _facultyId, 'offset': offset, 'limit': limit});
            return PageResult(page.items.map(Lecturer.fromJson).toList(), page.total);
          },
          filters: [
            if (!Roles.isFaculty(role)) UnitDropdown(value: _facultyId, onChanged: (v) => setState(() => _facultyId = v)),
          ],
          actions: (reload) => [
            if (perms.manageAcademic)
              FilledButton.icon(
                onPressed: () async {
                  if (await _create(context)) reload();
                },
                icon: const Icon(Icons.person_add_alt),
                label: const Text('Thêm giảng viên'),
              ),
          ],
          onRowTap: (l, _) => context.push('/lecturers/${l.id}'),
          columns: [
            const PortalColumn('Mã GV', width: 130),
            const PortalColumn('Họ tên', flex: 2, minWidth: 180),
            const PortalColumn('Email', flex: 2, minWidth: 190),
            const PortalColumn('Khoa', flex: 2, minWidth: 150),
            const PortalColumn('Bộ môn', flex: 1.5, minWidth: 120),
            if (perms.manageAcademic) const PortalColumn.center('Thao tác', width: 120),
          ],
          cells: (context, l, reload) => [
            CellText(l.lecturerCode),
            CellText(l.fullName, bold: true),
            CellText(l.email),
            CellText(l.facultyName ?? 'Chưa gán Khoa'),
            CellText(l.department),
            if (perms.manageAcademic)
              CellActions([
                CellAction(
                  icon: Icons.edit_outlined,
                  tooltip: 'Sửa',
                  onPressed: () async {
                    if (await editLecturerProfile(context, l.id)) reload();
                  },
                ),
                if (perms.resetStaffPassword)
                  CellAction(
                    icon: Icons.lock_reset,
                    tooltip: 'Đặt lại mật khẩu',
                    onPressed: () => resetPassword(context, name: l.fullName, path: '/lecturers/${l.id}/reset-password'),
                  ),
                CellAction(
                  icon: Icons.delete_outline,
                  tooltip: 'Xóa',
                  color: AppColors.danger,
                  onPressed: () async {
                    final ok = await confirmDialog(context,
                        title: 'Xóa giảng viên?', message: 'Xóa ${l.fullName}?', confirmLabel: 'Xóa', destructive: true);
                    if (ok && context.mounted && await runAction(context, () => api.delete('/lecturers/${l.id}'), success: 'Đã xóa')) {
                      reload();
                    }
                  },
                ),
              ]),
          ],
        ),
      ],
    );
  }
}
