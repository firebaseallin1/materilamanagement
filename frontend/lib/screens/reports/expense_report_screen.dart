import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/api_service.dart';
import '../../services/report_pdf.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/report_kit.dart';
import '../../widgets/screen_header.dart';

class ExpenseReportScreen extends StatefulWidget {
  const ExpenseReportScreen({super.key});
  @override
  State<ExpenseReportScreen> createState() => _ExpenseReportScreenState();
}

class _ExpenseReportScreenState extends State<ExpenseReportScreen> {
  List _items = [], _branches = [];
  bool _loading = true, _printing = false;
  String? _error, _branchId, _category;
  String _search = '';
  final _searchCtrl = TextEditingController();
  late DateTime _from, _to;
  int _request = 0;

  static final _day = DateFormat('d MMM yy');

  @override
  void initState() {
    super.initState();
    final (a, b) = ReportPreset.month.range();
    _from = a;
    _to = b;
    _loadBranches();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadBranches() async {
    final res = await ApiService.get('/branches',
        params: {'isActive': 'true', 'limit': '1000'});
    if (mounted) setState(() => _branches = res['data'] ?? []);
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() => _loading = true);
    final res = await ApiService.get('/expenses', params: {
      'from': _from.toIso8601String(),
      'to':
          DateTime(_to.year, _to.month, _to.day, 23, 59, 59).toIso8601String(),
      'limit': '5000',
      if (_branchId != null) 'branch': _branchId!,
    });
    if (!mounted || request != _request) return;
    setState(() {
      _error = res['success'] == true ? null : '${res['message']}';
      _items = res['data'] ?? [];
      // A category from the last dates may not exist in these
      if (_category != null && !_categories.contains(_category)) {
        _category = null;
      }
      _loading = false;
    });
  }

  static double _n(dynamic v) => (v as num?)?.toDouble() ?? 0;

