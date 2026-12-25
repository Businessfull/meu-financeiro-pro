import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:meu_financeiro/security/encrypted_database.dart';

void main() {
  late Directory directory;
  late File mainFile;
  late File backupFile;
  late File stagingFile;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('bolso_zen_migration_');
    mainFile = File('${directory.path}/meu_financeiro.db');
    backupFile = File('${directory.path}/meu_financeiro.db.plaintext-migration-backup');
    stagingFile = File('${directory.path}/meu_financeiro.db.encrypted-staging');
  });

  tearDown(() async {
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  });

  Future<void> recover() => recoverInterruptedMigrationFiles(
        mainFile: mainFile,
        backupFile: backupFile,
        stagingFile: stagingFile,
      );

  test('recovers plaintext backup if process stops before staging is ready', () async {
    await backupFile.writeAsString('legacy-plaintext-db');

    await recover();

    expect(await mainFile.readAsString(), 'legacy-plaintext-db');
    expect(await backupFile.exists(), isFalse);
    expect(await stagingFile.exists(), isFalse);
  });

  test('restores plaintext backup instead of trusting incomplete staging', () async {
    await backupFile.writeAsString('legacy-plaintext-db');
    await stagingFile.writeAsString('possibly-partial-encrypted-staging-db');

    await recover();

    expect(await mainFile.readAsString(), 'legacy-plaintext-db');
    expect(await backupFile.exists(), isFalse);
    expect(await stagingFile.readAsString(), 'possibly-partial-encrypted-staging-db');
  });

  test('preserves plaintext backup when both recovery candidates exist', () async {
    await backupFile.writeAsString('legacy-plaintext-db');
    await stagingFile.writeAsString('unverified-encrypted-staging-db');

    await recover();

    expect(await mainFile.readAsString(), 'legacy-plaintext-db');
    expect(await stagingFile.readAsString(), 'unverified-encrypted-staging-db');
  });

  test('never overwrites an existing main database', () async {
    await mainFile.writeAsString('main-db');
    await backupFile.writeAsString('backup-db');
    await stagingFile.writeAsString('staging-db');

    await recover();

    expect(await mainFile.readAsString(), 'main-db');
    expect(await backupFile.readAsString(), 'backup-db');
    expect(await stagingFile.readAsString(), 'staging-db');
  });

  test('does nothing when no migration files exist', () async {
    await recover();

    expect(await mainFile.exists(), isFalse);
    expect(await backupFile.exists(), isFalse);
    expect(await stagingFile.exists(), isFalse);
  });
}
