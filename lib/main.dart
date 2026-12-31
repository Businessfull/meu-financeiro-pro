import 'dart:async';
import 'dart:ui' show FontFeature;
import 'dart:convert';
import 'dart:math';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sqflite_sqlcipher/sqflite.dart' as cipher;
import 'security/encrypted_database.dart';
import 'security/backup_crypto.dart';
import 'security/pin_security.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

Future<void> initializeBolsoZen() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_BR');
  tzdata.initializeTimeZones();
}

Widget buildBolsoZenApp({bool requirePin = true}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('pt', 'BR')],
      theme: bolsoZenTheme(),
      home: App(requirePin: requirePin),
    );

Future<void> main() async {
  await initializeBolsoZen();
  runApp(buildBolsoZenApp());
}

ThemeData bolsoZenTheme() => ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF9B5CFF),
          brightness: Brightness.dark,
          surface: const Color(0xFF191A2B),
        ).copyWith(
          primary: const Color(0xFF9B5CFF),
          onPrimary: const Color(0xFFFFFFFF),
          secondary: const Color(0xFFC39BFF),
          error: const Color(0xFFFF7882),
          surface: const Color(0xFF191A2B),
          onSurface: const Color(0xFFF0F1F5),
          outline: const Color(0xFF302E46),
        ),
        scaffoldBackgroundColor: const Color(0xFF10111F),
        visualDensity: VisualDensity.standard,
        splashFactory: InkSparkle.splashFactory,
        textTheme: ThemeData.dark().textTheme.apply(
          bodyColor: const Color(0xFFF0F1F5),
          displayColor: const Color(0xFFF0F1F5),
        ).copyWith(
          titleLarge: const TextStyle(color: Color(0xFFF0F1F5), fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -.35),
          titleMedium: const TextStyle(color: Color(0xFFF0F1F5), fontSize: 16, fontWeight: FontWeight.w700),
          bodyMedium: const TextStyle(color: Color(0xFFC6C1D2), fontSize: 14, height: 1.35),
          labelLarge: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        dividerTheme: const DividerThemeData(color: Color(0xFF302E46), thickness: 1, space: 1),
        appBarTheme: const AppBarTheme(backgroundColor: Color(0xFF10111F), foregroundColor: Color(0xFFF0F1F5), centerTitle: false, elevation: 0, scrolledUnderElevation: 0, titleTextStyle: TextStyle(fontFamily: 'Roboto', color: Color(0xFFF0F1F5), fontSize: 20, fontWeight: FontWeight.w800)),
        cardTheme: CardThemeData(
          color: const Color(0xFF191A2B),
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0xFF302E46)),
          ),
        ),
        dialogTheme: DialogThemeData(backgroundColor: const Color(0xFF191A2B), surfaceTintColor: const Color(0xFF191A2B), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)), insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12)),
        floatingActionButtonTheme: FloatingActionButtonThemeData(
          backgroundColor: const Color(0xFF9B5CFF),
          foregroundColor: const Color(0xFFFFFFFF),
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
        ),
        navigationBarTheme: NavigationBarThemeData(
          height: 76,
          elevation: 0,
          backgroundColor: const Color(0xFF191A2B),
          indicatorColor: const Color(0xFF382653),
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
            color: states.contains(WidgetState.selected)
                ? const Color(0xFF9B5CFF) : const Color(0xFF9290A8),
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700 : FontWeight.w500,
          )),
          iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? const Color(0xFF9B5CFF) : const Color(0xFF9290A8),
            size: 23,
          )),
        ),
        inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: const Color(0xFF10111F), labelStyle: const TextStyle(color: Color(0xFFF0F1F5), fontWeight: FontWeight.w600), hintStyle: const TextStyle(color: Color(0xFFB1AEC2), fontSize: 13), contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16), border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFF302E46))), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFF302E46))), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFF9B5CFF), width: 1.4)), errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: red)), focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: red, width: 1.5))),
        textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: const Color(0xFFF0F1F5), textStyle: const TextStyle(fontFamily: 'Roboto', fontWeight: FontWeight.w700), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)))),
        outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: const Color(0xFFF0F1F5), side: const BorderSide(color: Color(0xFF302E46)), textStyle: const TextStyle(fontFamily: 'Roboto', fontWeight: FontWeight.w700), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13))),
        filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(48, 48), backgroundColor: const Color(0xFF9B5CFF), foregroundColor: const Color(0xFFFFFFFF), textStyle: const TextStyle(fontFamily: 'Roboto', fontWeight: FontWeight.w700), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13))),
        iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(minimumSize: const Size(48, 48), tapTargetSize: MaterialTapTargetSize.padded, foregroundColor: const Color(0xFFF0F1F5))),
      );

const navy = Color(0xFFF0F1F5),
    blue = Color(0xFF9B5CFF),
    green = Color(0xFF35D6A0),
    red = Color(0xFFFF7882);
const pageTitleStyle = TextStyle(
  color: Color(0xFFF0F1F5), fontSize: 26, height: 1.12,
  fontWeight: FontWeight.w800, letterSpacing: -0.7,
);
const pageSubtitleStyle = TextStyle(
  color: Color(0xFFB1AEC2), fontSize: 13, height: 1.45,
  fontWeight: FontWeight.w500,
);
const secureStorage = FlutterSecureStorage();
const tabularMoneyFeatures = [FontFeature.tabularFigures()];
const pinHashKey = 'pin_hash_v2';
double pageHorizontalPadding(double width) =>
    width < 360 ? 16 : width < 600 ? 20 : 28;
double dialogContentWidth(double width) => min(width - 48, 520);
final brl = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
DateTime nowBrazil() => tz.TZDateTime.now(tz.getLocation('America/Sao_Paulo'));
String formatBrazilTimestamp(String value) => DateFormat('dd/MM/yyyy HH:mm').format(tz.TZDateTime.from(DateTime.parse(value), tz.getLocation('America/Sao_Paulo')));
String day(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

double parseOpeningBalanceValue(Object? raw) {
  final parsed = raw is num
      ? raw.toDouble()
      : raw is String
          ? double.tryParse(raw)
          : null;
  if (parsed == null || !parsed.isFinite || parsed < 0) {
    throw const FormatException('O saldo inicial armazenado é inválido.');
  }
  return parsed;
}

String backupFileName(DateTime date) =>
    'bolso-zen-backup-${DateFormat('yyyyMMdd-HHmmss-SSS').format(date)}.bzen';
String monthKey(DateTime d) => DateFormat('yyyy-MM').format(d);
bool isValidIsoDate(String value) { final parsed = DateTime.tryParse(value); return parsed != null && day(parsed) == value; }
String? parseDateInputToIso(String value) {
  final input = value.trim();
  if (input.isEmpty) return '';
  final match = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(input);
  if (match != null) {
    final iso = '${match.group(3)}-${match.group(2)}-${match.group(1)}';
    final parsed = DateTime.tryParse(iso);
    return parsed != null && day(parsed) == iso ? iso : null;
  }
  return isValidIsoDate(input) ? input : null;
}
String dateInputText(String value) {
  final iso = parseDateInputToIso(value);
  if (iso == null || iso.isEmpty) return value;
  final parts = iso.split('-');
  return '${parts[2]}/${parts[1]}/${parts[0]}';
}
bool isValidPin(String value) => RegExp(r'^\d{6}$').hasMatch(value);
bool canAddToGoal({required double target, required double saved, required double amount}) => target > 0 && saved >= 0 && amount > 0 && amount <= (target - saved) + 0.000001;
double calculateCurrentBalance(double openingBalance, Iterable<Tx> transactions) {
  final received = transactions.where((tx) => tx.type == 'Entrada' && tx.status == 'Recebido').fold<double>(0, (total, tx) => total + tx.amount);
  final paid = transactions.where((tx) => tx.type == 'Saída' && tx.status == 'Pago').fold<double>(0, (total, tx) => total + tx.amount);
  return openingBalance + received - paid;
}

/// Stable identity for a category, independent of accidental spaces or casing.
String categoryIdentityKey(String type, String name) =>
    '${type.trim()}::${name.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase()}';
String moneyInputText(num value) => NumberFormat('#,##0.00', 'pt_BR').format(value);

class BrazilianMoneyInputFormatter extends TextInputFormatter {
  const BrazilianMoneyInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final safeOffset = newValue.selection.extentOffset
        .clamp(0, newValue.text.length)
        .toInt();
    final beforeCursor = newValue.text.substring(0, safeOffset);
    final digitsBeforeCursor = RegExp(r'\d').allMatches(beforeCursor).length;
    final commaBeforeCursor = beforeCursor.contains(',');
    final raw = newValue.text.replaceAll(RegExp(r'[^0-9,]'), '');
    if (raw.isEmpty) return const TextEditingValue(text: '');

    final comma = raw.indexOf(',');
    final hasDecimal = comma >= 0;
    final wholeRaw = hasDecimal ? raw.substring(0, comma) : raw;
    final fractionRaw = hasDecimal
        ? raw.substring(comma + 1).replaceAll(',', '')
        : '';
    final wholeDigits = wholeRaw.isEmpty ? '0' : wholeRaw;
    final whole = NumberFormat('#,##0', 'pt_BR')
        .format(int.tryParse(wholeDigits) ?? 0);
    final fraction = fractionRaw.substring(0, min(2, fractionRaw.length));
    final formatted = hasDecimal ? '$whole,$fraction' : whole;

    // Keep the caret beside the same digit while grouping separators appear.
    var caret = 0;
    if (commaBeforeCursor && hasDecimal) {
      final decimalIndex = formatted.indexOf(',');
      final fractionDigitsBeforeCursor = RegExp(r'\d')
          .allMatches(beforeCursor.substring(beforeCursor.indexOf(',') + 1))
          .length;
      caret = decimalIndex + 1 + fractionDigitsBeforeCursor;
    } else {
      var seenDigits = 0;
      while (caret < formatted.length && seenDigits < digitsBeforeCursor) {
        if (RegExp(r'\d').hasMatch(formatted[caret])) seenDigits++;
        caret++;
      }
    }
    if (digitsBeforeCursor == 0 && safeOffset == 0) caret = 0;
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: caret),
    );
  }
}


double? parseMoney(String value) {
  final input = value.trim().replaceAll('R\$', '').replaceAll(RegExp(r'\s+'), '');
  if (input.isEmpty) return null;

  late final String normalized;
  if (input.contains(',')) {
    final validBrazilian = RegExp(r'^(?:\d+|\d{1,3}(?:\.\d{3})+),\d{1,2}$');
    if (!validBrazilian.hasMatch(input)) return null;
    normalized = input.replaceAll('.', '').replaceAll(',', '.');
  } else if (input.contains('.')) {
    final thousands = RegExp(r'^\d{1,3}(?:\.\d{3})+$');
    final decimal = RegExp(r'^\d+\.\d{1,2}$');
    if (thousands.hasMatch(input)) {
      normalized = input.replaceAll('.', '');
    } else if (decimal.hasMatch(input)) {
      normalized = input;
    } else {
      return null;
    }
  } else {
    if (!RegExp(r'^\d+$').hasMatch(input)) return null;
    normalized = input;
  }

  final parsed = double.tryParse(normalized);
  return parsed != null && parsed.isFinite ? parsed : null;
}
class TxDialogResult {
  final Tx transaction;
  final bool addAnother;
  const TxDialogResult(this.transaction, {this.addAnother = false});
}

