import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

/// The skyline under the sign-in form. It starts low; the left side rises once
/// there is a user ID, the right side once there is a password, and the centre
/// tower when both are filled in.
class FormSkyline extends StatelessWidget {
  final bool hasUser;
  final bool hasPassword;
  const FormSkyline({
    super.key,
    required this.hasUser,
    required this.hasPassword,
  });

  @override
  Widget build(BuildContext context) {
    final duration = reduceMotion(context)
        ? Duration.zero
        : const Duration(milliseconds: 700);
    Widget rise(bool up, Widget Function(double) child) =>
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: up ? 1 : 0),
          duration: duration,
          curve: Curves.easeOutCubic,
          builder: (_, v, __) => child(v),
        );
    return ExcludeSemantics(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: rise(
            hasUser,
            (left) => rise(
              hasPassword,
              (right) => rise(
                hasUser && hasPassword,
                (centre) => CustomPaint(
                  size: Size.infinite,
                  painter: _SkylinePainter(left, right, centre),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// x, width and heights are fractions of the canvas. [slope] is the roof's
/// rise from left to right, as on the logo's towers.
typedef _Tower = ({
  double x,
  double w,
  double low,
  double high,
  double slope,
  int side,
  Color color
});

class _SkylinePainter extends CustomPainter {
  final double left, right, centre;
  _SkylinePainter(this.left, this.right, this.centre);

  static const _pale = Color(0xFFC3E2D0);
  static const _soft = Color(0xFF9FD1B5);
  static const _mid = Color(0xFF5DB387);

  static const List<_Tower> _towers = [
    (x: .03, w: .08, low: .30, high: .50, slope: .06, side: 0, color: _pale),
    (x: .12, w: .10, low: .38, high: .72, slope: .08, side: 0, color: _soft),
    (x: .235, w: .07, low: .32, high: .56, slope: -.05, side: 0, color: _pale),
    (x: .32, w: .10, low: .44, high: .84, slope: .08, side: 0, color: _mid),
    (x: .435, w: .13, low: .54, high: .98, slope: 0, side: 2, color: AppColors.tower),
    (x: .58, w: .10, low: .48, high: .86, slope: -.08, side: 1, color: _mid),
    (x: .695, w: .07, low: .40, high: .62, slope: .05, side: 1, color: _pale),
    (x: .78, w: .10, low: .44, high: .76, slope: -.08, side: 1, color: _soft),
    (x: .895, w: .08, low: .38, high: .58, slope: -.06, side: 1, color: _pale),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.clipRect(Offset.zero & size);

    for (final t in _towers) {
      final p = [left, right, centre][t.side];
      final top = h * (1 - (t.low + (t.high - t.low) * p));
      final x1 = w * t.x, x2 = w * (t.x + t.w);
      final path = Path()..moveTo(x1, h);
      if (t.slope == 0) {
        // The centre tower keeps the logo's pointed roof
        path
          ..lineTo(x1, top + h * .09)
          ..lineTo((x1 + x2) / 2, top)
          ..lineTo(x2, top + h * .09);
      } else {
        path
          ..lineTo(x1, top + (t.slope > 0 ? h * t.slope : 0))
          ..lineTo(x2, top + (t.slope < 0 ? -h * t.slope : 0));
      }
      canvas.drawPath(
          path
            ..lineTo(x2, h)
            ..close(),
          Paint()..color = t.color);
    }

    // The logo's road, sweeping up to the right in front of the towers
    canvas.drawPath(
        Path()
          ..moveTo(0, h)
          ..lineTo(0, h * .93)
          ..quadraticBezierTo(w * .5, h * .72, w, h * .75)
          ..lineTo(w, h)
          ..close(),
        Paint()..color = AppColors.green);
    canvas.drawPath(
        Path()
          ..moveTo(w * .12, h)
          ..quadraticBezierTo(w * .55, h * .77, w, h * .75)
          ..quadraticBezierTo(w * .68, h * .82, w * .46, h)
          ..close(),
        Paint()..color = AppColors.leaf);
  }

  @override
  bool shouldRepaint(_SkylinePainter old) =>
      old.left != left || old.right != right || old.centre != centre;
}
