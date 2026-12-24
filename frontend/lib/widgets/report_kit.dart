import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../theme/app_theme.dart';

/// Shared parts for every screen under Reports, so they read as one set of
/// account books: a filter bar, a strip of key figures, and ruled tables
/// whose totals sit above a double rule, as in a ledger.

final _money = NumberFormat('#,##,##0.00', 'en_IN');
final _rangeDay = DateFormat('d MMM yyyy');

/// 133096.52 → "₹1,33,096.52"
String rupees(num v) => '₹${_money.format(v)}';

/// 133096.52 → "1,33,096.52"; zero shows as a dash so empty columns stay quiet
String amountOrDash(num v) => v == 0 ? '–' : _money.format(v);

/// 1 → "1 entry", 3 → "3 entries"
String plural(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : (many ?? '${one}s')}';

String periodText(DateTime from, DateTime to) =>
    '${_rangeDay.format(from)} to ${_rangeDay.format(to)}';

// ── Periods ──────────────────────────────────────────────────────────────────

enum ReportPreset { week, month, lastMonth, year }

extension ReportPresetRange on ReportPreset {
  String get label => switch (this) {
        ReportPreset.week => 'This week',
        ReportPreset.month => 'This month',
        ReportPreset.lastMonth => 'Last month',
        ReportPreset.year => 'This year',
      };

  /// The dates this preset covers, counted from [now]. Weeks run Sunday to
  /// Saturday, the year runs April to March.
  (DateTime, DateTime) range([DateTime? now]) {
    final n = DateUtils.dateOnly(now ?? DateTime.now());
    return switch (this) {
      ReportPreset.week => () {
          final sun = DateTime(n.year, n.month, n.day - n.weekday % 7);
          return (sun, DateTime(sun.year, sun.month, sun.day + 6));
        }(),
      ReportPreset.month => (
          DateTime(n.year, n.month, 1),
          DateTime(n.year, n.month + 1, 0)
        ),
      ReportPreset.lastMonth => (
          DateTime(n.year, n.month - 1, 1),
          DateTime(n.year, n.month, 0)
        ),
      ReportPreset.year => () {
          final y = n.month >= 4 ? n.year : n.year - 1;
          return (DateTime(y, 4, 1), DateTime(y + 1, 3, 31));
        }(),
    };
  }
}

// ── Filter bar ───────────────────────────────────────────────────────────────

/// Period presets, a date range, a branch and any extra filters, with the
/// report's buttons at the end. Pass [onPeriod] as null to show the period
/// without letting it change.
class ReportFilterBar extends StatelessWidget {
  final DateTime from, to;
  final void Function(DateTime from, DateTime to)? onPeriod;
  final List<ReportPreset> presets;
  final List branches;
  final String? branchId;
  final ValueChanged<String?>? onBranch;
  final List<Widget> extra;
  final List<Widget> actions;

  /// The width of the report under the bar, so their edges line up.
  final double maxWidth;

  const ReportFilterBar({
    super.key,
    required this.from,
    required this.to,
    required this.onPeriod,
    this.presets = const [
      ReportPreset.week,
      ReportPreset.month,
      ReportPreset.lastMonth,
      ReportPreset.year,
    ],
    this.branches = const [],
    this.branchId,
    this.onBranch,
    this.extra = const [],
    this.actions = const [],
    this.maxWidth = 1120,
  });

