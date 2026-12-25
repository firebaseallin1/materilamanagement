import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../services/report_pdf.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/report_kit.dart';
import '../../widgets/screen_header.dart';
import '../transactions/payment_screen.dart' show splitLabourPayment;

const _atBorder = AppColors.line;
const _paidColor = AppColors.green;
const _debitColor = Color(0xFF7C3AED);

class AttendanceReportScreen extends StatelessWidget {
  const AttendanceReportScreen({super.key});
  @override
  Widget build(BuildContext context) => const Scaffold(
        backgroundColor: AppColors.paper,
        body: Column(children: [
          ScreenHeader(
              title: 'Attendance Report',
              subtitle: 'Days worked, overtime and wages for each employee'),
          Expanded(child: _AttReportView()),
        ]),
      );
}

class _AttReportView extends StatefulWidget {
  const _AttReportView();
  @override
  State<_AttReportView> createState() => _AttReportViewState();
}

class _AttReportViewState extends State<_AttReportView> {
  List _items = [], _branches = [], _payments = [], _summary = [];
  bool _loading = false;
  late DateTime _from, _to;
  String? _branchId, _filterEmployeeId;
  String? _labourType; // null=All, 'ot'=OT Labour, 'normal'=Normal Labour

  // User credit: non-admin always sees own allocated employees + own expenses.
  // Admin sees all employees, or picks a user to view that user's credit.
  List _users = [];
  String? _userFilter;
  Map? _ledger;

  static final _dateFmt = DateFormat('dd MMM yy');
  static final _amtFmt = NumberFormat('#,##0.00');

  bool get _isAdmin => context.read<AuthService>().isAdmin;
  bool get _userMode => !_isAdmin || _userFilter != null;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final sun = now.weekday % 7;
    _from = DateTime(now.year, now.month, now.day - sun);
    _to = _from.add(const Duration(days: 6));
    _loadBranches();
    if (_isAdmin) _loadUsers();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _loadUsers() async {
    final res = await ApiService.get('/users');
    if (mounted) setState(() => _users = res['data'] ?? []);
  }

  Future<void> _loadBranches() async {
    final res = await ApiService.get('/branches',
        params: {'isActive': 'true', 'limit': '1000'});
    if (mounted) setState(() => _branches = res['data'] ?? []);
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    final fromStr = DateFormat('yyyy-MM-dd').format(_from);
    final toStr = DateFormat('yyyy-MM-dd').format(_to);
    final params = <String, String>{
      'from': fromStr,
      'to': '${toStr}T23:59:59',
      'limit': '5000',
    };
    if (_branchId != null) params['branch'] = _branchId!;
    if (_filterEmployeeId != null) params['employee'] = _filterEmployeeId!;
    // Fetch all labour payments without date filter; period-based filtering
    // is done client-side in _periodPayments so that payments recorded after
    // the period end (e.g. paying last week's wages today) are still captured.
    // Wages paid: labour payments, plus older payments from Outstanding
    // that named an employee but were saved without a category
    final payParams = <String, String>{
      'type': 'paid',
      'limit': '5000',
    };
    if (_branchId != null) payParams['branch'] = _branchId!;
    final summaryParams = <String, String>{
      'from': fromStr,
      'to': '${toStr}T23:59:59',
    };
    if (_branchId != null) summaryParams['branch'] = _branchId!;
    final ledgerParams = <String, String>{'from': fromStr, 'to': toStr};
    if (_isAdmin && _userFilter != null) ledgerParams['user'] = _userFilter!;
    final userMode = _userMode;
    final results = await Future.wait([
      ApiService.get('/attendance', params: params),
      ApiService.get('/payments', params: payParams),
      ApiService.get('/attendance/summary', params: summaryParams),
      if (userMode)
        ApiService.get('/user-expenses/ledger', params: ledgerParams),
    ]);
    if (!mounted) return;
    Map? ledger;
    if (userMode) {
      if (results[3]['success'] == true) {
        ledger = results[3]['data'] as Map?;
      } else {
        showSnack(
            context, results[3]['message'] ?? 'Failed to load user credit',
            error: true);
      }
    }
    // In user mode, show only the user's allocated employees' attendance
    final all = userMode
        ? List.from(ledger?['attendance'] ?? []).where((a) {
            if (_branchId != null && a['branch']?['_id'] != _branchId) {
              return false;
            }
            return _filterEmployeeId == null ||
                a['employee']?['_id'] == _filterEmployeeId;
          }).toList()
        : List.from(results[0]['data'] ?? []);
    final filtered = all.where((item) {
      final dateStr = (item['date'] ?? '').toString();
      if (dateStr.length < 10) return false;
      final dp = dateStr.substring(0, 10);
      return dp.compareTo(fromStr) >= 0 && dp.compareTo(toStr) <= 0;
    }).toList();
    _payments = List.from(results[1]['data'] ?? []).where((p) {
      final cat = p['category'];
      if (cat == 'labor') return true;
      return (cat == null || cat == 'other') && p['employee'] != null;
    }).toList();
    // Admins see every week: all attendance (which also lets older
    // combined payments be matched to their employees) and all payments
    // made to users. A user payment has no branch, so it is not filtered.
    List allAtt = const [];
    Map userPays = const {};
    if (_isAdmin) {
      final more = await Future.wait([
        ApiService.get('/attendance', params: {
          'limit': '50000',
          if (_branchId != null) 'branch': _branchId!,
        }),
        ApiService.get('/payments', params: {
          'category': 'user',
          'type': 'paid',
          'limit': '5000',
        }),
      ]);
      allAtt = List.from(more[0]['data'] ?? []);
      userPays = more[1];
    }
    final payAtt = _isAdmin ? allAtt : await _loadUnlinkedAttendance();
    if (!mounted) return;
    setState(() {
      _items = filtered;
      _payAttendance = payAtt;
      _allAtt = allAtt;
      _allUserPays = List.from(userPays['data'] ?? []);
      _userPays = List.from(userPays['data'] ?? []).where((p) {
        final day = '${p['periodTo'] ?? p['date'] ?? ''}';
        if (day.length < 10) return false;
        final d = day.substring(0, 10);
        return d.compareTo(fromStr) >= 0 && d.compareTo(toStr) <= 0;
      }).toList();
      _summary = List.from(results[2]['data'] ?? []);
      _ledger = ledger;
      _loading = false;
    });
  }

  /// Attendance covering the periods of combined payments with no shares.
  List _payAttendance = [];

  /// Every attendance record and every payment to a user, for the weekly
  /// By employee books (admins only).
  List _allAtt = [], _allUserPays = [];

  static DateTime _sunday(DateTime d) =>
      DateTime(d.year, d.month, d.day - d.weekday % 7);

  /// The day an API date stands for (its YYYY-MM-DD part).
  static DateTime? _dayOf(dynamic iso) {
    final s = '${iso ?? ''}';
    return s.length < 10 ? null : DateTime.tryParse(s.substring(0, 10));
  }

