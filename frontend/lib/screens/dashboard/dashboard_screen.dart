import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../constants/company_info.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/logo_mark.dart';
import '../../widgets/screen_header.dart';
import '../masters/branch_screen.dart';
import '../masters/category_screen.dart';
import '../masters/employee_screen.dart';
import '../masters/expense_category_screen.dart';
import '../masters/location_screen.dart';
import '../masters/measurement_type_screen.dart';
import '../masters/user_category_screen.dart';
import '../masters/user_screen.dart';
import '../masters/transporter_screen.dart';
import '../masters/vendor_screen.dart';
import '../reports/account_report_screen.dart';
import '../reports/attendance_report_screen.dart';
import '../reports/expense_report_screen.dart';
import '../reports/profit_loss_screen.dart';
import '../reports/reports_screen.dart';
import '../reports/villa_report_screen.dart';
import '../reports/vendor_statement_screen.dart';
import '../transactions/advance_screen.dart';
import '../transactions/attendance_screen.dart';
import '../transactions/expense_screen.dart';
import '../transactions/measurement_screen.dart';
import '../transactions/outstanding_screen.dart';
import '../transactions/payment_screen.dart';
import '../transactions/stock_screen.dart';
import '../transactions/transport_screen.dart'
    hide MeasurementScreen, MeasurementFormScreen;
import '../transactions/user_expense_screen.dart';
import '../transactions/vendor_entry_screen.dart';
import 'dashboard_home.dart';

const _kAdminOnly = '@admin';

/// One entry per screen. [permission] is the key checked by
/// [AuthService.canAccess], or [_kAdminOnly].
class _Dest {
  final String permission, label, section;
  final IconData icon;
  final Widget Function() build;

  /// Reachable by permission, but not listed in the menu.
  final bool hidden;
  const _Dest(this.permission, this.section, this.label, this.icon, this.build,
      {this.hidden = false});

  bool allowed(AuthService auth) =>
      permission == _kAdminOnly ? auth.isAdmin : auth.canAccess(permission);
}

final _dests = <_Dest>[
  _Dest(_kAdminOnly, '', 'Dashboard', Icons.dashboard_outlined,
      () => const SizedBox()),
  _Dest('attendance', 'Operations', 'Attendance', Icons.how_to_reg_outlined,
      () => const AttendanceScreen()),
  _Dest('advances', 'Operations', 'Advances',
      Icons.account_balance_wallet_outlined, () => const AdvanceScreen()),
  _Dest('stock', 'Operations', 'Material Stock', Icons.inventory_2_outlined,
      () => const StockScreen()),
  _Dest('transport', 'Operations', 'Transport Detail',
      Icons.local_shipping_outlined, () => const TransportScreen()),
  _Dest('measurements', 'Operations', 'Measurement', Icons.straighten_rounded,
      () => const MeasurementScreen()),
  _Dest('expenses', 'Operations', 'Expenses', Icons.receipt_long_outlined,
      () => const ExpenseScreen()),
  _Dest('user_expense', 'Operations', 'User Expense', Icons.wallet_outlined,
      () => const UserExpenseScreen()),
  _Dest('payments', 'Operations', 'Payments', Icons.payment_outlined,
      () => const PaymentScreen()),
  _Dest('vendor_entry', 'Operations', 'Vendor Entry',
      Icons.shopping_cart_outlined, () => const VendorEntryScreen()),
  _Dest('branches', 'Masters', 'Branches', Icons.store_outlined,
      () => const BranchScreen()),
  _Dest('location', 'Masters', 'Location', Icons.location_on_outlined,
      () => const LocationScreen()),
  _Dest('category', 'Masters', 'Category', Icons.category_outlined,
      () => const CategoryScreen()),
  _Dest('expense_cat', 'Masters', 'Expense Category', Icons.sell_outlined,
      () => const ExpenseCategoryScreen()),
  _Dest('user_cat', 'Masters', 'User Category', Icons.label_outline_rounded,
      () => const UserCategoryScreen()),
  _Dest(_kAdminOnly, 'Masters', 'Meas. Types', Icons.square_foot_rounded,
      () => const MeasurementTypeScreen()),
  _Dest('materials', 'Masters', 'Material', Icons.widgets_outlined,
      () => const MaterialScreen()),
  _Dest('vendors', 'Masters', 'Vendors', Icons.storefront_outlined,
      () => const VendorScreen()),
  _Dest('transporters', 'Masters', 'Transporters',
      Icons.local_shipping_outlined, () => const TransporterScreen()),
  _Dest('employees', 'Masters', 'Employees', Icons.badge_outlined,
      () => const EmployeeScreen()),
  _Dest('users', 'Masters', 'Users', Icons.people_outline,
      () => const UserScreen()),
  _Dest('outstanding', 'Operations', 'Outstanding', Icons.pending_outlined,
      () => const OutstandingScreen(), hidden: true),
  _Dest('reports', 'Reports', 'Mesr vs Payments', Icons.bar_chart_outlined,
      () => const ReportsScreen()),
  _Dest('villa_report', 'Reports', 'Villa Report', Icons.villa_outlined,
      () => const VillaReportScreen()),
  _Dest('profit_loss', 'Reports', 'Profit & Loss',
      Icons.account_balance_outlined, () => const ProfitLossScreen()),
  _Dest('account_report', 'Reports', 'Account Report', Icons.receipt_outlined,
      () => const AccountReportScreen()),
  _Dest('vendor_statement', 'Reports', 'Vendor Statement',
      Icons.description_outlined, () => const VendorStatementScreen()),
  _Dest('transport_statement', 'Reports', 'Transport Statement',
      Icons.receipt_long_outlined,
      () => const VendorStatementScreen(transport: true)),
  _Dest('expense_report', 'Reports', 'Expense Report', Icons.money_off_rounded,
      () => const ExpenseReportScreen()),
  _Dest('attendance_report', 'Reports', 'Attendance Report',
      Icons.fact_check_outlined, () => const AttendanceReportScreen()),
];

