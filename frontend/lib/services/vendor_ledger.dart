import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../constants/company_info.dart';
import '../widgets/common_widgets.dart' show parseDay;

final _money = NumberFormat('#,##,##0.00', 'en_IN');

/// 133096.52 → "1,33,096.52"
String money(num v) => _money.format(v);

/// What a balance means in words: positive is owed to the vendor.
String balanceLabel(num v) => v < 0 ? 'Paid in advance' : 'Balance to pay';

String isoDay(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

/// 1 April of the financial year [d] falls in.
DateTime financialYearStart(DateTime d) =>
    DateTime(d.month >= 4 ? d.year : d.year - 1, 4, 1);

const kPaymentModes = {
  'cash': 'Cash',
  'upi': 'UPI / GPay',
  'online': 'Bank transfer',
  'cheque': 'Cheque',
};

const kEntryKinds = {
  'purchase': 'Bill',
  'payment': 'Payment',
  'adjust_add': 'Adjustment (add)',
  'adjust_less': 'Adjustment (deduct)',
};

/// One line of the statement. [first] is false when the date repeats the line
/// above, so it is printed once per day as on a Tally ledger.
class LedgerLine {
  final DateTime date;
  final bool first;
  final String particulars, type, number;
  final double debit, credit;
  const LedgerLine(this.date, this.first, this.particulars, this.type,
      this.number, this.debit, this.credit);
  String get side => debit > 0 ? 'To' : 'By';
}

class VendorLedger {
  final Map vendor;
  final double opening, totalDebit, totalCredit, closing;
  final List<LedgerLine> lines;
  VendorLedger._(this.vendor, this.opening, this.totalDebit, this.totalCredit,
      this.closing, this.lines);

  factory VendorLedger.fromJson(Map d) {
    double n(dynamic v) => (v as num?)?.toDouble() ?? 0;
    final lines = <LedgerLine>[];
    for (final r in d['rows'] as List? ?? const []) {
      final date = parseDay(r['date']);
      final note = (r['description'] ?? '').toString().trim();
      final (type, fallback) = switch (r['kind']) {
        'purchase' => ('Purchase', 'Purchase'),
        'trip' => ('Trip', 'Transport charges'),
        'payment' => (
            'Payment',
            kPaymentModes[r['paymentMode']] ?? 'Payment'
          ),
        _ => ('Journal', 'Adjustment'),
      };
      lines.add(LedgerLine(
        date,
        lines.isEmpty || lines.last.date != date,
        // A payment names how it was paid, as on the vendor's own statement
        note.isEmpty
            ? fallback
            : r['kind'] == 'payment'
                ? '$fallback, $note'
                : note,
        type,
        (r['refNo'] ?? '').toString(),
        n(r['debit']),
        n(r['credit']),
      ));
    }
    // Transporter statements name the account "party"
    return VendorLedger._((d['vendor'] ?? d['party']) as Map, n(d['opening']),
        n(d['totalDebit']), n(d['totalCredit']), n(d['closing']), lines);
  }

  /// Both columns end on this figure once the closing balance is added.
  double get grandTotal => totalDebit > totalCredit ? totalDebit : totalCredit;
}

final _day = DateFormat('d-MMM-yy');
String ledgerDay(DateTime d) => _day.format(d);

/// A4 statement in the layout vendors send: letterhead, account, period, and
/// To/By lines with debit and credit columns.
Future<Uint8List> buildVendorLedgerPdf(
    VendorLedger ledger, DateTime from, DateTime to) async {
  // The app's own font, so this also works without internet
  Future<pw.Font> font(int w) async =>
      pw.Font.ttf(await rootBundle.load('assets/fonts/AnekLatin-$w.ttf'));
  final theme = pw.ThemeData.withFont(base: await font(400), bold: await font(700));
  final bold = pw.TextStyle(fontWeight: pw.FontWeight.bold);
  const line = pw.BorderSide(width: 0.6);

  const widths = [58.0, 24.0, 0.0, 62.0, 62.0, 78.0, 78.0];
  pw.Widget row(List<String> cells,
      {pw.TextStyle? style, bool strongName = false, pw.BoxDecoration? box}) {
    return pw.Container(
      decoration: box,
      padding: const pw.EdgeInsets.symmetric(vertical: 3),
      child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < 7; i++)
              () {
                final cell = pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 3),
                  child: pw.Text(cells[i],
                      textAlign:
                          i >= 4 ? pw.TextAlign.right : pw.TextAlign.left,
                      style: i == 2 && strongName ? bold : style),
                );
                return i == 2
                    ? pw.Expanded(child: cell)
                    : pw.SizedBox(width: widths[i], child: cell);
              }(),
          ]),
    );
  }

  String amount(double v) => v == 0 ? '' : money(v);
  // Rule above the two amount columns only
  pw.Widget amountRule() => pw.Row(children: [
        pw.Spacer(),
        pw.Container(
            width: 156,
            decoration: const pw.BoxDecoration(border: pw.Border(top: line))),
      ]);

  final v = ledger.vendor;
  final address = (v['address'] ?? '').toString().trim();
  final gst = (v['gstNo'] ?? '').toString().trim();
  final opening = ledger.opening, closing = ledger.closing;

  final doc = pw.Document(title: 'Statement ${v['name']}');
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(36, 36, 36, 32),
    theme: theme.copyWith(defaultTextStyle: theme.defaultTextStyle.copyWith(fontSize: 10)),
    maxPages: 500,
    header: (ctx) => pw.Column(children: [
      if (ctx.pageNumber == 1) ...[
        pw.Text(CompanyInfo.name, style: bold.copyWith(fontSize: 15)),
        // The PDF font has no en dash fallback, so use a plain hyphen
        pw.Text(CompanyInfo.address.replaceAll('–', '-'),
            textAlign: pw.TextAlign.center),
        pw.Text(CompanyInfo.phone),
        pw.SizedBox(height: 10),
        pw.Text('${v['name']}', style: bold.copyWith(fontSize: 13)),
        pw.Text('Ledger Account'),
        if (address.isNotEmpty)
          pw.Text(address, textAlign: pw.TextAlign.center),
        if (gst.isNotEmpty) pw.Text('GSTIN: $gst'),
        pw.SizedBox(height: 10),
      ] else
        pw.Text('${v['name']}', style: bold),
      pw.Text('${ledgerDay(from)} to ${ledgerDay(to)}'),
      pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text('Page ${ctx.pageNumber}')),
      row(['Date', '', 'Particulars', 'Vch Type', 'Vch No.', 'Debit', 'Credit'],
          style: bold,
          strongName: true,
          box: const pw.BoxDecoration(
              border: pw.Border(top: line, bottom: line))),
      pw.SizedBox(height: 4),
    ]),
    build: (_) => [
      if (opening != 0)
        row([
          ledgerDay(from),
          opening > 0 ? 'To' : 'By',
          'Opening Balance',
          '',
          '',
          amount(opening > 0 ? opening : 0),
          amount(opening < 0 ? -opening : 0),
        ], style: bold, strongName: true),
      for (final l in ledger.lines)
        row([
          l.first ? ledgerDay(l.date) : '',
          l.side,
          l.particulars,
          l.type,
          l.number,
          amount(l.debit),
          amount(l.credit),
        ], strongName: true),
      pw.SizedBox(height: 4),
      amountRule(),
      row(['', '', '', '', '', money(ledger.totalDebit), money(ledger.totalCredit)]),
      if (closing != 0)
        row([
          '',
          closing > 0 ? 'By' : 'To',
          'Closing Balance',
          '',
          '',
          amount(closing < 0 ? -closing : 0),
          amount(closing > 0 ? closing : 0),
        ], strongName: true),
      amountRule(),
      row(['', '', '', '', '', money(ledger.grandTotal), money(ledger.grandTotal)],
          style: bold),
      amountRule(),
    ],
  ));
  return doc.save();
}
