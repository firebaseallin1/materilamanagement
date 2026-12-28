import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../services/report_pdf.dart';
import '../../services/vendor_ledger.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/screen_header.dart';
import '../../widgets/side_panel.dart';

/// Mesur VS Emp: which employees worked how many hours on each DC's
/// measurement type. One entry can hold rows for several DCs.
class MesrEmpScreen extends StatefulWidget {
  const MesrEmpScreen({super.key});
  @override
  State<MesrEmpScreen> createState() => _MesrEmpScreenState();
}

class _MesrEmpScreenState extends State<MesrEmpScreen> {
  List _entries = [], _dcs = [], _employees = [];
  bool _loading = true;
  String? _error;
  String _search = '';
  DateTime _to = DateUtils.dateOnly(DateTime.now());
  late DateTime _from = DateTime(_to.year, _to.month - 1, _to.day);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await Future.wait([
      ApiService.get('/mesr-work',
          params: {'from': isoDay(_from), 'to': isoDay(_to)}),
      ApiService.get('/measurements', params: {'limit': '5000'}),
      ApiService.get('/employees', params: {'limit': '5000'}),
    ]);
    if (!mounted) return;
    final failed = res.where((r) => r['success'] != true);
    setState(() {
      _loading = false;
      _error = failed.isEmpty ? null : '${failed.first['message']}';
      _entries = res[0]['data'] ?? [];
      _dcs = res[1]['data'] ?? [];
      _employees = res[2]['data'] ?? [];
    });
  }

  String? _fEmployee, _fDc, _fType;

  /// The search keeps whole entries; the dropdown filters then keep only
  /// the matching lines.
  List<Map> get _filtered {
    final q = _search.trim().toLowerCase();
    final searched = q.isEmpty
        ? _entries
        : _entries.where((e) {
            final text = [
              e['note'],
              for (final r in (e['rows'] as List? ?? const [])) ...[
                r['measurement']?['dcNo'],
                r['measurement']?['villaNo'],
                r['measurementType'],
                for (final x in (r['employees'] as List? ?? const []))
                  x['employee']?['name'],
              ],
            ].join(' ').toLowerCase();
            return text.contains(q);
          }).toList();
    return filterEntries(searched,
        employee: _fEmployee, dc: _fDc, type: _fType);
  }

  bool _opening = false;

  /// Loads the DCs again first, so a DC changed since this list loaded
  /// offers its current measurement types.
  Future<void> _openForm([Map? entry]) async {
    if (_opening) return;
    setState(() => _opening = true);
    final res = await ApiService.get('/measurements', params: {'limit': '5000'});
    if (!mounted) return;
    setState(() {
      _opening = false;
      if (res['success'] == true) _dcs = res['data'] ?? [];
    });
    if (_dcs.isEmpty) {
      showAppDialog(context, 'Add a measurement (DC) first.',
          title: 'No DCs yet', type: AppDialogType.info);
      return;
    }
    openSidePanel(
        context,
        MesrEmpForm(
            entry: entry, dcs: _dcs, employees: _employees, onSaved: _load));
  }

  bool _printing = false;

  /// The PDF holds what the list shows: these dates and the search.
  Future<void> _printPdf() async {
    final rows = _filtered;
    if (rows.isEmpty) {
      showSnack(context, 'No entries to print for these dates.', error: true);
      return;
    }
    setState(() => _printing = true);
    try {
      await printReportPdf(
          buildMesrEmpPdf(rows,
              from: _from, to: _to, search: _search, filters: _filterNames()),
          name: 'Mesur VS Emp ${fileDay(_from)} to ${fileDay(_to)}');
    } catch (e) {
      if (mounted) showSnack(context, 'Could not create the PDF: $e', error: true);
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  Future<void> _delete(Map e) async {
    if (!await confirmDelete(context)) return;
    final res = await ApiService.delete('/mesr-work/${e['_id']}');
    if (!mounted) return;
    final ok = res['success'] == true;
    showSnack(context, ok ? 'Entry deleted' : '${res['message']}', error: !ok);
    if (ok) _load();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _filtered;
    final hours = rows.fold<double>(0, (s, e) => s + entryHours(e));
    final amount = rows.fold<double>(0, (s, e) => s + entryAmount(e));
    final busy = _loading || _error != null;
    final pdf = OutlinedButton.icon(
      onPressed: busy || _printing ? null : _printPdf,
      icon: _printing
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.picture_as_pdf_outlined, size: 18),
      label: Text(_printing ? 'Creating PDF' : 'PDF'),
    );
    final from = DatePickerField(
        label: 'From',
        value: _from,
        lastDate: _to,
        onChanged: (d) {
          _from = d;
          _load();
        });
    final to = DatePickerField(
        label: 'To',
        value: _to,
        firstDate: _from,
        onChanged: (d) {
          _to = d;
          _load();
        });
    final filters = _filterFields();
    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(children: [
        ScreenHeader(
          title: 'Mesur VS Emp',
          subtitle: 'Hours and wages each employee worked on a DC',
          onRefresh: _load,
          onSearchChanged: (v) => setState(() => _search = v),
          searchHint: 'DC, villa, type or employee',
          onAdd: busy || _opening ? null : _openForm,
          addLabel: 'Add entry',
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: LayoutBuilder(builder: (context, c) {
            if (c.maxWidth >= 1100) {
              return Row(children: [
                Expanded(child: from),
                const SizedBox(width: 10),
                Expanded(child: to),
                for (final w in filters) ...[
                  const SizedBox(width: 10),
                  Expanded(child: w),
                ],
                const SizedBox(width: 10),
                pdf,
              ]);
            }
            final two = c.maxWidth >= 560;
            Widget pair(Widget a, Widget b) => Row(children: [
                  Expanded(child: a),
                  const SizedBox(width: 10),
                  Expanded(child: b),
                ]);
            return Column(children: [
              Row(children: [
                Expanded(child: pair(from, to)),
                const SizedBox(width: 10),
                pdf,
              ]),
              const SizedBox(height: 10),
              if (two) ...[
                pair(filters[0], filters[1]),
                const SizedBox(height: 10),
                filters[2],
              ] else
                for (var i = 0; i < filters.length; i++) ...[
                  if (i > 0) const SizedBox(height: 10),
                  filters[i],
                ],
            ]);
          }),
        ),
        if (_hasFilter)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(children: [
              const Icon(Icons.filter_alt_outlined,
                  size: 18, color: AppColors.green),
              const SizedBox(width: 6),
              const Expanded(
                child: Text('Showing only the lines that match the filters',
                    style: TextStyle(fontSize: 13.5, color: AppColors.muted)),
              ),
              TextButton(
                onPressed: () => setState(
                    () => _fEmployee = _fDc = _fType = null),
                child: const Text('Clear filters'),
              ),
            ]),
          ),
        Expanded(
          child: _loading
              ? const AppLoader()
              : _error != null
                  ? EmptyState(message: _error!, icon: Icons.cloud_off_rounded)
                  : Column(children: [
                      _Summary(entries: rows, hours: hours, amount: amount),
                      Expanded(
                        child: rows.isEmpty
                            ? EmptyState(
                                icon: Icons.engineering_outlined,
                                message: _hasFilter || _search.trim().isNotEmpty
                                    ? 'Nothing matches these filters. Clear them to see every entry.'
                                    : 'No entries for these dates. Add who worked on a DC.')
                            : _list(rows),
                      ),
                    ]),
        ),
      ]),
    );
  }

  bool get _hasFilter => _fEmployee != null || _fDc != null || _fType != null;

  /// The chosen filters in words, for the PDF.
  List<String> _filterNames() {
    String? emp, dc;
    for (final e in _entries) {
      for (final r in (e['rows'] as List? ?? const [])) {
        final m = r['measurement'];
        if (m is Map && m['_id'] == _fDc) dc = dcTitle(m);
        for (final x in (r['employees'] as List? ?? const [])) {
          final p = x['employee'];
          if (p is Map && p['_id'] == _fEmployee) emp = '${p['name']}';
        }
      }
    }
    return [
      if (emp != null) 'Employee: $emp',
      if (dc != null) dc,
      if (_fType != null) 'Type: $_fType',
    ];
  }

  /// Employee, DC and type dropdowns, offering what the loaded entries use.
  List<Widget> _filterFields() {
    final emps = <String, String>{}, dcs = <String, String>{}, types = <String>{};
    for (final e in _entries) {
      for (final r in (e['rows'] as List? ?? const [])) {
        final m = r['measurement'];
        if (m is Map) dcs['${m['_id']}'] = dcTitle(m);
        final t = '${r['measurementType'] ?? ''}';
        if (t.isNotEmpty) types.add(t);
        for (final x in (r['employees'] as List? ?? const [])) {
          final p = x['employee'];
          if (p is Map) emps['${p['_id']}'] = '${p['name'] ?? ''}';
        }
      }
    }
    List<MapEntry<String, String>> sorted(Map<String, String> m) =>
        m.entries.toList()
          ..sort((a, b) => a.value.toLowerCase().compareTo(b.value.toLowerCase()));
    Widget drop(String label, String all, String? value,
            List<MapEntry<String, String>> items, ValueChanged<String?> set) =>
        DropdownButtonFormField<String?>(
          key: ValueKey('$label-$value-${items.length}'),
          initialValue: items.any((i) => i.key == value) ? value : null,
          isExpanded: true,
          decoration: InputDecoration(labelText: label),
          items: [
            DropdownMenuItem<String?>(value: null, child: Text(all)),
            for (final i in items)
              DropdownMenuItem<String?>(
                  value: i.key,
                  child: Text(i.value, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => setState(() => set(v)),
        );
    return [
      drop('Employee', 'All employees', _fEmployee, sorted(emps),
          (v) => _fEmployee = v),
      drop('DC', 'All DCs', _fDc, sorted(dcs), (v) => _fDc = v),
      drop('Measurement type', 'All types', _fType,
          sorted({for (final t in types) t: t}), (v) => _fType = v),
    ];
  }

  /// Newest day first; each day gets a header with its hours and wages.
  Widget _list(List<Map> rows) {
    final days = <String, List<Map>>{};
    for (final e in rows) {
      days.putIfAbsent('${e['date']}'.substring(0, 10), () => []).add(e);
    }
    final keys = days.keys.toList()..sort((a, b) => b.compareTo(a));
    final admin = context.read<AuthService>().isAdmin;
    // Filters show part of an entry; editing always opens the whole entry
    Map whole(Map e) =>
        _entries.firstWhere((x) => x['_id'] == e['_id'], orElse: () => e) as Map;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        for (final k in keys) ...[
          _DayHeader(
              day: parseDay(k),
              hours: days[k]!.fold(0.0, (s, e) => s + entryHours(e)),
              amount: days[k]!.fold(0.0, (s, e) => s + entryAmount(e))),
          for (final e in days[k]!)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _EntryCard(
                entry: e,
                onEdit: admin ? () => _openForm(whole(e)) : null,
                onDelete: admin ? () => _delete(whole(e)) : null,
              ),
            ),
        ],
      ],
    );
  }
}