class Tx {
  int? id; String type, date, category, description, status, method, notes; String? createdAt;
  double amount;
  Tx({this.id, required this.type, required this.date, required this.category, required this.description, required this.status, required this.amount, this.method='', this.notes='', this.createdAt});
  Map<String,Object?> toMap()=>{'id':id,'type':type,'date':date,'category':category,'description':description,'status':status,'amount':amount,'method':method,'notes':notes,'created_at':createdAt};
  factory Tx.fromMap(Map<String,Object?> m)=>Tx(id:m['id'] as int?,type:m['type'] as String,date:m['date'] as String,category:m['category'] as String,description:m['description'] as String,status:m['status'] as String,amount:(m['amount'] as num).toDouble(),method:(m['method']??'') as String,notes:(m['notes']??'') as String,createdAt:m['created_at'] as String?);
}
class MerchantVisual {
  final Color color;
  final IconData icon;
  final String? mark;
  const MerchantVisual(this.color, this.icon, [this.mark]);
}

MerchantVisual merchantIdentity(String description, String category) {
  final value = '$description $category'.toLowerCase();
  if (value.contains('mcdonald') || value.contains('mc donald') || value.contains('méqui') || value.contains('mequi')) return const MerchantVisual(Color(0xFFFFC72C), Icons.fastfood_rounded, 'M');
  if (value.contains('burger king') || value.contains('burgerking')) return const MerchantVisual(Color(0xFFD62300), Icons.lunch_dining_rounded, 'BK');
  if (value.contains('kfc')) return const MerchantVisual(Color(0xFFE4002B), Icons.restaurant_rounded, 'KFC');
  if (value.contains('subway')) return const MerchantVisual(Color(0xFF008C45), Icons.lunch_dining_rounded, 'S');
  if (value.contains('drogasil')) return const MerchantVisual(Color(0xFFE31837), Icons.local_pharmacy_rounded, 'D');
  if (value.contains('droga raia') || value.contains('drogaraia')) return const MerchantVisual(Color(0xFF008A4B), Icons.local_pharmacy_rounded, 'DR');
  if (value.contains('pacheco')) return const MerchantVisual(Color(0xFFE31837), Icons.local_pharmacy_rounded, 'P');
  if (value.contains('venancio')) return const MerchantVisual(Color(0xFF008A65), Icons.local_pharmacy_rounded, 'V');
  if (value.contains('smart fit') || value.contains('smartfit')) return const MerchantVisual(Color(0xFFB6D900), Icons.fitness_center_rounded, 'SF');
  if (value.contains('bodytech')) return const MerchantVisual(Color(0xFF164B8C), Icons.fitness_center_rounded, 'BT');
  if (value.contains('selfit')) return const MerchantVisual(Color(0xFF1688D4), Icons.fitness_center_rounded, 'S');
  if (value.contains('netflix')) return const MerchantVisual(Color(0xFFE50914), Icons.play_arrow_rounded, 'N');
  if (value.contains('spotify')) return const MerchantVisual(Color(0xFF1DB954), Icons.music_note_rounded, 'S');
  if (value.contains('starbucks')) return const MerchantVisual(Color(0xFF00704A), Icons.coffee_rounded, 'S');
  if (value.contains('walmart')) return const MerchantVisual(Color(0xFF0071CE), Icons.storefront_rounded, 'W');
  if (value.contains('amazon')) return const MerchantVisual(Color(0xFFFF9900), Icons.shopping_bag_rounded, 'a');
  if (value.contains('mercado livre') || value.contains('mercadolivre')) return const MerchantVisual(Color(0xFFFFD600), Icons.storefront_rounded, 'ML');
  if (value.contains('ifood')) return const MerchantVisual(Color(0xFFEA1D2C), Icons.restaurant_rounded, 'i');
  if (value.contains('uber eats')) return const MerchantVisual(Color(0xFF06C167), Icons.delivery_dining_rounded, 'UE');
  if (value.contains('uber')) return const MerchantVisual(Color(0xFFEEEEF2), Icons.directions_car_rounded, 'U');
  if (value.contains('apple')) return const MerchantVisual(Color(0xFFE5E5EA), Icons.apple_rounded, 'A');
  if (value.contains('google')) return const MerchantVisual(Color(0xFF4285F4), Icons.language_rounded, 'G');
  if (value.contains('youtube')) return const MerchantVisual(Color(0xFFFF0033), Icons.play_arrow_rounded, '▶');
  if (value.contains('disney')) return const MerchantVisual(Color(0xFF4D9FFF), Icons.movie_rounded, 'D+');
  if (value.contains('shopping') || value.contains('shopping mall') || value.contains('loja')) return const MerchantVisual(Color(0xFFB69AFF), Icons.shopping_bag_rounded);
  if (value.contains('academia') || value.contains('musculação') || value.contains('musculacao')) return const MerchantVisual(Color(0xFFB6D900), Icons.fitness_center_rounded);
  if (value.contains('farmácia') || value.contains('farmacia')) return const MerchantVisual(Color(0xFF35D6A0), Icons.local_pharmacy_rounded);
  if (value.contains('mercado') || value.contains('supermercado')) return const MerchantVisual(Color(0xFFFFB547), Icons.shopping_cart_rounded);
  if (value.contains('transporte') || value.contains('combustível') || value.contains('combustivel')) return const MerchantVisual(Color(0xFF62B5FF), Icons.directions_car_filled_rounded);
  if (value.contains('moradia') || value.contains('aluguel')) return const MerchantVisual(Color(0xFFB69AFF), Icons.home_rounded);
  if (value.contains('salário') || value.contains('salario')) return const MerchantVisual(Color(0xFF35D6A0), Icons.account_balance_wallet_rounded);
  if (value.contains('alimentação') || value.contains('alimentacao')) return const MerchantVisual(Color(0xFFFFB547), Icons.restaurant_rounded);
  return MerchantVisual(
    value.contains('entrada') ? const Color(0xFF35D6A0) : const Color(0xFF9B5CFF),
    value.contains('entrada') ? Icons.south_west_rounded : Icons.receipt_long_rounded,
  );
}

class Goal {
  int? id; String name, deadline; double target, saved;
  Goal({this.id,required this.name,required this.deadline,required this.target,required this.saved});
    Map<String,Object?> toMap()=>{'id':id,'name':name,'deadline':deadline,'target':target,'saved':saved};
  factory Goal.fromMap(Map<String,Object?> m)=>Goal(id:m['id'] as int?,name:m['name'] as String,deadline:m['deadline'] as String,target:(m['target'] as num).toDouble(),saved:(m['saved'] as num).toDouble());
}
abstract interface class FinanceRepository {
  Future<List<Tx>> loadTransactions();
  Future<List<Goal>> loadGoals();
  Future<double> loadOpeningBalance();
}