  /// Week by week, oldest first: who worked or was paid in each week, with
  /// each one's balance carried on from the weeks before. A payment belongs
  /// to the week it is for (its period start), as on the Payments screen.
  List<_WeekBook> get _weekBooks {
    final byUser = _employeeUser;
    final pickedUser = _userMode ? _userFilter : null;
    final usersById = {for (final u in _users) '${u['_id']}': u as Map};
    String userLabel(Map u) => '${u['name'] ?? ''} (${u['userId'] ?? ''})';

    final weeks = <DateTime, _WeekBook>{};
    _WeekBook week(DateTime day) {
      final s = _sunday(day);
      return weeks.putIfAbsent(s, () => _WeekBook(s));
    }

    // The line an employee's wages and payments go to
    _PartyRow? line(_WeekBook w, String empId, String empLabel) {
      final user = byUser[empId];
      if (pickedUser != null && '${user?['_id']}' != pickedUser) return null;
      final key = user == null ? 'e:$empId' : 'u:${user['_id']}';
      return w.rows.putIfAbsent(
          key,
          () => user == null
              ? _PartyRow(label: empLabel)
              : _PartyRow(label: userLabel(user), user: true));
    }

    final empNames = <String, String>{};
    for (final a in _allAtt) {
      if (_labourType == 'ot' && a['otEnabled'] != true) continue;
      if (_labourType == 'normal' && a['otEnabled'] == true) continue;
      final emp = a['employee'];
      if (emp is! Map) continue;
      final day = _dayOf(a['date']);
      if (day == null) continue;
      final id = '${emp['_id']}';
      final code = '${emp['empCode'] ?? ''}';
      final label = code.isEmpty ? '${emp['name']}' : '${emp['name']} ($code)';
      empNames[id] = label;
      final w = week(day);
      final r = line(w, id, label);
      if (r == null) continue;
      if (a['isPresent'] == true) {
        r.present++;
      } else {
        r.absent++;
      }
      r.ot += ((a['otHours'] ?? 0) as num).toDouble();
      r.debit += _earn(a as Map);
      r.ids.add(id);
    }

    for (final p in _payments) {
      final m = p as Map;
      final day = _dayOf(m['periodFrom']) ?? _dayOf(m['date']);
      if (day == null) continue;
      final w = week(day);
      final shares = _paymentShares(m);
      if (shares.isEmpty) {
        if (pickedUser == null) {
          w.unassigned += ((m['amount'] ?? 0) as num).toDouble();
        }
        continue;
      }
      for (final (id, amount) in shares) {
        final r = line(w, id, empNames[id] ?? '${m['partyName'] ?? ''}');
        if (r == null) continue;
        r.credit = (r.credit ?? 0) + amount;
      }
    }

    for (final p in _allUserPays) {
      final m = p as Map;
      final uid = '${(m['user'] is Map ? m['user']['_id'] : m['user']) ?? ''}';
      if (uid.isEmpty || (pickedUser != null && uid != pickedUser)) continue;
      final day = _dayOf(m['periodFrom']) ??
          _dayOf(m['periodTo']) ??
          _dayOf(m['date']);
      if (day == null) continue;
      final u = usersById[uid];
      final r = week(day).rows.putIfAbsent(
          'u:$uid',
          () => _PartyRow(
              label: u == null ? '${m['partyName'] ?? ''}' : userLabel(u),
              user: true));
      r.credit = (r.credit ?? 0) + ((m['amount'] ?? 0) as num).toDouble();
    }

    // Carry each line's balance from week to week
    final list = weeks.values.toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    final carried = <String, double>{};
    for (final w in list) {
      for (final e in w.rows.entries) {
        e.value.brought = carried[e.key] ?? 0;
        e.value.employees = e.value.ids.length;
        carried[e.key] = e.value.balance;
      }
    }
    return list.where((w) => w.rows.isNotEmpty || w.unassigned > 0).toList();
  }

  static final _weekDay = DateFormat('d MMM');
  static final _weekYear = DateFormat('d MMM yyyy');
  static String _weekTitle(DateTime s) =>
      '${_weekDay.format(s)} – ${_weekYear.format(s.add(const Duration(days: 6)))}';

  /// Payments made to users for these dates (the week each one settles).
  List _userPays = [];

  /// Each user's payments in these dates, by user id.
  Map<String, double> get _userPaid {
    final map = <String, double>{};
    for (final p in _userPays) {
      final id = '${(p['user'] is Map ? p['user']['_id'] : p['user']) ?? ''}';
      if (id.isEmpty) continue;
      map[id] = (map[id] ?? 0) + ((p['amount'] ?? 0) as num).toDouble();
    }
    return map;
  }

  double get _userPaidTotal =>
      _userPaid.values.fold(0.0, (a, b) => a + b);

  /// Which user an employee is paid through, by employee id.
  Map<String, Map> get _employeeUser {
    final map = <String, Map>{};
    for (final u in _users) {
      for (final e in (u['employees'] as List? ?? const [])) {
        final id = (e is Map ? e['_id'] : e)?.toString();
        if (id != null) map[id] = u as Map;
      }
    }
    return map;
  }

  /// The rows of the By employee table. An employee paid through a user is
  /// shown in that user's row, against the payments made to the user; any
  /// other employee has their own row, against their labour payments.
  /// When one user is picked, their employees are listed and the user's
  /// payments are a line of their own ([_PartyRow.paidToUser]).
  List<_PartyRow> get _partyRows {
    final empPaid = _empPayments;
    final summary = _empSummary;
    if (_userMode) {
      return [
        for (final e in summary.entries)
          _PartyRow(
            label: _empLabel(e.value),
            present: e.value['presentDays'] as int,
            absent: e.value['absentDays'] as int,
            ot: e.value['otHours'] as double,
            debit: e.value['earnings'] as double,
            credit: null,
          ),
      ];
    }
    final byUser = _employeeUser;
    final userPaid = _userPaid;
    final rows = <String, _PartyRow>{};
    for (final e in summary.entries) {
      final s = e.value;
      final user = byUser[e.key];
      final key = user == null ? 'e:${e.key}' : 'u:${user['_id']}';
      final row = rows.putIfAbsent(
          key,
          () => user == null
              ? _PartyRow(label: _empLabel(s))
              : _PartyRow(
                  label: '${user['name'] ?? ''} (${user['userId'] ?? ''})',
                  user: true,
                  credit: userPaid['${user['_id']}'] ?? 0.0,
                ));
      row.present += s['presentDays'] as int;
      row.absent += s['absentDays'] as int;
      row.ot += s['otHours'] as double;
      row.debit += s['earnings'] as double;
      row.employees++;
      row.credit = (row.credit ?? 0) + (empPaid[e.key] ?? 0.0);
    }
    // A user paid in these dates whose employees did not work in them
    for (final u in _users) {
      final paid = userPaid['${u['_id']}'] ?? 0.0;
      if (paid <= 0 || rows.containsKey('u:${u['_id']}')) continue;
      rows['u:${u['_id']}'] = _PartyRow(
          label: '${u['name'] ?? ''} (${u['userId'] ?? ''})',
          user: true,
          credit: paid);
    }
    return rows.values.toList()
      ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
  }

  /// All credit in the table: each line's payments, plus the picked user's.
  double _creditTotal(List<_PartyRow> rows) =>
      rows.fold(0.0, (s, r) => s + (r.credit ?? 0)) + _pickedUserPaid;

  /// What the picked user was paid in these dates.
  double get _pickedUserPaid =>
      _userMode ? ((_ledger?['paidTotal'] ?? 0) as num).toDouble() : 0;

  /// Expenses the picked user paid from their own pocket in these dates.
  double get _pickedUserExpenses =>
      _userMode ? ((_ledger?['expenseTotal'] ?? 0) as num).toDouble() : 0;

  /// Wages, plus the picked user's expenses, which the user is owed too.
  double get _debitTotal => _totalEarnings + _pickedUserExpenses;

  String get _pickedUserLabel =>
      '${_ledger?['user']?['name'] ?? 'user'} (${_ledger?['user']?['userId'] ?? ''})';

  static bool _unlinked(Map p) =>
      p['employee'] == null &&
      (p['employees'] as List? ?? const []).isEmpty &&
      p['periodFrom'] != null &&
      p['periodTo'] != null;

