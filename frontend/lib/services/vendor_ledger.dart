import 'dart:typed_data';
import 'package:intl/intl.dart';
import '../widgets/common_widgets.dart' show parseDay;
import 'report_pdf.dart';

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

/// A4 statement in the same look as every other report: letterhead, the
/// account's figures, then one line per bill, trip or payment with a running
/// balance. Positive balances are still to pay the vendor.
Future<Uint8List> buildVendorLedgerPdf(
    VendorLedger ledger, DateTime from, DateTime to) {
  final v = ledger.vendor;
  final address = (v['address'] ?? '').toString().trim();
  final gst = (v['gstNo'] ?? '').toString().trim();
  final opening = ledger.opening, closing = ledger.closing;
  String amount(double x) => x == 0 ? '—' : money(x);
  PdfColor balColor(double b) => b > 0 ? pdfBrick : pdfGreen;
  String bal(double b) => b == 0 ? '0.00' : money(b.abs());

  final rows = <PdfRow>[];
  var running = opening;
  if (opening != 0) {
    rows.add(PdfRow([
      ledgerDay(from),
      opening > 0 ? 'To' : 'By',
      'Opening Balance',
      '',
      '',
      amount(opening > 0 ? opening : 0),
      amount(opening < 0 ? -opening : 0),
      bal(opening),
    ], colors: {
      7: balColor(opening)
    }, strong: true, shaded: true));
  }
  for (final l in ledger.lines) {
    running += l.debit - l.credit;
    final typeColor = switch (l.type) {
      'Payment' => pdfGreen,
      'Journal' => pdfAmber,
      _ => pdfPurple,
    };
    rows.add(PdfRow([
      l.first ? ledgerDay(l.date) : '',
      l.side,
      l.particulars,
      l.type,
      l.number,
      amount(l.debit),
      amount(l.credit),
      bal(running),
    ], colors: {
      3: typeColor,
      5: pdfPurple,
      6: pdfGreen,
      7: balColor(running),
    }, bold: const {
      7
    }));
  }

  return buildReportPdf(
    title: '${v['name']} Ledger',
    from: from,
    to: to,
    filters: [
      'Ledger Account',
      if (address.isNotEmpty) address,
      if (gst.isNotEmpty) 'GSTIN: $gst',
    ],
    figures: [
      PdfFigure(opening < 0 ? 'Opening (advance)' : 'Opening balance',
          money(opening.abs())),
      PdfFigure('Total Debit', money(ledger.totalDebit), color: pdfPurple),
      PdfFigure('Total Credit', money(ledger.totalCredit), color: pdfGreen),
      PdfFigure(balanceLabel(closing), money(closing.abs()),
          color: balColor(closing), strong: true),
    ],
    tables: [
      PdfTable(
        columns: const [
          PdfCol('Date', width: 52),
          PdfCol('', width: 20),
          PdfCol('Particulars', flex: 2),
          PdfCol('Vch Type', width: 50),
          PdfCol('Vch No.', width: 46),
          PdfCol('Debit', width: 64, numeric: true),
          PdfCol('Credit', width: 64, numeric: true),
          PdfCol('Balance', width: 68, numeric: true),
        ],
        rows: rows,
        empty: 'No bills, trips or payments in these dates.',
        total: PdfRow([
          'TOTAL',
          '',
          '',
          '',
          '',
          money(ledger.totalDebit),
          money(ledger.totalCredit),
          bal(closing),
        ], colors: {
          5: pdfPurple,
          6: pdfGreen,
          7: balColor(closing),
        }),
      ),
    ],
    note: 'Balance in red is still to pay; in green, paid in advance.',
  );
}