  @override
  Widget build(BuildContext context) {
    final picks = <Widget>[
      if (onPeriod != null)
        for (final p in presets) _presetChip(p),
    ];
    final range = _RangeField(from: from, to: to, onChanged: onPeriod);
    final fields = <Widget>[
      if (onBranch != null)
        ReportDropdown<String?>(
          icon: Icons.store_outlined,
          value: branches.any((b) => b['_id'] == branchId) ? branchId : null,
          items: [
            const DropdownMenuItem(value: null, child: Text('All branches')),
            for (final b in branches)
              DropdownMenuItem(
                  value: b['_id'] as String, child: Text('${b['name']}')),
          ],
          onChanged: onBranch!,
        ),
      ...extra,
    ];
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppColors.line)),
      ),
      child: LayoutBuilder(builder: (_, c) {
        final w = c.maxWidth;
        // Same side margins as the report body, so the two line up
        final side = reportSide(w, maxWidth);
        final inner = w - side * 2;
        final pad = EdgeInsets.fromLTRB(side, 12, side, 12);
        const gap = SizedBox(width: 10, height: 10);

        if (w < 600) {
          // Phones: one scrolling line of presets, then fields two a row
          final half = (inner - 10) / 2;
          return Padding(
            padding: pad,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (picks.isNotEmpty) ...[
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(children: [
                        for (final p in picks) ...[p, const SizedBox(width: 6)],
                      ]),
                    ),
                    gap,
                  ],
                  range,
                  if (fields.isNotEmpty) ...[
                    gap,
                    Wrap(spacing: 10, runSpacing: 10, children: [
                      for (final f in fields)
                        SizedBox(
                            width: f is ReportSearchField ? inner : half,
                            child: f),
                    ]),
                  ],
                  if (actions.isNotEmpty) ...[
                    gap,
                    Row(children: [
                      for (var k = 0; k < actions.length; k++) ...[
                        if (k > 0) gap,
                        Expanded(child: actions[k]),
                      ],
                    ]),
                  ],
                ]),
          );
        }

        final top = Wrap(
          spacing: 6,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ...picks,
            if (picks.isNotEmpty) const SizedBox(width: 6),
            range,
          ],
        );
        return Padding(
          padding: pad,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            top,
            if (fields.isNotEmpty || actions.isNotEmpty) ...[
              gap,
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: fields),
                ),
                if (actions.isNotEmpty) ...[
                  gap,
                  Wrap(spacing: 8, runSpacing: 8, children: actions),
                ],
              ]),
            ],
          ]),
        );
      }),
    );
  }

  Widget _presetChip(ReportPreset p) {
    final (a, b) = p.range();
    final on = DateUtils.isSameDay(a, from) && DateUtils.isSameDay(b, to);
    return _Pill(
      label: p.label,
      selected: on,
      onTap: () => onPeriod!(a, b),
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Pill(
      {required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected ? AppColors.forest : Colors.white,
          shape: StadiumBorder(
              side: BorderSide(
                  color: selected ? AppColors.forest : AppColors.line)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              child: Text(label,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: selected ? Colors.white : AppColors.ink)),
            ),
          ),
        ),
      );
}

/// One field for both dates; tapping it opens the range calendar.
class _RangeField extends StatelessWidget {
  final DateTime from, to;
  final void Function(DateTime, DateTime)? onChanged;
  const _RangeField({required this.from, required this.to, this.onChanged});

  @override
  Widget build(BuildContext context) {
    final fixed = onChanged == null;
    return _FieldBox(
      onTap: fixed
          ? null
          : () async {
              final r = await showDateRangePicker(
                context: context,
                firstDate: DateTime(2020),
                lastDate: DateTime(2100),
                initialDateRange: DateTimeRange(start: from, end: to),
                helpText: 'Report dates',
                saveText: 'Show',
              );
              if (r != null) onChanged!(r.start, r.end);
            },
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.date_range_outlined, size: 18, color: AppColors.green),
        const SizedBox(width: 8),
        Flexible(
          child: Text(periodText(from, to),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: AppColors.ink,
                  fontFeatures: kTabular)),
        ),
        if (!fixed) ...[
          const SizedBox(width: 6),
          const Icon(Icons.expand_more_rounded,
              size: 18, color: AppColors.muted),
        ],
      ]),
    );
  }
}

class _FieldBox extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  const _FieldBox({required this.child, this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: const BorderSide(color: AppColors.line)),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: child,
          ),
        ),
      );
}

