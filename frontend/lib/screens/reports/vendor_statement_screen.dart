import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import '../../constants/company_info.dart';
import '../../services/api_service.dart';
import '../../services/vendor_ledger.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/report_kit.dart';
import '../../widgets/screen_header.dart';

/// One vendor's ledger, in the same layout as the statement vendors send, so
/// the two can be compared line by line. With [transport], the same sheet
/// for one transporter: trip charges and payments.
class VendorStatementScreen extends StatefulWidget {
  final bool transport;
  const VendorStatementScreen({super.key, this.transport = false});
  @override
  State<VendorStatementScreen> createState() => _VendorStatementScreenState();
}

class _VendorStatementScreenState extends State<VendorStatementScreen> {
  List _vendors = [];
  VendorLedger? _ledger;
  String? _vendorId, _error;
  bool _loading = true, _printing = false;
  late DateTime _from = financialYearStart(DateTime.now());
  DateTime _to = DateUtils.dateOnly(DateTime.now());
  int _request = 0;

  bool get _t => widget.transport;
  String get _path => _t ? '/transporters' : '/vendors';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() => _loading = true);
    String? error;
    final list = await ApiService.get(_path);
    if (list['success'] == true) {
      _vendors = list['data'] ?? [];
      _vendorId ??= _vendors.isEmpty ? null : _vendors.first['_id'];
    } else {
      error = '${list['message']}';
    }
    VendorLedger? ledger;
    if (error == null && _vendorId != null) {
      final res = await ApiService.get('$_path/$_vendorId/statement',
          params: {'from': isoDay(_from), 'to': isoDay(_to)});
      if (res['success'] == true) {
        ledger = VendorLedger.fromJson(res['data'] as Map);
      } else {
        error = '${res['message']}';
      }
    }
    // Ignore a slow reply for a vendor or date that is no longer selected
    if (!mounted || request != _request) return;
    setState(() {
      _loading = false;
      _error = error;
      _ledger = ledger;
    });
  }

  Future<void> _print() async {
    setState(() => _printing = true);
    try {
      final bytes = await buildVendorLedgerPdf(_ledger!, _from, _to);
      final name = '${_ledger!.vendor['name']}'
          .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
      await Printing.layoutPdf(
          onLayout: (_) async => bytes,
          name: 'Statement_${name}_${isoDay(_from)}_${isoDay(_to)}.pdf');
    } catch (e) {
      if (mounted) {
        showSnack(context, 'The PDF was not created: $e', error: true);
      }
    }
    if (mounted) setState(() => _printing = false);
  }

  @override
  Widget build(BuildContext context) {
    final ledger = _ledger;
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Column(children: [
        ScreenHeader(
            title: _t ? 'Transport Statement' : 'Vendor Statement',
            subtitle: _t
                ? 'Trips, payments and balance for one transporter'
                : 'Bills, payments and balance for one vendor',
            onRefresh: _load),
        ReportFilterBar(
          from: _from,
          to: _to,
          onPeriod: (a, b) {
            _from = a;
            _to = b;
            _load();
          },
          maxWidth: 940,
          presets: const [
            ReportPreset.month,
            ReportPreset.lastMonth,
            ReportPreset.year,
          ],
          extra: [
            if (_vendors.isNotEmpty)
              ReportDropdown<String?>(
                icon: _t
                    ? Icons.local_shipping_outlined
                    : Icons.storefront_outlined,
                maxWidth: 320,
                value: _vendors.any((v) => v['_id'] == _vendorId)
                    ? _vendorId
                    : null,
                items: [
                  for (final v in _vendors)
                    DropdownMenuItem(
                        value: v['_id'] as String, child: Text('${v['name']}')),
                ],
                onChanged: (v) {
                  _vendorId = v;
                  _load();
                },
              ),
          ],
          actions: [
            if (ledger != null)
              ReportPrintButton(
                  onPressed: _loading ? null : _print, busy: _printing),
          ],
        ),
        Expanded(
          child: _loading
              ? const AppLoader()
              : _error != null
                  ? EmptyState(message: _error!, icon: Icons.cloud_off_rounded)
                  : ledger == null
                      ? EmptyState(
                          icon: _t
                              ? Icons.local_shipping_outlined
                              : Icons.storefront_outlined,
                          message: _t
                              ? 'No transporters yet. Add one under Masters, Transporters.'
                              : 'No vendors yet. Add one under Masters, Vendors.')
                      : SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 940),
                              child: Column(children: [
                                const SizedBox(height: 16),
                                _summary(ledger),
                                const SizedBox(height: 14),
                                _Sheet(ledger, _from, _to, transport: _t),
                              ]),
                            ),
                          ),
                        ),
        ),
      ]),
    );
  }

  Widget _summary(VendorLedger l) => FigureStrip([
        ReportFigure(l.opening < 0 ? 'Opening, paid ahead' : 'Opening balance',
            rupees(l.opening.abs())),
        ReportFigure(_t ? 'Trips' : 'Billed',
            rupees(l.totalDebit - (l.opening > 0 ? l.opening : 0)),
            op: '+'),
        ReportFigure(
            'Paid', rupees(l.totalCredit - (l.opening < 0 ? -l.opening : 0)),
            color: AppColors.green, op: '−'),
        ReportFigure(balanceLabel(l.closing), rupees(l.closing.abs()),
            color: l.closing > 0 ? AppColors.brick : AppColors.green,
            op: '=',
            strong: true),
      ]);
}