  Future<List> _loadUnlinkedAttendance() async {
    DateTime? lo, hi;
    for (final p in _periodPayments) {
      if (!_unlinked(p as Map)) continue;
      final a = DateTime.tryParse('${p['periodFrom']}')?.toLocal();
      final b = DateTime.tryParse('${p['periodTo']}')?.toLocal();
      if (a == null || b == null) continue;
      if (lo == null || a.isBefore(lo)) lo = a;
      if (hi == null || b.isAfter(hi)) hi = b;
    }
    if (lo == null || hi == null) return const [];
    final f = DateFormat('yyyy-MM-dd');
    final res = await ApiService.get('/attendance', params: {
      'from': f.format(lo),
      'to': '${f.format(hi)}T23:59:59',
      'limit': '5000',
      if (_branchId != null) 'branch': _branchId!,
    });
    return List.from(res['data'] ?? []);
  }

  // ── Summaries ─────────────────────────────────────────────────────────────

  List get _filteredItems {
    if (_labourType == null) return _items;
    return _items
        .where((i) => _labourType == 'ot'
            ? i['otEnabled'] == true
            : i['otEnabled'] != true)
        .toList();
  }

  /// Employee-wise summary: { empId: { name, code, photo, presentDays, absentDays, otHours, earnings } }
  Map<String, Map<String, dynamic>> get _empSummary {
    final map = <String, Map<String, dynamic>>{};
    for (final item in _filteredItems) {
      final emp = item['employee'] is Map ? item['employee'] : null;
      if (emp == null) continue;
      final id = emp['_id']?.toString() ?? '';
      final entry = map.putIfAbsent(
          id,
          () => {
                'name': emp['name'] ?? '—',
                'code': emp['empCode'] ?? '',
                'photo': emp['photo'] ?? '',
                'presentDays': 0,
                'absentDays': 0,
                'otHours': 0.0,
                'earnings': 0.0,
              });
      final present = item['isPresent'] == true;
      final ot = (item['otHours'] ?? 0).toDouble();
      final rate = (item['hourRate'] ?? 0).toDouble();
      if (present) {
        entry['presentDays'] = (entry['presentDays'] as int) + 1;
      } else {
        entry['absentDays'] = (entry['absentDays'] as int) + 1;
      }
      entry['otHours'] = (entry['otHours'] as double) + ot;
      entry['earnings'] =
          (entry['earnings'] as double) + (present ? 8 : 0) * rate + ot * rate;
    }
    final sorted = map.entries.toList()
      ..sort((a, b) =>
          (a.value['name'] as String).compareTo(b.value['name'] as String));
    return Map.fromEntries(sorted);
  }

  int get _totalPresent =>
      _filteredItems.where((i) => i['isPresent'] == true).length;
  int get _totalAbsent =>
      _filteredItems.where((i) => i['isPresent'] != true).length;
  double get _totalOt => _filteredItems.fold(
      0.0, (s, i) => s + ((i['otHours'] ?? 0) as num).toDouble());
  double get _totalEarnings =>
      _empSummary.values.fold(0.0, (s, v) => s + (v['earnings'] as double));

  List<Map<String, dynamic>> get _sortedItems {
    final list = List<Map<String, dynamic>>.from(_filteredItems);
    list.sort((a, b) {
      final da = DateTime.tryParse(
              ((a['date'] ?? '') as String).padRight(10).substring(0, 10)) ??
          DateTime(2000);
      final db = DateTime.tryParse(
              ((b['date'] ?? '') as String).padRight(10).substring(0, 10)) ??
          DateTime(2000);
      return da.compareTo(db);
    });
    return list;
  }

  // ── Printing ──────────────────────────────────────────────────────────────

  bool _printing = false;

