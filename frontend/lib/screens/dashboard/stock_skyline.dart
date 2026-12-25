import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import 'dashboard_home.dart' show numOf, units, FillBar, DashCard;

/// Stock in every branch as a bar chart. Tapping a bar shows what that
/// branch holds.
class StockSkyline extends StatefulWidget {
  /// Rows from `/stock/branch-wise`.
  final List branches;
  final VoidCallback onOpenStock;
  const StockSkyline(
      {super.key, required this.branches, required this.onOpenStock});

  @override
  State<StockSkyline> createState() => _StockSkylineState();
}

class _StockSkylineState extends State<StockSkyline>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rise = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100));
  String? _selectedId;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    reduceMotion(context) ? _rise.value = 1 : _rise.forward();
  }

  @override
  void dispose() {
    _rise.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Largest first, so the branches that matter most come first
    final rows = List.of(widget.branches)
      ..sort((a, b) =>
          numOf(b['totalBalance']).compareTo(numOf(a['totalBalance'])));
    final total = rows.fold<double>(0, (s, b) => s + numOf(b['totalBalance']));

    final open = TextButton(
      onPressed: widget.onOpenStock,
      style: TextButton.styleFrom(foregroundColor: AppColors.green),
      child: const Text('Open stock',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
    );

    if (rows.isEmpty) {
      return DashCard(
        icon: Icons.bar_chart_rounded,
        title: 'Stock Overview',
        subtitle: 'Stock across your branches',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('No stock has been entered yet.',
              style: TextStyle(fontSize: 15, color: AppColors.muted)),
          const SizedBox(height: 14),
          ElevatedButton(
              onPressed: widget.onOpenStock, child: const Text('Add stock')),
        ]),
      );
    }

    final selected = rows.firstWhere((b) => b['_id'] == _selectedId,
        orElse: () => rows.first);
    return DashCard(
      icon: Icons.bar_chart_rounded,
      title: 'Stock Overview',
      subtitle:
          '${units(total)} units in ${rows.length} ${rows.length == 1 ? 'branch' : 'branches'}. Tap a bar to see what it holds.',
      trailing: open,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _BarChart(
          rows: rows,
          selected: selected,
          rise: _rise,
          onSelect: (b) => setState(() => _selectedId = b['_id']?.toString()),
        ),
        const SizedBox(height: 16),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: _BranchDetail(key: ValueKey(selected['_id']), branch: selected),
        ),
      ]),
    );
  }
}

/// A round step for the axis: 384 → 400, 1,230 → 1,500.
double _niceMax(double v) {
  if (v <= 0) return 4;
  final mag = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
  for (final m in [1.0, 1.5, 2.0, 2.5, 3.0, 4.0, 5.0, 6.0, 8.0, 10.0]) {
    if (m * mag >= v) return m * mag;
  }
  return 10 * mag;
}

class _BarChart extends StatelessWidget {
  final List rows;
  final dynamic selected;
  final Animation<double> rise;
  final ValueChanged<dynamic> onSelect;
  const _BarChart(
      {required this.rows,
      required this.selected,
      required this.rise,
      required this.onSelect});

  static const _plot = 200.0;
  static const _axis = 44.0;

