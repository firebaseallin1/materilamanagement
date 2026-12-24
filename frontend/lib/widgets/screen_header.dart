import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';

/// Title bar used at the top of every screen.
class ScreenHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final VoidCallback? onRefresh;
  final ValueChanged<String>? onSearchChanged;
  final String? searchHint;
  final VoidCallback? onAdd;
  final String? addLabel;

  const ScreenHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.onRefresh,
    this.onSearchChanged,
    this.searchHint,
    this.onAdd,
    this.addLabel,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final isWide = constraints.maxWidth >= 600;
      final heading = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: TextStyle(
                  fontSize: isWide ? 26 : 22,
                  height: 1.15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink)),
          const SizedBox(height: 2),
          Text(subtitle,
              style: const TextStyle(fontSize: 13, color: AppColors.muted)),
        ],
      );
      final search = onSearchChanged == null
          ? null
          : _SearchField(hint: searchHint, onChanged: onSearchChanged!);

      return Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(bottom: BorderSide(color: AppColors.line)),
        ),
        padding: EdgeInsets.fromLTRB(
            isWide ? 28 : 16, isWide ? 18 : 14, isWide ? 28 : 16, 14),
        child: isWide
            ? Row(children: [
                Expanded(child: heading),
                if (search != null) ...[
                  SizedBox(width: 230, child: search),
                  const SizedBox(width: 10),
                ],
                if (onAdd != null) ...[
                  _AddButton(label: addLabel ?? 'Add', onTap: onAdd!),
                  const SizedBox(width: 6),
                ],
                if (onRefresh != null) RefreshButton(onTap: onRefresh!),
                const SizedBox(width: 8),
                const UserMenu(),
              ])
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(child: heading),
                    if (onRefresh != null) RefreshButton(onTap: onRefresh!),
                    if (onAdd != null)
                      IconButton.filled(
                        onPressed: onAdd,
                        tooltip: addLabel ?? 'Add',
                        icon: const Icon(Icons.add_rounded, size: 22),
                      ),
                  ]),
                  if (search != null) ...[
                    const SizedBox(height: 10),
                    search,
                  ],
                ],
              ),
      );
    });
  }
}

class _SearchField extends StatelessWidget {
  final String? hint;
  final ValueChanged<String> onChanged;
  const _SearchField({this.hint, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: c, width: w));
    return SizedBox(
      height: 40,
      child: TextField(
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        style: const TextStyle(fontSize: 14),
        decoration: InputDecoration(
          hintText: hint ?? 'Search...',
          hintStyle: const TextStyle(fontSize: 14, color: AppColors.muted),
          prefixIcon:
              const Icon(Icons.search, size: 18, color: AppColors.muted),
          filled: true,
          fillColor: AppColors.paper,
          contentPadding: const EdgeInsets.symmetric(vertical: 8),
          enabledBorder: border(Colors.transparent),
          focusedBorder: border(AppColors.green, 2),
        ),
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _AddButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 40,
        child: ElevatedButton.icon(
          onPressed: onTap,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: Text(label,
              style:
                  const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 14)),
        ),
      );
}

/// Refresh button that turns once per tap, or keeps turning while [busy].
class RefreshButton extends StatefulWidget {
  final VoidCallback onTap;
  final bool busy;
  const RefreshButton({super.key, required this.onTap, this.busy = false});

  @override
  State<RefreshButton> createState() => _RefreshButtonState();
}

class _RefreshButtonState extends State<RefreshButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 700));

  void _turn() {
    if (reduceMotion(context)) return;
    _ctrl.forward(from: 0).then((_) {
      if (mounted && widget.busy) _turn();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Refresh',
        onPressed: widget.busy
            ? null
            : () {
                widget.onTap();
                _turn();
              },
        icon: RotationTransition(
          turns: CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
          child: const Icon(Icons.refresh_rounded,
              size: 20, color: AppColors.muted),
        ),
      );
}

/// Avatar that opens the signed-in user's menu.
class UserMenu extends StatelessWidget {
  final double radius;
  const UserMenu({super.key, this.radius = 17});

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthService>();
    return PopupMenuButton<String>(
      offset: const Offset(0, 44),
      tooltip: 'Account',
      itemBuilder: (_) => [
        PopupMenuItem(
          enabled: false,
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(auth.userName,
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink)),
                Text(auth.userRole,
                    style:
                        const TextStyle(fontSize: 13, color: AppColors.muted)),
              ]),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(value: 'logout', child: Text('Log out')),
      ],
      onSelected: (v) {
        if (v == 'logout') auth.logout();
      },
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: UserAvatar(radius: radius),
      ),
    );
  }
}

class UserAvatar extends StatelessWidget {
  final double radius;
  const UserAvatar({super.key, this.radius = 17});

  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: radius,
        backgroundColor: AppColors.green,
        child: Text(
          initialsOf(context.read<AuthService>().userName),
          style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
              fontSize: radius * 0.75),
        ),
      );
}

String initialsOf(String name) {
  final parts =
      name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return 'U';
  if (parts.length == 1) return parts[0][0].toUpperCase();
  return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
}