/// App shell: navigation plus the selected screen.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late _Dest? _current = _home(context.read<AuthService>());

  /// First screen this person may open; null when they have no access at all.
  _Dest? _home(AuthService auth) {
    for (final d in _dests) {
      if (d.allowed(auth)) return d;
    }
    return null;
  }

  void _open(_Dest d) => setState(() => _current = d);

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final nav = _NavPanel(
      selected: _current,
      onSelect: (d) {
        if (!wide) Navigator.pop(context);
        _open(d);
      },
    );
    return Scaffold(
      appBar: wide
          ? null
          : AppBar(
              titleSpacing: 0,
              title: const Row(children: [
                LogoMark(size: 26, onDark: true),
                SizedBox(width: 10),
                Text(CompanyInfo.name),
              ]),
              actions: const [UserMenu(radius: 15), SizedBox(width: 8)],
            ),
      drawer: wide
          ? null
          : Drawer(
              width: 280,
              backgroundColor: AppColors.forest,
              shape: const RoundedRectangleBorder(),
              child: nav,
            ),
      body: wide
          ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(width: 232, color: AppColors.forest, child: nav),
              Expanded(child: _content()),
            ])
          : _content(),
    );
  }

  Widget _content() {
    final d = _current;
    if (d == null) return const _NoAccess();
    return _PageEnter(
      key: ValueKey(d.label),
      child: identical(d, _dests.first)
          ? DashboardHome(
              onOpenStock: () => _open(
                  _dests.firstWhere((d) => d.permission == 'stock')))
          : d.build(),
    );
  }
}

/// Short fade when switching screens, so the change registers.
class _PageEnter extends StatelessWidget {
  final Widget child;
  const _PageEnter({super.key, required this.child});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: reduceMotion(context) ? 1 : 0, end: 1),
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        builder: (_, v, child) => Opacity(opacity: v, child: child),
        child: child,
      );
}

class _NoAccess extends StatelessWidget {
  const _NoAccess();

  @override
  Widget build(BuildContext context) => const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.lock_outline_rounded, size: 40, color: AppColors.brick),
            SizedBox(height: 14),
            Text('No screens are assigned to you yet',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
            SizedBox(height: 4),
            Text(
                'Ask your administrator to set a user category for your account.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, color: AppColors.muted)),
          ]),
        ),
      );
}

// ─── Navigation ──────────────────────────────────────────────────────────────

class _NavPanel extends StatelessWidget {
  final _Dest? selected;
  final ValueChanged<_Dest> onSelect;
  const _NavPanel({required this.selected, required this.onSelect});

  static const _itemH = 42.0;
  static const _sectionH = 40.0;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final rows = <Widget>[];
    double y = 0;
    double? selectedY;
    for (final section in ['', 'Operations', 'Masters', 'Reports']) {
      final items = _dests
          .where((d) => d.section == section && !d.hidden && d.allowed(auth))
          .toList();
      if (items.isEmpty) continue;
      if (section.isNotEmpty) {
        rows.add(_section(section));
        y += _sectionH;
      }
      for (final d in items) {
        if (identical(d, selected)) selectedY = y;
        rows.add(_item(d));
        y += _itemH;
      }
    }

    return SafeArea(
      child: Column(children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 22, 16, 18),
          child: Row(children: [
            LogoMark(size: 38, onDark: true),
            SizedBox(width: 12),
            Expanded(
              child: Text(CompanyInfo.name,
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
        Expanded(
          child: Material(
            type: MaterialType.transparency,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
              child: Stack(children: [
                // One highlight that travels to the chosen screen
                if (selectedY != null)
                  AnimatedPositioned(
                    duration: reduceMotion(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    top: selectedY,
                    left: 0,
                    right: 0,
                    height: _itemH,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.green,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                Column(children: rows),
              ]),
            ),
          ),
        ),
        Container(
          decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: Color(0xFF1D5239)))),
          padding: const EdgeInsets.fromLTRB(18, 10, 8, 10),
          child: Row(children: [
            const UserAvatar(radius: 16),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(auth.userName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w500)),
                  Text(auth.userRole,
                      style: const TextStyle(color: _dim, fontSize: 12)),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Log out',
              onPressed: auth.logout,
              icon: const Icon(Icons.logout_rounded, color: _dim, size: 19),
            ),
          ]),
        ),
      ]),
    );
  }

  static const _dim = Color(0xFFA9CDBA);

  Widget _section(String label) => Container(
        height: _sectionH,
        alignment: Alignment.bottomLeft,
        padding: const EdgeInsets.fromLTRB(10, 0, 0, 6),
        child: Text(label, style: const TextStyle(color: _dim, fontSize: 13)),
      );

  Widget _item(_Dest d) {
    final active = identical(d, selected);
    return Semantics(
      selected: active,
      button: true,
      child: InkWell(
        onTap: () => onSelect(d),
        borderRadius: BorderRadius.circular(8),
        hoverColor: Colors.white.withValues(alpha: 0.06),
        child: SizedBox(
          height: _itemH,
          child: Row(children: [
            const SizedBox(width: 12),
            Icon(d.icon, size: 19, color: active ? Colors.white : _dim),
            const SizedBox(width: 12),
            Expanded(
              child: Text(d.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: active ? Colors.white : const Color(0xFFE0EEE6),
                      fontSize: 15,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w400)),
            ),
          ]),
        ),
      ),
    );
  }
}
