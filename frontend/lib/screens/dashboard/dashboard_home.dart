import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/screen_header.dart';
import '../transactions/transport_screen.dart' show transportPlace;
import 'stock_skyline.dart';
import 'week_ledger.dart';

double numOf(dynamic v) => (v as num?)?.toDouble() ?? 0;

final _rupees =
    NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
final _units = NumberFormat.decimalPattern('en_IN')..maximumFractionDigits = 2;
String rupees(double v) => _rupees.format(v);
String units(double v) => _units.format(v);

/// The admin landing page: headline figures, where stock is, what happened
/// lately, what moved this week, and who came in.
class DashboardHome extends StatefulWidget {
  final VoidCallback onOpenStock;
  const DashboardHome({super.key, required this.onOpenStock});

  @override
  State<DashboardHome> createState() => _DashboardHomeState();
}

class _DashboardHomeState extends State<DashboardHome> {
  bool _loading = true;
  Map<String, List> _data = {};
  Map<String, String> _failed = {};

  static const _names = {
    'stock': 'stock',
    'payments': 'payments',
    'moves': 'stock entries',
    'transport': 'transport',
    'expenses': 'expenses',
    'branches': 'branches',
    'employees': 'employees',
    'attendance': 'attendance',
    'categories': 'categories',
    'transporters': 'transporters',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_data.isNotEmpty || _failed.isNotEmpty) setState(() => _loading = true);
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, now.day - 6);
    final to = DateTime(now.year, now.month, now.day, 23, 59, 59);
    // The API returns 50 records unless asked for more, which would cut the
    // weekly totals short.
    const all = {'limit': '5000'};
    final week = {
      'from': from.toIso8601String(),
      'to': to.toIso8601String(),
      ...all,
    };
    final keys = _names.keys.toList();
    final results = await Future.wait([
      ApiService.get('/stock/branch-wise'),
      ApiService.get('/payments', params: week),
      ApiService.get('/stock', params: week),
      ApiService.get('/transport', params: week),
      ApiService.get('/expenses', params: week),
      ApiService.get('/branches', params: all),
      ApiService.get('/employees', params: all),
      ApiService.get('/attendance', params: week),
      ApiService.get('/categories', params: all),
      ApiService.get('/transporters', params: all),
    ]);
    if (!mounted) return;
    setState(() {
      _data = {};
      _failed = {};
      for (var i = 0; i < keys.length; i++) {
        final r = results[i];
        if (r['success'] == true) {
          _data[keys[i]] = r['data'] as List? ?? [];
        } else {
          _failed[keys[i]] = r['message']?.toString() ?? '';
        }
      }
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _data.isEmpty) {
      return const AppLoader(message: 'Loading your dashboard…');
    }
    if (_data.isEmpty) return _allFailed();

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFFE3F4E9), Color(0xFFF4F8F5), Color(0xFFF4F8F5)],
        ),
      ),
      child: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 900;
        final pad = c.maxWidth >= 760 ? 24.0 : 14.0;
        const gap = 18.0;

        final stock = _data['stock'] == null
            ? const DashCard(
                icon: Icons.bar_chart_rounded,
                title: 'Stock Overview',
                child: Unavailable())
            : StockSkyline(
                branches: _data['stock']!, onOpenStock: widget.onOpenStock);
        final activity = _RecentActivity(data: _data);
        final week = WeekLedger(
          payments: _data['payments'],
          moves: _data['moves'],
          transport: _data['transport'],
          expenses: _data['expenses'],
        );
        final attendance = _AttendancePanel(
          branches: _data['branches'],
          employees: _data['employees'],
          attendance: _data['attendance'],
        );
        final categories = _CategoryPanel(
            stock: _data['stock'], categories: _data['categories']);

        return RefreshIndicator(
          onRefresh: _load,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(pad, wide ? 20 : 14, pad, 32),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _header(c.maxWidth >= 600),
              if (_failed.isNotEmpty) _partialFailure(),
              const SizedBox(height: 18),
              _KpiRow(data: _data),
              const SizedBox(height: gap),
              if (wide) ...[
                IntrinsicHeight(
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: 3, child: stock),
                        const SizedBox(width: gap),
                        Expanded(flex: 2, child: activity),
                      ]),
                ),
                const SizedBox(height: gap),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(flex: 3, child: week),
                  const SizedBox(width: gap),
                  Expanded(
                    flex: 2,
                    child: Column(children: [
                      attendance,
                      const SizedBox(height: gap),
                      categories,
                    ]),
                  ),
                ]),
              ] else ...[
                stock,
                const SizedBox(height: gap),
                week,
                const SizedBox(height: gap),
                activity,
                const SizedBox(height: gap),
                attendance,
                const SizedBox(height: gap),
                categories,
              ],
            ]),
          ),
        );
      }),
    );
  }

  Widget _header(bool wide) => Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Dashboard',
                style: TextStyle(
                    fontSize: wide ? 30 : 26,
                    height: 1.1,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink)),
            const SizedBox(height: 2),
            Text(DateFormat('EEEE, d MMMM yyyy').format(DateTime.now()),
                style: const TextStyle(fontSize: 15, color: AppColors.muted)),
          ]),
        ),
        RefreshButton(onTap: _load, busy: _loading),
        if (wide) ...[
          const SizedBox(width: 6),
          const UserMenu(radius: 20, showArrow: true),
        ],
      ]);

  Widget _partialFailure() => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Row(children: [
          const Icon(Icons.error_outline_rounded,
              size: 20, color: AppColors.brick),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
                "Couldn't load ${_failed.keys.map((k) => _names[k]).join(', ')}. The rest is up to date.",
                style: const TextStyle(fontSize: 15, color: AppColors.brick)),
          ),
          TextButton(onPressed: _load, child: const Text('Try again')),
        ]),
      );

  Widget _allFailed() {
    // Show the server's own reason (such as an expired session) if it gave one
    final reason = _failed.values.firstWhere(
        (m) => m.isNotEmpty && !m.contains('Exception'),
        orElse: () => 'Check your internet connection, then try again.');
    return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off_rounded,
                size: 40, color: AppColors.brick),
            const SizedBox(height: 14),
            const Text("Couldn't load your dashboard",
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(reason,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15, color: AppColors.muted)),
            const SizedBox(height: 20),
            ElevatedButton(
                onPressed: _loading ? null : _load,
                child: _loading
                    ? const ButtonLoader()
                    : const Text('Try again')),
          ]),
        ),
      );
  }
}