class Store implements FinanceRepository {
  Store._();
  static final Store instance = Store._();
  @override Future<List<Tx>> loadTransactions() => txs();
  @override Future<List<Goal>> loadGoals() => goals();
  @override Future<double> loadOpeningBalance() => openingBalance();
  static cipher.Database? _db;
  static Future<cipher.Database>? _dbOpening;
  static Future<cipher.Database> get db {
    if (_db != null) return Future.value(_db!);
    final pending = _dbOpening;
    if (pending != null) return pending;
    final opening = EncryptedDatabase.open();
    _dbOpening = opening;
    return opening.then((database) {
      _db = database;
      _dbOpening = null;
      return database;
    }, onError: (Object error, StackTrace stackTrace) {
      _dbOpening = null;
      Error.throwWithStackTrace(error, stackTrace);
    });
  }
  static const openingBalanceKey = 'opening_balance';
  static Future<double> openingBalance() async {
    final database = await db;
    final stored = await database.query(
      'app_settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [openingBalanceKey],
      limit: 1,
    );
    if (stored.isNotEmpty) {
      // Validate before removing any legacy copy; never silently turn a
      // malformed financial value into zero.
      final value = parseOpeningBalanceValue(stored.first['value']);
      await (await SharedPreferences.getInstance()).remove(openingBalanceKey);
      return value;
    }
    // Migrate the legacy plaintext preference into the encrypted SQLCipher DB.
    final preferences = await SharedPreferences.getInstance();
    final legacyValue = parseOpeningBalanceValue(
      preferences.getDouble(openingBalanceKey) ?? 0,
    );
    await database.rawInsert(
      'INSERT OR REPLACE INTO app_settings(key, value) VALUES (?, ?)',
      [openingBalanceKey, legacyValue.toString()],
    );
    await preferences.remove(openingBalanceKey);
    return legacyValue;
  }
  static Future<void> setOpeningBalance(double value) async {
    if (!value.isFinite || value < 0) throw ArgumentError.value(value, 'value', 'O saldo inicial deve ser válido e não negativo.');
    await (await db).rawInsert(
      'INSERT OR REPLACE INTO app_settings(key, value) VALUES (?, ?)',
      [openingBalanceKey, value.toString()],
    );
    await (await SharedPreferences.getInstance()).remove(openingBalanceKey);
  }
  static Future<List<Tx>> txs() async => (await (await db).query('transactions',orderBy:'date DESC,id DESC')).map(Tx.fromMap).toList();
  static Future<List<Goal>> goals() async => (await (await db).query('goals',orderBy:'id DESC')).map(Goal.fromMap).toList();
  static Future<void> saveTx(Tx t) async {final d=await db;if(t.id==null){t.createdAt=nowBrazil().toIso8601String();t.id=await d.insert('transactions',t.toMap());}else{await d.update('transactions',t.toMap(),where:'id=?',whereArgs:[t.id]);}}
  static Future<void> deleteTx(int id) async { await (await db).delete('transactions',where:'id=?',whereArgs:[id]); }
  static Future<void> saveGoal(Goal g) async {final d=await db;if(g.id==null){g.id=await d.insert('goals',g.toMap());}else{await d.update('goals',g.toMap(),where:'id=?',whereArgs:[g.id]);}}
  static Future<void> deleteGoal(int id) async { await (await db).delete('goals',where:'id=?',whereArgs:[id]); }
  static Future<bool> addCategory(String name, String type) async {
    final normalizedName = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (normalizedName.isEmpty || (type != 'Entrada' && type != 'Saída')) {
      return false;
    }
    final database = await db;
    // Keep the duplicate check and insert atomic so two rapid taps cannot race.
    return database.transaction<bool>((transaction) async {
      final existing = await transaction.query(
        'categories',
        columns: ['name'],
        where: 'type = ?',
        whereArgs: [type],
      );
      final key = categoryIdentityKey(type, normalizedName);
      final alreadyExists = existing.any(
        (row) => categoryIdentityKey(type, row['name'] as String) == key,
      );
      if (alreadyExists) return false;
      await transaction.insert('categories', {
        'name': normalizedName,
        'type': type,
      });
      return true;
    });
  }
  static Future<List<String>> categories(String t) async => (await (await db).query('categories',columns:['name'],where:'type=?',whereArgs:[t],orderBy:'name')).map((e)=>e['name'] as String).toList();
  static Future<Map<String,dynamic>> backup() async {final d=await db;return {'format':'meu-financeiro-backup-v1','createdAt':nowBrazil().toIso8601String(),'initialBalance':await openingBalance(),'transactions':await d.query('transactions'),'goals':await d.query('goals'),'categories':await d.query('categories')};}
  static Future<void> restore(Map<String,dynamic> data) async {
    if (data['format'] != 'meu-financeiro-backup-v1') {
      throw Exception('Arquivo de backup não reconhecido.');
    }

    final initialBalance = data['initialBalance'] ?? 0;
    if (initialBalance is! num || !initialBalance.isFinite || initialBalance < 0) {
      throw Exception('Saldo inicial inválido no backup.');
    }

    const tables = ['transactions', 'goals', 'categories'];
    for (final table in tables) {
      if (data[table] is! List) {
        throw Exception('Backup incompleto: $table.');
      }
    }

    Map<String, Object?> normalizeRow(
      dynamic raw,
      String table,
      Set<String> allowed,
      Set<String> required,
      Set<int> ids,
    ) {
      if (raw is! Map) throw Exception('Registro inválido em $table.');
      final row = Map<String, Object?>.from(raw);
      if (row.keys.any((key) => !allowed.contains(key))) {
        throw Exception('O backup contém campos desconhecidos em $table.');
      }
      for (final key in required) {
        if (!row.containsKey(key) || row[key] == null) {
          throw Exception('Campo obrigatório ausente em $table: $key.');
        }
      }
      final id = row['id'];
      if (id != null) {
        if (id is! int || id <= 0 || !ids.add(id)) {
          throw Exception('Identificador inválido ou repetido em $table.');
        }
      }
      return row;
    }

    final transactionIds = <int>{};
    final goalIds = <int>{};
    final categoryIds = <int>{};
    final transactions = <Map<String, Object?>>[];
    final goals = <Map<String, Object?>>[];
    final categories = <Map<String, Object?>>[];

    for (final raw in data['transactions'] as List) {
      final row = normalizeRow(
        raw, 'transactions',
        {'id', 'type', 'date', 'category', 'description', 'status', 'amount', 'method', 'notes', 'created_at'},
        {'type', 'date', 'category', 'description', 'status', 'amount'},
        transactionIds,
      );
      if (row['type'] != 'Entrada' && row['type'] != 'Saída') {
        throw Exception('Tipo de lançamento inválido no backup.');
      }
      final allowedStatuses = row['type'] == 'Entrada'
          ? const {'Recebido', 'Pendente'}
          : const {'Pago', 'Pendente'};
      if (!allowedStatuses.contains(row['status'])) {
        throw Exception('Situação incompatível com o tipo de lançamento.');
      }
      if (row['date'] is! String || !isValidIsoDate(row['date'] as String)) {
        throw Exception('Data inválida em um lançamento do backup.');
      }
      for (final key in ['category', 'description', 'status']) {
        if (row[key] is! String) throw Exception('Campo inválido em lançamento: $key.');
      }
      final amount = row['amount'];
      if (amount is! num || !amount.isFinite || amount <= 0) {
        throw Exception('Valor inválido em um lançamento do backup.');
      }
      for (final key in ['method', 'notes', 'created_at']) {
        if (row[key] != null && row[key] is! String) {
          throw Exception('Campo inválido em lançamento: $key.');
        }
      }
      final createdAt = row['created_at'];
      if (createdAt != null && DateTime.tryParse(createdAt as String) == null) {
        throw Exception('Data de criação inválida em um lançamento do backup.');
      }
      transactions.add(row);
    }

    for (final raw in data['goals'] as List) {
      final row = normalizeRow(
        raw, 'goals',
        {'id', 'name', 'deadline', 'target', 'saved'},
        {'name', 'deadline', 'target', 'saved'},
        goalIds,
      );
      if (row['name'] is! String || (row['name'] as String).trim().isEmpty ||
          row['deadline'] is! String) {
        throw Exception('Dados inválidos em uma meta do backup.');
      }
      final deadline = (row['deadline'] as String).trim();
      if (deadline.isNotEmpty && !isValidIsoDate(deadline)) {
        throw Exception('Prazo inválido em uma meta do backup.');
      }
      final target = row['target'];
      final saved = row['saved'];
      if (target is! num || !target.isFinite || target <= 0 ||
          saved is! num || !saved.isFinite || saved < 0 || saved > target) {
        throw Exception('Valores inválidos em uma meta do backup.');
      }
      goals.add(row);
    }

    final categoryKeys = <String>{};
    for (final raw in data['categories'] as List) {
      final row = normalizeRow(
        raw, 'categories',
        {'id', 'name', 'type'},
        {'name', 'type'},
        categoryIds,
      );
      final name = row['name'];
      final type = row['type'];
      if (name is! String || name.trim().isEmpty ||
          (type != 'Entrada' && type != 'Saída')) {
        throw Exception('Categoria inválida no backup.');
      }
      if (!categoryKeys.add(categoryIdentityKey(type.toString(), name))) {
        throw Exception('O backup contém categorias repetidas.');
      }
      categories.add(row);
    }

    final availableCategories = categories
        .map((row) => categoryIdentityKey(row['type'] as String, row['name'] as String))
        .toSet();
    for (final row in transactions) {
      final key = categoryIdentityKey(row['type'] as String, row['category'] as String);
      if (!availableCategories.contains(key)) {
        throw Exception('Um lançamento usa uma categoria ausente no backup.');
      }
    }

    final d = await db;
    // Ensure any legacy plaintext preference is migrated before the atomic restore.
    await openingBalance();
    await d.transaction((txn) async {
      for (final table in tables) {
        await txn.delete(table);
      }
      for (final row in transactions) {
        await txn.insert('transactions', row);
      }
      for (final row in goals) {
        await txn.insert('goals', row);
      }
      for (final row in categories) {
        await txn.insert('categories', row);
      }
      await txn.rawInsert(
        'INSERT OR REPLACE INTO app_settings(key, value) VALUES (?, ?)',
        [openingBalanceKey, initialBalance.toDouble().toString()],
      );
    });
  }
}
class PageHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget? trailing;

  const PageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Expanded(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: pageTitleStyle),
          const SizedBox(height: 5),
          Text(subtitle, style: pageSubtitleStyle),
        ],
      )),
      if (trailing != null) ...[const SizedBox(width: 12), trailing!],
    ],
  );
}

class App extends StatefulWidget {
  final FinanceRepository repository;
  final bool requirePin;
  final DateTime? initialDate;
  final DateTime Function()? clock;
  App({super.key, FinanceRepository? repository, this.requirePin=true, this.initialDate, this.clock}) : repository=repository ?? Store.instance;
  @override State<App> createState()=>_AppState();
}
class _AppState extends State<App> {
 int tab=0; late DateTime selected; List<Tx> txs=[];List<Goal> goals=[];double openingBalance=0;bool loading=true,locked=true;String query='';String? loadError;
 double get currentBalance => calculateCurrentBalance(openingBalance, txs);
 @override void initState(){super.initState();selected=widget.initialDate ?? nowBrazil();_load();if(widget.requirePin){_checkPin();}else{locked=false;}}
 Future<void> _checkPin() async {
   final secureHash = await secureStorage.read(key: pinHashKey);
   final prefs = await SharedPreferences.getInstance();
   final legacyHash = prefs.getString('pin_hash');
   if (secureHash == null && legacyHash != null) {
     await secureStorage.write(key: pinHashKey, value: legacyHash);
     await prefs.remove('pin_hash');
   }
   if (mounted) setState(() => locked = (secureHash ?? legacyHash) != null);
 }
 Future<void> _load() async {
   if (mounted) setState(() { loading = true; loadError = null; });
   try {
     final loadedTxs = await widget.repository.loadTransactions();
     final loadedGoals = await widget.repository.loadGoals();
     final loadedOpeningBalance = await widget.repository.loadOpeningBalance();
     if (!mounted) return;
     setState(() {
       txs = loadedTxs;
       goals = loadedGoals;
       openingBalance = loadedOpeningBalance;
       loading = false;
       loadError = null;
     });
   } catch (error, stackTrace) {
     debugPrint('Falha ao carregar dados financeiros: $error');
     debugPrintStack(stackTrace: stackTrace);
     if (!mounted) return;
     setState(() {
       loading = false;
       loadError = 'Não foi possível carregar seus dados. Tente novamente.';
     });
   }
 }
 Future<void> refresh() async {await _load();}
 List<Tx> get monthTx=>txs.where((t)=>t.date.startsWith(monthKey(selected))).toList();
 double sum(Iterable<Tx> list,String type,{String? status})=>list.where((t)=>t.type==type&&(status==null||t.status==status)).fold<double>(0.0,(a,b)=>a+b.amount);
 Future<void> deleteTransaction(Tx transaction) async {
   final title = transaction.description.trim().isEmpty
       ? transaction.category
       : transaction.description;
   final confirmed = await showDialog<bool>(
     context: context,
     builder: (dialogContext) => AlertDialog(
       title: const Text('Excluir lançamento?'),
       content: Text('O lançamento "$title" será removido permanentemente deste aparelho.'),
       actions: [
         TextButton(
           onPressed: () => Navigator.pop(dialogContext, false),
           child: const Text('Cancelar'),
         ),
         FilledButton(
           style: FilledButton.styleFrom(backgroundColor: red),
           onPressed: () => Navigator.pop(dialogContext, true),
           child: const Text('Excluir'),
         ),
       ],
     ),
   );
   if (confirmed != true || !mounted) return;
   try {
     if (transaction.id == null) {
       msg(context, 'Não foi possível identificar este lançamento.');
       return;
     }
     await Store.deleteTx(transaction.id!);
     await refresh();
     if (mounted) msg(context, 'Lançamento excluído.');
   } catch (error, stackTrace) {
     debugPrint('Falha ao excluir lançamento: $error');
     debugPrintStack(stackTrace: stackTrace);
     if (mounted) msg(context, 'Não foi possível excluir o lançamento. Tente novamente.');
   }
 }

 Future<void> addTx([Tx? old]) async {
   var current = old;
   var continueAdding = true;
   while (continueAdding && mounted) {
     try {
       final result = await showDialog<TxDialogResult>(context: context, builder: (_) => TxDialog(old: current));
       if (result == null) return;
       await Store.saveTx(result.transaction);
       if (mounted) await refresh();
       continueAdding = result.addAnother && current == null;
       current = null;
     } catch (error, stackTrace) {
       debugPrint('Falha ao salvar lançamento: $error');
       debugPrintStack(stackTrace: stackTrace);
       if (mounted) {
         msg(context, 'Não foi possível salvar o lançamento. Tente novamente.');
         await refresh();
       }
       return;
     }
   }
 }

