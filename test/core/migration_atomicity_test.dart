import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/core/database/database.dart';
import 'package:kadurno/features/foundation/foundation_service.dart';

import '../support.dart';

class FailingDatabase extends AppDatabase {
  FailingDatabase(super.executor);
  @override
  Future<void> customStatement(String statement, [List<dynamic>? args]) {
    if (statement.startsWith('CREATE TABLE stock_balances')) {
      throw StateError('Simulated migration interruption');
    }
    return super.customStatement(statement, args);
  }
}

void main() {
  for (final upgrade in [false, true]) {
    test('schema and version roll back together (upgrade: $upgrade)', () async {
      final dir = await Directory.systemTemp.createTemp('kadurno-migration-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/test.sqlite');
      if (upgrade) {
        final original = AppDatabase(NativeDatabase(file));
        final service = FoundationService(
          original,
          deviceId: 'old',
          passwords: FastPasswords(),
        );
        await service.initialize();
        await service.setup(setup);
        await signInAdmin(service);
        await service.saveProduct(
          const ProductInput(
            name: 'Produto v2',
            costMinor: 100,
            priceMinor: 200,
          ),
        );
        for (final table in [
          'business_ledger',
          'stock_movements',
          'stock_batches',
          'stock_balances',
          'business_records',
        ]) {
          await original.customStatement('DROP TABLE $table');
        }
        await original.customStatement('PRAGMA user_version = 2');
        service.dispose();
        await original.close();
      }
      final failed = FailingDatabase(NativeDatabase(file));
      await expectLater(
        failed.customSelect('SELECT 1').get(),
        throwsA(isA<StateError>()),
      );
      await failed.close();
      var previousVersion = -1;
      var previousTables = <String>[];
      final retry = AppDatabase(
        NativeDatabase(
          file,
          setup: (raw) {
            previousVersion =
                raw.select('PRAGMA user_version').single['user_version'] as int;
            previousTables = raw
                .select("SELECT name FROM sqlite_master WHERE type='table'")
                .map((r) => r['name'] as String)
                .toList();
          },
        ),
      );
      addTearDown(retry.close);
      await retry.customSelect('SELECT 1').get();
      expect(previousVersion, upgrade ? 2 : 0);
      expect(previousTables, isNot(contains('business_records')));
      if (!upgrade) expect(previousTables, isEmpty);
      expect(
        (await retry.customSelect('PRAGMA user_version').getSingle()).read<int>(
          'user_version',
        ),
        3,
      );
      expect(
        await retry.customSelect('PRAGMA foreign_key_check').get(),
        isEmpty,
      );
      if (upgrade) {
        expect(
          (await retry.select(retry.products).get()).single.name,
          'Produto v2',
        );
        expect(await retry.select(retry.accounts).get(), hasLength(1));
      }
    });
  }
}
