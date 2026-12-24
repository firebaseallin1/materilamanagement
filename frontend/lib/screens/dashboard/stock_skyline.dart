import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import 'dashboard_home.dart' show numOf, units, FillBar;

const _soft = Color(0xFFB9D9C8);

/// Every branch as a tower from the company logo, as tall as its stock.
/// Tapping one shows what is held there.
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
      vsync: this, duration: const Duration(milliseconds: 1300));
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
    // Largest first, so the branches that matter most are on screen on phones
    final rows = List.of(widget.branches)
      ..sort((a, b) =>
          numOf(b['totalBalance']).compareTo(numOf(a['totalBalance'])));
    final total = rows.fold<double>(0, (s, b) => s + numOf(b['totalBalance']));

    Widget body;
    if (rows.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 28),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('No stock has been entered yet.',
              style: TextStyle(fontSize: 16, color: _soft)),
          const SizedBox(height: 16),
          ElevatedButton(
              onPressed: widget.onOpenStock, child: const Text('Add stock')),
        ]),
      );
    } else {
      final selected = rows.firstWhere((b) => b['_id'] == _selectedId,
          orElse: () => rows.first);
      body = LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 720;
        final skyline = _Skyline(
          rows: rows,
          selected: selected,
          rise: _rise,
          onSelect: (b) => setState(() => _selectedId = b['_id']?.toString()),
        );
        final detail = AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topLeft,
              children: [...previous, if (current != null) current]),
          child: _BranchDetail(
              key: ValueKey(selected['_id']),
              branch: selected,
              onOpenStock: widget.onOpenStock),
        );
        return wide
            ? Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(child: skyline),
                SizedBox(
                    width: 300,
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 24, 20),
                        child: detail)),
              ])
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                    skyline,
                    Padding(
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
                        child: detail),
                  ]);
      });
    }

    return Material(
      color: AppColors.forest,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(width: double.infinity),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Stock across your branches',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    height: 1.2,
                    fontWeight: FontWeight.w600)),
            if (rows.isNotEmpty)
              Text(
                  '${units(total)} units in ${rows.length} ${rows.length == 1 ? 'branch' : 'branches'}. Tap a tower to see what it holds.',
                  style: const TextStyle(color: _soft, fontSize: 15)),
          ]),
        ),
        body,
      ]),
    );
  }
}

class _Skyline extends StatelessWidget {
  final List rows;
  final dynamic selected;
  final Animation<double> rise;
  final ValueChanged<dynamic> onSelect;
  const _Skyline(
      {required this.rows,
      required this.selected,
      required this.rise,
      required this.onSelect});

  static const _towerMax = 190.0;
  static const _labelH = 58.0;

  @override
  Widget build(BuildContext context) {
    final max =
        rows.fold<double>(0, (m, b) => math.max(m, numOf(b['totalBalance'])));
    return LayoutBuilder(builder: (context, c) {
      const pad = 16.0;
      final slot = ((c.maxWidth - pad * 2) / rows.length).clamp(96.0, 150.0);
      final width = math.max(c.maxWidth, slot * rows.length + pad * 2);
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: width,
          height: _towerMax + 30 + _labelH,
          child: CustomPaint(
            painter: const _RoadPainter(_labelH),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: pad),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < rows.length; i++)
                    SizedBox(width: slot, child: _tower(context, i, max)),
                ],
              ),
            ),
          ),
        ),
      );
    });
  }

  Widget _tower(BuildContext context, int i, double max) {
    final b = rows[i];
    final value = numOf(b['totalBalance']);
    final name = b['branch']?['name']?.toString() ?? 'Unnamed branch';
    final active = identical(b, selected);
    final target = max <= 0 || value <= 0
        ? 4.0
        : math.max(4.0, value / max * _towerMax);
    final start = rows.length == 1 ? 0.0 : i / (rows.length - 1) * 0.45;
    final anim = CurvedAnimation(
        parent: rise,
        curve: Interval(start, start + 0.55, curve: Curves.easeOutCubic));

    return Semantics(
      button: true,
      selected: active,
      label: '$name, ${units(value)} units',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => onSelect(b),
        hoverColor: Colors.white.withValues(alpha: 0.05),
        child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
          FadeTransition(
            opacity: anim,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(units(value),
                    style: TextStyle(
                        color: value < 0
                            ? AppColors.amber
                            : active
                                ? Colors.white
                                : _soft,
                        fontSize: 16,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                        fontFeatures: kTabular)),
              ),
            ),
          ),
          const SizedBox(height: 4),
          AnimatedBuilder(
            animation: anim,
            builder: (_, child) =>
                SizedBox(height: target * anim.value, child: child),
            child: TweenAnimationBuilder<Color?>(
              tween: ColorTween(
                  end: active ? AppColors.leaf : const Color(0xFF13784C)),
              duration: const Duration(milliseconds: 200),
              builder: (_, color, __) => FractionallySizedBox(
                widthFactor: 0.62,
                child: CustomPaint(
                    size: Size.infinite,
                    painter: _TowerPainter(color!, i % 3)),
              ),
            ),
          ),
          SizedBox(
            height: _labelH,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 0),
              child: Text(name,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: active ? Colors.white : const Color(0xFFE0EEE6),
                      fontSize: 14,
                      height: 1.15,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w400)),
            ),
          ),
        ]),
      ),
    );
  }
}