/// A compact outlined dropdown that sits in the filter bar.
class ReportDropdown<T> extends StatelessWidget {
  final IconData icon;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T> onChanged;
  final double maxWidth;
  const ReportDropdown({
    super.key,
    required this.icon,
    required this.value,
    required this.items,
    required this.onChanged,
    this.maxWidth = 220,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
        // A fixed width on wide screens; phones set their own
        width: maxWidth,
        child: _FieldBox(
          child: Row(children: [
            Icon(icon, size: 18, color: AppColors.green),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonHideUnderline(
                child: DropdownButton<T>(
                  value: value,
                  isDense: true,
                  isExpanded: true,
                  borderRadius: BorderRadius.circular(10),
                  icon: const Icon(Icons.expand_more_rounded,
                      size: 18, color: AppColors.muted),
                  style: const TextStyle(
                      fontFamily: 'AnekLatin',
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: AppColors.ink),
                  selectedItemBuilder: (_) => [
                    for (final i in items)
                      DefaultTextStyle.merge(
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                          child: Align(
                              alignment: Alignment.centerLeft, child: i.child)),
                  ],
                  items: items,
                  onChanged: (v) => onChanged(v as T),
                ),
              ),
            ),
          ]),
        ),
      );
}

class ReportSearchField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  const ReportSearchField(
      {super.key,
      required this.controller,
      required this.hint,
      required this.onChanged});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 240,
        height: 42,
        child: TextField(
          controller: controller,
          onChanged: onChanged,
          style: const TextStyle(fontSize: 14),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(fontSize: 14, color: AppColors.muted),
            prefixIcon: const Icon(Icons.search_rounded,
                size: 18, color: AppColors.muted),
            suffixIcon: controller.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(Icons.close_rounded, size: 16),
                    onPressed: () {
                      controller.clear();
                      onChanged('');
                    }),
            isDense: true,
            contentPadding: EdgeInsets.zero,
          ),
        ),
      );
}

/// The report's print button. [label] names what is printed when a screen
/// offers more than one PDF.
class ReportPrintButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool busy;
  final String label;
  final bool primary;
  final IconData icon;
  final String busyLabel;
  const ReportPrintButton({
    super.key,
    required this.onPressed,
    this.busy = false,
    this.label = 'Print or save PDF',
    this.primary = true,
    this.icon = Icons.print_outlined,
    this.busyLabel = 'Creating PDF',
  });

  @override
  Widget build(BuildContext context) {
    final glyph = busy
        ? const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2))
        : Icon(icon, size: 18);
    final text = Text(busy ? busyLabel : label);
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(0, 42)),
      padding:
          const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16)),
      shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
    );
    return primary
        ? ElevatedButton.icon(
            onPressed: busy ? null : onPressed,
            icon: glyph,
            label: text,
            style: style)
        : OutlinedButton.icon(
            onPressed: busy ? null : onPressed,
            icon: glyph,
            label: text,
            style: style.copyWith(
              foregroundColor: const WidgetStatePropertyAll(AppColors.green),
              side: const WidgetStatePropertyAll(
                  BorderSide(color: AppColors.line)),
            ));
  }
}

// ── Key figures ──────────────────────────────────────────────────────────────

class ReportFigure {
  final String label;
  final String value;
  final Color? color;
  final String? note;

  /// The sign printed before this figure, such as "−" or "=", when the strip
  /// reads as a sum.
  final String? op;

  /// The answer of the strip, set larger.
  final bool strong;
  final VoidCallback? onTap;
  const ReportFigure(this.label, this.value,
      {this.color, this.note, this.op, this.strong = false, this.onTap});
}