 Future<void> addGoal([Goal? old]) async {
   try {
     final result = await showDialog<Goal>(
       context: context,
       builder: (_) => GoalDialog(old: old),
     );
     if (result != null) await Store.saveGoal(result);
     if (mounted) await refresh();
   } catch (error, stackTrace) {
     debugPrint('Falha ao salvar meta: $error');
     debugPrintStack(stackTrace: stackTrace);
     if (mounted) {
       msg(context, 'Não foi possível salvar a meta. Tente novamente.');
       await refresh();
     }
   }
 }
 Future<void> editOpeningBalance() async {
   final controller = TextEditingController(text: moneyInputText(currentBalance));
   String? error;
   final value = await showDialog<double>(
     context: context,
     builder: (dialogContext) => StatefulBuilder(
       builder: (dialogContext, setDialogState) => AlertDialog(
         title: const Text('Atualizar saldo disponível'),
         content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
           const Text('Informe quanto dinheiro existe de fato na conta agora. Os lançamentos futuros serão somados ou descontados desse saldo.'),
           const SizedBox(height: 14),
           TextField(controller: controller, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: const [BrazilianMoneyInputFormatter()], onTap: () { controller.selection = TextSelection(baseOffset: 0, extentOffset: controller.text.length); }, decoration: InputDecoration(labelText: 'Saldo atual (R\$)', hintText: '0,00', errorText: error))
         ]),
         actions: [
           TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancelar')),
           FilledButton(onPressed: () {
             final parsed = parseMoney(controller.text);
             if (parsed == null || parsed < 0) { setDialogState(() => error = 'Informe um valor válido.'); return; }
             Navigator.pop(dialogContext, parsed);
           }, child: const Text('Salvar saldo')),
         ],
       ),
     ),
   );
   controller.dispose();
   if (value == null || !mounted) return;
   try {
     final received = sum(txs, 'Entrada', status: 'Recebido');
     final paid = sum(txs, 'Saída', status: 'Pago');
     final newOpeningBalance = value - received + paid;
     await Store.setOpeningBalance(newOpeningBalance);
     if (!mounted) return;
     setState(() => openingBalance = newOpeningBalance);
     msg(context, 'Saldo disponível atualizado.');
   } catch (error, stackTrace) {
     debugPrint('Falha ao atualizar saldo disponível: $error');
     debugPrintStack(stackTrace: stackTrace);
     if (mounted) msg(context, 'Não foi possível atualizar o saldo.');
   }
 }
 Future<String?> _askBackupPassword({required bool confirm}) async {
   final password = TextEditingController();
   final repeated = TextEditingController();
   String? error;
   final result = await showDialog<String>(
     context: context,
     barrierDismissible: false,
     builder: (dialogContext) => StatefulBuilder(
       builder: (dialogContext, setDialogState) => AlertDialog(
         title: Text(confirm ? 'Proteger backup' : 'Abrir backup protegido'),
         content: Column(mainAxisSize: MainAxisSize.min, children: [
           const Text('Use uma senha com pelo menos 12 caracteres. Guarde-a: sem ela não será possível recuperar o backup em outro aparelho.'),
           const SizedBox(height: 12),
           TextField(controller: password, obscureText: true, decoration: const InputDecoration(labelText: 'Senha do backup')),
           if (confirm) ...[
             const SizedBox(height: 10),
             TextField(controller: repeated, obscureText: true, decoration: const InputDecoration(labelText: 'Repita a senha')),
           ],
           if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: const TextStyle(color: red))),
         ]),
         actions: [
           TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancelar')),
           FilledButton(onPressed: () {
             if (password.text.length < 12) {
               setDialogState(() => error = 'A senha precisa ter pelo menos 12 caracteres.');
               return;
             }
             if (confirm && password.text != repeated.text) {
               setDialogState(() => error = 'As senhas não coincidem.');
               return;
             }
             Navigator.pop(dialogContext, password.text);
           }, child: Text(confirm ? 'Criptografar' : 'Descriptografar')),
         ],
       ),
     ),
   );
   password.dispose();
   repeated.dispose();
   return result;
 }

 Future<void> backup() async {
   try {
     final password = await _askBackupPassword(confirm: true);
     if (password == null || !mounted) return;
     final data = await Store.backup();
     final encrypted = await BackupCrypto.encrypt(data, password);
     final dir = await getApplicationDocumentsDirectory();
     final file = File('${dir.path}/${backupFileName(nowBrazil())}');
     await file.writeAsString(jsonEncode(encrypted), flush: true);
     if (!mounted) return;
     await Share.shareXFiles([XFile(file.path)], text: 'Backup criptografado do Bolso Zen');
     if (mounted) msg(context, 'Backup criptografado criado. Guarde a senha em local seguro.');
   } catch (error, stackTrace) {
     debugPrint('Falha ao criar backup criptografado: $error\\n$stackTrace');
     if (mounted) msg(context, 'Não foi possível criar o backup criptografado.');
   }
 }

 Future<void> restore() async {
   try {
     final pick = await FilePicker.platform.pickFiles(
       type: FileType.custom,
       allowedExtensions: ['bzen', 'json'],
       withData: true,
     );
     if (pick == null || !mounted) return;
     final bytes = pick.files.single.bytes;
     if (bytes == null) throw Exception('Não foi possível ler o arquivo selecionado.');
     final decoded = jsonDecode(utf8.decode(bytes));
     if (decoded is! Map<String, dynamic>) throw Exception('Formato inválido.');
     Map<String, dynamic> data;
     if (decoded['format'] == BackupCrypto.format) {
       final password = await _askBackupPassword(confirm: false);
       if (password == null || !mounted) return;
       data = await BackupCrypto.decrypt(decoded, password);
     } else if (decoded['format'] == 'meu-financeiro-backup-v1') {
       final acceptLegacy = await showDialog<bool>(
         context: context,
         builder: (dialogContext) => AlertDialog(
           title: const Text('Backup antigo sem criptografia'),
           content: const Text('Este arquivo contém dados financeiros em texto legível. Ele será importado, mas novos backups serão sempre criptografados. Deseja continuar?'),
           actions: [
             TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
             FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Importar')),
           ],
         ),
       );
       if (acceptLegacy != true || !mounted) return;
       data = decoded;
     } else {
       throw Exception('Arquivo de backup não reconhecido.');
     }
     if (!context.mounted) return;
     final confirm = await showDialog<bool>(
       context: context,
       builder: (dialogContext) => AlertDialog(
         title: const Text('Restaurar backup?'),
         content: const Text('Os dados atuais serão substituídos pelos dados do arquivo. Faça um backup antes de continuar.'),
         actions: [
           TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
           FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Restaurar')),
         ],
       ),
     );
     if (confirm != true || !mounted) return;
     await Store.restore(data);
     await refresh();
     if (mounted) msg(context, 'Backup restaurado com sucesso.');
   } catch (error, stackTrace) {
     debugPrint('Falha ao restaurar backup: $error\\n$stackTrace');
     if (mounted) msg(context, 'Não foi possível restaurar o backup. Confira a senha e a integridade do arquivo.');
   }
 }
 @override
  Widget build(BuildContext context) {
    if (locked) {
      return PinGate(onUnlock: () => setState(() => locked = false));
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Bolso Zen',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            onPressed: backup,
            icon: const Icon(Icons.backup_outlined),
            tooltip: 'Backup',
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : loadError != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.cloud_off_outlined, size: 42, color: red),
                        const SizedBox(height: 12),
                        Text(loadError!, textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: refresh,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Tentar novamente'),
                        ),
                      ],
                    ),
                  ),
                )
              : IndexedStack(
              index: tab,
              children: [
                dashboard(),
                transactions(),
                goalsPage(),
                insights(),
                settings(),
              ],
            ),
      floatingActionButton: !loading && loadError == null && tab == 1
          ? FloatingActionButton.extended(
              heroTag: 'add-transaction-fab',
              onPressed: () => addTx(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Novo lançamento'),
            )
          : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      bottomNavigationBar: NavigationBar(
        height: 78,
        elevation: 8,
        backgroundColor: const Color(0xFF191A2B),
        indicatorColor: const Color(0xFF382653),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        selectedIndex: tab,
        onDestinationSelected: (value) => setState(() => tab = value),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            label: 'Início',
          ),
          NavigationDestination(
            selectedIcon: Icon(Icons.receipt_long_rounded),
            icon: Icon(Icons.receipt_long_outlined),
            label: 'Lançamentos',
          ),
          NavigationDestination(
            selectedIcon: Icon(Icons.flag_rounded),
            icon: Icon(Icons.flag_outlined),
            label: 'Metas',
          ),
          NavigationDestination(
            selectedIcon: Icon(Icons.auto_graph_rounded),
            icon: Icon(Icons.auto_graph_outlined),
            label: 'Análises',
          ),
          NavigationDestination(
            selectedIcon: Icon(Icons.settings_rounded),
            icon: Icon(Icons.settings_outlined),
            label: 'Ajustes',
          ),
        ],
      ),
    );
  }
      Widget _emptyPanel({required IconData icon, required String title, required String subtitle, String? action, VoidCallback? onPressed}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 26),
    decoration: BoxDecoration(color: const Color(0xFF191A2B), borderRadius: BorderRadius.circular(21), border: Border.all(color: const Color(0xFF302E46))),
    child: Column(children: [
      Container(width: 54, height: 54, decoration: BoxDecoration(color: const Color(0xFF34234F), borderRadius: BorderRadius.circular(18)), child: Icon(icon, color: const Color(0xFF9B5CFF), size: 26)),
      const SizedBox(height: 13),
      Text(title, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFF0F1F5), fontSize: 15, fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFB1AEC2), fontSize: 12, height: 1.4)),
      const SizedBox(height: 15),
if (action != null && onPressed != null) ...[
         const SizedBox(height: 15),
         FilledButton.icon(onPressed: onPressed, icon: const Icon(Icons.add_rounded, size: 18), label: Text(action)),
       ],
    ]),
  );

Widget dashboard() {
    final list = monthTx;
    final income = sum(list, 'Entrada', status: 'Recebido');
    final expenses = sum(list, 'Saída', status: 'Pago');
    final pending = sum(list, 'Saída', status: 'Pendente');
    final horizontal = pageHorizontalPadding(MediaQuery.sizeOf(context).width);
    final monthLabel = DateFormat('MMMM yyyy', 'pt_BR').format(selected);
    return RefreshIndicator(
      onRefresh: refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(horizontal, 18, horizontal, 116),
        children: [
          const PageHeader(title: 'Seu financeiro', subtitle: 'O dinheiro que você tem, com clareza.'),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(21),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF30204B), Color(0xFF21172F), Color(0xFF321D45)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFF49366B)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Expanded(child: Text('SALDO DISPONÍVEL', style: TextStyle(color: Color(0xFFC6C1D2), fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.2))),
                IconButton(
                  tooltip: 'Atualizar saldo da conta',
                  visualDensity: VisualDensity.compact,
                  onPressed: editOpeningBalance,
                  icon: const Icon(Icons.edit_outlined, color: Color(0xFFC39BFF), size: 19),
                ),
              ]),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(brl.format(currentBalance), style: const TextStyle(color: Colors.white, fontSize: 36, height: 1.12, fontWeight: FontWeight.w800, letterSpacing: -1, fontFeatures: tabularMoneyFeatures)),
              ),
              const SizedBox(height: 7),
              const Text('Valor real disponível na sua conta', style: TextStyle(color: Color(0xFFC6C1D2), fontSize: 12)),
              const SizedBox(height: 18),
              Container(height: 1, color: Colors.white24),
              const SizedBox(height: 15),
              Row(children: [
                Expanded(child: _heroAmount('Entradas no mês', income, Icons.south_west_rounded)),
                Container(width: 1, height: 38, color: Colors.white24),
                const SizedBox(width: 14),
                Expanded(child: _heroAmount('Saídas no mês', expenses, Icons.north_east_rounded)),
              ]),
              const SizedBox(height: 8),
              Text(monthLabel, style: const TextStyle(color: Color(0xFFB1AEC2), fontSize: 10, fontWeight: FontWeight.w600)),
            ]),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _dashboardMetric('A pagar', pending, const Color(0xFFC39BFF), Icons.schedule_rounded)),
            const SizedBox(width: 10),
            Expanded(child: _dashboardMetric('Resultado mensal', income - expenses, income - expenses >= 0 ? green : red, Icons.auto_graph_rounded)),
          ]),
          const SizedBox(height: 22),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: const Color(0xFF10111F), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFF302E46))),
            child: Row(children: [
              Container(width: 40, height: 40, decoration: BoxDecoration(color: const Color(0xFF34234F), borderRadius: BorderRadius.circular(13)), child: const Icon(Icons.insights_rounded, color: Color(0xFF9B5CFF))),
              const SizedBox(width: 12),
              const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Uma visão mais clara', style: TextStyle(color: Color(0xFFF0F1F5), fontWeight: FontWeight.w800, fontSize: 13)),
                SizedBox(height: 3),
                Text('Acompanhe categorias e tendências na área de Análises.', style: TextStyle(color: Color(0xFFB1AEC2), fontSize: 11, height: 1.35)),
              ])),
              IconButton(tooltip: 'Abrir análises', onPressed: () => setState(() => tab = 3), icon: const Icon(Icons.arrow_forward_rounded, color: Color(0xFF9B5CFF))),
            ]),
          ),
        ],
      ),
    );
  }

