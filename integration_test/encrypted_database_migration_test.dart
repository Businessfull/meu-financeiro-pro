import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_sqlcipher/sqflite.dart' as cipher;
import 'package:meu_financeiro/security/encrypted_database.dart';

const Duration _operationTimeout = Duration(seconds: 45);
const Duration _testTimeout = Duration(minutes: 20);

Future<T> _stage<T>(
  String name,
  Future<T> Function() operation, {
  Duration timeout = _operationTimeout,
}) async {
  debugPrint('[SQLCIPHER] INÍCIO: $name');
  try {
    final result = await operation().timeout(
      timeout,
      onTimeout: () => throw TimeoutException(
        'A operação "$name" excedeu ${timeout.inSeconds} segundos.',
      ),
    );
    debugPrint('[SQLCIPHER] CONCLUÍDO: $name');
    return result;
  } catch (error, stackTrace) {
    debugPrint('[SQLCIPHER] FALHA: $name');
    debugPrint('[SQLCIPHER] ERRO: $error');
    debugPrintStack(stackTrace: stackTrace);
    rethrow;
  }
}

Future<void> _deleteIfExists(File file) async {
  if (await file.exists()) await file.delete();
}

Future<void> _deleteDatabaseFiles(List<File> files) async {
  for (final file in files) {
    await _deleteIfExists(file);
    await _deleteIfExists(File('${file.path}-wal'));
    await _deleteIfExists(File('${file.path}-shm'));
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'migrates a real plaintext SQLite database to SQLCipher and recovers a verified staging swap',
    (_) async {
        cipher.Database? activeDatabase;
        String? databasePath;
        File? mainFile;
        File? backupFile;
        File? stagingFile;

        try {
          debugPrint('[SQLCIPHER] Fase 1/7: preparando arquivos temporários');
          final directory = await _stage(
            'Obter diretório de bancos Android',
            () => cipher.getDatabasesPath(),
          );
          databasePath = p.join(directory, 'meu_financeiro.db');
          mainFile = File(databasePath);
          backupFile = File('$databasePath.plaintext-migration-backup');
          stagingFile = File('$databasePath.encrypted-staging');

          await _stage(
            'Limpar arquivos anteriores do teste',
            () => _deleteDatabaseFiles([mainFile!, backupFile!, stagingFile!]),
          );

          debugPrint('[SQLCIPHER] Fase 2/7: criando banco SQLite legado');
          activeDatabase = await _stage(
            'Abrir SQLite legado sem senha',
            () => cipher.openDatabase(databasePath!),
          );
          await _stage(
            'Criar tabela transactions',
            () => activeDatabase!.execute(
              'CREATE TABLE transactions(id INTEGER PRIMARY KEY AUTOINCREMENT,type TEXT NOT NULL,date TEXT NOT NULL,category TEXT NOT NULL,description TEXT NOT NULL,status TEXT NOT NULL,amount REAL NOT NULL,method TEXT,notes TEXT,created_at TEXT)',
            ),
          );
          await _stage(
            'Criar tabela goals',
            () => activeDatabase!.execute(
              'CREATE TABLE goals(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,deadline TEXT,target REAL NOT NULL,saved REAL NOT NULL DEFAULT 0)',
            ),
          );
          await _stage(
            'Criar tabela categories',
            () => activeDatabase!.execute(
              'CREATE TABLE categories(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,type TEXT NOT NULL,UNIQUE(name,type))',
            ),
          );
          await _stage(
            'Criar tabela app_settings',
            () => activeDatabase!.execute(
              'CREATE TABLE app_settings(key TEXT PRIMARY KEY,value TEXT NOT NULL)',
            ),
          );
          await _stage(
            'Inserir transação legada',
            () => activeDatabase!.insert('transactions', {
              'type': 'Entrada',
              'date': '2026-12-24',
              'category': 'Salário',
              'description': 'Registro legado de teste',
              'status': 'Recebido',
              'amount': 1600.0,
            }),
          );
          await _stage(
            'Inserir meta legada',
            () => activeDatabase!.insert('goals', {
              'name': 'Reserva legada',
              'deadline': '2027-12-31',
              'target': 5000.0,
              'saved': 1250.0,
            }),
          );
          await _stage(
            'Inserir categoria legada',
            () => activeDatabase!.insert('categories', {
              'name': 'Salário',
              'type': 'Entrada',
            }),
          );
          await _stage(
            'Inserir saldo inicial legado',
            () => activeDatabase!.insert('app_settings', {
              'key': 'opening_balance',
              'value': '2350.75',
            }),
          );
          await _stage('Fechar banco SQLite legado', () => activeDatabase!.close());
          activeDatabase = null;

          debugPrint('[SQLCIPHER] Fase 3/7: verificando cabeçalho SQLite');
          final plaintextHeader = await _stage(
            'Ler cabeçalho do banco legado',
            () => mainFile!.openRead(0, 16).fold<List<int>>(
              <int>[],
              (all, part) => all..addAll(part),
            ),
          );
          expect(
            String.fromCharCodes(plaintextHeader.take(15)),
            'SQLite format 3',
            reason: 'A fixture precisa ser um SQLite legado sem criptografia.',
          );

          debugPrint('[SQLCIPHER] Fase 4/7: executando migração SQLCipher');
          // Isolate the platform secure-storage channel from database migration.
          // The production key is created only when absent; the test uses a
          // deterministic disposable key in its clean emulator database.
          const secureStorage = FlutterSecureStorage();
          var migrationKey = await _stage(
            'Ler chave SQLCipher no Android Keystore',
            () => secureStorage.read(key: 'bolso_zen_sqlcipher_key_v1'),
          );
          if (migrationKey == null) {
            await _stage(
              'Gravar chave SQLCipher de teste no Android Keystore',
              () => secureStorage.write(
                key: 'bolso_zen_sqlcipher_key_v1',
                value: 'a4f2c9d8176b3e0a5c8d1f4b7e9a2c6d0f3b5e8a1c4d7f9b2e6a0c3d5f8b1e4a',
              ),
            );
          }
          activeDatabase = await _stage(
            'EncryptedDatabase.open — migração de produção',
            () => EncryptedDatabase.open(),
            timeout: const Duration(minutes: 8),
          );
          final transactions = await _stage(
            'Verificar transação migrada',
            () => activeDatabase!.query('transactions'),
          );
          expect(transactions, hasLength(1));
          expect(transactions.single['description'], 'Registro legado de teste');

          final goals = await _stage(
            'Verificar meta migrada',
            () => activeDatabase!.query('goals'),
          );
          expect(goals, hasLength(1));
          expect(goals.single['name'], 'Reserva legada');
          final settings = await _stage(
            'Verificar saldo inicial migrado',
            () => activeDatabase!.query(
              'app_settings',
              where: 'key = ?',
              whereArgs: ['opening_balance'],
            ),
          );
          expect(settings, hasLength(1));
          expect(settings.single['value'], '2350.75');
          expect(
            await backupFile.exists(),
            isFalse,
            reason: 'O backup temporário deve ser removido após a migração verificada.',
          );
          final cipherVersion = await _stage(
            'Consultar versão SQLCipher',
            () => activeDatabase!.rawQuery('PRAGMA cipher_version'),
          );
          expect(cipherVersion, isNotEmpty, reason: 'SQLCipher não informou sua versão.');
          await _stage('Fechar banco migrado', () => activeDatabase!.close());
          activeDatabase = null;

          debugPrint('[SQLCIPHER] Fase 5/7: verificando arquivo criptografado');
          final encryptedHeader = await _stage(
            'Ler cabeçalho do banco criptografado',
            () => mainFile!.openRead(0, 16).fold<List<int>>(
              <int>[],
              (all, part) => all..addAll(part),
            ),
          );
          expect(
            String.fromCharCodes(encryptedHeader.take(15)),
            isNot('SQLite format 3'),
            reason: 'O banco final não pode continuar em texto puro.',
          );

          debugPrint('[SQLCIPHER] Fase 6/7: simulando interrupção da troca');
          await _stage(
            'Copiar banco criptografado para staging',
            () => mainFile!.copy(stagingFile!.path),
          );
          await _stage(
            'Mover banco principal para backup',
            () => mainFile!.rename(backupFile!.path),
          );
          await _stage(
            'Executar recuperação de migração interrompida',
            () => recoverInterruptedMigrationFiles(
              mainFile: mainFile!,
              backupFile: backupFile!,
              stagingFile: stagingFile!,
            ),
          );
          expect(await mainFile.exists(), isTrue);
          expect(
            await stagingFile.exists(),
            isFalse,
            reason: 'O staging não confiável deveria ser descartado.',
          );
          expect(
            await backupFile.exists(),
            isFalse,
            reason: 'O backup deveria ter sido restaurado.',
          );

          debugPrint('[SQLCIPHER] Fase 7/7: reabrindo banco recuperado');
          activeDatabase = await _stage(
            'Reabrir banco SQLCipher recuperado',
            () => EncryptedDatabase.open(),
            timeout: const Duration(minutes: 8),
          );
          final recoveredTransactions = await _stage(
            'Verificar transação após recuperação',
            () => activeDatabase!.query('transactions'),
          );
          expect(recoveredTransactions, hasLength(1));
          expect(
            recoveredTransactions.single['description'],
            'Registro legado de teste',
          );
          final recoveredGoals = await _stage(
            'Verificar meta após recuperação',
            () => activeDatabase!.query('goals'),
          );
          expect(recoveredGoals, hasLength(1));
          expect(recoveredGoals.single['saved'], 1250.0);
          final recoveredSettings = await _stage(
            'Verificar saldo inicial após recuperação',
            () => activeDatabase!.query(
              'app_settings',
              where: 'key = ?',
              whereArgs: ['opening_balance'],
            ),
          );
          expect(recoveredSettings, hasLength(1));
          expect(recoveredSettings.single['value'], '2350.75');
          expect(await backupFile.exists(), isFalse);
          final recoveredIntegrity = await _stage(
            'Verificar integridade SQLite após recuperação',
            () => activeDatabase!.rawQuery('PRAGMA integrity_check'),
          );
          expect(recoveredIntegrity, isNotEmpty);
          expect(
            recoveredIntegrity.every((row) => row.values.every((value) => value == 'ok')),
            isTrue,
          );
          final recoveredCipherVersion = await _stage(
            'Verificar SQLCipher após recuperação',
            () => activeDatabase!.rawQuery('PRAGMA cipher_version'),
          );
          expect(recoveredCipherVersion, isNotEmpty);
          await _stage('Fechar banco recuperado', () => activeDatabase!.close());
          activeDatabase = null;
          debugPrint(
            '[SQLCIPHER] APROVADO: migração, criptografia, integridade e recuperação verificadas.',
          );
        } finally {
          if (activeDatabase != null) {
            try {
              await activeDatabase.close();
            } catch (error) {
              debugPrint('[SQLCIPHER] Aviso ao fechar banco no finally: $error');
            }
          }
          if (mainFile != null && backupFile != null && stagingFile != null) {
            await _stage(
              'Limpeza final dos arquivos de teste',
              () => _deleteDatabaseFiles([mainFile!, backupFile!, stagingFile!]),
            );
          }
        }

    },
    timeout: const Timeout(_testTimeout),
  );
}