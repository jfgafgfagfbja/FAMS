import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/page_reload_stub.dart' if (dart.library.js_interop) '../core/page_reload_web.dart';

/// Dau hieu cua ban web dang nam tren may chu, null neu khong biet.
typedef BuildTagFetcher = Future<String?> Function();

final _probe = Dio();

/// ETag (hoac Last-Modified) cua main.dart.js: may chu cap ETag theo thoi gian sua va kich
/// thuoc tep, nen moi lan chep ban build moi len la doi. Tham so `t` de trinh duyet khong
/// tra ket qua cu tu bo nho dem.
Future<String?> fetchWebBuildTag() async {
  final url = Uri.base.resolve('main.dart.js').replace(queryParameters: {'t': '${DateTime.now().millisecondsSinceEpoch}'});
  final response = await _probe.headUri<void>(url);
  return response.headers.value('etag') ?? response.headers.value('last-modified');
}

/// Bao "Da co ban moi" khi may chu da co ban web moi hon ban dang chay trong tab.
///
/// Flutter web la ung dung mot trang: tab da mo chay mai ban cu cho toi khi trinh duyet tai
/// lai trang (keo xuong lam moi chi nap lai du lieu). Kiem tra khi nguoi dung quay lai tab va
/// dinh ky; khong tu tai lai vi co the dang quet diem danh bang camera.
class UpdateNotice extends StatefulWidget {
  const UpdateNotice({
    super.key,
    required this.child,
    this.enabled = kIsWeb,
    this.fetchTag = fetchWebBuildTag,
    this.reload = reloadPage,
    this.interval = const Duration(minutes: 5),
  });

  final Widget child;
  final bool enabled;
  final BuildTagFetcher fetchTag;
  final VoidCallback reload;
  final Duration interval;

  @override
  State<UpdateNotice> createState() => _UpdateNoticeState();
}

class _UpdateNoticeState extends State<UpdateNotice> {
  String? _loadedTag;
  bool _available = false;
  bool _dismissed = false;
  bool _checking = false;
  Timer? _timer;
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    if (!widget.enabled) return;
    _check();
    _timer = Timer.periodic(widget.interval, (_) => _check());
    _lifecycle = AppLifecycleListener(onResume: _onResume);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }

  void _onResume() {
    // Da bam "De sau" thi nhac lai khi nguoi dung quay lai tab.
    if (_available) {
      setState(() => _dismissed = false);
    } else {
      _check();
    }
  }

  Future<void> _check() async {
    if (_available || _checking) return;
    _checking = true;
    try {
      final tag = await widget.fetchTag();
      if (!mounted || tag == null) return;
      // Lan doc dau tien la ban dang chay trong tab.
      if (_loadedTag == null) {
        _loadedTag = tag;
      } else if (tag != _loadedTag) {
        _timer?.cancel();
        setState(() => _available = true);
      }
    } catch (_) {
      // Mat mang hoac may chu dang khoi dong lai: thu lai lan sau.
    } finally {
      _checking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_available || _dismissed) return widget.child;
    final scheme = Theme.of(context).colorScheme;
    final action = TextButton.styleFrom(foregroundColor: scheme.inversePrimary);
    return Column(
      children: [
        Material(
          color: scheme.inverseSurface,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
              child: Row(
                children: [
                  Icon(Icons.system_update_alt, color: scheme.onInverseSurface),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Đã có bản mới của FAMS. Tải lại trang để dùng bản mới.',
                      style: TextStyle(color: scheme.onInverseSurface),
                    ),
                  ),
                  TextButton(style: action, onPressed: () => setState(() => _dismissed = true), child: const Text('Để sau')),
                  TextButton(style: action, onPressed: widget.reload, child: const Text('Tải lại')),
                ],
              ),
            ),
          ),
        ),
        Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, child: widget.child)),
      ],
    );
  }
}
