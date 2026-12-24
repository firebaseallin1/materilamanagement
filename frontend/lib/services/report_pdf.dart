import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../constants/company_info.dart';

export 'package:pdf/pdf.dart' show PdfColor;

/// One printed layout for every report: the company letterhead, the report
/// name and dates, a band of key figures, then ruled tables whose totals sit
/// above a double rule. Uses the app's own font, so it works offline.

const _forest = PdfColor.fromInt(0xFF0A3D27);
const _ink = PdfColor.fromInt(0xFF10241A);
const _muted = PdfColor.fromInt(0xFF5B6B63);
const _line = PdfColor.fromInt(0xFFDCE5DF);
const _paper = PdfColor.fromInt(0xFFF2F6F3);
const pdfGreen = PdfColor.fromInt(0xFF067A49);
const pdfBrick = PdfColor.fromInt(0xFFB5432B);
const pdfAmber = PdfColor.fromInt(0xFF9A6A12);

class PdfFigure {
  final String label, value;
  final PdfColor? color;
  final bool strong;
  const PdfFigure(this.label, this.value, {this.color, this.strong = false});
}

class PdfCol {
  final String label;

  /// Points; null shares the rest of the width by [flex].
  final double? width;
  final double flex;
  final bool numeric;
  const PdfCol(this.label, {this.width, this.flex = 1, this.numeric = false});
}

class PdfRow {
  final List<String> cells;
  final Map<int, PdfColor> colors;
  final bool strong, shaded;
  const PdfRow(this.cells,
      {this.colors = const {}, this.strong = false, this.shaded = false});
}

class PdfTable {
  final String? title, caption;
  final List<PdfCol> columns;
  final List<PdfRow> rows;
  final PdfRow? total;
  final String empty;

  /// Starts the table on a new page.
  final bool newPage;
  const PdfTable({
    this.title,
    this.caption,
    required this.columns,
    required this.rows,
    this.total,
    this.empty = 'Nothing in these dates.',
    this.newPage = false,
  });
}

Future<pw.ThemeData> _theme() async {
  Future<pw.Font> font(int w) async =>
      pw.Font.ttf(await rootBundle.load('assets/fonts/AnekLatin-$w.ttf'));
  final base = await font(400), bold = await font(700);
  return pw.ThemeData.withFont(base: base, bold: bold).copyWith(
      defaultTextStyle: pw.TextStyle(font: base, fontSize: 9, color: _ink));
}

Future<pw.ImageProvider?> _logo() async {
  try {
    final d = await rootBundle.load(CompanyInfo.logoAsset);
    return pw.MemoryImage(d.buffer.asUint8List());
  } catch (_) {
    return null;
  }
}

final _day = DateFormat('d MMM yyyy');
final _file = DateFormat('yyyy-MM-dd');

/// A date for file names: 2026-12-24
String fileDay(DateTime d) => _file.format(d);
final _stamp = DateFormat('d MMM yyyy, h:mm a');

/// Builds the PDF. [filters] are short lines such as "Branch: Saibaba
/// Colony" printed under the dates.
Future<Uint8List> buildReportPdf({
  required String title,
  required DateTime from,
  required DateTime to,
  List<String> filters = const [],
  List<PdfFigure> figures = const [],
  required List<PdfTable> tables,
  String? note,
  bool landscape = false,
}) async {
  final theme = await _theme();
  final logo = await _logo();
  const bold = pw.TextStyle(fontWeight: pw.FontWeight.bold);
  final printed = _stamp.format(DateTime.now());

  final doc = pw.Document(title: title, author: CompanyInfo.name);
  doc.addPage(pw.MultiPage(
    pageFormat: landscape ? PdfPageFormat.a4.landscape : PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(36, 32, 36, 28),
    theme: theme,
    maxPages: 500,
    header: (ctx) => ctx.pageNumber == 1
        ? _letterhead(logo, title, from, to, filters, bold)
        : pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 10),
            padding: const pw.EdgeInsets.only(bottom: 4),
            decoration: const pw.BoxDecoration(
                border: pw.Border(bottom: pw.BorderSide(color: _line))),
            child: pw.Row(children: [
              pw.Text('${CompanyInfo.name}, $title',
                  style: bold.copyWith(fontSize: 9)),
              pw.Spacer(),
              pw.Text('${_day.format(from)} to ${_day.format(to)}',
                  style: const pw.TextStyle(fontSize: 8, color: _muted)),
            ]),
          ),
    footer: (ctx) => pw.Container(
      margin: const pw.EdgeInsets.only(top: 10),
      padding: const pw.EdgeInsets.only(top: 4),
      decoration: const pw.BoxDecoration(
          border: pw.Border(top: pw.BorderSide(color: _line, width: 0.6))),
      child: pw.Row(children: [
        pw.Text('Printed $printed',
            style: const pw.TextStyle(fontSize: 7.5, color: _muted)),
        pw.Spacer(),
        pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}',
            style: const pw.TextStyle(fontSize: 7.5, color: _muted)),
      ]),
    ),
    build: (_) => [
      if (figures.isNotEmpty) ...[
        _figureBand(figures, bold),
        pw.SizedBox(height: 16),
      ],
      for (final t in tables) ...[
        if (t.newPage) pw.NewPage(),
        ..._table(t, bold),
        pw.SizedBox(height: 16),
      ],
      if (note != null)
        pw.Text(note, style: const pw.TextStyle(fontSize: 8, color: _muted)),
    ],
  ));
  return doc.save();
}

/// Builds and opens the print dialog; the file name is made from the title.
Future<void> printReportPdf(Future<Uint8List> pdf,
    {required String name}) async {
  final bytes = await pdf;
  await Printing.layoutPdf(
      onLayout: (_) async => bytes,
      name: '${name.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')}.pdf');
}

