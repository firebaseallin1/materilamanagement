import 'package:flutter/material.dart';

/// One choice in a [SearchSelectField].
class SelectOption {
  final String id, label;
  final String? detail;
  const SelectOption(this.id, this.label, {this.detail});
}

/// A form field that looks like a dropdown but opens a searchable list,
/// for lists too long to scroll through.
class SearchSelectField extends StatelessWidget {
  final String? value;
  final List<SelectOption> options;
  final ValueChanged<String?> onChanged;
  final InputDecoration decoration;

  /// Heading of the list.
  final String title;

  /// Shown first to clear the choice; null when a choice is required.
  final String? noneLabel;
  final String? Function(String?)? validator;

  const SearchSelectField({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    required this.decoration,
    required this.title,
    this.noneLabel,
    this.validator,
  });

  Future<void> _open(BuildContext context, FormFieldState<String> field) async {
    final picked = await showDialog<(String?,)>(
      context: context,
      builder: (_) => _SearchList(
          title: title, options: options, value: value, noneLabel: noneLabel),
    );
    if (picked == null) return;
    field.didChange(picked.$1);
    onChanged(picked.$1);
  }

  @override
  Widget build(BuildContext context) {
    return FormField<String>(
      key: ValueKey('search_select_$value'),
      initialValue: value,
      validator: validator,
      builder: (field) {
        final chosen = options.where((o) => o.id == value).firstOrNull;
        return InkWell(
          onTap: () => _open(context, field),
          borderRadius: BorderRadius.circular(10),
          child: InputDecorator(
            decoration: decoration.copyWith(
              errorText: field.errorText,
              suffixIcon: const Icon(Icons.arrow_drop_down_rounded),
            ),
            isEmpty: chosen == null,
            child: chosen == null
                ? null
                : Text(chosen.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 13, color: Color(0xFF10241A))),
          ),
        );
      },
    );
  }
}

class _SearchList extends StatefulWidget {
  final String title;
  final List<SelectOption> options;
  final String? value;
  final String? noneLabel;
  const _SearchList(
      {required this.title,
      required this.options,
      required this.value,
      required this.noneLabel});
  @override
  State<_SearchList> createState() => _SearchListState();
}

class _SearchListState extends State<_SearchList> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final shown = q.isEmpty
        ? widget.options
        : widget.options
            .where((o) =>
                o.label.toLowerCase().contains(q) ||
                (o.detail ?? '').toLowerCase().contains(q))
            .toList();
    Widget tile(String? id, String label,
        {String? detail, bool muted = false}) {
      final on = id == widget.value;
      return ListTile(
        dense: true,
        title: Text(label,
            style: TextStyle(
                fontWeight: on ? FontWeight.w700 : FontWeight.w400,
                color: muted ? Colors.grey.shade600 : null)),
        subtitle: detail == null || detail.isEmpty ? null : Text(detail),
        trailing: on
            ? const Icon(Icons.check_rounded, color: Color(0xFF067A49))
            : null,
        onTap: () => Navigator.pop(context, (id,)),
      );
    }

    return AlertDialog(
      title: Text(widget.title),
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      content: SizedBox(
        width: 380,
        height: 420,
        child: Column(children: [
          TextField(
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'Search',
              prefixIcon: Icon(Icons.search_rounded, size: 18),
              isDense: true,
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: ListView(children: [
              if (widget.noneLabel != null && q.isEmpty)
                tile(null, widget.noneLabel!, muted: true),
              for (final o in shown) tile(o.id, o.label, detail: o.detail),
              if (shown.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('Nothing matches "${_query.trim()}"',
                      textAlign: TextAlign.center),
                ),
            ]),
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
