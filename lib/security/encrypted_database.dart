import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_sqlcipher/sqflite.dart' as cipher;

/// Restores the known-good plaintext source after an interrupted swap.
/// A staging file is never trusted here: the process may have stopped halfway
/// through copying rows. When the backup exists it is the only verified source;
/// the next open will discard staging and rerun the verified migration.
Future<void> recoverInterruptedMigrationFiles({
  required File mainFile,
  required File backupFile,
  required File stagingFile,
}) async {
  if (await mainFile.exists()) return;
  if (await backupFile.exists()) {
    // The plaintext backup is the only verified source. Restore it and
    // discard the untrusted staging copy so the next open reruns migration.
    await backupFile.rename(mainFile.path);
    if (await stagingFile.exists()) {
      await stagingFile.delete();
    }
    return;
  }
  // A staging file is never a verified recovery source. If both the main
  // database and the known-good plaintext backup are missing, fail closed and
  // preserve staging for diagnosis instead of promoting a possibly partial DB.
  if (await stagingFile.exists()) {
    throw StateError(
      'Migração interrompida sem backup verificado; arquivo staging preservado.',
    );
  }
}

/// Restores a known-good plaintext backup after an encrypted open fails.
/// A partial staging file is never promoted and must be discarded before retry.
Future<void> restoreBackupAndDiscardStaging({
  required File mainFile,
  required File backupFile,
  required File stagingFile,
}) async {
  if (!await backupFile.exists()) {
    throw StateError('Backup de migração verificado não encontrado.');
  }
  if (await mainFile.exists()) {
    await mainFile.delete();
  }
  await backupFile.rename(mainFile.path);
  if (await stagingFile.exists()) {
    await stagingFile.delete();
  }
}

/// Opens SQLCipher and performs a one-time, verified migration of the old
/// plaintext database. The plaintext file is retained until the encrypted
/// copy has been reopened and its row counts verified.
class EncryptedDatabase {
  static const _keyName = 'bolso_zen_sqlcipher_key_v1';
  static const _storage = FlutterSecureStorage();

  static Future<cipher.Database> open() async {
    debugPrint('[SQLCIPHER-TRACE] open: start');
    final directory = await cipher.getDatabasesPath();
    debugPrint('[SQLCIPHER-TRACE] open: database directory ready');
    final path = p.join(directory, 'meu_financeiro.db');
    final plainBackup = '$path.plaintext-migration-backup';
    final stagingPath = '$path.encrypted-staging';

    debugPrint('[SQLCIPHER-TRACE] open: reading secure key');
    var key = await _storage.read(key: _keyName);
    debugPrint('[SQLCIPHER-TRACE] open: secure key read');
    if (key == null) {
      key = List<int>.generate(32, (_) => Random.secure().nextInt(256))
          .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
          .join();
      await _storage.write(key: _keyName, value: key);
      debugPrint('[SQLCIPHER-TRACE] open: secure key created');
    }

    final mainFile = File(path);
    final backupFile = File(plainBackup);
    final stagingFile = File(stagingPath);

    // Recover an interrupted swap before opening the encrypted database.
    debugPrint('[SQLCIPHER-TRACE] open: recovery check start');
    await recoverInterruptedMigrationFiles(
      mainFile: mainFile,
      backupFile: backupFile,
      stagingFile: stagingFile,
    );
    debugPrint('[SQLCIPHER-TRACE] open: recovery check complete');

    debugPrint('[SQLCIPHER-TRACE] open: checking main file');
    if (await mainFile.exists() && await _looksLikePlaintext(mainFile)) {
      debugPrint('[SQLCIPHER-TRACE] open: plaintext detected; migration start');
      if (await stagingFile.exists()) await stagingFile.delete();
      await _migratePlaintext(
        path: path,
        stagingPath: stagingPath,
        key: key,
      );
      debugPrint('[SQLCIPHER-TRACE] open: migration complete');
    } else if (!await mainFile.exists()) {
      await _createEncrypted(path, key);
    }

    late cipher.Database database;
    try {
      debugPrint('[SQLCIPHER-TRACE] open: opening final encrypted database');
      database = await cipher.openDatabase(path, password: key);
      debugPrint('[SQLCIPHER-TRACE] open: final encrypted database opened');
      await _requireSqlCipher(database);
    } catch (_) {
      // If a previous swap was interrupted or the encrypted file is damaged,
      // restore the retained plaintext source and retry the verified migration.
      if (!await backupFile.exists()) rethrow;
      await restoreBackupAndDiscardStaging(
        mainFile: mainFile,
        backupFile: backupFile,
        stagingFile: stagingFile,
      );
      await _migratePlaintext(path: path, stagingPath: stagingPath, key: key);
      database = await cipher.openDatabase(path, password: key);
      await _requireSqlCipher(database);
    }
    debugPrint('[SQLCIPHER-TRACE] open: ensuring default categories');
    await _ensureDefaultCategories(database);
    debugPrint('[SQLCIPHER-TRACE] open: deduplicating categories');
    await _deduplicateCategories(database);
    debugPrint('[SQLCIPHER-TRACE] open: ensuring category uniqueness');
    await _ensureCategoryUniqueness(database);
    debugPrint('[SQLCIPHER-TRACE] open: ensuring performance indexes');
    await _ensurePerformanceIndexes(database);
    debugPrint('[SQLCIPHER-TRACE] open: schema maintenance complete');
    if (await backupFile.exists()) {
      await backupFile.delete();
    }
    debugPrint('[SQLCIPHER-TRACE] open: complete');
    return database;
  }