  String get _branchName => _branchId == null
      ? 'All branches'
      : '${_branches.firstWhere((b) => b['_id'] == _branchId, orElse: () => {
            'name': ''
          })['name']}';

  String get _labourName => switch (_labourType) {
        'ot' => 'OT labour',
        'normal' => 'Normal labour',
        _ => 'All labour',
      };

  static double _earn(Map item) {
    final present = item['isPresent'] == true;
    final ot = ((item['otHours'] ?? 0) as num).toDouble();
    final rate = ((item['hourRate'] ?? 0) as num).toDouble();
    return (present ? 8.0 : 0.0) * rate + ot * rate;
  }

  String _itemDay(Map item) => _dateFmt.format(parseDay('${item['date']}'));

  Future<void> _run(Future<void> Function() job) async {
    setState(() => _printing = true);
    try {
      await job();
    } catch (e) {
      if (mounted) {
        showSnack(context, 'The PDF was not created: $e', error: true);
      }
    }
    if (mounted) setState(() => _printing = false);
  }

  /// Days, overtime and wages: totals by employee, then every day.
  Future<void> _generatePdf() => _run(() async {
        final weeks = _weekBooks;
        final detail = _sortedItems;
        final allDebit = weeks.fold(0.0, (s, w) => s + w.debit);
        final allCredit = weeks.fold(0.0, (s, w) => s + w.credit);
        final balSum = allDebit - allCredit;
        PdfRow weekRow(_PartyRow r) => PdfRow([
              r.name,
              '${r.present}',
              '${r.absent}',
              r.ot.toStringAsFixed(1),
              r.brought == 0 ? '—' : amountOrDash(r.brought.abs()),
              amountOrDash(r.debit),
              amountOrDash(r.credit ?? 0),
              amountOrDash(r.balance.abs()),
            ], colors: {
              if (r.absent > 0) 2: pdfBrick,
              if (r.brought != 0) 4: r.brought > 0 ? pdfBrick : pdfGreen,
              5: pdfPurple,
              6: pdfGreen,
              7: r.balance > 0 ? pdfBrick : pdfGreen,
            }, bold: {
              7,
              if (r.user) 0,
            }, shaded: r.user);
        await printReportPdf(
          buildReportPdf(
            title: 'Attendance Report',
            from: _from,
            to: _to,
            filters: ['Branch: $_branchName', _labourName],
            figures: [
              PdfFigure('Days present', '$_totalPresent', color: pdfGreen),
              PdfFigure('Days absent', '$_totalAbsent', color: pdfBrick),
              PdfFigure('Overtime', '${_totalOt.toStringAsFixed(1)} hrs'),
              PdfFigure('Debit, all weeks', rupees(allDebit),
                  color: pdfPurple),
              PdfFigure('Credit, all weeks', rupees(allCredit),
                  color: pdfGreen),
              PdfFigure(balSum > 0 ? 'Still to pay' : 'Paid ahead',
                  rupees(balSum.abs()),
                  color: balSum > 0 ? pdfBrick : pdfGreen, strong: true),
            ],
            tables: [
              for (var i = weeks.length - 1; i >= 0; i--)
                PdfTable(
                  title: i == weeks.length - 1
                      ? 'By employee, ${_weekTitle(weeks[i].start)}'
                      : _weekTitle(weeks[i].start),
                  caption: weeks[i].unassigned > 0
                      ? '${rupees(weeks[i].unassigned)} paid is not in Credit: '
                          'the payment does not say which employee it paid'
                      : null,
                  columns: const [
                    PdfCol('Employee', flex: 3),
                    PdfCol('Present', width: 38, numeric: true),
                    PdfCol('Absent', width: 38, numeric: true),
                    PdfCol('OT hrs', width: 38, numeric: true),
                    PdfCol('Brought fwd', width: 62, numeric: true),
                    PdfCol('Debit', width: 62, numeric: true),
                    PdfCol('Credit', width: 62, numeric: true),
                    PdfCol('Balance', width: 66, numeric: true),
                  ],
                  rows: [for (final r in weeks[i].sorted) weekRow(r)],
                  total: PdfRow([
                    'TOTAL',
                    '${weeks[i].present}',
                    '${weeks[i].absent}',
                    weeks[i].ot.toStringAsFixed(1),
                    amountOrDash(weeks[i].brought.abs()),
                    amountOrDash(weeks[i].debit),
                    amountOrDash(weeks[i].credit),
                    amountOrDash(weeks[i].balance.abs()),
                  ], colors: {
                    5: pdfPurple,
                    6: pdfGreen,
                    7: weeks[i].balance > 0 ? pdfBrick : pdfGreen,
                  }),
                ),
              PdfTable(
                title: 'Every day',
                caption: plural(detail.length, 'entry', 'entries'),
                columns: const [
                  PdfCol('Date', width: 54),
                  PdfCol('Employee', flex: 2),
                  PdfCol('Branch', flex: 1.5),
                  PdfCol('Status', width: 46),
                  PdfCol('OT hrs', width: 40, numeric: true),
                  PdfCol('Rate (₹)', width: 58, numeric: true),
                  PdfCol('Wages (₹)', width: 70, numeric: true),
                ],
                rows: [
                  for (final item in detail)
                    PdfRow([
                      _itemDay(item),
                      '${(item['employee'] is Map ? item['employee']['name'] : null) ?? ''}',
                      '${item['branch']?['name'] ?? ''}',
                      item['isPresent'] == true ? 'Present' : 'Absent',
                      ((item['otHours'] ?? 0) as num) > 0
                          ? ((item['otHours'] as num).toDouble())
                              .toStringAsFixed(1)
                          : '–',
                      amountOrDash(((item['hourRate'] ?? 0) as num).toDouble()),
                      amountOrDash(_earn(item)),
                    ], colors: {
                      3: item['isPresent'] == true ? pdfGreen : pdfBrick,
                    }),
                ],
              ),
            ],
            note: 'Wages are 8 hours a day present plus overtime hours, '
                'at each day\'s hourly rate.'
                '${_unassignedPaid > 0 ? ' ${rupees(_unassignedPaid)} paid out is not in Credit: the payment does not say which employee it paid.' : ''}',
          ),
          name: 'Attendance_Report_${fileDay(_from)}_${fileDay(_to)}',
        );
      });

  static String _empLabel(Map s) {
    final code = '${s['code'] ?? ''}';
    return code.isEmpty ? '${s['name']}' : '${s['name']} ($code)';
  }

  // ── Ledger PDF (Earnings vs Payments) ────────────────────────────────────

  /// Labour payments whose period (periodFrom) falls within the selected range.
  /// Falls back to the payment date when periodFrom is absent.
  /// Dates are parsed and converted to local time to avoid UTC offset mismatches.
  List get _periodPayments {
    final fromDate = DateTime(_from.year, _from.month, _from.day);
    final toDate = DateTime(_to.year, _to.month, _to.day, 23, 59, 59);
    return _payments.where((p) {
      final periodStr = (p['periodFrom'] as String?) ?? (p['date'] as String?);
      if (periodStr == null || periodStr.isEmpty) return true;
      try {
        final d = DateTime.parse(periodStr).toLocal();
        final localDate = DateTime(d.year, d.month, d.day);
        return !localDate.isBefore(fromDate) && !localDate.isAfter(toDate);
      } catch (_) {
        return true;
      }
    }).toList();
  }

  /// Per-employee payment totals: payments made to one employee, and each
  /// employee's share of a combined labour payment.
  Map<String, double> get _empPayments {
    final map = <String, double>{};
    for (final p in _periodPayments) {
      for (final (id, amount) in _paymentShares(p as Map)) {
        map[id] = (map[id] ?? 0) + amount;
      }
    }
    return map;
  }

  /// Who a payment paid and how much each got. A combined payment saved
  /// without shares is split by what each employee earned in its period.
  List<(String, double)> _paymentShares(Map p) {
    String? idOf(dynamic e) =>
        (e is Map ? e['_id'] : e)?.toString();
    final amount = ((p['amount'] ?? 0) as num).toDouble();
    final one = idOf(p['employee']);
    if (one != null && one.isNotEmpty) return [(one, amount)];
    final saved = [
      for (final s in (p['employees'] as List? ?? const []))
        if (s is Map && idOf(s['employee']) != null)
          (idOf(s['employee'])!, ((s['amount'] ?? 0) as num).toDouble()),
    ];
    if (saved.isNotEmpty) return saved;
    return _estimatedShares(p, amount);
  }

  /// Finds who an older combined payment paid. The payment saved how many
  /// employees it covered, their total days and their total earnings; it is
  /// given to employees only when exactly one group of them in its period
  /// matches all three. Otherwise it stays unassigned rather than guessed.
  List<(String, double)> _estimatedShares(Map p, double amount) {
    String? localDay(dynamic iso) {
      if (iso is! String || iso.isEmpty) return null;
      final d = DateTime.tryParse(iso)?.toLocal();
      return d == null ? null : DateFormat('yyyy-MM-dd').format(d);
    }

    final from = localDay(p['periodFrom']);
    final to = localDay(p['periodTo']);
    final count = int.tryParse(RegExp(r'\((\d+) employee')
            .firstMatch('${p['partyName'] ?? ''}')
            ?.group(1) ??
        '');
    final target = ((p['earnings'] ?? 0) as num).toDouble();
    final days = ((p['presentDays'] ?? 0) as num).toInt();
    if (from == null || to == null || count == null || count < 1) {
      return const [];
    }
    if (amount <= 0 || target <= 0) return const [];

    final earned = <String, double>{};
    final worked = <String, int>{};
    for (final a in _payAttendance) {
      final day = '${a['date'] ?? ''}';
      if (day.length < 10) continue;
      final d = day.substring(0, 10);
      if (d.compareTo(from) < 0 || d.compareTo(to) > 0) continue;
      final id = '${(a['employee'] is Map ? a['employee']['_id'] : null) ?? ''}';
      if (id.isEmpty) continue;
      earned[id] = (earned[id] ?? 0) + _earn(a as Map);
      if (a['isPresent'] == true) worked[id] = (worked[id] ?? 0) + 1;
    }
    final ids = earned.keys.where((id) => earned[id]! > 0).toList();
    final group = matchPaidGroup(
        [for (final id in ids) (earned[id]!, worked[id] ?? 0)],
        count: count,
        earnings: target,
        days: days);
    if (group == null) return const [];
    final shares = splitLabourPayment(
        amount, [for (final i in group) earned[ids[i]]!]);
    return [for (var j = 0; j < group.length; j++) (ids[group[j]], shares[j])];
  }

  /// Combined payments in these dates that could not be given to anyone.
  double get _unassignedPaid {
    var total = 0.0;
    for (final p in _periodPayments) {
      final m = p as Map;
      if (m['employee'] != null) continue;
      if (_paymentShares(m).isEmpty) {
        total += ((m['amount'] ?? 0) as num).toDouble();
      }
    }
    return total;
  }

  /// Grand total paid out — sum of ALL outgoing labour payments in the period
  /// (including combined records that have no per-employee link).
  double get _totalPeriodPaid =>
      _periodPayments.fold(0.0, (s, p) => s + (p['amount'] ?? 0).toDouble());

  /// Per-employee outstanding from summary endpoint
  /// { empId: { name, code, photo, earnings, previousOutstanding } }
  Map<String, Map<String, dynamic>> get _empSummaryLedger {
    final map = <String, Map<String, dynamic>>{};
    for (final s in _summary) {
      final id = s['_id']?.toString() ?? '';
      if (id.isEmpty) continue;
      map[id] = {
        'name': s['name'] ?? '—',
        'code': s['empCode'] ?? '',
        'photo': s['photo'] ?? '',
        'earnings': (s['earnings'] ?? 0).toDouble(),
        'previousOutstanding': (s['previousOutstanding'] ?? 0).toDouble(),
      };
    }
    return map;
  }

  /// Wages owed against wages paid: one line per employee, then each
  /// employee's days and payments with a running balance.
  Future<void> _generateLedgerPdf() => _run(() async {
        final ledger = _empSummaryLedger; // from /attendance/summary
        final attSummary = _empSummary; // from attendance records
        final payments = _empPayments; // payments linked to an employee
        final totalPaidOut = _totalPeriodPaid; // every labour payment
        final sortedAtt = _sortedItems;
        final periodPays = _periodPayments;

        // Employees from the summary first, then any only in attendance
        final rows = <Map<String, dynamic>>[];
        final seen = <String>{};
        for (final e in ledger.entries) {
          seen.add(e.key);
          final att = attSummary[e.key];
          rows.add({
            'id': e.key,
            'name': e.value['name'],
            'code': e.value['code'],
            'prevOutstanding': e.value['previousOutstanding'] as double,
            'earnings': e.value['earnings'] as double,
            'presentDays': att?['presentDays'] ?? 0,
            'absentDays': att?['absentDays'] ?? 0,
          });
        }
        for (final e in attSummary.entries) {
          if (seen.contains(e.key)) continue;
          rows.add({
            'id': e.key,
            'name': e.value['name'],
            'code': e.value['code'],
            'prevOutstanding': 0.0,
            'earnings': e.value['earnings'] as double,
            'presentDays': e.value['presentDays'],
            'absentDays': e.value['absentDays'],
          });
        }
        rows.sort(
            (a, b) => (a['name'] as String).compareTo(b['name'] as String));

        // Paid out is the total of all labour payments, because wages are
        // often saved as one combined payment with no employee on it
        double sumPrev = 0, sumEarn = 0;
        for (final r in rows) {
          sumPrev += r['prevOutstanding'] as double;
          sumEarn += r['earnings'] as double;
        }
        final sumDue = sumPrev + sumEarn;
        final sumBalance = sumDue - totalPaidOut;

        final attByEmp = <String, List<Map>>{};
        for (final item in sortedAtt) {
          final id =
              '${(item['employee'] is Map ? item['employee']['_id'] : null) ?? ''}';
          if (id.isNotEmpty) attByEmp.putIfAbsent(id, () => []).add(item);
        }
        // Each employee's payments, with their share of combined ones
        final payByEmp = <String, List<Map>>{};
        for (final p in periodPays) {
          for (final (id, amount) in _paymentShares(p as Map)) {
            payByEmp
                .putIfAbsent(id, () => [])
                .add({...p, 'amount': amount});
          }
        }

        final books = <PdfTable>[];
        for (final r in rows) {
          final id = r['id'] as String;
          final prev = r['prevOutstanding'] as double;
          final atts = attByEmp[id] ?? const [];
          final pays = payByEmp[id] ?? const [];
          if (atts.isEmpty && pays.isEmpty && prev == 0) continue;

          final tx = <(String, String, double, double)>[];
          for (final a in atts) {
            final present = a['isPresent'] == true;
            final ot = ((a['otHours'] ?? 0) as num).toDouble();
            tx.add((
              '${a['date']}'.substring(0, 10),
              present
                  ? (ot > 0
                      ? 'Present, OT ${ot.toStringAsFixed(1)} hrs'
                      : 'Present, 8 hrs')
                  : 'Absent',
              _earn(a),
              0,
            ));
          }
          for (final p in pays) {
            final mode = '${p['paymentMode'] ?? 'cash'}';
            tx.add((
              ('${p['date'] ?? ''}'.length >= 10
                  ? '${p['date']}'.substring(0, 10)
                  : fileDay(_from)),
              'Paid, ${mode[0].toUpperCase()}${mode.substring(1).toLowerCase()}',
              0,
              ((p['amount'] ?? 0) as num).toDouble(),
            ));
          }
          tx.sort((a, b) => a.$1.compareTo(b.$1));

          var bal = prev;
          var dr = prev, cr = 0.0;
          final lines = <PdfRow>[
            if (prev > 0)
              PdfRow([
                '',
                'Brought forward',
                amountOrDash(prev),
                '',
                amountOrDash(prev)
              ], shaded: true),
          ];
          for (final t in tx) {
            bal += t.$3 - t.$4;
            dr += t.$3;
            cr += t.$4;
            lines.add(PdfRow([
              _dateFmt.format(DateTime.parse(t.$1)),
              t.$2,
              amountOrDash(t.$3),
              amountOrDash(t.$4),
              amountOrDash(bal),
            ], colors: {
              3: pdfGreen,
            }));
          }
          books.add(PdfTable(
            title: _empLabel(r),
            caption: bal > 0
                ? 'Still to pay ${rupees(bal)}'
                : bal < 0
                    ? 'Paid ahead ${rupees(-bal)}'
                    : 'Settled',
            columns: const [
              PdfCol('Date', width: 56),
              PdfCol('Particulars', flex: 3),
              PdfCol('Earned (₹)', width: 76, numeric: true),
              PdfCol('Paid (₹)', width: 76, numeric: true),
              PdfCol('Balance (₹)', width: 80, numeric: true),
            ],
            rows: lines,
            total: PdfRow([
              '',
              'Closing balance',
              amountOrDash(dr),
              amountOrDash(cr),
              amountOrDash(bal)
            ], colors: {
              4: bal > 0 ? pdfBrick : pdfGreen
            }),
          ));
        }

        await printReportPdf(
          buildReportPdf(
            title: 'Wages Ledger',
            from: _from,
            to: _to,
            filters: ['Branch: $_branchName'],
            figures: [
              PdfFigure('Brought forward', rupees(sumPrev), color: pdfAmber),
              PdfFigure('Earned', rupees(sumEarn)),
              PdfFigure('Total due', rupees(sumDue)),
              PdfFigure('Paid out', rupees(totalPaidOut), color: pdfGreen),
              PdfFigure(sumBalance > 0 ? 'Still to pay' : 'Paid ahead',
                  rupees(sumBalance.abs()),
                  color: sumBalance > 0 ? pdfBrick : pdfGreen, strong: true),
            ],
            tables: [
              PdfTable(
                title: 'Balance by employee',
                columns: const [
                  PdfCol('Employee', flex: 2.4),
                  PdfCol('Present / absent', width: 70),
                  PdfCol('Brought fwd (₹)', width: 72, numeric: true),
                  PdfCol('Earned (₹)', width: 72, numeric: true),
                  PdfCol('Paid (₹)', width: 68, numeric: true),
                  PdfCol('Balance (₹)', width: 72, numeric: true),
                ],
                rows: [
                  for (final r in rows)
                    () {
                      final prev = r['prevOutstanding'] as double;
                      final earn = r['earnings'] as double;
                      final paid = payments[r['id']] ?? 0.0;
                      final b = prev + earn - paid;
                      return PdfRow([
                        _empLabel(r),
                        '${r['presentDays']} / ${r['absentDays']}',
                        amountOrDash(prev),
                        amountOrDash(earn),
                        amountOrDash(paid),
                        amountOrDash(b.abs()),
                      ], colors: {
                        4: pdfGreen,
                        5: b > 0 ? pdfBrick : pdfGreen,
                      });
                    }(),
                ],
                total: PdfRow([
                  'Total',
                  '',
                  amountOrDash(sumPrev),
                  amountOrDash(sumEarn),
                  amountOrDash(totalPaidOut),
                  amountOrDash(sumBalance.abs()),
                ], colors: {
                  5: sumBalance > 0 ? pdfBrick : pdfGreen,
                }),
              ),
              ...books,
            ],
            note: 'Paid out counts every labour payment for these dates, '
                'including combined payments with no employee named, so '
                'it can be more than the employee lines add up to.',
          ),
          name: 'Wages_Ledger_${fileDay(_from)}_${fileDay(_to)}',
        );
      });

  // ── Screen ────────────────────────────────────────────────────────────────

  /// One week of the By employee books.
  ReportTable _weekTable(_WeekBook w, {required bool first}) {
    Color tone(double b) => b > 0 ? AppColors.brick : _paidColor;
    final notes = [
      if (first) 'Every week, newest first. Debit is wages earned, credit is wages paid',
      if (w.unassigned > 0)
        '${rupees(w.unassigned)} paid is not in Credit: the payment does not say which employee it paid',
    ];
    return ReportTable(
      title: first ? 'By employee, ${_weekTitle(w.start)}' : _weekTitle(w.start),
      caption: notes.isEmpty ? null : notes.join('. '),
      keyCol: 7,
      columns: const [
        RCol('Employee', flex: 3),
        RCol('Present', width: 70, numeric: true),
        RCol('Absent', width: 70, numeric: true),
        RCol('OT hrs', width: 70, numeric: true),
        RCol('Brought fwd', width: 120, numeric: true),
        RCol('Debit', width: 120, numeric: true),
        RCol('Credit', width: 120, numeric: true),
        RCol('Balance', width: 130, numeric: true),
      ],
      rows: [
        for (final r in w.sorted)
          RRow([
            r.name,
            '${r.present}',
            '${r.absent}',
            r.ot.toStringAsFixed(1),
            r.brought == 0 ? '–' : rupees(r.brought.abs()),
            amountOrDash(r.debit),
            amountOrDash(r.credit ?? 0),
            rupees(r.balance.abs()),
          ], colors: {
            if (r.absent > 0) 2: AppColors.brick,
            if (r.brought != 0) 4: tone(r.brought),
            5: _debitColor,
            6: _paidColor,
            7: tone(r.balance),
          }, tone: r.user ? RTone.opening : RTone.normal),
      ],
      total: RRow([
        'Total',
        '${w.present}',
        '${w.absent}',
        w.ot.toStringAsFixed(1),
        rupees(w.brought.abs()),
        rupees(w.debit),
        rupees(w.credit),
        rupees(w.balance.abs()),
      ], colors: {
        4: tone(w.brought),
        5: _debitColor,
        6: _paidColor,
        7: tone(w.balance),
      }, tone: RTone.total),
    );
  }

  @override
  Widget build(BuildContext context) {
    final summary = _empSummary;
    final admin = _isAdmin;
    final detail = _sortedItems;
    // Employees, and users with the employees paid through them
    final parties = _partyRows;
    final paidSum = _creditTotal(parties);
    final unassigned = _unassignedPaid;
    final weeks = admin ? _weekBooks : const <_WeekBook>[];
    final credit = !_loading && _userMode && _ledger != null
        ? _userCreditCard(_ledger!)
        : null;

    return Column(children: [
      ReportFilterBar(
        from: _from,
        to: _to,
        // Users see the current week only
        onPeriod: admin
            ? (a, b) {
                _from = a;
                _to = b;
                _load();
              }
            : null,
        presets: const [
          ReportPreset.week,
          ReportPreset.month,
          ReportPreset.lastMonth,
        ],
        branches: _branches,
        branchId: _branchId,
        onBranch: (v) {
          _branchId = v;
          _load();
        },
        extra: [
          if (admin)
            ReportDropdown<String?>(
              icon: Icons.person_outline_rounded,
              maxWidth: 280,
              value: _users.any((u) => u['_id'] == _userFilter)
                  ? _userFilter
                  : null,
              items: [
                const DropdownMenuItem(
                    value: null, child: Text('All employees')),
                for (final u in _users)
                  DropdownMenuItem(
                      value: u['_id'] as String,
                      child: Text('${u['name'] ?? ''} (${u['userId'] ?? ''})')),
              ],
              onChanged: (v) {
                setState(() {
                  _userFilter = v;
                  _ledger = null;
                });
                _load();
              },
            ),
          ReportDropdown<String?>(
            icon: Icons.engineering_outlined,
            value: _labourType,
            items: const [
              DropdownMenuItem(value: null, child: Text('All labour')),
              DropdownMenuItem(value: 'ot', child: Text('OT labour')),
              DropdownMenuItem(value: 'normal', child: Text('Normal labour')),
            ],
            onChanged: (v) => setState(() => _labourType = v),
          ),
        ],
        actions: [
          if (!_userMode)
            ReportPrintButton(
                onPressed: _loading ? null : _generateLedgerPdf,
                busy: _printing,
                label: 'Wages ledger',
                primary: false),
          // The PDF lists rates and wages, so only admins print it
          if (admin)
            ReportPrintButton(
                onPressed: _loading ? null : _generatePdf,
                busy: _printing,
                label: 'Attendance PDF'),
        ],
      ),
      Expanded(
        child: _loading
            ? const AppLoader()
            : ReportBody(
                top: [
                  FigureStrip([
                    ReportFigure('Days present', '$_totalPresent',
                        color: AppColors.green),
                    ReportFigure('Days absent', '$_totalAbsent',
                        color: _totalAbsent > 0 ? AppColors.brick : null),
                    ReportFigure(
                        'Overtime', '${_totalOt.toStringAsFixed(1)} hrs'),
                    if (admin)
                      ReportFigure('Wages earned', rupees(_totalEarnings),
                          strong: _userMode),
                    if (!_userMode)
                      ReportFigure('Paid out',
                          rupees(_totalPeriodPaid + _userPaidTotal),
                          color: _paidColor,
                          note: 'Labour and user payments',
                          strong: true),
                  ]),
                  if (credit != null) credit,
                ],
                tables: [
                  // Admins: every week, newest first, whatever the dates
                  if (admin) ...[
                    for (var i = 0; i < weeks.length; i++)
                      _weekTable(weeks[weeks.length - 1 - i], first: i == 0),
                    if (weeks.isEmpty)
                      const ReportTable(
                          title: 'By employee',
                          columns: [RCol('Employee')],
                          rows: [],
                          keyCol: 0,
                          empty: 'No attendance or payments yet.'),
                  ],
                  if (!admin)
                  ReportTable(
                    title: 'By employee',
                    caption: admin
                        ? '${plural(summary.length, 'employee')}. Debit is wages earned, credit is wages paid'
                            '${unassigned > 0 ? '. ${rupees(unassigned)} paid out is not in Credit: the payment does not say which employee it paid' : ''}'
                        : plural(summary.length, 'employee'),
                    labelKey: !admin,
                    keyCol: admin ? 6 : 1,
                    empty: 'No attendance in these dates.',
                    columns: [
                      const RCol('Employee', flex: 3),
                      const RCol('Present', width: 76, numeric: true),
                      const RCol('Absent', width: 76, numeric: true),
                      const RCol('OT hrs', width: 76, numeric: true),
                      if (admin) ...const [
                        RCol('Debit', width: 130, numeric: true),
                        RCol('Credit', width: 130, numeric: true),
                        RCol('Balance', width: 140, numeric: true),
                      ],
                    ],
                    rows: [
                      for (final r in parties)
                        RRow([
                          r.name,
                          '${r.present}',
                          '${r.absent}',
                          r.ot.toStringAsFixed(1),
                          if (admin) ...[
                            amountOrDash(r.debit),
                            r.credit == null ? '–' : amountOrDash(r.credit!),
                            r.credit == null ? '–' : rupees(r.balance.abs()),
                          ],
                        ], colors: {
                          if (r.absent > 0) 2: AppColors.brick,
                          if (admin) ...{
                            4: _debitColor,
                            5: _paidColor,
                            6: r.balance > 0 ? AppColors.brick : _paidColor,
                          },
                        }, tone: r.user ? RTone.opening : RTone.normal),
                      if (admin && _userMode && _pickedUserExpenses > 0)
                        RRow([
                          'Expenses paid by $_pickedUserLabel',
                          '',
                          '',
                          '',
                          rupees(_pickedUserExpenses),
                          '',
                          '',
                        ], colors: const {
                          4: _debitColor
                        }, tone: RTone.opening, keyCol: 4),
                      if (admin && _userMode)
                        RRow([
                          'Paid to $_pickedUserLabel',
                          '',
                          '',
                          '',
                          '',
                          rupees(_pickedUserPaid),
                          '',
                        ], colors: const {
                          5: _paidColor
                        }, tone: RTone.opening, keyCol: 5),
                    ],
                    total: summary.isEmpty
                        ? null
                        : RRow([
                            'Total',
                            '$_totalPresent',
                            '$_totalAbsent',
                            _totalOt.toStringAsFixed(1),
                            if (admin) ...[
                              rupees(_debitTotal),
                              rupees(paidSum),
                              rupees((_debitTotal - paidSum).abs()),
                            ],
                          ], colors: {
                            if (admin) ...{
                              4: _debitColor,
                              5: _paidColor,
                              6: _debitTotal - paidSum > 0
                                  ? AppColors.brick
                                  : _paidColor,
                            },
                          }, tone: RTone.total),
                  ),
                  if (detail.isNotEmpty)
                    ReportTable(
                      title: 'Every day',
                      caption:
                          '${plural(detail.length, 'entry', 'entries')}, oldest first',
                      titleCol: 1,
                      keyCol: admin ? 6 : 3,
                      columns: [
                        const RCol('Date', width: 92),
                        const RCol('Employee', flex: 3),
                        const RCol('Branch', flex: 2),
                        const RCol('Status', width: 84),
                        const RCol('OT hrs', width: 76, numeric: true),
                        if (admin) ...const [
                          RCol('Rate', width: 100, numeric: true),
                          RCol('Wages', width: 120, numeric: true),
                        ],
                      ],
                      rows: [
                        for (final item in detail)
                          () {
                            final present = item['isPresent'] == true;
                            final ot =
                                ((item['otHours'] ?? 0) as num).toDouble();
                            final rate =
                                ((item['hourRate'] ?? 0) as num).toDouble();
                            return RRow([
                              _itemDay(item),
                              '${(item['employee'] is Map ? item['employee']['name'] : null) ?? ''}',
                              '${item['branch']?['name'] ?? ''}',
                              present ? 'Present' : 'Absent',
                              ot > 0 ? ot.toStringAsFixed(1) : '–',
                              if (admin) ...[
                                amountOrDash(rate),
                                amountOrDash(_earn(item)),
                              ],
                            ], colors: {
                              3: present ? AppColors.green : AppColors.brick,
                            });
                          }(),
                      ],
                    ),
                ],
              ),
      ),
    ]);
  }

  // ── User credit (per user, per period) ────────────────────────────────────

  Widget _userCreditCard(Map l) {
    double n(String k) => ((l[k] ?? 0) as num).toDouble();
    final pending = n('pending');
    final expenses = List.from(l['expenses'] ?? []);
    final payments = List.from(l['payments'] ?? []);
    final name = '${l['user']?['name'] ?? ''}';

    String day(dynamic iso) => iso is String && iso.length >= 10
        ? _dateFmt.format(DateTime.parse(iso.substring(0, 10)))
        : '';

    return ReportPanel(
      title: name.isEmpty ? 'User credit' : 'Credit for $name',
      caption: 'What the user is owed for ${periodText(_from, _to)}',
      trailing: _isAdmin && _userFilter != null
          ? ElevatedButton.icon(
              onPressed: () => _openPayDialog(l),
              icon: const Icon(Icons.payments_outlined, size: 18),
              label: const Text('Pay user'),
            )
          : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FigureStrip([
          ReportFigure('Brought forward', rupees(n('previousPending'))),
          ReportFigure('Employees', rupees(n('attendanceTotal')), op: '+'),
          ReportFigure('User expenses', rupees(n('expenseTotal')), op: '+'),
          ReportFigure('Total owed', rupees(n('total')), op: '=', strong: true),
        ]),
        const SizedBox(height: 10),
        FigureStrip([
          ReportFigure('Total owed', rupees(n('total'))),
          ReportFigure('Paid to user', rupees(n('paidTotal')),
              color: _paidColor,
              op: '−',
              note: plural(payments.length, 'payment'),
              onTap: () => _showUserPayments(l)),
          ReportFigure(pending >= 0 ? 'Still to pay' : 'Paid ahead',
              rupees(pending.abs()),
              color: pending > 0 ? AppColors.brick : AppColors.green,
              op: '=',
              strong: true),
        ]),
        if (expenses.isNotEmpty || payments.isNotEmpty)
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(
                  '${expenses.length} expense${expenses.length == 1 ? '' : 's'} '
                  'and ${payments.length} payment${payments.length == 1 ? '' : 's'} in these dates',
                  style: const TextStyle(fontSize: 14, color: AppColors.ink)),
              children: [
                for (final e in expenses)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.receipt_long_outlined,
                        size: 18, color: AppColors.muted),
                    title: Text(
                        ['${e['category'] ?? ''}', '${e['description'] ?? ''}']
                            .where((t) => t.trim().isNotEmpty)
                            .join(', '),
                        style: const TextStyle(fontSize: 14)),
                    subtitle: Text(day(e['date'])),
                    trailing: Text('+ ${rupees(((e['amount'] ?? 0) as num))}',
                        style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            fontFeatures: kTabular)),
                  ),
                for (final p in payments)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.payments_outlined,
                        size: 18, color: _paidColor),
                    title: Text(
                        'Paid to user, ${'${p['paymentMode'] ?? ''}'.toUpperCase()}',
                        style: const TextStyle(fontSize: 14)),
                    subtitle: Text(day(p['date'])),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text('− ${rupees(((p['amount'] ?? 0) as num))}',
                          style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              fontFeatures: kTabular,
                              color: _paidColor)),
                      if (_isAdmin)
                        IconButton(
                          tooltip: 'Delete payment',
                          icon: const Icon(Icons.delete_outline_rounded,
                              size: 18, color: AppColors.brick),
                          onPressed: () => _deletePayment(p['_id']),
                        ),
                    ]),
                  ),
              ],
            ),
          ),
      ]),
    );
  }

  void _showUserPayments(Map l) {
    final payments = List<Map>.from(l['payments'] ?? []);
    final total = payments.fold<double>(
        0, (s, p) => s + ((p['amount'] ?? 0) as num).toDouble());
    String day(dynamic iso) => iso is String && iso.length >= 10
        ? _dateFmt.format(DateTime.parse(iso.substring(0, 10)))
        : '—';
    const blue = _paidColor;

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480, maxHeight: 560),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 8, 4),
              child: Row(children: [
                const Icon(Icons.payments_outlined, color: blue),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Paid to ${l['user']?['name'] ?? 'User'}',
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w700)),
                        Text(
                            '${_dateFmt.format(_from)} – ${_dateFmt.format(_to)}',
                            style: const TextStyle(
                                fontSize: 11, color: Color(0xFF6B7280))),
                      ]),
                ),
                IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(ctx)),
              ]),
            ),
            const Divider(height: 1, color: _atBorder),
            Flexible(
              child: payments.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(32),
                      child: Text('No payments in this period',
                          style: TextStyle(color: Color(0xFF9CA3AF))))
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: payments.length,
                      separatorBuilder: (_, __) =>
                          const Divider(height: 1, color: Color(0xFFF3F4F6)),
                      itemBuilder: (_, i) {
                        final p = payments[i];
                        final desc = (p['description'] ?? '').toString();
                        final ref = (p['referenceNo'] ?? '').toString();
                        return ListTile(
                          dense: true,
                          leading: CircleAvatar(
                            radius: 16,
                            backgroundColor: blue.withValues(alpha: 0.1),
                            child: Text('${i + 1}',
                                style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: blue)),
                          ),
                          title: Text(
                              '${day(p['date'])} · ${(p['paymentMode'] ?? '').toString().toUpperCase()}',
                              style: const TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w500)),
                          subtitle: (desc.isEmpty && ref.isEmpty)
                              ? null
                              : Text(
                                  [
                                    if (ref.isNotEmpty) 'Ref: $ref',
                                    if (desc.isNotEmpty) desc,
                                  ].join(' · '),
                                  style: const TextStyle(fontSize: 11)),
                          trailing:
                              Row(mainAxisSize: MainAxisSize.min, children: [
                            Text('₹${_amtFmt.format(p['amount'] ?? 0)}',
                                style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: blue)),
                            if (_isAdmin)
                              IconButton(
                                tooltip: 'Delete payment',
                                icon: const Icon(Icons.delete_outline_rounded,
                                    size: 18, color: Color(0xFFDC2626)),
                                onPressed: () {
                                  Navigator.pop(ctx);
                                  _deletePayment(p['_id']);
                                },
                              ),
                          ]),
                        );
                      },
                    ),
            ),
            const Divider(height: 1, color: _atBorder),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
              child: Row(children: [
                Text(
                    '${payments.length} payment${payments.length == 1 ? '' : 's'}',
                    style: const TextStyle(
                        fontSize: 12, color: Color(0xFF6B7280))),
                const Spacer(),
                const Text('Total  ',
                    style: TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
                Text('₹${_amtFmt.format(total)}',
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: blue)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Future<void> _deletePayment(String id) async {
    if (!await confirmDelete(context)) return;
    final res = await ApiService.delete('/user-expenses/pay/$id');
    if (!mounted) return;
    showSnack(context, res['success'] == true ? 'Deleted' : res['message'],
        error: res['success'] != true);
    if (res['success'] == true) _load();
  }

  Future<void> _openPayDialog(Map l) async {
    final pending = ((l['pending'] ?? 0) as num).toDouble();
    final amountCtrl = TextEditingController(
        text: pending > 0 ? pending.toStringAsFixed(2) : '');
    final descCtrl = TextEditingController();
    String mode = 'cash';
    DateTime date = DateTime.now();
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
        bool saving = false;
        return AlertDialog(
          title: Text('Pay ${l['user']?['name'] ?? 'User'}',
              style: const TextStyle(fontSize: 16)),
          content: SizedBox(
            width: 380,
            child: Form(
              key: formKey,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(
                    'Pending for ${_dateFmt.format(_from)} – ${_dateFmt.format(_to)}: '
                    '₹${_amtFmt.format(pending)}',
                    style: const TextStyle(
                        fontSize: 12, color: Color(0xFF6B7280))),
                const SizedBox(height: 12),
                TextFormField(
                  controller: amountCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))
                  ],
                  decoration: const InputDecoration(
                      labelText: 'Amount (₹)', border: OutlineInputBorder()),
                  validator: (v) {
                    final x = double.tryParse(v?.trim() ?? '');
                    return x == null || x <= 0 ? 'Enter a valid amount' : null;
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: mode,
                  decoration: const InputDecoration(
                      labelText: 'Payment Mode', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'cash', child: Text('Cash')),
                    DropdownMenuItem(value: 'upi', child: Text('UPI')),
                    DropdownMenuItem(value: 'online', child: Text('Online')),
                    DropdownMenuItem(value: 'cheque', child: Text('Cheque')),
                  ],
                  onChanged: (v) => mode = v ?? 'cash',
                ),
                const SizedBox(height: 12),
                DatePickerField(
                    label: 'Payment Date',
                    value: date,
                    onChanged: (d) => setD(() => date = d)),
                const SizedBox(height: 12),
                TextFormField(
                  controller: descCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Remarks', border: OutlineInputBorder()),
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (saving || !formKey.currentState!.validate()) return;
                saving = true;
                final fmt = DateFormat('yyyy-MM-dd');
                final res = await ApiService.post('/user-expenses/pay', {
                  'user': _userFilter,
                  'amount': double.parse(amountCtrl.text.trim()),
                  'paymentMode': mode,
                  'date': fmt.format(date),
                  'periodFrom': fmt.format(_from),
                  'periodTo': fmt.format(_to),
                  'description': descCtrl.text.trim(),
                });
                saving = false;
                if (!ctx.mounted) return;
                if (res['success'] == true) {
                  Navigator.pop(ctx, true);
                } else {
                  showSnack(ctx, res['message'] ?? 'Failed', error: true);
                }
              },
              child: const Text('Save Payment'),
            ),
          ],
        );
      }),
    );
    amountCtrl.dispose();
    descCtrl.dispose();
    if (saved == true && mounted) {
      showSnack(context, 'Payment saved');
      _load();
    }
  }
}