// ─── Shared card ─────────────────────────────────────────────────────────────

/// White dashboard card: an icon and title on top, then [child].
class DashCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets padding;
  const DashCard({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(20, 18, 20, 20),
  });

  @override
  Widget build(BuildContext context) {
    // On phones the extra control goes under the title, not beside it
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return Container(
        decoration: dashCardBox,
        padding: padding,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(icon, size: 26, color: AppColors.green),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontSize: 19,
                            height: 1.2,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink)),
                    if (subtitle != null)
                      Text(subtitle!,
                          style: const TextStyle(
                              fontSize: 13.5, color: AppColors.muted)),
                  ]),
            ),
            if (trailing != null && !narrow) trailing!,
          ]),
          if (trailing != null && narrow)
            Padding(
                padding: const EdgeInsets.only(left: 38, top: 8),
                child: trailing!),
          const SizedBox(height: 16),
          child,
        ]),
      );
  }
}

final dashCardBox = BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(18),
  border: Border.all(color: const Color(0xFFE3EEE7)),
  boxShadow: const [
    BoxShadow(color: Color(0x120A3D27), blurRadius: 22, offset: Offset(0, 8)),
  ],
);

class SectionTitle extends StatelessWidget {
  final String title, note;
  const SectionTitle(this.title, this.note, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: const TextStyle(
                  fontSize: 20, height: 1.2, fontWeight: FontWeight.w600)),
          Text(note,
              style: const TextStyle(fontSize: 14, color: AppColors.muted)),
        ]),
      );
}

