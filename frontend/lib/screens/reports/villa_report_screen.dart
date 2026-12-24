import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/api_service.dart';
import '../../services/report_pdf.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/report_kit.dart';
import '../../widgets/screen_header.dart';

/// One line of a villa bill: the work of one measurement type in one DC.
class VillaLine {
  final DateTime date;
  final String dcNo, description;
  final double qty, rate;
  const VillaLine(this.date, this.dcNo, this.description, this.qty, this.rate);
  double get amount => qty * rate;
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
      lines.add(VillaLine(date, dc, named('Measurement'), qty, rate));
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

/// Everything measured in one villa of a branch, as a bill.
class VillaReportScreen extends StatefulWidget {
  const VillaReportScreen({super.key});
  @override
  State<VillaReportScreen> createState() => _VillaReportScreenState();
}

class _VillaReportScreenState extends State<VillaReportScreen> {
  List _all = [], _branches = [];
  bool _loading = true, _printing = false;
  String? _error, _branchId, _villa;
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
  /// starting from the branch's first DC so the whole villa shows.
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
      final villas = _villas;
      if (_villa == null || !villas.contains(_villa)) {
        _villa = villas.isEmpty ? null : villas.first;
      }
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

  List get _villaDcs => _all
      .where((m) =>
          _villa != null && _key(m['villaNo']).toLowerCase() == _villa!.toLowerCase())
      .toList();

  /// Widen the dates to cover the villa's first and last DC.
  void _fitDates() {
    final dates = _villaDcs
        .where((m) => m['date'] != null)
        .map((m) => parseDay('${m['date']}'))
        .toList();
    if (dates.isEmpty) return;
    dates.sort();
    final today = DateUtils.dateOnly(DateTime.now());
    _from = dates.first;
    _to = dates.last.isAfter(today) ? dates.last : today;
  }

  List get _shown {
    final end = DateTime(_to.year, _to.month, _to.day, 23, 59, 59);
    return _villaDcs.where((m) {
      if (m['date'] == null) return true;
      final d = parseDay('${m['date']}');
      return !d.isBefore(_from) && !d.isAfter(end);
    }).toList();
  }

  String get _branchName =>
      '${_branches.firstWhere((b) => b['_id'] == _branchId, orElse: () => {'name': ''})['name']}';

  String _qty(double v) => v == 0 ? '–' : _qtyFmt.format(v);
  String _rate(double v) => v == 0 ? '–' : _qtyFmt.format(v);

  Future<void> _print() async {
    final lines = villaLines(_shown);
    final dcs = _shown.length;
    final qty = lines.fold(0.0, (s, l) => s + l.qty);
    final total = lines.fold(0.0, (s, l) => s + l.amount);
    setState(() => _printing = true);
    try {
      await printReportPdf(
        buildReportPdf(
          title: 'Villa Report',
          from: _from,
          to: _to,
          filters: ['Branch: $_branchName', 'Villa: $_villa'],
          figures: [
            PdfFigure('DCs', '$dcs'),
            PdfFigure('Total qty (sft)', _qtyFmt.format(qty)),
            PdfFigure('Total amount', rupees(total),
                color: pdfGreen, strong: true),
          ],
          tables: [
            PdfTable(
              title: '$_branchName, $_villa',
              caption: plural(lines.length, 'line'),
              columns: const [
                PdfCol('No', width: 26, numeric: true),
                PdfCol('DC No', width: 64),
                PdfCol('Date', width: 56),
                PdfCol('Description', flex: 3),
                PdfCol('Qty (sft)', width: 70, numeric: true),
                PdfCol('Rate', width: 52, numeric: true),
                PdfCol('Amount (₹)', width: 84, numeric: true),
              ],
              rows: [
                for (final (i, l) in lines.indexed)
                  PdfRow([
                    '${i + 1}',
                    l.dcNo,
                    _day.format(l.date),
                    l.description,
                    _qty(l.qty),
                    _rate(l.rate),
                    amountOrDash(l.amount),
                  ], colors: l.qty < 0 ? {4: pdfBrick, 6: pdfBrick} : const {}),
              ],
              total: PdfRow(['', '', '', 'Total', _qty(qty), '',
                  amountOrDash(total)]),
              empty: 'No measurements for this villa in these dates.',
            ),
          ],
        ),
        name: 'Villa_${_villa}_${fileDay(_from)}_${fileDay(_to)}'
            .replaceAll(RegExp(r'[^\w-]+'), '_'),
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
    final shown = _shown;
    final lines = villaLines(shown);
    final qty = lines.fold(0.0, (s, l) => s + l.qty);
    final total = lines.fold(0.0, (s, l) => s + l.amount);
    final villas = _villas;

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
            ReportFigure('DCs', '${shown.length}'),
            ReportFigure('Total qty (sft)', _qtyFmt.format(qty)),
            ReportFigure('Total amount', rupees(total),
                color: AppColors.green, strong: true),
          ]),
        ],
        tables: [
          ReportTable(
            title: '$_branchName, $_villa',
            caption: '${plural(lines.length, 'line')}, oldest first',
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
              for (final (i, l) in lines.indexed)
                RRow([
                  '${i + 1}',
                  l.dcNo,
                  _day.format(l.date),
                  l.description,
                  _qty(l.qty),
                  _rate(l.rate),
                  rupees(l.amount),
                ],
                    colors: l.qty < 0
                        ? {4: AppColors.brick, 6: AppColors.brick}
                        : const {}),
            ],
            total: RRow(['', '', '', 'Total', _qty(qty), '', rupees(total)],
                tone: RTone.total, colors: {6: AppColors.green}),
          ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Column(children: [
        ScreenHeader(
            title: 'Villa Report',
            subtitle: 'Everything measured in one villa, DC by DC',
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
                _villa = null;
                _load();
              },
            ),
            ReportDropdown<String?>(
              icon: Icons.home_outlined,
              value: villas.contains(_villa) ? _villa : null,
              items: [
                if (!villas.contains(_villa))
                  const DropdownMenuItem(value: null, child: Text('No villas')),
                for (final v in villas)
                  DropdownMenuItem(value: v, child: Text(v)),
              ],
              onChanged: (v) {
                if (v == null) return;
                setState(() {
                  _villa = v;
                  _fitDates();
                });
              },
            ),
          ],
          actions: [
            ReportPrintButton(
                onPressed: _loading || _villa == null ? null : _print,
                busy: _printing),
          ],
        ),
        Expanded(child: body),
      ]),
    );
  }
}
