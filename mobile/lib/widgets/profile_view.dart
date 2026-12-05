import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../models/models.dart';
import 'portal_table.dart';
import 'user_avatar.dart';

/// Mot muc cua ho so: tieu de + cac cap (nhan, gia tri); [child] them noi dung rieng (bang).
class ProfileSection {
  const ProfileSection(this.title, this.fields, {this.child});

  final String title;
  final List<(String, String)> fields;
  final Widget? child;
}

/// Ho so theo trang "Thông tin sinh viên" cua cong truong: cot trai la anh dai dien va dinh
/// danh, ben phai muc dau; cac muc sau trai het chieu ngang, moi muc mot tieu de dam co duong
/// ke, gia tri xep luoi 3 cot tren man hinh rong (1 cot tren dien thoai). O trong hien "—".
class ProfileView extends StatelessWidget {
  const ProfileView({
    super.key,
    required this.name,
    required this.identity,
    required this.sections,
    this.badge,
    this.actions = const [],
    this.avatarUrl,
    this.avatarAction,
  });

  final String name;
  final String? avatarUrl;

  /// Nut doi anh dat o goc duoi anh dai dien (chi khi nguoi dung tu xem).
  final Widget? avatarAction;

  /// Dong dinh danh duoi anh (ma, ho ten, gioi tinh).
  final List<(String, String)> identity;
  final List<ProfileSection> sections;

  /// Chu nho duoi ten (vd "PGS.TS").
  final String? badge;

  /// Nut thao tac o goc tren (sua thong tin...).
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    final avatar = Column(
      children: [
        Stack(
          children: [
            UserAvatar(name: name, url: avatarUrl, radius: 56),
            if (avatarAction != null) Positioned(right: 0, bottom: 0, child: avatarAction!),
          ],
        ),
        if (badge != null && badge!.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(badge!, style: TextStyle(color: colors.primary, fontWeight: FontWeight.w700)),
        ],
        const SizedBox(height: 14),
        _FieldGrid(identity, columns: 1),
      ],
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 760;
            final first = sections.isEmpty ? null : sections.first;
            final rest = sections.skip(1);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (actions.isNotEmpty)
                  Align(alignment: Alignment.centerRight, child: Wrap(spacing: 8, runSpacing: 8, children: actions)),
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: 230, child: avatar),
                      const SizedBox(width: 24),
                      if (first != null) Expanded(child: _Section(first)),
                    ],
                  )
                else ...[
                  Center(child: SizedBox(width: 300, child: avatar)),
                  if (first != null) ...[const SizedBox(height: 18), _Section(first)],
                ],
                for (final section in rest) ...[const SizedBox(height: 26), _Section(section)],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.section);

  final ProfileSection section;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(section.title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 20, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Divider(height: 1, color: colors.outlineVariant),
        const SizedBox(height: 14),
        if (section.fields.isNotEmpty) _FieldGrid(section.fields),
        if (section.child != null) ...[
          if (section.fields.isNotEmpty) const SizedBox(height: 12),
          section.child!,
        ],
      ],
    );
  }
}

/// Luoi cap "Nhan: gia tri". [columns] null: tu chon theo chieu rong (3 / 2 / 1 cot).
class _FieldGrid extends StatelessWidget {
  const _FieldGrid(this.fields, {this.columns});

  final List<(String, String)> fields;
  final int? columns;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = columns ?? (constraints.maxWidth >= 720 ? 3 : constraints.maxWidth >= 460 ? 2 : 1);
        const gap = 16.0;
        final width = (constraints.maxWidth - gap * (count - 1)) / count;
        return Wrap(
          spacing: gap,
          runSpacing: 12,
          children: [
            for (final (label, value) in fields)
              SizedBox(
                width: width,
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: '$label: ', style: TextStyle(color: muted)),
                      TextSpan(
                        text: value.trim().isEmpty ? '—' : value,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  style: const TextStyle(fontSize: 14.5, height: 1.4),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Ho so SV (dung chung cho trang SV tu xem va trang chi tiet SV cua can bo).
ProfileView studentProfileView(StudentProfile p, {List<Widget> actions = const [], Widget? avatarAction}) {
  final s = p.student;
  return ProfileView(
    name: s.fullName,
    avatarUrl: p.avatarUrl,
    avatarAction: avatarAction,
    actions: actions,
    identity: [('MSSV', s.studentCode), ('Họ tên', s.fullName), ('Giới tính', genderLabel(p.gender))],
    sections: [
      ProfileSection('Thông tin học vấn', [
        ('Trạng thái', studyStatusLabel(p.studyStatus)),
        ('Lớp học', p.className),
        ('Ngày vào trường', fmtDate(p.enrolledOn)),
        ('Bậc đào tạo', p.educationLevel),
        ('Loại hình đào tạo', p.trainingType),
        ('Khoa', s.facultyName ?? ''),
        ('Ngành', s.major),
        ('Khóa học', s.cohort > 0 ? 'K${s.cohort}' : ''),
      ]),
      ProfileSection('Thông tin cá nhân', [
        ('Ngày sinh', fmtDate(p.dateOfBirth)),
        ('Nơi sinh', p.placeOfBirth),
        ('Điện thoại', p.phone),
        ('Email', s.email ?? ''),
        ('Địa chỉ liên hệ', p.contactAddress),
      ]),
      ProfileSection(
        'Quan hệ gia đình',
        const [],
        child: PortalTable(
          emptyMessage: 'Chưa có tài khoản phụ huynh nào được liên kết.',
          columns: const [
            PortalColumn('Họ tên', flex: 2, minWidth: 170),
            PortalColumn('Email', flex: 2, minWidth: 190),
            PortalColumn.center('Điện thoại', width: 130),
          ],
          rows: [
            for (final parent in p.parents) [CellText(parent.fullName, bold: true), CellText(parent.email), CellText(parent.phone)],
          ],
        ),
      ),
    ],
  );
}

/// Ho so GV (GV tu xem va can bo xem).
ProfileView lecturerProfileView(LecturerProfile p, {List<Widget> actions = const [], Widget? avatarAction}) {
  final l = p.lecturer;
  return ProfileView(
    name: l.fullName,
    avatarUrl: p.avatarUrl,
    avatarAction: avatarAction,
    badge: academicTitle(p.academicRank, p.degree),
    actions: actions,
    identity: [('Mã giảng viên', l.lecturerCode), ('Họ tên', l.fullName), ('Giới tính', genderLabel(p.gender))],
    sections: [
      ProfileSection('Thông tin công tác', [
        ('Khoa', l.facultyName ?? ''),
        ('Bộ môn', l.department),
        ('Học hàm', academicRankLabel(p.academicRank)),
        ('Học vị', degreeLabel(p.degree)),
        ('Chức vụ', p.position),
      ]),
      ProfileSection('Liên lạc', [
        ('Email', l.email ?? ''),
        ('Điện thoại', p.phone),
        ('Phòng làm việc', p.office),
      ]),
    ],
  );
}