/// Wages, hours, entries, DCs and employees for what the list shows.
class _Summary extends StatelessWidget {
  final List entries;
  final double hours, amount;
  const _Summary(
      {required this.entries, required this.hours, required this.amount});

  @override
  Widget build(BuildContext context) {
    final dcs = <String>{}, emps = <String>{};
    for (final e in entries) {
      for (final r in (e['rows'] as List? ?? const [])) {
        dcs.add('${r['measurement']?['_id'] ?? r['measurement']}');
        for (final x in (r['employees'] as List? ?? const [])) {
          emps.add('${x['employee']?['_id'] ?? x['employee']}');
        }
      }
    }
    Widget fig(String value, String label, {bool strong = false}) => Padding(
          padding: const EdgeInsets.only(right: 28),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value,
                style: TextStyle(
                    fontSize: strong ? 22 : 18,
                    fontWeight: FontWeight.w700,
                    color: strong ? AppColors.green : AppColors.ink,
                    fontFeatures: kTabular)),
            Text(label,
                style: const TextStyle(fontSize: 13, color: AppColors.muted)),
          ]),
        );
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
      decoration: BoxDecoration(
        color: AppColors.paper,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: Wrap(runSpacing: 8, children: [
        fig(rupees(amount), 'Total wages', strong: true),
        fig('${hoursText(hours)} h', 'Total hours'),
        fig('${entries.length}', entries.length == 1 ? 'Entry' : 'Entries'),
        fig('${dcs.length}', dcs.length == 1 ? 'DC' : 'DCs'),
        fig('${emps.length}', emps.length == 1 ? 'Employee' : 'Employees'),
      ]),
    );
  }
}