Widget _heroAmount(String label, double value, IconData icon) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(children: [Icon(icon, size: 15, color: const Color(0xFFC6C1D2)), const SizedBox(width: 6), Text(label, style: const TextStyle(color: Color(0xFFC6C1D2), fontSize: 12, fontWeight: FontWeight.w600))]),
      const SizedBox(height: 5),
      FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(brl.format(value), style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800, fontFeatures: tabularMoneyFeatures))),
    ],
  );

  Widget _dashboardMetric(
    String label,
    double value,
    Color color,
    IconData icon,
  ) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFF191A2B),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 10),
          Text(label, style: const TextStyle(color: const Color(0xFFB1AEC2))),
          const SizedBox(height: 4),
          FittedBox(
            alignment: Alignment.centerLeft,
            fit: BoxFit.scaleDown,
            child: Text(
              brl.format(value),
              style: TextStyle(
                color: color,
                fontSize: 17,
                fontWeight: FontWeight.w800,
                fontFeatures: tabularMoneyFeatures,
              ),
            ),
          ),
        ],
      ),
    );
  }
 Widget metric(String title,double value,Color color)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:const TextStyle(color:Colors.white70)),Text(brl.format(value),style:TextStyle(color:color,fontWeight:FontWeight.w800,fontSize:16,fontFeatures:tabularMoneyFeatures))]);
 Widget txTile(Tx t) {
   final isIncome = t.type == 'Entrada';
   final amountColor = isIncome ? green : red;
   final title = t.description.trim().isEmpty ? t.category : t.description;
   final dateLabel = DateFormat('dd/MM/yyyy').format(DateTime.parse(t.date));
   final merchant = merchantIdentity(t.description, t.category);
   return Card(
     elevation: 0,
     color: const Color(0xFF191A2B),
     margin: const EdgeInsets.only(bottom: 10),
     shape: RoundedRectangleBorder(
       borderRadius: BorderRadius.circular(19),
       side: const BorderSide(color: Color(0xFF302E46)),
     ),
     clipBehavior: Clip.antiAlias,
     child: InkWell(
       onTap: () => addTx(t),
       child: Padding(
         padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
         child: Row(
           children: [
             Container(
               width: 48,
               height: 48,
               decoration: BoxDecoration(
                 gradient: LinearGradient(
                   begin: Alignment.topLeft,
                   end: Alignment.bottomRight,
                   colors: [merchant.color.withValues(alpha: .24), merchant.color.withValues(alpha: .10)],
                 ),
                 borderRadius: BorderRadius.circular(16),
                 border: Border.all(color: merchant.color.withValues(alpha: .28)),
               ),
               alignment: Alignment.center,
               child: merchant.mark != null
                   ? Text(merchant.mark!, style: TextStyle(color: merchant.color, fontSize: merchant.mark!.length > 1 ? 15 : 21, fontWeight: FontWeight.w900, letterSpacing: -.8))
                   : Icon(merchant.icon, color: merchant.color, size: 23),
             ),
             const SizedBox(width: 13),
             Expanded(
               child: Column(
                 crossAxisAlignment: CrossAxisAlignment.start,
                 children: [
                   Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                     style: const TextStyle(color: Color(0xFFF5F3FA), fontWeight: FontWeight.w700, fontSize: 14)),
                   const SizedBox(height: 5),
                   Text('${t.category} · $dateLabel', maxLines: 1, overflow: TextOverflow.ellipsis,
                     style: const TextStyle(color: Color(0xFFB1AEC2), fontSize: 11, fontWeight: FontWeight.w500)),
                   const SizedBox(height: 7),
                   Container(
                     padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                     decoration: BoxDecoration(color: const Color(0xFF10111F), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFF302E46))),
                     child: Text(t.status, style: const TextStyle(color: Color(0xFFC6C1D2), fontSize: 10, fontWeight: FontWeight.w700)),
                   ),
                 ],
               ),
             ),
             const SizedBox(width: 8),
             Flexible(
               flex: 0,
               child: Text('${isIncome ? '+' : '−'}${brl.format(t.amount)}',
                 textAlign: TextAlign.end, maxLines: 1,
                 style: TextStyle(fontWeight: FontWeight.w800, color: amountColor, fontSize: 13, fontFeatures: tabularMoneyFeatures)),
             ),
             PopupMenuButton<String>(
               key: ValueKey('transaction-options-${t.id}'),
               tooltip: 'Opções do lançamento',
               onSelected: (action) {
                 if (action == 'edit') {
                   addTx(t);
                 } else if (action == 'delete') {
                   deleteTransaction(t);
                 }
               },
               itemBuilder: (_) => const [
                 PopupMenuItem(
                   key: const ValueKey('transaction-action-edit'),
                   value: 'edit',
                   child: ListTile(
                     dense: true,
                     leading: Icon(Icons.edit_outlined),
                     title: Text('Editar'),
                   ),
                 ),
                 PopupMenuItem(
                   key: const ValueKey('transaction-action-delete'),
                   value: 'delete',
                   child: ListTile(
                     dense: true,
                     leading: Icon(Icons.delete_outline_rounded, color: red),
                     title: Text('Excluir'),
                   ),
                 ),
               ],
             ),
           ],
         ),
       ),
     ),
   );
 }
   Widget transactions() {
    final filtered = txs.where((t) => ('${t.description} ${t.category} ${t.status}').toLowerCase().contains(query.toLowerCase())).toList();
    final income = filtered.where((t) => t.type == 'Entrada').length;
    final expenses = filtered.length - income;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.fromLTRB(20, 20, 20, 14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const PageHeader(title: 'Lançamentos', subtitle: 'Todas as entradas e despesas em um só lugar.'),
        const SizedBox(height: 18),
        TextField(
          decoration: InputDecoration(
            hintText: 'Buscar lançamento ou categoria',
            prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF9B5CFF)),
            suffixIcon: query.isEmpty ? null : IconButton(tooltip: 'Limpar busca', icon: const Icon(Icons.close_rounded), onPressed: () => setState(() => query = '')),
          ),
          onChanged: (v) => setState(() => query = v),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _transactionCount('$income', 'Entradas', green)),
          const SizedBox(width: 9),
          Expanded(child: _transactionCount('$expenses', 'Saídas', red)),
        ]),
      ])),
      Expanded(child: filtered.isEmpty
        ? Center(child: _emptyPanel(icon: Icons.manage_search_rounded, title: txs.isEmpty ? 'Nenhum lançamento ainda' : 'Nada encontrado', subtitle: txs.isEmpty ? 'Registre uma entrada ou despesa para começar.' : 'Experimente buscar por outro termo.'))
        : ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 108),
            itemCount: filtered.length,
            itemBuilder: (_, i) => Dismissible(
              key: ValueKey(filtered[i].id),
              background: Container(margin: const EdgeInsets.only(bottom: 10), decoration: BoxDecoration(color: red, borderRadius: BorderRadius.circular(18)), alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 22), child: const Icon(Icons.delete_outline_rounded, color: Colors.white)),
              direction: DismissDirection.endToStart,
              confirmDismiss: (_) async {
                final transaction = filtered[i];
                return await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
                  title: const Text('Excluir lançamento?'),
                  content: Text('O lançamento "${transaction.description.trim().isEmpty ? transaction.category : transaction.description}" será removido permanentemente deste aparelho.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
                    FilledButton(style: FilledButton.styleFrom(backgroundColor: red), onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Excluir')),
                  ],
                )) ?? false;
              },
              onDismissed: (_) async {
                try { await Store.deleteTx(filtered[i].id!); await refresh(); }
                catch (error, stackTrace) { debugPrint('Falha ao excluir lançamento: $error'); debugPrintStack(stackTrace: stackTrace); if (mounted) { await refresh(); if (mounted) msg(context, 'Não foi possível excluir o lançamento. Tente novamente.'); } }
              },
              child: txTile(filtered[i]),
            ),
          )),
    ]);
  }

