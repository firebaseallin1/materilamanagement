import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../services/vendor_ledger.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/screen_header.dart';
import '../../widgets/side_panel.dart';

/// Bills from vendors, payments to them, and adjustments.
class VendorEntryScreen extends StatefulWidget {
  const VendorEntryScreen({super.key});
  @override
  State<VendorEntryScreen> createState() => _VendorEntryScreenState();
}

class _VendorEntryScreenState extends State<VendorEntryScreen> {
  List _rows = [], _vendors = [], _branches = [];
  bool _loading = true;
  String? _error, _vendorId;
  String _search = '';
  late DateTime _from = financialYearStart(DateTime.now());
  DateTime _to = DateUtils.dateOnly(DateTime.now());

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await Future.wait([
      ApiService.get('/vendor-entries', params: {
        'from': isoDay(_from),
        'to': isoDay(_to),
        if (_vendorId != null) 'vendor': _vendorId!,
      }),
      ApiService.get('/vendors'),
      ApiService.get('/branches', params: {'isActive': 'true', 'limit': '1000'}),
    ]);
    if (!mounted) return;
    final failed = res.take(2).where((r) => r['success'] != true);
    setState(() {
      _loading = false;
      _error = failed.isEmpty ? null : '${failed.first['message']}';
      _rows = res[0]['data'] ?? [];
      _vendors = res[1]['data'] ?? [];
      _branches = res[2]['data'] ?? [];
    });
  }

  List get _filtered {
    final q = _search.trim().toLowerCase();
    if (q.isEmpty) return _rows;
    return _rows
        .where((r) => '${r['vendor']?['name']} ${r['refNo']} ${r['description']}'
            .toLowerCase()
            .contains(q))
        .toList();
  }

  void _openForm([Map? entry]) {
    final usable = _vendors
        .where((v) =>
            v['isActive'] != false || v['_id'] == entry?['vendor']?['_id'])
        .toList();
    if (usable.isEmpty) {
      showAppDialog(context, 'Add a vendor under Masters, Vendors first.',
          title: 'No vendors yet', type: AppDialogType.info);
      return;
    }
    openSidePanel(
        context,
        VendorEntryForm(
            entry: entry,
            vendors: usable,
            branches: _branches,
            vendorId: _vendorId,
            onSaved: _load));
  }

  Future<void> _delete(Map r) async {
    if (!await confirmDelete(context)) return;
    final res = await ApiService.delete('/vendor-entries/${r['_id']}');
    if (!mounted) return;
    final ok = res['success'] == true;
    showSnack(context, ok ? 'Entry deleted' : '${res['message']}', error: !ok);
    if (ok) _load();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _filtered;
    double sum(String k) =>
        rows.fold(0, (s, r) => s + ((r[k] as num?)?.toDouble() ?? 0));
    final owed = _vendors
        .where((v) => _vendorId == null || v['_id'] == _vendorId)
        .fold<double>(0, (s, v) => s + ((v['balance'] as num?) ?? 0));
    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(children: [
        ScreenHeader(
          title: 'Vendor Entry',
          subtitle: 'Bills from vendors and payments to them',
          onRefresh: _load,
          onSearchChanged: (v) => setState(() => _search = v),
          searchHint: 'Vendor, bill number or note',
          onAdd: _loading || _error != null ? null : _openForm,
          addLabel: 'Add entry',
        ),
        VendorFilters(
          vendors: _vendors,
          vendorId: _vendorId,
          allowAll: true,
          from: _from,
          to: _to,
          onChanged: (vendor, from, to) {
            _vendorId = vendor;
            _from = from;
            _to = to;
            _load();
          },
        ),
        Expanded(
          child: _loading
              ? const AppLoader()
              : _error != null
                  ? EmptyState(message: _error!, icon: Icons.cloud_off_rounded)
                  : Column(children: [
                      _totals(sum('debit'), sum('credit'), owed),
                      const Divider(height: 1),
                      Expanded(
                        child: rows.isEmpty
                            ? const EmptyState(
                                icon: Icons.receipt_long_outlined,
                                message:
                                    'No entries for these dates. Add a bill or a payment.')
                            : ListView.separated(
                                itemCount: rows.length,
                                separatorBuilder: (_, __) =>
                                    const Divider(height: 1),
                                itemBuilder: (_, i) => _row(rows[i] as Map),
                              ),
                      ),
                    ]),
        ),
      ]),
    );
  }

  Widget _totals(double billed, double paid, double owed) {
    Widget cell(String label, double v, Color color) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label,
                style: const TextStyle(fontSize: 14, color: AppColors.muted)),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('₹${money(v)}',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      fontFeatures: kTabular,
                      color: color)),
            ),
          ]),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      child: Row(children: [
        cell('Billed', billed, AppColors.ink),
        const SizedBox(width: 12),
        cell('Paid', paid, AppColors.green),
        const SizedBox(width: 12),
        cell(owed < 0 ? 'Advance today' : 'To pay today', owed.abs(),
            owed > 0 ? AppColors.brick : AppColors.green),
      ]),
    );
  }

  Widget _row(Map r) {
    final lowers = ((r['credit'] as num?) ?? 0) > 0;
    final ref = '${r['refNo'] ?? ''}';
    final detail = [
      DateFormat('d MMM yyyy').format(parseDay(r['date'])),
      '${kEntryKinds[r['kind']]}${ref.isEmpty ? '' : ' $ref'}',
      if (r['kind'] == 'payment') kPaymentModes[r['paymentMode']] ?? '',
      '${r['branch']?['name'] ?? ''}',
    ].where((t) => t.isNotEmpty).join(', ');
    final note = '${r['description'] ?? ''}';
    const small = TextStyle(fontSize: 14, color: AppColors.muted);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 11, 6, 11),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${r['vendor']?['name'] ?? '–'}',
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w600)),
            Text(detail, style: small),
            if (note.isNotEmpty) Text(note, style: small),
          ]),
        ),
        const SizedBox(width: 12),
        Text('${lowers ? '−' : '+'} ₹${money((r['amount'] as num?) ?? 0)}',
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                fontFeatures: kTabular,
                color: lowers ? AppColors.green : AppColors.ink)),
        if (context.read<AuthService>().isAdmin)
          RowMenu(onEdit: () => _openForm(r), onDelete: () => _delete(r))
        else
          const SizedBox(width: 10),
      ]),
    );
  }
}

