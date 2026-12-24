import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../services/vendor_ledger.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/screen_header.dart';
import '../../widgets/side_panel.dart';

class TransporterScreen extends StatefulWidget {
  const TransporterScreen({super.key});
  @override
  State<TransporterScreen> createState() => _TransporterScreenState();
}

class _TransporterScreenState extends State<TransporterScreen> {
  List _transporters = [];
  bool _loading = true;
  String? _error;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await ApiService.get('/transporters');
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = res['success'] == true ? null : '${res['message']}';
      _transporters = res['data'] ?? [];
    });
  }

  List get _filtered {
    final q = _search.trim().toLowerCase();
    if (q.isEmpty) return _transporters;
    return _transporters
        .where((v) => ['name', 'contactPerson', 'phone']
            .any((k) => '${v[k] ?? ''}'.toLowerCase().contains(q)))
        .toList();
  }

  void _openForm([Map? transporter]) =>
      openSidePanel(context, _TransporterForm(transporter: transporter, onSaved: _load));

  Future<void> _delete(Map v) async {
    if (!await confirmDelete(context)) return;
    final res = await ApiService.delete('/transporters/${v['_id']}');
    if (!mounted) return;
    final ok = res['success'] == true;
    showSnack(context, ok ? 'Transporter deleted' : '${res['message']}', error: !ok);
    if (ok) _load();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _filtered;
    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(children: [
        ScreenHeader(
          title: 'Transporters',
          subtitle: 'Lorry and vehicle owners, and what you owe them for trips',
          onRefresh: _load,
          onSearchChanged: (v) => setState(() => _search = v),
          searchHint: 'Name or phone',
          onAdd: _openForm,
          addLabel: 'Add transporter',
        ),
        Expanded(
          child: _loading
              ? const AppLoader()
              : _error != null
                  ? EmptyState(
                      message: _error!, icon: Icons.cloud_off_rounded)
                  : rows.isEmpty
                      ? EmptyState(
                          icon: Icons.local_shipping_outlined,
                          message: _search.trim().isEmpty
                              ? 'No transporters yet. Add one, then choose it on each transport entry.'
                              : 'No transporter matches "${_search.trim()}".')
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          itemCount: rows.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (_, i) => _row(rows[i] as Map),
                        ),
        ),
      ]),
    );
  }

  Widget _row(Map v) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final inactive = v['isActive'] == false;
    final balance = (v['balance'] as num?) ?? 0;
    String s(String k) => '${v[k] ?? ''}'.trim();
    final contact =
        [s('contactPerson'), s('phone')].where((t) => t.isNotEmpty).join(', ');
    const small = TextStyle(fontSize: 14, color: AppColors.muted);
    return Padding(
      padding: EdgeInsets.fromLTRB(wide ? 28 : 16, 12, wide ? 20 : 6, 12),
      child: Row(children: [
        Expanded(
          flex: 3,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s('name'),
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: inactive ? AppColors.muted : AppColors.ink)),
            if (inactive) const Text('Inactive', style: small),
            if (contact.isNotEmpty) Text(contact, style: small),
          ]),
        ),
        if (wide)
          Expanded(
            flex: 3,
            child: Text(
                [
                  s('address'),
                  switch (v['trips'] ?? 0) { 0 => '', 1 => '1 trip', final n => '$n trips' }
                ].where((t) => t.isNotEmpty).join('\n'),
                style: small),
          ),
        const SizedBox(width: 12),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('₹${money(balance.abs())}',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  fontFeatures: kTabular,
                  color: balance > 0 ? AppColors.brick : AppColors.green)),
          Text(balance == 0 ? 'Settled' : balanceLabel(balance), style: small),
        ]),
        if (context.read<AuthService>().isAdmin)
          RowMenu(onEdit: () => _openForm(v), onDelete: () => _delete(v))
        else
          const SizedBox(width: 10),
      ]),
    );
  }
}

class _TransporterForm extends StatefulWidget {
  final Map? transporter;
  final VoidCallback onSaved;
  const _TransporterForm({this.transporter, required this.onSaved});
  @override
  State<_TransporterForm> createState() => _TransporterFormState();
}

class _TransporterFormState extends State<_TransporterForm> {
  final _formKey = GlobalKey<FormState>();
  late final _c = {
    for (final k in [
      'name', 'contactPerson', 'phone', 'address' //
    ])
      k: TextEditingController(text: '${widget.transporter?[k] ?? ''}'),
  };
  late final num _openingWas = (widget.transporter?['openingBalance'] as num?) ?? 0;
  late final _opening = TextEditingController(
      text: _openingWas == 0 ? '' : _openingWas.abs().toStringAsFixed(2));
  late bool _advance = _openingWas < 0;
  late bool _active = widget.transporter?['isActive'] != false;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    _opening.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final opening = double.tryParse(_opening.text.replaceAll(',', '')) ?? 0;
    final body = <String, dynamic>{
      for (final e in _c.entries) e.key: e.value.text.trim(),
      'openingBalance': _advance ? -opening : opening,
      'isActive': _active,
    };
    final id = widget.transporter?['_id'];
    final res = id == null
        ? await ApiService.post('/transporters', body)
        : await ApiService.put('/transporters/$id', body);
    if (!mounted) return;
    setState(() => _saving = false);
    final ok = res['success'] == true;
    if (ok) {
      Navigator.pop(context);
      widget.onSaved();
    }
    showSnack(context, ok ? 'Transporter saved' : '${res['message']}', error: !ok);
  }

  Widget _field(String key, String label,
          {TextInputType? type, int lines = 1, String? Function(String?)? check}) =>
      TextFormField(
        controller: _c[key],
        keyboardType: type,
        maxLines: lines,
        decoration: InputDecoration(labelText: label),
        validator: check,
      );

  @override
  Widget build(BuildContext context) => SidePanelForm(
        formKey: _formKey,
        title: widget.transporter == null ? 'Add transporter' : 'Edit transporter',
        saveLabel: 'Save transporter',
        saving: _saving,
        onSave: _save,
        children: [
          _field('name', 'Transporter name',
              check: (v) =>
                  (v ?? '').trim().isEmpty ? 'Enter the transporter name' : null),
          _field('contactPerson', 'Contact person'),
          _field('phone', 'Phone', type: TextInputType.phone),
            _field('address', 'Address', lines: 3, type: TextInputType.multiline),
          TextFormField(
            controller: _opening,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
                labelText: 'Opening balance',
                prefixText: '₹ ',
                helperText: 'What you owed before the first trip entered here'),
            validator: (v) {
              final t = (v ?? '').replaceAll(',', '').trim();
              final n = t.isEmpty ? 0 : double.tryParse(t);
              return n == null || n < 0 ? 'Enter a number, such as 2500' : null;
            },
          ),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('We owe them')),
              ButtonSegment(value: true, label: Text('We paid in advance')),
            ],
            selected: {_advance},
            onSelectionChanged: (s) => setState(() => _advance = s.first),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Active'),
            subtitle: const Text('Inactive transporters are hidden from new entries'),
            value: _active,
            onChanged: (v) => setState(() => _active = v),
          ),
        ],
      );
}
