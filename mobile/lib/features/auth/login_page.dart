import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/auth_controller.dart';
import '../../core/config.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// Mot anh trong khung trinh chieu o trang dang nhap.
class LoginSlide {
  const LoginSlide(this.asset, {this.fit = BoxFit.cover, this.label = 'Ảnh Trường Đại học Kiến trúc Đà Nẵng'});

  final String asset;
  final BoxFit fit;
  final String label;
}

/// Anh truong chay o trang dang nhap. Them anh: chep vao assets/login/ roi them vao day.
const loginSlides = <LoginSlide>[
  LoginSlide('assets/login/truong-1.jpg', label: 'Toà nhà chính Trường Đại học Kiến trúc Đà Nẵng'),
  // Hinh ve tay co nen trang: dung contain de khong cat mat hai dau toa nha.
  LoginSlide('assets/login/ve-truong.png', fit: BoxFit.contain, label: 'Hình vẽ khuôn viên trường'),
];

/// Trang dang nhap, bo cuc theo trang dang nhap cong thong tin sinh vien cua truong:
/// dai tieu de xanh co logo, anh truong trinh chieu ben trai, khung dang nhap ben phai.
/// Man hinh hep: anh len tren, khung dang nhap xuong duoi.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  /// Rong tu muc nay tro len thi xep anh va khung dang nhap thanh hai cot.
  static const wideBreakpoint = 900.0;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await context.read<AuthController>().login(_email.text.trim(), _password.text);
    } on ApiException catch (e) {
      setState(() => _error = switch (e.statusCode) {
            401 => 'Sai email hoặc mật khẩu.',
            429 => 'Đăng nhập sai quá nhiều lần. Vui lòng thử lại sau ít phút.',
            _ => e.message,
          });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _configureServer() async {
    final api = context.read<ApiClient>();
    final value = await promptText(
      context,
      title: 'Địa chỉ máy chủ',
      label: 'VD: http://192.168.1.10:8000 (để trống = mặc định)',
      initialValue: api.baseUrl,
      maxLines: 1,
      confirmLabel: 'Lưu',
    );
    if (value == null) return;
    await api.setServerUrl(value == AppConfig.defaultBaseUrl() ? null : value);
    if (mounted) showSnack(context, 'Đã đặt máy chủ: ${api.baseUrl}');
  }

  @override
  Widget build(BuildContext context) {
    final notice = context.watch<AuthController>().notice;
    // Anh truong va mau nhan dien can nen sang: trang nay luon dung giao dien sang.
    return Theme(
      data: AppTheme.light(),
      child: Scaffold(
        backgroundColor: Colors.white,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= LoginPage.wideBreakpoint;
            final card = _LoginCard(
              formKey: _formKey,
              email: _email,
              password: _password,
              obscure: _obscure,
              loading: _loading,
              error: _error,
              notice: notice,
              onToggleObscure: () => setState(() => _obscure = !_obscure),
              onSubmit: _submit,
              onConfigureServer: _configureServer,
            );
            final content = wide
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(8, 24, 28, 24),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Expanded(child: _CampusCarousel(slides: loginSlides, compact: false)),
                        const SizedBox(width: 20),
                        SizedBox(width: 380, child: card),
                      ],
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 560),
                          child: const _CampusCarousel(slides: loginSlides, compact: true),
                        ),
                        const SizedBox(height: 16),
                        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: card),
                      ],
                    ),
                  );
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(children: [_SchoolHeader(compact: !wide), content]),
                    const _Footer(),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Dai tieu de xanh: logo va ten truong.
class _SchoolHeader extends StatelessWidget {
  const _SchoolHeader({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: compact ? 12 : 18),
      decoration: const BoxDecoration(
        gradient: LinearGradient(colors: [AppColors.schoolBlue, AppColors.schoolBlueDark]),
        boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 2))],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Image.asset(
            'assets/login/dau-logo.png',
            height: compact ? 44 : 68,
            semanticLabel: 'Logo Trường Đại học Kiến trúc Đà Nẵng',
          ),
          SizedBox(width: compact ? 10 : 16),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'TRƯỜNG ĐẠI HỌC KIẾN TRÚC ĐÀ NẴNG',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: compact ? 15 : 27,
                    fontWeight: FontWeight.w900,
                    letterSpacing: compact ? 0.2 : 0.6,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'DA NANG ARCHITECTURE UNIVERSITY',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.92),
                    fontSize: compact ? 10.5 : 16,
                    letterSpacing: compact ? 0.6 : 1.2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Anh truong tu chuyen sau moi 5 giay, co mui ten hai ben va cham chi vi tri.