class _DayHeader extends StatelessWidget {
  final DateTime day;
  final double hours;
  final double amount;
  const _DayHeader(
      {required this.day, required this.hours, required this.amount});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 14, 2, 8),
        child: Row(children: [
          Flexible(
            flex: 4,
            child: Text(DateFormat('EEE, d MMM yyyy').format(day),
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.forest))),
          const SizedBox(width: 12),
          const Expanded(child: Divider(height: 1)),
          const SizedBox(width: 12),
          Text('${hoursText(hours)} h',
              style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                  fontFeatures: kTabular)),
          const SizedBox(width: 14),
          Text(rupees(amount),
              style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.forest,
                  fontFeatures: kTabular)),
        ]),
      );
}

/// One saved entry: a block per DC row, with its type and the people
/// who worked on it. Phones get the total and menu in a footer so the
/// rows keep the full width.
class _EntryCard extends StatelessWidget {
  final Map entry;
  final VoidCallback? onEdit, onDelete;
  const _EntryCard({required this.entry, this.onEdit, this.onDelete});

  @override
  Widget build(BuildContext context) {
    final rows = (entry['rows'] as List? ?? const []);
    final note = '${entry['note'] ?? ''}'.trim();
    final total = Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Text(rupees(entryAmount(entry)),
          style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppColors.forest,
              fontFeatures: kTabular)),
      Text('${hoursText(entryHours(entry))} h',
          style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: AppColors.muted,
              fontFeatures: kTabular)),
    ]);
    final menu = onEdit == null
        ? const SizedBox(width: 14)
        : RowMenu(onEdit: onEdit!, onDelete: onDelete!);
    final body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < rows.length; i++) ...[
        if (i > 0) const Divider(height: 1, indent: 14, endIndent: 14),
        _RowBlock(row: rows[i] as Map, showHours: rows.length > 1),
      ],
      if (note.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.notes_rounded, size: 16, color: AppColors.muted),
            const SizedBox(width: 6),
            Expanded(
                child: Text(note,
                    style:
                        const TextStyle(fontSize: 13.5, color: AppColors.muted))),
          ]),
        ),
    ]);
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: LayoutBuilder(builder: (context, c) {
        if (c.maxWidth >= 560) {
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: body),
            Padding(padding: const EdgeInsets.only(top: 12), child: total),
            Padding(padding: const EdgeInsets.only(top: 4), child: menu),
          ]);
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          body,
          Container(
            padding: const EdgeInsets.fromLTRB(14, 2, 0, 2),
            decoration: const BoxDecoration(
              color: AppColors.paper,
              border: Border(top: BorderSide(color: AppColors.line)),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(12)),
            ),
            child: Row(children: [
              const Text('Total',
                  style: TextStyle(fontSize: 13.5, color: AppColors.muted)),
              const Spacer(),
              total,
              menu,
            ]),
          ),
        ]);
      }),
    );
  }
}

