import 'dart:io';

import 'package:drift/native.dart';
import 'package:kadurno/core/database/database.dart';

Future<void> main() async {
  final db = AppDatabase(NativeDatabase.memory());
  final rows = await db
      .customSelect(
        "SELECT sql FROM sqlite_master WHERE sql IS NOT NULL AND name NOT LIKE 'sqlite_%' ORDER BY rowid",
      )
      .get();
  final target = File('test/fixtures/schema_v${db.schemaVersion}.sql');
  await target.parent.create(recursive: true);
  await target.writeAsString(
    '${rows.map((r) => '${r.read<String>('sql')};').join('\n')}\nPRAGMA user_version = ${db.schemaVersion};\n',
  );
  await db.close();
  stdout.writeln('Exportado ${target.path}');
}