/// A tower with one of the logo's roof lines. The highest point is the value.
class _TowerPainter extends CustomPainter {
  final Color color;
  final int roof;
  const _TowerPainter(this.color, this.roof);

  @override
  void paint(Canvas canvas, Size s) {
    final cut = math.min(s.width * 0.3, s.height * 0.5);
    final top = switch (roof) {
      0 => [Offset(0, cut), Offset(s.width, 0)],
      1 => [Offset(0, cut), Offset(s.width / 2, 0), Offset(s.width, cut)],
      _ => [Offset.zero, Offset(s.width, cut)],
    };
    canvas.drawPath(
        Path()
          ..addPolygon(
              [...top, Offset(s.width, s.height), Offset(0, s.height)], true),
        Paint()..color = color);
  }

  @override
  bool shouldRepaint(_TowerPainter o) => o.color != color || o.roof != roof;
}

/// The road from the logo, under the towers.
class _RoadPainter extends CustomPainter {
  final double labelHeight;
  const _RoadPainter(this.labelHeight);

  @override
  void paint(Canvas canvas, Size s) {
    final y = s.height - labelHeight;
    canvas.drawPath(
        Path()
          ..moveTo(0, y)
          ..lineTo(s.width, y)
          ..quadraticBezierTo(s.width * 0.45, y + 3, 0, y + 11)
          ..close(),
        Paint()..color = AppColors.leaf);
  }

  @override
  bool shouldRepaint(_RoadPainter old) => old.labelHeight != labelHeight;
}

class _BranchDetail extends StatelessWidget {
  final dynamic branch;
  final VoidCallback onOpenStock;
  const _BranchDetail(
      {super.key, required this.branch, required this.onOpenStock});

  @override
  Widget build(BuildContext context) {
    final materials = List.of(branch['materials'] as List? ?? [])
      ..sort((a, b) => numOf(b['balance']).compareTo(numOf(a['balance'])));
    final top = materials.take(4).toList();
    final max = top.isEmpty ? 0.0 : numOf(top.first['balance']);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(branch['branch']?['name']?.toString() ?? 'Unnamed branch',
            style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                height: 1.2,
                fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        Text(
            '${units(numOf(branch['totalStored']))} stored, '
            '${units(numOf(branch['totalMoveIn']))} received, '
            '${units(numOf(branch['totalMoveOut']))} sent out',
            style: const TextStyle(color: _soft, fontSize: 14)),
        const SizedBox(height: 12),
        for (final m in top)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Column(children: [
              Row(children: [
                Expanded(
                  child: Text(m['material']?['name']?.toString() ?? 'Unnamed',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          const TextStyle(color: Colors.white, fontSize: 15)),
                ),
                const SizedBox(width: 8),
                Text(
                    '${units(numOf(m['balance']))} ${m['material']?['unit'] ?? ''}',
                    style: TextStyle(
                        color: numOf(m['balance']) < 0
                            ? AppColors.amber
                            : Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        fontFeatures: kTabular)),
              ]),
              const SizedBox(height: 4),
              FillBar(
                  height: 5,
                  fraction: max > 0 ? numOf(m['balance']) / max : 0,
                  color: AppColors.leaf,
                  track: const Color(0xFF1D5239)),
            ]),
          ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: onOpenStock,
          style: TextButton.styleFrom(
              foregroundColor: AppColors.leaf,
              padding: const EdgeInsets.symmetric(horizontal: 0)),
          child: Text(
              materials.length > top.length
                  ? 'See all ${materials.length} materials in Material Stock'
                  : 'Open Material Stock',
              style:
                  const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }
}