class _RowBlock extends StatelessWidget {
  final Map row;
  final bool showHours;
  const _RowBlock({required this.row, required this.showHours});

  @override
  Widget build(BuildContext context) {
    final dc = row['measurement'];
    final type = '${row['measurementType'] ?? ''}'.trim();
    final emps = (row['employees'] as List? ?? const []);
    final rowHours = [
      for (final x in emps) (x['hours'] as num?)?.toDouble() ?? 0
    ].fold(0.0, (s, h) => s + h);
    final place = dc is Map
        ? [
            if ('${dc['villaNo'] ?? ''}'.trim().isNotEmpty)
              'Villa ${'${dc['villaNo']}'.trim()}',
            if ('${dc['floor'] ?? ''}'.trim().isNotEmpty) '${dc['floor']}'.trim(),
          ].join(', ')
        : '';

    final head = Wrap(
      spacing: 10,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(dc is Map ? 'DC ${dc['dcNo'] ?? ''}' : 'Removed DC',
            style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
                fontFeatures: kTabular)),
        if (type.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.green.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(type,
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.green)),
          ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: head),
          if (showHours)
            Padding(
              padding: const EdgeInsets.only(left: 8, top: 2),
              child: Text('${hoursText(rowHours)} h, ${rupees(rowAmount(row))}',
                  style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                      fontFeatures: kTabular)),
            ),
        ]),
        if (place.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(place,
              style: const TextStyle(fontSize: 13.5, color: AppColors.muted)),
        ],
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final x in emps) _EmpChip(line: x as Map),
        ]),
      ]),
    );
  }
}

/// One employee line: name, hours × rate, and the wage.
class _EmpChip extends StatelessWidget {
  final Map line;
  const _EmpChip({required this.line});

  @override
  Widget build(BuildContext context) {
    final name = '${line['employee']?['name'] ?? 'Removed employee'}';
    final hours = (line['hours'] as num?) ?? 0;
    final rate = lineRate(line);
    final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    return Container(
      padding: const EdgeInsets.fromLTRB(5, 5, 12, 5),
      decoration: BoxDecoration(
        color: AppColors.paper,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        CircleAvatar(
          radius: 15,
          backgroundColor: AppColors.forest,
          child: Text(initial,
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Colors.white)),
        ),
        const SizedBox(width: 9),
        Flexible(
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink)),
                Text(
                    rate > 0
                        ? '${hoursText(hours)} h × ${rupees(rate)}'
                        : '${hoursText(hours)} h, no rate',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12.5,
                        color: rate > 0 ? AppColors.muted : AppColors.brick,
                        fontFeatures: kTabular)),
              ]),
        ),
        const SizedBox(width: 12),
        Text(rupees(lineAmount(line)),
            style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.forest,
                fontFeatures: kTabular)),
      ]),
    );
  }
}

/// All hours in one entry.
double entryHours(Map e) => [
      for (final r in (e['rows'] as List? ?? const []))
        for (final x in (r['employees'] as List? ?? const []))
          (x['hours'] as num?)?.toDouble() ?? 0
    ].fold(0.0, (s, h) => s + h);

/// Rupees per hour for one employee line: the rate saved with the entry,
/// or the employee's hour rate for entries saved before rates were kept.
double lineRate(Map x) =>
    ((x['rate'] ?? (x['employee'] is Map ? x['employee']['hourRate'] : null) ?? 0)
            as num)
        .toDouble();

double lineAmount(Map x) =>
    ((x['hours'] as num?)?.toDouble() ?? 0) * lineRate(x);

double rowAmount(Map r) => [
      for (final x in (r['employees'] as List? ?? const [])) lineAmount(x as Map)
    ].fold(0.0, (s, a) => s + a);

double entryAmount(Map e) => [
      for (final r in (e['rows'] as List? ?? const [])) rowAmount(r as Map)
    ].fold(0.0, (s, a) => s + a);

String rupees(num v) => '₹${money(v)}';

/// Narrows entries to one employee, DC and/or type. Entries keep only the
/// rows and employee lines that match, so hours and amounts add up to
/// what the filter asks for. Entries with nothing left are dropped.
List<Map> filterEntries(List entries,
    {String? employee, String? dc, String? type}) {
  if (employee == null && dc == null && type == null) {
    return [for (final e in entries) e as Map];
  }
  final out = <Map>[];
  for (final e in entries) {
    final rows = <Map>[];
    for (final r in (e['rows'] as List? ?? const [])) {
      final m = r['measurement'];
      if (dc != null && (m is Map ? m['_id'] : m) != dc) continue;
      if (type != null && '${r['measurementType'] ?? ''}' != type) continue;
      final emps = [
        for (final x in (r['employees'] as List? ?? const []))
          if (employee == null ||
              (x['employee'] is Map ? x['employee']['_id'] : x['employee']) ==
                  employee)
            x as Map,
      ];
      if (emps.isEmpty) continue;
      rows.add({...r as Map, 'employees': emps});
    }
    if (rows.isNotEmpty) out.add({...e as Map, 'rows': rows});
  }
  return out;
}

