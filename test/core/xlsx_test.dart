import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/features/data/xlsx_reader.dart';

void main() {
  test('XLSX reads first sheet, shared and inline strings, sparse and cached numeric cells', () {
    final archive = Archive();
    void add(String name, String xml) {
      final bytes = utf8.encode(xml);
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    add(
      'xl/workbook.xml',
      '<workbook xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="Produtos" r:id="rId1"/></sheets></workbook>',
    );
    add(
      'xl/_rels/workbook.xml.rels',
      '<Relationships><Relationship Id="rId1" Target="worksheets/sheet1.xml"/></Relationships>',
    );
    add('xl/sharedStrings.xml', '<sst><si><t>Arroz</t></si></sst>');
    add(
      'xl/worksheets/sheet1.xml',
      '<worksheet><sheetData><row><c r="A1" t="inlineStr"><is><t>nome</t></is></c><c r="C1" t="inlineStr"><is><t>preco</t></is></c></row><row><c r="A2" t="s"><v>0</v></c><c r="C2"><f>10*2</f><v>20</v></c></row></sheetData></worksheet>',
    );
    expect(
      XlsxReader.decode(Uint8List.fromList(ZipEncoder().encode(archive))),
      [
        ['nome', '', 'preco'],
        ['Arroz', '', '20'],
      ],
    );
  });
}