Widget _transactionCount(String count, String label, Color color) => Container(
     padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
     decoration: BoxDecoration(color: const Color(0xFF191A2B), borderRadius: BorderRadius.circular(13)),
     child: Row(children: [
       Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
       const SizedBox(width: 7),
       Text(count, style: TextStyle(color: color, fontWeight: FontWeight.w800)),
       const SizedBox(width: 5),
       Expanded(child: Text(label, style: const TextStyle(color: const Color(0xFFB1AEC2), fontSize: 12), overflow: TextOverflow.ellipsis)),
     ]),
   );
     Future<void> _addToGoal(Goal goal) async {
   final controller = TextEditingController();
   final formKey = GlobalKey<FormState>();
   double? amount;
   try {
     amount = await showDialog<double>(
       context: context,
       builder: (dialogContext) => AlertDialog(
         title: const Text('Guardar na meta'),
         content: Form(
           key: formKey,
           child: TextFormField(
             controller: controller,
             autofocus: true,
             keyboardType: const TextInputType.numberWithOptions(decimal: true),
             inputFormatters: [
               FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
             ],
             decoration: const InputDecoration(
               labelText: 'Valor em R\$',
               hintText: '0,00',
             ),
             validator: (value) {
               final parsed = parseMoney(value ?? '');
               return parsed == null || !parsed.isFinite || parsed <= 0
                   ? 'Informe um valor maior que zero.'
                   : null;
             },
           ),
         ),
         actions: [
           TextButton(
             onPressed: () => Navigator.pop(dialogContext),
             child: const Text('Cancelar'),
           ),
           FilledButton(
             onPressed: () {
               if (formKey.currentState?.validate() != true) return;
               Navigator.pop(dialogContext, parseMoney(controller.text));
             },
             child: const Text('Adicionar'),
           ),
         ],
       ),
     );
   } finally {
     controller.dispose();
   }
   if (amount == null || amount <= 0 || !mounted) return;
   try {
     final remaining = max(0, goal.target - goal.saved);
     if (!canAddToGoal(target: goal.target, saved: goal.saved, amount: amount)) {
       if (mounted) msg(context, 'Esse valor ultrapassa o que falta para concluir a meta (${brl.format(remaining)}).');
       return;
     }
     goal.saved += amount;
     await Store.saveGoal(goal);
     await refresh();
     if (mounted) msg(context, 'Valor adicionado à meta.');
   } catch (error, stackTrace) {
     goal.saved -= amount;
     debugPrint('Falha ao adicionar valor à meta: $error');
     debugPrintStack(stackTrace: stackTrace);
     if (mounted) msg(context, 'Não foi possível atualizar a meta. Tente novamente.');
   }
 }

   Widget goalsPage() {
    final horizontal = pageHorizontalPadding(MediaQuery.sizeOf(context).width);
    final savedTotal = goals.fold<double>(0, (sum, item) => sum + item.saved);
    final targetTotal = goals.fold<double>(0, (sum, item) => sum + item.target);
    final completed = goals.where((item) => item.saved >= item.target).length;
    final progressAll = targetTotal <= 0 ? 0.0 : (savedTotal / targetTotal).clamp(0.0, 1.0);
    return ListView(padding: EdgeInsets.fromLTRB(horizontal, 20, horizontal, 110), children: [
      PageHeader(title: 'Metas financeiras', subtitle: 'Pequenos passos, grandes conquistas.', trailing: IconButton.filledTonal(onPressed: () => addGoal(), tooltip: 'Criar meta', icon: const Icon(Icons.add_rounded))),
      const SizedBox(height: 18),
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF29213F), Color(0xFF211A35)], begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(22), border: Border.all(color: const Color(0xFF49366B))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('PROGRESSO GERAL', style: TextStyle(color: Color(0xFFC6C1D2), fontSize: 10, letterSpacing: 1.2, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          FittedBox(alignment: Alignment.centerLeft, fit: BoxFit.scaleDown, child: Text(brl.format(savedTotal), style: const TextStyle(color: Color(0xFFF0F1F5), fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -.6, fontFeatures: tabularMoneyFeatures))),
          const SizedBox(height: 4),
          Text('de ${brl.format(targetTotal)} definidos como objetivo', style: const TextStyle(color: Color(0xFFC6C1D2), fontSize: 12)),
          const SizedBox(height: 16),
          ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(value: progressAll, minHeight: 10, backgroundColor: const Color(0xFF302E46), color: const Color(0xFF9B5CFF))),
          const SizedBox(height: 13),
          Row(children: [
            _goalSummary('${goals.length}', 'metas'),
            const SizedBox(width: 18),
            _goalSummary('$completed', 'concluídas'),
            const Spacer(),
            Text('${(progressAll * 100).toStringAsFixed(0)}%', style: const TextStyle(color: Color(0xFFF0F1F5), fontWeight: FontWeight.w800, fontSize: 16)),
          ]),
        ]),
      ),
      const SizedBox(height: 22),
      Row(children: [
        const Expanded(child: Text('Suas metas', style: TextStyle(color: Color(0xFFF0F1F5), fontSize: 17, fontWeight: FontWeight.w800))),
        Text('${goals.length} cadastrada(s)', style: const TextStyle(color: Color(0xFF9290A8), fontSize: 11)),
      ]),
      const SizedBox(height: 12),
      if (goals.isEmpty)
        _emptyPanel(icon: Icons.flag_circle_rounded, title: 'Qual é seu próximo objetivo?', subtitle: 'Crie uma meta para acompanhar quanto já guardou e quanto falta.', action: 'Criar primeira meta', onPressed: () => addGoal())
      else ...goals.map((goal) {
        final progress = goal.target <= 0 ? 0.0 : (goal.saved / goal.target).clamp(0.0, 1.0);
        final remaining = max(0.0, goal.target - goal.saved);
        final done = remaining <= 0;
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(17),
          decoration: BoxDecoration(color: const Color(0xFF191A2B), borderRadius: BorderRadius.circular(21), border: Border.all(color: const Color(0xFF302E46))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(width: 42, height: 42, decoration: BoxDecoration(color: const Color(0xFF34234F), borderRadius: BorderRadius.circular(14)), child: Icon(done ? Icons.check_circle_rounded : Icons.flag_rounded, color: const Color(0xFF9B5CFF))),
              const SizedBox(width: 11),
              Expanded(child: Text(goal.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: Color(0xFFF0F1F5)))),
              PopupMenuButton<String>(tooltip: 'Opções da meta', onSelected: (action) async {
                if (action == 'edit') { await addGoal(goal); return; }
                final confirmed = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(title: const Text('Excluir meta?'), content: Text('A meta "${goal.name}" será removida permanentemente.'), actions: [
                  TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
                  FilledButton(style: FilledButton.styleFrom(backgroundColor: red), onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Excluir')),
                ]));
                if (confirmed == true) { try { await Store.deleteGoal(goal.id!); await refresh(); } catch (error, stackTrace) { debugPrint('Falha ao excluir meta: $error'); debugPrintStack(stackTrace: stackTrace); if (mounted) msg(context, 'Não foi possível excluir a meta.'); } }
              }, itemBuilder: (_) => const [PopupMenuItem(value: 'edit', child: Text('Editar')), PopupMenuItem(value: 'delete', child: Text('Excluir'))]),
            ]),
            const SizedBox(height: 17),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(child: Text(brl.format(goal.saved), style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: Color(0xFF9B5CFF), fontFeatures: tabularMoneyFeatures))),
              Text('${(progress * 100).toStringAsFixed(0)}%', style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFFF0F1F5), fontSize: 14)),
            ]),
            const SizedBox(height: 9),
            ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(value: progress, minHeight: 9, backgroundColor: const Color(0xFF302E46), color: const Color(0xFF9B5CFF))),
            const SizedBox(height: 9),
            Row(children: [
              Expanded(child: Text(done ? 'Objetivo alcançado' : 'Faltam ${brl.format(remaining)}', style: const TextStyle(color: Color(0xFFB1AEC2), fontSize: 11))),
              Text('Meta: ${brl.format(goal.target)}', style: const TextStyle(color: Color(0xFFB1AEC2), fontSize: 11)),
            ]),
            if (goal.deadline.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 9), child: Text('Prazo: ${dateInputText(goal.deadline)}', style: const TextStyle(color: Color(0xFFB1AEC2), fontSize: 11))),
            const SizedBox(height: 13),
            SizedBox(width: double.infinity, child: FilledButton.tonalIcon(onPressed: done ? null : () => _addToGoal(goal), icon: const Icon(Icons.savings_outlined), label: Text(done ? 'Objetivo alcançado' : 'Adicionar valor', style: const TextStyle(fontFamily: 'Roboto', fontWeight: FontWeight.w700)))),
          ]),
        );
      }),
    ]);
  }

  Widget _goalSummary(String value, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
    Text(value, style: const TextStyle(color: Color(0xFFF0F1F5), fontWeight: FontWeight.w800, fontSize: 14)),
    const SizedBox(width: 5),
    Text(label, style: const TextStyle(color: Color(0xFFC6C1D2), fontSize: 11)),
  ]);

   Widget insights() {
     final list = monthTx;
     final income = sum(list, 'Entrada', status: 'Recebido');
     final expenses = sum(list, 'Saída', status: 'Pago');
     final pending = sum(list, 'Saída', status: 'Pendente');
     final now = widget.clock?.call() ?? nowBrazil();
     final current = selected.year == now.year && selected.month == now.month;
     final elapsed = current ? now.day : DateTime(selected.year, selected.month + 1, 0).day;
     final days = DateTime(selected.year, selected.month + 1, 0).day;
     final forecast = expenses / max(1, elapsed) * days;
     final groups = <String, double>{};
     for (final tx in list.where((item) => item.type == 'Saída' && item.status == 'Pago')) { groups[tx.category] = (groups[tx.category] ?? 0) + tx.amount; }
     final categories = groups.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
     final total = categories.fold<double>(0, (sum, item) => sum + item.value);
     final net = income - expenses;
     final horizontal = pageHorizontalPadding(MediaQuery.sizeOf(context).width);
     final monthLabel = DateFormat('MMMM yyyy', 'pt_BR').format(selected);
     return ListView(padding: EdgeInsets.fromLTRB(horizontal, 20, horizontal, 36), children: [
       const PageHeader(title: 'Análises', subtitle: 'Decisões melhores começam com clareza.'),
       const SizedBox(height: 18),
       Container(
         padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
         decoration: BoxDecoration(color: const Color(0xFF191A2B), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFF302E46))),
         child: Row(children: [
           IconButton(tooltip: 'Mês anterior', onPressed: () => setState(() => selected = DateTime(selected.year, selected.month - 1)), icon: const Icon(Icons.chevron_left_rounded)),
           Expanded(child: Text(monthLabel, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFFF0F1F5), fontSize: 14))),
           IconButton(tooltip: 'Próximo mês', onPressed: () => setState(() => selected = DateTime(selected.year, selected.month + 1)), icon: const Icon(Icons.chevron_right_rounded)),
         ]),
       ),
       const SizedBox(height: 14),
       Row(children: [
         Expanded(child: _dashboardMetric('Entradas', income, green, Icons.south_west_rounded)),
         const SizedBox(width: 10),
         Expanded(child: _dashboardMetric('Despesas', expenses, red, Icons.north_east_rounded)),
       ]),
       const SizedBox(height: 12),
       Container(
         padding: const EdgeInsets.all(18),
         decoration: BoxDecoration(color: const Color(0xFF191A2B), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFF302E46))),
         child: Row(children: [
           Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
             const Text('RESULTADO LÍQUIDO', style: TextStyle(color: Color(0xFF9290A8), fontSize: 10, letterSpacing: 1, fontWeight: FontWeight.w800)),
             const SizedBox(height: 6),
             FittedBox(alignment: Alignment.centerLeft, fit: BoxFit.scaleDown, child: Text(brl.format(net), style: TextStyle(color: net >= 0 ? const Color(0xFF9B5CFF) : red, fontSize: 24, fontWeight: FontWeight.w800, fontFeatures: tabularMoneyFeatures))),
             const SizedBox(height: 4),
             Text('Despesas pendentes: ${brl.format(pending)}', style: const TextStyle(color: Color(0xFFB1AEC2), fontSize: 11)),
           ])),
           Container(width: 46, height: 46, decoration: BoxDecoration(color: const Color(0xFF34234F), borderRadius: BorderRadius.circular(15)), child: Icon(net >= 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded, color: net >= 0 ? const Color(0xFF9B5CFF) : red, size: 25)),
         ]),
       ),
       const SizedBox(height: 12),
       _insightMetric('Projeção de gastos do mês', forecast, const Color(0xFFC39BFF), Icons.auto_graph_rounded),
       const SizedBox(height: 22),
       const Text('Para onde vai seu dinheiro', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: Color(0xFFF0F1F5))),
       const SizedBox(height: 4),
       const Text('Distribuição por categoria das despesas pagas.', style: TextStyle(color: Color(0xFFB1AEC2), fontSize: 12)),
       const SizedBox(height: 12),
       if (categories.isEmpty)
         _emptyPanel(icon: Icons.pie_chart_outline_rounded, title: 'Ainda não há dados suficientes', subtitle: 'Quando você registrar despesas pagas, a distribuição aparecerá aqui.', action: 'Registrar despesa', onPressed: () => addTx())
       else Container(
         padding: const EdgeInsets.all(17),
         decoration: BoxDecoration(color: const Color(0xFF191A2B), borderRadius: BorderRadius.circular(21), border: Border.all(color: const Color(0xFF302E46))),
         child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
           Text(brl.format(total), style: const TextStyle(color: Color(0xFFF0F1F5), fontSize: 23, fontWeight: FontWeight.w800, fontFeatures: tabularMoneyFeatures)),
           const Text('TOTAL DE DESPESAS PAGAS', style: TextStyle(color: Color(0xFF9290A8), fontSize: 9, letterSpacing: .9, fontWeight: FontWeight.w800)),
           const SizedBox(height: 18),
           ...categories.asMap().entries.map((entry) {
             final item = entry.value;
             final fraction = total <= 0 ? 0.0 : (item.value / total).clamp(0.0, 1.0);
             final colors = [const Color(0xFF9B5CFF), const Color(0xFF9270E8), const Color(0xFFC39BFF), const Color(0xFFC39BFF), const Color(0xFFFF8E9B), const Color(0xFF9A83C8)];
             final color = colors[entry.key % colors.length];
             return Padding(padding: const EdgeInsets.only(bottom: 16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
               Row(children: [
                 Container(width: 9, height: 9, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                 const SizedBox(width: 8),
                 Expanded(child: Text(item.key, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFFF0F1F5), fontSize: 12))),
                 Text('${(fraction * 100).toStringAsFixed(0)}%', style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12)),
                 const SizedBox(width: 10),
                 Text(brl.format(item.value), style: const TextStyle(color: Color(0xFFC6C1D2), fontWeight: FontWeight.w700, fontSize: 12, fontFeatures: tabularMoneyFeatures)),
               ]),
               const SizedBox(height: 8),
               ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(value: fraction, minHeight: 8, backgroundColor: const Color(0xFF302E46), color: color)),
             ]));
           }),
         ]),
       ),
     ]);
   }