/// Horizontal bar that fills once, from empty to [fraction].
class FillBar extends StatelessWidget {
  final double fraction, height;
  final Color color, track;
  const FillBar(
      {super.key,
      required this.fraction,
      this.height = 10,
      this.color = AppColors.green,
      this.track = AppColors.line});

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(height / 2),
        child: Container(
          height: height,
          color: track,
          alignment: Alignment.centerLeft,
          child: TweenAnimationBuilder<double>(
            tween: Tween(
                begin: reduceMotion(context) ? fraction : 0,
                end: fraction.isFinite ? fraction.clamp(0.0, 1.0) : 0),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (_, v, __) => FractionallySizedBox(
              widthFactor: v,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(height / 2),
                  gradient: LinearGradient(
                      colors: [color, Color.lerp(color, Colors.white, 0.25)!]),
                ),
              ),
            ),
          ),
        ),
      );
}

// ─── Headline figures ────────────────────────────────────────────────────────

class _Kpi {
  final IconData icon;
  final String label, value, note;
  final IconData? noteIcon;
  const _Kpi(this.icon, this.label, this.value, this.note, [this.noteIcon]);
}

class _KpiRow extends StatelessWidget {
  final Map<String, List> data;
  const _KpiRow({required this.data});

  List<_Kpi> _figures() {
    String n(List? l) => l == null ? '–' : units(l.length.toDouble());
    final stock = data['stock'];
    final stockUnits =
        stock?.fold<double>(0, (s, b) => s + numOf(b['totalBalance']));
    final employees =
        data['employees']?.where((e) => e['isActive'] != false).toList();
    final present = data['attendance']
        ?.where((r) => r['isPresent'] == true)
        .map((r) => r['employee'] is Map ? r['employee']['_id'] : r['employee'])
        .toSet()
        .length;
    final transporters =
        data['transporters']?.where((t) => t['isActive'] != false).toList();
    final trips = data['transport']?.length;

    final pay = data['payments'];
    double sum(Iterable? l) =>
        l?.fold<double>(0, (s, r) => s + numOf(r['amount'])) ?? 0;
    final inflow = sum(pay?.where((p) => p['type'] == 'received'));
    final outflow =
        sum(pay?.where((p) => p['type'] == 'paid')) + sum(data['expenses']);
    final net = inflow - outflow;

    return [
      _Kpi(
          Icons.view_in_ar_outlined,
          'Total Material',
          stockUnits == null ? '–' : units(stockUnits),
          stock == null
              ? "Didn't load"
              : 'units in ${stock.length} ${stock.length == 1 ? 'branch' : 'branches'}'),
      _Kpi(
          Icons.groups_rounded,
          'Total Employees',
          n(employees),
          present == null ? 'active' : '$present present this week',
          Icons.how_to_reg_rounded),
      _Kpi(Icons.local_shipping_rounded, 'Total Transporters', n(transporters),
          trips == null ? 'active' : '$trips trips this week'),
      _Kpi(
          Icons.currency_rupee_rounded,
          'Net cash, 7 days',
          pay == null ? '–' : rupees(net),
          pay == null
              ? "Didn't load"
              : 'In ${rupees(inflow)} · Out ${rupees(outflow)}',
          net >= 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final items = _figures();
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth >= 1100
          ? 4
          : c.maxWidth >= 330
              ? 2
              : 1;
      const gap = 14.0;
      final w = (c.maxWidth - gap * (cols - 1)) / cols;
      return Wrap(spacing: gap, runSpacing: gap, children: [
        for (var i = 0; i < items.length; i++)
          SizedBox(
              width: w,
              child: _KpiCard(
                  kpi: items[i], compact: w < 230, bright: i == items.length - 1)),
      ]);
    });
  }
}

class _KpiCard extends StatelessWidget {
  final _Kpi kpi;
  final bool compact, bright;
  const _KpiCard(
      {required this.kpi, required this.compact, required this.bright});

