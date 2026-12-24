import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/api_service.dart';
import '../../services/report_pdf.dart';
import '../../services/save_file.dart';
import '../../services/xlsx.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/report_kit.dart';
import '../../widgets/screen_header.dart';

/// One line of a villa bill: the work of one measurement type in one DC.
class VillaLine {
  final DateTime date;
  final String dcNo, description;
  final double qty, rate;
  final double? _amount;
  const VillaLine(this.date, this.dcNo, this.description, this.qty, this.rate,
      {double? amount})
      : _amount = amount;

  /// Qty × rate, or the DC's saved amount when it has no rows to work from.
  double get amount => _amount ?? qty * rate;
}

/// Turns a villa's measurements (DCs) into bill lines, oldest first.
///
/// Inside rows are added up by measurement type. Openings (open rows) are
/// taken off the type when the DC has only one; otherwise they get their
/// own "Less openings" line, so the DC still adds up to its net quantity.
List<VillaLine> villaLines(List measurements) {
  double n(dynamic v) => (v as num?)?.toDouble() ?? 0;
  final sorted = [...measurements]..sort((a, b) {
      final d = '${a['date']}'.compareTo('${b['date']}');
      return d != 0 ? d : '${a['dcNo']}'.compareTo('${b['dcNo']}');
    });
  final lines = <VillaLine>[];
  for (final m in sorted) {
    final date = m['date'] == null ? DateTime(2000) : parseDay('${m['date']}');
    final dc = '${m['dcNo'] ?? ''}';
    final rate = n(m['amount']);
    final floor = '${m['floor'] ?? ''}'.trim();
    String named(String s) => floor.isEmpty ? s : '$s $floor';

    final byType = <String, double>{};
    var openings = 0.0;
    for (final r in (m['rows'] as List? ?? const [])) {
      if (r['type'] == 'open') {
        openings += n(r['total']);
        continue;
      }
      final t = '${r['measurementTypeName'] ?? ''}'.trim();
      final key = t.isEmpty ? 'Measurement' : t;
      byType[key] = (byType[key] ?? 0) + n(r['total']);
    }
    if (byType.isEmpty) {
      // A DC saved without rows: show its value from the saved total
      final qty = rate > 0 ? n(m['totalAmount']) / rate : 0.0;
      lines.add(VillaLine(date, dc, named('Measurement'), qty, rate,
          amount: n(m['totalAmount'])));
      continue;
    }
    if (byType.length == 1 && openings != 0) {
      final k = byType.keys.first;
      byType[k] = byType[k]! - openings;
      openings = 0;
    }
    for (final e in byType.entries) {
      lines.add(VillaLine(date, dc, named(e.key), e.value, rate));
    }
    if (openings != 0) {
      lines.add(VillaLine(date, dc, 'Less openings', -openings, rate));
    }
  }
  return lines;
}

/// One villa's figures for the summary.
class VillaTotals {
  final String villa;
  final int dcs;
  final List<VillaLine> lines;
  VillaTotals(this.villa, this.dcs, this.lines);
  double get qty => lines.fold(0.0, (s, l) => s + l.qty);
  double get amount => lines.fold(0.0, (s, l) => s + l.amount);
}

double _r2(double v) => (v * 100).roundToDouble() / 100;

