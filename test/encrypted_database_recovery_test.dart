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

  test('promotes encrypted staging if process stops after moving plaintext aside', () async {
    await backupFile.writeAsString('legacy-plaintext-db');
    await stagingFile.writeAsString('encrypted-staging-db');

    await recover();

    expect(await mainFile.readAsString(), 'encrypted-staging-db');
    expect(await backupFile.readAsString(), 'legacy-plaintext-db');
    expect(await stagingFile.exists(), isFalse);
  });

  test('promotes staging when both recovery candidates exist', () async {
    await backupFile.writeAsString('legacy-plaintext-db');
    await stagingFile.writeAsString('verified-encrypted-staging-db');

    await recover();

    expect(await mainFile.readAsString(), 'verified-encrypted-staging-db');
    expect(await backupFile.readAsString(), 'legacy-plaintext-db');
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
