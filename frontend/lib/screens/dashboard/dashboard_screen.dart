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
import '../transactions/mesr_emp_screen.dart';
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
  _Dest(_kAdminOnly, '', 'Dashboard', Icons.home_rounded,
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
  _Dest('mesr_emp', 'Operations', 'Mesur VS Emp', Icons.engineering_outlined,
      () => const MesrEmpScreen()),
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
  _Dest('materials', 'Masters', 'Material', Icons.view_in_ar_outlined,
      () => const MaterialScreen()),
  _Dest('vendors', 'Masters', 'Vendors', Icons.storefront_outlined,
      () => const VendorScreen()),
  _Dest('transporters', 'Masters', 'Transporters',
      Icons.local_shipping_outlined, () => const TransporterScreen()),
  _Dest('employees', 'Masters', 'Employees', Icons.badge_outlined,
      () => const EmployeeScreen()),
  _Dest('users', 'Masters', 'Users', Icons.groups_outlined,
      () => const UserScreen()),
  _Dest('outstanding', 'Operations', 'Outstanding', Icons.pending_outlined,
      () => const OutstandingScreen(), hidden: true),
  _Dest('reports', 'Reports', 'Mesr vs Payments', Icons.bar_chart_outlined,
      () => const ReportsScreen()),
  _Dest('villa_report', 'Reports', 'Villa Report', Icons.home_outlined,
      () => const VillaReportScreen()),
  _Dest('profit_loss', 'Reports', 'Profit & Loss',
      Icons.trending_up_rounded, () => const ProfitLossScreen()),
  _Dest('account_report', 'Reports', 'Account Report', Icons.receipt_outlined,
      () => const AccountReportScreen()),
  _Dest('vendor_statement', 'Reports', 'Vendor Statement',
      Icons.assignment_ind_outlined, () => const VendorStatementScreen()),
  _Dest('transport_statement', 'Reports', 'Transport Statement',
      Icons.local_shipping_outlined,
      () => const VendorStatementScreen(transport: true)),
  _Dest('expense_report', 'Reports', 'Expense Report', Icons.currency_rupee_rounded,
      () => const ExpenseReportScreen()),
  _Dest('attendance_report', 'Reports', 'Attendance Report',
      Icons.event_available_outlined, () => const AttendanceReportScreen()),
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
              width: 300,
              backgroundColor: _navBottom,
              shape: const RoundedRectangleBorder(),
              child: nav,
            ),
      body: wide
          ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(width: 272, child: nav),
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

const _navTop = Color(0xFF0B3F24);
const _navBottom = Color(0xFF05220F);
const _navLeaf = Color(0xFF4ADE80);
const _navTile = Color(0xFF14532D);

class _NavPanel extends StatelessWidget {
  final _Dest? selected;
  final ValueChanged<_Dest> onSelect;
  const _NavPanel({required this.selected, required this.onSelect});

  static const _itemH = 50.0;
  static const _sectionH = 46.0;

