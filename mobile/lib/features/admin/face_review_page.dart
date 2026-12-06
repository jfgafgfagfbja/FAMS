import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/face_photo_grid.dart';
import '../../widgets/portal_table.dart';

/// Duyet khuon mat SV dang ky. Moi dong la mot ho so (3 tu the cua mot lan dang ky); bam vao
/// moi mo cac anh de doi chieu, roi duyet hoac tu choi ca ho so mot lan.
class FaceReviewPage extends StatefulWidget {
  const FaceReviewPage({super.key});

  @override
  State<FaceReviewPage> createState() => _FaceReviewPageState();
}

class _FaceReviewPageState extends State<FaceReviewPage> {
  Future<void> _open(List<FacePending> group, Future<void> Function() reload) async {
    final approve = await showDialog<bool>(context: context, builder: (_) => _FolderDialog(group));
    if (approve == null || !mounted) return;
    final first = group.first;
    var reason = '';
    if (!approve) {
      final input = await promptText(context, title: 'Từ chối hồ sơ của ${first.fullName}', label: 'Lý do từ chối (SV sẽ thấy)');
      if (input == null || !mounted) return;
      reason = input;
    }
    final ok = await runAction(
      context,
      () => context.read<ApiClient>().patch('/faces/decide', data: {
        'ids': [for (final f in group) f.id],
        'approve': approve,
        'reason': reason,
      }),
      success: approve ? 'Đã duyệt ${group.length} ảnh của ${first.fullName}' : 'Đã từ chối hồ sơ của ${first.fullName}',
    );
    if (ok) reload();
  }

  @override
  Widget build(BuildContext context) {
    return AsyncLoader<List<FacePending>>(
      load: () async {
        final data = await context.read<ApiClient>().get('/faces/pending') as List<dynamic>;
        return data.map((e) => FacePending.fromJson(e as Json)).toList();
      },
      builder: (context, faces, reload) {
        final groups = groupFaces(faces, key: (f) => f.groupKey, pose: (f) => f.pose);
        return PageBody(
          onRefresh: reload,
          children: [
            InfoNote.text('Mỗi dòng là một hồ sơ gồm các ảnh của một lần đăng ký. Chọn dòng để mở ảnh, '
                'đối chiếu rồi duyệt hoặc từ chối cả hồ sơ. Duyệt xong ảnh sẽ bị xóa.'),
            const SizedBox(height: 14),
            PortalTable(
              emptyMessage: 'Không có hồ sơ khuôn mặt nào đang chờ duyệt.',
              onRowTap: (i) => _open(groups[i], reload),
              columns: const [
                PortalColumn('MSSV', width: 120),
                PortalColumn('Họ tên', flex: 2, minWidth: 180),
                PortalColumn.center('Gửi lúc', width: 150),
                PortalColumn.center('Hồ sơ', width: 124),
                PortalColumn('Cảnh báo', flex: 1.6, minWidth: 180),
                PortalColumn.center('Mở', width: 70),
              ],
              rows: [
                for (final group in groups)
                  [
                    CellText(group.first.studentCode),
                    CellText(group.first.fullName, bold: true),
                    Text(fmtDateTime(group.first.createdAt), textAlign: TextAlign.center),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.folder_outlined, size: 20, color: AppColors.tileAmber),
                        const SizedBox(width: 6),
                        Flexible(child: Text('${group.length} ảnh')),
                      ],
                    ),
                    _DuplicateNote(group),
                    CellAction(icon: Icons.folder_open_outlined, tooltip: 'Mở hồ sơ', onPressed: () => _open(group, reload)),
                  ],
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Canh bao giong SV khac: lay anh giong nhat trong ho so.
class _DuplicateNote extends StatelessWidget {
  const _DuplicateNote(this.group);

  final List<FacePending> group;

  @override
  Widget build(BuildContext context) {
    final warned = group.where((f) => f.duplicateWarning).toList()
      ..sort((a, b) => (b.duplicateSimilarity ?? 0).compareTo(a.duplicateSimilarity ?? 0));
    if (warned.isEmpty) return const Text('—');
    final top = warned.first;
    return StatusChip(
      icon: Icons.warning_amber_rounded,
      label: 'Giống SV ${top.duplicateStudentCode} (${top.duplicateSimilarity?.toStringAsFixed(2)})',
      color: AppColors.danger,
    );
  }
}

/// Ho so mo ra: cac anh theo tu the + nut duyet/tu choi ca ho so. Tra true/false, null neu dong.
class _FolderDialog extends StatelessWidget {
  const _FolderDialog(this.group);

  final List<FacePending> group;

  @override
  Widget build(BuildContext context) {
    final first = group.first;
    return AlertDialog(
      title: Text('${first.fullName} — ${first.studentCode}'),
      content: SizedBox(
        width: 640,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  InfoLine(icon: Icons.schedule, text: 'Gửi lúc ${fmtDateTime(first.createdAt)}'),
                  if (group.any((f) => f.duplicateWarning)) _DuplicateNote(group),
                ],
              ),
              const SizedBox(height: 14),
              FacePhotoGrid(photos: [for (final f in group) (facePoseLabel(f.pose), f.sourceImage)]),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Đóng')),
        OutlinedButton(
          style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Từ chối hồ sơ'),
        ),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text('Duyệt ${group.length} ảnh')),
      ],
    );
  }
}