/// The report's headline numbers in one ruled band. When the figures carry
/// signs, it reads left to right as a sum: Billed − Received = Balance.
class FigureStrip extends StatelessWidget {
  final List<ReportFigure> figures;
  const FigureStrip(this.figures, {super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, c) {
        final narrow = c.maxWidth < 600;
        final cells = [
          for (final f in figures) _cell(f, narrow),
        ];
        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: narrow
              ? Column(children: [
                  for (var i = 0; i < cells.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    cells[i],
                  ],
                ])
              : IntrinsicHeight(
                  child: Row(children: [
                    for (var i = 0; i < cells.length; i++) ...[
                      if (i > 0) const VerticalDivider(width: 1),
                      Expanded(
                          flex: figures[i].strong ? 5 : 4, child: cells[i]),
                    ],
                  ]),
                ),
        );
      });

  Widget _cell(ReportFigure f, bool narrow) {
    final value = Text(f.value,
        maxLines: 1,
        style: TextStyle(
            fontSize: f.strong ? (narrow ? 24 : 28) : (narrow ? 19 : 21),
            height: 1.15,
            fontWeight: FontWeight.w700,
            fontFeatures: kTabular,
            color: f.color ?? AppColors.ink));
    final label = Row(mainAxisSize: MainAxisSize.min, children: [
      if (f.op != null) ...[
        Text(f.op!,
            style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.muted)),
        const SizedBox(width: 6),
      ],
      Flexible(
        child: Text(f.label,
            style: TextStyle(
                fontSize: 13,
                fontWeight: f.strong ? FontWeight.w600 : FontWeight.w500,
                color: f.strong ? AppColors.ink : AppColors.muted)),
      ),
      if (f.onTap != null) ...[
        const SizedBox(width: 4),
        const Icon(Icons.open_in_new_rounded, size: 13, color: AppColors.green),
      ],
    ]);
    final note = f.note == null
        ? null
        : Text(f.note!,
            style: const TextStyle(fontSize: 12, color: AppColors.muted));
    Widget body = Padding(
      padding: EdgeInsets.symmetric(horizontal: 18, vertical: narrow ? 12 : 14),
      child: narrow
          ? Row(children: [
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [label, if (note != null) note]),
              ),
              const SizedBox(width: 12),
              Flexible(
                  child: Align(
                      alignment: Alignment.centerRight,
                      child: FittedBox(fit: BoxFit.scaleDown, child: value))),
            ])
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                  label,
                  const SizedBox(height: 4),
                  FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: value),
                  if (note != null) ...[const SizedBox(height: 2), note],
                ]),
    );
    if (f.strong) {
      body = ColoredBox(
          color: (f.color ?? AppColors.green).withValues(alpha: 0.06),
          child: body);
    }
    if (f.onTap != null) {
      body = InkWell(onTap: f.onTap, child: body);
    }
    return Semantics(
        label: '${f.label} ${f.value}', container: true, child: body);
  }
}

// ── Tables ───────────────────────────────────────────────────────────────────

class RCol {
  final String label;

  /// A fixed width on wide screens; null shares the space by [flex].
  final double? width;
  final int flex;

  /// Right-aligned, in tabular figures.
  final bool numeric;
  const RCol(this.label, {this.width, this.flex = 1, this.numeric = false});
}

enum RTone { normal, opening, total }

class RRow {
  final List<String> cells;
  final Map<int, Color> colors;
  final RTone tone;

  /// On phones, the column whose figure sits beside the title, when it is
  /// not the table's usual one: the money-in column for a receipt, say.
  final int? keyCol;
  const RRow(this.cells,
      {this.colors = const {}, this.tone = RTone.normal, this.keyCol});
}

/// A ruled table. On phones each row folds into a short block: the [titleCol]
/// cell with the [keyCol] figure beside it, the other words under it, and the
/// other figures on a line of their own.
class ReportTable {
  final String? title;
  final String? caption;
  final List<RCol> columns;
  final List<RRow> rows;
  final RRow? total;
  final int titleCol;
  final int keyCol;

  /// Name the phone figure, for counts that mean nothing on their own.
  final bool labelKey;
  final String empty;
  const ReportTable({
    this.title,
    this.caption,
    required this.columns,
    required this.rows,
    this.total,
    this.titleCol = 0,
    required this.keyCol,
    this.labelKey = false,
    this.empty = 'Nothing in these dates.',
  });

