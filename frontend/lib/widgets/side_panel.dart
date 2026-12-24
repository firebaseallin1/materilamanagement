import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'common_widgets.dart';

/// Opens [child] as a form panel sliding in from the right.
Future<void> openSidePanel(BuildContext context, Widget child) {
  final sw = MediaQuery.sizeOf(context).width;
  final width = sw > 900 ? (sw * 0.35).clamp(420.0, 560.0) : sw * 0.92;
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    transitionDuration: reduceMotion(context)
        ? Duration.zero
        : const Duration(milliseconds: 280),
    pageBuilder: (_, __, ___) => Align(
      alignment: Alignment.centerRight,
      child: Material(
        color: Colors.white,
        borderRadius: const BorderRadius.horizontal(left: Radius.circular(16)),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(width: width, height: double.infinity, child: child),
      ),
    ),
    transitionBuilder: (_, a, __, child) => SlideTransition(
      position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
          .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
      child: child,
    ),
  );
}

/// Title, scrolling fields and a save button that stays in view.
class SidePanelForm extends StatelessWidget {
  final GlobalKey<FormState> formKey;
  final String title, saveLabel;
  final bool saving;
  final VoidCallback onSave;
  final List<Widget> children;
  const SidePanelForm({
    super.key,
    required this.formKey,
    required this.title,
    required this.saveLabel,
    required this.saving,
    required this.onSave,
    required this.children,
  });

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          // Keep the save button above the phone keyboard
          padding:
              EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 8, 10),
              child: Row(children: [
                Expanded(
                  child: Text(title,
                      style: const TextStyle(
                          fontSize: 22, fontWeight: FontWeight.w700)),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ]),
            ),
            const Divider(height: 1),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Form(
                  key: formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final c in children) ...[
                        c,
                        const SizedBox(height: 16),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: saving ? null : onSave,
                  style: ElevatedButton.styleFrom(
                      disabledBackgroundColor: AppColors.green),
                  child: saving
                      ? const ButtonLoader()
                      : Text(saveLabel,
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w600)),
                ),
              ),
            ),
          ]),
        ),
      );
}

/// Edit and delete menu for a list row.
class RowMenu extends StatelessWidget {
  final VoidCallback onEdit, onDelete;
  const RowMenu({super.key, required this.onEdit, required this.onDelete});

  @override
  Widget build(BuildContext context) => PopupMenuButton<VoidCallback>(
        tooltip: 'Edit or delete',
        icon: const Icon(Icons.more_horiz_rounded,
            size: 20, color: AppColors.muted),
        onSelected: (run) => run(),
        itemBuilder: (_) => [
          PopupMenuItem(value: onEdit, child: const Text('Edit')),
          PopupMenuItem(
              value: onDelete,
              child: const Text('Delete',
                  style: TextStyle(color: AppColors.brick))),
        ],
      );
}
