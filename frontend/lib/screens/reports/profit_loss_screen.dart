import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../services/report_pdf.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/report_kit.dart';
import '../../widgets/screen_header.dart';

class ProfitLossScreen extends StatefulWidget {
  const ProfitLossScreen({super.key});
  @override
  State<ProfitLossScreen> createState() => _ProfitLossScreenState();
}

class _ProfitLossScreenState extends State<ProfitLossScreen> {
  List _payments = [], _expenses = [], _advances = [], _branches = [];
  bool _loading = true, _printing = false;
  String? _error, _branchId;
  late DateTime _from, _to;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    final (a, b) = ReportPreset.month.range();
    _from = a;
    _to = b;
    _loadBranches();
    _load();
  }

  Future<void> _loadBranches() async {
    final res = await ApiService.get('/branches',
        params: {'isActive': 'true', 'limit': '1000'});
    if (mounted) setState(() => _branches = res['data'] ?? []);
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() => _loading = true);
    final params = <String, String>{
      'from': _from.toIso8601String(),
      'to':
          DateTime(_to.year, _to.month, _to.day, 23, 59, 59).toIso8601String(),
      'limit': '5000',
      if (_branchId != null) 'branch': _branchId!,
    };
    final r = await Future.wait([
      ApiService.get('/payments', params: params),
      ApiService.get('/expenses', params: params),
      ApiService.get('/advances', params: params),
    ]);
    if (!mounted || request != _request) return;
    final failed = r.where((x) => x['success'] != true).toList();
    setState(() {
      _error = failed.isEmpty ? null : '${failed.first['message']}';
      _payments = r[0]['data'] ?? [];
      _expenses = r[1]['data'] ?? [];
      _advances = r[2]['data'] ?? [];
      _loading = false;
    });
  }

  static double _n(dynamic v) => (v as num?)?.toDouble() ?? 0;

  static String _catLabel(String c) => switch (c) {
        'labor' => 'Labour payments',
        'transport' => 'Transport payments',
        'expense' => 'Expense payments',
        'measurement' => 'Measurement receipts',
        'regular' => 'Regular income',
        'vendor' => 'Vendor payments',
        'user' => 'User payments',
        _ => 'Other',
      };

  Map<String, double> get _income {
    final map = <String, double>{};
    for (final p in _payments) {
      if (p['type'] != 'received') continue;
      final k = _catLabel('${p['category'] ?? 'other'}');
      map[k] = (map[k] ?? 0) + _n(p['amount']);
    }
    return map;
  }

  Map<String, double> get _outgoing {
    final map = <String, double>{};
    for (final p in _payments) {
      if (p['type'] != 'paid') continue;
      final k = _catLabel('${p['category'] ?? 'other'}');
      map[k] = (map[k] ?? 0) + _n(p['amount']);
    }
    final exp = _expenses.fold(0.0, (s, e) => s + _n(e['amount']));
    if (exp > 0) map['Direct expenses'] = (map['Direct expenses'] ?? 0) + exp;
    final adv = _advances.fold(
        0.0,
        (s, a) =>
            s + (a['type'] == 'returned' ? -_n(a['amount']) : _n(a['amount'])));
    if (adv > 0) map['Advances given'] = (map['Advances given'] ?? 0) + adv;
    return map;
  }

  String get _branchName => _branchId == null
      ? 'All branches'
      : '${_branches.firstWhere((b) => b['_id'] == _branchId, orElse: () => {
            'name': ''
          })['name']}';

  static List<MapEntry<String, double>> _sorted(Map<String, double> m) =>
      m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

  static String _share(double v, double total) =>
      total > 0 ? '${(v / total * 100).toStringAsFixed(1)}%' : '';

  Future<void> _print() async {
    setState(() => _printing = true);
    final income = _income, outgoing = _outgoing;
    final tin = income.values.fold(0.0, (s, v) => s + v);
    final tout = outgoing.values.fold(0.0, (s, v) => s + v);
    final net = tin - tout;
    PdfTable table(String title, Map<String, double> m, double total,
            PdfColor color) =>
        PdfTable(
          title: title,
          columns: const [
            PdfCol('Type', flex: 3),
            PdfCol('Amount (₹)', width: 110, numeric: true),
            PdfCol('Share', width: 60, numeric: true),
          ],
          rows: [
            for (final e in _sorted(m))
              PdfRow([e.key, amountOrDash(e.value), _share(e.value, total)]),
          ],
          total: PdfRow(['Total', amountOrDash(total), ''], colors: {1: color}),
        );
    try {
      await printReportPdf(
        buildReportPdf(
          title: 'Profit & Loss',
          from: _from,
          to: _to,
          filters: ['Branch: $_branchName'],
          figures: [
            PdfFigure('Money in', rupees(tin), color: pdfGreen),
            PdfFigure('Money out', rupees(tout), color: pdfBrick),
            PdfFigure(net >= 0 ? 'Net profit' : 'Net loss', rupees(net.abs()),
                color: net >= 0 ? pdfGreen : pdfBrick, strong: true),
          ],
          tables: [
            table('Money in', income, tin, pdfGreen),
            table('Money out', outgoing, tout, pdfBrick),
          ],
          note: 'Money out includes direct expenses and advances given, '
              'less advances returned.',
        ),
        name: 'Profit_and_Loss_${fileDay(_from)}_${fileDay(_to)}',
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
    final income = _income, outgoing = _outgoing;
    final tin = income.values.fold(0.0, (s, v) => s + v);
    final tout = outgoing.values.fold(0.0, (s, v) => s + v);
    final net = tin - tout;

    ReportTable table(
            String title, Map<String, double> m, double total, Color color) =>
        ReportTable(
          title: title,
          keyCol: 1,
          columns: const [
            RCol('Type', flex: 3),
            RCol('Amount', width: 150, numeric: true),
            RCol('Share', width: 80, numeric: true),
          ],
          rows: [
            for (final e in _sorted(m))
              RRow([e.key, rupees(e.value), _share(e.value, total)]),
          ],
          total: RRow(['Total', rupees(total), ''],
              tone: RTone.total, colors: {1: color}),
        );

    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Column(children: [
        ScreenHeader(
            title: 'Profit & Loss',
            subtitle: 'Money in against money out, by type',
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
                          ReportFigure('Money in', rupees(tin),
                              color: AppColors.green),
                          ReportFigure('Money out', rupees(tout),
                              color: AppColors.brick, op: '−'),
                          ReportFigure(net >= 0 ? 'Net profit' : 'Net loss',
                              rupees(net.abs()),
                              color:
                                  net >= 0 ? AppColors.green : AppColors.brick,
                              op: '=',
                              strong: true),
                        ]),
                      ],
                      tables: [
                        table('Money in', income, tin, AppColors.green),
                        table('Money out', outgoing, tout, AppColors.brick),
                      ],
                      bottom: const [
                        Text(
                            'Money out includes direct expenses and advances '
                            'given, less advances returned.',
                            style: TextStyle(
                                fontSize: 13, color: AppColors.muted)),
                      ],
                    ),
        ),
      ]),
    );
  }
}