  static const _head = TextStyle(
      fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.muted);
  static const _cell = TextStyle(fontSize: 14, color: AppColors.ink);
  static const _small = TextStyle(fontSize: 12.5, color: AppColors.muted);

  /// The table as slivers, so long lists build only the rows on screen.
  List<Widget> slivers(bool compact) => [
        SliverToBoxAdapter(child: _top(compact)),
        if (rows.isEmpty)
          SliverToBoxAdapter(
            child: _sides(Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(child: Text(empty, style: _small)),
            )),
          )
        else
          SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (_, i) => _sides(compact
                ? _compactRow(rows[i], i == rows.length - 1)
                : _wideRow(rows[i], i == rows.length - 1)),
          ),
        SliverToBoxAdapter(child: _bottom(compact)),
      ];

  Widget _sides(Widget child) => DecoratedBox(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border.symmetric(vertical: BorderSide(color: AppColors.line)),
        ),
        child: child,
      );

  Widget _top(bool compact) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(10)),
          border: Border(
            top: BorderSide(color: AppColors.line),
            left: BorderSide(color: AppColors.line),
            right: BorderSide(color: AppColors.line),
          ),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
              child: Row(children: [
                Expanded(
                  child: Text(title!,
                      style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink)),
                ),
                if (caption != null) ...[
                  const SizedBox(width: 12),
                  Flexible(
                      child: Align(
                          alignment: Alignment.centerRight,
                          child: Text(caption!,
                              textAlign: TextAlign.right, style: _small))),
                ],
              ]),
            ),
          if (!compact)
            Container(
              margin: EdgeInsets.only(top: title == null ? 4 : 10),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
              decoration: const BoxDecoration(
                border: Border(
                  top: BorderSide(color: AppColors.ink, width: 1),
                  bottom: BorderSide(color: AppColors.ink, width: 1),
                ),
              ),
              child: Row(children: [
                for (var i = 0; i < columns.length; i++)
                  _wrap(
                      i,
                      Text(columns[i].label,
                          textAlign: columns[i].numeric
                              ? TextAlign.right
                              : TextAlign.left,
                          style: _head)),
              ]),
            )
          else
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Divider(height: 1, color: AppColors.ink),
            ),
        ]),
      );

  Widget _bottom(bool compact) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(10)),
          border: Border(
            bottom: BorderSide(color: AppColors.line),
            left: BorderSide(color: AppColors.line),
            right: BorderSide(color: AppColors.line),
          ),
        ),
        padding: const EdgeInsets.only(bottom: 6),
        child: total == null
            ? const SizedBox(height: 4)
            : compact
                ? _compactTotal(total!)
                : _wideRow(total!, true),
      );

  Widget _wrap(int i, Widget child) {
    final c = columns[i];
    final padded = Padding(
      padding: EdgeInsets.only(left: i == 0 ? 0 : 12),
      child: child,
    );
    return c.width != null
        ? SizedBox(width: c.width, child: padded)
        : Expanded(flex: c.flex, child: padded);
  }

  Widget _wideRow(RRow r, bool last) {
    final isTotal = r.tone == RTone.total;
    final weight = r.tone == RTone.normal ? FontWeight.w400 : FontWeight.w700;
    Widget cell(int i) {
      final text = r.cells[i];
      final numeric = columns[i].numeric;
      if (isTotal && numeric && text.isNotEmpty) {
        return _ruled(Text(text,
            textAlign: TextAlign.right,
            style: _cell.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: kTabular,
                color: r.colors[i] ?? AppColors.ink)));
      }
      final color = text == '–'
          ? AppColors.muted
          : r.colors[i] ??
              (numeric || i == titleCol ? AppColors.ink : AppColors.muted);
      return Padding(
        // Level with the figure under its rule
        padding: EdgeInsets.only(top: isTotal ? 7 : 0),
        child: Text(text,
            textAlign: numeric ? TextAlign.right : TextAlign.left,
            style: _cell.copyWith(
                fontWeight: i == titleCol || isTotal
                    ? (weight == FontWeight.w400 ? FontWeight.w500 : weight)
                    : weight,
                fontFeatures: numeric ? kTabular : null,
                color: color)),
      );
    }

    return Container(
      padding:
          EdgeInsets.symmetric(horizontal: 18, vertical: isTotal ? 12 : 10),
      decoration: BoxDecoration(
        color: r.tone == RTone.opening ? AppColors.paper : null,
        border: isTotal || last
            ? null
            : const Border(bottom: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < columns.length; i++) _wrap(i, cell(i)),
        ],
      ),
    );
  }

  /// A total: one rule above, two below, as an accountant closes a column.
  static Widget _ruled(Widget child) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(height: 1, thickness: 1, color: AppColors.ink),
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 6), child: child),
          const DoubleRule(),
        ],
      );

  Widget _compactRow(RRow r, bool last) {
    final keyCol = r.keyCol ?? this.keyCol;
    final key = r.cells[keyCol];
    final words = [
      for (var i = 0; i < columns.length; i++)
        if (i != titleCol &&
            i != keyCol &&
            !columns[i].numeric &&
            r.cells[i].trim().isNotEmpty &&
            r.cells[i] != '–')
          r.cells[i],
    ];
    final figures = [
      for (var i = 0; i < columns.length; i++)
        if (i != keyCol &&
            i != titleCol &&
            columns[i].numeric &&
            r.cells[i].trim().isNotEmpty &&
            r.cells[i] != '–')
          (columns[i].label, r.cells[i], r.colors[i]),
    ];
    final strong = r.tone != RTone.normal;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      decoration: BoxDecoration(
        color: r.tone == RTone.opening ? AppColors.paper : null,
        border: last
            ? null
            : const Border(bottom: BorderSide(color: AppColors.line)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Text(r.cells[titleCol],
                style: _cell.copyWith(
                    fontWeight: strong ? FontWeight.w700 : FontWeight.w600,
                    color: r.colors[titleCol] ?? AppColors.ink)),
          ),
          const SizedBox(width: 12),
          Text.rich(TextSpan(children: [
            if (labelKey)
              TextSpan(text: '${columns[keyCol].label} ', style: _small),
            TextSpan(
                text: key,
                style: _cell.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    fontFeatures: kTabular,
                    color: r.colors[keyCol] ?? AppColors.ink)),
          ])),
        ]),
        if (words.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(words.join(', '), style: _small),
          ),
        if (figures.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(spacing: 14, runSpacing: 2, children: [
              for (final (label, value, color) in figures)
                Text.rich(TextSpan(children: [
                  TextSpan(text: '$label ', style: _small),
                  TextSpan(
                      text: value,
                      style: _small.copyWith(
                          fontWeight: FontWeight.w600,
                          fontFeatures: kTabular,
                          color: color ?? AppColors.ink)),
                ])),
            ]),
          ),
      ]),
    );
  }

  Widget _compactTotal(RRow r) {
    final figures = [
      for (var i = 0; i < columns.length; i++)
        if (columns[i].numeric && r.cells[i].trim().isNotEmpty)
          (columns[i].label, r.cells[i], r.colors[i]),
    ];
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.ink)),
      ),
      child: Column(children: [
        for (final (label, value, color) in figures)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(children: [
              Expanded(
                  child: Text('${r.cells[titleCol]} $label'.trim(),
                      style: _cell.copyWith(fontWeight: FontWeight.w600))),
              Text(value,
                  style: _cell.copyWith(
                      fontWeight: FontWeight.w700,
                      fontFeatures: kTabular,
                      color: color ?? AppColors.ink)),
            ]),
          ),
        const SizedBox(height: 6),
        const DoubleRule(),
      ]),
    );
  }
}

