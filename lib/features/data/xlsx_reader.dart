import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../../core/errors/app_error.dart';

/// Reads saved cell values from the first XLSX worksheet; never evaluates formulas.
class XlsxReader {
  static List<List<String>> decode(Uint8List bytes) {
    if (bytes.length > 16 * 1024 * 1024) {
      throw const AppError('O Excel excede 16 MB.');
    }
    try {
      final zip = ZipDecoder().decodeBytes(bytes);
      if (zip.files.fold<int>(0, (sum, file) => sum + file.size) >
          64 * 1024 * 1024) {
        throw const AppError('O conteúdo descomprimido excede 64 MB.');
      }
      XmlDocument? xml(String name) {
        final file = zip.findFile(name);
        return file == null
            ? null
            : XmlDocument.parse(utf8.decode(file.content));
      }

      final workbook = xml('xl/workbook.xml'),
          relations = xml('xl/_rels/workbook.xml.rels');
      final sheet = workbook?.findAllElements('sheet').firstOrNull;
      final relationId = sheet?.attributes
          .where((a) => a.name.local == 'id')
          .firstOrNull
          ?.value;
      final target =
          relations
              ?.findAllElements('Relationship')
              .where((r) => r.getAttribute('Id') == relationId)
              .firstOrNull
              ?.getAttribute('Target') ??
          'worksheets/sheet1.xml';
      final path = target.startsWith('/') ? target.substring(1) : 'xl/$target';
      final document = xml(path);
      if (document == null) {
        throw const AppError('A primeira folha não foi encontrada.');
      }
      final shared =
          xml('xl/sharedStrings.xml')
              ?.findAllElements('si')
              .map(
                (si) => si.findAllElements('t').map((t) => t.innerText).join(),
              )
              .toList() ??
          <String>[];
      final rows = <List<String>>[];
      var width = 0;
      for (final row in document.findAllElements('row')) {
        final values = <String>[];
        for (final cell in row.findElements('c')) {
          final address = cell.getAttribute('r') ?? '';
          final letters = RegExp(r'^[A-Z]+').stringMatch(address);
          if (letters == null) {
            throw const AppError('Célula sem endereço válido.');
          }
          var column = 0;
          for (final char in letters.codeUnits) {
            column = column * 26 + char - 64;
          }
          if (column > 1000) {
            throw const AppError('Use uma folha com até 1.000 colunas.');
          }
          while (values.length < column) {
            values.add('');
          }
          final type = cell.getAttribute('t'),
              value = cell.getElement('v')?.innerText ?? '';
          if (cell.getElement('f') != null && value.isEmpty) {
            throw const AppError(
              'Existem fórmulas sem valor guardado. Abra e guarde o Excel antes de importar.',
            );
          }
          values[column - 1] = switch (type) {
            's' => shared[int.parse(value)],
            'inlineStr' =>
              cell.findAllElements('t').map((t) => t.innerText).join(),
            _ => value,
          };
        }
        if (values.any((v) => v.isNotEmpty)) {
          rows.add(values);
          if (values.length > width) width = values.length;
        }
        if (rows.length > 10001) {
          throw const AppError('Importe até 10.000 produtos por ficheiro.');
        }
      }
      if (rows.isEmpty) throw const AppError('A primeira folha está vazia.');
      for (final row in rows) {
        while (row.length < width) {
          row.add('');
        }
      }
      return rows;
    } on AppError {
      rethrow;
    } catch (_) {
      throw const AppError(
        'Não foi possível ler este Excel. Use XLSX sem senha ou exporte como CSV.',
      );
    }
  }
}
