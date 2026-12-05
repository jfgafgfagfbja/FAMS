import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/auth_controller.dart';
import '../../core/formatters.dart';
import '../../core/roles.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/attendance_views.dart';
import '../../widgets/common.dart';
import '../../widgets/form_dialog.dart';
import '../../widgets/pickers.dart';
import '../../widgets/profile_view.dart';
import '../../widgets/reset_password.dart';
import 'students_page.dart';

/// Ho so + chuyen can chi tiet 1 SV cho can bo; P.CTSV/Khoa/admin duyet co phep tai day.
class StudentDetailPage extends StatefulWidget {
  const StudentDetailPage({super.key, required this.studentId});

  final int studentId;

  @override
  State<StudentDetailPage> createState() => _StudentDetailPageState();
}

class _StudentDetailPageState extends State<StudentDetailPage> {
  String? _semester;

  @override
  Widget build(BuildContext context) {
    final perms = Perms(context.watch<AuthController>().role);
    final canExcuse = perms.approveExcuse || context.read<AuthController>().role == Roles.admin;
    final api = context.read<ApiClient>();
    // Ho so day du (hoc van, lien lac, phu huynh) - moi vai tro vao duoc trang nay deu xem duoc.
    return AsyncLoader<StudentProfile>(
      load: () async => StudentProfile.fromJson(await api.get('/students/${widget.studentId}/profile') as Json),
      builder: (context, profile, reloadStudent) {
        final student = profile.student;
        return PageBody(
          children: [
            SectionCard(
              child: Wrap(
                spacing: 16,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Wrap(
                    spacing: 6,
                    children: [
                      StatusChip(
                        label: faceStatusLabel(student.faceStatus),
                        color: statusColor(student.faceStatus == 'none' ? null : student.faceStatus),
                      ),
                      StatusChip(
                        label: !student.consentGiven
                            ? 'Chưa đồng ý sinh trắc'
                            : student.consentMethod == 'paper'
                            ? 'Đã đồng ý (bản giấy)'
                            : 'Đã đồng ý (tự xác nhận)',
                        color: statusColor(student.consentGiven ? 'approved' : null),
                      ),
                    ],
                  ),
                  if (perms.manageStudents) ...[
                    FilledButton.icon(
                      onPressed: () async {
                        if (await editStudentProfile(context, profile)) reloadStudent();
                      },
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Sửa hồ sơ'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => context.push('/enroll-face/${student.id}'),
                      icon: const Icon(Icons.add_a_photo_outlined),
                      label: Text(student.consentGiven ? 'Đăng ký khuôn mặt hộ' : 'Ghi nhận đồng ý / đăng ký khuôn mặt'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => resetPassword(context, name: student.fullName, path: '/students/${student.id}/reset-password'),
                      icon: const Icon(Icons.lock_reset),
                      label: const Text('Đặt lại mật khẩu'),
                    ),
                    if (student.consentGiven)
                      OutlinedButton.icon(
                        onPressed: () async {
                          final ok = await confirmDialog(
                            context,
                            title: 'Rút đồng ý thay sinh viên?',
                            message:
                                'Chỉ làm khi sinh viên nộp đơn rút đồng ý. Toàn bộ ảnh và đặc trưng khuôn mặt '
                                'của ${student.fullName} sẽ bị xóa ngay.',
                            confirmLabel: 'Rút đồng ý',
                            destructive: true,
                          );
                          if (ok &&
                              context.mounted &&
                              await runAction(
                                context,
                                () => api.post('/students/${student.id}/consent/withdraw'),
                                success: 'Đã rút đồng ý và xóa dữ liệu khuôn mặt',
                              )) {
                            reloadStudent();
                          }
                        },
                        style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                        icon: const Icon(Icons.no_accounts_outlined),
                        label: const Text('Rút đồng ý (theo đơn)'),
                      ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            studentProfileView(profile),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text('Chuyên cần', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                ),
                SemesterDropdown(value: _semester, options: semesterOptions(), onChanged: (v) => setState(() => _semester = v)),
              ],
            ),
            const SizedBox(height: 12),
            AsyncLoader<List<ClassAttendance>>(
              loadKey: _semester,
              load: () async {
                final data = await api.get('/students/${student.id}/attendance', query: {'semester': _semester}) as List<dynamic>;
                return data.map((e) => ClassAttendance.fromJson(e as Json)).toList();
              },
              builder: (context, classes, reload) => ClassAttendanceList(classes: classes, canExcuse: canExcuse, onChanged: reload),
            ),
          ],
        );
      },
    );
  }
}

/// Can bo (admin/P.CTSV) sua toan bo ho so: thong tin chung + hoc van + lien lac.
Future<bool> editStudentProfile(BuildContext context, StudentProfile profile) async {
  final api = context.read<ApiClient>();
  final faculties = await facultyOptions(api);
  if (!context.mounted) return false;
  final s = profile.student;
  String? date(DateTime? d) => d == null ? null : isoDate(d);
  final values = await showFormDialog(
    context,
    title: 'Sửa hồ sơ sinh viên',
    fields: [
      const FieldSpec('full_name', 'Họ tên'),
      FieldSpec('gender', 'Giới tính', kind: FieldKind.dropdown, required: false, options: genderOptions),
      const FieldSpec('date_of_birth', 'Ngày sinh', kind: FieldKind.date, required: false),
      const FieldSpec('place_of_birth', 'Nơi sinh', required: false),
      FieldSpec('faculty_id', 'Khoa', kind: FieldKind.dropdown, required: false, options: faculties),
      const FieldSpec('major', 'Ngành', required: false),
      const FieldSpec('class_name', 'Lớp học', required: false, helper: 'Lớp sinh hoạt, VD: 23CT4'),
      const FieldSpec('cohort', 'Khóa (năm nhập học)', kind: FieldKind.number, required: false),
      const FieldSpec('enrolled_on', 'Ngày vào trường', kind: FieldKind.date, required: false),
      FieldSpec('study_status', 'Trạng thái học', kind: FieldKind.dropdown, options: studyStatusOptions),
      FieldSpec('education_level', 'Bậc đào tạo', kind: FieldKind.dropdown, required: false, options: educationLevelOptions),
      FieldSpec('training_type', 'Loại hình đào tạo', kind: FieldKind.dropdown, required: false, options: trainingTypeOptions),
      const FieldSpec('phone', 'Điện thoại', required: false),
      const FieldSpec('contact_address', 'Địa chỉ liên hệ', required: false),
    ],
    initial: {
      'full_name': s.fullName,
      'gender': profile.gender,
      'date_of_birth': date(profile.dateOfBirth),
      'place_of_birth': profile.placeOfBirth,
      'faculty_id': s.facultyId,
      'major': s.major,
      'class_name': profile.className,
      'cohort': s.cohort,
      'enrolled_on': date(profile.enrolledOn),
      'study_status': profile.studyStatus,
      'education_level': profile.educationLevel.isEmpty ? null : profile.educationLevel,
      'training_type': profile.trainingType.isEmpty ? null : profile.trainingType,
      'phone': profile.phone,
      'contact_address': profile.contactAddress,
    },
  );
  if (values == null || !context.mounted) return false;
  return runAction(context, () => api.patch('/students/${s.id}', data: values), success: 'Đã cập nhật hồ sơ sinh viên');
}
