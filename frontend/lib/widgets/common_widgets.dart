import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../theme/app_theme.dart';
import 'logo_mark.dart';

// ── Generic List Screen ────────────────────────────────────────────────────────
class BaseListScreen extends StatefulWidget {
  final String title;
  final String endpoint;
  final Widget Function(Map<String, dynamic> item, VoidCallback onRefresh) itemBuilder;
  final Widget Function(VoidCallback onRefresh)? addButton;

  const BaseListScreen({
    super.key,
    required this.title,
    required this.endpoint,
    required this.itemBuilder,
    this.addButton,
  });

  @override
  State<BaseListScreen> createState() => _BaseListScreenState();
}

class _BaseListScreenState extends State<BaseListScreen> {
  @override
  Widget build(BuildContext context) => const SizedBox();
}

// ── Status Badge ───────────────────────────────────────────────────────────────
class StatusBadge extends StatelessWidget {
  final String label;
  final Color color;
  const StatusBadge({super.key, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
            fontSize: 11, color: color, fontWeight: FontWeight.bold),
      ),
    );
  }
}

// ── Info Row ───────────────────────────────────────────────────────────────────
class InfoRow extends StatelessWidget {
  final String label;
  final String value;
  const InfoRow({super.key, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(label,
                style: const TextStyle(color: Colors.grey, fontSize: 13)),
          ),
          Expanded(
            child: Text(value,
                style: const TextStyle(
                    fontWeight: FontWeight.w500, fontSize: 13)),
          ),
        ],
      ),
    );
  }
}

// ── Date Picker Field ──────────────────────────────────────────────────────────
class DatePickerField extends StatelessWidget {
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  final DateTime? firstDate;
  final DateTime? lastDate;

  const DatePickerField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.firstDate,
    this.lastDate,
  });

  @override
  Widget build(BuildContext context) {
    final first = firstDate ?? DateTime(2020);
    final last  = lastDate  ?? DateTime(2100);
    final readOnly = first == last ||
        (first.year == last.year && first.month == last.month && first.day == last.day);

    return GestureDetector(
      onTap: readOnly ? null : () async {
        final initial = (value != null && !value!.isBefore(first) && !value!.isAfter(last))
            ? value!
            : last;
        final picked = await showDatePicker(
          context: context,
          initialDate: initial,
          firstDate: first,
          lastDate: last,
        );
        if (picked != null) onChanged(picked);
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          suffixIcon: Icon(
            readOnly ? Icons.calendar_today : Icons.calendar_today,
            color: readOnly ? Colors.grey : null,
          ),
        ),
        child: Text(
          value != null
              ? DateFormat('dd MMM yyyy').format(value!)
              : 'Select date',
          style: TextStyle(
            color: value != null
                ? (readOnly ? Colors.grey.shade600 : Colors.black87)
                : Colors.grey,
          ),
        ),
      ),
    );
  }
}

// ── Dropdown Field ─────────────────────────────────────────────────────────────
class AppDropdown<T> extends StatelessWidget {
  final String label;
  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final String? Function(T?)? validator;

  const AppDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<T>(
      value: value,
      items: items,
      onChanged: onChanged,
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
      isExpanded: true,
    );
  }
}

// ── Empty State ────────────────────────────────────────────────────────────────
class EmptyState extends StatelessWidget {
  final String message;
  final IconData icon;
  const EmptyState(
      {super.key,
      this.message = 'No data found',
      this.icon = Icons.inbox_outlined});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 44, color: AppColors.green),
          const SizedBox(height: 12),
          Text(message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted, fontSize: 16)),
        ],
      ),
    );
  }
}

// ── Confirm Delete Dialog ─────────────────────────────────────────────────────
Future<bool> confirmDelete(BuildContext context) async {
  return await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Delete this item?'),
          content: const Text('It will be removed from your records.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              style:
                  ElevatedButton.styleFrom(backgroundColor: AppColors.brick),
              child: const Text('Delete'),
            ),
          ],
        ),
      ) ??
      false;
}

