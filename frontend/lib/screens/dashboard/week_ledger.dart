import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common_widgets.dart';
import '../transactions/transport_screen.dart' show transportPlace;
import 'dashboard_home.dart' show numOf, rupees, units, SectionTitle;

typedef _Cell = String Function(dynamic row);

class _Col {
  final String label;
  final double width;
  final _Cell text;
  final bool strong;
  const _Col(this.label, this.width, this.text, {this.strong = false});
}

class _Measure {
  final String label, value, note;
  final Color color;
  final List? rows;
  final double Function(dynamic row) amount;
  final List<_Col> cols;
  const _Measure(this.label, this.value, this.note, this.color, this.rows,
      this.amount, this.cols);
}

String _s(dynamic v) {
  final t = v?.toString().trim() ?? '';
  return t.isEmpty ? '–' : t;
}

String _named(dynamic v) => _s(v is Map ? v['name'] : null);

String _day(dynamic r) {
  try {
    return DateFormat('d MMM').format(parseDay(r['date'].toString()));
  } catch (_) {
    return '–';
  }
}

/// The last seven days as one strip: each measure with its daily shape.
/// Tapping a measure opens the records behind it.
class WeekLedger extends StatelessWidget {
  final List? payments, moves, transport, expenses;
  const WeekLedger(
      {super.key,
      required this.payments,
      required this.moves,
      required this.transport,
      required this.expenses});

  static double _amount(dynamic r) => numOf(r['amount']);