String hoursText(num h) =>
    h == h.roundToDouble() ? '${h.round()}' : h.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');

/// "DC 2026-12-0001, Villa 02, F.F (Lintel shuttering)"
String dcTitle(dynamic dc) {
  if (dc is! Map) return 'Removed DC';
  return [
    'DC ${dc['dcNo'] ?? ''}',
    if ('${dc['villaNo'] ?? ''}'.trim().isNotEmpty)
      'Villa ${'${dc['villaNo']}'.trim()}',
    if ('${dc['floor'] ?? ''}'.trim().isNotEmpty) '${dc['floor']}'.trim(),
  ].join(', ');
}

/// The measurement types used in a DC's rows, in the order they appear.
List<String> dcTypes(dynamic dc) {
  final out = <String>[];
  for (final r in (dc is Map ? dc['rows'] as List? : null) ?? const []) {
    if (r['type'] == 'open') continue;
    final t = '${r['measurementTypeName'] ?? ''}'.trim();
    if (t.isNotEmpty && !out.contains(t)) out.add(t);
  }
  return out;
}

class _Row {
  /// Keeps each row's fields with that row when another row is removed.
  final Key key = UniqueKey();
  String? dc;
  String? type;
  final List<String> emps = [];
  final Map<String, TextEditingController> hours = {}, rates = {};

  /// New employees get [rateOf] (their hour rate from the master).
  void setEmployees(Iterable<String> ids, {double Function(String id)? rateOf}) {
    for (final id in emps.where((e) => !ids.contains(e)).toList()) {
      hours.remove(id)?.dispose();
      rates.remove(id)?.dispose();
    }
    emps
      ..removeWhere((e) => !ids.contains(e))
      ..addAll(ids.where((e) => !emps.contains(e)));
    for (final id in emps) {
      hours.putIfAbsent(id, () => TextEditingController());
      rates.putIfAbsent(id, () {
        final r = rateOf?.call(id) ?? 0;
        return TextEditingController(text: r > 0 ? hoursText(r) : '');
      });
    }
  }

  double hoursOf(String id) => double.tryParse(hours[id]?.text ?? '') ?? 0;
  double rateOf(String id) =>
      double.tryParse((rates[id]?.text ?? '').replaceAll(',', '')) ?? 0;
  double amountOf(String id) => hoursOf(id) * rateOf(id);

  double get total => emps.fold(0.0, (s, id) => s + hoursOf(id));
  double get amount => emps.fold(0.0, (s, id) => s + amountOf(id));

  void dispose() {
    for (final c in [...hours.values, ...rates.values]) {
      c.dispose();
    }
  }
}

class MesrEmpForm extends StatefulWidget {
  final Map? entry;
  final List dcs, employees;
  final VoidCallback onSaved;
  const MesrEmpForm(
      {super.key,
      this.entry,
      required this.dcs,
      required this.employees,
      required this.onSaved});
  @override
  State<MesrEmpForm> createState() => _MesrEmpFormState();
}

