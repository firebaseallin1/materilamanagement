import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/api_service.dart';
import '../../services/report_pdf.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/report_kit.dart';
import '../../widgets/screen_header.dart';

/// One line of the ledger: a measurement (DC) billed, or a payment.
class _Entry {
  final DateTime date;
  final String kind; // Measurement or Received
  final String dcNo, particulars, mode;
  final double debit, credit;
  double balance = 0;
  _Entry(this.date, this.kind, this.dcNo, this.particulars, this.mode,
      this.debit, this.credit);
}

/// Measurements billed against payments, as a running ledger.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  List _measurements = [], _payments = [], _branches = [];
  bool _loading = true, _printing = false;
  String? _error, _branchId;
  String _search = '';
  final _searchCtrl = TextEditingController();
  late DateTime _from, _to;
  int _request = 0;

  static final _day = DateFormat('d MMM yy');

  @override
  void initState() {
    super.initState();
    final (a, b) = ReportPreset.week.range();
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
      'limit': '1000',
      if (_branchId != null) 'branch': _branchId!,
    };
    final r = await Future.wait([
      ApiService.get('/measurements', params: params),
      ApiService.get('/payments', params: params),
    ]);
    if (!mounted || request != _request) return;
    final failed = r.where((x) => x['success'] != true).toList();
    setState(() {
      _error = failed.isEmpty ? null : '${failed.first['message']}';
      _measurements = r[0]['data'] ?? [];
      _payments = r[1]['data'] ?? [];
      _loading = false;
    });
  }

  static double _n(dynamic v) => (v as num?)?.toDouble() ?? 0;

  List<_Entry> get _entries {
    final list = <_Entry>[];
    for (final m in _measurements) {
      final where = [m['location'], m['villaNo'], m['site']]
          .where((s) => s != null && '$s'.trim().isNotEmpty)
          .join(', ');
      list.add(_Entry(
          m['date'] == null ? _from : parseDay('${m['date']}'),
          'Measurement',
          '${m['dcNo'] ?? ''}',
          where.isEmpty ? 'Measurement' : where,
          '',
          _n(m['totalAmount']),
          0));
    }
    // Only money received; payments made out are not part of this ledger
    for (final p in _payments.where((p) => p['type'] != 'paid')) {
      list.add(_Entry(
          p['date'] == null ? _from : parseDay('${p['date']}'),
          'Received',
          '',
          '${p['partyName'] ?? 'Payment'}',
          '${p['paymentMode'] ?? ''}'.toUpperCase(),
          0,
          _n(p['amount'])));
    }
    list.sort((a, b) => a.date.compareTo(b.date));
    final q = _search.trim().toLowerCase();
    final shown = q.isEmpty
        ? list
        : list
            .where((e) => '${e.dcNo} ${e.particulars} ${e.mode}'
                .toLowerCase()
                .contains(q))
            .toList();
    var bal = 0.0;
    for (final e in shown) {
      bal += e.debit - e.credit;
      e.balance = bal;
    }
    return shown;
  }

  double get _billed =>
      _measurements.fold(0.0, (s, m) => s + _n(m['totalAmount']));
  double get _received => _payments
      .where((p) => p['type'] != 'paid')
      .fold(0.0, (s, p) => s + _n(p['amount']));

  String get _branchName => _branchId == null
      ? 'All branches'
      : '${_branches.firstWhere((b) => b['_id'] == _branchId, orElse: () => {
            'name': ''
          })['name']}';

  /// Positive is still to be received (Dr), negative is received ahead (Cr)
  static String _bal(double v) =>
      '${amountOrDash(v.abs())}${v == 0 ? '' : v > 0 ? ' Dr' : ' Cr'}';

  Future<void> _print() async {
    setState(() => _printing = true);
    final entries = _entries;
    final due = _billed - _received;
    final td = entries.fold(0.0, (s, e) => s + e.debit);
    final tc = entries.fold(0.0, (s, e) => s + e.credit);
    try {
      await printReportPdf(
        buildReportPdf(
          title: 'Measurement vs Payment Ledger',
          from: _from,
          to: _to,
          filters: [
            'Branch: $_branchName',
            if (_search.trim().isNotEmpty) 'Search: "${_search.trim()}"',
          ],
          figures: [
            PdfFigure('Total Debit (Measurements)', rupees(_billed),
                color: pdfPurple),
            PdfFigure('Total Credit (Received)', rupees(_received),
                color: pdfGreen),
            PdfFigure(due >= 0 ? 'Outstanding' : 'Advance', rupees(due.abs()),
                color: due > 0 ? pdfBrick : pdfGreen),
          ],
          tables: [
            PdfTable(
              columns: const [
                PdfCol('Date', width: 52),
                PdfCol('DC No', width: 62),
                PdfCol('Description', flex: 2),
                PdfCol('Type', width: 32),
                PdfCol('Debit', width: 70, numeric: true),
                PdfCol('Credit', width: 70, numeric: true),
                PdfCol('Balance', width: 76, numeric: true),
              ],
              rows: [
                for (final e in entries)
                  () {
                    final dc = e.kind == 'Measurement';
                    final type = dc
                        ? 'DC'
                        : e.kind == 'Received'
                            ? 'RCV'
                            : 'PAY';
                    final typeColor = dc
                        ? pdfPurple
                        : e.kind == 'Received'
                            ? pdfGreen
                            : pdfBrick;
                    return PdfRow([
                      DateFormat('d MMM').format(e.date),
                      e.dcNo.isEmpty ? '—' : e.dcNo,
                      e.mode.isEmpty
                          ? e.particulars
                          : '${e.particulars} (${e.mode})',
                      type,
                      amountOrDash(e.debit),
                      amountOrDash(e.credit),
                      amountOrDash(e.balance.abs()),
                    ], colors: {
                      if (dc) 1: pdfPurple,
                      3: typeColor,
                      4: pdfPurple,
                      5: pdfGreen,
                      6: e.balance > 0 ? pdfBrick : pdfGreen,
                    }, bold: {
                      if (dc) 1,
                      6,
                    });
                  }(),
              ],
              total: PdfRow([
                'TOTAL',
                '',
                '',
                '',
                amountOrDash(td),
                amountOrDash(tc),
                amountOrDash((td - tc).abs()),
              ], colors: {
                4: pdfPurple,
                5: pdfGreen,
                6: td - tc > 0 ? pdfBrick : pdfGreen,
              }),
            ),
          ],
          note: 'Balance in red is still to receive; in green, received in '
              'advance.',
        ),
        name: 'Measurements_vs_Payments_${fileDay(_from)}_${fileDay(_to)}',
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
    final entries = _entries;
    final due = _billed - _received;
    final td = entries.fold(0.0, (s, e) => s + e.debit);
    final tc = entries.fold(0.0, (s, e) => s + e.credit);
    final receipts = _payments.where((p) => p['type'] != 'paid').length;

    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Column(children: [
        ScreenHeader(
            title: 'Mesr vs Payments',
            subtitle: 'What was billed against what was received',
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
            ReportSearchField(
              controller: _searchCtrl,
              hint: 'Search DC or party',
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
                          ReportFigure('Billed', rupees(_billed),
                              note: plural(_measurements.length, 'DC')),
                          ReportFigure('Received', rupees(_received),
                              color: AppColors.green,
                              op: '−',
                              note: plural(receipts, 'payment')),
                          ReportFigure(
                              due >= 0
                                  ? 'Still to receive'
                                  : 'Received in advance',
                              rupees(due.abs()),
                              color:
                                  due > 0 ? AppColors.brick : AppColors.green,
                              op: '=',
                              strong: true),
                        ]),
                      ],
                      tables: [
                        ReportTable(
                          title: 'Ledger',
                          caption:
                              '${plural(entries.length, 'entry', 'entries')}, oldest first',
                          titleCol: 3,
                          keyCol: 4,
                          empty: 'No measurements or payments in these dates.',
                          columns: const [
                            RCol('Date', width: 88),
                            RCol('Type', width: 112),
                            RCol('DC No.', width: 100),
                            RCol('Particulars', flex: 3),
                            RCol('Debit', width: 120, numeric: true),
                            RCol('Credit', width: 120, numeric: true),
                            RCol('Balance', width: 138, numeric: true),
                          ],
                          rows: [
                            for (final e in entries)
                              RRow(
                                  [
                                    _day.format(e.date),
                                    e.kind,
                                    e.dcNo,
                                    e.mode.isEmpty
                                        ? e.particulars
                                        : '${e.particulars} (${e.mode})',
                                    amountOrDash(e.debit),
                                    amountOrDash(e.credit),
                                    _bal(e.balance),
                                  ],
                                  keyCol: e.credit > 0 ? 5 : 4,
                                  colors: {
                                    1: e.kind == 'Measurement'
                                        ? AppColors.ink
                                        : e.kind == 'Received'
                                            ? AppColors.green
                                            : AppColors.brick,
                                    5: AppColors.green,
                                  }),
                          ],
                          total: RRow([
                            '',
                            '',
                            '',
                            'Total',
                            amountOrDash(td),
                            amountOrDash(tc),
                            _bal(td - tc),
                          ], tone: RTone.total),
                        ),
                      ],
                      bottom: const [
                        Text(
                            'Debit: measurements billed. '
                            'Credit: payments received. Dr: still to receive.',
                            style: TextStyle(
                                fontSize: 13, color: AppColors.muted)),
                      ],
                    ),
        ),
      ]),
    );
  }
}