/// Vendor and date range, shared by the entry list and the statement.
class VendorFilters extends StatelessWidget {
  final List vendors;
  final String? vendorId;
  final bool allowAll;
  final String label;
  final DateTime from, to;
  final void Function(String? vendorId, DateTime from, DateTime to) onChanged;
  const VendorFilters({
    super.key,
    required this.vendors,
    required this.vendorId,
    required this.from,
    required this.to,
    required this.onChanged,
    this.allowAll = false,
    this.label = 'Vendor',
  });

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: LayoutBuilder(builder: (_, c) {
          final vendor = DropdownButtonFormField<String?>(
            // Rebuild when the list arrives, so the chosen name appears
            key: ValueKey('${vendors.length}$vendorId'),
            initialValue:
                vendors.any((v) => v['_id'] == vendorId) ? vendorId : null,
            isExpanded: true,
            decoration: InputDecoration(labelText: label),
            items: [
              if (allowAll)
                const DropdownMenuItem(value: null, child: Text('All vendors')),
              for (final v in vendors)
                DropdownMenuItem(
                    value: v['_id'] as String,
                    child:
                        Text('${v['name']}', overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => onChanged(v, from, to),
          );
          final start = DatePickerField(
              label: 'From',
              value: from,
              lastDate: to,
              onChanged: (d) => onChanged(vendorId, d, to));
          final end = DatePickerField(
              label: 'To',
              value: to,
              firstDate: from,
              onChanged: (d) => onChanged(vendorId, from, d));
          const gap = SizedBox(width: 12, height: 12);
          return c.maxWidth >= 720
              ? Row(children: [
                  Expanded(flex: 2, child: vendor),
                  gap,
                  Expanded(child: start),
                  gap,
                  Expanded(child: end),
                ])
              : Column(children: [
                  vendor,
                  gap,
                  Row(children: [
                    Expanded(child: start),
                    gap,
                    Expanded(child: end),
                  ]),
                ]);
        }),
      );
}

class VendorEntryForm extends StatefulWidget {
  final Map? entry;
  final List vendors, branches;
  final String? vendorId;
  final VoidCallback onSaved;
  const VendorEntryForm(
      {super.key,
      this.entry,
      required this.vendors,
      required this.branches,
      this.vendorId,
      required this.onSaved});
  @override
  State<VendorEntryForm> createState() => _VendorEntryFormState();
}

class _VendorEntryFormState extends State<VendorEntryForm> {
  final _formKey = GlobalKey<FormState>();
  late final Map? _e = widget.entry;
  late String _kind = _e?['kind'] ?? 'purchase';
  late String? _vendor = _e?['vendor']?['_id'] ??
      (widget.vendors.any((v) => v['_id'] == widget.vendorId)
          ? widget.vendorId
          : null);
  late String? _branch =
      widget.branches.any((b) => b['_id'] == _e?['branch']?['_id'])
          ? _e!['branch']['_id']
          : null;
  late String _mode = _e?['paymentMode'] ?? 'upi';
  late DateTime _date = _e == null
      ? DateUtils.dateOnly(DateTime.now())
      : parseDay(_e!['date']);
  late final _amount = TextEditingController(
      text: _e == null ? '' : (_e!['amount'] as num).toStringAsFixed(2));
  late final _ref = TextEditingController(text: '${_e?['refNo'] ?? ''}');
  late final _note = TextEditingController(text: '${_e?['description'] ?? ''}');
  bool _saving = false;

  bool get _isAdjust => _kind.startsWith('adjust');

  @override
  void dispose() {
    _amount.dispose();
    _ref.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final body = <String, dynamic>{
      'kind': _kind,
      'vendor': _vendor,
      // Keep a branch this form can't list, such as one made inactive
      'branch': _branch ?? (_branchHidden ? _e!['branch']['_id'] : null),
      'date': isoDay(_date),
      'amount': double.parse(_amount.text.replaceAll(',', '')),
      'refNo': _ref.text.trim(),
      'description': _note.text.trim(),
      if (_kind == 'payment') 'paymentMode': _mode,
    };
    final res = _e == null
        ? await ApiService.post('/vendor-entries', body)
        : await ApiService.put('/vendor-entries/${_e!['_id']}', body);
    if (!mounted) return;
    setState(() => _saving = false);
    final ok = res['success'] == true;
    if (ok) {
      Navigator.pop(context);
      widget.onSaved();
    }
    showSnack(context, ok ? 'Entry saved' : '${res['message']}', error: !ok);
  }

  bool get _branchHidden =>
      _e?['branch'] != null &&
      !widget.branches.any((b) => b['_id'] == _e!['branch']['_id']);

  @override
  Widget build(BuildContext context) {
    final chosen = widget.vendors.where((v) => v['_id'] == _vendor);
    final num? balance = chosen.isEmpty ? null : chosen.first['balance'];
    return SidePanelForm(
      formKey: _formKey,
      title: _e == null ? 'Add entry' : 'Edit entry',
      saveLabel: 'Save entry',
      saving: _saving,
      onSave: _save,
      children: [
        // The type can't change once saved
        if (_e != null)
          Text('${kEntryKinds[_kind]}',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600))
        else
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'purchase', label: Text('Bill')),
              ButtonSegment(value: 'payment', label: Text('Payment')),
              ButtonSegment(value: 'adjust', label: Text('Adjustment')),
            ],
            selected: {_isAdjust ? 'adjust' : _kind},
            onSelectionChanged: (s) => setState(
                () => _kind = s.first == 'adjust' ? 'adjust_less' : s.first),
          ),
        if (_e == null && _isAdjust)
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'adjust_less', label: Text('Reduce balance')),
              ButtonSegment(value: 'adjust_add', label: Text('Add to balance')),
            ],
            selected: {_kind},
            onSelectionChanged: (s) => setState(() => _kind = s.first),
          ),
        DropdownButtonFormField<String>(
          initialValue: _vendor,
          isExpanded: true,
          decoration: InputDecoration(
              labelText: 'Vendor',
              helperText: balance == null
                  ? null
                  : '${balanceLabel(balance)} ₹${money(balance.abs())}'),
          items: [
            for (final v in widget.vendors)
              DropdownMenuItem(
                  value: v['_id'] as String,
                  child: Text('${v['name']}', overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => setState(() => _vendor = v),
          validator: (v) => v == null ? 'Choose a vendor' : null,
        ),
        DatePickerField(
            label: 'Date',
            value: _date,
            onChanged: (d) => setState(() => _date = d)),
        TextFormField(
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
              labelText: _kind == 'purchase'
                  ? 'Bill amount, including GST'
                  : 'Amount',
              prefixText: '₹ '),
          validator: (v) =>
              (double.tryParse((v ?? '').replaceAll(',', '')) ?? 0) > 0
                  ? null
                  : 'Enter an amount above 0',
        ),
        if (_kind == 'payment')
          DropdownButtonFormField<String>(
            initialValue: _mode,
            decoration: const InputDecoration(labelText: 'Paid by'),
            items: [
              for (final m in kPaymentModes.entries)
                DropdownMenuItem(value: m.key, child: Text(m.value)),
            ],
            onChanged: (v) => _mode = v!,
          ),
        TextFormField(
          controller: _ref,
          decoration: InputDecoration(
              labelText:
                  _kind == 'purchase' ? 'Bill number' : 'Reference number'),
        ),
        DropdownButtonFormField<String?>(
          initialValue: _branch,
          isExpanded: true,
          decoration: InputDecoration(
              labelText: 'Branch (optional)',
              helperText: _branchHidden && _branch == null
                  ? 'Now ${_e!['branch']['name']}, which is inactive'
                  : null),
          items: [
            const DropdownMenuItem(value: null, child: Text('None')),
            for (final b in widget.branches)
              DropdownMenuItem(
                  value: b['_id'] as String,
                  child: Text('${b['name']}', overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => setState(() => _branch = v),
        ),
        TextFormField(
          controller: _note,
          decoration: InputDecoration(
              labelText: 'Note',
              helperText: _kind == 'payment'
                  ? null
                  : 'Shown as the particulars on the statement'),
        ),
      ],
    );
  }
}
