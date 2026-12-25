import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../constants/company_info.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';

const _bg = Color(0xFFEEF6F1);
const _brand = Color(0xFF0A6847);
const _ink = Color(0xFF0C1E16);
const _error = Color(0xFFC62828);

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _userIdCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  bool _success = false;
  String? _errorText;
  Offset _parallax = Offset.zero;

  late final AnimationController _entrance = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1800));
  late final AnimationController _ambient =
      AnimationController(vsync: this, duration: const Duration(seconds: 12));
  late final AnimationController _shake = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 450));

  late final Animation<double> _cardFade = CurvedAnimation(
      parent: _entrance,
      curve: const Interval(0.25, 0.75, curve: Curves.easeOutCubic));
  late final Animation<Offset> _cardSlide =
      Tween(begin: const Offset(0, 0.08), end: Offset.zero).animate(
          CurvedAnimation(
              parent: _entrance,
              curve: const Interval(0.25, 0.80, curve: Curves.easeOutCubic)));
  late final Animation<double> _copyFade = CurvedAnimation(
      parent: _entrance,
      curve: const Interval(0.45, 0.90, curve: Curves.easeOut));
  late final Animation<Offset> _copySlide =
      Tween(begin: const Offset(0, 0.35), end: Offset.zero).animate(
          CurvedAnimation(
              parent: _entrance,
              curve: const Interval(0.45, 0.90, curve: Curves.easeOutCubic)));
  late final Animation<double> _shakeX = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0, end: -10), weight: 1),
    TweenSequenceItem(tween: Tween(begin: -10, end: 10), weight: 2),
    TweenSequenceItem(tween: Tween(begin: 10, end: -8), weight: 2),
    TweenSequenceItem(tween: Tween(begin: -8, end: 8), weight: 2),
    TweenSequenceItem(tween: Tween(begin: 8, end: 0), weight: 1),
  ]).animate(CurvedAnimation(parent: _shake, curve: Curves.easeInOut));

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (reduceMotion(context)) {
      _entrance.value = 1;
    } else {
      _entrance.forward();
      _ambient.repeat();
    }
  }

  @override
  void dispose() {
    _entrance.dispose();
    _ambient.dispose();
    _shake.dispose();
    _userIdCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  void _nudge() {
    if (!reduceMotion(context)) _shake.forward(from: 0);
  }

  Future<void> _login() async {
    if (_loading) return;
    if (!_formKey.currentState!.validate()) {
      _nudge();
      return;
    }
    setState(() {
      _loading = true;
      _errorText = null;
    });
    final res = await context
        .read<AuthService>()
        .login(_userIdCtrl.text.trim(), _passCtrl.text.trim());
    if (!mounted) return;
    final ok = res['success'] == true;
    setState(() {
      _loading = false;
      _success = ok;
      if (!ok) {
        _errorText = res['message']?.toString() ?? 'Sign in failed. Try again.';
      }
    });
    if (!ok) _nudge();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 900;
    return Scaffold(
      backgroundColor: _bg,
      body: wide
          ? Row(children: [
              Expanded(flex: 52, child: _hero(wide: true)),
              Expanded(flex: 48, child: _formSide(wide: true)),
            ])
          : SingleChildScrollView(
              child: Column(children: [
                SizedBox(
                    height: 340,
                    width: double.infinity,
                    child: _hero(wide: false)),
                SizedBox(
                    height: math.max(560, size.height - 340),
                    width: double.infinity,
                    child: _formSide(wide: false)),
              ]),
            ),
    );
  }

  // ───────────────────────── Left: brand hero ─────────────────────────

  Widget _hero({required bool wide}) {
    return LayoutBuilder(builder: (context, c) {
      return MouseRegion(
        onHover: (e) {
          if (!wide || reduceMotion(context)) return;
          setState(() => _parallax = Offset(
                (e.localPosition.dx / c.maxWidth - 0.5) * 18,
                (e.localPosition.dy / c.maxHeight - 0.5) * 18,
              ));
        },
        onExit: (_) => setState(() => _parallax = Offset.zero),
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF042D1B), Color(0xFF063B23), Color(0xFF022113)],
            ),
          ),
          child: Stack(fit: StackFit.expand, children: [
            RepaintBoundary(
              child: AnimatedBuilder(
                animation: _ambient,
                builder: (_, __) => CustomPaint(
                    painter: _HeroBackgroundPainter(progress: _ambient.value)),
              ),
            ),
            // Soft glow behind the logo
            Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                transform: Matrix4.translationValues(
                    _parallax.dx * -0.5, _parallax.dy * -0.5, 0),
                width: wide ? 360 : 220,
                height: wide ? 360 : 220,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [
                    const Color(0xFF14C968).withValues(alpha: 0.16),
                    Colors.transparent,
                  ]),
                ),
              ),
            ),
            SafeArea(
              bottom: false,
              child: Padding(
                padding: EdgeInsets.symmetric(
                    horizontal: wide ? 56 : 28, vertical: wide ? 48 : 20),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: wide
                      ? CrossAxisAlignment.start
                      : CrossAxisAlignment.center,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOut,
                      transform: Matrix4.translationValues(
                          _parallax.dx, _parallax.dy, 0),
                      child: SizedBox(
                        width: wide ? 300 : 180,
                        height: wide ? 240 : 144,
                        child: AnimatedBuilder(
                          animation: _entrance,
                          builder: (_, __) => CustomPaint(
                              painter:
                                  _MsmLogoPainter(progress: _entrance.value)),
                        ),
                      ),
                    ),
                    SizedBox(height: wide ? 28 : 12),
                    FadeTransition(
                      opacity: _copyFade,
                      child: SlideTransition(
                        position: _copySlide,
                        child: Column(
                          crossAxisAlignment: wide
                              ? CrossAxisAlignment.start
                              : CrossAxisAlignment.center,
                          children: [
                            Text(CompanyInfo.name,
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: wide ? 44 : 30,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.4,
                                    height: 1.1)),
                            const SizedBox(height: 8),
                            Text(CompanyInfo.tagline,
                                textAlign:
                                    wide ? TextAlign.start : TextAlign.center,
                                style: TextStyle(
                                    color: const Color(0xFFCDE7D7),
                                    fontSize: wide ? 17 : 14,
                                    letterSpacing: 0.3)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ]),
        ),
      );
    });
  }

  // ───────────────────────── Right: sign-in card ─────────────────────────

  Widget _formSide({required bool wide}) {
    return Container(
      color: _bg,
      child: Stack(children: [
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: wide ? 155 : 110,
          child: ExcludeSemantics(
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: Listenable.merge([_entrance, _ambient]),
                builder: (_, __) => CustomPaint(
                  painter: _FooterSkylinePainter(
                      entrance: _entrance.value, ambient: _ambient.value),
                ),
              ),
            ),
          ),
        ),
        Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: FadeTransition(
              opacity: _cardFade,
              child: SlideTransition(
                position: _cardSlide,
                child: AnimatedBuilder(
                  animation: _shakeX,
                  builder: (_, child) => Transform.translate(
                      offset: Offset(_shakeX.value, 0), child: child),
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 420),
                    padding: EdgeInsets.all(wide ? 32 : 24),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.88),
                      borderRadius: BorderRadius.circular(20),
                      border:
                          Border.all(color: _brand.withValues(alpha: 0.10)),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF063B23)
                              .withValues(alpha: 0.08),
                          blurRadius: 32,
                          offset: const Offset(0, 14),
                        ),
                      ],
                    ),
                    child: _form(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _form() {
    return AutofillGroup(
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Sign in',
                style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                    letterSpacing: -0.5)),
            const SizedBox(height: 6),
            const Text('Use the user ID your administrator gave you.',
                style: TextStyle(fontSize: 14.5, color: Color(0xFF4B6358))),
            const SizedBox(height: 28),
            const _FieldLabel('User ID'),
            const SizedBox(height: 8),
            TextFormField(
              controller: _userIdCtrl,
              autofillHints: const [AutofillHints.username],
              textInputAction: TextInputAction.next,
              autocorrect: false,
              style: const TextStyle(fontSize: 15, color: _ink),
              decoration: _decoration(
                  hint: 'Enter your user ID',
                  icon: Icons.person_outline_rounded),
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? 'Enter your user ID' : null,
            ),
            const SizedBox(height: 18),
            const _FieldLabel('Password'),
            const SizedBox(height: 8),
            TextFormField(
              controller: _passCtrl,
              obscureText: _obscure,
              autofillHints: const [AutofillHints.password],
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _login(),
              style: const TextStyle(fontSize: 15, color: _ink),
              decoration: _decoration(
                hint: 'Enter your password',
                icon: Icons.lock_outline_rounded,
                suffix: IconButton(
                  tooltip: _obscure ? 'Show password' : 'Hide password',
                  icon: Icon(
                      _obscure
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: const Color(0xFF5D7369),
                      size: 20),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              validator: (v) =>
                  (v ?? '').isEmpty ? 'Enter your password' : null,
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              alignment: Alignment.topCenter,
              child: _errorText == null
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Semantics(
                        liveRegion: true,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.error_outline_rounded,
                                size: 18, color: _error),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(_errorText!,
                                  style: const TextStyle(
                                      color: _error,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500)),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
            const SizedBox(height: 24),
            _SignInButton(
              loading: _loading,
              success: _success,
              onPressed: _loading ? null : _login,
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _decoration(
      {required String hint, required IconData icon, Widget? suffix}) {
    OutlineInputBorder border(Color c, double w) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: c, width: w));
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF94A89F)),
      prefixIcon: Icon(icon, size: 20),
      prefixIconColor: WidgetStateColor.resolveWith((s) =>
          s.contains(WidgetState.error)
              ? _error
              : s.contains(WidgetState.focused)
                  ? _brand
                  : const Color(0xFF5D7369)),
      suffixIcon: suffix,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      errorStyle: const TextStyle(fontSize: 12.5, color: _error),
      enabledBorder: border(const Color(0xFFB8C9C1), 1.2),
      focusedBorder: border(_brand, 1.8),
      errorBorder: border(_error, 1.2),
      focusedErrorBorder: border(_error, 1.8),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) => Text(text,
      style: const TextStyle(
          fontSize: 13.5, fontWeight: FontWeight.w600, color: Color(0xFF1F352B)));
}