  static Future<bool> _looksLikePlaintext(File file) async {
    final bytes = await file.openRead(0, 16).fold<List<int>>(
      <int>[],
      (all, part) => all..addAll(part),
    );
    const header = [83, 81, 76, 105, 116, 101, 32, 102, 111, 114, 109, 97, 116, 32, 51, 0];
    return bytes.length == 16 &&
        List<int>.generate(16, (i) => bytes[i]).toString() == header.toString();
  }

  static Future<void> _createEncrypted(String path, String key) async {
    final db = await cipher.openDatabase(
      path,
      password: key,
      version: 2,
      onCreate: (database, version) => _createSchema(database),
    );
    await db.close();
  }

  static Future<void> _requireSqlCipher(cipher.Database database) async {
    final rows = await database.rawQuery('PRAGMA cipher_version');
    final version = rows.isEmpty ? null : rows.first.values.first;
    if (version == null || version.toString().trim().isEmpty) {
      throw StateError('A conexão aberta não confirmou o uso de SQLCipher.');
    }
  }

  static Future<void> _migratePlaintext({
    required String path,
    required String stagingPath,
    required String key,
  }) async {
    debugPrint('[SQLCIPHER-TRACE] migration: opening legacy database');
    // Opening without a key reads the legacy plaintext SQLite file.
    final old = await cipher.openDatabase(path);
    debugPrint('[SQLCIPHER-TRACE] migration: legacy database opened');
    await old.rawQuery('PRAGMA wal_checkpoint(FULL)');
    debugPrint('[SQLCIPHER-TRACE] migration: opening encrypted staging database');
    final staging = await cipher.openDatabase(
      stagingPath,
      password: key,
      version: 2,
      onCreate: (database, version) => _createSchema(database),
    );
    debugPrint('[SQLCIPHER-TRACE] migration: encrypted staging database opened');
    final counts = <String, int>{};
    try {
      debugPrint('[SQLCIPHER-TRACE] migration: copying rows');
      await staging.transaction((transaction) async {
        for (final table in ['transactions', 'goals', 'categories', 'app_settings']) {
          final rows = await old.query(table);
          counts[table] = rows.length;
          for (final row in rows) {
            await transaction.insert(table, row);
          }
        }
      });
      debugPrint('[SQLCIPHER-TRACE] migration: row copy complete');
    } finally {
      await old.close();
      await staging.close();
    }

    debugPrint('[SQLCIPHER-TRACE] migration: reopening staging for verification');
    final verify = await cipher.openDatabase(stagingPath, password: key);
    debugPrint('[SQLCIPHER-TRACE] migration: staging reopened');
    try {
      await _requireSqlCipher(verify);
      for (final entry in counts.entries) {
        final result = await verify.rawQuery('SELECT COUNT(*) AS total FROM ${entry.key}');
        final actual = (result.single['total'] as int?) ?? -1;
        if (actual != entry.value) {
          throw StateError('Falha na migração: contagem divergente em ${entry.key}.');
        }
      }
      final cipherIntegrity = await verify.rawQuery('PRAGMA cipher_integrity_check');
      // SQLCipher returns zero rows when every page HMAC is valid. Each
      // returned row describes an integrity error; an empty result is success.
      if (cipherIntegrity.isNotEmpty) {
        throw StateError(
          'A verificação de integridade SQLCipher encontrou erros: $cipherIntegrity',
        );
      }
      final sqliteIntegrity = await verify.rawQuery('PRAGMA integrity_check');
      if (sqliteIntegrity.isEmpty ||
          sqliteIntegrity.any((row) => row.values.any((value) => value != 'ok'))) {
        throw StateError('A verificação estrutural SQLite falhou.');
      }
    } finally {
      await verify.close();
    }

    debugPrint('[SQLCIPHER-TRACE] migration: verification complete; swapping files');
    final source = File(path);
    final backup = File('$path.plaintext-migration-backup');
    if (await backup.exists()) await backup.delete();
    await source.rename(backup.path);
    try {
      await File(stagingPath).rename(path);
      debugPrint('[SQLCIPHER-TRACE] migration: encrypted file promoted');
      // The caller immediately opens this promoted file with the same key and
      // runs cipher_version before deleting the plaintext backup. Avoid a
      // second expensive SQLCipher open here; it duplicated the caller's check.
      // Backup is deleted only after the caller successfully opens the DB.
    } catch (_) {
      final failed = File(path);
      if (await failed.exists()) await failed.delete();
      if (await backup.exists()) await backup.rename(path);
      rethrow;
    }
  }