  static const _sectionIcons = {
    'Operations': Icons.work_outline_rounded,
    'Masters': Icons.dataset_outlined,
    'Reports': Icons.bar_chart_rounded,
  };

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

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_navTop, _navBottom],
        ),
      ),
      child: CustomPaint(
        painter: const _SwooshPainter(),
        child: SafeArea(
          child: Column(children: [
            const _Brand(),
            Expanded(
              child: Material(
                type: MaterialType.transparency,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(12, 4, 14, 14),
                  child: Stack(children: [
                    // One highlight that travels to the chosen screen
                    if (selectedY != null)
                      AnimatedPositioned(
                        duration: reduceMotion(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                        top: selectedY + 3,
                        left: 0,
                        right: 0,
                        height: _itemH - 6,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(colors: [
                              Color(0xFF22A04B),
                              Color(0xFF13843A),
                            ]),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: _navLeaf.withValues(alpha: 0.75),
                                width: 1.2),
                            boxShadow: [
                              BoxShadow(
                                  color: _navLeaf.withValues(alpha: 0.25),
                                  blurRadius: 14),
                            ],
                          ),
                          // Bright edge on the left, as in the logo's road
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              width: 5,
                              margin: const EdgeInsets.symmetric(vertical: 2),
                              decoration: const BoxDecoration(
                                color: _navLeaf,
                                borderRadius: BorderRadius.horizontal(
                                    left: Radius.circular(10)),
                              ),
                            ),
                          ),
                        ),
                      ),
                    Column(children: rows),
                  ]),
                ),
              ),
            ),
            _NavUser(auth: auth),
          ]),
        ),
      ),
    );
  }

  Widget _section(String label) => SizedBox(
        height: _sectionH,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 14, 0, 6),
          child: Row(children: [
            Icon(_sectionIcons[label], size: 20, color: _navLeaf),
            const SizedBox(width: 8),
            Text(label,
                style: const TextStyle(
                    color: _navLeaf,
                    fontSize: 15,
                    fontWeight: FontWeight.w700)),
            const SizedBox(width: 10),
            Expanded(
                child: Container(
                    height: 1, color: _navLeaf.withValues(alpha: 0.45))),
          ]),
        ),
      );

  Widget _item(_Dest d) {
    final active = identical(d, selected);
    return Semantics(
      selected: active,
      button: true,
      child: InkWell(
        onTap: () => onSelect(d),
        borderRadius: BorderRadius.circular(12),
        hoverColor: Colors.white.withValues(alpha: 0.06),
        child: SizedBox(
          height: _itemH,
          child: Row(children: [
            const SizedBox(width: 12),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: active
                    ? Colors.white.withValues(alpha: 0.16)
                    : _navTile.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                    color: Colors.white.withValues(alpha: active ? 0.2 : 0.06)),
              ),
              child: Icon(d.icon, size: 19, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(d.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500)),
            ),
            Icon(Icons.chevron_right_rounded,
                size: 20,
                color: Colors.white.withValues(alpha: active ? 1 : 0.7)),
            const SizedBox(width: 8),
          ]),
        ),
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 24, 14, 20),
        child: Row(children: [
          const LogoMark(size: 46, onDark: true),
          Container(
            width: 1.4,
            height: 40,
            margin: const EdgeInsets.symmetric(horizontal: 12),
            color: Colors.white.withValues(alpha: 0.55),
          ),
          const Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(CompanyInfo.name,
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            height: 1.1,
                            fontWeight: FontWeight.w800)),
                  ),
                  SizedBox(height: 2),
                  Text('Construction & Business Solutions',
                      maxLines: 2,
                      style: TextStyle(
                          color: Color(0xFFDCEFE3),
                          fontSize: 11.5,
                          height: 1.2)),
                ]),
          ),
        ]),
      );
}

/// The signed-in person, with log out behind the arrow.
class _NavUser extends StatelessWidget {
  final AuthService auth;
  const _NavUser({required this.auth});

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
            border: Border(
                top: BorderSide(color: _navLeaf.withValues(alpha: 0.35)))),
        child: PopupMenuButton<String>(
          tooltip: 'Account',
          offset: const Offset(0, -70),
          onSelected: (v) {
            if (v == 'logout') auth.logout();
          },
          itemBuilder: (_) => const [
            PopupMenuItem(
              value: 'logout',
              child: Row(children: [
                Icon(Icons.logout_rounded, size: 18, color: AppColors.brick),
                SizedBox(width: 10),
                Text('Log out'),
              ]),
            ),
          ],
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 14, 14),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: _navLeaf, width: 2)),
                child: const UserAvatar(radius: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(auth.userName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700)),
                    Text(auth.userRole,
                        style: const TextStyle(color: _navLeaf, fontSize: 13)),
                  ],
                ),
              ),
              const Icon(Icons.keyboard_arrow_down_rounded,
                  color: Colors.white, size: 24),
            ]),
          ),
        ),
      );
}

/// Soft bright-green curves in the corners of the menu.
class _SwooshPainter extends CustomPainter {
  const _SwooshPainter();

  @override
  void paint(Canvas canvas, Size s) {
    final glow = Paint()
      ..shader = LinearGradient(colors: [
        _navLeaf.withValues(alpha: 0.0),
        _navLeaf.withValues(alpha: 0.28),
      ]).createShader(Rect.fromLTWH(0, 0, s.width, 120));
    canvas.drawPath(
        Path()
          ..moveTo(0, 70)
          ..quadraticBezierTo(s.width * 0.35, 0, s.width * 0.75, 0)
          ..lineTo(s.width * 0.9, 0)
          ..quadraticBezierTo(s.width * 0.4, 14, 0, 96)
          ..close(),
        glow);
    canvas.drawPath(
        Path()
          ..moveTo(s.width, 30)
          ..quadraticBezierTo(s.width * 0.8, 70, s.width * 0.55, 80)
          ..quadraticBezierTo(s.width * 0.85, 80, s.width, 58)
          ..close(),
        Paint()..color = _navLeaf.withValues(alpha: 0.16));
    final b = s.height;
    canvas.drawPath(
        Path()
          ..moveTo(s.width, b - 150)
          ..quadraticBezierTo(s.width * 0.75, b - 40, s.width * 0.3, b)
          ..lineTo(s.width, b)
          ..close(),
        Paint()..color = _navLeaf.withValues(alpha: 0.10));
  }

  @override
  bool shouldRepaint(_SwooshPainter old) => false;
}