/// Two thin lines under a total.
class DoubleRule extends StatelessWidget {
  const DoubleRule({super.key});
  @override
  Widget build(BuildContext context) => const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Divider(height: 1, thickness: 1, color: AppColors.ink),
          SizedBox(height: 2),
          Divider(height: 1, thickness: 1, color: AppColors.ink),
        ],
      );
}

/// Side margin of a report at width [w]: content stays [maxWidth] wide and
/// centred on big screens.
double reportSide(double w, [double maxWidth = 1120]) =>
    w > maxWidth + 40 ? (w - maxWidth) / 2 : (w < 720 ? 12 : 20);

/// The scrolling body every report shares: content kept to a readable width,
/// boxes on top, then the tables.
class ReportBody extends StatelessWidget {
  final List<Widget> top;
  final List<ReportTable> tables;
  final List<Widget> bottom;
  final double maxWidth;
  const ReportBody({
    super.key,
    this.top = const [],
    this.tables = const [],
    this.bottom = const [],
    this.maxWidth = 1120,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, c) {
        final compact = c.maxWidth < 720;
        final side = reportSide(c.maxWidth, maxWidth);
        Widget gap(double h) => SliverToBoxAdapter(child: SizedBox(height: h));
        return CustomScrollView(slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(side, 16, side, 28),
            sliver: SliverMainAxisGroup(slivers: [
              for (final w in top) ...[
                SliverToBoxAdapter(child: w),
                gap(14),
              ],
              for (final t in tables) ...[
                ...t.slivers(compact),
                gap(18),
              ],
              for (final w in bottom) ...[
                SliverToBoxAdapter(child: w),
                gap(14),
              ],
            ]),
          ),
        ]);
      });
}