Widget _insightMetric(String label, double value, Color color, IconData icon) => Card(child: ListTile(
    minVerticalPadding: 12,
    leading: Container(width: 42, height: 42, decoration: BoxDecoration(color: color.withOpacity(.10), borderRadius: BorderRadius.circular(13)), child: Icon(icon, color: color)),
    title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600, color: const Color(0xFFF0F1F5))),
    trailing: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 145), child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: Text(brl.format(value), style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 16, fontFeatures: tabularMoneyFeatures)))),
  ));

  Future<void> manageCategories() async {
   final typeController = ValueNotifier<String>('Saída');
   final nameController = TextEditingController();
   await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
     title: const Text('Nova categoria'),
     content: Column(mainAxisSize: MainAxisSize.min, children: [
       TextField(controller: nameController, maxLength: 32, decoration: const InputDecoration(labelText: 'Nome da categoria')),
       const SizedBox(height: 8),
       ValueListenableBuilder<String>(valueListenable: typeController, builder: (_, value, __) => DropdownButtonFormField<String>(
         value: value, decoration: const InputDecoration(labelText: 'Tipo'),
         items: const [DropdownMenuItem(value: 'Entrada', child: Text('Entrada')), DropdownMenuItem(value: 'Saída', child: Text('Saída'))],
         onChanged: (v) { if (v != null) typeController.value = v; },
       )),
     ]),
     actions: [
       TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
       FilledButton(onPressed: () async {
         final name = nameController.text.trim();
         if (name.isEmpty) return;
         try {
           final added = await Store.addCategory(name, typeController.value);
           if (!ctx.mounted) return;
           Navigator.pop(ctx);
           if (mounted) {
             msg(
               context,
               added
                   ? 'Categoria adicionada.'
                   : 'Já existe uma categoria com esse nome para esse tipo.',
             );
           }
         } catch (error, stackTrace) {
           debugPrint('Falha ao adicionar categoria: $error');
           debugPrintStack(stackTrace: stackTrace);
           if (ctx.mounted) {
             msg(ctx, 'Não foi possível adicionar a categoria. Tente novamente.');
           }
         }
       }, child: const Text('Salvar')),
     ],
   ));
   typeController.dispose();
   nameController.dispose();
 }
 Widget settings() {
   final horizontal = pageHorizontalPadding(MediaQuery.sizeOf(context).width);
   Widget section(String title, String caption, List<Widget> items) => Padding(
     padding: const EdgeInsets.only(bottom: 18),
     child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
       Padding(padding: const EdgeInsets.only(left: 3, bottom: 9), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
         Text(title.toUpperCase(), style: const TextStyle(color: Color(0xFFB1AEC2), fontSize: 10, letterSpacing: 1.15, fontWeight: FontWeight.w800)),
         const SizedBox(height: 3),
         Text(caption, style: const TextStyle(color: Color(0xFF9290A8), fontSize: 11)),
       ])),
       Container(decoration: BoxDecoration(color: const Color(0xFF191A2B), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFF302E46))), child: Column(children: items)),
     ]),
   );
   Widget action(IconData icon, String title, String subtitle, VoidCallback onTap, {bool last = false, Color color = const Color(0xFF9B5CFF)}) => Column(children: [
     Material(
       color: const Color(0xFF191A2B),
       child: ListTile(
       minVerticalPadding: 11,
       contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
       leading: Container(width: 44, height: 44, decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(14)), child: Icon(icon, color: color, size: 21)),
       title: Text(title, style: const TextStyle(color: Color(0xFFF0F1F5), fontWeight: FontWeight.w700, fontSize: 13)),
       subtitle: Padding(padding: const EdgeInsets.only(top: 4), child: Text(subtitle, style: const TextStyle(color: Color(0xFFB1AEC2), fontSize: 11, height: 1.3))),
       trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Color(0xFF9290A8)),
       onTap: onTap,
     ),
     ),

     if (!last) const Divider(height: 1, indent: 74, endIndent: 14),
   ]);
   return ListView(padding: EdgeInsets.fromLTRB(horizontal, 20, horizontal, 36), children: [
     const PageHeader(title: 'Ajustes', subtitle: 'Seu aplicativo, suas preferências e sua segurança.'),
     const SizedBox(height: 20),
     Container(
       padding: const EdgeInsets.all(17),
       decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF29213F), Color(0xFF211A35)], begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(22), border: Border.all(color: const Color(0xFF49366B))),
       child: Row(children: [
         Container(width: 46, height: 46, decoration: BoxDecoration(color: Colors.white.withValues(alpha: .10), borderRadius: BorderRadius.circular(15)), child: const Icon(Icons.shield_rounded, color: Color(0xFF9B5CFF))),
         const SizedBox(width: 13),
         const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
           Text('Bolso Zen protegido', style: TextStyle(color: Color(0xFFF0F1F5), fontWeight: FontWeight.w800, fontSize: 14)),
           SizedBox(height: 4),
           Text('Seus dados financeiros ficam armazenados com proteção local.', style: TextStyle(color: Color(0xFFC6C1D2), fontSize: 11, height: 1.35)),
         ])),
       ]),
     ),
     const SizedBox(height: 22),
     section('Organização financeira', 'Ajuste as informações usadas nos seus cálculos.', [
       action(Icons.account_balance_wallet_outlined, 'Ajustar saldo de referência', 'Corrija o valor usado no cálculo do saldo disponível', editOpeningBalance),
       action(Icons.category_outlined, 'Categorias', 'Organize entradas e despesas', manageCategories, last: true),
     ]),
     section('Privacidade e segurança', 'Proteja e mantenha uma cópia dos seus dados.', [
       action(Icons.lock_outline_rounded, 'Configurar ou alterar PIN', 'Proteja a abertura do aplicativo', () async {
         final c = TextEditingController();
         final v = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(title: const Text('PIN de 6 dígitos'),
           content: TextField(controller: c, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)], maxLength: 6, obscureText: true, decoration: const InputDecoration(hintText: 'Digite o novo PIN')),
           actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')), FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Salvar'))]));
         if (v != null && v.length == 6 && v.codeUnits.every((unit) => unit >= 48 && unit <= 57)) {
           final hash = await PinSecurity.hash(v);
           await secureStorage.write(key: pinHashKey, value: hash);
           final prefs = await SharedPreferences.getInstance(); await prefs.remove('pin_hash');
           if (mounted) msg(context, 'PIN atualizado com armazenamento seguro.');
         } else if (v != null && mounted) { msg(context, 'O PIN precisa ter exatamente 6 números.'); }
         c.dispose();
       }),
       action(Icons.backup_outlined, 'Exportar backup', 'Criar cópia criptografada .bzen', backup),
       action(Icons.restore_rounded, 'Restaurar backup', 'Importar dados de um arquivo', restore, last: true),
     ]),
     const SizedBox(height: 8),
   ]);
  }
}

class TxDialog extends StatefulWidget {
  final Tx? old;
  const TxDialog({super.key, this.old});
  @override
  State<TxDialog> createState() => _TxDialogState();
}

class _TxDialogState extends State<TxDialog> {
  final form = GlobalKey<FormState>();
  late String type, status, date, category;
  late TextEditingController amount, description, notes, dateController;
  List<String> cats = [];
  int? draftId;

  @override
  void initState() {
    super.initState();
    final o = widget.old;
    type = o?.type ?? 'Saída';
    status = o?.status ?? 'Pago';
    date = o?.date ?? day(nowBrazil());
    dateController = TextEditingController(text: dateInputText(date));
    category = o?.category ?? '';
    amount = TextEditingController(text: o == null ? '' : moneyInputText(o.amount));
    draftId = o?.id;
    description = TextEditingController(text: o?.description ?? '');
    notes = TextEditingController(text: o?.notes ?? '');
    loadCats();
  }

  int categoryRequest = 0;

  Future<void> loadCats() async {
    final request = ++categoryRequest;
    try {
      final next = await Store.categories(type);
      if (!mounted || request != categoryRequest) return;
      setState(() {
        cats = next;
        if (category.isEmpty || !cats.contains(category)) {
          category = cats.isEmpty ? '' : cats.first;
        }
      });
    } catch (error, stackTrace) {
      debugPrint('Falha ao carregar categorias: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (context.mounted && request == categoryRequest) {
        msg(context, 'Não foi possível carregar as categorias.');
      }
    }
  }

  @override
  void dispose() {
    amount.dispose();
    description.dispose();
    notes.dispose();
    dateController.dispose();
    super.dispose();
  }

  Future<void> pickTransactionDate() async {
    final current = DateTime.tryParse(date) ?? nowBrazil();
    final selected = await showDatePicker(context: context, initialDate: current, firstDate: DateTime(2000), lastDate: DateTime(2100), locale: const Locale('pt', 'BR'));
    if (selected == null || !mounted) return;
    setState(() { date = day(selected); dateController.text = dateInputText(date); });
  }

  void normalizeAmount() {
    final value = parseMoney(amount.text);
    if (value != null && value >= 0) amount.value = TextEditingValue(text: moneyInputText(value), selection: TextSelection.collapsed(offset: moneyInputText(value).length));
  }

  // Os dados só são persistidos quando o usuário confirma em "Salvar lançamento".
  // Fechar ou cancelar o diálogo descarta o formulário sem criar rascunhos.