class _MesrEmpFormState extends State<MesrEmpForm> {
  final _formKey = GlobalKey<FormState>();
  late final Map? _e = widget.entry;
  late DateTime _date =
      _e == null ? DateUtils.dateOnly(DateTime.now()) : parseDay('${_e!['date']}');
  late final _note = TextEditingController(text: '${_e?['note'] ?? ''}');
  final List<_Row> _rows = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    for (final r in (_e?['rows'] as List? ?? const [])) {
      final row = _Row()
        ..dc = r['measurement'] is Map ? r['measurement']['_id'] : null
        ..type = '${r['measurementType'] ?? ''}'.isEmpty
            ? null
            : '${r['measurementType']}';
      for (final x in (r['employees'] as List? ?? const [])) {
        final id = x['employee'] is Map ? x['employee']['_id'] : null;
        if (id == null) continue;
        row.setEmployees([...row.emps, id], rateOf: (_) => lineRate(x));
        row.hours[id]!.text = hoursText((x['hours'] as num?) ?? 0);
      }
      _rows.add(row);
    }
    if (_rows.isEmpty) _rows.add(_Row());
  }

  @override
  void dispose() {
    _note.dispose();
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  Map? _dc(String? id) {
    for (final d in widget.dcs) {
      if (d['_id'] == id) return d as Map;
    }
    return null;
  }

  Map? _emp(String id) {
    for (final e in widget.employees) {
      if (e['_id'] == id) return e as Map;
    }
    return null;
  }

  Future<void> _pickDc(_Row row) async {
    final id = await showDialog<String>(
        context: context,
        builder: (_) => _DcPicker(dcs: widget.dcs, selected: row.dc));
    if (id == null || id == row.dc) return;
    setState(() {
      row.dc = id;
      final types = dcTypes(_dc(id));
      row.type = types.length == 1 ? types.first : null;
    });
  }

  Future<void> _pickEmployees(_Row row) async {
    // Inactive employees stay listed only when already on this row
    final list = widget.employees
        .where((e) => e['isActive'] != false || row.emps.contains(e['_id']))
        .toList();
    final picked = await showDialog<Set<String>>(
        context: context,
        builder: (_) => _EmployeePicker(employees: list, selected: row.emps));
    if (picked == null) return;
    setState(() => row.setEmployees(picked,
        rateOf: (id) => ((_emp(id)?['hourRate'] ?? 0) as num).toDouble()));
  }

  Future<void> _save() async {
    final ok = _formKey.currentState!.validate();
    String? problem;
    for (var i = 0; i < _rows.length && problem == null; i++) {
      final r = _rows[i];
      if (r.dc == null) {
        problem = 'Row ${i + 1}: choose a DC.';
      } else if (dcTypes(_dc(r.dc)).isNotEmpty && r.type == null) {
        problem = 'Row ${i + 1}: choose a measurement type.';
      } else if (r.emps.isEmpty) {
        problem = 'Row ${i + 1}: choose at least one employee.';
      }
    }
    if (problem != null) {
      showSnack(context, problem, error: true);
      return;
    }
    if (!ok) return;
    setState(() => _saving = true);
    final body = {
      'date': isoDay(_date),
      'note': _note.text.trim(),
      'rows': [
        for (final r in _rows)
          {
            'measurement': r.dc,
            'measurementType': r.type ?? '',
            'employees': [
              for (final id in r.emps)
                {
                  'employee': id,
                  'hours': double.parse(r.hours[id]!.text),
                  'rate': r.rateOf(id),
                }
            ],
          }
      ],
    };
    final res = _e == null
        ? await ApiService.post('/mesr-work', body)
        : await ApiService.put('/mesr-work/${_e!['_id']}', body);
    if (!mounted) return;
    setState(() => _saving = false);
    final saved = res['success'] == true;
    if (saved) {
      Navigator.pop(context);
      widget.onSaved();
    }
    showSnack(context, saved ? 'Entry saved' : '${res['message']}',
        error: !saved);
  }

  @override
  Widget build(BuildContext context) {
    final total = _rows.fold<double>(0, (s, r) => s + r.total);
    return SidePanelForm(
      formKey: _formKey,
      title: _e == null ? 'Add entry' : 'Edit entry',
      saveLabel: 'Save entry',
      saving: _saving,
      onSave: _save,
      children: [
        DatePickerField(
            label: 'Date',
            value: _date,
            onChanged: (d) => setState(() => _date = d)),
        for (var i = 0; i < _rows.length; i++) _rowCard(i),
        OutlinedButton.icon(
          onPressed: () => setState(() => _rows.add(_Row())),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add row'),
        ),
        TextFormField(
            controller: _note,
            decoration: const InputDecoration(labelText: 'Note (optional)')),
        Row(children: [
          const Text('Total hours',
              style: TextStyle(fontSize: 16, color: AppColors.muted)),
          const Spacer(),
          Text(hoursText(total),
              style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  fontFeatures: kTabular)),
        ]),
        Row(children: [
          const Expanded(child: Text('Total wages',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 16, color: AppColors.muted))),
          Text(rupees(_rows.fold<double>(0, (s, r) => s + r.amount)),
              style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.forest,
                  fontFeatures: kTabular)),
        ]),
      ],
    );
  }

  Widget _rowCard(int i) {
    final row = _rows[i];
    final dc = _dc(row.dc);
    final types = dcTypes(dc);
    // A type saved earlier stays selectable even if the DC changed since
    final typeItems = [
      ...types,
      if (row.type != null && !types.contains(row.type)) row.type!,
    ];
    return Container(
      key: row.key,
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 12),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.line),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text('Row ${i + 1}',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(width: 8),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: row.emps.isEmpty
                  ? null
                  : Text('${hoursText(row.total)} h, ${rupees(row.amount)}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          fontFeatures: kTabular)),
            ),
          ),
          IconButton(
            tooltip: 'Remove row',
            onPressed: _rows.length == 1
                ? null
                : () => setState(() => _rows.removeAt(i).dispose()),
            icon: const Icon(Icons.remove_circle_outline_rounded,
                color: AppColors.brick),
          ),
        ]),
        const SizedBox(height: 4),
        _PickField(
          label: 'DC',
          value: row.dc == null
              ? null
              : dc == null
                  ? 'Removed DC'
                  : dcTitle(dc),
          hint: 'Choose a DC',
          icon: Icons.receipt_long_outlined,
          onTap: () => _pickDc(row),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: ValueKey('type-${row.key}-${row.dc}'),
          initialValue: row.type,
          isExpanded: true,
          decoration: InputDecoration(
              labelText: 'Measurement type',
              helperText: row.dc != null && typeItems.isEmpty
                  ? 'This DC has no measurement types'
                  : null),
          items: [
            for (final t in typeItems)
              DropdownMenuItem(
                  value: t, child: Text(t, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: typeItems.isEmpty
              ? null
              : (v) => setState(() => row.type = v),
        ),
        const SizedBox(height: 12),
        _PickField(
          label: 'Employees',
          value: row.emps.isEmpty
              ? null
              : row.emps.length == 1
                  ? '1 employee'
                  : '${row.emps.length} employees',
          hint: 'Choose employees',
          icon: Icons.groups_outlined,
          onTap: () => _pickEmployees(row),
        ),
        for (final id in row.emps)
          Container(
            margin: const EdgeInsets.only(top: 10, right: 6),
            padding: const EdgeInsets.fromLTRB(12, 4, 4, 12),
            decoration: BoxDecoration(
              color: AppColors.paper,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(children: [
              Row(children: [
                Expanded(
                  child: Text('${_emp(id)?['name'] ?? 'Removed employee'}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600)),
                ),
                Text(rupees(row.amountOf(id)),
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.forest,
                        fontFeatures: kTabular)),
                IconButton(
                  tooltip: 'Remove employee',
                  onPressed: () => setState(() =>
                      row.setEmployees(row.emps.where((e) => e != id).toList())),
                  icon: const Icon(Icons.close_rounded, size: 18),
                ),
              ]),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: TextFormField(
                    controller: row.hours[id],
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textAlign: TextAlign.end,
                    decoration: const InputDecoration(
                        isDense: true,
                        fillColor: Colors.white,
                        hintText: 'Hours',
                        suffixText: 'h'),
                    onChanged: (_) => setState(() {}),
                    validator: (v) => (double.tryParse(v ?? '') ?? 0) > 0
                        ? null
                        : 'Enter hours',
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(10, 12, 10, 0),
                  child: Text('×',
                      style: TextStyle(fontSize: 16, color: AppColors.muted)),
                ),
                // The rate comes from the Employee master and can't be changed here
                Expanded(
                  child: InputDecorator(
                    decoration: InputDecoration(
                      isDense: true,
                      filled: true,
                      fillColor: AppColors.line.withValues(alpha: 0.35),
                      suffixIcon: const Icon(Icons.lock_outline_rounded,
                          size: 16, color: AppColors.muted),
                      suffixIconConstraints:
                          const BoxConstraints(minWidth: 30, minHeight: 20),
                    ),
                    child: Text(
                        row.rateOf(id) > 0
                            ? '${rupees(row.rateOf(id))}/h'
                            : 'No rate',
                        textAlign: TextAlign.end,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 15,
                            color: row.rateOf(id) > 0
                                ? AppColors.ink
                                : AppColors.brick,
                            fontFeatures: kTabular)),
                  ),
                ),
                const SizedBox(width: 8),
              ]),
            ]),
          ),
      ]),
    );
  }
}