/// The Excel workbook: a summary sheet of every villa first (when there is
/// more than one), then one sheet per villa laid out like the site's sheet.
Uint8List buildVillaXlsx({
  required String branch,
  required DateTime from,
  required DateTime to,
  required List<VillaTotals> villas,
}) {
  final day = DateFormat('dd-MM-yyyy');
  final period = 'Measurements from ${periodText(from, to)}';
  final sheets = <XSheet>[];

  if (villas.length > 1) {
    final sum = XSheet('Summary', [7, 26, 8, 14, 18]);
    sum.add([XCell('${branch.toUpperCase()} - ALL VILLAS', XStyle.title)]);
    sum.merges.add('A1:E1');
    sum.add([XCell(period, XStyle.note)]);
    sum.add([
      for (final h in ['NO', 'VILLA', 'DCS', 'QTY. S.FT', 'AMOUNT'])
        XCell(h, XStyle.head)
    ]);
    final first = sum.rows.length + 1;
    for (final (i, v) in villas.indexed) {
      sum.add([
        XCell(i + 1, XStyle.count),
        XCell(v.villa),
        XCell(v.dcs, XStyle.count),
        XCell(_r2(v.qty), XStyle.number),
        XCell(_r2(v.amount), XStyle.number),
      ]);
    }
    final last = sum.rows.length;
    final qty = villas.fold(0.0, (s, v) => s + v.qty);
    final amt = villas.fold(0.0, (s, v) => s + v.amount);
    sum.add([
      const XCell('', XStyle.totalText),
      const XCell('TOTAL', XStyle.totalText),
      XCell.formula('SUM(C$first:C$last)',
          villas.fold<int>(0, (s, v) => s + v.dcs), XStyle.totalText),
      XCell.formula('SUM(D$first:D$last)', _r2(qty)),
      XCell.formula('SUM(E$first:E$last)', _r2(amt)),
    ]);
    sheets.add(sum);
  }

  for (final v in villas) {
    final sh = XSheet(v.villa, [6, 11, 12, 30, 12, 9, 15]);
    sh.add([
      XCell('${branch.toUpperCase()} - ${v.villa.toUpperCase()}', XStyle.title)
    ]);
    sh.merges.add('A1:G1');
    sh.add([XCell(period, XStyle.note)]);
    sh.add([
      for (final h in [
        'NUM',
        'DC NO',
        'DATE',
        'DESCRIPTION',
        'QTY. S.FT',
        'RATE',
        'AMOUNT'
      ])
        XCell(h, XStyle.head)
    ]);
    final first = sh.rows.length + 1;
    for (final (i, l) in v.lines.indexed) {
      final r = sh.rows.length + 1;
      sh.add([
        XCell(i + 1, XStyle.count),
        XCell(l.dcNo),
        XCell(day.format(l.date)),
        XCell(l.description),
        XCell(_r2(l.qty), XStyle.number),
        XCell(l.rate, XStyle.number),
        XCell.formula('E$r*F$r', _r2(l.amount), XStyle.number),
      ]);
    }
    final last = sh.rows.length;
    final any = last >= first;
    sh.add([
      for (var i = 0; i < 3; i++) const XCell('', XStyle.totalText),
      const XCell('TOTAL', XStyle.totalText),
      any
          ? XCell.formula('SUM(E$first:E$last)', _r2(v.qty))
          : const XCell(0, XStyle.totalNumber),
      const XCell('', XStyle.totalText),
      any
          ? XCell.formula('SUM(G$first:G$last)', _r2(v.amount))
          : const XCell(0, XStyle.totalNumber),
    ]);
    sheets.add(sh);
  }
  return buildXlsx(sheets);
}

const _allVillas = '\u0000all';

/// Everything measured in the villas of a branch: all villas with a summary,
/// or one villa as a bill.
class VillaReportScreen extends StatefulWidget {
  const VillaReportScreen({super.key});
  @override
  State<VillaReportScreen> createState() => _VillaReportScreenState();
}

class _VillaReportScreenState extends State<VillaReportScreen> {
  List _all = [], _branches = [];
  bool _loading = true, _printing = false, _exporting = false;
  String? _error, _branchId;
  String _villa = _allVillas;
  late DateTime _from, _to;
  int _request = 0;

  static final _day = DateFormat('d MMM yy');
  static final _qtyFmt = NumberFormat('#,##,##0.00', 'en_IN');

  @override
  void initState() {
    super.initState();
    _to = DateUtils.dateOnly(DateTime.now());
    _from = DateTime(_to.year, _to.month, 1);
    _loadBranches();
  }

  Future<void> _loadBranches() async {
    final res = await ApiService.get('/branches',
        params: {'isActive': 'true', 'limit': '1000'});
    if (!mounted) return;
    final list = res['data'] as List? ?? [];
    setState(() {
      _branches = list;
      if (res['success'] != true) _error = '${res['message']}';
    });
    if (list.isNotEmpty) {
      _branchId = list.first['_id'] as String?;
      _load();
    } else {
      setState(() => _loading = false);
    }
  }

