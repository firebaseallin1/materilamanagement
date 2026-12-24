import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/api_service.dart';
import '../../services/report_pdf.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/report_kit.dart';
import '../../widgets/screen_header.dart';

/// One line of the cash book.
class _Line {
  final DateTime date;
  final String particulars, party, mode;
  final double credit; // money in
  final double debit; // money out
  double balance = 0;
  _Line(this.date, this.particulars, this.party, this.mode, this.credit,
      this.debit);
}

const _accounts = {
  'all': 'All accounts',
  'cash': 'Cash',
  'cheque': 'Cheque',
  'online': 'Bank transfer',
  'upi': 'UPI',
};

class AccountReportScreen extends StatefulWidget {
  const AccountReportScreen({super.key});
  @override
  State<AccountReportScreen> createState() => _AccountReportScreenState();
}

class _AccountReportScreenState extends State<AccountReportScreen> {
  List _payments = [], _expenses = [], _advances = [], _branches = [];
  bool _loading = true, _printing = false;
  String? _error, _branchId;
  String _account = 'all';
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
        'labor' => 'Labour payment',
        'transport' => 'Transport payment',
        'expense' => 'Expense payment',
        'measurement' => 'Measurement receipt',
        'regular' => 'Regular income',
        'user' => 'User payment',
        'vendor' => 'Vendor payment',
        _ => 'Payment',
      };

  static String _modeLabel(String m) => switch (m) {
        'cash' => 'Cash',
        'cheque' => 'Cheque',
        'online' => 'Bank',
        'upi' => 'UPI',
        _ => m.isEmpty ? '' : m[0].toUpperCase() + m.substring(1),
      };

  List<_Line> get _lines {
    final list = <_Line>[];
    for (final p in _payments) {
      final mode = '${p['paymentMode'] ?? 'cash'}'.toLowerCase();
      if (_account != 'all' && mode != _account) continue;
      final amt = _n(p['amount']);
      final inward = p['type'] == 'received';
      list.add(_Line(
          parseDay('${p['date']}'),
          _catLabel('${p['category'] ?? ''}'),
          '${p['partyName'] ?? ''}',
          mode,
          inward ? amt : 0,
          inward ? 0 : amt));
    }
    // Expenses and advances are paid in cash
    if (_account == 'all' || _account == 'cash') {
      for (final e in _expenses) {
        list.add(_Line(parseDay('${e['date']}'), 'Expense',
            '${e['category'] ?? ''}', 'cash', 0, _n(e['amount'])));
      }
      for (final a in _advances) {
        final back = a['type'] == 'returned';
        final amt = _n(a['amount']);
        list.add(_Line(
            parseDay('${a['date']}'),
            back ? 'Advance returned' : 'Advance given',
            '${a['employee'] is Map ? a['employee']['name'] : ''}',
            'cash',
            back ? amt : 0,
            back ? 0 : amt));
      }
    }
    list.sort((a, b) => a.date.compareTo(b.date));
    final q = _search.trim().toLowerCase();
    final shown = q.isEmpty
        ? list
        : list
            .where(
                (l) => '${l.particulars} ${l.party}'.toLowerCase().contains(q))
            .toList();
    var bal = 0.0;
    for (final l in shown) {
      bal += l.credit - l.debit;
      l.balance = bal;
    }
    return shown;
  }

  String get _branchName => _branchId == null
      ? 'All branches'
      : '${_branches.firstWhere((b) => b['_id'] == _branchId, orElse: () => {
            'name': ''
          })['name']}';

  /// 1,200.00 Cr when money in is ahead, Dr when money out is
  static String _bal(double v) =>
      '${amountOrDash(v.abs())}${v == 0 ? '' : v > 0 ? ' Cr' : ' Dr'}';

  Future<void> _print() async {
    setState(() => _printing = true);
    final lines = _lines;
    final tin = lines.fold(0.0, (s, l) => s + l.credit);
    final tout = lines.fold(0.0, (s, l) => s + l.debit);
    final net = tin - tout;
    try {
      await printReportPdf(
        buildReportPdf(
          title: 'Account Report',
          from: _from,
          to: _to,
          filters: [
            'Account: ${_accounts[_account]}',
            'Branch: $_branchName',
            if (_search.trim().isNotEmpty) 'Search: "${_search.trim()}"',
          ],
          figures: [
            PdfFigure('Money in', rupees(tin), color: pdfGreen),
            PdfFigure('Money out', rupees(tout), color: pdfBrick),
            PdfFigure(net >= 0 ? 'More in than out' : 'More out than in',
                rupees(net.abs()),
                color: net >= 0 ? pdfGreen : pdfBrick, strong: true),
          ],
          tables: [
            PdfTable(
              caption:
                  '${plural(lines.length, 'entry', 'entries')}, oldest first',
              columns: const [
                PdfCol('Date', width: 52),
                PdfCol('Particulars', flex: 1.6),
                PdfCol('Party', flex: 1.6),
                PdfCol('Mode', width: 38),
                PdfCol('In (₹)', width: 70, numeric: true),
                PdfCol('Out (₹)', width: 70, numeric: true),
                PdfCol('Balance (₹)', width: 82, numeric: true),
              ],
              rows: [
                for (final l in lines)
                  PdfRow([
                    _day.format(l.date),
                    l.particulars,
                    l.party,
                    _modeLabel(l.mode),
                    amountOrDash(l.credit),
                    amountOrDash(l.debit),
                    _bal(l.balance),
                  ], colors: {
                    4: pdfGreen,
                    5: pdfBrick,
                  }),
              ],
              total: PdfRow([
                '',
                'Total',
                '',
                '',
                amountOrDash(tin),
                amountOrDash(tout),
                _bal(net),
              ], colors: {
                4: pdfGreen,
                5: pdfBrick,
              }),
            ),
          ],
          note: 'Cr: more came in than went out. Dr: more went out. '
              'Expenses and advances are counted as cash.',
        ),
        name: 'Account_Report_${fileDay(_from)}_${fileDay(_to)}',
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
    final lines = _lines;
    final tin = lines.fold(0.0, (s, l) => s + l.credit);
    final tout = lines.fold(0.0, (s, l) => s + l.debit);
    final net = tin - tout;

    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Column(children: [
        ScreenHeader(
            title: 'Account Report',
            subtitle: 'Every rupee in and out, with the running balance',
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
            ReportDropdown<String>(
              icon: Icons.account_balance_wallet_outlined,
              value: _account,
              items: [
                for (final e in _accounts.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: (v) => setState(() => _account = v),
            ),
            ReportSearchField(
              controller: _searchCtrl,
              hint: 'Search party or type',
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
                          ReportFigure('Money in', rupees(tin),
                              color: AppColors.green),
                          ReportFigure('Money out', rupees(tout),
                              color: AppColors.brick, op: '−'),
                          ReportFigure(
                              net >= 0
                                  ? 'More in than out'
                                  : 'More out than in',
                              rupees(net.abs()),
                              color:
                                  net >= 0 ? AppColors.green : AppColors.brick,
                              op: '=',
                              strong: true),
                        ]),
                      ],
                      tables: [
                        ReportTable(
                          title: _accounts[_account],
                          caption:
                              '${plural(lines.length, 'entry', 'entries')}, oldest first',
                          titleCol: 1,
                          keyCol: 4,
                          empty: 'No money moved in these dates.',
                          columns: const [
                            RCol('Date', width: 92),
                            RCol('Particulars', flex: 3),
                            RCol('Party', flex: 3),
                            RCol('Mode', width: 64),
                            RCol('In', width: 118, numeric: true),
                            RCol('Out', width: 118, numeric: true),
                            RCol('Balance', width: 138, numeric: true),
                          ],
                          rows: [
                            for (final l in lines)
                              RRow(
                                  [
                                    _day.format(l.date),
                                    l.particulars,
                                    l.party,
                                    _modeLabel(l.mode),
                                    amountOrDash(l.credit),
                                    amountOrDash(l.debit),
                                    _bal(l.balance),
                                  ],
                                  keyCol: l.credit > 0 ? 4 : 5,
                                  colors: const {
                                    4: AppColors.green,
                                    5: AppColors.brick,
                                  }),
                          ],
                          total: RRow(
                              [
                                '',
                                'Total',
                                '',
                                '',
                                amountOrDash(tin),
                                amountOrDash(tout),
                                _bal(net),
                              ],
                              tone: RTone.total,
                              colors: const {
                                4: AppColors.green,
                                5: AppColors.brick,
                              }),
                        ),
                      ],
                      bottom: const [
                        Text(
                            'Cr: more came in than went out. Dr: more went '
                            'out. Expenses and advances are counted as cash.',
                            style: TextStyle(
                                fontSize: 13, color: AppColors.muted)),
                      ],
                    ),
        ),
      ]),
    );
  }
}
