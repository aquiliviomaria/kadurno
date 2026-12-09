import '../../core/errors/app_error.dart';

/// RFC 4180 quoting, with comma/semicolon/tab delimiter detection.
class CsvCodec {
  static List<List<String>> decode(String text) {
    if (text.length > 16 * 1024 * 1024) {
      throw const AppError('O CSV excede 16 MB.');
    }
    text = text.replaceFirst(RegExp(r'^\uFEFF'), '');
    final first = text.split(RegExp(r'[\r\n]')).first;
    final delimiter = [
      ';',
      ',',
      '\t',
    ].reduce((a, b) => first.split(a).length >= first.split(b).length ? a : b);
    final rows = <List<String>>[], row = <String>[];
    var cell = StringBuffer(), quoted = false, closed = false;
    void endCell() {
      row.add(cell.toString());
      cell = StringBuffer();
      closed = false;
    }

    void endRow() {
      endCell();
      if (row.any((c) => c.isNotEmpty)) rows.add(List.of(row));
      row.clear();
    }

    for (var i = 0; i < text.length; i++) {
      final c = text[i];
      if (quoted) {
        if (c == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            cell.write('"');
            i++;
          } else {
            quoted = false;
            closed = true;
          }
        } else {
          cell.write(c);
        }
        continue;
      }
      if (c == delimiter) {
        endCell();
      } else if (c == '\n' || c == '\r') {
        if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
        endRow();
      } else if (c == '"' && cell.isEmpty && !closed) {
        quoted = true;
      } else {
        if (closed) throw const AppError('CSV inválido depois de aspas.');
        cell.write(c);
      }
    }
    if (quoted) throw const AppError('CSV com aspas por fechar.');
    if (cell.isNotEmpty || row.isNotEmpty || closed) endRow();
    if (rows.isEmpty) throw const AppError('O ficheiro está vazio.');
    if (rows.any((r) => r.length != rows.first.length)) {
      throw const AppError('As linhas devem ter o mesmo número de colunas.');
    }
    return rows;
  }

  static String encode(List<List<Object?>> rows) =>
      '\uFEFF${rows.map((r) => r.map((value) {
        var s = value?.toString() ?? '';
        if (RegExp(r'^[\s]*[=+@-]').hasMatch(s)) s = "'$s";
        return '"${s.replaceAll('"', '""')}"';
      }).join(';')).join('\r\n')}\r\n';
}