// ── Show Snack (success toasts only) ──────────────────────────────────────────
void showSnack(BuildContext context, String msg, {bool error = false}) {
  if (error) {
    showAppDialog(context, msg, type: AppDialogType.error);
    return;
  }
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Row(children: [
      const Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
      const SizedBox(width: 10),
      Expanded(child: Text(msg, style: const TextStyle(fontSize: 13))),
    ]),
    backgroundColor: AppColors.tower,
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    margin: const EdgeInsets.all(14),
    duration: const Duration(seconds: 2),
  ));
}

// ── App Dialog ────────────────────────────────────────────────────────────────
enum AppDialogType { error, success, warning, info }

Future<void> showAppDialog(
  BuildContext context,
  String message, {
  String? title,
  AppDialogType type = AppDialogType.error,
}) {
  final cfg = _dialogConfig(type);
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => _AppDialog(
      message: message,
      title: title ?? cfg.title,
      icon: cfg.icon,
      color: cfg.color,
      btnLabel: cfg.btnLabel,
    ),
  );
}

({String title, IconData icon, Color color, String btnLabel}) _dialogConfig(
    AppDialogType type) {
  return switch (type) {
    AppDialogType.error   => (
        title: 'Something went wrong',
        icon: Icons.error_rounded,
        color: AppColors.brick,
        btnLabel: 'OK',
      ),
    AppDialogType.success => (
        title: 'Success',
        icon: Icons.check_circle_rounded,
        color: AppColors.green,
        btnLabel: 'Done',
      ),
    AppDialogType.warning => (
        title: 'Warning',
        icon: Icons.warning_amber_rounded,
        color: const Color(0xFFD97706),
        btnLabel: 'OK',
      ),
    AppDialogType.info    => (
        title: 'Info',
        icon: Icons.info_rounded,
        color: const Color(0xFF2563EB),
        btnLabel: 'Got it',
      ),
  };
}

class _AppDialog extends StatelessWidget {
  final String message;
  final String title;
  final IconData icon;
  final Color color;
  final String btnLabel;

  const _AppDialog({
    required this.message,
    required this.title,
    required this.icon,
    required this.color,
    required this.btnLabel,
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // The icon lands just after the dialog, to draw the eye to it
              TweenAnimationBuilder<double>(
                tween: Tween(begin: reduceMotion(context) ? 1 : 0.4, end: 1),
                duration: const Duration(milliseconds: 420),
                curve: Curves.easeOutBack,
                builder: (_, v, child) =>
                    Transform.scale(scale: v, child: child),
                child: Icon(icon, color: color, size: 40),
              ),
              const SizedBox(height: 14),
              Text(title,
                  style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink)),
              const SizedBox(height: 6),
              Flexible(
                child: SingleChildScrollView(
                  child: Text(message,
                      style: const TextStyle(
                          fontSize: 15, color: AppColors.muted, height: 1.45)),
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  autofocus: true,
                  onPressed: () => Navigator.of(context).pop(),
                  style: ElevatedButton.styleFrom(backgroundColor: color),
                  child: Text(btnLabel,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── App Loader ─────────────────────────────────────────────────────────────────
class AppLoader extends StatelessWidget {
  final String? message;
  const AppLoader({super.key, this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const LogoMark(size: 72, loop: true),
        if (message != null) ...[
          const SizedBox(height: 20),
          Text(message!,
              style: const TextStyle(fontSize: 15, color: AppColors.muted)),
        ],
      ]),
    );
  }
}

// ── Button Loader (inline spinner for save/submit buttons) ─────────────────────
class ButtonLoader extends StatelessWidget {
  final Color color;
  const ButtonLoader({super.key, this.color = Colors.white});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 18, height: 18,
      child: CircularProgressIndicator(
        color: color,
        strokeWidth: 2.5,
        strokeCap: StrokeCap.round,
      ),
    );
  }
}

/// Reads the calendar day of a stored date ("2026-10-29T20:15:38Z" → 29 Oct).
/// The app saves the picked day as-is, so the date part is the real day;
/// converting with toLocal() would push evening entries to the next day.
DateTime parseDay(String iso) => DateTime.parse(iso.substring(0, 10));