  @override
  Widget build(BuildContext context) {
    final top = _niceMax(
        rows.fold<double>(0, (m, b) => math.max(m, numOf(b['totalBalance']))));
    return Column(children: [
      SizedBox(
        height: _plot + 26,
        child: CustomPaint(
          painter: _GridPainter(top: top, plot: _plot, axis: _axis),
          child: Padding(
            padding: const EdgeInsets.only(left: _axis),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < rows.length; i++)
                  Expanded(child: _bar(i, top)),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Padding(
        padding: const EdgeInsets.only(left: _axis),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final b in rows)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Text(b['branch']?['name']?.toString() ?? 'Unnamed',
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 13.5,
                        height: 1.2,
                        color: AppColors.ink,
                        fontWeight: identical(b, selected)
                            ? FontWeight.w700
                            : FontWeight.w500)),
              ),
            ),
        ]),
      ),
    ]);
  }

  Widget _bar(int i, double top) {
    final b = rows[i];
    final value = numOf(b['totalBalance']);
    final name = b['branch']?['name']?.toString() ?? 'Unnamed branch';
    final active = identical(b, selected);
    final target = value <= 0 ? 3.0 : math.max(3.0, value / top * _plot);
    final start = rows.length == 1 ? 0.0 : i / (rows.length - 1) * 0.4;
    final anim = CurvedAnimation(
        parent: rise,
        curve: Interval(start, start + 0.6, curve: Curves.easeOutCubic));

    return Semantics(
      button: true,
      selected: active,
      label: '$name, ${units(value)} units',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => onSelect(b),
        borderRadius: BorderRadius.circular(8),
        child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
          FadeTransition(
            opacity: anim,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(units(value),
                  style: TextStyle(
                      color: value < 0 ? AppColors.brick : AppColors.ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      fontFeatures: kTabular)),
            ),
          ),
          const SizedBox(height: 4),
          AnimatedBuilder(
            animation: anim,
            builder: (_, child) =>
                SizedBox(height: target * anim.value, child: child),
            child: FractionallySizedBox(
              widthFactor: 0.6,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                decoration: BoxDecoration(
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(6)),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: active
                        ? const [Color(0xFF4ADE80), Color(0xFF15803D)]
                        : const [Color(0xFF22C55E), Color(0xFF16803C)],
                  ),
                  boxShadow: active
                      ? const [
                          BoxShadow(
                              color: Color(0x5522C55E),
                              blurRadius: 12,
                              offset: Offset(0, 4)),
                        ]
                      : null,
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Light grid lines with the axis figures on the left.
class _GridPainter extends CustomPainter {
  final double top, plot, axis;
  const _GridPainter(
      {required this.top, required this.plot, required this.axis});

  @override
  void paint(Canvas canvas, Size s) {
    final line = Paint()
      ..color = const Color(0xFFE8EEEA)
      ..strokeWidth = 1;
    final base = Paint()
      ..color = const Color(0xFFCBD5CF)
      ..strokeWidth = 1.2;
    for (var i = 0; i <= 4; i++) {
      final y = s.height - plot * i / 4;
      canvas.drawLine(Offset(axis, y), Offset(s.width, y), i == 0 ? base : line);
      final tp = TextPainter(
        text: TextSpan(
            text: units(top * i / 4),
            style: const TextStyle(
                fontFamily: 'AnekLatin',
                fontSize: 12.5,
                color: AppColors.muted)),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: axis - 8);
      tp.paint(canvas, Offset(axis - 8 - tp.width, y - tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(_GridPainter o) =>
      o.top != top || o.plot != plot || o.axis != axis;
}

class _BranchDetail extends StatelessWidget {
  final dynamic branch;
  const _BranchDetail({super.key, required this.branch});

  @override
  Widget build(BuildContext context) {
    final materials = List.of(branch['materials'] as List? ?? [])
      ..sort((a, b) => numOf(b['balance']).compareTo(numOf(a['balance'])));
    final top = materials.take(4).toList();
    final max = top.isEmpty ? 0.0 : numOf(top.first['balance']);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F8F3),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(branch['branch']?['name']?.toString() ?? 'Unnamed branch',
              style: const TextStyle(
                  fontSize: 16, height: 1.2, fontWeight: FontWeight.w700)),
          Text(
              '${units(numOf(branch['totalStored']))} stored, '
              '${units(numOf(branch['totalMoveIn']))} received, '
              '${units(numOf(branch['totalMoveOut']))} sent out',
              style: const TextStyle(fontSize: 13.5, color: AppColors.muted)),
          if (top.isNotEmpty) const SizedBox(height: 8),
          for (final m in top)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
                Row(children: [
                  Expanded(
                    child: Text(m['material']?['name']?.toString() ?? 'Unnamed',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14.5)),
                  ),
                  const SizedBox(width: 8),
                  Text(
                      '${units(numOf(m['balance']))} ${m['material']?['unit'] ?? ''}',
                      style: TextStyle(
                          color: numOf(m['balance']) < 0
                              ? AppColors.brick
                              : AppColors.ink,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          fontFeatures: kTabular)),
                ]),
                const SizedBox(height: 4),
                FillBar(
                    height: 6,
                    fraction: max > 0 ? numOf(m['balance']) / max : 0,
                    color: const Color(0xFF16A34A),
                    track: const Color(0xFFDCEBE1)),
              ]),
            ),
        ],
      ),
    );
  }
}