/// Looks like a text field; opens a picker when tapped.
class _PickField extends StatelessWidget {
  final String label, hint;
  final String? value;
  final IconData icon;
  final VoidCallback onTap;
  const _PickField(
      {required this.label,
      required this.value,
      required this.hint,
      required this.icon,
      required this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: Icon(icon, size: 20),
            suffixIcon: const Icon(Icons.arrow_drop_down_rounded),
          ),
          isEmpty: value == null,
          child: Text(value ?? hint,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 16, color: value == null ? AppColors.muted : null)),
        ),
      );
}

class _DcPicker extends StatefulWidget {
  final List dcs;
  final String? selected;
  const _DcPicker({required this.dcs, this.selected});
  @override
  State<_DcPicker> createState() => _DcPickerState();
}

class _DcPickerState extends State<_DcPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final shown = widget.dcs.where((d) {
      if (q.isEmpty) return true;
      return '${d['dcNo']} ${d['villaNo']} ${d['floor']} ${d['site']} ${d['branch']?['name'] ?? ''}'
          .toLowerCase()
          .contains(q);
    }).toList();
    return AlertDialog(
      title: const Text('Choose a DC'),
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      content: SizedBox(
        width: 420,
        height: 460,
        child: Column(children: [
          TextField(
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'Search DC no, villa, floor or branch',
              prefixIcon: Icon(Icons.search_rounded, size: 18),
              isDense: true,
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: shown.isEmpty
                ? const Center(child: Text('No DC matches'))
                : ListView.builder(
                    itemCount: shown.length,
                    itemBuilder: (_, i) {
                      final d = shown[i] as Map;
                      final types = dcTypes(d);
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        selected: d['_id'] == widget.selected,
                        title: Text(dcTitle(d)),
                        subtitle: Text([
                          if (d['date'] != null)
                            DateFormat('d MMM yyyy')
                                .format(parseDay('${d['date']}')),
                          if (d['branch'] is Map) '${d['branch']['name']}',
                          if (types.isNotEmpty) types.join(', '),
                        ].join(', ')),
                        onTap: () => Navigator.pop(context, d['_id']),
                      );
                    },
                  ),
          ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
      ],
    );
  }
}

class _EmployeePicker extends StatefulWidget {
  final List employees;
  final List<String> selected;
  const _EmployeePicker({required this.employees, required this.selected});
  @override
  State<_EmployeePicker> createState() => _EmployeePickerState();
}