class _Sheet extends StatelessWidget {
  final VendorLedger ledger;
  final DateTime from, to;
  final bool transport;
  const _Sheet(this.ledger, this.from, this.to, {this.transport = false});

  static const _strong = TextStyle(fontSize: 15, fontWeight: FontWeight.w600);
  static const _plain = TextStyle(fontSize: 15);
  static const _small = TextStyle(fontSize: 13, color: AppColors.muted);

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, c) {
        final compact = c.maxWidth < 680;
        final v = ledger.vendor;
        final address = '${v['address'] ?? ''}'.trim();
        final gst = '${v['gstNo'] ?? ''}'.trim();
        final opening = ledger.opening, closing = ledger.closing;
        return Container(
          padding: EdgeInsets.all(compact ? 14 : 28),
          decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: AppColors.line),
              borderRadius: BorderRadius.circular(6)),
          child: Column(children: [
            const Text(CompanyInfo.name,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const Text(CompanyInfo.address,
                textAlign: TextAlign.center, style: _plain),
            const SizedBox(height: 12),
            Text('${v['name']}',
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const Text('Ledger Account', style: _plain),
            if (address.isNotEmpty)
              Text(address, textAlign: TextAlign.center, style: _plain),
            if (gst.isNotEmpty) Text('GSTIN: $gst', style: _plain),
            const SizedBox(height: 12),
            Text('${ledgerDay(from)} to ${ledgerDay(to)}', style: _plain),
            const SizedBox(height: 12),
            const Divider(height: 1, color: AppColors.ink),
            _row(compact, 'Date', '', 'Particulars', 'Vch Type', 'Vch No.',
                'Debit', 'Credit',
                style: _strong),
            const Divider(height: 1, color: AppColors.ink),
            const SizedBox(height: 4),
            if (opening != 0)
              _row(
                  compact,
                  ledgerDay(from),
                  opening > 0 ? 'To' : 'By',
                  'Opening Balance',
                  '',
                  '',
                  _amount(opening > 0 ? opening : 0),
                  _amount(opening < 0 ? -opening : 0),
                  style: _strong),
            for (final l in ledger.lines)
              _row(
                  compact,
                  l.first ? ledgerDay(l.date) : '',
                  l.side,
                  l.particulars,
                  l.type,
                  l.number,
                  _amount(l.debit),
                  _amount(l.credit)),
            if (ledger.lines.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Text(
                    transport
                        ? 'No trips or payments in these dates.'
                        : 'No bills or payments in these dates.',
                    style: _plain),
              ),
            const Divider(height: 12),
            _row(compact, '', '', 'Total', '', '', money(ledger.totalDebit),
                money(ledger.totalCredit)),
            if (closing != 0)
              _row(
                  compact,
                  '',
                  closing > 0 ? 'By' : 'To',
                  'Closing Balance',
                  '',
                  '',
                  _amount(closing < 0 ? -closing : 0),
                  _amount(closing > 0 ? closing : 0)),
            const Divider(height: 12, color: AppColors.ink),
            _row(compact, '', '', '', '', '', money(ledger.grandTotal),
                money(ledger.grandTotal),
                style: _strong),
            const SizedBox(height: 12),
            Text(
                transport
                    ? 'Debit is what the trips cost. Credit is what we paid.'
                    : 'Debit is what the vendor billed. Credit is what we paid.',
                textAlign: TextAlign.center,
                style: _small),
          ]),
        );
      });

  static String _amount(double v) => v == 0 ? '' : money(v);

  Widget _row(bool compact, String date, String side, String particulars,
      String type, String number, String debit, String credit,
      {TextStyle style = _plain}) {
    Widget amount(String t) => SizedBox(
          width: compact ? 88 : 120,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(t,
                style: style.copyWith(
                    fontSize: compact ? 14 : 15, fontFeatures: kTabular)),
          ),
        );
    final name = Text(particulars, style: _strong);
    // Phones put the date and voucher under the particulars
    final under = [date, type, number].where((t) => t.isNotEmpty).join(' ');
    final heading = side.isEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: compact
            ? [
                SizedBox(width: 26, child: Text(side, style: style)),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        name,
                        if (!heading && under.isNotEmpty)
                          Text(under, style: _small),
                      ]),
                ),
                amount(debit),
                const SizedBox(width: 6),
                amount(credit),
              ]
            : [
                SizedBox(width: 88, child: Text(date, style: style)),
                SizedBox(width: 32, child: Text(side, style: style)),
                Expanded(child: name),
                SizedBox(width: 90, child: Text(type, style: style)),
                SizedBox(
                    width: 80,
                    child:
                        Text(number, textAlign: TextAlign.right, style: style)),
                amount(debit),
                amount(credit),
              ],
      ),
    );
  }
}
