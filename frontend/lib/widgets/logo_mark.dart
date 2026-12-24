import 'package:flutter/material.dart';
import '../constants/company_info.dart';
import '../theme/app_theme.dart';

/// The MSM & CO towers drawn as vectors so they can rise off the road and stay
/// legible on dark green, where the logo image's centre tower disappears.
class LogoMark extends StatefulWidget {
  final double size;
  final bool onDark;

  /// Build the towers up once when first shown.
  final bool animate;

  /// Keep rebuilding, for loading states.
  final bool loop;

  const LogoMark({
    super.key,
    this.size = 40,
    this.onDark = false,
    this.animate = false,
    this.loop = false,
  });

  @override
  State<LogoMark> createState() => _LogoMarkState();
}

class _LogoMarkState extends State<LogoMark>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1400));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (reduceMotion(context) || !(widget.animate || widget.loop)) {
      _ctrl.value = 1;
    } else if (widget.loop) {
      _ctrl.repeat(reverse: true);
    } else {
      _ctrl.forward();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: CompanyInfo.name,
        image: true,
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size(widget.size * 542 / 610, widget.size),
            painter: _LogoPainter(_ctrl, widget.onDark),
          ),
        ),
      );
}

class _LogoPainter extends CustomPainter {
  final Animation<double> t;
  final bool onDark;
  _LogoPainter(this.t, this.onDark) : super(repaint: t);

  // Traced from assets/images/msmlogo.png; the mark spans x 405-947, y 190-800.
  static const _towers = <List<Offset>>[
    [Offset(405, 504), Offset(478, 463), Offset(478, 490), Offset(437, 512), Offset(437, 773), Offset(405, 790)],
    [Offset(478, 367), Offset(558, 321), Offset(558, 716), Offset(478, 753)],
    [Offset(585, 241), Offset(657, 190), Offset(722, 241), Offset(722, 341), Offset(672, 307), Offset(672, 676), Offset(585, 705)],
    [Offset(697, 359), Offset(796, 424), Offset(796, 495), Offset(774, 487), Offset(751, 473), Offset(751, 656), Offset(697, 668)],
    [Offset(774, 487), Offset(831, 518), Offset(831, 645), Offset(774, 653)],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 542, size.height / 610);
    canvas.translate(-405, -190);
    canvas.clipRect(const Rect.fromLTRB(405, 190, 947, 800));

    const leaf = AppColors.leaf;
    const mid = Color(0xFF07965A);
    final centre = onDark ? Colors.white : AppColors.tower;
    final colors = [leaf, mid, centre, leaf, mid];

    // The road sweeps in first, then the towers rise behind it.
    final road = Path()
      ..moveTo(437, 800)
      ..quadraticBezierTo(700, 636, 947, 656)
      ..quadraticBezierTo(790, 672, 636, 800)
      ..close();
    final sweep = Curves.easeOut.transform((t.value / 0.4).clamp(0, 1));

    for (var i = 0; i < _towers.length; i++) {
      final start = 0.15 + i * 0.09;
      final p = Curves.easeOutCubic
          .transform(((t.value - start) / 0.45).clamp(0.0, 1.0));
      if (p == 0) continue;
      final pts = _towers[i];
      final top = pts.map((o) => o.dy).reduce((a, b) => a < b ? a : b);
      final bottom = pts.map((o) => o.dy).reduce((a, b) => a > b ? a : b);
      canvas.save();
      canvas.clipPath(Path()..addPolygon([
          Offset(pts.first.dx - 1, 190), Offset(840, 190),
          const Offset(840, 645), const Offset(405, 791), const Offset(404, 190)], true));
      canvas.translate(0, (bottom - top) * (1 - p));
      canvas.drawPath(Path()..addPolygon(pts, true), Paint()..color = colors[i]);
      canvas.restore();
    }
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(405, 600, 437 + 510 * sweep, 801));
    canvas.drawPath(road, Paint()..color = onDark ? leaf : mid);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.onDark != onDark;
}
