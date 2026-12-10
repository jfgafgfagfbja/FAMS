import 'package:flutter/material.dart';

import 'portal_dialog.dart';

enum FieldKind { text, email, password, number, dropdown, time, date }

class FieldSpec {
  const FieldSpec(
    this.key,
    this.label, {
    this.kind = FieldKind.text,
    this.required = true,
    this.options = const [],
    this.helper,
    this.minLength,
    this.sameAs,
  });

  final String key;
  final String label;
  final FieldKind kind;
  final bool required;

  /// Lua chon cho dropdown: (gia tri, nhan hien thi). Gia tri null = "khong chon".
  final List<(Object?, String)> options;
  final String? helper;
  final int? minLength;

  /// Khoa cua truong phai nhap giong het (nhap lai mat khau).
  final String? sameAs;
}

/// Hop thoai form tao/sua ban ghi. Tra ve map gia tri (kieu: String/int/Object?) hoac null neu huy.
/// time: chuoi "HH:MM:SS". date: chuoi "YYYY-MM-DD" hoac null neu de trong.
Future<Map<String, dynamic>?> showFormDialog(
  BuildContext context, {
  required String title,
  required List<FieldSpec> fields,
  Map<String, dynamic> initial = const {},
  String submitLabel = 'Lưu',
}) {
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (context) => _FormDialog(title: title, fields: fields, initial: initial, submitLabel: submitLabel),
  );
}

class _FormDialog extends StatefulWidget {
  const _FormDialog({required this.title, required this.fields, required this.initial, required this.submitLabel});

  final String title;
  final List<FieldSpec> fields;
  final Map<String, dynamic> initial;
  final String submitLabel;

  @override
  State<_FormDialog> createState() => _FormDialogState();
}

class _FormDialogState extends State<_FormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _text = {
    for (final f in widget.fields)
      if (f.kind != FieldKind.dropdown)
        f.key: TextEditingController(
          text: f.kind == FieldKind.date ? _showDate(widget.initial[f.key]) : widget.initial[f.key]?.toString() ?? '',
        ),
  };
  late final Map<String, Object?> _dropdown = {
    for (final f in widget.fields)
      if (f.kind == FieldKind.dropdown) f.key: widget.initial[f.key],
  };

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickTime(FieldSpec field) async {
    final current = _text[field.key]!.text;
    final parts = current.split(':');
    final initial = parts.length >= 2
        ? TimeOfDay(hour: int.tryParse(parts[0]) ?? 7, minute: int.tryParse(parts[1]) ?? 0)
        : const TimeOfDay(hour: 7, minute: 0);
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked != null) {
      _text[field.key]!.text = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}:00';
    }
  }

  /// "2005-02-21" (hoac DateTime) -> "21/02/2005"; khong doc duoc thi de trong.
  static String _showDate(Object? value) {
    final d = value is DateTime ? value : DateTime.tryParse(value?.toString() ?? '');
    return d == null ? '' : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  static DateTime? _readDate(String text) {
    final parts = text.split('/');
    if (parts.length != 3) return null;
    final (day, month, year) = (int.tryParse(parts[0]), int.tryParse(parts[1]), int.tryParse(parts[2]));
    return day == null || month == null || year == null ? null : DateTime(year, month, day);
  }

  Future<void> _pickDate(FieldSpec field) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _readDate(_text[field.key]!.text) ?? DateTime(now.year - 20),
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: field.label,
    );
    if (picked != null) setState(() => _text[field.key]!.text = _showDate(picked));
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final result = <String, dynamic>{};
    for (final f in widget.fields) {
      switch (f.kind) {
        case FieldKind.dropdown:
          result[f.key] = _dropdown[f.key];
        case FieldKind.number:
          result[f.key] = int.tryParse(_text[f.key]!.text.trim()) ?? 0;
        case FieldKind.date:
          final d = _readDate(_text[f.key]!.text.trim());
          result[f.key] = d == null
              ? null
              : '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
        default:
          result[f.key] = _text[f.key]!.text.trim();
      }
    }
    Navigator.pop(context, result);
  }

  InputDecoration _decoration(FieldSpec f, {Widget? suffixIcon}) => portalInputDecoration(
        context,
        label: f.label,
        helper: f.helper,
        hint: f.required ? null : 'Không bắt buộc',
        suffixIcon: suffixIcon,
      );

  Widget _field(FieldSpec f) {
    if (f.kind == FieldKind.dropdown) {
      final hasValue = f.options.any((o) => o.$1 == _dropdown[f.key]);
      return DropdownButtonFormField<Object?>(
        initialValue: hasValue ? _dropdown[f.key] : null,
        isExpanded: true,
        decoration: _decoration(f),
        items: [for (final (value, label) in f.options) DropdownMenuItem(value: value, child: Text(label, overflow: TextOverflow.ellipsis))],
        onChanged: (v) => setState(() => _dropdown[f.key] = v),
        validator: (v) => f.required && v == null ? 'Bắt buộc chọn' : null,
      );
    }
    return TextFormField(
      controller: _text[f.key],
      readOnly: f.kind == FieldKind.time || f.kind == FieldKind.date,
      onTap: switch (f.kind) {
        FieldKind.time => () => _pickTime(f),
        FieldKind.date => () => _pickDate(f),
        _ => null,
      },
      obscureText: f.kind == FieldKind.password,
      keyboardType: switch (f.kind) {
        FieldKind.email => TextInputType.emailAddress,
        FieldKind.number => TextInputType.number,
        _ => TextInputType.text,
      },
      decoration: _decoration(
        f,
        suffixIcon: switch (f.kind) {
          FieldKind.time => const Icon(Icons.schedule),
          // O ngay khong bat buoc: co nut xoa de bo ngay da chon.
          FieldKind.date when !f.required && _text[f.key]!.text.isNotEmpty => IconButton(
              tooltip: 'Xóa ngày',
              icon: const Icon(Icons.close),
              onPressed: () => setState(() => _text[f.key]!.clear()),
            ),
          FieldKind.date => const Icon(Icons.calendar_month_outlined),
          _ => null,
        },
      ),
      validator: (value) {
        final v = (value ?? '').trim();
        if (f.required && v.isEmpty) return 'Bắt buộc nhập';
        if (v.isEmpty) return null;
        if (f.kind == FieldKind.email && !v.contains('@')) return 'Email không hợp lệ';
        if (f.kind == FieldKind.number && int.tryParse(v) == null) return 'Phải là số';
        if (f.minLength != null && v.length < f.minLength!) return 'Tối thiểu ${f.minLength} ký tự';
        if (f.sameAs != null && v != _text[f.sameAs]!.text.trim()) return 'Hai lần nhập không khớp';
        return null;
      },
    );
  }

  /// Tu 4 o tro len va hop thoai du rong: xep hai cot nhu form tren cong truong.
  bool get _twoColumns => widget.fields.length >= 4;

  @override
  Widget build(BuildContext context) {
    return PortalDialog(
      title: widget.title,
      maxWidth: _twoColumns ? 760 : 520,
      actions: [
        OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
        FilledButton.icon(onPressed: _submit, icon: const Icon(Icons.save_outlined, size: 18), label: Text(widget.submitLabel)),
      ],
      child: Form(
        key: _formKey,
        child: LayoutBuilder(
          builder: (context, constraints) {
            const gap = 16.0;
            final columns = _twoColumns && constraints.maxWidth >= 520 ? 2 : 1;
            final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: 18,
              children: [for (final f in widget.fields) SizedBox(width: width, child: _field(f))],
            );
          },
        ),
      ),
    );
  }
}