  @override
  Widget build(BuildContext context) {
    final tile = compact ? 40.0 : 56.0;
    return Container(
      height: compact ? 128 : 118,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: bright
              ? const [Color(0xFF16A34A), Color(0xFF0B6B32)]
              : const [Color(0xFF0E6B3B), Color(0xFF07401F)],
        ),
        boxShadow: const [
          BoxShadow(
              color: Color(0x330A3D27), blurRadius: 18, offset: Offset(0, 8)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        // Large faded icon in the corner
        Positioned(
          right: -8,
          bottom: -12,
          child: Icon(kpi.icon,
              size: compact ? 70 : 88,
              color: Colors.white.withValues(alpha: 0.10)),
        ),
        Padding(
          padding: EdgeInsets.all(compact ? 12 : 16),
          child: compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      _iconTile(tile),
                      const SizedBox(width: 8),
                      Expanded(child: _label()),
                    ]),
                    const Spacer(),
                    _value(24),
                    _note(),
                  ])
              : Row(children: [
                  _iconTile(tile),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [_label(), _value(30), _note()]),
                  ),
                ]),
        ),
      ]),
    );
  }

  Widget _iconTile(double s) => Container(
        width: s,
        height: s,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(s * 0.28),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        ),
        child: Icon(kpi.icon, color: Colors.white, size: s * 0.55),
      );

  // Shrinks rather than cuts off on narrow phones
  Widget _label() => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(kpi.label,
            maxLines: 1,
            style: const TextStyle(
                color: Color(0xFFE6F5EC),
                fontSize: 15,
                fontWeight: FontWeight.w600)),
      );

  Widget _value(double size) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(kpi.value,
            style: TextStyle(
                color: Colors.white,
                fontSize: size,
                height: 1.15,
                fontWeight: FontWeight.w800,
                fontFeatures: kTabular)),
      );

  Widget _note() => Row(children: [
        if (kpi.noteIcon != null) ...[
          Icon(kpi.noteIcon, size: 15, color: const Color(0xFF86EFAC)),
          const SizedBox(width: 4),
        ],
        Expanded(
          child: Text(kpi.note,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFF86EFAC), fontSize: 12.5)),
        ),
      ]);
}

// ─── Recent activity ─────────────────────────────────────────────────────────

class _Event {
  final DateTime when;
  final IconData icon;
  final Color color;
  final String title, detail;
  const _Event(this.when, this.icon, this.color, this.title, this.detail);
}

class _RecentActivity extends StatelessWidget {
  final Map<String, List> data;
  const _RecentActivity({required this.data});

  static DateTime? _time(dynamic r) {
    for (final k in ['createdAt', 'date']) {
      final v = r[k];
      if (v == null) continue;
      final t = DateTime.tryParse(v.toString());
      if (t != null) return t.toLocal();
    }
    return null;
  }

  static String _name(dynamic v) =>
      v is Map ? (v['name']?.toString() ?? '') : '';