  static Future<void> _createSchema(dynamic database) async {
    await database.execute(
      'CREATE TABLE transactions(id INTEGER PRIMARY KEY AUTOINCREMENT,type TEXT NOT NULL,date TEXT NOT NULL,category TEXT NOT NULL,description TEXT NOT NULL,status TEXT NOT NULL,amount REAL NOT NULL,method TEXT,notes TEXT,created_at TEXT)',
    );
    await database.execute(
      'CREATE TABLE goals(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,deadline TEXT,target REAL NOT NULL,saved REAL NOT NULL DEFAULT 0)',
    );
    await database.execute(
      'CREATE TABLE categories(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,type TEXT NOT NULL,UNIQUE(name,type))',
    );
    await database.execute(
      'CREATE TABLE app_settings(key TEXT PRIMARY KEY,value TEXT NOT NULL)',
    );
  }

  /// Merges legacy duplicate categories without losing transaction history.
  /// The oldest category ID is retained and all matching transactions are relinked.
  static Future<void> _deduplicateCategories(cipher.Database database) async {
    await database.transaction((transaction) async {
      final rows = await transaction.query('categories', orderBy: 'id ASC');
      final groups = <String, List<Map<String, Object?>>>{};
      for (final row in rows) {
        final name = (row['name'] as String? ?? '').trim();
        final type = row['type'] as String? ?? '';
        if (name.isEmpty || (type != 'Entrada' && type != 'Saída')) continue;
        final normalized = name.replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
        final key = '${type}::${normalized}';
        groups.putIfAbsent(key, () => <Map<String, Object?>>[]).add(row);
      }

      for (final group in groups.values) {
        final canonical = group.first;
        final canonicalId = canonical['id'];
        final canonicalName = (canonical['name'] as String)
            .trim()
            .replaceAll(RegExp(r'\s+'), ' ');
        final type = canonical['type'] as String;

        for (final duplicate in group.skip(1)) {
          final duplicateName = duplicate['name'] as String;
          await transaction.update(
            'transactions',
            {'category': canonicalName},
            where: 'type = ? AND category = ?',
            whereArgs: [type, duplicateName],
          );
          await transaction.delete(
            'categories',
            where: 'id = ?',
            whereArgs: [duplicate['id']],
          );
        }

        final originalName = canonical['name'] as String;
        if (originalName != canonicalName) {
          await transaction.update(
            'transactions',
            {'category': canonicalName},
            where: 'type = ? AND category = ?',
            whereArgs: [type, originalName],
          );
          await transaction.update(
            'categories',
            {'name': canonicalName},
            where: 'id = ?',
            whereArgs: [canonicalId],
          );
        }
      }
    });
  }

  /// Database-level protection complements the atomic application check.
  static Future<void> _ensureCategoryUniqueness(
    cipher.Database database,
  ) async {
    await database.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_categories_name_type_nocase '
      'ON categories(name COLLATE NOCASE, type)',
    );
  }

  /// Idempotent indexes are applied on every open, including existing installs.
  static Future<void> _ensurePerformanceIndexes(cipher.Database database) async {
    await database.execute(
      'CREATE INDEX IF NOT EXISTS idx_transactions_date_id ON transactions(date DESC, id DESC)',
    );
    await database.execute(
      'CREATE INDEX IF NOT EXISTS idx_transactions_type_status_date ON transactions(type, status, date DESC)',
    );
    await database.execute(
      'CREATE INDEX IF NOT EXISTS idx_transactions_category_type ON transactions(category, type)',
    );
  }

  static Future<void> _ensureDefaultCategories(cipher.Database database) async {
    final countRows = await database.rawQuery('SELECT COUNT(*) AS total FROM categories');
    final count = (countRows.first['total'] as int?) ?? 0;
    if (count > 0) return;
    const defaults = [
      ('Benefício', 'Entrada'), ('Salário', 'Entrada'),
      ('Trabalho / serviço', 'Entrada'), ('Publicidade / divulgação', 'Entrada'),
      ('Parceria', 'Entrada'), ('Venda', 'Entrada'), ('Reembolso', 'Entrada'),
      ('Outras entradas', 'Entrada'), ('Moradia', 'Saída'),
      ('Alimentação', 'Saída'), ('Família', 'Saída'), ('Transporte', 'Saída'),
      ('Saúde', 'Saída'), ('Academia', 'Saída'), ('Assinaturas', 'Saída'),
      ('Lazer', 'Saída'), ('Compras pessoais', 'Saída'),
      ('Educação', 'Saída'), ('Outras despesas', 'Saída'),
    ];
    for (final category in defaults) {
      await database.insert('categories', {'name': category.$1, 'type': category.$2});
    }
  }
}
