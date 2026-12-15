import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Minimal .xlsx (OOXML) writer with native Excel charts.

class XCell {
  final Object? value;
  final int style;
  const XCell(this.value, [this.style = 0]);
}

class XStyle {
  static const normal = 0;
  static const header = 1;
  static const date = 2;
  static const money = 3;
  static const title = 4;
  static const percent = 5;
  static const bold = 6;
  static const integer = 7;
  static const moneyBold = 8;
  static const dateTime = 9;
}

enum XChartType { column, bar, line, pie }

class XSeries {
  final String nameRef;
  final String valRef;
  final String? color; // RRGGBB
  const XSeries(this.nameRef, this.valRef, {this.color});
}

class XChart {
  final XChartType type;
  final String title;
  final String catRef;
  final List<XSeries> series;
  final int fromCol, fromRow, toCol, toRow; // zero-based anchor
  const XChart({
    required this.type,
    required this.title,
    required this.catRef,
    required this.series,
    required this.fromCol,
    required this.fromRow,
    required this.toCol,
    required this.toRow,
  });
}

class XSheet {
  final String name;
  final List<List<Object?>> rows;
  final List<double> colWidths;
  final List<XChart> charts;
  const XSheet(this.name, this.rows, {this.colWidths = const [], this.charts = const []});

  /// Absolute range reference, 0-based inclusive indices.
  String range(int c1, int r1, int c2, int r2) =>
      "'${name.replaceAll("'", "''")}'!\$${XWorkbook.col(c1)}\$${r1 + 1}:\$${XWorkbook.col(c2)}\$${r2 + 1}";

  String cell(int c, int r) =>
      "'${name.replaceAll("'", "''")}'!\$${XWorkbook.col(c)}\$${r + 1}";
}

class XWorkbook {
  final List<XSheet> sheets;
  XWorkbook(this.sheets);

  static String col(int i) {
    var n = i + 1;
    var s = '';
    while (n > 0) {
      final r = (n - 1) % 26;
      s = String.fromCharCode(65 + r) + s;
      n = (n - 1) ~/ 26;
    }
    return s;
  }

  static String esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');

  static double serial(DateTime d) =>
      DateTime.utc(d.year, d.month, d.day, d.hour, d.minute, d.second)
          .difference(DateTime.utc(1899, 12, 30))
          .inSeconds /
      86400;

  static const _ns = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  static const _rel = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  static const _decl = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';