  InputDecoration field(String label, IconData icon, {String? hint}) =>
      InputDecoration(labelText: label, hintText: hint, prefixIcon: Icon(icon),
        filled: true, fillColor: const Color(0xFF10111F),
        contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 16),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: const BorderSide(color: Color(0xFF302E46))),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: const BorderSide(color: Color(0xFF302E46))),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: const BorderSide(color: blue, width: 1.8)));

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final availableHeight = min(
      680.0,
      media.size.height - media.viewInsets.bottom - 32,
    );
    final isNew = widget.old == null;

    Future<void> save({required bool addAnother}) async {
      if (!form.currentState!.validate() || category.isEmpty || !mounted) {
        if (category.isEmpty && mounted) {
          msg(context, 'Escolha uma categoria para continuar.');
        }
        return;
      }
      final transaction = Tx(
        id: draftId ?? widget.old?.id,
        type: type,
        date: parseDateInputToIso(dateController.text)!,
        category: category,
        description: description.text.trim(),
        amount: parseMoney(amount.text)!,
        status: status,
        notes: notes.text.trim(),
        createdAt: widget.old?.createdAt,
      );
      Navigator.pop(
        context,
        TxDialogResult(transaction, addAnother: addAnother),
      );
    }

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      backgroundColor: const Color(0xFF191A2B),
      surfaceTintColor: const Color(0xFF191A2B),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      child: SizedBox(
        width: dialogContentWidth(media.size.width),
        height: availableHeight,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 16, 14),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: blue.withOpacity(.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      isNew ? Icons.add_card_rounded : Icons.edit_note_rounded,
                      color: blue,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isNew ? 'Novo lançamento' : 'Editar lançamento',
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFF0F1F5),
                          ),
                        ),
                        const SizedBox(height: 3),
                        const Text(
                          'Preencha os detalhes da movimentação',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFFB1AEC2),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Fechar',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                child: Form(
                  key: form,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DropdownButtonFormField<String>(
                        value: type,
                        decoration: field('Tipo de movimentação', Icons.swap_vert_rounded),
                        items: const [
                          DropdownMenuItem(value: 'Entrada', child: Text('Entrada')),
                          DropdownMenuItem(value: 'Saída', child: Text('Saída')),
                        ],
                        onChanged: (v) async {
                          if (v == null || v == type) return;
                          final request = ++categoryRequest;
                          setState(() {
                            type = v;
                            status = type == 'Entrada' ? 'Recebido' : 'Pago';
                            cats = [];
                            category = '';
                          });
                          try {
                            final next = await Store.categories(v);
                            if (!mounted || request != categoryRequest || type != v) return;
                            setState(() {
                              cats = next;
                              category = cats.isEmpty ? '' : cats.first;
                            });
                          } catch (error, stackTrace) {
                            debugPrint('Falha ao trocar categorias: $error');
                            debugPrintStack(stackTrace: stackTrace);
                            if (mounted && request == categoryRequest) {
                              msg(context, 'Não foi possível carregar as categorias.');
                            }
                          }
                        },
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: amount,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: const [BrazilianMoneyInputFormatter()],
                        onEditingComplete: normalizeAmount,
                        decoration: field('Valor (R\$)', Icons.payments_outlined, hint: 'Ex.: 2.000,00'),
                        validator: (v) => parseMoney(v ?? '') == null || parseMoney(v ?? '')! <= 0
                            ? 'Informe um valor maior que zero'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: description,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: field('Descrição', Icons.edit_outlined, hint: 'Ex.: Compra no mercado'),
                        validator: (v) => (v ?? '').trim().isEmpty ? 'Informe uma descrição' : null,
                      ),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String>(
                        value: cats.contains(category) ? category : null,
                        decoration: field('Categoria', Icons.category_outlined),
                        items: cats.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                        onChanged: (v) => setState(() => category = v ?? ''),
                      ),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String>(
                        value: status,
                        decoration: field('Situação', Icons.flag_outlined),
                        items: (type == 'Entrada' ? ['Recebido', 'Pendente'] : ['Pago', 'Pendente'])
                            .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                            .toList(),
                        onChanged: (v) => setState(() => status = v ?? status),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: dateController,
                        readOnly: true,
                        onTap: pickTransactionDate,
                        decoration: field('Data da movimentação', Icons.calendar_today_outlined)
                            .copyWith(suffixIcon: IconButton(
                              tooltip: 'Escolher data',
                              onPressed: pickTransactionDate,
                              icon: const Icon(Icons.edit_calendar_outlined),
                            )),
                        validator: (v) => parseDateInputToIso(v ?? '') != null
                            ? null
                            : 'Escolha uma data válida',
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: notes,
                        maxLines: 2,
                        decoration: field('Observações (opcional)', Icons.notes_rounded),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isNew) ...[
                    OutlinedButton.icon(
                      onPressed: () => save(addAnother: true),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Salvar e adicionar outro'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        foregroundColor: const Color(0xFFC39BFF),
                        side: const BorderSide(color: Color(0xFF60418B)),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancelar'),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => save(addAnother: false),
                          icon: const Icon(Icons.check_rounded, size: 18),
                          label: const Text('Salvar lançamento'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class GoalDialog extends StatefulWidget {
  final Goal? old;
  const GoalDialog({super.key, this.old});
  @override
  State<GoalDialog> createState() => _GoalDialogState();
}

class _GoalDialogState extends State<GoalDialog> {
  final form = GlobalKey<FormState>();
  late TextEditingController name, target, deadline;
  Timer? autosaveTimer;
  int? draftId;
  bool autosaving = false;
  int editVersion = 0;
  int savedVersion = 0;

  @override
  void initState() {
    super.initState();
    final o = widget.old;
    name = TextEditingController(text: o?.name ?? '');
    target = TextEditingController(text: o == null ? '' : moneyInputText(o.target));
    draftId = o?.id;
    deadline = TextEditingController(text: dateInputText(o?.deadline ?? ''));
  }

  @override
  void dispose() {
    name.dispose();
    target.dispose();
    deadline.dispose();
    super.dispose();
  }

  Future<void> pickGoalDeadline() async {
    final currentIso = parseDateInputToIso(deadline.text);
    final current = currentIso == null || currentIso.isEmpty ? nowBrazil() : DateTime.parse(currentIso);
    final selected = await showDatePicker(context: context, initialDate: current, firstDate: DateTime(2000), lastDate: DateTime(2100), locale: const Locale('pt', 'BR'));
    if (selected == null || !mounted) return;
    deadline.text = dateInputText(day(selected));
  }

  void normalizeTarget() {
    final value = parseMoney(target.text);
    if (value != null && value >= 0) target.value = TextEditingValue(text: moneyInputText(value), selection: TextSelection.collapsed(offset: moneyInputText(value).length));
  }

  // A meta só é persistida ao confirmar em "Salvar meta".

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: const Color(0xFF191A2B),
    surfaceTintColor: const Color(0xFF191A2B),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
    title: Row(children: [
      Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(color: green.withOpacity(.10), borderRadius: BorderRadius.circular(14)),
        child: const Icon(Icons.flag_rounded, color: green),
      ),
      const SizedBox(width: 12),
      Expanded(child: Text(widget.old == null ? 'Nova meta' : 'Editar meta', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: const Color(0xFFF0F1F5)))),
    ]),
    content: SizedBox(
      width: min(MediaQuery.of(context).size.width - 80, 520),
      child: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: name,
                    textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nome da meta', prefixIcon: Icon(Icons.track_changes_rounded)),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Informe o nome da meta' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: target,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onEditingComplete: normalizeTarget,
              decoration: const InputDecoration(labelText: 'Valor desejado', prefixIcon: Icon(Icons.payments_outlined), hintText: '0,00'),
              validator: (v) {
                final value = parseMoney(v ?? '');
                return value == null || value <= 0 ? 'Informe um valor maior que zero' : null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: deadline,
                    readOnly: true,
              onTap: pickGoalDeadline,
              decoration: const InputDecoration(labelText: 'Prazo (opcional)', hintText: 'DD/MM/AAAA', prefixIcon: Icon(Icons.event_outlined), suffixIcon: Icon(Icons.edit_calendar_outlined)),
              validator: (v) {
                final value = (v ?? '').trim();
                return value.isNotEmpty && parseDateInputToIso(value) == null ? 'Escolha uma data válida' : null;
              },
            ),
          ]),
        ),
      ),
    ),
    actions: [
      OutlinedButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton.icon(
        onPressed: () async {
          if (!form.currentState!.validate()) return;
          if (!mounted) return;
          Navigator.pop(context, Goal(
            id: draftId ?? widget.old?.id,
            name: name.text.trim(),
            deadline: parseDateInputToIso(deadline.text) ?? '',
            target: parseMoney(target.text)!,
            saved: widget.old?.saved ?? 0,
          ));
        },
        style: FilledButton.styleFrom(backgroundColor: green, foregroundColor: Colors.white),
        icon: const Icon(Icons.check_rounded, size: 18),
        label: const Text('Salvar meta'),
      ),
    ],
  );
}

class PinGate extends StatefulWidget{final VoidCallback onUnlock;const PinGate({super.key,required this.onUnlock});@override State<PinGate> createState()=>_PinGateState();}
class _PinGateState extends State<PinGate>{
  final c = TextEditingController();
  String? error;
  bool verifying = false;

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF10111F),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, color: const Color(0xFF9B5CFF), size: 48),
                const SizedBox(height: 20),
                const Text(
                  'Bolso Zen',
                  style: TextStyle(
                    color: const Color(0xFFF0F1F5),
                    fontSize: 25,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Text(
                  'Digite seu PIN para continuar',
                  style: TextStyle(color: Colors.white70),
                ),
                TextField(
                  controller: c,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                  maxLength: 6,
                  onChanged: (_) {
                    if (error != null) setState(() => error = null);
                  },
                  obscureText: true,
                  style: const TextStyle(color: const Color(0xFFF0F1F5)),
                  decoration: InputDecoration(
                    errorText: error,
                    counterStyle: const TextStyle(color: Colors.white70),
                  ),
                ),
                FilledButton(
                  onPressed: verifying ? null : () async {
                    if (!isValidPin(c.text)) {
                      setState(() => error = 'Digite os 6 números do PIN');
                      return;
                    }
                    setState(() => verifying = true);
                    try {
                      final now = DateTime.now().millisecondsSinceEpoch;
                      final lockUntil = int.tryParse(
                        await secureStorage.read(key: 'pin_lock_until_v1') ?? '',
                      ) ?? 0;
                      if (lockUntil > now) {
                        final seconds = ((lockUntil - now) / 1000).ceil();
                        setState(() => error = 'Muitas tentativas. Aguarde $seconds segundos.');
                        return;
                      }

                      final storedHash = await secureStorage.read(key: pinHashKey);
                      final preferences = await SharedPreferences.getInstance();
                      final legacyHash = preferences.getString('pin_hash');
                      final credential = storedHash ?? legacyHash;
                      final valid = credential != null &&
                          await PinSecurity.verify(c.text, credential);

                      if (valid) {
                        if (!PinSecurity.isModern(credential)) {
                          await secureStorage.write(
                            key: pinHashKey,
                            value: await PinSecurity.hash(c.text),
                          );
                        }
                        if (legacyHash != null) await preferences.remove('pin_hash');
                        await secureStorage.delete(key: 'pin_failed_attempts_v1');
                        await secureStorage.delete(key: 'pin_lock_until_v1');
                        widget.onUnlock();
                      } else {
                        final attempts = (int.tryParse(
                          await secureStorage.read(key: 'pin_failed_attempts_v1') ?? '0',
                        ) ?? 0) + 1;
                        await secureStorage.write(
                          key: 'pin_failed_attempts_v1',
                          value: attempts.toString(),
                        );
                        if (attempts >= 5) {
                          final exponent = (attempts - 5).clamp(0, 6);
                          final delaySeconds = min(1800, 30 * (1 << exponent.toInt()));
                          await secureStorage.write(
                            key: 'pin_lock_until_v1',
                            value: (now + delaySeconds * 1000).toString(),
                          );
                          setState(() => error = 'PIN incorreto. Aguarde $delaySeconds segundos para tentar novamente.');
                        } else {
                          setState(() => error = 'PIN incorreto. Tentativa $attempts de 5.');
                        }
                      }
                    } catch (failure) {
                      debugPrint('Falha ao validar PIN: $failure');
                      if (mounted) setState(() => error = 'Não foi possível validar o PIN. Tente novamente.');
                    } finally {
                      if (mounted) setState(() => verifying = false);
                    }
                  },
                  child: Text(verifying ? 'Verificando...' : 'Desbloquear'),
                ),
              ],
            ),
          ),
        ),
      );}
void msg(BuildContext c,String s)=>ScaffoldMessenger.of(c).showSnackBar(SnackBar(content:Text(s)));
class FileX{final String path;FileX(this.path);Future<void> write(String text)async{final f=File(path);await f.create(recursive:true);await f.writeAsString(text);}}
