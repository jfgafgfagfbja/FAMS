import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/portal_table.dart';

const _xlsxMime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// Mot dong trong tep nhap danh sach SV, kem loi (rong = hop le).
class StudentImportRow {
  StudentImportRow.fromJson(Json j)
      : row = j['row'] as int,
        studentCode = (j['student_code'] ?? '') as String,
        fullName = (j['full_name'] ?? '') as String,
        errors = [for (final e in (j['errors'] as List<dynamic>? ?? const [])) e as String];

  final int row;
  final String studentCode;
  final String fullName;
  final List<String> errors;
}

/// Ket qua POST /students/import: kiem tra (created = 0) hoac nhap that.
class StudentImportResult {
  StudentImportResult.fromJson(Json j)
      : total = j['total'] as int,
        valid = j['valid'] as int,
        created = j['created'] as int,
        rows = [for (final r in (j['rows'] as List<dynamic>)) StudentImportRow.fromJson(r as Json)];

  final int total;
  final int valid;
  final int created;
  final List<StudentImportRow> rows;

  bool get allValid => total > 0 && valid == total;
}

/// Hop thoai nhap mot loat sinh vien tu tep Excel/CSV. Tra ve so SV da tao, null neu dong.
///
/// Luon kiem tra ca tep truoc; may chu chi tao tai khoan khi khong co dong nao loi.
Future<int?> importStudents(BuildContext context) =>
    showDialog<int>(context: context, builder: (context) => const ImportStudentsDialog());

class ImportStudentsDialog extends StatefulWidget {
  const ImportStudentsDialog({super.key, this.pickFile});

  /// Chon tep (ten, noi dung). Mac dinh mo hop chon tep cua he thong; test truyen ham gia.
  final Future<(String, Uint8List)?> Function()? pickFile;

  @override
  State<ImportStudentsDialog> createState() => _ImportStudentsDialogState();
}

class _ImportStudentsDialogState extends State<ImportStudentsDialog> {
  final _password = TextEditingController();
  String? _fileName;
  List<int>? _fileBytes;
  StudentImportResult? _result;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  bool get _passwordOk => _password.text.isEmpty || _password.text.length >= 6;

  Future<void> _downloadTemplate() async {
    try {
      final bytes = await context.read<ApiClient>().getBytes('/students/import-template');
      await SharePlus.instance.share(ShareParams(
        files: [XFile.fromData(bytes, name: 'mau_nhap_sinh_vien.xlsx', mimeType: _xlsxMime)],
        fileNameOverrides: const ['mau_nhap_sinh_vien.xlsx'],
        subject: 'Mẫu nhập danh sách sinh viên',
      ));
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    }
  }