  Uint8List build() {
    final ar = Archive();
    void add(String name, String content) {
      final bytes = utf8.encode(content);
      ar.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    final ct = StringBuffer('$_decl<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>');

    final wbSheets = StringBuffer();
    final wbRels = StringBuffer('$_decl<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">');
    var chartNo = 0;
    var drawingNo = 0;

    for (var i = 0; i < sheets.length; i++) {
      final s = sheets[i];
      final n = i + 1;
      wbSheets.write('<sheet name="${esc(s.name)}" sheetId="$n" r:id="rId$n"/>');
      wbRels.write('<Relationship Id="rId$n" Type="$_rel/worksheet" Target="worksheets/sheet$n.xml"/>');
      ct.write('<Override PartName="/xl/worksheets/sheet$n.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>');

      final hasCharts = s.charts.isNotEmpty;
      add('xl/worksheets/sheet$n.xml', _sheetXml(s, hasCharts));

      if (hasCharts) {
        drawingNo++;
        add('xl/worksheets/_rels/sheet$n.xml.rels',
            '$_decl<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" Type="$_rel/drawing" Target="../drawings/drawing$drawingNo.xml"/></Relationships>');
        ct.write('<Override PartName="/xl/drawings/drawing$drawingNo.xml" ContentType="application/vnd.openxmlformats-officedocument.drawing+xml"/>');

        final drawing = StringBuffer('$_decl<xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing" '
            'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="$_rel" '
            'xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart">');
        final drels = StringBuffer('$_decl<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">');
        for (var k = 0; k < s.charts.length; k++) {
          chartNo++;
          final ch = s.charts[k];
          add('xl/charts/chart$chartNo.xml', _chartXml(ch));
          ct.write('<Override PartName="/xl/charts/chart$chartNo.xml" ContentType="application/vnd.openxmlformats-officedocument.drawingml.chart+xml"/>');
          drels.write('<Relationship Id="rId${k + 1}" Type="$_rel/chart" Target="../charts/chart$chartNo.xml"/>');
          drawing.write('<xdr:twoCellAnchor><xdr:from><xdr:col>${ch.fromCol}</xdr:col><xdr:colOff>0</xdr:colOff>'
              '<xdr:row>${ch.fromRow}</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>'
              '<xdr:to><xdr:col>${ch.toCol}</xdr:col><xdr:colOff>0</xdr:colOff>'
              '<xdr:row>${ch.toRow}</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:to>'
              '<xdr:graphicFrame macro=""><xdr:nvGraphicFramePr><xdr:cNvPr id="${k + 2}" name="Chart ${k + 1}"/>'
              '<xdr:cNvGraphicFramePr/></xdr:nvGraphicFramePr>'
              '<xdr:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/></xdr:xfrm>'
              '<a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/chart">'
              '<c:chart r:id="rId${k + 1}"/></a:graphicData></a:graphic></xdr:graphicFrame><xdr:clientData/></xdr:twoCellAnchor>');
        }
        drawing.write('</xdr:wsDr>');
        drels.write('</Relationships>');
        add('xl/drawings/drawing$drawingNo.xml', drawing.toString());
        add('xl/drawings/_rels/drawing$drawingNo.xml.rels', drels.toString());
      }
    }

    wbRels.write('<Relationship Id="rId${sheets.length + 1}" Type="$_rel/styles" Target="styles.xml"/></Relationships>');
    ct.write('</Types>');

    add('[Content_Types].xml', ct.toString());
    add('_rels/.rels',
        '$_decl<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="$_rel/officeDocument" Target="xl/workbook.xml"/></Relationships>');
    add('xl/workbook.xml',
        '$_decl<workbook xmlns="$_ns" xmlns:r="$_rel"><sheets>$wbSheets</sheets></workbook>');
    add('xl/_rels/workbook.xml.rels', wbRels.toString());
    add('xl/styles.xml', _stylesXml);

    final out = ZipEncoder().encode(ar);
    return Uint8List.fromList(out);
  }

  String _sheetXml(XSheet s, bool hasDrawing) {
    final b = StringBuffer('$_decl<worksheet xmlns="$_ns" xmlns:r="$_rel">');
    b.write('<sheetViews><sheetView workbookViewId="0" showGridLines="0"/></sheetViews>');
    if (s.colWidths.isNotEmpty) {
      b.write('<cols>');
      for (var i = 0; i < s.colWidths.length; i++) {
        b.write('<col min="${i + 1}" max="${i + 1}" width="${s.colWidths[i]}" customWidth="1"/>');
      }
      b.write('</cols>');
    }
    b.write('<sheetData>');
    for (var r = 0; r < s.rows.length; r++) {
      final row = s.rows[r];
      if (row.isEmpty) continue;
      b.write('<row r="${r + 1}">');
      for (var c = 0; c < row.length; c++) {
        var v = row[c];
        var style = 0;
        if (v is XCell) {
          style = v.style;
          v = v.value;
        }
        if (v == null) continue;
        final ref = '${col(c)}${r + 1}';
        if (v is DateTime) {
          final st = style == 0 ? XStyle.date : style;
          b.write('<c r="$ref" s="$st"><v>${serial(v)}</v></c>');
        } else if (v is num) {
          b.write('<c r="$ref" s="$style"><v>$v</v></c>');
        } else {
          b.write('<c r="$ref" s="$style" t="inlineStr"><is><t xml:space="preserve">${esc(v.toString())}</t></is></c>');
        }
      }
      b.write('</row>');
    }
    b.write('</sheetData>');
    if (hasDrawing) b.write('<drawing r:id="rId1"/>');
    b.write('</worksheet>');
    return b.toString();
  }

  String _chartXml(XChart ch) {
    final b = StringBuffer('$_decl<c:chartSpace xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart" '
        'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="$_rel">'
        '<c:roundedCorners val="0"/><c:chart>'
        '<c:title><c:tx><c:rich><a:bodyPr/><a:p><a:pPr><a:defRPr sz="1400" b="1"/></a:pPr>'
        '<a:r><a:rPr lang="en-US" sz="1400" b="1"/><a:t>${esc(ch.title)}</a:t></a:r></a:p></c:rich></c:tx>'
        '<c:overlay val="0"/></c:title><c:autoTitleDeleted val="0"/><c:plotArea><c:layout/>');

    String ser(int i, XSeries s) {
      final fill = s.color == null
          ? ''
          : (ch.type == XChartType.line
              ? '<c:spPr><a:ln w="28575" cap="rnd"><a:solidFill><a:srgbClr val="${s.color}"/></a:solidFill><a:round/></a:ln></c:spPr>'
              : '<c:spPr><a:solidFill><a:srgbClr val="${s.color}"/></a:solidFill></c:spPr>');
      final head = '<c:idx val="$i"/><c:order val="$i"/><c:tx><c:strRef><c:f>${esc(s.nameRef)}</c:f></c:strRef></c:tx>';
      final cat = '<c:cat><c:strRef><c:f>${esc(ch.catRef)}</c:f></c:strRef></c:cat>';
      final val = '<c:val><c:numRef><c:f>${esc(s.valRef)}</c:f></c:numRef></c:val>';
      switch (ch.type) {
        case XChartType.column:
        case XChartType.bar:
          return '<c:ser>$head$fill<c:invertIfNegative val="0"/>$cat$val</c:ser>';
        case XChartType.line:
          return '<c:ser>$head$fill<c:marker><c:symbol val="circle"/><c:size val="5"/></c:marker>$cat$val<c:smooth val="0"/></c:ser>';
        case XChartType.pie:
          return '<c:ser>$head<c:dLbls><c:showLegendKey val="0"/><c:showVal val="0"/><c:showCatName val="0"/>'
              '<c:showSerName val="0"/><c:showPercent val="1"/><c:showBubbleSize val="0"/><c:showLeaderLines val="1"/></c:dLbls>$cat$val</c:ser>';
      }
    }

    final sers = [for (var i = 0; i < ch.series.length; i++) ser(i, ch.series[i])].join();
    const axes = '<c:axId val="111111"/><c:axId val="222222"/>';
    switch (ch.type) {
      case XChartType.column:
      case XChartType.bar:
        final dir = ch.type == XChartType.bar ? 'bar' : 'col';
        b.write('<c:barChart><c:barDir val="$dir"/><c:grouping val="clustered"/><c:varyColors val="0"/>$sers<c:gapWidth val="80"/>$axes</c:barChart>');
      case XChartType.line:
        b.write('<c:lineChart><c:grouping val="standard"/><c:varyColors val="0"/>$sers<c:marker val="1"/>$axes</c:lineChart>');
      case XChartType.pie:
        b.write('<c:pieChart><c:varyColors val="1"/>$sers<c:firstSliceAng val="0"/></c:pieChart>');
    }
    if (ch.type != XChartType.pie) {
      final horizontal = ch.type == XChartType.bar;
      b.write('<c:catAx><c:axId val="111111"/><c:scaling><c:orientation val="${horizontal ? 'maxMin' : 'minMax'}"/></c:scaling>'
          '<c:delete val="0"/><c:axPos val="${horizontal ? 'l' : 'b'}"/><c:numFmt formatCode="General" sourceLinked="0"/>'
          '<c:majorTickMark val="none"/><c:minorTickMark val="none"/><c:tickLblPos val="low"/><c:crossAx val="222222"/><c:crosses val="autoZero"/>'
          '<c:auto val="1"/><c:lblAlgn val="ctr"/><c:lblOffset val="100"/><c:noMultiLvlLbl val="0"/></c:catAx>'
          '<c:valAx><c:axId val="222222"/><c:scaling><c:orientation val="minMax"/></c:scaling><c:delete val="0"/>'
          '<c:axPos val="${horizontal ? 'b' : 'l'}"/><c:majorGridlines><c:spPr><a:ln w="6350"><a:solidFill><a:srgbClr val="D9D9D9"/></a:solidFill></a:ln></c:spPr></c:majorGridlines>'
          '<c:numFmt formatCode="#,##0" sourceLinked="0"/><c:majorTickMark val="none"/><c:minorTickMark val="none"/>'
          '<c:tickLblPos val="nextTo"/><c:crossAx val="111111"/><c:crosses val="${horizontal ? 'max' : 'autoZero'}"/><c:crossBetween val="between"/></c:valAx>');
    }
    b.write('</c:plotArea>');
    final showLegend = ch.type == XChartType.pie || ch.series.length > 1;
    if (showLegend) b.write('<c:legend><c:legendPos val="b"/><c:overlay val="0"/></c:legend>');
    b.write('<c:plotVisOnly val="1"/><c:dispBlanksAs val="gap"/></c:chart></c:chartSpace>');
    return b.toString();
  }

  static const _stylesXml = '$_decl<styleSheet xmlns="$_ns">'
      '<numFmts count="4"><numFmt numFmtId="164" formatCode="yyyy\\-mm\\-dd"/>'
      '<numFmt numFmtId="165" formatCode="#,##0.00"/><numFmt numFmtId="166" formatCode="0.0%"/>'
      '<numFmt numFmtId="167" formatCode="yyyy\\-mm\\-dd\\ hh:mm"/></numFmts>'
      '<fonts count="4">'
      '<font><sz val="11"/><name val="Calibri"/></font>'
      '<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>'
      '<font><b/><sz val="11"/><name val="Calibri"/></font>'
      '<font><b/><sz val="18"/><color rgb="FF0F9D7A"/><name val="Calibri"/></font></fonts>'
      '<fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>'
      '<fill><patternFill patternType="solid"><fgColor rgb="FF0F9D7A"/><bgColor indexed="64"/></patternFill></fill></fills>'
      '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
      '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
      '<cellXfs count="10">'
      '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
      '<xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/>'
      '<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
      '<xf numFmtId="165" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
      '<xf numFmtId="0" fontId="3" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
      '<xf numFmtId="166" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
      '<xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
      '<xf numFmtId="3" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
      '<xf numFmtId="165" fontId="2" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyFont="1"/>'
      '<xf numFmtId="167" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
      '</cellXfs>'
      '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>';
}
