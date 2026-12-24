import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/screen_header.dart';
import 'stock_skyline.dart';
import 'week_ledger.dart';

double numOf(dynamic v) => (v as num?)?.toDouble() ?? 0;

final _rupees =
    NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
final _units = NumberFormat.decimalPattern('en_IN')..maximumFractionDigits = 2;
String rupees(double v) => _rupees.format(v);
String units(double v) => _units.format(v);

/// The admin landing page: where stock is, what moved this week, who came in.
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

    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 760;
      final pad = wide ? 28.0 : 16.0;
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
          padding: EdgeInsets.fromLTRB(pad, wide ? 22 : 16, pad, 32),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Dashboard',
                          style: TextStyle(
                              fontSize: 28,
                              height: 1.1,
                              fontWeight: FontWeight.w700)),
                      Text(DateFormat('EEEE, d MMMM yyyy').format(DateTime.now()),
                          style: const TextStyle(
                              fontSize: 15, color: AppColors.muted)),
                    ]),
              ),
              RefreshButton(onTap: _load, busy: _loading),
              if (wide) const UserMenu(),
            ]),
            if (_failed.isNotEmpty) _partialFailure(),
            const SizedBox(height: 18),
            if (_data['stock'] != null)
              StockSkyline(
                  branches: _data['stock']!, onOpenStock: widget.onOpenStock),
            const SizedBox(height: 28),
            WeekLedger(
              payments: _data['payments'],
              moves: _data['moves'],
              transport: _data['transport'],
              expenses: _data['expenses'],
            ),
            const SizedBox(height: 28),
            if (wide)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: attendance),
                const SizedBox(width: 40),
                Expanded(child: categories),
              ])
            else ...[
              attendance,
              const SizedBox(height: 28),
              categories,
            ],
          ]),
        ),
      );
    });
  }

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
        borderRadius: BorderRadius.circular(2),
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
                child: ColoredBox(color: color)),
          ),
        ),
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
    const title = SectionTitle('Attendance by branch',
        'Employees present at least once in the last 7 days');
    if (branches == null || employees == null || attendance == null) {
      return const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [title, _Unavailable()]);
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

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      title,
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
                      style: const TextStyle(fontSize: 15))),
              Text(
                  r.total > 0
                      ? '${r.present} of ${r.total}'
                      : '${r.present} present',
                  style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      fontFeatures: kTabular)),
            ]),
            const SizedBox(height: 4),
            FillBar(fraction: r.total > 0 ? r.present / r.total : 1),
          ]),
        ),
    ]);
  }
}

// ─── Stock by category ───────────────────────────────────────────────────────

class _CategoryPanel extends StatelessWidget {
  final List? stock, categories;
  const _CategoryPanel({required this.stock, required this.categories});

  static const _colors = [
    AppColors.green,
    Color(0xFF2C6FA8),
    AppColors.amber,
    Color(0xFF7A5BA6),
    Color(0xFF3FA7A0),
    Color(0xFF9AA8A0),
  ];

  @override
  Widget build(BuildContext context) {
    const title = SectionTitle(
        'Stock by category', 'Share of all units now in stock');
    if (stock == null || categories == null) {
      return const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [title, _Unavailable()]);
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

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      title,
      if (rows.isEmpty)
        const Text('No stock yet. Add stock to a branch to see the split.',
            style: TextStyle(fontSize: 15, color: AppColors.muted))
      else ...[
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: SizedBox(
            height: 30,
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
              Container(width: 12, height: 12, color: _colors[i]),
              const SizedBox(width: 10),
              Expanded(
                  child: Text(rows[i].key,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15))),
              Text(units(rows[i].value),
                  style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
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
    ]);
  }
}

class _Unavailable extends StatelessWidget {
  const _Unavailable();
  @override
  Widget build(BuildContext context) => const Text(
      "These figures didn't load. Use Try again above.",
      style: TextStyle(fontSize: 15, color: AppColors.muted));
}
