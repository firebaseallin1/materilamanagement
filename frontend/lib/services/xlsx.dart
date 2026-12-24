import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';

/// How a cell looks. Each maps to one entry of the workbook's cellXfs.
enum XStyle {
  /// Plain text, no border.
  plain,

  /// The sheet's title band: bold on yellow, boxed.
  title,

  /// A small note line under the title.
  note,

  /// Column heading: bold on yellow, boxed, centred.
  head,

  /// Boxed text.
  text,

  /// Boxed number, two decimals, with thousands separators.
  number,

  /// Boxed whole number, centred.
  count,

  /// Boxed bold text on grey: the total row's label.
  totalText,

  /// Boxed bold number on grey: the total row's figures.
  totalNumber,
}

/// One cell: a string, a number, or a formula with its worked value.
class XCell {
  final Object? value;
  final String? formula;
  final XStyle style;
  const XCell(this.value, [this.style = XStyle.text]) : formula = null;
  const XCell.formula(this.formula, this.value,
      [this.style = XStyle.totalNumber]);
}

class XSheet {
  final String name;
  final List<double> widths;
  final List<List<XCell?>> rows = [];

  /// Merged ranges, such as A1:G1.
  final List<String> merges = [];
  XSheet(this.name, this.widths);

  /// Adds a row and returns its 1-based number.
  int add(List<XCell?> cells) {
    rows.add(cells);
    return rows.length;
  }
}

/// Column letter for a 0-based index: 0 → A, 26 → AA.
String xCol(int i) {
  var s = '';
  for (var n = i + 1; n > 0; n = (n - 1) ~/ 26) {
    s = String.fromCharCode(65 + (n - 1) % 26) + s;
  }
  return s;
}

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// Sheet names: at most 31 characters, none of []:*?/\, and unique.
List<String> _sheetNames(List<XSheet> sheets) {
  final used = <String>{};
  return [
    for (final s in sheets)
      () {
        var base = s.name.replaceAll(RegExp(r'[\[\]:*?/\\]'), ' ').trim();
        if (base.isEmpty) base = 'Sheet';
        if (base.length > 31) base = base.substring(0, 31);
        var name = base;
        for (var i = 2; used.contains(name.toLowerCase()); i++) {
          final tail = ' ($i)';
          name = base.length + tail.length > 31
              ? base.substring(0, 31 - tail.length) + tail
              : base + tail;
        }
        used.add(name.toLowerCase());
        return name;
      }(),
  ];
}

const _styles = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
<fonts count="4">
<font><sz val="11"/><name val="Calibri"/></font>
<font><b/><sz val="11"/><name val="Calibri"/></font>
<font><b/><sz val="13"/><name val="Calibri"/></font>
<font><i/><sz val="10"/><color rgb="FF5B6B63"/><name val="Calibri"/></font>
</fonts>
<fills count="4">
<fill><patternFill patternType="none"/></fill>
<fill><patternFill patternType="gray125"/></fill>
<fill><patternFill patternType="solid"><fgColor rgb="FFFFFF00"/><bgColor indexed="64"/></patternFill></fill>
<fill><patternFill patternType="solid"><fgColor rgb="FFD9D9D9"/><bgColor indexed="64"/></patternFill></fill>
</fills>
<borders count="2">
<border><left/><right/><top/><bottom/><diagonal/></border>
<border><left style="thin"><color auto="1"/></left><right style="thin"><color auto="1"/></right><top style="thin"><color auto="1"/></top><bottom style="thin"><color auto="1"/></bottom><diagonal/></border>
</borders>
<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
<cellXfs count="9">
<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
<xf numFmtId="0" fontId="2" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>
<xf numFmtId="0" fontId="3" fillId="0" borderId="0" xfId="0" applyFont="1"/>
<xf numFmtId="0" fontId="1" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" wrapText="1"/></xf>
<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>
<xf numFmtId="4" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1"/>
<xf numFmtId="1" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center"/></xf>
<xf numFmtId="0" fontId="1" fillId="3" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center"/></xf>
<xf numFmtId="4" fontId="1" fillId="3" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1"/>
</cellXfs>
<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>
</styleSheet>''';

String _sheetXml(XSheet s) {
  final b = StringBuffer(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<sheetViews><sheetView workbookViewId="0"/></sheetViews>'
      '<sheetFormatPr defaultRowHeight="18"/><cols>');
  for (final (i, w) in s.widths.indexed) {
    b.write('<col min="${i + 1}" max="${i + 1}" width="$w" customWidth="1"/>');
  }
  b.write('</cols><sheetData>');
  for (final (r, row) in s.rows.indexed) {
    final title = row.any((c) => c?.style == XStyle.title);
    b.write('<row r="${r + 1}"${title ? ' ht="24" customHeight="1"' : ''}>');
    for (final (c, cell) in row.indexed) {
      if (cell == null) continue;
      final ref = '${xCol(c)}${r + 1}';
      final st = cell.style.index;
      final v = cell.value;
      if (cell.formula != null) {
        b.write('<c r="$ref" s="$st"><f>${_esc(cell.formula!)}</f>'
            '<v>${v is num ? v : 0}</v></c>');
      } else if (v is num) {
        b.write('<c r="$ref" s="$st"><v>${v.isFinite ? v : 0}</v></c>');
      } else if (v == null || '$v'.isEmpty) {
        b.write('<c r="$ref" s="$st"/>');
      } else {
        b.write('<c r="$ref" s="$st" t="inlineStr"><is><t xml:space="preserve">'
            '${_esc('$v')}</t></is></c>');
      }
    }
    b.write('</row>');
  }
  b.write('</sheetData>');
  if (s.merges.isNotEmpty) {
    b.write('<mergeCells count="${s.merges.length}">');
    for (final m in s.merges) {
      b.write('<mergeCell ref="$m"/>');
    }
    b.write('</mergeCells>');
  }
  b.write('<pageMargins left="0.5" right="0.5" top="0.6" bottom="0.6" '
      'header="0.3" footer="0.3"/>'
      '<pageSetup paperSize="9" orientation="portrait" fitToWidth="1" fitToHeight="0"/>'
      '</worksheet>');
  return b.toString();
}

/// An .xlsx workbook with [sheets] in order; the first one opens.
Uint8List buildXlsx(List<XSheet> sheets) {
  final names = _sheetNames(sheets);
  final a = Archive();
  void put(String path, String text) {
    final bytes = utf8.encode(text);
    a.addFile(ArchiveFile(path, bytes.length, bytes));
  }

  put(
      '[Content_Types].xml',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
          '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
          '<Default Extension="xml" ContentType="application/xml"/>'
          '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
          '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
          '${[
        for (var i = 1; i <= sheets.length; i++)
          '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
      ].join()}'
          '</Types>');
  put(
      '_rels/.rels',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
          '</Relationships>');
  put(
      'xl/workbook.xml',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
          '<sheets>${[
        for (final (i, n) in names.indexed)
          '<sheet name="${_esc(n)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'
      ].join()}</sheets></workbook>');
  put(
      'xl/_rels/workbook.xml.rels',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '${[
        for (var i = 1; i <= sheets.length; i++)
          '<Relationship Id="rId$i" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$i.xml"/>'
      ].join()}'
          '<Relationship Id="rId${sheets.length + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
          '</Relationships>');
  put('xl/styles.xml', _styles);
  for (final (i, s) in sheets.indexed) {
    put('xl/worksheets/sheet${i + 1}.xml', _sheetXml(s));
  }
  return Uint8List.fromList(ZipEncoder().encode(a));
}
