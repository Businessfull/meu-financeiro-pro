import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:meu_financeiro/security/encrypted_database.dart';

void main() {
  late Directory directory;
  late File mainFile;
  late File backupFile;
  late File stagingFile;

  setUp(() async {
    // createTemp creates the directory before returning.
    directory = await Directory.systemTemp.createTemp(
      'bolso_zen_migration_',
    );

    expect(await directory.exists(), isTrue);

    // Keep exactly the production filenames and suffixes.
    final mainPath = '${directory.path}/meu_financeiro.db';
    mainFile = File(mainPath);
    backupFile = File(
      '$mainPath.plaintext-migration-backup',
    );
    stagingFile = File(
      '$mainPath.encrypted-staging',
    );

    print('[RECOVERY TEST] directory: ${directory.path}');
    print('[RECOVERY TEST] main: ${mainFile.path}');
    print('[RECOVERY TEST] backup: ${backupFile.path}');
    print('[RECOVERY TEST] staging: ${stagingFile.path}');
  });

  tearDown(() async {
    print('[RECOVERY TEST] cleaning temporary directory');

    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }

    expect(await directory.exists(), isFalse);
    print('[RECOVERY TEST] temporary directory removed');
  });

  Future<void> recover() async {
    print('[RECOVERY TEST] starting recovery');

    await recoverInterruptedMigrationFiles(
      mainFile: mainFile,
      backupFile: backupFile,
      stagingFile: stagingFile,
    );

    print('[RECOVERY TEST] recovery finished');
  }

  test(
    'recovers plaintext backup if process stops before staging is ready',
    () async {
      await backupFile.writeAsString('legacy-plaintext-db');

      await recover();

      expect(await mainFile.exists(), isTrue);
      expect(await mainFile.readAsString(), 'legacy-plaintext-db');
      expect(await backupFile.exists(), isFalse);
      expect(await stagingFile.exists(), isFalse);
    },
  );

  test(
    'restores plaintext backup instead of trusting incomplete staging',
    () async {
      await backupFile.writeAsString('legacy-plaintext-db');
      await stagingFile.writeAsString(
        'possibly-partial-encrypted-staging-db',
      );

      await recover();

      expect(await mainFile.exists(), isTrue);
      expect(await mainFile.readAsString(), 'legacy-plaintext-db');
      expect(await backupFile.exists(), isFalse);

      // Recovery must discard unverified staging, not read it afterwards.
      expect(await stagingFile.exists(), isFalse);
    },
  );

  test(
    'preserves plaintext backup when both recovery candidates exist',
    () async {
      await backupFile.writeAsString('legacy-plaintext-db');
      await stagingFile.writeAsString(
        'unverified-encrypted-staging-db',
      );

      await recover();

      expect(await mainFile.exists(), isTrue);
      expect(await mainFile.readAsString(), 'legacy-plaintext-db');
      expect(await backupFile.exists(), isFalse);
      expect(await stagingFile.exists(), isFalse);
    },
  );

  test(
    'never overwrites an existing main database',
    () async {
      await mainFile.writeAsString('main-db');
      await backupFile.writeAsString('backup-db');
      await stagingFile.writeAsString('staging-db');

      await recover();

      expect(await mainFile.readAsString(), 'main-db');
      expect(await backupFile.readAsString(), 'backup-db');
      expect(await stagingFile.readAsString(), 'staging-db');
    },
  );

  test(
    'does not promote unverified staging when the plaintext backup is missing',
    () async {
      await stagingFile.writeAsString('possibly-partial-encrypted-db');

      await expectLater(
        recover(),
        throwsA(isA<StateError>()),
      );

      expect(await mainFile.exists(), isFalse);
      expect(await backupFile.exists(), isFalse);
      expect(await stagingFile.exists(), isTrue);
      expect(
        await stagingFile.readAsString(),
        'possibly-partial-encrypted-db',
      );
    },
  );

  test(
    'restores the verified backup and removes stale staging after a corrupt main file',
    () async {
      await mainFile.writeAsString('corrupt-encrypted-main');
      await backupFile.writeAsString('known-good-plaintext-backup');
      await stagingFile.writeAsString('partial-encrypted-staging');

      await restoreBackupAndDiscardStaging(
        mainFile: mainFile,
        backupFile: backupFile,
        stagingFile: stagingFile,
      );

      expect(await mainFile.readAsString(), 'known-good-plaintext-backup');
      expect(await backupFile.exists(), isFalse);
      expect(await stagingFile.exists(), isFalse);
    },
  );

  test(
    'does nothing when no migration files exist',
    () async {
      await recover();

      expect(await mainFile.exists(), isFalse);
      expect(await backupFile.exists(), isFalse);
      expect(await stagingFile.exists(), isFalse);
    },
  );
}
