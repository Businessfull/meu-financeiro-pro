import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_sqlcipher/sqflite.dart' as cipher;
import 'package:meu_financeiro/security/encrypted_database.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'migrates a real plaintext SQLite database to SQLCipher and recovers a verified staging swap',
    (tester) async {
      print('[SQLCIPHER] Teste iniciado: entrando no corpo de testWidgets.');
      // Native platform-channel and filesystem work must run outside the
      // widget test FakeAsync zone; otherwise SQLCipher can stall before the
      // first database-path response on Android emulators.
      Object? callbackError;
      StackTrace? callbackStack;
      print('[SQLCIPHER] Antes de tester.runAsync.');
      await tester.runAsync(() async {
      print('[SQLCIPHER] Callback runAsync iniciado.');
      try {
      print('[SQLCIPHER] Fase 1/7: preparando arquivos temporários');
      final directory = await cipher.getDatabasesPath();
      final path = p.join(directory, 'meu_financeiro.db');
      final mainFile = File(path);
      final backupFile = File('$path.plaintext-migration-backup');
      final stagingFile = File('$path.encrypted-staging');

      for (final file in [mainFile, backupFile, stagingFile]) {
        if (await file.exists()) await file.delete();
        for (final suffix in ['-wal', '-shm']) {
          final sidecar = File('${file.path}$suffix');
          if (await sidecar.exists()) await sidecar.delete();
        }
      }

      print('[SQLCIPHER] Fase 2/7: criando banco SQLite legado em texto puro');
      final legacy = await cipher.openDatabase(path);
      await legacy.execute(
        'CREATE TABLE transactions(id INTEGER PRIMARY KEY AUTOINCREMENT,type TEXT NOT NULL,date TEXT NOT NULL,category TEXT NOT NULL,description TEXT NOT NULL,status TEXT NOT NULL,amount REAL NOT NULL,method TEXT,notes TEXT,created_at TEXT)',
      );
      await legacy.execute(
        'CREATE TABLE goals(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,deadline TEXT,target REAL NOT NULL,saved REAL NOT NULL DEFAULT 0)',
      );
      await legacy.execute(
        'CREATE TABLE categories(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,type TEXT NOT NULL,UNIQUE(name,type))',
      );
      await legacy.execute(
        'CREATE TABLE app_settings(key TEXT PRIMARY KEY,value TEXT NOT NULL)',
      );
      await legacy.insert('transactions', {
        'type': 'Entrada',
        'date': '2026-12-24',
        'category': 'Salário',
        'description': 'Registro legado de teste',
        'status': 'Recebido',
        'amount': 1600.0,
      });
      await legacy.insert('goals', {
        'name': 'Reserva legada',
        'deadline': '2027-12-31',
        'target': 5000.0,
        'saved': 1250.0,
      });
      await legacy.insert('categories', {'name': 'Salário', 'type': 'Entrada'});
      await legacy.close();

      print('[SQLCIPHER] Fase 3/7: confirmando cabeçalho SQLite sem criptografia');
      final plaintextHeader = await mainFile.openRead(0, 16).fold<List<int>>(
        <int>[],
        (all, part) => all..addAll(part),
      );
      expect(
        String.fromCharCodes(plaintextHeader.take(15)),
        'SQLite format 3',
        reason: 'A fixture precisa ser um SQLite legado realmente sem criptografia.',
      );

      print('[SQLCIPHER] Fase 4/7: executando migração de produção e verificando dados');
      var encrypted = await EncryptedDatabase.open();
      expect((await encrypted.query('transactions')).single['description'],
          'Registro legado de teste');
      expect((await encrypted.query('goals')).single['name'], 'Reserva legada');
      expect(await backupFile.exists(), isFalse);
      final cipherVersion = await encrypted.rawQuery('PRAGMA cipher_version');
      expect(cipherVersion, isNotEmpty);
      await encrypted.close();

      print('[SQLCIPHER] Fase 5/7: confirmando que o arquivo final está criptografado');
      final encryptedHeader = await mainFile.openRead(0, 16).fold<List<int>>(
        <int>[],
        (all, part) => all..addAll(part),
      );
      expect(
        String.fromCharCodes(encryptedHeader.take(15)),
        isNot('SQLite format 3'),
        reason: 'O banco final não pode continuar em texto puro.',
      );

      print('[SQLCIPHER] Fase 6/7: simulando interrupção durante troca dos arquivos');
      await mainFile.copy(stagingFile.path);
      await mainFile.rename(backupFile.path);
      await recoverInterruptedMigrationFiles(
        mainFile: mainFile,
        backupFile: backupFile,
        stagingFile: stagingFile,
      );

      expect(await mainFile.exists(), isTrue);
      expect(await stagingFile.exists(), isFalse);
      expect(await backupFile.exists(), isTrue);

      print('[SQLCIPHER] Fase 7/7: reabrindo banco recuperado e validando registros');
      encrypted = await EncryptedDatabase.open();
      expect((await encrypted.query('transactions')).single['description'],
          'Registro legado de teste');
      expect((await encrypted.query('goals')).single['saved'], 1250.0);
      expect(await backupFile.exists(), isFalse);
      await encrypted.close();
      print('[SQLCIPHER] APROVADO: migração, integridade e recuperação verificadas.');
      } catch (error, stack) {
        callbackError = error;
        callbackStack = stack;
        print('[SQLCIPHER] ERRO dentro do callback: $error');
        print(stack);
        rethrow;
      }
      });
      print('[SQLCIPHER] tester.runAsync retornou.');
      final bindingException = tester.takeException();
      if (callbackError != null) {
        Error.throwWithStackTrace(callbackError!, callbackStack!);
      }
      if (bindingException != null) {
        throw StateError('Exceção capturada pelo binding: $bindingException');
      }
    },
    timeout: Timeout(Duration(minutes: 5)),
  );
}