/// Finds the one group of [count] employees whose earnings add up to
/// [earnings] (within ₹1) and whose present days add up to [days].
/// Each candidate is (earnings, days). Returns their positions, or null
/// when no group matches, or more than one does, so nothing is guessed.
List<int>? matchPaidGroup(
  List<(double, int)> candidates, {
  required int count,
  required double earnings,
  required int days,
}) {
  final n = candidates.length;
  if (count < 1 || count > n) return null;
  List<int>? found;
  var matches = 0;
  var steps = 0;
  final pick = <int>[];

  void search(int start, double sum, int d) {
    if (matches > 1 || ++steps > 200000) return;
    if (pick.length == count) {
      if ((sum - earnings).abs() <= 1 && (days <= 0 || d == days)) {
        matches++;
        found = List.of(pick);
      }
      return;
    }
    for (var i = start; i <= n - (count - pick.length); i++) {
      final s = sum + candidates[i].$1;
      if (s > earnings + 1) continue;
      pick.add(i);
      search(i + 1, s, d + candidates[i].$2);
      pick.removeLast();
    }
  }

  search(0, 0, 0);
  return matches == 1 && steps <= 200000 ? found : null;
}

/// One line of the By employee table: an employee, or a user with the
/// employees paid through them.
class _PartyRow {
  final String label;
  final bool user;
  int present = 0, absent = 0, employees = 0;
  double ot = 0, debit = 0;