  List get _filtered {
    final q = _search.trim().toLowerCase();
    return _items.where((e) {
      if (_category != null && e['category'] != _category) return false;
      if (q.isEmpty) return true;
      return '${e['category'] ?? ''} ${e['description'] ?? ''} ${e['branch']?['name'] ?? ''}'
          .toLowerCase()
          .contains(q);
    }).toList()
      ..sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));
  }

  List<String> get _categories => (_items
      .map((e) => '${e['category'] ?? ''}')
      .where((c) => c.isNotEmpty)
      .toSet()
      .toList()
    ..sort());

  Map<String, double> _byCategory(List rows) {
    final map = <String, double>{};
    for (final e in rows) {
      final k = '${e['category'] ?? 'Other'}';
      map[k] = (map[k] ?? 0) + _n(e['amount']);
    }
    return map;
  }

  String get _branchName => _branchId == null
      ? 'All branches'
      : '${_branches.firstWhere((b) => b['_id'] == _branchId, orElse: () => {
            'name': ''
          })['name']}';

  String _date(Map e) =>
      e['date'] == null ? '' : _day.format(parseDay('${e['date']}'));

  Future<void> _print() async {
    setState(() => _printing = true);
    final rows = _filtered;
    final byCat = _byCategory(rows).entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = rows.fold(0.0, (s, e) => s + _n(e['amount']));
    try {
      await printReportPdf(
        buildReportPdf(
          title: 'Expense Report',
          from: _from,
          to: _to,
          filters: [
            'Branch: $_branchName',
            if (_category != null) 'Category: $_category',
            if (_search.trim().isNotEmpty) 'Search: "${_search.trim()}"',
          ],
          figures: [
            PdfFigure('Entries', '${rows.length}'),
            PdfFigure('Categories', '${byCat.length}'),
            PdfFigure('Total spent', rupees(total),
                color: pdfBrick, strong: true),
          ],
          tables: [
            PdfTable(
              title: 'By category',
              columns: const [
                PdfCol('Category', flex: 3),
                PdfCol('Amount (₹)', width: 110, numeric: true),
                PdfCol('Share', width: 60, numeric: true),
              ],
              rows: [
                for (final e in byCat)
                  PdfRow([
                    e.key,
                    amountOrDash(e.value),
                    total > 0
                        ? '${(e.value / total * 100).toStringAsFixed(1)}%'
                        : '',
                  ]),
              ],
              total: PdfRow(['Total', amountOrDash(total), '']),
            ),
            PdfTable(
              title: 'Every expense',
              caption:
                  '${plural(rows.length, 'entry', 'entries')}, oldest first',
              columns: const [
                PdfCol('Date', width: 58),
                PdfCol('Category', flex: 1.4),
                PdfCol('Description', flex: 2.4),
                PdfCol('Branch', flex: 1.3),
                PdfCol('Amount (₹)', width: 82, numeric: true),
              ],
              rows: [
                for (final e in rows)
                  PdfRow([
                    _date(e),
                    '${e['category'] ?? ''}',
                    '${e['description'] ?? ''}',
                    '${e['branch']?['name'] ?? ''}',
                    amountOrDash(_n(e['amount'])),
                  ]),
              ],
              total: PdfRow(['', 'Total', '', '', amountOrDash(total)]),
            ),
          ],
        ),
        name: 'Expense_Report_${fileDay(_from)}_${fileDay(_to)}',
      );
    } catch (e) {
      if (mounted) {
        showSnack(context, 'The PDF was not created: $e', error: true);
      }
    }
    if (mounted) setState(() => _printing = false);
  }

  @override
  Widget build(BuildContext context) {
    final rows = _filtered;
    final byCat = _byCategory(rows);
    final total = rows.fold(0.0, (s, e) => s + _n(e['amount']));
    final cats = _categories;

    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Column(children: [
        ScreenHeader(
            title: 'Expense Report',
            subtitle: 'What was spent, by category and branch',
            onRefresh: _load),
        ReportFilterBar(
          from: _from,
          to: _to,
          onPeriod: (a, b) {
            _from = a;
            _to = b;
            _load();
          },
          branches: _branches,
          branchId: _branchId,
          onBranch: (v) {
            _branchId = v;
            _load();
          },
          extra: [
            ReportDropdown<String?>(
              icon: Icons.sell_outlined,
              value: _category,
              items: [
                const DropdownMenuItem(
                    value: null, child: Text('All categories')),
                for (final c in cats)
                  DropdownMenuItem(value: c, child: Text(c)),
              ],
              onChanged: (v) => setState(() => _category = v),
            ),
            ReportSearchField(
              controller: _searchCtrl,
              hint: 'Search description',
              onChanged: (v) => setState(() => _search = v),
            ),
          ],
          actions: [
            ReportPrintButton(
                onPressed: _loading ? null : _print, busy: _printing),
          ],
        ),
        Expanded(
          child: _loading
              ? const AppLoader()
              : _error != null
                  ? ReportBody(top: [
                      ReportMessage(_error!, icon: Icons.cloud_off_rounded)
                    ])
                  : ReportBody(
                      top: [
                        FigureStrip([
                          ReportFigure('Entries', '${rows.length}'),
                          ReportFigure('Categories', '${byCat.length}'),
                          ReportFigure('Total spent', rupees(total),
                              color: AppColors.brick, strong: true),
                        ]),
                        ReportPanel(
                          title: 'By category',
                          caption: 'Share of the total',
                          child: ShareBars(byCat, color: AppColors.brick),
                        ),
                      ],
                      tables: [
                        ReportTable(
                          title: 'Every expense',
                          caption:
                              '${plural(rows.length, 'entry', 'entries')}, oldest first',
                          titleCol: 1,
                          keyCol: 4,
                          empty: 'No expenses in these dates.',
                          columns: const [
                            RCol('Date', width: 96),
                            RCol('Category', flex: 2),
                            RCol('Description', flex: 3),
                            RCol('Branch', flex: 2),
                            RCol('Amount', width: 130, numeric: true),
                          ],
                          rows: [
                            for (final e in rows)
                              RRow([
                                _date(e),
                                '${e['category'] ?? ''}',
                                '${e['description'] ?? ''}',
                                '${e['branch']?['name'] ?? ''}',
                                rupees(_n(e['amount'])),
                              ]),
                          ],
                          total: RRow(['', 'Total', '', '', rupees(total)],
                              tone: RTone.total, colors: {4: AppColors.brick}),
                        ),
                      ],
                    ),
        ),
      ]),
    );
  }
}