class _CampusCarousel extends StatefulWidget {
  const _CampusCarousel({required this.slides, required this.compact});

  final List<LoginSlide> slides;
  final bool compact;

  @override
  State<_CampusCarousel> createState() => _CampusCarouselState();
}

class _CampusCarouselState extends State<_CampusCarousel> {
  static const _interval = Duration(seconds: 5);
  final _controller = PageController();
  Timer? _timer;
  int _index = 0;

  bool get _many => widget.slides.length > 1;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    if (_many) _timer = Timer.periodic(_interval, (_) => _go(1));
  }

  void _go(int step) {
    if (!_controller.hasClients) return;
    final count = widget.slides.length;
    _controller.animateToPage(
      (_index + step + count) % count,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeInOut,
    );
  }

  /// Bam mui ten thi chuyen ngay va dem lai 5 giay, de anh khong nhay tiep ngay sau do.
  void _step(int step) {
    _go(step);
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Widget _arrow(IconData icon, String tooltip, int step) {
    if (widget.compact) {
      return Material(
        color: Colors.white.withValues(alpha: 0.85),
        shape: const CircleBorder(),
        child: IconButton(
          tooltip: tooltip,
          visualDensity: VisualDensity.compact,
          onPressed: () => _step(step),
          icon: Icon(icon, size: 20, color: Colors.black87),
        ),
      );
    }
    return IconButton(
      tooltip: tooltip,
      iconSize: 40,
      onPressed: () => _step(step),
      icon: Icon(icon, color: Colors.black87),
    );
  }

  @override
  Widget build(BuildContext context) {
    final photo = ClipRRect(
      borderRadius: BorderRadius.circular(widget.compact ? 10 : 6),
      child: AspectRatio(
        aspectRatio: 3 / 2,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Colors.white),
            PageView.builder(
              controller: _controller,
              itemCount: widget.slides.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (context, i) {
                final slide = widget.slides[i];
                return Image.asset(
                  slide.asset,
                  fit: slide.fit,
                  semanticLabel: slide.label,
                  errorBuilder: (context, error, stack) => const _SlidePlaceholder(),
                );
              },
            ),
            if (_many)
              Positioned(
                left: 0,
                right: 0,
                bottom: 10,
                child: _Dots(count: widget.slides.length, index: _index),
              ),
            if (widget.compact && _many) ...[
              Positioned(left: 6, top: 0, bottom: 0, child: Center(child: _arrow(Icons.chevron_left, 'Ảnh trước', -1))),
              Positioned(right: 6, top: 0, bottom: 0, child: Center(child: _arrow(Icons.chevron_right, 'Ảnh tiếp theo', 1))),
            ],
          ],
        ),
      ),
    );
    if (widget.compact || !_many) return photo;
    return Row(
      children: [
        _arrow(Icons.arrow_back_ios_new_rounded, 'Ảnh trước', -1),
        Expanded(
          child: Center(
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 960), child: photo),
          ),
        ),
        _arrow(Icons.arrow_forward_ios_rounded, 'Ảnh tiếp theo', 1),
      ],
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Ảnh ${index + 1} trên $count',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == index ? 22 : 8,
              height: 8,
              decoration: BoxDecoration(
                color: i == index ? Colors.white : Colors.white.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(4),
                boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 3)],
              ),
            ),
        ],
      ),
    );
  }
}

class _SlidePlaceholder extends StatelessWidget {
  const _SlidePlaceholder();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [Color(0xFFE3F0FF), Color(0xFFF7FBFF)]),
      ),
      child: Center(child: Icon(Icons.apartment_rounded, size: 72, color: AppColors.loginFieldBorder)),
    );
  }
}

