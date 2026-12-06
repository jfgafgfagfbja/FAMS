import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Khoi tao camera (uu tien camera truoc), xu ly quyen/loi, cho phep doi camera.
/// Dung chung cho tu diem danh, dang ky khuon mat va quet ca lop.
class CameraHandle {
  CameraController? controller;
  List<CameraDescription> cameras = const [];
  String? error;

  // Nho lai lua chon dang dung de mo lai dung camera sau khi app chay nen.
  CameraDescription? _lastDescription;
  ResolutionPreset _lastPreset = ResolutionPreset.medium;
  bool _preferFront = true;
  bool _suspended = false;

  /// Khung xem truoc cua controller hien tai da tung duoc gan vao trang (xem CameraPreviewBox).
  bool previewShown = false;

  bool get isReady => controller?.value.isInitialized ?? false;

  bool get isFront => controller?.description.lensDirection == CameraLensDirection.front;

  Future<void> start({bool preferFront = true, ResolutionPreset preset = ResolutionPreset.medium}) async {
    error = null;
    _preferFront = preferFront;
    _lastPreset = preset;
    try {
      cameras = await availableCameras();
      if (cameras.isEmpty) {
        error = 'Không tìm thấy camera trên thiết bị.';
        return;
      }
      final wanted = preferFront ? CameraLensDirection.front : CameraLensDirection.back;
      final description = cameras.firstWhere((c) => c.lensDirection == wanted, orElse: () => cameras.first);
      await _open(description, preset);
    } on CameraException catch (e) {
      error = _describe(e);
    } catch (e) {
      error = 'Không mở được camera: $e';
    }
  }

  Future<void> _open(CameraDescription description, ResolutionPreset preset) async {
    final old = controller;
    controller = null;
    await old?.dispose();
    final next = CameraController(description, preset, enableAudio: false, imageFormatGroup: ImageFormatGroup.jpeg);
    await next.initialize();
    controller = next;
    previewShown = false;
    _lastDescription = description;
    _lastPreset = preset;
  }

  /// Tra camera lai cho he dieu hanh khi app chay nen (neu khong, luc quay lai khung
  /// xem truoc se dung hinh hoac bao camera dang ban).
  Future<void> suspend() async {
    if (controller == null) return;
    _suspended = true;
    await dispose();
  }

  /// Mo lai dung camera vua dung truoc khi app chay nen.
  Future<void> resume() async {
    if (!_suspended) return;
    _suspended = false;
    error = null;
    try {
      final description = _lastDescription;
      if (description == null) {
        await start(preferFront: _preferFront, preset: _lastPreset);
      } else {
        await _open(description, _lastPreset);
      }
    } on CameraException catch (e) {
      error = _describe(e);
    } catch (e) {
      error = 'Không mở lại được camera: $e';
    }
  }

  Future<void> switchCamera() async {
    final current = controller?.description;
    if (current == null || cameras.length < 2) return;
    final index = cameras.indexOf(current);
    final next = cameras[(index + 1) % cameras.length];
    try {
      await _open(next, controller?.resolutionPreset ?? ResolutionPreset.medium);
    } on CameraException catch (e) {
      error = _describe(e);
    }
  }

  Future<Uint8List> capture() async {
    final file = await controller!.takePicture();
    return file.readAsBytes();
  }

  Future<void> dispose() async {
    final old = controller;
    controller = null;
    await old?.dispose();
  }

  static String _describe(CameraException e) => switch (e.code) {
        'CameraAccessDenied' || 'CameraAccessDeniedWithoutPrompt' || 'CameraAccessRestricted' =>
          'Chưa cấp quyền camera. Hãy cho phép ứng dụng dùng camera trong cài đặt rồi thử lại.',
        'cameraNotFound' || 'cameraNotReadable' => 'Camera đang bận hoặc không khả dụng.',
        _ => 'Lỗi camera: ${e.description ?? e.code}',
      };
}

/// Noi cac man hinh tao camera. Test thay bang camera gia (may chay test khong co camera).
CameraHandle Function() createCameraHandle = CameraHandle.new;