  List<_Event> _events() {
    final out = <_Event>[];
    void add(dynamic r, IconData icon, Color color, String title,
        Iterable<String> detail) {
      final t = _time(r);
      if (t == null) return;
      out.add(_Event(t, icon, color, title,
          detail.where((s) => s.trim().isNotEmpty).join(' · ')));
    }

    for (final p in data['payments'] ?? const []) {
      final inflow = p['type'] == 'received';
      add(
          p,
          inflow ? Icons.south_west_rounded : Icons.north_east_rounded,
          inflow ? const Color(0xFF16A34A) : const Color(0xFF2563EB),
          inflow ? 'Payment received' : 'Payment made',
          ['${p['partyName'] ?? ''}', rupees(numOf(p['amount']))]);
    }
    for (final t in data['transport'] ?? const []) {
      add(t, Icons.local_shipping_rounded, const Color(0xFFF97316),
          'Transport entry', [
        '${t['vehicleNo'] ?? ''}',
        [transportPlace(t, from: true), transportPlace(t, from: false)]
            .where((s) => s.isNotEmpty)
            .join(' to '),
      ]);
    }
    for (final m in data['moves'] ?? const []) {
      add(
          m,
          Icons.view_in_ar_rounded,
          const Color(0xFF16A34A),
          m['type'] == 'out' ? 'Stock sent out' : 'Stock added',
          [_name(m['material']), units(numOf(m['quantity']))]);
    }
    for (final e in data['expenses'] ?? const []) {
      add(e, Icons.receipt_long_rounded, const Color(0xFFDC2626),
          'Expense added', ['${e['category'] ?? ''}', rupees(numOf(e['amount']))]);
    }
    // Employees only count when they were added this week
    final since = DateTime.now().subtract(const Duration(days: 7));
    for (final e in data['employees'] ?? const []) {
      final t = e['createdAt'] == null
          ? null
          : DateTime.tryParse(e['createdAt'].toString());
      if (t == null || t.isBefore(since)) continue;
      out.add(_Event(t.toLocal(), Icons.person_add_alt_1_rounded,
          const Color(0xFF7C3AED), 'New employee added', _name(e)));
    }
    out.sort((a, b) => b.when.compareTo(a.when));
    return out.take(6).toList();
  }

  static String ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'just now';
    if (d.inMinutes < 60) return '${d.inMinutes} min ago';
    if (d.inHours < 24) {
      return '${d.inHours} ${d.inHours == 1 ? 'hour' : 'hours'} ago';
    }
    if (d.inDays < 7) {
      return '${d.inDays} ${d.inDays == 1 ? 'day' : 'days'} ago';
    }
    return DateFormat('d MMM').format(t);
  }

  @override
  Widget build(BuildContext context) {
    final events = _events();
    return DashCard(
      icon: Icons.bolt_rounded,
      title: 'Recent Activity',
      subtitle: 'Latest entries in the last 7 days',
      child: events.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('Nothing has been entered in the last 7 days.',
                  style: TextStyle(fontSize: 15, color: AppColors.muted)),
            )
          : Column(children: [
              for (var i = 0; i < events.length; i++)
                _row(events[i], last: i == events.length - 1),
            ]),
    );
  }

  Widget _row(_Event e, {required bool last}) => IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // A dot on a thin timeline
          SizedBox(
            width: 36,
            child: Column(children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: e.color,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                        color: e.color.withValues(alpha: 0.25), blurRadius: 8),
                  ],
                ),
                child: Icon(e.icon, size: 17, color: Colors.white),
              ),
              if (!last)
                Expanded(
                    child: Container(width: 2, color: const Color(0xFFE3EEE7))),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 14),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(e.title,
                        style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink)),
                    Text(
                        [e.detail, ago(e.when)]
                            .where((s) => s.isNotEmpty)
                            .join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 13.5, color: AppColors.muted)),
                  ]),
            ),
          ),
        ]),
      );
}

// ─── Attendance ──────────────────────────────────────────────────────────────

class _AttendancePanel extends StatelessWidget {
  final List? branches, employees, attendance;
  const _AttendancePanel(
      {required this.branches,
      required this.employees,
      required this.attendance});