/// Khung dang nhap: nen sang chuyen mau nhe, vien trang day va do bong nhu cong cua truong.
class _LoginCard extends StatelessWidget {
  const _LoginCard({
    required this.formKey,
    required this.email,
    required this.password,
    required this.obscure,
    required this.loading,
    required this.error,
    required this.notice,
    required this.onToggleObscure,
    required this.onSubmit,
    required this.onConfigureServer,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController email;
  final TextEditingController password;
  final bool obscure;
  final bool loading;
  final String? error;
  final String? notice;
  final VoidCallback onToggleObscure;
  final VoidCallback onSubmit;
  final VoidCallback onConfigureServer;

  InputDecoration _field(String hint, IconData icon, {Widget? suffix}) {
    OutlineInputBorder border(Color color, [double width = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(color: color, width: width),
        );
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontStyle: FontStyle.italic, color: AppColors.muted),
      prefixIcon: Icon(icon, color: AppColors.muted),
      suffixIcon: suffix,
      filled: true,
      fillColor: Colors.white,
      isDense: false,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      border: border(AppColors.loginFieldBorder),
      enabledBorder: border(AppColors.loginFieldBorder),
      focusedBorder: border(AppColors.schoolBlue, 1.6),
      errorBorder: border(AppColors.danger),
      focusedErrorBorder: border(AppColors.danger, 1.6),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white, width: 6),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE2EFFF), Color(0xFFF6FAFF), Color(0xFFFDEEF2)],
        ),
        boxShadow: const [BoxShadow(color: Color(0x2E0B3D7A), blurRadius: 28, offset: Offset(0, 10))],
      ),
      padding: const EdgeInsets.fromLTRB(22, 6, 22, 22),
      child: Form(
        key: formKey,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: IconButton(
                  tooltip: 'Cấu hình máy chủ',
                  visualDensity: VisualDensity.compact,
                  onPressed: onConfigureServer,
                  icon: const Icon(Icons.settings_ethernet, size: 20, color: AppColors.muted),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: AppColors.brand, borderRadius: BorderRadius.circular(8)),
                    child: const Text('FA', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
                  ),
                  const SizedBox(width: 10),
                  const Text('FAMS', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.brand)),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'HỆ THỐNG ĐIỂM DANH\nBẰNG KHUÔN MẶT',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.loginTitle,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  height: 1.3,
                  letterSpacing: 0.3,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'ĐĂNG NHẬP HỆ THỐNG',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.loginHeading, fontSize: 17, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 18),
              if (notice != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.tileAmberBackground,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(notice!, style: const TextStyle(color: AppColors.warning)),
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email, AutofillHints.username],
                textInputAction: TextInputAction.next,
                decoration: _field('Nhập email', Icons.alternate_email),
                validator: (v) => (v == null || !v.contains('@')) ? 'Nhập email hợp lệ' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: password,
                obscureText: obscure,
                autofillHints: const [AutofillHints.password],
                onFieldSubmitted: (_) => onSubmit(),
                decoration: _field(
                  'Nhập mật khẩu',
                  Icons.lock_outline,
                  suffix: IconButton(
                    tooltip: obscure ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                    onPressed: onToggleObscure,
                    icon: Icon(obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  ),
                ),
                validator: (v) => (v == null || v.isEmpty) ? 'Vui lòng nhập mật khẩu' : null,
              ),
              if (error != null) ...[
                const SizedBox(height: 12),
                Text(error!, style: const TextStyle(color: AppColors.danger)),
              ],
              const SizedBox(height: 20),
              SizedBox(
                height: 50,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.loginButton,
                    foregroundColor: Colors.white,
                    elevation: 3,
                    shadowColor: const Color(0x66D94400),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    // Ke thua tu theme de giu dung ho phong chu (TextStyle tron se mat phong).
                    textStyle: Theme.of(context)
                        .textTheme
                        .labelLarge
                        ?.copyWith(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: 1),
                  ),
                  onPressed: loading ? null : onSubmit,
                  child: loading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                        )
                      : const Text('ĐĂNG NHẬP'),
                ),
              ),
              const SizedBox(height: 6),
              Center(
                child: TextButton(
                  onPressed: () => context.go('/forgot-password'),
                  child: const Text('Quên mật khẩu?'),
                ),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(color: AppColors.loginTeal, borderRadius: BorderRadius.circular(4)),
                  child: const Text(
                    'Sinh viên · Giảng viên · Phụ huynh · Cán bộ',
                    style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Một trang đăng nhập cho mọi vai trò. Dùng email và mật khẩu được nhà trường cấp.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.35),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
      child: Text(
        '© ${DateTime.now().year} Trường Đại học Kiến trúc Đà Nẵng · FAMS – Hệ thống điểm danh bằng khuôn mặt',
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
      ),
    );
  }
}