  static Future<(String, Uint8List)?> _systemPicker() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['xlsx', 'csv']);
    if (files.isEmpty) return null;
    return (files.first.name, await files.first.readAsBytes());
  }

  Future<void> _pickFile() async {
    final picked = await (widget.pickFile ?? _systemPicker)();
    if (picked == null || !mounted) return;
    setState(() {
      _fileName = picked.$1;
      _fileBytes = picked.$2;
      _result = null;
      _error = null;
    });
    await _send(dryRun: true);
  }

  /// dryRun: chi kiem tra. Nhap that ma con dong loi thi may chu khong tao gi ca.
  Future<void> _send({required bool dryRun}) async {
    final bytes = _fileBytes;
    final name = _fileName;
    if (bytes == null || name == null || !_passwordOk) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await context.read<ApiClient>().postMultipart(
        '/students/import',
        fields: {'default_password': _password.text, 'dry_run': dryRun},
        files: [
          UploadFile('file', Uint8List.fromList(bytes), name,
              contentType: name.toLowerCase().endsWith('.csv') ? 'text/csv' : _xlsxMime),
        ],
      ) as Json;
      final result = StudentImportResult.fromJson(data);
      if (!mounted) return;
      if (!dryRun && result.created > 0) {
        Navigator.pop(context, result.created);
        return;
      }
      setState(() => _result = result);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _step(int number, String text, Widget action) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 12,
          backgroundColor: AppColors.panelTitle,
          child: Text('$number', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Text(text), const SizedBox(height: 8), action],
          ),
        ),
      ],
    );
  }

  Widget _summary(StudentImportResult r) {
    final errors = r.rows.where((row) => row.errors.isNotEmpty).toList();
    final shown = errors.take(50).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            StatusChip(label: 'Tổng: ${r.total} dòng', color: AppColors.neutral),
            StatusChip(label: 'Hợp lệ: ${r.valid}', color: AppColors.success),
            if (errors.isNotEmpty) StatusChip(label: 'Lỗi: ${errors.length}', color: AppColors.danger),
          ],
        ),
        const SizedBox(height: 10),
        if (r.total == 0)
          InfoNote.text('Tệp chỉ có dòng tiêu đề, chưa có sinh viên nào.')
        else if (errors.isEmpty)
          InfoNote.text('Tất cả ${r.total} dòng hợp lệ. Bấm "Nhập ${r.total} sinh viên" để tạo tài khoản.')
        else ...[
          InfoNote.text('Chưa có sinh viên nào được nhập: sửa các dòng lỗi dưới đây trong tệp rồi chọn lại tệp.'),
          const SizedBox(height: 8),
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Column(
              children: [
                for (final row in shown)
                  ListTile(
                    dense: true,
                    leading: Text('Dòng ${row.row}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    title: Text([row.studentCode, row.fullName].where((s) => s.isNotEmpty).join(' — ')),
                    subtitle: Text(row.errors.join(' · '), style: const TextStyle(color: AppColors.danger)),
                  ),
                if (errors.length > shown.length)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text('… và ${errors.length - shown.length} dòng lỗi khác.'),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final ready = result != null && result.allValid && !_busy;
    return PortalDialog(
      title: 'Nhập danh sách sinh viên',
      maxWidth: 720,
      actions: [
        OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Đóng')),
        OutlinedButton.icon(
          onPressed: _fileBytes == null || _busy || !_passwordOk ? null : () => _send(dryRun: true),
          icon: const Icon(Icons.fact_check_outlined, size: 18),
          label: const Text('Kiểm tra lại'),
        ),
        FilledButton.icon(
          onPressed: ready ? () => _send(dryRun: false) : null,
          icon: _busy
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.group_add_outlined, size: 18),
          label: Text(result != null && result.allValid ? 'Nhập ${result.total} sinh viên' : 'Nhập danh sách'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _step(
            1,
            'Tải tệp mẫu, điền mỗi sinh viên một dòng. Bắt buộc: MSSV, Họ tên, Email. '
            'Ngành, Năm nhập học, Khoa, Mật khẩu có thể để trống.',
            OutlinedButton.icon(
              onPressed: _downloadTemplate,
              icon: const Icon(Icons.download_outlined, size: 18),
              label: const Text('Tải tệp mẫu (.xlsx)'),
            ),
          ),
          const SizedBox(height: 16),
          _step(
            2,
            'Nhập mật khẩu ban đầu dùng chung cho các dòng không điền cột Mật khẩu.',
            TextField(
              controller: _password,
              obscureText: true,
              onChanged: (_) => setState(() => _result = null),
              decoration: portalInputDecoration(
                context,
                label: 'Mật khẩu ban đầu',
                helper: 'Tối thiểu 6 ký tự. Sinh viên nên đổi sau lần đăng nhập đầu.',
                errorText: _passwordOk ? null : 'Tối thiểu 6 ký tự',
              ),
            ),
          ),
          const SizedBox(height: 16),
          _step(
            3,
            'Chọn tệp đã điền (.xlsx hoặc .csv). Hệ thống kiểm tra toàn bộ tệp trước khi nhập.',
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _busy ? null : _pickFile,
                  icon: const Icon(Icons.upload_file_outlined, size: 18),
                  label: Text(_fileName == null ? 'Chọn tệp' : 'Chọn tệp khác'),
                ),
                if (_fileName != null) Text(_fileName!, style: const TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          if (_busy) ...[const SizedBox(height: 16), const LinearProgressIndicator()],
          if (_error != null) ...[
            const SizedBox(height: 16),
            Text(_error!, style: const TextStyle(color: AppColors.danger)),
          ],
          if (result != null) ...[const SizedBox(height: 16), _summary(result)],
        ],
      ),
    );
  }
}