  /// Balance carried from earlier weeks (weekly books only).
  double brought = 0;

  /// The employees counted in a user's line.
  final Set<String> ids = {};

  /// Null when not known for this line (an employee paid through a user).
  double? credit;
  _PartyRow({
    required this.label,
    this.user = false,
    this.present = 0,
    this.absent = 0,
    this.ot = 0,
    this.debit = 0,
    this.credit = 0,
  });

  double get balance => brought + debit - (credit ?? 0);

  String get name => user
      ? '$label, user${employees > 0 ? ' of ${employees == 1 ? '1 employee' : '$employees employees'}' : ''}'
      : label;
}

/// One week of the By employee books, Sunday to Saturday.
class _WeekBook {
  final DateTime start;
  final Map<String, _PartyRow> rows = {};

  /// Older combined payments for this week that name no employee.
  double unassigned = 0;
  _WeekBook(this.start);

  List<_PartyRow> get sorted => rows.values.toList()
    ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
  double get brought => rows.values.fold(0.0, (s, r) => s + r.brought);
  double get debit => rows.values.fold(0.0, (s, r) => s + r.debit);
  double get credit => rows.values.fold(0.0, (s, r) => s + (r.credit ?? 0));
  double get balance => brought + debit - credit;
  int get present => rows.values.fold(0, (s, r) => s + r.present);
  int get absent => rows.values.fold(0, (s, r) => s + r.absent);
  double get ot => rows.values.fold(0.0, (s, r) => s + r.ot);
}