  @override
  Widget build(BuildContext context) {
    Widget card(Widget child) => DashCard(
        icon: Icons.event_available_rounded,
        title: 'Attendance by Branch',
        subtitle: 'Employees present at least once in the last 7 days',
        child: child);
    if (branches == null || employees == null || attendance == null) {
      return card(const Unavailable());
    }

    final total = <String, int>{};
    for (final e in employees!) {
      final id = e['branch'] is Map ? e['branch']['_id']?.toString() : null;
      if (id != null && e['isActive'] != false) {
        total[id] = (total[id] ?? 0) + 1;
      }
    }
    final present = <String, Set<String>>{};
    for (final r in attendance!) {
      if (r['isPresent'] != true) continue;
      final b = r['branch'] is Map ? r['branch']['_id']?.toString() : null;
      final e = r['employee'] is Map ? r['employee']['_id']?.toString() : null;
      if (b != null && e != null) (present[b] ??= {}).add(e);
    }
    final rows = [
      for (final b in branches!)
        (
          name: b['name']?.toString() ?? 'Unnamed branch',
          present: present[b['_id']]?.length ?? 0,
          total: total[b['_id']] ?? 0,
        )
    ].where((r) => r.total > 0 || r.present > 0).toList()
      ..sort((a, b) => b.total.compareTo(a.total));

    return card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (rows.isEmpty)
        const Text('Add employees to a branch to see attendance here.',
            style: TextStyle(fontSize: 15, color: AppColors.muted)),
      for (final r in rows)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Column(children: [
            Row(children: [
              Expanded(
                  child: Text(r.name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w500))),
              Text(
                  r.total > 0
                      ? '${r.present} of ${r.total}'
                      : '${r.present} present',
                  style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      fontFeatures: kTabular)),
            ]),
            const SizedBox(height: 6),
            FillBar(
                fraction: r.total > 0 ? r.present / r.total : 1,
                track: const Color(0xFFE5ECE8)),
          ]),
        ),
    ]));
  }
}

// ─── Stock by category ───────────────────────────────────────────────────────

class _CategoryPanel extends StatelessWidget {
  final List? stock, categories;
  const _CategoryPanel({required this.stock, required this.categories});

  static const _colors = [
    Color(0xFF16A34A),
    Color(0xFF2563EB),
    Color(0xFFF59E0B),
    Color(0xFF7C3AED),
    Color(0xFF14B8A6),
    Color(0xFF9CA3AF),
  ];

  @override
  Widget build(BuildContext context) {
    Widget card(Widget child) => DashCard(
        icon: Icons.donut_large_rounded,
        title: 'Stock by Category',
        subtitle: 'Share of all units now in stock',
        child: child);
    if (stock == null || categories == null) {
      return card(const Unavailable());
    }
    final names = {
      for (final c in categories!) c['_id']: c['name']?.toString() ?? ''
    };
    final sums = <String, double>{};
    for (final b in stock!) {
      for (final m in b['materials'] as List? ?? []) {
        final bal = numOf(m['balance']);
        if (bal <= 0) continue;
        final name = names[m['material']?['category']] ?? 'No category';
        sums[name] = (sums[name] ?? 0) + bal;
      }
    }
    var rows = sums.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (rows.length > 6) {
      final rest = rows.skip(5).fold(0.0, (s, e) => s + e.value);
      rows = [...rows.take(5), MapEntry('All others', rest)];
    }
    final total = rows.fold(0.0, (s, e) => s + e.value);

    return card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (rows.isEmpty)
        const Text('No stock yet. Add stock to a branch to see the split.',
            style: TextStyle(fontSize: 15, color: AppColors.muted))
      else ...[
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            height: 14,
            child: Row(children: [
              for (var i = 0; i < rows.length; i++)
                Expanded(
                  flex: (rows[i].value / total * 1000).round().clamp(1, 1000),
                  child: Container(
                      margin: EdgeInsets.only(left: i == 0 ? 0 : 2),
                      color: _colors[i]),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < rows.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(children: [
              Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                      color: _colors[i],
                      borderRadius: BorderRadius.circular(4))),
              const SizedBox(width: 10),
              Expanded(
                  child: Text(rows[i].key,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15))),
              Text(units(rows[i].value),
                  style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      fontFeatures: kTabular)),
              SizedBox(
                width: 52,
                child: Text('${(rows[i].value / total * 100).round()}%',
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                        fontSize: 15,
                        color: AppColors.muted,
                        fontFeatures: kTabular)),
              ),
            ]),
          ),
      ],
    ]));
  }
}

class Unavailable extends StatelessWidget {
  const Unavailable({super.key});
  @override
  Widget build(BuildContext context) => const Text(
      "These figures didn't load. Use Try again above.",
      style: TextStyle(fontSize: 15, color: AppColors.muted));
}
