import 'package:flutter/material.dart';
import '../services/api_service.dart';

/// Chooses a transporter from Masters, Transporters.
///
/// Records saved before the master existed only have a typed [name]; when it
/// matches a transporter that one is chosen, so editing an old record links it.
class TransporterField extends StatefulWidget {
  final String? id;
  final String name;
  final bool required;
  final InputDecoration decoration;

  /// Called with the chosen transporter, or null when cleared.
  final void Function(Map? transporter) onChanged;

  const TransporterField({
    super.key,
    required this.id,
    required this.name,
    required this.onChanged,
    this.required = true,
    this.decoration = const InputDecoration(labelText: 'Transporter'),
  });

  @override
  State<TransporterField> createState() => _TransporterFieldState();
}

class _TransporterFieldState extends State<TransporterField> {
  List<Map> _all = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final res = await ApiService.get('/transporters');
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = res['success'] == true ? null : '${res['message']}';
      _all = [for (final t in (res['data'] as List? ?? const [])) t as Map];
    });
    // Link an old record by its typed name
    final match = _selected;
    if (match != null && widget.id != match['_id']) widget.onChanged(match);
  }

  Map? get _selected {
    for (final t in _all) {
      if (t['_id'] == widget.id) return t;
    }
    final typed = widget.name.trim().toLowerCase();
    if (widget.id != null || typed.isEmpty) return null;
    for (final t in _all) {
      if ('${t['name']}'.trim().toLowerCase() == typed) return t;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    // Inactive transporters stay out of new entries but still show on old ones
    final options = _all
        .where((t) => t['isActive'] != false || t['_id'] == selected?['_id'])
        .toList();
    final typed = widget.name.trim();
    String? helper;
    if (_error != null) {
      helper = 'The transporter list did not load: $_error';
    } else if (!_loading && options.isEmpty) {
      helper = 'Add transporters under Masters, Transporters';
    } else if (selected == null && typed.isNotEmpty) {
      helper = 'Saved as "$typed". Choose it from the list.';
    }
    return DropdownButtonFormField<String?>(
      key: ValueKey('${_all.length}${selected?['_id']}'),
      initialValue: selected?['_id'] as String?,
      isExpanded: true,
      decoration: widget.decoration.copyWith(
        helperText: helper,
        helperMaxLines: 2,
        hintText: _loading ? 'Loading transporters' : null,
      ),
      items: [
        if (!widget.required)
          const DropdownMenuItem<String?>(value: null, child: Text('None')),
        for (final t in options)
          DropdownMenuItem<String?>(
            value: t['_id'] as String,
            child: Text('${t['name']}', overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) {
        final t = options.where((t) => t['_id'] == v).firstOrNull;
        widget.onChanged(t);
      },
      validator: (v) =>
          widget.required && v == null ? 'Choose the transporter' : null,
    );
  }
}