class _SignInButton extends StatefulWidget {
  final bool loading;
  final bool success;
  final VoidCallback? onPressed;
  const _SignInButton(
      {required this.loading, required this.success, required this.onPressed});

  @override
  State<_SignInButton> createState() => _SignInButtonState();
}

class _SignInButtonState extends State<_SignInButton>
    with SingleTickerProviderStateMixin {
  bool _hover = false;
  late final AnimationController _shine = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 850));

  @override
  void dispose() {
    _shine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bg = widget.success
        ? const Color(0xFF14B866)
        : (_hover ? const Color(0xFF08563A) : _brand);
    return MouseRegion(
      onEnter: (_) {
        setState(() => _hover = true);
        if (!reduceMotion(context)) _shine.forward(from: 0);
      },
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 50,
        width: double.infinity,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          boxShadow: [
            BoxShadow(
              color: _brand.withValues(alpha: _hover ? 0.36 : 0.22),
              blurRadius: _hover ? 16 : 10,
              offset: Offset(0, _hover ? 6 : 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Stack(children: [
            AnimatedBuilder(
              animation: _shine,
              builder: (_, __) {
                final v = _shine.value;
                if (v == 0 || v == 1) return const SizedBox.shrink();
                return Align(
                  alignment: Alignment(-1.6 + v * 3.2, 0),
                  child: Transform.rotate(
                    angle: 0.35,
                    child: Container(
                        width: 60,
                        height: 120,
                        color: Colors.white.withValues(alpha: 0.16)),
                  ),
                );
              },
            ),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: widget.onPressed,
                child: Center(
                  child: widget.loading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                              strokeWidth: 2.5, color: Colors.white))
                      : Row(mainAxisSize: MainAxisSize.min, children: [
                          if (widget.success) ...[
                            const Icon(Icons.check_circle_outline,
                                color: Colors.white, size: 20),
                            const SizedBox(width: 8),
                          ],
                          Text(widget.success ? 'Signed in' : 'Sign in',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.3)),
                        ]),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

// ───────────────────────── Painters ─────────────────────────

/// MSM & CO towers and the white upward arrow, built up on entrance.
class _MsmLogoPainter extends CustomPainter {
  final double progress;
  _MsmLogoPainter({required this.progress});

  double _interval(double start, double end) {
    final t = ((progress - start) / (end - start)).clamp(0.0, 1.0);
    return Curves.easeOutCubic.transform(t);
  }

  void _tower(Canvas canvas,
      {required double left,
      required double right,
      required double topLeftY,
      required double topRightY,
      required double bottomY,
      required double t,
      required Paint paint}) {
    if (t <= 0) return;
    // Grow upward from the base
    final tl = bottomY - (bottomY - topLeftY) * t;
    final tr = bottomY - (bottomY - topRightY) * t;
    final path = Path()
      ..moveTo(left, bottomY)
      ..lineTo(left, tl)
      ..lineTo(right, tr)
      ..lineTo(right, bottomY)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final dark = Paint()..color = const Color(0xFF0A8F55);
    final bright = Paint()..color = const Color(0xFF14C968);

    _tower(canvas,
        left: w * 0.02,
        right: w * 0.14,
        topLeftY: h * 0.46,
        topRightY: h * 0.40,
        bottomY: h * 0.88,
        t: _interval(0.05, 0.45),
        paint: bright);
    _tower(canvas,
        left: w * 0.15,
        right: w * 0.29,
        topLeftY: h * 0.26,
        topRightY: h * 0.17,
        bottomY: h * 0.85,
        t: _interval(0.14, 0.55),
        paint: dark);
    _tower(canvas,
        left: w * 0.60,
        right: w * 0.72,
        topLeftY: h * 0.42,
        topRightY: h * 0.48,
        bottomY: h * 0.77,
        t: _interval(0.20, 0.60),
        paint: dark);
    _tower(canvas,
        left: w * 0.46,
        right: w * 0.62,
        topLeftY: h * 0.24,
        topRightY: h * 0.33,
        bottomY: h * 0.79,
        t: _interval(0.16, 0.58),
        paint: bright);

    // White upward arrow pillar rising into place
    final tArrow = _interval(0.24, 0.72);
    canvas.save();
    canvas.translate(0, (1 - tArrow) * h * 0.35);
    final arrow = Path()
      ..moveTo(w * 0.31, h * 0.84)
      ..lineTo(w * 0.31, h * 0.16)
      ..lineTo(w * 0.41, h * 0.05)
      ..lineTo(w * 0.52, h * 0.16)
      ..lineTo(w * 0.47, h * 0.20)
      ..lineTo(w * 0.47, h * 0.79)
      ..close();
    canvas.drawPath(
        arrow, Paint()..color = Colors.white.withValues(alpha: tArrow));
    canvas.restore();

    // Emerald swoosh under the towers, drawn left to right
    final tSwoosh = _interval(0.35, 0.88);
    if (tSwoosh > 0) {
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, w * tSwoosh, h));
      final swoosh = Path()
        ..moveTo(0, h * 0.90)
        ..quadraticBezierTo(w * 0.40, h * 1.02, w * 0.98, h * 0.70)
        ..quadraticBezierTo(w * 0.46, h * 0.92, 0, h * 0.84)
        ..close();
      canvas.drawPath(
        swoosh,
        Paint()
          ..shader = const LinearGradient(
            colors: [Color(0xFF0A8F55), Color(0xFF14C968)],
          ).createShader(Rect.fromLTWH(0, h * 0.7, w, h * 0.3)),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_MsmLogoPainter old) => old.progress != progress;
}

/// Faint blueprint grid with slow-drifting particles.
class _HeroBackgroundPainter extends CustomPainter {
  final double progress;
  _HeroBackgroundPainter({required this.progress});

  static final _particles = List.generate(28, (i) {
    final r = math.Random(i * 7919 + 13);
    return (
      x: r.nextDouble(),
      y: r.nextDouble(),
      size: 1.2 + r.nextDouble() * 2.2,
      speed: 0.4 + r.nextDouble() * 0.9,
      phase: r.nextDouble(),
    );
  });

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = Colors.white.withValues(alpha: 0.035)
      ..strokeWidth = 1;
    const step = 48.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    for (final p in _particles) {
      // Drift upward and wrap around
      final t = (p.phase + progress * p.speed) % 1.0;
      final y = (p.y - t) % 1.0 * size.height;
      final x = p.x * size.width +
          math.sin((t + p.phase) * 2 * math.pi) * 10;
      final fade = math.sin(t * math.pi); // in and out across the trip
      canvas.drawCircle(
        Offset(x, y),
        p.size,
        Paint()
          ..color = const Color(0xFF14C968).withValues(alpha: 0.10 + 0.35 * fade),
      );
    }
  }

  @override
  bool shouldRepaint(_HeroBackgroundPainter old) => old.progress != progress;
}

/// City skyline along the bottom of the form side. Buildings rise in on
/// entrance; a few windows glow on and off slowly.
class _FooterSkylinePainter extends CustomPainter {
  final double entrance;
  final double ambient;
  _FooterSkylinePainter({required this.entrance, required this.ambient});

  // (left, width, height) as fractions of the area
  static const _back = [
    (0.00, 0.08, 0.45), (0.07, 0.06, 0.62), (0.15, 0.09, 0.38),
    (0.25, 0.05, 0.70), (0.33, 0.08, 0.50), (0.44, 0.06, 0.80),
    (0.52, 0.09, 0.42), (0.63, 0.05, 0.66), (0.70, 0.08, 0.48),
    (0.80, 0.06, 0.74), (0.88, 0.07, 0.40), (0.95, 0.05, 0.58),
  ];
  static const _front = [
    (0.03, 0.07, 0.32), (0.11, 0.05, 0.48), (0.20, 0.08, 0.28),
    (0.29, 0.06, 0.54), (0.38, 0.07, 0.34), (0.48, 0.05, 0.60),
    (0.56, 0.08, 0.30), (0.66, 0.06, 0.46), (0.75, 0.07, 0.36),
    (0.84, 0.05, 0.52), (0.91, 0.08, 0.30),
  ];

  double _rise(double start) {
    final t = ((entrance - start) / 0.45).clamp(0.0, 1.0);
    return Curves.easeOutCubic.transform(t);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;

    void row(List<(double, double, double)> list, Color color, double start,
        {bool windows = false}) {
      final paint = Paint()..color = color;
      for (var i = 0; i < list.length; i++) {
        final (l, bw, bh) = list[i];
        final t = _rise(start + i * 0.015);
        if (t <= 0) continue;
        final top = h - bh * h * t;
        final rect = Rect.fromLTRB(l * w, top, (l + bw) * w, h);
        canvas.drawRect(rect, paint);
        if (!windows || t < 1) continue;
        // Small windows, a few glowing in turn
        final win = Paint();
        const ws = 3.0, gap = 7.0;
        var k = 0;
        for (double y = rect.top + 8; y < h - 10; y += gap + ws) {
          for (double x = rect.left + 5; x < rect.right - 5 - ws; x += gap) {
            final glow =
                math.sin((ambient * 2 + (i * 13 + k * 7) / 40) * 2 * math.pi);
            win.color = Colors.white.withValues(
                alpha: glow > 0.75 ? 0.55 : 0.12);
            canvas.drawRect(Rect.fromLTWH(x, y, ws, ws), win);
            k++;
          }
        }
      }
    }

    row(_back, _brand.withValues(alpha: 0.10), 0.30);
    row(_front, _brand.withValues(alpha: 0.22), 0.40, windows: true);

    // Ground line
    canvas.drawRect(Rect.fromLTWH(0, h - 3, w * _rise(0.30), 3),
        Paint()..color = _brand.withValues(alpha: 0.35));
  }

  @override
  bool shouldRepaint(_FooterSkylinePainter old) =>
      old.entrance != entrance || old.ambient != ambient;
}