  /// Loads every measurement of the branch; dates are then picked locally,
  /// starting from the first DC so every villa shows in full.
  Future<void> _load() async {
    final request = ++_request;
    setState(() => _loading = true);
    final res = await ApiService.get('/measurements', params: {
      'branch': _branchId!,
      'limit': '10000',
    });
    if (!mounted || request != _request) return;
    setState(() {
      _error = res['success'] == true ? null : '${res['message']}';
      _all = res['data'] ?? [];
      if (!_isAll && !_villas.contains(_villa)) _villa = _allVillas;
      _fitDates();
      _loading = false;
    });
  }

  static String _key(dynamic v) => '${v ?? ''}'.trim();

  /// Villa numbers of this branch, in natural order (Villa 2 before Villa 10).
  List<String> get _villas {
    final seen = <String, String>{};
    for (final m in _all) {
      final v = _key(m['villaNo']);
      if (v.isNotEmpty) seen.putIfAbsent(v.toLowerCase(), () => v);
    }
    return seen.values.toList()..sort(_natural);
  }

  static int _natural(String a, String b) {
    final re = RegExp(r'\d+');
    final na = int.tryParse(re.firstMatch(a)?.group(0) ?? '');
    final nb = int.tryParse(re.firstMatch(b)?.group(0) ?? '');
    final pa = a.replaceAll(re, ''), pb = b.replaceAll(re, '');
    if (na != null && nb != null && pa.toLowerCase() == pb.toLowerCase()) {
      return na.compareTo(nb);
    }
    return a.toLowerCase().compareTo(b.toLowerCase());
  }

  bool get _isAll => _villa == _allVillas;

  /// The villas on show: every villa, or the one picked.
  List<String> get _picked => _isAll ? _villas : [_villa];

  List _dcsOf(String villa) => _all
      .where((m) => _key(m['villaNo']).toLowerCase() == villa.toLowerCase())
      .toList();

  /// Widen the dates to cover the first and last DC on show.
  void _fitDates() {
    final dates = [
      for (final v in _picked)
        for (final m in _dcsOf(v))
          if (m['date'] != null) parseDay('${m['date']}')
    ]..sort();
    if (dates.isEmpty) return;
    final today = DateUtils.dateOnly(DateTime.now());
    _from = dates.first;
    _to = dates.last.isAfter(today) ? dates.last : today;
  }

  List _inDates(List dcs) {
    final end = DateTime(_to.year, _to.month, _to.day, 23, 59, 59);
    return dcs.where((m) {
      if (m['date'] == null) return true;
      final d = parseDay('${m['date']}');
      return !d.isBefore(_from) && !d.isAfter(end);
    }).toList();
  }

  List<VillaTotals> get _totals => [
        for (final v in _picked)
          () {
            final dcs = _inDates(_dcsOf(v));
            return VillaTotals(v, dcs.length, villaLines(dcs));
          }(),
      ];