/// Giu camera dung nhip voi vong doi ung dung tren Android va iOS.
///
/// Khi nguoi dung chuyen sang app khac, nhan khoa may hoac nghe dien thoai, he dieu
/// hanh thu hoi camera; neu khong dong roi mo lai thi luc quay lai man hinh se dung
/// hinh (Android) hoac bao camera dang ban (iOS). Tren web trinh duyet tu lo nen bo qua.
///
/// Dung: `class _XState extends State<X> with WidgetsBindingObserver, CameraLifecycleMixin`
/// va khai bao `CameraHandle get camera => _camera;`.
mixin CameraLifecycleMixin<T extends StatefulWidget> on State<T>, WidgetsBindingObserver {
  CameraHandle get camera;

  /// Goi lai sau khi camera da mo lai xong - de lop con chay tiep viec dang do.
  void onCameraResumed() {}

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (kIsWeb) return;
    switch (state) {
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        camera.suspend().then((_) {
          if (mounted) setState(() {});
        });
      case AppLifecycleState.resumed:
        camera.resume().then((_) {
          if (!mounted) return;
          setState(() {});
          onCameraResumed();
        });
    }
  }
}

/// Khung xem truoc camera co ti le dung, co huong dan dat mat.
///
/// Web: trinh duyet tu DUNG the <video> khi no bi go khoi trang (thay khung camera bang anh vua
/// chup, hien ket qua...). Gan lai thi khung dung hinh, "Chụp lại" chup lai dung khung do - phai
/// thoat ra vao lai moi chup duoc. Nen moi lan khung duoc gan LAI thi cho video chay tiep.
class CameraPreviewBox extends StatefulWidget {
  const CameraPreviewBox({super.key, required this.handle, this.showFaceGuide = true, this.overlay});

  final CameraHandle handle;
  final bool showFaceGuide;
  final Widget? overlay;

  @override
  State<CameraPreviewBox> createState() => _CameraPreviewBoxState();
}

class _CameraPreviewBoxState extends State<CameraPreviewBox> {
  CameraController? _seen;

  @override
  void initState() {
    super.initState();
    _checkPlaying();
  }

  @override
  void didUpdateWidget(covariant CameraPreviewBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    _checkPlaying();
  }

  void _checkPlaying() {
    final handle = widget.handle;
    final controller = handle.controller;
    if (!kIsWeb || controller == null || !controller.value.isInitialized || identical(controller, _seen)) return;
    _seen = controller;
    if (!handle.previewShown) {
      handle.previewShown = true; // lan gan dau: camera_web da cho video chay san
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _resume(controller));
  }

  /// resumePreview cua camera bo qua neu chua tung pause, nen pause roi resume: camera_web goi
  /// video.pause() roi video.play() tren the <video> vua duoc gan lai. Cho mot chut: trinh duyet
  /// dung video SAU khi the bi go khoi trang, goi play() ngay thi bi dung lai lien sau do.
  Future<void> _resume(CameraController controller) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted || !identical(widget.handle.controller, controller)) return;
    try {
      await controller.pausePreview();
      await controller.resumePreview();
    } on CameraException {
      // Camera vua bi dong/doi: lan gan sau se xu ly.
    }
  }

  @override
  Widget build(BuildContext context) {
    final handle = widget.handle;
    final controller = handle.controller;
    if (handle.error != null) {
      return _Placeholder(icon: Icons.videocam_off_outlined, text: handle.error!);
    }
    if (controller == null || !controller.value.isInitialized) {
      return const _Placeholder(icon: Icons.videocam_outlined, text: 'Đang mở camera…', loading: true);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: CameraPreview(
        controller,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (widget.showFaceGuide)
              Center(
                child: FractionallySizedBox(
                  widthFactor: 0.55,
                  heightFactor: 0.7,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white.withValues(alpha: 0.8), width: 2),
                      borderRadius: const BorderRadius.all(Radius.elliptical(200, 260)),
                    ),
                  ),
                ),
              ),
            ?widget.overlay,
          ],
        ),
      ),
    );
  }
}

/// Khung camera voi anh vua chup phu len tren. Camera KHONG bao gio bi go khoi trang khi hien
/// anh, nen bo anh di la camera dang chay san de chup lai ngay (xem CameraPreviewBox).
class CameraShotBox extends StatelessWidget {
  const CameraShotBox({super.key, required this.handle, required this.shot});

  final CameraHandle handle;

  /// Anh vua chup, null: dang xem camera.
  final Uint8List? shot;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        CameraPreviewBox(handle: handle),
        if (shot != null)
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: ColoredBox(
                color: Colors.black,
                child: Transform.flip(flipX: handle.isFront && !kIsWeb, child: Image.memory(shot!, fit: BoxFit.cover)),
              ),
            ),
          ),
      ],
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.icon, required this.text, this.loading = false});

  final IconData icon;
  final String text;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 3 / 4,
      child: Container(
        decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(14)),
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (loading) const CircularProgressIndicator(color: Colors.white) else Icon(icon, color: Colors.white70, size: 40),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
          ],
        ),
      ),
    );
  }
}