/// A white panel with a heading, for content that is not a table.
class ReportPanel extends StatelessWidget {
  final String title;
  final String? caption;
  final Widget child;
  final Widget? trailing;
  const ReportPanel(
      {super.key,
      required this.title,
      this.caption,
      required this.child,
      this.trailing});

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: AppColors.line),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink)),
                      if (caption != null)
                        Text(caption!,
                            style: const TextStyle(
                                fontSize: 13, color: AppColors.muted)),
                    ]),
              ),
              if (trailing != null) trailing!,
            ]),
            const SizedBox(height: 12),
            child,
          ]),
        ),
      );
}

/// Shares of a whole as labelled bars, largest first.
class ShareBars extends StatelessWidget {
  final Map<String, double> parts;
  final Color color;
  const ShareBars(this.parts, {super.key, this.color = AppColors.green});

  @override
  Widget build(BuildContext context) {
    final total = parts.values.fold(0.0, (s, v) => s + v);
    final sorted = parts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (sorted.isEmpty) {
      return const Text('Nothing in these dates.',
          style: TextStyle(fontSize: 13, color: AppColors.muted));
    }
    return Column(children: [
      for (final e in sorted)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(children: [
            Row(children: [
              Expanded(
                  child: Text(e.key,
                      style:
                          const TextStyle(fontSize: 14, color: AppColors.ink))),
              Text(rupees(e.value),
                  style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      fontFeatures: kTabular)),
              SizedBox(
                width: 52,
                child: Text(
                    total > 0
                        ? '${(e.value / total * 100).toStringAsFixed(0)}%'
                        : '',
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.muted,
                        fontFeatures: kTabular)),
              ),
            ]),
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: total > 0 ? e.value / total : 0,
                minHeight: 6,
                backgroundColor: AppColors.paper,
                valueColor: AlwaysStoppedAnimation(color),
              ),
            ),
          ]),
        ),
    ]);
  }
}

/// Error and empty states inside a report body.
class ReportMessage extends StatelessWidget {
  final String message;
  final IconData icon;
  const ReportMessage(this.message,
      {super.key, this.icon = Icons.inbox_outlined});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(children: [
          Icon(icon, size: 36, color: AppColors.green),
          const SizedBox(height: 10),
          Text(message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, color: AppColors.muted)),
        ]),
      );
}