  String get _branchName => '${_branches.firstWhere(
        (b) => b['_id'] == _branchId,
        orElse: () => {'name': ''},
      )['name']}';

  String get _villaLabel => _isAll ? 'All villas' : _villa;

  String get _fileBase =>
      'Villa_${_branchName}_${_isAll ? 'All' : _villa}_${fileDay(_from)}_${fileDay(_to)}'
          .replaceAll(RegExp(r'[^\w-]+'), '_');

  String _qty(double v) => v == 0 ? '–' : _qtyFmt.format(v);

  // ── Export ────────────────────────────────────────────────────────────────

  Future<void> _excel() async {
    setState(() => _exporting = true);
    try {
      final bytes = buildVillaXlsx(
          branch: _branchName, from: _from, to: _to, villas: _totals);
      await saveFile(bytes, name: '$_fileBase.xlsx', mime: xlsxMime);
    } catch (e) {
      if (mounted) {
        showSnack(context, 'The Excel file was not created: $e', error: true);
      }
    }
    if (mounted) setState(() => _exporting = false);
  }

  PdfTable _pdfVilla(VillaTotals v, {bool newPage = false}) => PdfTable(
        title: '$_branchName, ${v.villa}',
        caption: '${plural(v.dcs, 'DC')}, ${plural(v.lines.length, 'line')}',
        newPage: newPage,
        columns: const [
          PdfCol('No', width: 24, numeric: true),
          PdfCol('DC No', width: 62),
          PdfCol('Date', width: 54),
          PdfCol('Description', flex: 3),
          PdfCol('Qty (sft)', width: 66, numeric: true),
          PdfCol('Rate', width: 48, numeric: true),
          PdfCol('Amount (₹)', width: 82, numeric: true),
        ],
        rows: [
          for (final (i, l) in v.lines.indexed)
            PdfRow([
              '${i + 1}',
              l.dcNo,
              _day.format(l.date),
              l.description,
              _qty(l.qty),
              _qty(l.rate),
              amountOrDash(l.amount),
            ], colors: l.qty < 0 ? {4: pdfBrick, 6: pdfBrick} : const {}),
        ],
        total: PdfRow(
            ['', '', '', 'Total', _qty(v.qty), '', amountOrDash(v.amount)]),
        empty: 'No measurements for this villa in these dates.',
      );

  Future<void> _print() async {
    final totals = _totals;
    final dcs = totals.fold<int>(0, (s, v) => s + v.dcs);
    final qty = totals.fold(0.0, (s, v) => s + v.qty);
    final amt = totals.fold(0.0, (s, v) => s + v.amount);
    setState(() => _printing = true);
    try {
      await printReportPdf(
        buildReportPdf(
          title: 'Villa Report',
          from: _from,
          to: _to,
          filters: ['Branch: $_branchName', 'Villa: $_villaLabel'],
          figures: [
            if (_isAll) PdfFigure('Villas', '${totals.length}'),
            PdfFigure('DCs', '$dcs'),
            PdfFigure('Total qty (sft)', _qtyFmt.format(qty)),
            PdfFigure('Total amount', rupees(amt),
                color: pdfGreen, strong: true),
          ],
          tables: [
            if (_isAll)
              PdfTable(
                title: 'Summary',
                caption: plural(totals.length, 'villa'),
                columns: const [
                  PdfCol('No', width: 24, numeric: true),
                  PdfCol('Villa', flex: 3),
                  PdfCol('DCs', width: 44, numeric: true),
                  PdfCol('Qty (sft)', width: 80, numeric: true),
                  PdfCol('Amount (₹)', width: 96, numeric: true),
                ],
                rows: [
                  for (final (i, v) in totals.indexed)
                    PdfRow([
                      '${i + 1}',
                      v.villa,
                      '${v.dcs}',
                      _qty(v.qty),
                      amountOrDash(v.amount),
                    ]),
                ],
                total:
                    PdfRow(['', 'Total', '$dcs', _qty(qty), amountOrDash(amt)]),
              ),
            for (final v in totals) _pdfVilla(v, newPage: _isAll),
          ],
        ),
        name: _fileBase,
      );
    } catch (e) {
      if (mounted) {
        showSnack(context, 'The PDF was not created: $e', error: true);
      }
    }
    if (mounted) setState(() => _printing = false);
  }

  // ── Screen ────────────────────────────────────────────────────────────────

  ReportTable _villaTable(VillaTotals v) => ReportTable(
        title: _isAll ? v.villa : '$_branchName, ${v.villa}',
        caption: '${plural(v.dcs, 'DC')}, oldest first',
        titleCol: 3,
        keyCol: 6,
        empty: 'No measurements for this villa in these dates.',
        columns: const [
          RCol('No', width: 44, numeric: true),
          RCol('DC No', width: 96),
          RCol('Date', width: 92),
          RCol('Description', flex: 3),
          RCol('Qty (sft)', width: 110, numeric: true),
          RCol('Rate', width: 80, numeric: true),
          RCol('Amount', width: 140, numeric: true),
        ],
        rows: [
          for (final (i, l) in v.lines.indexed)
            RRow([
              '${i + 1}',
              l.dcNo,
              _day.format(l.date),
              l.description,
              _qty(l.qty),
              _qty(l.rate),
              rupees(l.amount),
            ],
                colors: l.qty < 0
                    ? {4: AppColors.brick, 6: AppColors.brick}
                    : const {}),
        ],
        total: RRow(['', '', '', 'Total', _qty(v.qty), '', rupees(v.amount)],
            tone: RTone.total, colors: {6: AppColors.green}),
      );

  @override
  Widget build(BuildContext context) {
    final villas = _villas;
    final totals = _loading ? <VillaTotals>[] : _totals;
    final dcs = totals.fold<int>(0, (s, v) => s + v.dcs);
    final qty = totals.fold(0.0, (s, v) => s + v.qty);
    final amt = totals.fold(0.0, (s, v) => s + v.amount);
    final ready = !_loading && _error == null && villas.isNotEmpty;

    Widget body;
    if (_loading) {
      body = const AppLoader();
    } else if (_error != null) {
      body = ReportBody(
          top: [ReportMessage(_error!, icon: Icons.cloud_off_rounded)]);
    } else if (_branches.isEmpty) {
      body = const ReportBody(top: [
        ReportMessage('Add a branch first; villas are listed by branch.',
            icon: Icons.store_outlined)
      ]);
    } else if (villas.isEmpty) {
      body = const ReportBody(top: [
        ReportMessage(
            'No measurements in this branch have a villa number. '
            'Enter the villa number on a measurement to see it here.',
            icon: Icons.home_outlined)
      ]);
    } else {
      body = ReportBody(
        top: [
          FigureStrip([
            if (_isAll) ReportFigure('Villas', '${totals.length}'),
            ReportFigure('DCs', '$dcs'),
            ReportFigure('Total qty (sft)', _qtyFmt.format(qty)),
            ReportFigure('Total amount', rupees(amt),
                color: AppColors.green, strong: true),
          ]),
        ],
        tables: [
          if (_isAll)
            ReportTable(
              title: 'Summary of $_branchName',
              caption: plural(totals.length, 'villa'),
              titleCol: 1,
              keyCol: 4,
              columns: const [
                RCol('No', width: 44, numeric: true),
                RCol('Villa', flex: 3),
                RCol('DCs', width: 80, numeric: true),
                RCol('Qty (sft)', width: 130, numeric: true),
                RCol('Amount', width: 150, numeric: true),
              ],
              rows: [
                for (final (i, v) in totals.indexed)
                  RRow([
                    '${i + 1}',
                    v.villa,
                    '${v.dcs}',
                    _qty(v.qty),
                    rupees(v.amount),
                  ]),
              ],
              total: RRow(['', 'Total', '$dcs', _qty(qty), rupees(amt)],
                  tone: RTone.total, colors: {4: AppColors.green}),
            ),
          for (final v in totals) _villaTable(v),
        ],
      );
    }

    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Column(children: [
        ScreenHeader(
            title: 'Villa Report',
            subtitle: 'Everything measured in each villa, DC by DC',
            onRefresh: _branchId == null ? null : _load),
        ReportFilterBar(
          from: _from,
          to: _to,
          presets: const [
            ReportPreset.month,
            ReportPreset.lastMonth,
            ReportPreset.year
          ],
          onPeriod: (a, b) => setState(() {
            _from = a;
            _to = b;
          }),
          extra: [
            ReportDropdown<String?>(
              icon: Icons.store_outlined,
              value: _branchId,
              items: [
                if (_branchId == null)
                  const DropdownMenuItem(
                      value: null, child: Text('Choose a branch')),
                for (final b in _branches)
                  DropdownMenuItem(
                      value: b['_id'] as String, child: Text('${b['name']}')),
              ],
              onChanged: (v) {
                if (v == null || v == _branchId) return;
                _branchId = v;
                _villa = _allVillas;
                _load();
              },
            ),
            ReportDropdown<String>(
              icon: Icons.home_outlined,
              value: _isAll || villas.contains(_villa) ? _villa : _allVillas,
              items: [
                const DropdownMenuItem(
                    value: _allVillas, child: Text('All villas')),
                for (final v in villas)
                  DropdownMenuItem(value: v, child: Text(v)),
              ],
              onChanged: (v) => setState(() {
                _villa = v;
                _fitDates();
              }),
            ),
          ],
          actions: [
            ReportPrintButton(
              onPressed: ready ? _excel : null,
              busy: _exporting,
              label: 'Excel',
              busyLabel: 'Creating file',
              icon: Icons.table_view_outlined,
              primary: false,
            ),
            ReportPrintButton(
                onPressed: ready ? _print : null, busy: _printing),
          ],
        ),
        Expanded(child: body),
      ]),
    );
  }
}