pw.Widget _letterhead(pw.ImageProvider? logo, String title, DateTime from,
    DateTime to, List<String> filters, pw.TextStyle bold) {
  return pw.Column(children: [
    pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      if (logo != null) ...[
        pw.Image(logo, width: 40, height: 40),
        pw.SizedBox(width: 10),
      ],
      pw.Expanded(
        child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(CompanyInfo.name,
                  style: bold.copyWith(fontSize: 16, color: _forest)),
              pw.Text(CompanyInfo.address.replaceAll('\n', ', '),
                  style: const pw.TextStyle(fontSize: 8.5, color: _muted)),
              pw.Text(CompanyInfo.phone,
                  style: const pw.TextStyle(fontSize: 8.5, color: _muted)),
            ]),
      ),
      pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
        pw.Text(title, style: bold.copyWith(fontSize: 15, color: _ink)),
        pw.SizedBox(height: 2),
        pw.Text('${_day.format(from)} to ${_day.format(to)}',
            style: const pw.TextStyle(fontSize: 9.5)),
        for (final f in filters)
          pw.Text(f, style: const pw.TextStyle(fontSize: 8.5, color: _muted)),
      ]),
    ]),
    pw.SizedBox(height: 10),
    pw.Container(height: 1.6, color: _forest),
    pw.SizedBox(height: 1.5),
    pw.Container(height: 0.5, color: _forest),
    pw.SizedBox(height: 14),
  ]);
}

pw.Widget _figureBand(List<PdfFigure> figures, pw.TextStyle bold) {
  // A one-row table, so every cell is as tall as the tallest
  return pw.Table(
    border: pw.TableBorder.all(color: _line, width: 0.8),
    columnWidths: {
      for (var i = 0; i < figures.length; i++)
        i: pw.FlexColumnWidth(figures[i].strong ? 5 : 4),
    },
    children: [
      pw.TableRow(children: [
        for (final f in figures)
          pw.Container(
            color: f.strong ? _paper : null,
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(f.label,
                      style: const pw.TextStyle(fontSize: 8, color: _muted)),
                  pw.SizedBox(height: 2),
                  pw.Text(f.value,
                      style: bold.copyWith(
                          fontSize: f.strong ? 13 : 11.5,
                          color: f.color ?? _ink)),
                ]),
          ),
      ]),
    ],
  );
}

List<pw.Widget> _table(PdfTable t, pw.TextStyle bold) {
  final widths = <int, pw.TableColumnWidth>{
    for (var i = 0; i < t.columns.length; i++)
      i: t.columns[i].width != null
          ? pw.FixedColumnWidth(t.columns[i].width!)
          : pw.FlexColumnWidth(t.columns[i].flex),
  };
  pw.Widget cell(int i, String text,
      {pw.TextStyle? style,
      PdfColor? color,
      double top = 4,
      double bottom = 4}) {
    final numeric = t.columns[i].numeric;
    return pw.Padding(
      padding: pw.EdgeInsets.fromLTRB(i == 0 ? 2 : 5, top, 2, bottom),
      child: pw.Text(text,
          textAlign: numeric ? pw.TextAlign.right : pw.TextAlign.left,
          style: (style ?? const pw.TextStyle()).copyWith(color: color)),
    );
  }

  const rule = pw.BorderSide(color: _ink, width: 0.8);
  final head = pw.TableRow(
    repeat: true,
    decoration:
        const pw.BoxDecoration(border: pw.Border(top: rule, bottom: rule)),
    children: [
      for (var i = 0; i < t.columns.length; i++)
        cell(i, t.columns[i].label,
            style: bold.copyWith(fontSize: 8.5), top: 5, bottom: 5),
    ],
  );
  final body = [
    for (final r in t.rows)
      pw.TableRow(
        decoration: pw.BoxDecoration(
          color: r.shaded ? _paper : null,
          border:
              const pw.Border(bottom: pw.BorderSide(color: _line, width: 0.5)),
        ),
        children: [
          for (var i = 0; i < t.columns.length; i++)
            cell(i, r.cells[i],
                style: r.strong ? bold : null, color: r.colors[i]),
        ],
      ),
  ];
  final total = t.total;
  return [
    if (t.title != null)
      pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 5),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Text(t.title!, style: bold.copyWith(fontSize: 11)),
          pw.Spacer(),
          if (t.caption != null)
            pw.Text(t.caption!,
                style: const pw.TextStyle(fontSize: 8, color: _muted)),
        ]),
      ),
    pw.Table(columnWidths: widths, children: [head, ...body]),
    if (t.rows.isEmpty)
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 10),
        child: pw.Text(t.empty,
            style: const pw.TextStyle(fontSize: 9, color: _muted)),
      ),
    if (total != null)
      pw.Table(columnWidths: widths, children: [
        pw.TableRow(children: [
          for (var i = 0; i < t.columns.length; i++)
            t.columns[i].numeric && total.cells[i].isNotEmpty
                // One rule above the figure, two below
                ? pw.Container(
                    margin: const pw.EdgeInsets.only(left: 5, top: 3),
                    decoration:
                        const pw.BoxDecoration(border: pw.Border(top: rule)),
                    child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                        children: [
                          cell(i, total.cells[i],
                              style: bold, color: total.colors[i]),
                          pw.Container(height: 0.8, color: _ink),
                          pw.SizedBox(height: 1.4),
                          pw.Container(height: 0.8, color: _ink),
                        ]),
                  )
                : pw.Padding(
                    padding: const pw.EdgeInsets.only(top: 3),
                    child: cell(i, total.cells[i],
                        style: bold, color: total.colors[i]),
                  ),
        ]),
      ]),
  ];
}