  List<_Measure> _measures() {
    double sum(List? l, double Function(dynamic) f) =>
        l?.fold<double>(0, (s, r) => s + f(r)) ?? 0;
    String count(List? l) => l == null
        ? "Didn't load"
        : '${l.length} ${l.length == 1 ? 'record' : 'records'}';
    String money(List? l, double Function(dynamic) f) =>
        l == null ? '–' : rupees(sum(l, f));

    final received = payments?.where((p) => p['type'] == 'received').toList();
    final paid = payments?.where((p) => p['type'] == 'paid').toList();
    final paymentCols = <_Col>[
      _Col('Date', 80, _day),
      _Col('Party', 170, (r) => _s(r['partyName']), strong: true),
      _Col('Amount', 120, (r) => rupees(_amount(r)), strong: true),
      _Col('Mode', 90, (r) => _s(r['paymentMode'])),
      _Col('Description', 220, (r) => _s(r['description'])),
    ];
    double cost(dynamic r) => numOf(r['cost']);

    return [
      _Measure('Received', money(received, _amount), count(received),
          AppColors.green, received, _amount, paymentCols),
      _Measure('Paid out', money(paid, _amount), count(paid), AppColors.brick,
          paid, _amount, paymentCols),
      _Measure('Expenses', money(expenses, _amount), count(expenses),
          AppColors.brick, expenses, _amount, [
        _Col('Date', 80, _day),
        _Col('Category', 150, (r) => _s(r['category']), strong: true),
        _Col('Amount', 120, (r) => rupees(_amount(r)), strong: true),
        _Col('Branch', 150, (r) => _named(r['branch'])),
        _Col('Description', 220, (r) => _s(r['description'])),
      ]),
      _Measure('Transport cost', money(transport, cost), count(transport),
          AppColors.brick, transport, cost, [
        _Col('Date', 80, _day),
        _Col('Vehicle', 130, (r) => _s(r['vehicleNo']), strong: true),
        _Col('Driver', 140, (r) => _s(r['driverName'])),
        _Col('From', 130, (r) => _s(transportPlace(r, from: true))),
        _Col('To', 130, (r) => _s(transportPlace(r, from: false))),
        _Col('Cost', 100, (r) => r['cost'] == null ? '–' : rupees(cost(r)),
            strong: true),
      ]),
      _Measure(
          'Stock entries',
          moves == null ? '–' : units(moves!.length.toDouble()),
          moves == null
              ? "Didn't load"
              : '${moves!.where((r) => r['type'] == 'in').length} in, '
                  '${moves!.where((r) => r['type'] == 'out').length} out',
          AppColors.green,
          moves,
          (_) => 1,
          [
            _Col('Date', 80, _day),
            _Col('Material', 170, (r) => _named(r['material']), strong: true),
            _Col('Branch', 150, (r) => _named(r['branch'])),
            _Col('Type', 70, (r) => _s(r['type'])),
            _Col('Quantity', 100, (r) => units(numOf(r['quantity'])),
                strong: true),
            _Col('Remarks', 200, (r) => _s(r['remarks'])),
          ]),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, now.day - 6);
    final range =
        '${DateFormat('d MMM').format(from)} to ${DateFormat('d MMM').format(now)}. Select a figure to see its records.';
    final items = _measures();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SectionTitle('Last 7 days', range),
      LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 720;
        return Material(
          color: Colors.white,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: const BorderSide(color: AppColors.line)),
          child: wide
              ? IntrinsicHeight(
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < items.length; i++) ...[
                          if (i > 0) const VerticalDivider(width: 1),
                          Expanded(child: _tile(context, items[i], from, true)),
                        ]
                      ]),
                )
              : Column(children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    _tile(context, items[i], from, false),
                  ]
                ]),
        );
      }),
    ]);
  }

  Widget _tile(BuildContext context, _Measure m, DateTime from, bool wide) {
    final days = List.filled(7, 0.0);
    for (final r in m.rows ?? const []) {
      try {
        final d = parseDay(r['date'].toString());
        // UTC on both sides so the difference is always whole days
        final i = DateTime.utc(d.year, d.month, d.day)
            .difference(DateTime.utc(from.year, from.month, from.day))
            .inDays;
        if (i >= 0 && i < 7) days[i] += m.amount(r);
      } catch (_) {}
    }
    final label = Text(m.label,
        style: const TextStyle(fontSize: 15, color: AppColors.muted));
    final value = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: wide ? Alignment.centerLeft : Alignment.centerRight,
      child: Text(m.value,
          style: const TextStyle(
              fontSize: 24,
              height: 1.2,
              fontWeight: FontWeight.w700,
              fontFeatures: kTabular)),
    );
    final note = Text(m.note,
        style: const TextStyle(fontSize: 13, color: AppColors.muted));

    return InkWell(
      onTap: m.rows == null ? null : () => _openRecords(context, m),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: wide ? 16 : 12),
        child: wide
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                label,
                value,
                note,
                const SizedBox(height: 14),
                _DayBars(days: days, color: m.color, height: 40),
              ])
            : Row(children: [
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [label, note])),
                SizedBox(
                    width: 62,
                    child: _DayBars(days: days, color: m.color, height: 28)),
                const SizedBox(width: 14),
                SizedBox(width: 112, child: value),
              ]),
      ),
    );
  }

  void _openRecords(BuildContext context, _Measure m) {
    final rows = m.rows!;
    final width = m.cols.fold<double>(0, (s, c) => s + c.width) + 40;
    showDialog<void>(
      context: context,
      builder: (dctx) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860, maxHeight: 580),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 8, 14),
                child: Row(children: [
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(m.label,
                              style: const TextStyle(
                                  fontSize: 20,
                                  height: 1.2,
                                  fontWeight: FontWeight.w600)),
                          Text('${m.value} in the last 7 days, ${m.note}',
                              style: const TextStyle(
                                  fontSize: 14, color: AppColors.muted)),
                        ]),
                  ),
                  IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(dctx),
                      icon: const Icon(Icons.close_rounded)),
                ]),
              ),
              const Divider(height: 1),
              if (rows.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(
                    child: Text('Nothing recorded in the last 7 days.',
                        style: TextStyle(fontSize: 15, color: AppColors.muted)),
                  ),
                )
              else
                Flexible(
                  child: LayoutBuilder(
                    builder: (_, c) => SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: math.max(width, c.maxWidth),
                        child: Column(children: [
                          _row(m.cols, (c) => c.label, header: true),
                          Expanded(
                            child: ListView.builder(
                              itemCount: rows.length,
                              itemBuilder: (_, i) =>
                                  _row(m.cols, (c) => c.text(rows[i])),
                            ),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(List<_Col> cols, String Function(_Col) text,
          {bool header = false}) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
        decoration: BoxDecoration(
          color: header ? AppColors.paper : null,
          border: const Border(bottom: BorderSide(color: AppColors.line)),
        ),
        child: Row(children: [
          for (final c in cols)
            SizedBox(
              width: c.width,
              child: Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Text(text(c),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: header ? 13 : 15,
                        color: header ? AppColors.muted : AppColors.ink,
                        fontWeight: c.strong && !header
                            ? FontWeight.w600
                            : FontWeight.w400,
                        fontFeatures: kTabular)),
              ),
            ),
        ]),
      );
}

/// Seven daily bars, oldest to today. Days with nothing show a flat tick.
class _DayBars extends StatelessWidget {
  final List<double> days;
  final Color color;
  final double height;
  const _DayBars(
      {required this.days, required this.color, required this.height});

  @override
  Widget build(BuildContext context) {
    final max = days.fold<double>(0, math.max);
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final d in days)
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 1.5),
                height: max > 0 && d > 0 ? math.max(3, d / max * height) : 2,
                color: d > 0 ? color : AppColors.line,
              ),
            ),
        ]),
      ),
    );
  }
}