class _EmployeePickerState extends State<_EmployeePicker> {
  late final Set<String> _picked = {...widget.selected};
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final shown = widget.employees
        .where((e) =>
            q.isEmpty ||
            '${e['name']} ${e['empCode'] ?? ''}'.toLowerCase().contains(q))
        .toList();
    final ids = [for (final e in shown) e['_id'] as String];
    final allPicked = ids.isNotEmpty && ids.every(_picked.contains);
    return AlertDialog(
      title: const Text('Choose employees'),
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      content: SizedBox(
        width: 380,
        height: 440,
        child: Column(children: [
          TextField(
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'Search name or code',
              prefixIcon: Icon(Icons.search_rounded, size: 18),
              isDense: true,
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
          CheckboxListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: allPicked,
            title: Text(q.isEmpty ? 'Select all' : 'Select all shown',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            onChanged: ids.isEmpty
                ? null
                : (v) => setState(() =>
                    v == true ? _picked.addAll(ids) : _picked.removeAll(ids)),
          ),
          const Divider(height: 1),
          Expanded(
            child: shown.isEmpty
                ? const Center(child: Text('No employee matches'))
                : ListView.builder(
                    itemCount: shown.length,
                    itemBuilder: (_, i) {
                      final e = shown[i];
                      final id = e['_id'] as String;
                      final code = '${e['empCode'] ?? ''}';
                      return CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: _picked.contains(id),
                        title: Text('${e['name'] ?? ''}'),
                        subtitle: code.isEmpty ? null : Text(code),
                        onChanged: (v) => setState(() =>
                            v == true ? _picked.add(id) : _picked.remove(id)),
                      );
                    },
                  ),
          ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
          onPressed: () => Navigator.pop(context, _picked),
          child: Text(_picked.length == 1
              ? 'Add 1 employee'
              : 'Add ${_picked.length} employees'),
        ),
      ],
    );
  }
}

/// The list as a PDF: one line per employee with hours, rate and wage,
/// grouped by entry and DC, with each row's totals and a grand total.
Future<Uint8List> buildMesrEmpPdf(List entries,
    {required DateTime from,
    required DateTime to,
    String search = '',
    List<String> filters = const []}) {
  final day = DateFormat('dd-MMM-yy');
  final lines = <PdfRow>[];
  final dcs = <String>{}, emps = <String>{};
  var total = 0.0, totalAmount = 0.0;
  var shade = false;
  // Oldest first, as a register reads
  final sorted = [...entries]
    ..sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));
  for (final e in sorted) {
    final date = day.format(parseDay('${e['date']}'));
    var firstOfEntry = true;
    for (final r in (e['rows'] as List? ?? const [])) {
      final dc = r['measurement'];
      if (dc is Map) dcs.add('${dc['_id']}');
      final list = (r['employees'] as List? ?? const []);
      var firstOfRow = true;
      var rowHours = 0.0, rowAmt = 0.0;
      for (final x in list) {
        final h = (x['hours'] as num?)?.toDouble() ?? 0;
        final rate = lineRate(x as Map);
        rowHours += h;
        rowAmt += h * rate;
        if (x['employee'] is Map) emps.add('${x['employee']['_id']}');
        lines.add(PdfRow([
          firstOfEntry ? date : '',
          firstOfRow ? (dc is Map ? '${dc['dcNo'] ?? ''}' : 'Removed DC') : '',
          firstOfRow && dc is Map ? '${dc['villaNo'] ?? ''}'.trim() : '',
          firstOfRow && dc is Map ? '${dc['floor'] ?? ''}'.trim() : '',
          firstOfRow ? '${r['measurementType'] ?? ''}' : '',
          '${x['employee'] is Map ? x['employee']['name'] : 'Removed employee'}',
          hoursText(h),
          rate > 0 ? money(rate) : '-',
          money(h * rate),
        ], shaded: shade));
        firstOfEntry = false;
        firstOfRow = false;
      }
      if (list.length > 1) {
        lines.add(PdfRow([
          '', '', '', '', '', 'Row total', hoursText(rowHours), '', money(rowAmt)
        ], bold: const {5, 6, 8}, shaded: shade));
      }
      total += rowHours;
      totalAmount += rowAmt;
    }
    shade = !shade;
  }
  return buildReportPdf(
    title: 'Mesur VS Emp',
    from: from,
    to: to,
    filters: [
      ...filters,
      if (search.trim().isNotEmpty) 'Search: "${search.trim()}"',
    ],
    figures: [
      PdfFigure('Entries', '${entries.length}'),
      PdfFigure('DCs', '${dcs.length}'),
      PdfFigure('Employees', '${emps.length}'),
      PdfFigure('Total hours', hoursText(total)),
      PdfFigure('Total wages', money(totalAmount),
          color: pdfGreen, strong: true),
    ],
    tables: [
      PdfTable(
        columns: const [
          PdfCol('Date', width: 50),
          PdfCol('DC No', width: 64),
          PdfCol('Villa', width: 34),
          PdfCol('Floor', flex: 1.3),
          PdfCol('Meas. type', flex: 1.2),
          PdfCol('Employee', flex: 1.4),
          PdfCol('Hours', width: 38, numeric: true),
          PdfCol('Rate', width: 50, numeric: true),
          PdfCol('Amount', width: 64, numeric: true),
        ],
        rows: lines,
        total: PdfRow([
          '', '', '', '', '', 'Total', hoursText(total), '', money(totalAmount)
        ], strong: true),
      ),
    ],
  );
}
