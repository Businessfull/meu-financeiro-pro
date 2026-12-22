import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_BR');
  tzdata.initializeTimeZones();
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: blue,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF4F6FA),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF4F6FA),
          foregroundColor: navy,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          labelStyle: const TextStyle(color: navy, fontWeight: FontWeight.w600),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFE4E9F1))),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFE4E9F1))),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: blue, width: 1.5)),
        ),
        textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: navy, textStyle: const TextStyle(fontWeight: FontWeight.w700))),
        outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(foregroundColor: navy, side: const BorderSide(color: Color(0xFFD9E0EA)), textStyle: const TextStyle(fontWeight: FontWeight.w700))),
        filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(backgroundColor: blue, foregroundColor: Colors.white, textStyle: const TextStyle(fontWeight: FontWeight.w700), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13))),
      ),
      home: const App(),
    ),
  );
}

const navy = Color(0xFF14243A), blue = Color(0xFF3569E8), green = Color(0xFF138A5B), red = Color(0xFFD84B55);
final brl = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
DateTime nowBrazil() => tz.TZDateTime.now(tz.getLocation('America/Sao_Paulo'));
String formatBrazilTimestamp(String value) => DateFormat('dd/MM/yyyy HH:mm').format(tz.TZDateTime.from(DateTime.parse(value), tz.getLocation('America/Sao_Paulo')));
String day(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
String monthKey(DateTime d) => DateFormat('yyyy-MM').format(d);
bool isValidIsoDate(String value) { final parsed = DateTime.tryParse(value); return parsed != null && day(parsed) == value; }
String moneyInputText(num value) => NumberFormat('#,##0.00', 'pt_BR').format(value);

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
class Tx {
  int? id; String type, date, category, description, status, method, notes; String? createdAt;
  double amount;
  Tx({this.id, required this.type, required this.date, required this.category, required this.description, required this.status, required this.amount, this.method='', this.notes='', this.createdAt});
  Map<String,Object?> toMap()=>{'id':id,'type':type,'date':date,'category':category,'description':description,'status':status,'amount':amount,'method':method,'notes':notes,'created_at':createdAt};
  factory Tx.fromMap(Map<String,Object?> m)=>Tx(id:m['id'] as int?,type:m['type'] as String,date:m['date'] as String,category:m['category'] as String,description:m['description'] as String,status:m['status'] as String,amount:(m['amount'] as num).toDouble(),method:(m['method']??'') as String,notes:(m['notes']??'') as String,createdAt:m['created_at'] as String?);
}
class Goal {
  int? id; String name, deadline; double target, saved;
  Goal({this.id,required this.name,required this.deadline,required this.target,required this.saved});
    Map<String,Object?> toMap()=>{'id':id,'name':name,'deadline':deadline,'target':target,'saved':saved};
  factory Goal.fromMap(Map<String,Object?> m)=>Goal(id:m['id'] as int?,name:m['name'] as String,deadline:m['deadline'] as String,target:(m['target'] as num).toDouble(),saved:(m['saved'] as num).toDouble());
}
class Store {
  static Database? _db;
  static Future<Database> get db async {
    if(_db!=null)return _db!;
    final dir=await getDatabasesPath();
    _db=await openDatabase(p.join(dir,'meu_financeiro.db'),version:2,onUpgrade:(d,oldVersion,newVersion) async { if(oldVersion<2) await d.execute('ALTER TABLE transactions ADD COLUMN created_at TEXT'); },onCreate:(d,v) async {
      await d.execute('CREATE TABLE transactions(id INTEGER PRIMARY KEY AUTOINCREMENT,type TEXT NOT NULL,date TEXT NOT NULL,category TEXT NOT NULL,description TEXT NOT NULL,status TEXT NOT NULL,amount REAL NOT NULL,method TEXT,notes TEXT,created_at TEXT)');
      await d.execute('CREATE TABLE goals(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,deadline TEXT,target REAL NOT NULL,saved REAL NOT NULL DEFAULT 0)');
      await d.execute('CREATE TABLE categories(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,type TEXT NOT NULL,UNIQUE(name,type))');
      for(final c in defaults){await d.insert('categories',{'name':c.$1,'type':c.$2},conflictAlgorithm:ConflictAlgorithm.ignore);}
    });
    return _db!;
  }
  static const defaults=[('Benefício','Entrada'),('Salário','Entrada'),('Trabalho / serviço','Entrada'),('Publicidade / divulgação','Entrada'),('Parceria','Entrada'),('Venda','Entrada'),('Reembolso','Entrada'),('Outras entradas','Entrada'),('Moradia','Saída'),('Alimentação','Saída'),('Família','Saída'),('Transporte','Saída'),('Saúde','Saída'),('Academia','Saída'),('Assinaturas','Saída'),('Lazer','Saída'),('Compras pessoais','Saída'),('Educação','Saída'),('Outras despesas','Saída')];
  static Future<List<Tx>> txs() async => (await (await db).query('transactions',orderBy:'date DESC,id DESC')).map(Tx.fromMap).toList();
  static Future<List<Goal>> goals() async => (await (await db).query('goals',orderBy:'id DESC')).map(Goal.fromMap).toList();
  static Future<void> saveTx(Tx t) async {final d=await db;if(t.id==null){t.createdAt=nowBrazil().toIso8601String();t.id=await d.insert('transactions',t.toMap());}else{await d.update('transactions',t.toMap(),where:'id=?',whereArgs:[t.id]);}}
  static Future<void> deleteTx(int id) async { await (await db).delete('transactions',where:'id=?',whereArgs:[id]); }
  static Future<void> saveGoal(Goal g) async {final d=await db;if(g.id==null){g.id=await d.insert('goals',g.toMap());}else{await d.update('goals',g.toMap(),where:'id=?',whereArgs:[g.id]);}}
  static Future<void> deleteGoal(int id) async { await (await db).delete('goals',where:'id=?',whereArgs:[id]); }
  static Future<bool> addCategory(String name, String type) async {
    final normalizedName = name.trim();
    if (normalizedName.isEmpty) return false;
    final database = await db;
    final existing = await database.query(
      'categories',
      columns: ['name'],
      where: 'type = ?',
      whereArgs: [type],
    );
    final alreadyExists = existing.any(
      (row) => (row['name'] as String).trim().toLowerCase() ==
          normalizedName.toLowerCase(),
    );
    if (alreadyExists) return false;
    await database.insert('categories', {
      'name': normalizedName,
      'type': type,
    });
    return true;
  }
  static Future<List<String>> categories(String t) async => (await (await db).query('categories',columns:['name'],where:'type=?',whereArgs:[t],orderBy:'name')).map((e)=>e['name'] as String).toList();
  static Future<Map<String,dynamic>> backup() async {final d=await db;return {'format':'meu-financeiro-backup-v1','createdAt':nowBrazil().toIso8601String(),'transactions':await d.query('transactions'),'goals':await d.query('goals'),'categories':await d.query('categories')};}
  static Future<void> restore(Map<String,dynamic> data) async {
    if (data['format'] != 'meu-financeiro-backup-v1') {
      throw Exception('Arquivo de backup não reconhecido.');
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
          saved is! num || !saved.isFinite || saved < 0) {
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
      if (!categoryKeys.add('${type.toString()}::${name.trim().toLowerCase()}')) {
        throw Exception('O backup contém categorias repetidas.');
      }
      categories.add(row);
    }

    final availableCategories = categories
        .map((row) => '${row['type']}::${(row['name'] as String).trim().toLowerCase()}')
        .toSet();
    for (final row in transactions) {
      final key = '${row['type']}::${(row['category'] as String).trim().toLowerCase()}';
      if (!availableCategories.contains(key)) {
        throw Exception('Um lançamento usa uma categoria ausente no backup.');
      }
    }

    final d = await db;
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
    });
  }
}
class App extends StatefulWidget {const App({super.key});@override State<App> createState()=>_AppState();}
class _AppState extends State<App> {
 int tab=0; DateTime selected=nowBrazil(); List<Tx> txs=[];List<Goal> goals=[];bool loading=true,locked=false;String query='';String? loadError;
 @override void initState(){super.initState();_load();_checkPin();}
 Future<void> _checkPin() async {final prefs=await SharedPreferences.getInstance();if(prefs.getString('pin_hash')!=null&&mounted)setState(()=>locked=true);}
 Future<void> _load() async {
   if (mounted) setState(() { loading = true; loadError = null; });
   try {
     final loadedTxs = await Store.txs();
     final loadedGoals = await Store.goals();
     if (!mounted) return;
     setState(() {
       txs = loadedTxs;
       goals = loadedGoals;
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
 Future<void> addTx([Tx? old]) async {final result=await showDialog<Tx>(context:context,builder:(_)=>TxDialog(old:old));if(result!=null) await Store.saveTx(result);await refresh();}
 Future<void> addGoal([Goal? old]) async {final result=await showDialog<Goal>(context:context,builder:(_)=>GoalDialog(old:old));if(result!=null) await Store.saveGoal(result);await refresh();}
 Future<void> backup() async {
   try {
     final data = await Store.backup();
     final dir = await getApplicationDocumentsDirectory();
     final file = FileX('${dir.path}/meu-financeiro-backup-${day(nowBrazil())}.json');
     await file.write(jsonEncode(data));
     if (!mounted) return;
     await Share.shareXFiles(
       [XFile(file.path)],
       text: 'Backup do Meu Financeiro',
     );
   } catch (error, stackTrace) {
     debugPrint('Falha ao criar backup: $error\\n$stackTrace');
     if (mounted) msg(context, 'Não foi possível criar o backup. Tente novamente.');
   }
 }

 Future<void> restore() async {
   try {
     final pick = await FilePicker.platform.pickFiles(
       type: FileType.custom,
       allowedExtensions: ['json'],
       withData: true,
     );
     if (pick == null || !mounted) return;
     final bytes = pick.files.single.bytes;
     if (bytes == null) {
       throw Exception('Não foi possível ler o arquivo selecionado.');
     }
     final decoded = jsonDecode(utf8.decode(bytes));
     if (decoded is! Map<String, dynamic>) {
       throw Exception('Formato inválido.');
     }
     final confirm = await showDialog<bool>(
       context: context,
       builder: (dialogContext) => AlertDialog(
         title: const Text('Restaurar backup?'),
         content: const Text(
           'Os dados atuais serão substituídos pelos dados do arquivo. '
           'Faça um backup antes de continuar.',
         ),
         actions: [
           TextButton(
             onPressed: () => Navigator.pop(dialogContext, false),
             child: const Text('Cancelar'),
           ),
           FilledButton(
             onPressed: () => Navigator.pop(dialogContext, true),
             child: const Text('Restaurar'),
           ),
         ],
       ),
     );
     if (confirm != true || !mounted) return;
     await Store.restore(decoded);
     await refresh();
     if (mounted) msg(context, 'Backup restaurado com sucesso.');
   } catch (error, stackTrace) {
     debugPrint('Falha ao restaurar backup: $error\\n$stackTrace');
     if (mounted) {
       msg(context, 'Não foi possível restaurar o backup: $error');
     }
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
          'Meu Financeiro',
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
      floatingActionButton: tab == 1
          ? FloatingActionButton.extended(
              onPressed: () => addTx(),
              icon: const Icon(Icons.add),
              label: const Text('Lançamento'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
        selectedIndex: tab,
        onDestinationSelected: (value) => setState(() => tab = value),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            label: 'Início',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long),
            label: 'Lançamentos',
          ),
          NavigationDestination(
            icon: Icon(Icons.flag_outlined),
            label: 'Metas',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_graph),
            label: 'Análises',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            label: 'Ajustes',
          ),
        ],
      ),
    );
  }
  Widget dashboard() {
    final list = monthTx;
    final income = sum(list, 'Entrada', status: 'Recebido');
    final expenses = sum(list, 'Saída', status: 'Pago');
    final pending = sum(list, 'Saída', status: 'Pendente');
    final balance = income - expenses;

    return RefreshIndicator(
      onRefresh: refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Visão geral',
                      style: TextStyle(
                        color: navy,
                        fontSize: 25,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Acompanhe sua vida financeira',
                      style: TextStyle(color: Colors.black54),
                    ),
                  ],
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: IconButton(
                  tooltip: 'Exportar backup',
                  onPressed: backup,
                  icon: const Icon(Icons.cloud_upload_outlined, color: navy),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF172B49), Color(0xFF315FAE)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: navy.withOpacity(.16),
                  blurRadius: 20,
                  offset: const Offset(0, 9),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'SALDO DO MÊS',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),
                    const Icon(Icons.account_balance_wallet_outlined,
                        color: Colors.white70),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  brl.format(balance),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(child: metric('Entradas', income, Colors.white)),
                    const SizedBox(width: 12),
                    Expanded(child: metric('Saídas', expenses, Colors.white70)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Mês anterior',
                  onPressed: () => setState(
                    () => selected = DateTime(selected.year, selected.month - 1),
                  ),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    DateFormat('MMMM yyyy', 'pt_BR').format(selected),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: navy,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Próximo mês',
                  onPressed: () => setState(
                    () => selected = DateTime(selected.year, selected.month + 1),
                  ),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _dashboardMetric(
                  'Entradas',
                  income,
                  green,
                  Icons.south_west_rounded,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _dashboardMetric(
                  'Despesas',
                  expenses,
                  red,
                  Icons.north_east_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: blue.withOpacity(.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.pending_actions, color: blue),
              ),
              title: const Text(
                'Despesas pendentes',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${list.where((t) => t.type == "Saída" && t.status == "Pendente").length} lançamento(s)',
              ),
              trailing: Text(
                brl.format(pending),
                style: const TextStyle(
                  color: blue,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Movimentações recentes',
                  style: TextStyle(
                    color: navy,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => setState(() => tab = 1),
                child: const Text('Ver todas'),
              ),
            ],
          ),
          if (list.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Column(
                children: [
                  Icon(Icons.receipt_long_outlined, size: 34, color: Colors.black38),
                  SizedBox(height: 8),
                  Text(
                    'Nenhuma movimentação neste mês.',
                    style: TextStyle(color: Colors.black54),
                  ),
                ],
              ),
            )
          else
            ...list.take(6).map(txTile),
        ],
      ),
    );
  }

  Widget _dashboardMetric(
    String label,
    double value,
    Color color,
    IconData icon,
  ) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 10),
          Text(label, style: const TextStyle(color: Colors.black54)),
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
              ),
            ),
          ),
        ],
      ),
    );
  }
 Widget metric(String title,double value,Color color)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:const TextStyle(color:Colors.white70)),Text(brl.format(value),style:TextStyle(color:color,fontWeight:FontWeight.w800,fontSize:16))]);
 Widget txTile(Tx t) {
   final isIncome = t.type == 'Entrada';
   final color = isIncome ? green : red;
   final title = t.description.trim().isEmpty ? t.category : t.description;
   return Card(
     elevation: 0,
     color: Colors.white,
     margin: const EdgeInsets.only(bottom: 9),
     shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
     child: ListTile(
       onTap: () => addTx(t),
       contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
       leading: Container(
         width: 44, height: 44,
         decoration: BoxDecoration(color: color.withOpacity(.10), borderRadius: BorderRadius.circular(14)),
         child: Icon(isIncome ? Icons.south_west_rounded : Icons.north_east_rounded, color: color),
       ),
       title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, color: navy)),
       subtitle: Padding(
         padding: const EdgeInsets.only(top: 4),
         child: Text('${t.category} · ${DateFormat('dd/MM/yyyy').format(DateTime.parse(t.date))} · ${t.status}${t.createdAt == null ? '' : ' · Registrado ${formatBrazilTimestamp(t.createdAt!)}'}', maxLines: 1, overflow: TextOverflow.ellipsis),
       ),
       trailing: Text('${isIncome ? '+' : '−'} ${brl.format(t.amount)}', style: TextStyle(fontWeight: FontWeight.w800, color: color, fontSize: 13)),
     ),
   );
 }
 Widget transactions() {
   final filtered = txs.where((t) => ('${t.description} ${t.category} ${t.status}').toLowerCase().contains(query.toLowerCase())).toList();
   final income = filtered.where((t) => t.type == 'Entrada').length;
   final expenses = filtered.length - income;
   return Column(
     crossAxisAlignment: CrossAxisAlignment.start,
     children: [
       Padding(
         padding: const EdgeInsets.fromLTRB(18, 20, 18, 12),
         child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
           const Text('Lançamentos', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: navy)),
           const SizedBox(height: 4),
           Text('${filtered.length} movimentação(ões) encontradas', style: const TextStyle(color: Colors.black54)),
           const SizedBox(height: 16),
           Container(
             decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15)),
             child: TextField(
               decoration: InputDecoration(
                 prefixIcon: const Icon(Icons.search, color: blue),
                 hintText: 'Buscar por descrição, categoria ou situação',
                 hintStyle: const TextStyle(fontSize: 13),
                 border: InputBorder.none,
                 contentPadding: const EdgeInsets.symmetric(vertical: 16),
                 suffixIcon: query.isEmpty ? null : IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => query = '')),
               ),
               onChanged: (v) => setState(() => query = v),
             ),
           ),
           const SizedBox(height: 12),
           Row(children: [
             _transactionCount('$income', 'Entradas', green),
             const SizedBox(width: 9),
             _transactionCount('$expenses', 'Saídas', red),
           ]),
         ]),
       ),
       Expanded(
         child: filtered.isEmpty
           ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
               const Icon(Icons.search_off_rounded, size: 42, color: Colors.black26),
               const SizedBox(height: 10),
               const Text('Nenhum lançamento encontrado', style: TextStyle(fontWeight: FontWeight.w700, color: navy)),
               const SizedBox(height: 4),
               const Text('Tente outra busca ou adicione um lançamento.', style: TextStyle(color: Colors.black54)),
             ]))
           : ListView.builder(
               padding: const EdgeInsets.fromLTRB(14, 2, 14, 100),
               itemCount: filtered.length,
               itemBuilder: (_, i) => Dismissible(
                 key: ValueKey(filtered[i].id),
                 background: Container(color: red, alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 20), child: const Icon(Icons.delete_outline, color: Colors.white)),
                 direction: DismissDirection.endToStart,
                 confirmDismiss: (_) async {
                   final transaction = filtered[i];
                   return await showDialog<bool>(
                     context: context,
                     builder: (dialogContext) => AlertDialog(
                       title: const Text('Excluir lançamento?'),
                       content: Text('O lançamento "${transaction.description.trim().isEmpty ? transaction.category : transaction.description}" será removido permanentemente deste aparelho.'),
                       actions: [
                         TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
                         FilledButton(
                           style: FilledButton.styleFrom(backgroundColor: red),
                           onPressed: () => Navigator.pop(dialogContext, true),
                           child: const Text('Excluir'),
                         ),
                       ],
                     ),
                   ) ?? false;
                 },
                 onDismissed: (_) async {
                   await Store.deleteTx(filtered[i].id!);
                   await refresh();
                 },
                 child: txTile(filtered[i]),
               ),
             ),
       ),
     ],
   );
 }
 Widget _transactionCount(String count, String label, Color color) => Expanded(
   child: Container(
     padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
     decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(13)),
     child: Row(children: [
       Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
       const SizedBox(width: 7),
       Text(count, style: TextStyle(color: color, fontWeight: FontWeight.w800)),
       const SizedBox(width: 5),
       Expanded(child: Text(label, style: const TextStyle(color: Colors.black54, fontSize: 12), overflow: TextOverflow.ellipsis)),
     ]),
   ),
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

 Widget goalsPage() => ListView(
   padding: const EdgeInsets.all(16),
   children: [
     Row(
       children: [
         const Expanded(
           child: Text('Minhas metas', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
         ),
         FilledButton.icon(
           onPressed: () => addGoal(),
           icon: const Icon(Icons.add),
           label: const Text('Nova meta'),
         ),
       ],
     ),
     const SizedBox(height: 12),
     if (goals.isEmpty)
       const Center(
         child: Padding(
           padding: EdgeInsets.all(30),
           child: Text('Crie uma meta para acompanhar seu progresso.'),
         ),
       ),
     ...goals.map((goal) => Card(
       child: Padding(
         padding: const EdgeInsets.all(16),
         child: Column(
           crossAxisAlignment: CrossAxisAlignment.start,
           children: [
             Row(
               children: [
                 Expanded(
                   child: Text(
                     goal.name,
                     style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                   ),
                 ),
                 IconButton(
                   tooltip: 'Editar meta',
                   onPressed: () => addGoal(goal),
                   icon: const Icon(Icons.edit),
                 ),
                 IconButton(
                   tooltip: 'Excluir meta',
                   onPressed: () async {
                     final confirmed = await showDialog<bool>(
                       context: context,
                       builder: (dialogContext) => AlertDialog(
                         title: const Text('Excluir meta?'),
                         content: Text('A meta "${goal.name}" será removida permanentemente.'),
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
                     if (confirmed == true) {
                       try {
                         await Store.deleteGoal(goal.id!);
                         await refresh();
                       } catch (error, stackTrace) {
                         debugPrint('Falha ao excluir meta: $error');
                         debugPrintStack(stackTrace: stackTrace);
                         if (mounted) msg(context, 'Não foi possível excluir a meta.');
                       }
                     }
                   },
                   icon: const Icon(Icons.delete_outline),
                 ),
               ],
             ),
             LinearProgressIndicator(
               value: goal.target <= 0 ? 0 : (goal.saved / goal.target).clamp(0, 1).toDouble(),
             ),
             const SizedBox(height: 8),
             Text(
               '${brl.format(goal.saved)} de ${brl.format(goal.target)} · ${(goal.target <= 0 ? 0 : goal.saved / goal.target * 100).toStringAsFixed(0)}%',
             ),
             Align(
               alignment: Alignment.centerRight,
               child: TextButton.icon(
                 onPressed: () => _addToGoal(goal),
                 icon: const Icon(Icons.savings_outlined),
                 label: const Text('Guardar valor'),
               ),
             ),
           ],
         ),
       ),
     )),
   ],
 );
 Widget insights(){final list=monthTx;final inc=sum(list,'Entrada',status:'Recebido'),exp=sum(list,'Saída',status:'Pago'),pend=sum(list,'Saída',status:'Pendente');final now=nowBrazil();final isCurrentMonth=selected.year==now.year&&selected.month==now.month;final elapsedDays=isCurrentMonth?now.day:DateTime(selected.year,selected.month+1,0).day;final forecast=exp/max(1,elapsedDays)*DateTime(selected.year,selected.month+1,0).day;final groups=<String,double>{};for(final t in list.where((x)=>x.type=='Saída'&&x.status=='Pago')){groups[t.category]=(groups[t.category]??0)+t.amount;}final top=groups.entries.toList()..sort((a,b)=>b.value.compareTo(a.value));return ListView(padding:const EdgeInsets.all(16),children:[const Text('Inteligência financeira',style:TextStyle(fontSize:22,fontWeight:FontWeight.w800)),const SizedBox(height:12),metricCard('Entradas recebidas',inc,green),metricCard('Despesas pagas',exp,red),metricCard('Despesas pendentes',pend,blue),metricCard('Projeção de gastos do mês',forecast,navy),const SizedBox(height:16),const Text('Gastos por categoria',style:TextStyle(fontWeight:FontWeight.w800,fontSize:17)),...top.map((e)=>Card(child:ListTile(title:Text(e.key),trailing:Text(brl.format(e.value),style:const TextStyle(fontWeight:FontWeight.bold))))) ]);}
 Widget metricCard(String label,double value,Color c)=>Card(child:ListTile(title:Text(label),trailing:Text(brl.format(value),style:TextStyle(color:c,fontWeight:FontWeight.w800))));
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
 Widget settings()=>ListView(padding:const EdgeInsets.all(16),children:[
   const Text('Ajustes',style:TextStyle(fontSize:22,fontWeight:FontWeight.w800)),
   const SizedBox(height:8),
   Card(child:ListTile(leading:const Icon(Icons.category_outlined),title:const Text('Categorias'),subtitle:const Text('Crie categorias para entradas e despesas'),trailing:const Icon(Icons.chevron_right),onTap:manageCategories)),
   Card(child:ListTile(leading:const Icon(Icons.backup),title:const Text('Exportar backup'),subtitle:const Text('Salve uma cópia dos seus dados'),onTap:backup)),
   Card(child:ListTile(leading:const Icon(Icons.restore),title:const Text('Restaurar backup'),subtitle:const Text('Importar dados de um arquivo'),onTap:restore)),
   Card(child:ListTile(leading:const Icon(Icons.lock_outline),title:const Text('Configurar ou alterar PIN'),subtitle:const Text('Proteja a abertura do aplicativo'),onTap:()async{
     final c=TextEditingController();
     final v=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:const Text('PIN de 6 dígitos'),content:TextField(controller:c,keyboardType:TextInputType.number,inputFormatters:[FilteringTextInputFormatter.digitsOnly,LengthLimitingTextInputFormatter(6)],maxLength:6,obscureText:true,decoration:const InputDecoration(hintText:'Digite o novo PIN')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),FilledButton(onPressed:()=>Navigator.pop(ctx,c.text),child:const Text('Salvar'))]));
     if (v != null &&
         v.length == 6 &&
         v.codeUnits.every((unit) => unit >= 48 && unit <= 57)) {
       final prefs = await SharedPreferences.getInstance();
       await prefs.setString('pin_hash', sha256.convert(utf8.encode(v)).toString());
       if (mounted) msg(context, 'PIN atualizado.');
     } else if (v != null && mounted) {
       msg(context, 'O PIN precisa ter exatamente 6 números.');
     }
     c.dispose();
   })),
   const Padding(padding:EdgeInsets.all(12),child:Text('Os dados são armazenados localmente neste aparelho. Exporte backups regularmente. O PIN protege o acesso à interface, mas não criptografa o banco de dados.')),
 ]);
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
  late TextEditingController amount, description, notes;
  List<String> cats = [];
  Timer? autosaveTimer;
  int? draftId;
  bool autosaving = false;
  int editVersion = 0;
  int savedVersion = 0;

  @override
  void initState() {
    super.initState();
    final o = widget.old;
    type = o?.type ?? 'Saída';
    status = o?.status ?? 'Pago';
    date = o?.date ?? day(nowBrazil());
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
      if (mounted && request == categoryRequest) {
        msg(context, 'Não foi possível carregar as categorias.');
      }
    }
  }

  @override
  void dispose() {
    autosaveTimer?.cancel();
    amount.dispose();
    description.dispose();
    notes.dispose();
    super.dispose();
  }

  void normalizeAmount() {
    final value = parseMoney(amount.text);
    if (value != null && value >= 0) amount.value = TextEditingValue(text: moneyInputText(value), selection: TextSelection.collapsed(offset: moneyInputText(value).length));
    scheduleAutosave();
  }

  Future<bool> _flushAutosave() async {
    autosaveTimer?.cancel();
    while (autosaving) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (!mounted) return false;
    }

    while (mounted) {
      autosaveTimer?.cancel();
      final currentForm = form.currentState;
      if (currentForm == null || !currentForm.validate() || category.isEmpty) {
        return true;
      }
      final value = parseMoney(amount.text);
      if (value == null || value <= 0) return true;
      if (savedVersion >= editVersion && draftId != null) return true;

      final versionBeingSaved = editVersion;
      final draft = Tx(
        id: draftId,
        type: type,
        date: date.trim(),
        category: category,
        description: description.text.trim(),
        amount: value,
        status: status,
        notes: notes.text.trim(),
        createdAt: widget.old?.createdAt,
      );
      try {
        autosaving = true;
        await Store.saveTx(draft);
        draftId = draft.id;
        savedVersion = versionBeingSaved;
      } catch (error, stackTrace) {
        debugPrint('Falha ao concluir salvamento do lançamento: $error');
        debugPrintStack(stackTrace: stackTrace);
        if (mounted) msg(context, 'Não foi possível salvar. Tente novamente.');
        return false;
      } finally {
        autosaving = false;
      }

      if (savedVersion >= editVersion) return true;
    }
    return false;
  }

  void scheduleAutosave() {
    editVersion++;
    _queueAutosave();
  }

  void _queueAutosave() {
    autosaveTimer?.cancel();
    autosaveTimer = Timer(const Duration(milliseconds: 700), () async {
      if (!mounted) return;
      if (autosaving) {
        _queueAutosave();
        return;
      }
      final currentForm = form.currentState;
      if (currentForm == null || !currentForm.validate() || category.isEmpty) return;
      final value = parseMoney(amount.text);
      if (value == null || value <= 0) return;
      final versionBeingSaved = editVersion;
      autosaving = true;
      final draft = Tx(id: draftId, type: type, date: date.trim(), category: category, description: description.text.trim(), amount: value, status: status, notes: notes.text.trim(), createdAt: widget.old?.createdAt);
      try {
        await Store.saveTx(draft);
        draftId = draft.id;
        savedVersion = versionBeingSaved;
      } catch (error, stackTrace) {
        debugPrint('Falha ao salvar lançamento automaticamente: $error');
        debugPrintStack(stackTrace: stackTrace);
      } finally {
        autosaving = false;
        if (mounted && savedVersion < editVersion) _queueAutosave();
      }
    });
  }

  InputDecoration field(String label, IconData icon, {String? hint}) =>
      InputDecoration(labelText: label, hintText: hint, prefixIcon: Icon(icon),
        filled: true, fillColor: const Color(0xFFF5F7FB),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: blue, width: 1.5)));

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: Colors.white,
    surfaceTintColor: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
    titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 8),
    contentPadding: const EdgeInsets.fromLTRB(22, 8, 22, 8),
    actionsPadding: const EdgeInsets.fromLTRB(22, 8, 22, 20),
    title: Row(children: [
      Container(width: 44, height: 44, decoration: BoxDecoration(color: blue.withOpacity(.10), borderRadius: BorderRadius.circular(14)),
        child: Icon(widget.old == null ? Icons.add_card_rounded : Icons.edit_note_rounded, color: blue)),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.old == null ? 'Novo lançamento' : 'Editar lançamento', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: navy)),
        const SizedBox(height: 2),
        const Text('Preencha os detalhes da movimentação', style: TextStyle(fontSize: 11, color: Colors.black54, fontWeight: FontWeight.w400)),
      ])),
    ]),
    content: SizedBox(width: 420, child: SingleChildScrollView(child: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
      DropdownButtonFormField<String>(value: type, decoration: field('Tipo de movimentação', Icons.swap_vert_rounded),
        items: const [DropdownMenuItem(value: 'Entrada', child: Text('Entrada')), DropdownMenuItem(value: 'Saída', child: Text('Saída'))],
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
            scheduleAutosave();
          } catch (error, stackTrace) {
            debugPrint('Falha ao trocar categorias: $error');
            debugPrintStack(stackTrace: stackTrace);
            if (mounted && request == categoryRequest) {
              msg(context, 'Não foi possível carregar as categorias.');
            }
          }
        }),
      const SizedBox(height: 12),
      TextFormField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) => scheduleAutosave(),
        onEditingComplete: normalizeAmount,
        decoration: field('Valor', Icons.payments_outlined, hint: '0,00'),
        validator: (v) => parseMoney(v ?? '') == null || parseMoney(v ?? '')! <= 0 ? 'Informe um valor maior que zero' : null),
      const SizedBox(height: 12),
      TextFormField(controller: description, onChanged: (_) => scheduleAutosave(), decoration: field('Descrição', Icons.edit_outlined, hint: 'Ex.: Compra no mercado')),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(value: cats.contains(category) ? category : null, decoration: field('Categoria', Icons.category_outlined),
        items: cats.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) { category = v ?? ''; scheduleAutosave(); }),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(value: status, decoration: field('Situação', Icons.flag_outlined),
        items: (type == 'Entrada' ? ['Recebido', 'Pendente'] : ['Pago', 'Pendente']).map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) { status = v!; scheduleAutosave(); }),
      const SizedBox(height: 12),
      TextFormField(initialValue: date, decoration: field('Data da movimentação', Icons.calendar_today_outlined, hint: 'AAAA-MM-DD'),
        onChanged: (v) { date = v; scheduleAutosave(); }, validator: (v) => isValidIsoDate((v ?? '').trim()) ? null : 'Use uma data válida: AAAA-MM-DD'),
      const SizedBox(height: 12),
      TextFormField(controller: notes, maxLines: 2, onChanged: (_) => scheduleAutosave(), decoration: field('Observações (opcional)', Icons.notes_rounded)),
    ])))),
    actions: [
      OutlinedButton(onPressed: () async { if (await _flushAutosave() && mounted) Navigator.pop(context); }, style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13)), child: const Text('Concluir')),
      FilledButton.icon(onPressed: () async {
        if (!form.currentState!.validate() || category.isEmpty) return;
        if (!await _flushAutosave() || !mounted) return;
        Navigator.pop(context, Tx(id: draftId ?? widget.old?.id, type: type, date: date.trim(), category: category, description: description.text.trim(), amount: parseMoney(amount.text)!, status: status, notes: notes.text.trim(), createdAt: widget.old?.createdAt));
      },
        style: FilledButton.styleFrom(backgroundColor: blue, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13)),
        icon: const Icon(Icons.check_rounded, size: 18), label: const Text('Salvar lançamento')),
    ],
  );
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
    deadline = TextEditingController(text: o?.deadline ?? '');
  }

  @override
  void dispose() {
    autosaveTimer?.cancel();
    name.dispose();
    target.dispose();
    deadline.dispose();
    super.dispose();
  }

  void normalizeTarget() {
    final value = parseMoney(target.text);
    if (value != null && value >= 0) target.value = TextEditingValue(text: moneyInputText(value), selection: TextSelection.collapsed(offset: moneyInputText(value).length));
    scheduleAutosave();
  }

  Future<bool> _flushAutosave() async {
    autosaveTimer?.cancel();
    while (autosaving) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (!mounted) return false;
    }

    while (mounted) {
      autosaveTimer?.cancel();
      final currentForm = form.currentState;
      if (currentForm == null || !currentForm.validate()) return true;
      final value = parseMoney(target.text);
      if (value == null || value <= 0) return true;
      if (savedVersion >= editVersion && draftId != null) return true;

      final versionBeingSaved = editVersion;
      final draft = Goal(
        id: draftId,
        name: name.text.trim(),
        deadline: deadline.text.trim(),
        target: value,
        saved: widget.old?.saved ?? 0,
      );
      try {
        autosaving = true;
        await Store.saveGoal(draft);
        draftId = draft.id;
        savedVersion = versionBeingSaved;
      } catch (error, stackTrace) {
        debugPrint('Falha ao concluir salvamento da meta: $error');
        debugPrintStack(stackTrace: stackTrace);
        if (mounted) msg(context, 'Não foi possível salvar. Tente novamente.');
        return false;
      } finally {
        autosaving = false;
      }

      if (savedVersion >= editVersion) return true;
    }
    return false;
  }

  void scheduleAutosave() {
    editVersion++;
    _queueAutosave();
  }

  void _queueAutosave() {
    autosaveTimer?.cancel();
    autosaveTimer = Timer(const Duration(milliseconds: 700), () async {
      if (!mounted) return;
      if (autosaving) {
        _queueAutosave();
        return;
      }
      final currentForm = form.currentState;
      if (currentForm == null || !currentForm.validate()) return;
      final value = parseMoney(target.text);
      if (value == null || value <= 0) return;
      final versionBeingSaved = editVersion;
      autosaving = true;
      final draft = Goal(id: draftId, name: name.text.trim(), deadline: deadline.text.trim(), target: value, saved: widget.old?.saved ?? 0);
      try {
        await Store.saveGoal(draft);
        draftId = draft.id;
        savedVersion = versionBeingSaved;
      } catch (error, stackTrace) {
        debugPrint('Falha ao salvar meta automaticamente: $error');
        debugPrintStack(stackTrace: stackTrace);
      } finally {
        autosaving = false;
        if (mounted && savedVersion < editVersion) _queueAutosave();
      }
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: Colors.white,
    surfaceTintColor: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
    title: Row(children: [
      Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(color: green.withOpacity(.10), borderRadius: BorderRadius.circular(14)),
        child: const Icon(Icons.flag_rounded, color: green),
      ),
      const SizedBox(width: 12),
      Expanded(child: Text(widget.old == null ? 'Nova meta' : 'Editar meta', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: navy))),
    ]),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: name,
              onChanged: (_) => scheduleAutosave(),
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nome da meta', prefixIcon: Icon(Icons.track_changes_rounded)),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Informe o nome da meta' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: target,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => scheduleAutosave(),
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
              onChanged: (_) => scheduleAutosave(),
              decoration: const InputDecoration(labelText: 'Prazo (opcional)', hintText: 'AAAA-MM-DD', prefixIcon: Icon(Icons.event_outlined)),
              validator: (v) {
                final value = (v ?? '').trim();
                return value.isNotEmpty && !isValidIsoDate(value) ? 'Use uma data válida: AAAA-MM-DD' : null;
              },
            ),
          ]),
        ),
      ),
    ),
    actions: [
      OutlinedButton(
        onPressed: () async {
          if (await _flushAutosave() && mounted) Navigator.pop(context);
        },
        child: const Text('Concluir'),
      ),
      FilledButton.icon(
        onPressed: () async {
          if (!form.currentState!.validate()) return;
          if (!await _flushAutosave() || !mounted) return;
          Navigator.pop(context, Goal(
            id: draftId ?? widget.old?.id,
            name: name.text.trim(),
            deadline: deadline.text.trim(),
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

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: navy,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, color: Colors.white, size: 48),
                const SizedBox(height: 20),
                const Text(
                  'Meu Financeiro',
                  style: TextStyle(
                    color: Colors.white,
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
                  obscureText: true,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    errorText: error,
                    counterStyle: const TextStyle(color: Colors.white70),
                  ),
                ),
                FilledButton(
                  onPressed: () async {
                    final prefs = await SharedPreferences.getInstance();
                    final hash = sha256.convert(utf8.encode(c.text)).toString();
                    if (hash == prefs.getString('pin_hash')) {
                      widget.onUnlock();
                    } else {
                      setState(() => error = 'PIN incorreto');
                    }
                  },
                  child: const Text('Desbloquear'),
                ),
              ],
            ),
          ),
        ),
      );}
void msg(BuildContext c,String s)=>ScaffoldMessenger.of(c).showSnackBar(SnackBar(content:Text(s)));
class FileX{final String path;FileX(this.path);Future<void> write(String text)async{final f=File(path);await f.create(recursive:true);await f.writeAsString(text);}}
, '').replaceAll(RegExp(r'\\s+'), '');
  if (input.isEmpty) return null;

  late final String normalized;
  if (input.contains(',')) {
    final validBrazilian = RegExp(r'^(?:\\d+|\\d{1,3}(?:\\.\\d{3})+),\\d{1,2}

class Tx {
  int? id; String type, date, category, description, status, method, notes; String? createdAt;
  double amount;
  Tx({this.id, required this.type, required this.date, required this.category, required this.description, required this.status, required this.amount, this.method='', this.notes='', this.createdAt});
  Map<String,Object?> toMap()=>{'id':id,'type':type,'date':date,'category':category,'description':description,'status':status,'amount':amount,'method':method,'notes':notes,'created_at':createdAt};
  factory Tx.fromMap(Map<String,Object?> m)=>Tx(id:m['id'] as int?,type:m['type'] as String,date:m['date'] as String,category:m['category'] as String,description:m['description'] as String,status:m['status'] as String,amount:(m['amount'] as num).toDouble(),method:(m['method']??'') as String,notes:(m['notes']??'') as String,createdAt:m['created_at'] as String?);
}
class Goal {
  int? id; String name, deadline; double target, saved;
  Goal({this.id,required this.name,required this.deadline,required this.target,required this.saved});
    Map<String,Object?> toMap()=>{'id':id,'name':name,'deadline':deadline,'target':target,'saved':saved};
  factory Goal.fromMap(Map<String,Object?> m)=>Goal(id:m['id'] as int?,name:m['name'] as String,deadline:m['deadline'] as String,target:(m['target'] as num).toDouble(),saved:(m['saved'] as num).toDouble());
}
class Store {
  static Database? _db;
  static Future<Database> get db async {
    if(_db!=null)return _db!;
    final dir=await getDatabasesPath();
    _db=await openDatabase(p.join(dir,'meu_financeiro.db'),version:2,onUpgrade:(d,oldVersion,newVersion) async { if(oldVersion<2) await d.execute('ALTER TABLE transactions ADD COLUMN created_at TEXT'); },onCreate:(d,v) async {
      await d.execute('CREATE TABLE transactions(id INTEGER PRIMARY KEY AUTOINCREMENT,type TEXT NOT NULL,date TEXT NOT NULL,category TEXT NOT NULL,description TEXT NOT NULL,status TEXT NOT NULL,amount REAL NOT NULL,method TEXT,notes TEXT,created_at TEXT)');
      await d.execute('CREATE TABLE goals(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,deadline TEXT,target REAL NOT NULL,saved REAL NOT NULL DEFAULT 0)');
      await d.execute('CREATE TABLE categories(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,type TEXT NOT NULL,UNIQUE(name,type))');
      for(final c in defaults){await d.insert('categories',{'name':c.$1,'type':c.$2},conflictAlgorithm:ConflictAlgorithm.ignore);}
    });
    return _db!;
  }
  static const defaults=[('Benefício','Entrada'),('Salário','Entrada'),('Trabalho / serviço','Entrada'),('Publicidade / divulgação','Entrada'),('Parceria','Entrada'),('Venda','Entrada'),('Reembolso','Entrada'),('Outras entradas','Entrada'),('Moradia','Saída'),('Alimentação','Saída'),('Família','Saída'),('Transporte','Saída'),('Saúde','Saída'),('Academia','Saída'),('Assinaturas','Saída'),('Lazer','Saída'),('Compras pessoais','Saída'),('Educação','Saída'),('Outras despesas','Saída')];
  static Future<List<Tx>> txs() async => (await (await db).query('transactions',orderBy:'date DESC,id DESC')).map(Tx.fromMap).toList();
  static Future<List<Goal>> goals() async => (await (await db).query('goals',orderBy:'id DESC')).map(Goal.fromMap).toList();
  static Future<void> saveTx(Tx t) async {final d=await db;if(t.id==null){t.createdAt=nowBrazil().toIso8601String();t.id=await d.insert('transactions',t.toMap());}else{await d.update('transactions',t.toMap(),where:'id=?',whereArgs:[t.id]);}}
  static Future<void> deleteTx(int id) async { await (await db).delete('transactions',where:'id=?',whereArgs:[id]); }
  static Future<void> saveGoal(Goal g) async {final d=await db;if(g.id==null){g.id=await d.insert('goals',g.toMap());}else{await d.update('goals',g.toMap(),where:'id=?',whereArgs:[g.id]);}}
  static Future<void> deleteGoal(int id) async { await (await db).delete('goals',where:'id=?',whereArgs:[id]); }
  static Future<bool> addCategory(String name, String type) async {
    final normalizedName = name.trim();
    if (normalizedName.isEmpty) return false;
    final database = await db;
    final existing = await database.query(
      'categories',
      columns: ['name'],
      where: 'type = ?',
      whereArgs: [type],
    );
    final alreadyExists = existing.any(
      (row) => (row['name'] as String).trim().toLowerCase() ==
          normalizedName.toLowerCase(),
    );
    if (alreadyExists) return false;
    await database.insert('categories', {
      'name': normalizedName,
      'type': type,
    });
    return true;
  }
  static Future<List<String>> categories(String t) async => (await (await db).query('categories',columns:['name'],where:'type=?',whereArgs:[t],orderBy:'name')).map((e)=>e['name'] as String).toList();
  static Future<Map<String,dynamic>> backup() async {final d=await db;return {'format':'meu-financeiro-backup-v1','createdAt':nowBrazil().toIso8601String(),'transactions':await d.query('transactions'),'goals':await d.query('goals'),'categories':await d.query('categories')};}
  static Future<void> restore(Map<String,dynamic> data) async {
    if (data['format'] != 'meu-financeiro-backup-v1') {
      throw Exception('Arquivo de backup não reconhecido.');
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
          saved is! num || !saved.isFinite || saved < 0) {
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
      if (!categoryKeys.add('${type.toString()}::${name.trim().toLowerCase()}')) {
        throw Exception('O backup contém categorias repetidas.');
      }
      categories.add(row);
    }

    final availableCategories = categories
        .map((row) => '${row['type']}::${(row['name'] as String).trim().toLowerCase()}')
        .toSet();
    for (final row in transactions) {
      final key = '${row['type']}::${(row['category'] as String).trim().toLowerCase()}';
      if (!availableCategories.contains(key)) {
        throw Exception('Um lançamento usa uma categoria ausente no backup.');
      }
    }

    final d = await db;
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
    });
  }
}
class App extends StatefulWidget {const App({super.key});@override State<App> createState()=>_AppState();}
class _AppState extends State<App> {
 int tab=0; DateTime selected=nowBrazil(); List<Tx> txs=[];List<Goal> goals=[];bool loading=true,locked=false;String query='';String? loadError;
 @override void initState(){super.initState();_load();_checkPin();}
 Future<void> _checkPin() async {final prefs=await SharedPreferences.getInstance();if(prefs.getString('pin_hash')!=null&&mounted)setState(()=>locked=true);}
 Future<void> _load() async {
   if (mounted) setState(() { loading = true; loadError = null; });
   try {
     final loadedTxs = await Store.txs();
     final loadedGoals = await Store.goals();
     if (!mounted) return;
     setState(() {
       txs = loadedTxs;
       goals = loadedGoals;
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
 Future<void> addTx([Tx? old]) async {final result=await showDialog<Tx>(context:context,builder:(_)=>TxDialog(old:old));if(result!=null) await Store.saveTx(result);await refresh();}
 Future<void> addGoal([Goal? old]) async {final result=await showDialog<Goal>(context:context,builder:(_)=>GoalDialog(old:old));if(result!=null) await Store.saveGoal(result);await refresh();}
 Future<void> backup() async {
   try {
     final data = await Store.backup();
     final dir = await getApplicationDocumentsDirectory();
     final file = FileX('${dir.path}/meu-financeiro-backup-${day(nowBrazil())}.json');
     await file.write(jsonEncode(data));
     if (!mounted) return;
     await Share.shareXFiles(
       [XFile(file.path)],
       text: 'Backup do Meu Financeiro',
     );
   } catch (error, stackTrace) {
     debugPrint('Falha ao criar backup: $error\\n$stackTrace');
     if (mounted) msg(context, 'Não foi possível criar o backup. Tente novamente.');
   }
 }

 Future<void> restore() async {
   try {
     final pick = await FilePicker.platform.pickFiles(
       type: FileType.custom,
       allowedExtensions: ['json'],
       withData: true,
     );
     if (pick == null || !mounted) return;
     final bytes = pick.files.single.bytes;
     if (bytes == null) {
       throw Exception('Não foi possível ler o arquivo selecionado.');
     }
     final decoded = jsonDecode(utf8.decode(bytes));
     if (decoded is! Map<String, dynamic>) {
       throw Exception('Formato inválido.');
     }
     final confirm = await showDialog<bool>(
       context: context,
       builder: (dialogContext) => AlertDialog(
         title: const Text('Restaurar backup?'),
         content: const Text(
           'Os dados atuais serão substituídos pelos dados do arquivo. '
           'Faça um backup antes de continuar.',
         ),
         actions: [
           TextButton(
             onPressed: () => Navigator.pop(dialogContext, false),
             child: const Text('Cancelar'),
           ),
           FilledButton(
             onPressed: () => Navigator.pop(dialogContext, true),
             child: const Text('Restaurar'),
           ),
         ],
       ),
     );
     if (confirm != true || !mounted) return;
     await Store.restore(decoded);
     await refresh();
     if (mounted) msg(context, 'Backup restaurado com sucesso.');
   } catch (error, stackTrace) {
     debugPrint('Falha ao restaurar backup: $error\\n$stackTrace');
     if (mounted) {
       msg(context, 'Não foi possível restaurar o backup: $error');
     }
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
          'Meu Financeiro',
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
      floatingActionButton: tab == 1
          ? FloatingActionButton.extended(
              onPressed: () => addTx(),
              icon: const Icon(Icons.add),
              label: const Text('Lançamento'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
        selectedIndex: tab,
        onDestinationSelected: (value) => setState(() => tab = value),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            label: 'Início',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long),
            label: 'Lançamentos',
          ),
          NavigationDestination(
            icon: Icon(Icons.flag_outlined),
            label: 'Metas',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_graph),
            label: 'Análises',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            label: 'Ajustes',
          ),
        ],
      ),
    );
  }
  Widget dashboard() {
    final list = monthTx;
    final income = sum(list, 'Entrada', status: 'Recebido');
    final expenses = sum(list, 'Saída', status: 'Pago');
    final pending = sum(list, 'Saída', status: 'Pendente');
    final balance = income - expenses;

    return RefreshIndicator(
      onRefresh: refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Visão geral',
                      style: TextStyle(
                        color: navy,
                        fontSize: 25,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Acompanhe sua vida financeira',
                      style: TextStyle(color: Colors.black54),
                    ),
                  ],
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: IconButton(
                  tooltip: 'Exportar backup',
                  onPressed: backup,
                  icon: const Icon(Icons.cloud_upload_outlined, color: navy),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF172B49), Color(0xFF315FAE)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: navy.withOpacity(.16),
                  blurRadius: 20,
                  offset: const Offset(0, 9),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'SALDO DO MÊS',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),
                    const Icon(Icons.account_balance_wallet_outlined,
                        color: Colors.white70),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  brl.format(balance),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(child: metric('Entradas', income, Colors.white)),
                    const SizedBox(width: 12),
                    Expanded(child: metric('Saídas', expenses, Colors.white70)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Mês anterior',
                  onPressed: () => setState(
                    () => selected = DateTime(selected.year, selected.month - 1),
                  ),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    DateFormat('MMMM yyyy', 'pt_BR').format(selected),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: navy,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Próximo mês',
                  onPressed: () => setState(
                    () => selected = DateTime(selected.year, selected.month + 1),
                  ),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _dashboardMetric(
                  'Entradas',
                  income,
                  green,
                  Icons.south_west_rounded,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _dashboardMetric(
                  'Despesas',
                  expenses,
                  red,
                  Icons.north_east_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: blue.withOpacity(.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.pending_actions, color: blue),
              ),
              title: const Text(
                'Despesas pendentes',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${list.where((t) => t.type == "Saída" && t.status == "Pendente").length} lançamento(s)',
              ),
              trailing: Text(
                brl.format(pending),
                style: const TextStyle(
                  color: blue,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Movimentações recentes',
                  style: TextStyle(
                    color: navy,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => setState(() => tab = 1),
                child: const Text('Ver todas'),
              ),
            ],
          ),
          if (list.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Column(
                children: [
                  Icon(Icons.receipt_long_outlined, size: 34, color: Colors.black38),
                  SizedBox(height: 8),
                  Text(
                    'Nenhuma movimentação neste mês.',
                    style: TextStyle(color: Colors.black54),
                  ),
                ],
              ),
            )
          else
            ...list.take(6).map(txTile),
        ],
      ),
    );
  }

  Widget _dashboardMetric(
    String label,
    double value,
    Color color,
    IconData icon,
  ) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 10),
          Text(label, style: const TextStyle(color: Colors.black54)),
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
              ),
            ),
          ),
        ],
      ),
    );
  }
 Widget metric(String title,double value,Color color)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:const TextStyle(color:Colors.white70)),Text(brl.format(value),style:TextStyle(color:color,fontWeight:FontWeight.w800,fontSize:16))]);
 Widget txTile(Tx t) {
   final isIncome = t.type == 'Entrada';
   final color = isIncome ? green : red;
   final title = t.description.trim().isEmpty ? t.category : t.description;
   return Card(
     elevation: 0,
     color: Colors.white,
     margin: const EdgeInsets.only(bottom: 9),
     shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
     child: ListTile(
       onTap: () => addTx(t),
       contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
       leading: Container(
         width: 44, height: 44,
         decoration: BoxDecoration(color: color.withOpacity(.10), borderRadius: BorderRadius.circular(14)),
         child: Icon(isIncome ? Icons.south_west_rounded : Icons.north_east_rounded, color: color),
       ),
       title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, color: navy)),
       subtitle: Padding(
         padding: const EdgeInsets.only(top: 4),
         child: Text('${t.category} · ${DateFormat('dd/MM/yyyy').format(DateTime.parse(t.date))} · ${t.status}${t.createdAt == null ? '' : ' · Registrado ${formatBrazilTimestamp(t.createdAt!)}'}', maxLines: 1, overflow: TextOverflow.ellipsis),
       ),
       trailing: Text('${isIncome ? '+' : '−'} ${brl.format(t.amount)}', style: TextStyle(fontWeight: FontWeight.w800, color: color, fontSize: 13)),
     ),
   );
 }
 Widget transactions() {
   final filtered = txs.where((t) => ('${t.description} ${t.category} ${t.status}').toLowerCase().contains(query.toLowerCase())).toList();
   final income = filtered.where((t) => t.type == 'Entrada').length;
   final expenses = filtered.length - income;
   return Column(
     crossAxisAlignment: CrossAxisAlignment.start,
     children: [
       Padding(
         padding: const EdgeInsets.fromLTRB(18, 20, 18, 12),
         child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
           const Text('Lançamentos', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: navy)),
           const SizedBox(height: 4),
           Text('${filtered.length} movimentação(ões) encontradas', style: const TextStyle(color: Colors.black54)),
           const SizedBox(height: 16),
           Container(
             decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15)),
             child: TextField(
               decoration: InputDecoration(
                 prefixIcon: const Icon(Icons.search, color: blue),
                 hintText: 'Buscar por descrição, categoria ou situação',
                 hintStyle: const TextStyle(fontSize: 13),
                 border: InputBorder.none,
                 contentPadding: const EdgeInsets.symmetric(vertical: 16),
                 suffixIcon: query.isEmpty ? null : IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => query = '')),
               ),
               onChanged: (v) => setState(() => query = v),
             ),
           ),
           const SizedBox(height: 12),
           Row(children: [
             _transactionCount('$income', 'Entradas', green),
             const SizedBox(width: 9),
             _transactionCount('$expenses', 'Saídas', red),
           ]),
         ]),
       ),
       Expanded(
         child: filtered.isEmpty
           ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
               const Icon(Icons.search_off_rounded, size: 42, color: Colors.black26),
               const SizedBox(height: 10),
               const Text('Nenhum lançamento encontrado', style: TextStyle(fontWeight: FontWeight.w700, color: navy)),
               const SizedBox(height: 4),
               const Text('Tente outra busca ou adicione um lançamento.', style: TextStyle(color: Colors.black54)),
             ]))
           : ListView.builder(
               padding: const EdgeInsets.fromLTRB(14, 2, 14, 100),
               itemCount: filtered.length,
               itemBuilder: (_, i) => Dismissible(
                 key: ValueKey(filtered[i].id),
                 background: Container(color: red, alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 20), child: const Icon(Icons.delete_outline, color: Colors.white)),
                 direction: DismissDirection.endToStart,
                 confirmDismiss: (_) async {
                   final transaction = filtered[i];
                   return await showDialog<bool>(
                     context: context,
                     builder: (dialogContext) => AlertDialog(
                       title: const Text('Excluir lançamento?'),
                       content: Text('O lançamento "${transaction.description.trim().isEmpty ? transaction.category : transaction.description}" será removido permanentemente deste aparelho.'),
                       actions: [
                         TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
                         FilledButton(
                           style: FilledButton.styleFrom(backgroundColor: red),
                           onPressed: () => Navigator.pop(dialogContext, true),
                           child: const Text('Excluir'),
                         ),
                       ],
                     ),
                   ) ?? false;
                 },
                 onDismissed: (_) async {
                   await Store.deleteTx(filtered[i].id!);
                   await refresh();
                 },
                 child: txTile(filtered[i]),
               ),
             ),
       ),
     ],
   );
 }
 Widget _transactionCount(String count, String label, Color color) => Expanded(
   child: Container(
     padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
     decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(13)),
     child: Row(children: [
       Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
       const SizedBox(width: 7),
       Text(count, style: TextStyle(color: color, fontWeight: FontWeight.w800)),
       const SizedBox(width: 5),
       Expanded(child: Text(label, style: const TextStyle(color: Colors.black54, fontSize: 12), overflow: TextOverflow.ellipsis)),
     ]),
   ),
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

 Widget goalsPage() => ListView(
   padding: const EdgeInsets.all(16),
   children: [
     Row(
       children: [
         const Expanded(
           child: Text('Minhas metas', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
         ),
         FilledButton.icon(
           onPressed: () => addGoal(),
           icon: const Icon(Icons.add),
           label: const Text('Nova meta'),
         ),
       ],
     ),
     const SizedBox(height: 12),
     if (goals.isEmpty)
       const Center(
         child: Padding(
           padding: EdgeInsets.all(30),
           child: Text('Crie uma meta para acompanhar seu progresso.'),
         ),
       ),
     ...goals.map((goal) => Card(
       child: Padding(
         padding: const EdgeInsets.all(16),
         child: Column(
           crossAxisAlignment: CrossAxisAlignment.start,
           children: [
             Row(
               children: [
                 Expanded(
                   child: Text(
                     goal.name,
                     style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                   ),
                 ),
                 IconButton(
                   tooltip: 'Editar meta',
                   onPressed: () => addGoal(goal),
                   icon: const Icon(Icons.edit),
                 ),
                 IconButton(
                   tooltip: 'Excluir meta',
                   onPressed: () async {
                     final confirmed = await showDialog<bool>(
                       context: context,
                       builder: (dialogContext) => AlertDialog(
                         title: const Text('Excluir meta?'),
                         content: Text('A meta "${goal.name}" será removida permanentemente.'),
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
                     if (confirmed == true) {
                       try {
                         await Store.deleteGoal(goal.id!);
                         await refresh();
                       } catch (error, stackTrace) {
                         debugPrint('Falha ao excluir meta: $error');
                         debugPrintStack(stackTrace: stackTrace);
                         if (mounted) msg(context, 'Não foi possível excluir a meta.');
                       }
                     }
                   },
                   icon: const Icon(Icons.delete_outline),
                 ),
               ],
             ),
             LinearProgressIndicator(
               value: goal.target <= 0 ? 0 : (goal.saved / goal.target).clamp(0, 1).toDouble(),
             ),
             const SizedBox(height: 8),
             Text(
               '${brl.format(goal.saved)} de ${brl.format(goal.target)} · ${(goal.target <= 0 ? 0 : goal.saved / goal.target * 100).toStringAsFixed(0)}%',
             ),
             Align(
               alignment: Alignment.centerRight,
               child: TextButton.icon(
                 onPressed: () => _addToGoal(goal),
                 icon: const Icon(Icons.savings_outlined),
                 label: const Text('Guardar valor'),
               ),
             ),
           ],
         ),
       ),
     )),
   ],
 );
 Widget insights(){final list=monthTx;final inc=sum(list,'Entrada',status:'Recebido'),exp=sum(list,'Saída',status:'Pago'),pend=sum(list,'Saída',status:'Pendente');final now=nowBrazil();final isCurrentMonth=selected.year==now.year&&selected.month==now.month;final elapsedDays=isCurrentMonth?now.day:DateTime(selected.year,selected.month+1,0).day;final forecast=exp/max(1,elapsedDays)*DateTime(selected.year,selected.month+1,0).day;final groups=<String,double>{};for(final t in list.where((x)=>x.type=='Saída'&&x.status=='Pago')){groups[t.category]=(groups[t.category]??0)+t.amount;}final top=groups.entries.toList()..sort((a,b)=>b.value.compareTo(a.value));return ListView(padding:const EdgeInsets.all(16),children:[const Text('Inteligência financeira',style:TextStyle(fontSize:22,fontWeight:FontWeight.w800)),const SizedBox(height:12),metricCard('Entradas recebidas',inc,green),metricCard('Despesas pagas',exp,red),metricCard('Despesas pendentes',pend,blue),metricCard('Projeção de gastos do mês',forecast,navy),const SizedBox(height:16),const Text('Gastos por categoria',style:TextStyle(fontWeight:FontWeight.w800,fontSize:17)),...top.map((e)=>Card(child:ListTile(title:Text(e.key),trailing:Text(brl.format(e.value),style:const TextStyle(fontWeight:FontWeight.bold))))) ]);}
 Widget metricCard(String label,double value,Color c)=>Card(child:ListTile(title:Text(label),trailing:Text(brl.format(value),style:TextStyle(color:c,fontWeight:FontWeight.w800))));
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
 Widget settings()=>ListView(padding:const EdgeInsets.all(16),children:[
   const Text('Ajustes',style:TextStyle(fontSize:22,fontWeight:FontWeight.w800)),
   const SizedBox(height:8),
   Card(child:ListTile(leading:const Icon(Icons.category_outlined),title:const Text('Categorias'),subtitle:const Text('Crie categorias para entradas e despesas'),trailing:const Icon(Icons.chevron_right),onTap:manageCategories)),
   Card(child:ListTile(leading:const Icon(Icons.backup),title:const Text('Exportar backup'),subtitle:const Text('Salve uma cópia dos seus dados'),onTap:backup)),
   Card(child:ListTile(leading:const Icon(Icons.restore),title:const Text('Restaurar backup'),subtitle:const Text('Importar dados de um arquivo'),onTap:restore)),
   Card(child:ListTile(leading:const Icon(Icons.lock_outline),title:const Text('Configurar ou alterar PIN'),subtitle:const Text('Proteja a abertura do aplicativo'),onTap:()async{
     final c=TextEditingController();
     final v=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:const Text('PIN de 6 dígitos'),content:TextField(controller:c,keyboardType:TextInputType.number,inputFormatters:[FilteringTextInputFormatter.digitsOnly,LengthLimitingTextInputFormatter(6)],maxLength:6,obscureText:true,decoration:const InputDecoration(hintText:'Digite o novo PIN')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),FilledButton(onPressed:()=>Navigator.pop(ctx,c.text),child:const Text('Salvar'))]));
     if (v != null &&
         v.length == 6 &&
         v.codeUnits.every((unit) => unit >= 48 && unit <= 57)) {
       final prefs = await SharedPreferences.getInstance();
       await prefs.setString('pin_hash', sha256.convert(utf8.encode(v)).toString());
       if (mounted) msg(context, 'PIN atualizado.');
     } else if (v != null && mounted) {
       msg(context, 'O PIN precisa ter exatamente 6 números.');
     }
     c.dispose();
   })),
   const Padding(padding:EdgeInsets.all(12),child:Text('Os dados são armazenados localmente neste aparelho. Exporte backups regularmente. O PIN protege o acesso à interface, mas não criptografa o banco de dados.')),
 ]);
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
  late TextEditingController amount, description, notes;
  List<String> cats = [];
  Timer? autosaveTimer;
  int? draftId;
  bool autosaving = false;
  int editVersion = 0;
  int savedVersion = 0;

  @override
  void initState() {
    super.initState();
    final o = widget.old;
    type = o?.type ?? 'Saída';
    status = o?.status ?? 'Pago';
    date = o?.date ?? day(nowBrazil());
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
      if (mounted && request == categoryRequest) {
        msg(context, 'Não foi possível carregar as categorias.');
      }
    }
  }

  @override
  void dispose() {
    autosaveTimer?.cancel();
    amount.dispose();
    description.dispose();
    notes.dispose();
    super.dispose();
  }

  void normalizeAmount() {
    final value = parseMoney(amount.text);
    if (value != null && value >= 0) amount.value = TextEditingValue(text: moneyInputText(value), selection: TextSelection.collapsed(offset: moneyInputText(value).length));
    scheduleAutosave();
  }

  Future<bool> _flushAutosave() async {
    autosaveTimer?.cancel();
    while (autosaving) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (!mounted) return false;
    }

    while (mounted) {
      autosaveTimer?.cancel();
      final currentForm = form.currentState;
      if (currentForm == null || !currentForm.validate() || category.isEmpty) {
        return true;
      }
      final value = parseMoney(amount.text);
      if (value == null || value <= 0) return true;
      if (savedVersion >= editVersion && draftId != null) return true;

      final versionBeingSaved = editVersion;
      final draft = Tx(
        id: draftId,
        type: type,
        date: date.trim(),
        category: category,
        description: description.text.trim(),
        amount: value,
        status: status,
        notes: notes.text.trim(),
        createdAt: widget.old?.createdAt,
      );
      try {
        autosaving = true;
        await Store.saveTx(draft);
        draftId = draft.id;
        savedVersion = versionBeingSaved;
      } catch (error, stackTrace) {
        debugPrint('Falha ao concluir salvamento do lançamento: $error');
        debugPrintStack(stackTrace: stackTrace);
        if (mounted) msg(context, 'Não foi possível salvar. Tente novamente.');
        return false;
      } finally {
        autosaving = false;
      }

      if (savedVersion >= editVersion) return true;
    }
    return false;
  }

  void scheduleAutosave() {
    editVersion++;
    _queueAutosave();
  }

  void _queueAutosave() {
    autosaveTimer?.cancel();
    autosaveTimer = Timer(const Duration(milliseconds: 700), () async {
      if (!mounted) return;
      if (autosaving) {
        _queueAutosave();
        return;
      }
      final currentForm = form.currentState;
      if (currentForm == null || !currentForm.validate() || category.isEmpty) return;
      final value = parseMoney(amount.text);
      if (value == null || value <= 0) return;
      final versionBeingSaved = editVersion;
      autosaving = true;
      final draft = Tx(id: draftId, type: type, date: date.trim(), category: category, description: description.text.trim(), amount: value, status: status, notes: notes.text.trim(), createdAt: widget.old?.createdAt);
      try {
        await Store.saveTx(draft);
        draftId = draft.id;
        savedVersion = versionBeingSaved;
      } catch (error, stackTrace) {
        debugPrint('Falha ao salvar lançamento automaticamente: $error');
        debugPrintStack(stackTrace: stackTrace);
      } finally {
        autosaving = false;
        if (mounted && savedVersion < editVersion) _queueAutosave();
      }
    });
  }

  InputDecoration field(String label, IconData icon, {String? hint}) =>
      InputDecoration(labelText: label, hintText: hint, prefixIcon: Icon(icon),
        filled: true, fillColor: const Color(0xFFF5F7FB),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: blue, width: 1.5)));

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: Colors.white,
    surfaceTintColor: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
    titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 8),
    contentPadding: const EdgeInsets.fromLTRB(22, 8, 22, 8),
    actionsPadding: const EdgeInsets.fromLTRB(22, 8, 22, 20),
    title: Row(children: [
      Container(width: 44, height: 44, decoration: BoxDecoration(color: blue.withOpacity(.10), borderRadius: BorderRadius.circular(14)),
        child: Icon(widget.old == null ? Icons.add_card_rounded : Icons.edit_note_rounded, color: blue)),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.old == null ? 'Novo lançamento' : 'Editar lançamento', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: navy)),
        const SizedBox(height: 2),
        const Text('Preencha os detalhes da movimentação', style: TextStyle(fontSize: 11, color: Colors.black54, fontWeight: FontWeight.w400)),
      ])),
    ]),
    content: SizedBox(width: 420, child: SingleChildScrollView(child: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
      DropdownButtonFormField<String>(value: type, decoration: field('Tipo de movimentação', Icons.swap_vert_rounded),
        items: const [DropdownMenuItem(value: 'Entrada', child: Text('Entrada')), DropdownMenuItem(value: 'Saída', child: Text('Saída'))],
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
            scheduleAutosave();
          } catch (error, stackTrace) {
            debugPrint('Falha ao trocar categorias: $error');
            debugPrintStack(stackTrace: stackTrace);
            if (mounted && request == categoryRequest) {
              msg(context, 'Não foi possível carregar as categorias.');
            }
          }
        }),
      const SizedBox(height: 12),
      TextFormField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) => scheduleAutosave(),
        onEditingComplete: normalizeAmount,
        decoration: field('Valor', Icons.payments_outlined, hint: '0,00'),
        validator: (v) => parseMoney(v ?? '') == null || parseMoney(v ?? '')! <= 0 ? 'Informe um valor maior que zero' : null),
      const SizedBox(height: 12),
      TextFormField(controller: description, onChanged: (_) => scheduleAutosave(), decoration: field('Descrição', Icons.edit_outlined, hint: 'Ex.: Compra no mercado')),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(value: cats.contains(category) ? category : null, decoration: field('Categoria', Icons.category_outlined),
        items: cats.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) { category = v ?? ''; scheduleAutosave(); }),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(value: status, decoration: field('Situação', Icons.flag_outlined),
        items: (type == 'Entrada' ? ['Recebido', 'Pendente'] : ['Pago', 'Pendente']).map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) { status = v!; scheduleAutosave(); }),
      const SizedBox(height: 12),
      TextFormField(initialValue: date, decoration: field('Data da movimentação', Icons.calendar_today_outlined, hint: 'AAAA-MM-DD'),
        onChanged: (v) { date = v; scheduleAutosave(); }, validator: (v) => isValidIsoDate((v ?? '').trim()) ? null : 'Use uma data válida: AAAA-MM-DD'),
      const SizedBox(height: 12),
      TextFormField(controller: notes, maxLines: 2, onChanged: (_) => scheduleAutosave(), decoration: field('Observações (opcional)', Icons.notes_rounded)),
    ])))),
    actions: [
      OutlinedButton(onPressed: () async { if (await _flushAutosave() && mounted) Navigator.pop(context); }, style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13)), child: const Text('Concluir')),
      FilledButton.icon(onPressed: () async {
        if (!form.currentState!.validate() || category.isEmpty) return;
        if (!await _flushAutosave() || !mounted) return;
        Navigator.pop(context, Tx(id: draftId ?? widget.old?.id, type: type, date: date.trim(), category: category, description: description.text.trim(), amount: parseMoney(amount.text)!, status: status, notes: notes.text.trim(), createdAt: widget.old?.createdAt));
      },
        style: FilledButton.styleFrom(backgroundColor: blue, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13)),
        icon: const Icon(Icons.check_rounded, size: 18), label: const Text('Salvar lançamento')),
    ],
  );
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
    deadline = TextEditingController(text: o?.deadline ?? '');
  }

  @override
  void dispose() {
    autosaveTimer?.cancel();
    name.dispose();
    target.dispose();
    deadline.dispose();
    super.dispose();
  }

  void normalizeTarget() {
    final value = parseMoney(target.text);
    if (value != null && value >= 0) target.value = TextEditingValue(text: moneyInputText(value), selection: TextSelection.collapsed(offset: moneyInputText(value).length));
    scheduleAutosave();
  }

  Future<bool> _flushAutosave() async {
    autosaveTimer?.cancel();
    while (autosaving) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (!mounted) return false;
    }

    while (mounted) {
      autosaveTimer?.cancel();
      final currentForm = form.currentState;
      if (currentForm == null || !currentForm.validate()) return true;
      final value = parseMoney(target.text);
      if (value == null || value <= 0) return true;
      if (savedVersion >= editVersion && draftId != null) return true;

      final versionBeingSaved = editVersion;
      final draft = Goal(
        id: draftId,
        name: name.text.trim(),
        deadline: deadline.text.trim(),
        target: value,
        saved: widget.old?.saved ?? 0,
      );
      try {
        autosaving = true;
        await Store.saveGoal(draft);
        draftId = draft.id;
        savedVersion = versionBeingSaved;
      } catch (error, stackTrace) {
        debugPrint('Falha ao concluir salvamento da meta: $error');
        debugPrintStack(stackTrace: stackTrace);
        if (mounted) msg(context, 'Não foi possível salvar. Tente novamente.');
        return false;
      } finally {
        autosaving = false;
      }

      if (savedVersion >= editVersion) return true;
    }
    return false;
  }

  void scheduleAutosave() {
    editVersion++;
    _queueAutosave();
  }

  void _queueAutosave() {
    autosaveTimer?.cancel();
    autosaveTimer = Timer(const Duration(milliseconds: 700), () async {
      if (!mounted) return;
      if (autosaving) {
        _queueAutosave();
        return;
      }
      final currentForm = form.currentState;
      if (currentForm == null || !currentForm.validate()) return;
      final value = parseMoney(target.text);
      if (value == null || value <= 0) return;
      final versionBeingSaved = editVersion;
      autosaving = true;
      final draft = Goal(id: draftId, name: name.text.trim(), deadline: deadline.text.trim(), target: value, saved: widget.old?.saved ?? 0);
      try {
        await Store.saveGoal(draft);
        draftId = draft.id;
        savedVersion = versionBeingSaved;
      } catch (error, stackTrace) {
        debugPrint('Falha ao salvar meta automaticamente: $error');
        debugPrintStack(stackTrace: stackTrace);
      } finally {
        autosaving = false;
        if (mounted && savedVersion < editVersion) _queueAutosave();
      }
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: Colors.white,
    surfaceTintColor: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
    title: Row(children: [
      Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(color: green.withOpacity(.10), borderRadius: BorderRadius.circular(14)),
        child: const Icon(Icons.flag_rounded, color: green),
      ),
      const SizedBox(width: 12),
      Expanded(child: Text(widget.old == null ? 'Nova meta' : 'Editar meta', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: navy))),
    ]),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: name,
              onChanged: (_) => scheduleAutosave(),
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nome da meta', prefixIcon: Icon(Icons.track_changes_rounded)),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Informe o nome da meta' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: target,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => scheduleAutosave(),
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
              onChanged: (_) => scheduleAutosave(),
              decoration: const InputDecoration(labelText: 'Prazo (opcional)', hintText: 'AAAA-MM-DD', prefixIcon: Icon(Icons.event_outlined)),
              validator: (v) {
                final value = (v ?? '').trim();
                return value.isNotEmpty && !isValidIsoDate(value) ? 'Use uma data válida: AAAA-MM-DD' : null;
              },
            ),
          ]),
        ),
      ),
    ),
    actions: [
      OutlinedButton(
        onPressed: () async {
          if (await _flushAutosave() && mounted) Navigator.pop(context);
        },
        child: const Text('Concluir'),
      ),
      FilledButton.icon(
        onPressed: () async {
          if (!form.currentState!.validate()) return;
          if (!await _flushAutosave() || !mounted) return;
          Navigator.pop(context, Goal(
            id: draftId ?? widget.old?.id,
            name: name.text.trim(),
            deadline: deadline.text.trim(),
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

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: navy,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, color: Colors.white, size: 48),
                const SizedBox(height: 20),
                const Text(
                  'Meu Financeiro',
                  style: TextStyle(
                    color: Colors.white,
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
                  obscureText: true,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    errorText: error,
                    counterStyle: const TextStyle(color: Colors.white70),
                  ),
                ),
                FilledButton(
                  onPressed: () async {
                    final prefs = await SharedPreferences.getInstance();
                    final hash = sha256.convert(utf8.encode(c.text)).toString();
                    if (hash == prefs.getString('pin_hash')) {
                      widget.onUnlock();
                    } else {
                      setState(() => error = 'PIN incorreto');
                    }
                  },
                  child: const Text('Desbloquear'),
                ),
              ],
            ),
          ),
        ),
      );}
void msg(BuildContext c,String s)=>ScaffoldMessenger.of(c).showSnackBar(SnackBar(content:Text(s)));
class FileX{final String path;FileX(this.path);Future<void> write(String text)async{final f=File(path);await f.create(recursive:true);await f.writeAsString(text);}}
);
    if (!validBrazilian.hasMatch(input)) return null;
    normalized = input.replaceAll('.', '').replaceAll(',', '.');
  } else if (input.contains('.')) {
    final thousands = RegExp(r'^\\d{1,3}(?:\\.\\d{3})+

class Tx {
  int? id; String type, date, category, description, status, method, notes; String? createdAt;
  double amount;
  Tx({this.id, required this.type, required this.date, required this.category, required this.description, required this.status, required this.amount, this.method='', this.notes='', this.createdAt});
  Map<String,Object?> toMap()=>{'id':id,'type':type,'date':date,'category':category,'description':description,'status':status,'amount':amount,'method':method,'notes':notes,'created_at':createdAt};
  factory Tx.fromMap(Map<String,Object?> m)=>Tx(id:m['id'] as int?,type:m['type'] as String,date:m['date'] as String,category:m['category'] as String,description:m['description'] as String,status:m['status'] as String,amount:(m['amount'] as num).toDouble(),method:(m['method']??'') as String,notes:(m['notes']??'') as String,createdAt:m['created_at'] as String?);
}
class Goal {
  int? id; String name, deadline; double target, saved;
  Goal({this.id,required this.name,required this.deadline,required this.target,required this.saved});
    Map<String,Object?> toMap()=>{'id':id,'name':name,'deadline':deadline,'target':target,'saved':saved};
  factory Goal.fromMap(Map<String,Object?> m)=>Goal(id:m['id'] as int?,name:m['name'] as String,deadline:m['deadline'] as String,target:(m['target'] as num).toDouble(),saved:(m['saved'] as num).toDouble());
}
class Store {
  static Database? _db;
  static Future<Database> get db async {
    if(_db!=null)return _db!;
    final dir=await getDatabasesPath();
    _db=await openDatabase(p.join(dir,'meu_financeiro.db'),version:2,onUpgrade:(d,oldVersion,newVersion) async { if(oldVersion<2) await d.execute('ALTER TABLE transactions ADD COLUMN created_at TEXT'); },onCreate:(d,v) async {
      await d.execute('CREATE TABLE transactions(id INTEGER PRIMARY KEY AUTOINCREMENT,type TEXT NOT NULL,date TEXT NOT NULL,category TEXT NOT NULL,description TEXT NOT NULL,status TEXT NOT NULL,amount REAL NOT NULL,method TEXT,notes TEXT,created_at TEXT)');
      await d.execute('CREATE TABLE goals(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,deadline TEXT,target REAL NOT NULL,saved REAL NOT NULL DEFAULT 0)');
      await d.execute('CREATE TABLE categories(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,type TEXT NOT NULL,UNIQUE(name,type))');
      for(final c in defaults){await d.insert('categories',{'name':c.$1,'type':c.$2},conflictAlgorithm:ConflictAlgorithm.ignore);}
    });
    return _db!;
  }
  static const defaults=[('Benefício','Entrada'),('Salário','Entrada'),('Trabalho / serviço','Entrada'),('Publicidade / divulgação','Entrada'),('Parceria','Entrada'),('Venda','Entrada'),('Reembolso','Entrada'),('Outras entradas','Entrada'),('Moradia','Saída'),('Alimentação','Saída'),('Família','Saída'),('Transporte','Saída'),('Saúde','Saída'),('Academia','Saída'),('Assinaturas','Saída'),('Lazer','Saída'),('Compras pessoais','Saída'),('Educação','Saída'),('Outras despesas','Saída')];
  static Future<List<Tx>> txs() async => (await (await db).query('transactions',orderBy:'date DESC,id DESC')).map(Tx.fromMap).toList();
  static Future<List<Goal>> goals() async => (await (await db).query('goals',orderBy:'id DESC')).map(Goal.fromMap).toList();
  static Future<void> saveTx(Tx t) async {final d=await db;if(t.id==null){t.createdAt=nowBrazil().toIso8601String();t.id=await d.insert('transactions',t.toMap());}else{await d.update('transactions',t.toMap(),where:'id=?',whereArgs:[t.id]);}}
  static Future<void> deleteTx(int id) async { await (await db).delete('transactions',where:'id=?',whereArgs:[id]); }
  static Future<void> saveGoal(Goal g) async {final d=await db;if(g.id==null){g.id=await d.insert('goals',g.toMap());}else{await d.update('goals',g.toMap(),where:'id=?',whereArgs:[g.id]);}}
  static Future<void> deleteGoal(int id) async { await (await db).delete('goals',where:'id=?',whereArgs:[id]); }
  static Future<bool> addCategory(String name, String type) async {
    final normalizedName = name.trim();
    if (normalizedName.isEmpty) return false;
    final database = await db;
    final existing = await database.query(
      'categories',
      columns: ['name'],
      where: 'type = ?',
      whereArgs: [type],
    );
    final alreadyExists = existing.any(
      (row) => (row['name'] as String).trim().toLowerCase() ==
          normalizedName.toLowerCase(),
    );
    if (alreadyExists) return false;
    await database.insert('categories', {
      'name': normalizedName,
      'type': type,
    });
    return true;
  }
  static Future<List<String>> categories(String t) async => (await (await db).query('categories',columns:['name'],where:'type=?',whereArgs:[t],orderBy:'name')).map((e)=>e['name'] as String).toList();
  static Future<Map<String,dynamic>> backup() async {final d=await db;return {'format':'meu-financeiro-backup-v1','createdAt':nowBrazil().toIso8601String(),'transactions':await d.query('transactions'),'goals':await d.query('goals'),'categories':await d.query('categories')};}
  static Future<void> restore(Map<String,dynamic> data) async {
    if (data['format'] != 'meu-financeiro-backup-v1') {
      throw Exception('Arquivo de backup não reconhecido.');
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
          saved is! num || !saved.isFinite || saved < 0) {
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
      if (!categoryKeys.add('${type.toString()}::${name.trim().toLowerCase()}')) {
        throw Exception('O backup contém categorias repetidas.');
      }
      categories.add(row);
    }

    final availableCategories = categories
        .map((row) => '${row['type']}::${(row['name'] as String).trim().toLowerCase()}')
        .toSet();
    for (final row in transactions) {
      final key = '${row['type']}::${(row['category'] as String).trim().toLowerCase()}';
      if (!availableCategories.contains(key)) {
        throw Exception('Um lançamento usa uma categoria ausente no backup.');
      }
    }

    final d = await db;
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
    });
  }
}
class App extends StatefulWidget {const App({super.key});@override State<App> createState()=>_AppState();}
class _AppState extends State<App> {
 int tab=0; DateTime selected=nowBrazil(); List<Tx> txs=[];List<Goal> goals=[];bool loading=true,locked=false;String query='';String? loadError;
 @override void initState(){super.initState();_load();_checkPin();}
 Future<void> _checkPin() async {final prefs=await SharedPreferences.getInstance();if(prefs.getString('pin_hash')!=null&&mounted)setState(()=>locked=true);}
 Future<void> _load() async {
   if (mounted) setState(() { loading = true; loadError = null; });
   try {
     final loadedTxs = await Store.txs();
     final loadedGoals = await Store.goals();
     if (!mounted) return;
     setState(() {
       txs = loadedTxs;
       goals = loadedGoals;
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
 Future<void> addTx([Tx? old]) async {final result=await showDialog<Tx>(context:context,builder:(_)=>TxDialog(old:old));if(result!=null) await Store.saveTx(result);await refresh();}
 Future<void> addGoal([Goal? old]) async {final result=await showDialog<Goal>(context:context,builder:(_)=>GoalDialog(old:old));if(result!=null) await Store.saveGoal(result);await refresh();}
 Future<void> backup() async {
   try {
     final data = await Store.backup();
     final dir = await getApplicationDocumentsDirectory();
     final file = FileX('${dir.path}/meu-financeiro-backup-${day(nowBrazil())}.json');
     await file.write(jsonEncode(data));
     if (!mounted) return;
     await Share.shareXFiles(
       [XFile(file.path)],
       text: 'Backup do Meu Financeiro',
     );
   } catch (error, stackTrace) {
     debugPrint('Falha ao criar backup: $error\\n$stackTrace');
     if (mounted) msg(context, 'Não foi possível criar o backup. Tente novamente.');
   }
 }

 Future<void> restore() async {
   try {
     final pick = await FilePicker.platform.pickFiles(
       type: FileType.custom,
       allowedExtensions: ['json'],
       withData: true,
     );
     if (pick == null || !mounted) return;
     final bytes = pick.files.single.bytes;
     if (bytes == null) {
       throw Exception('Não foi possível ler o arquivo selecionado.');
     }
     final decoded = jsonDecode(utf8.decode(bytes));
     if (decoded is! Map<String, dynamic>) {
       throw Exception('Formato inválido.');
     }
     final confirm = await showDialog<bool>(
       context: context,
       builder: (dialogContext) => AlertDialog(
         title: const Text('Restaurar backup?'),
         content: const Text(
           'Os dados atuais serão substituídos pelos dados do arquivo. '
           'Faça um backup antes de continuar.',
         ),
         actions: [
           TextButton(
             onPressed: () => Navigator.pop(dialogContext, false),
             child: const Text('Cancelar'),
           ),
           FilledButton(
             onPressed: () => Navigator.pop(dialogContext, true),
             child: const Text('Restaurar'),
           ),
         ],
       ),
     );
     if (confirm != true || !mounted) return;
     await Store.restore(decoded);
     await refresh();
     if (mounted) msg(context, 'Backup restaurado com sucesso.');
   } catch (error, stackTrace) {
     debugPrint('Falha ao restaurar backup: $error\\n$stackTrace');
     if (mounted) {
       msg(context, 'Não foi possível restaurar o backup: $error');
     }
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
          'Meu Financeiro',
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
      floatingActionButton: tab == 1
          ? FloatingActionButton.extended(
              onPressed: () => addTx(),
              icon: const Icon(Icons.add),
              label: const Text('Lançamento'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
        selectedIndex: tab,
        onDestinationSelected: (value) => setState(() => tab = value),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            label: 'Início',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long),
            label: 'Lançamentos',
          ),
          NavigationDestination(
            icon: Icon(Icons.flag_outlined),
            label: 'Metas',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_graph),
            label: 'Análises',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            label: 'Ajustes',
          ),
        ],
      ),
    );
  }
  Widget dashboard() {
    final list = monthTx;
    final income = sum(list, 'Entrada', status: 'Recebido');
    final expenses = sum(list, 'Saída', status: 'Pago');
    final pending = sum(list, 'Saída', status: 'Pendente');
    final balance = income - expenses;

    return RefreshIndicator(
      onRefresh: refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Visão geral',
                      style: TextStyle(
                        color: navy,
                        fontSize: 25,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Acompanhe sua vida financeira',
                      style: TextStyle(color: Colors.black54),
                    ),
                  ],
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: IconButton(
                  tooltip: 'Exportar backup',
                  onPressed: backup,
                  icon: const Icon(Icons.cloud_upload_outlined, color: navy),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF172B49), Color(0xFF315FAE)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: navy.withOpacity(.16),
                  blurRadius: 20,
                  offset: const Offset(0, 9),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'SALDO DO MÊS',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),
                    const Icon(Icons.account_balance_wallet_outlined,
                        color: Colors.white70),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  brl.format(balance),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(child: metric('Entradas', income, Colors.white)),
                    const SizedBox(width: 12),
                    Expanded(child: metric('Saídas', expenses, Colors.white70)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Mês anterior',
                  onPressed: () => setState(
                    () => selected = DateTime(selected.year, selected.month - 1),
                  ),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    DateFormat('MMMM yyyy', 'pt_BR').format(selected),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: navy,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Próximo mês',
                  onPressed: () => setState(
                    () => selected = DateTime(selected.year, selected.month + 1),
                  ),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _dashboardMetric(
                  'Entradas',
                  income,
                  green,
                  Icons.south_west_rounded,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _dashboardMetric(
                  'Despesas',
                  expenses,
                  red,
                  Icons.north_east_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: blue.withOpacity(.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.pending_actions, color: blue),
              ),
              title: const Text(
                'Despesas pendentes',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${list.where((t) => t.type == "Saída" && t.status == "Pendente").length} lançamento(s)',
              ),
              trailing: Text(
                brl.format(pending),
                style: const TextStyle(
                  color: blue,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Movimentações recentes',
                  style: TextStyle(
                    color: navy,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => setState(() => tab = 1),
                child: const Text('Ver todas'),
              ),
            ],
          ),
          if (list.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Column(
                children: [
                  Icon(Icons.receipt_long_outlined, size: 34, color: Colors.black38),
                  SizedBox(height: 8),
                  Text(
                    'Nenhuma movimentação neste mês.',
                    style: TextStyle(color: Colors.black54),
                  ),
                ],
              ),
            )
          else
            ...list.take(6).map(txTile),
        ],
      ),
    );
  }

  Widget _dashboardMetric(
    String label,
    double value,
    Color color,
    IconData icon,
  ) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 10),
          Text(label, style: const TextStyle(color: Colors.black54)),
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
              ),
            ),
          ),
        ],
      ),
    );
  }
 Widget metric(String title,double value,Color color)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:const TextStyle(color:Colors.white70)),Text(brl.format(value),style:TextStyle(color:color,fontWeight:FontWeight.w800,fontSize:16))]);
 Widget txTile(Tx t) {
   final isIncome = t.type == 'Entrada';
   final color = isIncome ? green : red;
   final title = t.description.trim().isEmpty ? t.category : t.description;
   return Card(
     elevation: 0,
     color: Colors.white,
     margin: const EdgeInsets.only(bottom: 9),
     shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
     child: ListTile(
       onTap: () => addTx(t),
       contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
       leading: Container(
         width: 44, height: 44,
         decoration: BoxDecoration(color: color.withOpacity(.10), borderRadius: BorderRadius.circular(14)),
         child: Icon(isIncome ? Icons.south_west_rounded : Icons.north_east_rounded, color: color),
       ),
       title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, color: navy)),
       subtitle: Padding(
         padding: const EdgeInsets.only(top: 4),
         child: Text('${t.category} · ${DateFormat('dd/MM/yyyy').format(DateTime.parse(t.date))} · ${t.status}${t.createdAt == null ? '' : ' · Registrado ${formatBrazilTimestamp(t.createdAt!)}'}', maxLines: 1, overflow: TextOverflow.ellipsis),
       ),
       trailing: Text('${isIncome ? '+' : '−'} ${brl.format(t.amount)}', style: TextStyle(fontWeight: FontWeight.w800, color: color, fontSize: 13)),
     ),
   );
 }
 Widget transactions() {
   final filtered = txs.where((t) => ('${t.description} ${t.category} ${t.status}').toLowerCase().contains(query.toLowerCase())).toList();
   final income = filtered.where((t) => t.type == 'Entrada').length;
   final expenses = filtered.length - income;
   return Column(
     crossAxisAlignment: CrossAxisAlignment.start,
     children: [
       Padding(
         padding: const EdgeInsets.fromLTRB(18, 20, 18, 12),
         child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
           const Text('Lançamentos', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: navy)),
           const SizedBox(height: 4),
           Text('${filtered.length} movimentação(ões) encontradas', style: const TextStyle(color: Colors.black54)),
           const SizedBox(height: 16),
           Container(
             decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15)),
             child: TextField(
               decoration: InputDecoration(
                 prefixIcon: const Icon(Icons.search, color: blue),
                 hintText: 'Buscar por descrição, categoria ou situação',
                 hintStyle: const TextStyle(fontSize: 13),
                 border: InputBorder.none,
                 contentPadding: const EdgeInsets.symmetric(vertical: 16),
                 suffixIcon: query.isEmpty ? null : IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => query = '')),
               ),
               onChanged: (v) => setState(() => query = v),
             ),
           ),
           const SizedBox(height: 12),
           Row(children: [
             _transactionCount('$income', 'Entradas', green),
             const SizedBox(width: 9),
             _transactionCount('$expenses', 'Saídas', red),
           ]),
         ]),
       ),
       Expanded(
         child: filtered.isEmpty
           ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
               const Icon(Icons.search_off_rounded, size: 42, color: Colors.black26),
               const SizedBox(height: 10),
               const Text('Nenhum lançamento encontrado', style: TextStyle(fontWeight: FontWeight.w700, color: navy)),
               const SizedBox(height: 4),
               const Text('Tente outra busca ou adicione um lançamento.', style: TextStyle(color: Colors.black54)),
             ]))
           : ListView.builder(
               padding: const EdgeInsets.fromLTRB(14, 2, 14, 100),
               itemCount: filtered.length,
               itemBuilder: (_, i) => Dismissible(
                 key: ValueKey(filtered[i].id),
                 background: Container(color: red, alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 20), child: const Icon(Icons.delete_outline, color: Colors.white)),
                 direction: DismissDirection.endToStart,
                 confirmDismiss: (_) async {
                   final transaction = filtered[i];
                   return await showDialog<bool>(
                     context: context,
                     builder: (dialogContext) => AlertDialog(
                       title: const Text('Excluir lançamento?'),
                       content: Text('O lançamento "${transaction.description.trim().isEmpty ? transaction.category : transaction.description}" será removido permanentemente deste aparelho.'),
                       actions: [
                         TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
                         FilledButton(
                           style: FilledButton.styleFrom(backgroundColor: red),
                           onPressed: () => Navigator.pop(dialogContext, true),
                           child: const Text('Excluir'),
                         ),
                       ],
                     ),
                   ) ?? false;
                 },
                 onDismissed: (_) async {
                   await Store.deleteTx(filtered[i].id!);
                   await refresh();
                 },
                 child: txTile(filtered[i]),
               ),
             ),
       ),
     ],
   );
 }
 Widget _transactionCount(String count, String label, Color color) => Expanded(
   child: Container(
     padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
     decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(13)),
     child: Row(children: [
       Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
       const SizedBox(width: 7),
       Text(count, style: TextStyle(color: color, fontWeight: FontWeight.w800)),
       const SizedBox(width: 5),
       Expanded(child: Text(label, style: const TextStyle(color: Colors.black54, fontSize: 12), overflow: TextOverflow.ellipsis)),
     ]),
   ),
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

 Widget goalsPage() => ListView(
   padding: const EdgeInsets.all(16),
   children: [
     Row(
       children: [
         const Expanded(
           child: Text('Minhas metas', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
         ),
         FilledButton.icon(
           onPressed: () => addGoal(),
           icon: const Icon(Icons.add),
           label: const Text('Nova meta'),
         ),
       ],
     ),
     const SizedBox(height: 12),
     if (goals.isEmpty)
       const Center(
         child: Padding(
           padding: EdgeInsets.all(30),
           child: Text('Crie uma meta para acompanhar seu progresso.'),
         ),
       ),
     ...goals.map((goal) => Card(
       child: Padding(
         padding: const EdgeInsets.all(16),
         child: Column(
           crossAxisAlignment: CrossAxisAlignment.start,
           children: [
             Row(
               children: [
                 Expanded(
                   child: Text(
                     goal.name,
                     style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                   ),
                 ),
                 IconButton(
                   tooltip: 'Editar meta',
                   onPressed: () => addGoal(goal),
                   icon: const Icon(Icons.edit),
                 ),
                 IconButton(
                   tooltip: 'Excluir meta',
                   onPressed: () async {
                     final confirmed = await showDialog<bool>(
                       context: context,
                       builder: (dialogContext) => AlertDialog(
                         title: const Text('Excluir meta?'),
                         content: Text('A meta "${goal.name}" será removida permanentemente.'),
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
                     if (confirmed == true) {
                       try {
                         await Store.deleteGoal(goal.id!);
                         await refresh();
                       } catch (error, stackTrace) {
                         debugPrint('Falha ao excluir meta: $error');
                         debugPrintStack(stackTrace: stackTrace);
                         if (mounted) msg(context, 'Não foi possível excluir a meta.');
                       }
                     }
                   },
                   icon: const Icon(Icons.delete_outline),
                 ),
               ],
             ),
             LinearProgressIndicator(
               value: goal.target <= 0 ? 0 : (goal.saved / goal.target).clamp(0, 1).toDouble(),
             ),
             const SizedBox(height: 8),
             Text(
               '${brl.format(goal.saved)} de ${brl.format(goal.target)} · ${(goal.target <= 0 ? 0 : goal.saved / goal.target * 100).toStringAsFixed(0)}%',
             ),
             Align(
               alignment: Alignment.centerRight,
               child: TextButton.icon(
                 onPressed: () => _addToGoal(goal),
                 icon: const Icon(Icons.savings_outlined),
                 label: const Text('Guardar valor'),
               ),
             ),
           ],
         ),
       ),
     )),
   ],
 );
 Widget insights(){final list=monthTx;final inc=sum(list,'Entrada',status:'Recebido'),exp=sum(list,'Saída',status:'Pago'),pend=sum(list,'Saída',status:'Pendente');final now=nowBrazil();final isCurrentMonth=selected.year==now.year&&selected.month==now.month;final elapsedDays=isCurrentMonth?now.day:DateTime(selected.year,selected.month+1,0).day;final forecast=exp/max(1,elapsedDays)*DateTime(selected.year,selected.month+1,0).day;final groups=<String,double>{};for(final t in list.where((x)=>x.type=='Saída'&&x.status=='Pago')){groups[t.category]=(groups[t.category]??0)+t.amount;}final top=groups.entries.toList()..sort((a,b)=>b.value.compareTo(a.value));return ListView(padding:const EdgeInsets.all(16),children:[const Text('Inteligência financeira',style:TextStyle(fontSize:22,fontWeight:FontWeight.w800)),const SizedBox(height:12),metricCard('Entradas recebidas',inc,green),metricCard('Despesas pagas',exp,red),metricCard('Despesas pendentes',pend,blue),metricCard('Projeção de gastos do mês',forecast,navy),const SizedBox(height:16),const Text('Gastos por categoria',style:TextStyle(fontWeight:FontWeight.w800,fontSize:17)),...top.map((e)=>Card(child:ListTile(title:Text(e.key),trailing:Text(brl.format(e.value),style:const TextStyle(fontWeight:FontWeight.bold))))) ]);}
 Widget metricCard(String label,double value,Color c)=>Card(child:ListTile(title:Text(label),trailing:Text(brl.format(value),style:TextStyle(color:c,fontWeight:FontWeight.w800))));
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
 Widget settings()=>ListView(padding:const EdgeInsets.all(16),children:[
   const Text('Ajustes',style:TextStyle(fontSize:22,fontWeight:FontWeight.w800)),
   const SizedBox(height:8),
   Card(child:ListTile(leading:const Icon(Icons.category_outlined),title:const Text('Categorias'),subtitle:const Text('Crie categorias para entradas e despesas'),trailing:const Icon(Icons.chevron_right),onTap:manageCategories)),
   Card(child:ListTile(leading:const Icon(Icons.backup),title:const Text('Exportar backup'),subtitle:const Text('Salve uma cópia dos seus dados'),onTap:backup)),
   Card(child:ListTile(leading:const Icon(Icons.restore),title:const Text('Restaurar backup'),subtitle:const Text('Importar dados de um arquivo'),onTap:restore)),
   Card(child:ListTile(leading:const Icon(Icons.lock_outline),title:const Text('Configurar ou alterar PIN'),subtitle:const Text('Proteja a abertura do aplicativo'),onTap:()async{
     final c=TextEditingController();
     final v=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:const Text('PIN de 6 dígitos'),content:TextField(controller:c,keyboardType:TextInputType.number,inputFormatters:[FilteringTextInputFormatter.digitsOnly,LengthLimitingTextInputFormatter(6)],maxLength:6,obscureText:true,decoration:const InputDecoration(hintText:'Digite o novo PIN')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),FilledButton(onPressed:()=>Navigator.pop(ctx,c.text),child:const Text('Salvar'))]));
     if (v != null &&
         v.length == 6 &&
         v.codeUnits.every((unit) => unit >= 48 && unit <= 57)) {
       final prefs = await SharedPreferences.getInstance();
       await prefs.setString('pin_hash', sha256.convert(utf8.encode(v)).toString());
       if (mounted) msg(context, 'PIN atualizado.');
     } else if (v != null && mounted) {
       msg(context, 'O PIN precisa ter exatamente 6 números.');
     }
     c.dispose();
   })),
   const Padding(padding:EdgeInsets.all(12),child:Text('Os dados são armazenados localmente neste aparelho. Exporte backups regularmente. O PIN protege o acesso à interface, mas não criptografa o banco de dados.')),
 ]);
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
  late TextEditingController amount, description, notes;
  List<String> cats = [];
  Timer? autosaveTimer;
  int? draftId;
  bool autosaving = false;
  int editVersion = 0;
  int savedVersion = 0;

  @override
  void initState() {
    super.initState();
    final o = widget.old;
    type = o?.type ?? 'Saída';
    status = o?.status ?? 'Pago';
    date = o?.date ?? day(nowBrazil());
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
      if (mounted && request == categoryRequest) {
        msg(context, 'Não foi possível carregar as categorias.');
      }
    }
  }

  @override
  void dispose() {
    autosaveTimer?.cancel();
    amount.dispose();
    description.dispose();
    notes.dispose();
    super.dispose();
  }

  void normalizeAmount() {
    final value = parseMoney(amount.text);
    if (value != null && value >= 0) amount.value = TextEditingValue(text: moneyInputText(value), selection: TextSelection.collapsed(offset: moneyInputText(value).length));
    scheduleAutosave();
  }

  Future<bool> _flushAutosave() async {
    autosaveTimer?.cancel();
    while (autosaving) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (!mounted) return false;
    }

    while (mounted) {
      autosaveTimer?.cancel();
      final currentForm = form.currentState;
      if (currentForm == null || !currentForm.validate() || category.isEmpty) {
        return true;
      }
      final value = parseMoney(amount.text);
      if (value == null || value <= 0) return true;
      if (savedVersion >= editVersion && draftId != null) return true;

      final versionBeingSaved = editVersion;
      final draft = Tx(
        id: draftId,
        type: type,
        date: date.trim(),
        category: category,
        description: description.text.trim(),
        amount: value,
        status: status,
        notes: notes.text.trim(),
        createdAt: widget.old?.createdAt,
      );
      try {
        autosaving = true;
        await Store.saveTx(draft);
        draftId = draft.id;
        savedVersion = versionBeingSaved;
      } catch (error, stackTrace) {
        debugPrint('Falha ao concluir salvamento do lançamento: $error');
        debugPrintStack(stackTrace: stackTrace);
        if (mounted) msg(context, 'Não foi possível salvar. Tente novamente.');
        return false;
      } finally {
        autosaving = false;
      }

      if (savedVersion >= editVersion) return true;
    }
    return false;
  }

  void scheduleAutosave() {
    editVersion++;
    _queueAutosave();
  }

  void _queueAutosave() {
    autosaveTimer?.cancel();
    autosaveTimer = Timer(const Duration(milliseconds: 700), () async {
      if (!mounted) return;
      if (autosaving) {
        _queueAutosave();
        return;
      }
      final currentForm = form.currentState;
      if (currentForm == null || !currentForm.validate() || category.isEmpty) return;
      final value = parseMoney(amount.text);
      if (value == null || value <= 0) return;
      final versionBeingSaved = editVersion;
      autosaving = true;
      final draft = Tx(id: draftId, type: type, date: date.trim(), category: category, description: description.text.trim(), amount: value, status: status, notes: notes.text.trim(), createdAt: widget.old?.createdAt);
      try {
        await Store.saveTx(draft);
        draftId = draft.id;
        savedVersion = versionBeingSaved;
      } catch (error, stackTrace) {
        debugPrint('Falha ao salvar lançamento automaticamente: $error');
        debugPrintStack(stackTrace: stackTrace);
      } finally {
        autosaving = false;
        if (mounted && savedVersion < editVersion) _queueAutosave();
      }
    });
  }

  InputDecoration field(String label, IconData icon, {String? hint}) =>
      InputDecoration(labelText: label, hintText: hint, prefixIcon: Icon(icon),
        filled: true, fillColor: const Color(0xFFF5F7FB),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: blue, width: 1.5)));

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: Colors.white,
    surfaceTintColor: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
    titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 8),
    contentPadding: const EdgeInsets.fromLTRB(22, 8, 22, 8),
    actionsPadding: const EdgeInsets.fromLTRB(22, 8, 22, 20),
    title: Row(children: [
      Container(width: 44, height: 44, decoration: BoxDecoration(color: blue.withOpacity(.10), borderRadius: BorderRadius.circular(14)),
        child: Icon(widget.old == null ? Icons.add_card_rounded : Icons.edit_note_rounded, color: blue)),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.old == null ? 'Novo lançamento' : 'Editar lançamento', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: navy)),
        const SizedBox(height: 2),
        const Text('Preencha os detalhes da movimentação', style: TextStyle(fontSize: 11, color: Colors.black54, fontWeight: FontWeight.w400)),
      ])),
    ]),
    content: SizedBox(width: 420, child: SingleChildScrollView(child: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
      DropdownButtonFormField<String>(value: type, decoration: field('Tipo de movimentação', Icons.swap_vert_rounded),
        items: const [DropdownMenuItem(value: 'Entrada', child: Text('Entrada')), DropdownMenuItem(value: 'Saída', child: Text('Saída'))],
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
            scheduleAutosave();
          } catch (error, stackTrace) {
            debugPrint('Falha ao trocar categorias: $error');
            debugPrintStack(stackTrace: stackTrace);
            if (mounted && request == categoryRequest) {
              msg(context, 'Não foi possível carregar as categorias.');
            }
          }
        }),
      const SizedBox(height: 12),
      TextFormField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) => scheduleAutosave(),
        onEditingComplete: normalizeAmount,
        decoration: field('Valor', Icons.payments_outlined, hint: '0,00'),
        validator: (v) => parseMoney(v ?? '') == null || parseMoney(v ?? '')! <= 0 ? 'Informe um valor maior que zero' : null),
      const SizedBox(height: 12),
      TextFormField(controller: description, onChanged: (_) => scheduleAutosave(), decoration: field('Descrição', Icons.edit_outlined, hint: 'Ex.: Compra no mercado')),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(value: cats.contains(category) ? category : null, decoration: field('Categoria', Icons.category_outlined),
        items: cats.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) { category = v ?? ''; scheduleAutosave(); }),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(value: status, decoration: field('Situação', Icons.flag_outlined),
        items: (type == 'Entrada' ? ['Recebido', 'Pendente'] : ['Pago', 'Pendente']).map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) { status = v!; scheduleAutosave(); }),
      const SizedBox(height: 12),
      TextFormField(initialValue: date, decoration: field('Data da movimentação', Icons.calendar_today_outlined, hint: 'AAAA-MM-DD'),
        onChanged: (v) { date = v; scheduleAutosave(); }, validator: (v) => isValidIsoDate((v ?? '').trim()) ? null : 'Use uma data válida: AAAA-MM-DD'),
      const SizedBox(height: 12),
      TextFormField(controller: notes, maxLines: 2, onChanged: (_) => scheduleAutosave(), decoration: field('Observações (opcional)', Icons.notes_rounded)),
    ])))),
    actions: [
      OutlinedButton(onPressed: () async { if (await _flushAutosave() && mounted) Navigator.pop(context); }, style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13)), child: const Text('Concluir')),
      FilledButton.icon(onPressed: () async {
        if (!form.currentState!.validate() || category.isEmpty) return;
        if (!await _flushAutosave() || !mounted) return;
        Navigator.pop(context, Tx(id: draftId ?? widget.old?.id, type: type, date: date.trim(), category: category, description: description.text.trim(), amount: parseMoney(amount.text)!, status: status, notes: notes.text.trim(), createdAt: widget.old?.createdAt));
      },
        style: FilledButton.styleFrom(backgroundColor: blue, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13)),
        icon: const Icon(Icons.check_rounded, size: 18), label: const Text('Salvar lançamento')),
    ],
  );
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
    deadline = TextEditingController(text: o?.deadline ?? '');
  }

  @override
  void dispose() {
    autosaveTimer?.cancel();
    name.dispose();
    target.dispose();
    deadline.dispose();
    super.dispose();
  }

  void normalizeTarget() {
    final value = parseMoney(target.text);
    if (value != null && value >= 0) target.value = TextEditingValue(text: moneyInputText(value), selection: TextSelection.collapsed(offset: moneyInputText(value).length));
    scheduleAutosave();
  }

  Future<bool> _flushAutosave() async {
    autosaveTimer?.cancel();
    while (autosaving) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (!mounted) return false;
    }

    while (mounted) {
      autosaveTimer?.cancel();
      final currentForm = form.currentState;
      if (currentForm == null || !currentForm.validate()) return true;
      final value = parseMoney(target.text);
      if (value == null || value <= 0) return true;
      if (savedVersion >= editVersion && draftId != null) return true;

      final versionBeingSaved = editVersion;
      final draft = Goal(
        id: draftId,
        name: name.text.trim(),
        deadline: deadline.text.trim(),
        target: value,
        saved: widget.old?.saved ?? 0,
      );
      try {
        autosaving = true;
        await Store.saveGoal(draft);
        draftId = draft.id;
        savedVersion = versionBeingSaved;
      } catch (error, stackTrace) {
        debugPrint('Falha ao concluir salvamento da meta: $error');
        debugPrintStack(stackTrace: stackTrace);
        if (mounted) msg(context, 'Não foi possível salvar. Tente novamente.');
        return false;
      } finally {
        autosaving = false;
      }

      if (savedVersion >= editVersion) return true;
    }
    return false;
  }

  void scheduleAutosave() {
    editVersion++;
    _queueAutosave();
  }

  void _queueAutosave() {
    autosaveTimer?.cancel();
    autosaveTimer = Timer(const Duration(milliseconds: 700), () async {
      if (!mounted) return;
      if (autosaving) {
        _queueAutosave();
        return;
      }
      final currentForm = form.currentState;
      if (currentForm == null || !currentForm.validate()) return;
      final value = parseMoney(target.text);
      if (value == null || value <= 0) return;
      final versionBeingSaved = editVersion;
      autosaving = true;
      final draft = Goal(id: draftId, name: name.text.trim(), deadline: deadline.text.trim(), target: value, saved: widget.old?.saved ?? 0);
      try {
        await Store.saveGoal(draft);
        draftId = draft.id;
        savedVersion = versionBeingSaved;
      } catch (error, stackTrace) {
        debugPrint('Falha ao salvar meta automaticamente: $error');
        debugPrintStack(stackTrace: stackTrace);
      } finally {
        autosaving = false;
        if (mounted && savedVersion < editVersion) _queueAutosave();
      }
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: Colors.white,
    surfaceTintColor: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
    title: Row(children: [
      Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(color: green.withOpacity(.10), borderRadius: BorderRadius.circular(14)),
        child: const Icon(Icons.flag_rounded, color: green),
      ),
      const SizedBox(width: 12),
      Expanded(child: Text(widget.old == null ? 'Nova meta' : 'Editar meta', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: navy))),
    ]),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: name,
              onChanged: (_) => scheduleAutosave(),
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nome da meta', prefixIcon: Icon(Icons.track_changes_rounded)),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Informe o nome da meta' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: target,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => scheduleAutosave(),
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
              onChanged: (_) => scheduleAutosave(),
              decoration: const InputDecoration(labelText: 'Prazo (opcional)', hintText: 'AAAA-MM-DD', prefixIcon: Icon(Icons.event_outlined)),
              validator: (v) {
                final value = (v ?? '').trim();
                return value.isNotEmpty && !isValidIsoDate(value) ? 'Use uma data válida: AAAA-MM-DD' : null;
              },
            ),
          ]),
        ),
      ),
    ),
    actions: [
      OutlinedButton(
        onPressed: () async {
          if (await _flushAutosave() && mounted) Navigator.pop(context);
        },
        child: const Text('Concluir'),
      ),
      FilledButton.icon(
        onPressed: () async {
          if (!form.currentState!.validate()) return;
          if (!await _flushAutosave() || !mounted) return;
          Navigator.pop(context, Goal(
            id: draftId ?? widget.old?.id,
            name: name.text.trim(),
            deadline: deadline.text.trim(),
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

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: navy,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, color: Colors.white, size: 48),
                const SizedBox(height: 20),
                const Text(
                  'Meu Financeiro',
                  style: TextStyle(
                    color: Colors.white,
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
                  obscureText: true,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    errorText: error,
                    counterStyle: const TextStyle(color: Colors.white70),
                  ),
                ),
                FilledButton(
                  onPressed: () async {
                    final prefs = await SharedPreferences.getInstance();
                    final hash = sha256.convert(utf8.encode(c.text)).toString();
                    if (hash == prefs.getString('pin_hash')) {
                      widget.onUnlock();
                    } else {
                      setState(() => error = 'PIN incorreto');
                    }
                  },
                  child: const Text('Desbloquear'),
                ),
              ],
            ),
          ),
        ),
      );}
void msg(BuildContext c,String s)=>ScaffoldMessenger.of(c).showSnackBar(SnackBar(content:Text(s)));
class FileX{final String path;FileX(this.path);Future<void> write(String text)async{final f=File(path);await f.create(recursive:true);await f.writeAsString(text);}}
);
    final decimal = RegExp(r'^\\d+\\.\\d{1,2}

class Tx {
  int? id; String type, date, category, description, status, method, notes; String? createdAt;
  double amount;
  Tx({this.id, required this.type, required this.date, required this.category, required this.description, required this.status, required this.amount, this.method='', this.notes='', this.createdAt});
  Map<String,Object?> toMap()=>{'id':id,'type':type,'date':date,'category':category,'description':description,'status':status,'amount':amount,'method':method,'notes':notes,'created_at':createdAt};
  factory Tx.fromMap(Map<String,Object?> m)=>Tx(id:m['id'] as int?,type:m['type'] as String,date:m['date'] as String,category:m['category'] as String,description:m['description'] as String,status:m['status'] as String,amount:(m['amount'] as num).toDouble(),method:(m['method']??'') as String,notes:(m['notes']??'') as String,createdAt:m['created_at'] as String?);
}
class Goal {
  int? id; String name, deadline; double target, saved;
  Goal({this.id,required this.name,required this.deadline,required this.target,required this.saved});
    Map<String,Object?> toMap()=>{'id':id,'name':name,'deadline':deadline,'target':target,'saved':saved};
  factory Goal.fromMap(Map<String,Object?> m)=>Goal(id:m['id'] as int?,name:m['name'] as String,deadline:m['deadline'] as String,target:(m['target'] as num).toDouble(),saved:(m['saved'] as num).toDouble());
}
class Store {
  static Database? _db;
  static Future<Database> get db async {
    if(_db!=null)return _db!;
    final dir=await getDatabasesPath();
    _db=await openDatabase(p.join(dir,'meu_financeiro.db'),version:2,onUpgrade:(d,oldVersion,newVersion) async { if(oldVersion<2) await d.execute('ALTER TABLE transactions ADD COLUMN created_at TEXT'); },onCreate:(d,v) async {
      await d.execute('CREATE TABLE transactions(id INTEGER PRIMARY KEY AUTOINCREMENT,type TEXT NOT NULL,date TEXT NOT NULL,category TEXT NOT NULL,description TEXT NOT NULL,status TEXT NOT NULL,amount REAL NOT NULL,method TEXT,notes TEXT,created_at TEXT)');
      await d.execute('CREATE TABLE goals(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,deadline TEXT,target REAL NOT NULL,saved REAL NOT NULL DEFAULT 0)');
      await d.execute('CREATE TABLE categories(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,type TEXT NOT NULL,UNIQUE(name,type))');
      for(final c in defaults){await d.insert('categories',{'name':c.$1,'type':c.$2},conflictAlgorithm:ConflictAlgorithm.ignore);}
    });
    return _db!;
  }
  static const defaults=[('Benefício','Entrada'),('Salário','Entrada'),('Trabalho / serviço','Entrada'),('Publicidade / divulgação','Entrada'),('Parceria','Entrada'),('Venda','Entrada'),('Reembolso','Entrada'),('Outras entradas','Entrada'),('Moradia','Saída'),('Alimentação','Saída'),('Família','Saída'),('Transporte','Saída'),('Saúde','Saída'),('Academia','Saída'),('Assinaturas','Saída'),('Lazer','Saída'),('Compras pessoais','Saída'),('Educação','Saída'),('Outras despesas','Saída')];
  static Future<List<Tx>> txs() async => (await (await db).query('transactions',orderBy:'date DESC,id DESC')).map(Tx.fromMap).toList();
  static Future<List<Goal>> goals() async => (await (await db).query('goals',orderBy:'id DESC')).map(Goal.fromMap).toList();
  static Future<void> saveTx(Tx t) async {final d=await db;if(t.id==null){t.createdAt=nowBrazil().toIso8601String();t.id=await d.insert('transactions',t.toMap());}else{await d.update('transactions',t.toMap(),where:'id=?',whereArgs:[t.id]);}}
  static Future<void> deleteTx(int id) async { await (await db).delete('transactions',where:'id=?',whereArgs:[id]); }
  static Future<void> saveGoal(Goal g) async {final d=await db;if(g.id==null){g.id=await d.insert('goals',g.toMap());}else{await d.update('goals',g.toMap(),where:'id=?',whereArgs:[g.id]);}}
  static Future<void> deleteGoal(int id) async { await (await db).delete('goals',where:'id=?',whereArgs:[id]); }
  static Future<bool> addCategory(String name, String type) async {
    final normalizedName = name.trim();
    if (normalizedName.isEmpty) return false;
    final database = await db;
    final existing = await database.query(
      'categories',
      columns: ['name'],
      where: 'type = ?',
      whereArgs: [type],
    );
    final alreadyExists = existing.any(
      (row) => (row['name'] as String).trim().toLowerCase() ==
          normalizedName.toLowerCase(),
    );
    if (alreadyExists) return false;
    await database.insert('categories', {
      'name': normalizedName,
      'type': type,
    });
    return true;
  }
  static Future<List<String>> categories(String t) async => (await (await db).query('categories',columns:['name'],where:'type=?',whereArgs:[t],orderBy:'name')).map((e)=>e['name'] as String).toList();
  static Future<Map<String,dynamic>> backup() async {final d=await db;return {'format':'meu-financeiro-backup-v1','createdAt':nowBrazil().toIso8601String(),'transactions':await d.query('transactions'),'goals':await d.query('goals'),'categories':await d.query('categories')};}
  static Future<void> restore(Map<String,dynamic> data) async {
    if (data['format'] != 'meu-financeiro-backup-v1') {
      throw Exception('Arquivo de backup não reconhecido.');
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
          saved is! num || !saved.isFinite || saved < 0) {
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
      if (!categoryKeys.add('${type.toString()}::${name.trim().toLowerCase()}')) {
        throw Exception('O backup contém categorias repetidas.');
      }
      categories.add(row);
    }

    final availableCategories = categories
        .map((row) => '${row['type']}::${(row['name'] as String).trim().toLowerCase()}')
        .toSet();
    for (final row in transactions) {
      final key = '${row['type']}::${(row['category'] as String).trim().toLowerCase()}';
      if (!availableCategories.contains(key)) {
        throw Exception('Um lançamento usa uma categoria ausente no backup.');
      }
    }

    final d = await db;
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
    });
  }
}
class App extends StatefulWidget {const App({super.key});@override State<App> createState()=>_AppState();}
class _AppState extends State<App> {
 int tab=0; DateTime selected=nowBrazil(); List<Tx> txs=[];List<Goal> goals=[];bool loading=true,locked=false;String query='';String? loadError;
 @override void initState(){super.initState();_load();_checkPin();}
 Future<void> _checkPin() async {final prefs=await SharedPreferences.getInstance();if(prefs.getString('pin_hash')!=null&&mounted)setState(()=>locked=true);}
 Future<void> _load() async {
   if (mounted) setState(() { loading = true; loadError = null; });
   try {
     final loadedTxs = await Store.txs();
     final loadedGoals = await Store.goals();
     if (!mounted) return;
     setState(() {
       txs = loadedTxs;
       goals = loadedGoals;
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
 Future<void> addTx([Tx? old]) async {final result=await showDialog<Tx>(context:context,builder:(_)=>TxDialog(old:old));if(result!=null) await Store.saveTx(result);await refresh();}
 Future<void> addGoal([Goal? old]) async {final result=await showDialog<Goal>(context:context,builder:(_)=>GoalDialog(old:old));if(result!=null) await Store.saveGoal(result);await refresh();}
 Future<void> backup() async {
   try {
     final data = await Store.backup();
     final dir = await getApplicationDocumentsDirectory();
     final file = FileX('${dir.path}/meu-financeiro-backup-${day(nowBrazil())}.json');
     await file.write(jsonEncode(data));
     if (!mounted) return;
     await Share.shareXFiles(
       [XFile(file.path)],
       text: 'Backup do Meu Financeiro',
     );
   } catch (error, stackTrace) {
     debugPrint('Falha ao criar backup: $error\\n$stackTrace');
     if (mounted) msg(context, 'Não foi possível criar o backup. Tente novamente.');
   }
 }

 Future<void> restore() async {
   try {
     final pick = await FilePicker.platform.pickFiles(
       type: FileType.custom,
       allowedExtensions: ['json'],
       withData: true,
     );
     if (pick == null || !mounted) return;
     final bytes = pick.files.single.bytes;
     if (bytes == null) {
       throw Exception('Não foi possível ler o arquivo selecionado.');
     }
     final decoded = jsonDecode(utf8.decode(bytes));
     if (decoded is! Map<String, dynamic>) {
       throw Exception('Formato inválido.');
     }
     final confirm = await showDialog<bool>(
       context: context,
       builder: (dialogContext) => AlertDialog(
         title: const Text('Restaurar backup?'),
         content: const Text(
           'Os dados atuais serão substituídos pelos dados do arquivo. '
           'Faça um backup antes de continuar.',
         ),
         actions: [
           TextButton(
             onPressed: () => Navigator.pop(dialogContext, false),
             child: const Text('Cancelar'),
           ),
           FilledButton(
             onPressed: () => Navigator.pop(dialogContext, true),
             child: const Text('Restaurar'),
           ),
         ],
       ),
     );
     if (confirm != true || !mounted) return;
     await Store.restore(decoded);
     await refresh();
     if (mounted) msg(context, 'Backup restaurado com sucesso.');
   } catch (error, stackTrace) {
     debugPrint('Falha ao restaurar backup: $error\\n$stackTrace');
     if (mounted) {
       msg(context, 'Não foi possível restaurar o backup: $error');
     }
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
          'Meu Financeiro',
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
      floatingActionButton: tab == 1
          ? FloatingActionButton.extended(
              onPressed: () => addTx(),
              icon: const Icon(Icons.add),
              label: const Text('Lançamento'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
        selectedIndex: tab,
        onDestinationSelected: (value) => setState(() => tab = value),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            label: 'Início',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long),
            label: 'Lançamentos',
          ),
          NavigationDestination(
            icon: Icon(Icons.flag_outlined),
            label: 'Metas',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_graph),
            label: 'Análises',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            label: 'Ajustes',
          ),
        ],
      ),
    );
  }
  Widget dashboard() {
    final list = monthTx;
    final income = sum(list, 'Entrada', status: 'Recebido');
    final expenses = sum(list, 'Saída', status: 'Pago');
    final pending = sum(list, 'Saída', status: 'Pendente');
    final balance = income - expenses;

    return RefreshIndicator(
      onRefresh: refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Visão geral',
                      style: TextStyle(
                        color: navy,
                        fontSize: 25,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Acompanhe sua vida financeira',
                      style: TextStyle(color: Colors.black54),
                    ),
                  ],
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: IconButton(
                  tooltip: 'Exportar backup',
                  onPressed: backup,
                  icon: const Icon(Icons.cloud_upload_outlined, color: navy),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF172B49), Color(0xFF315FAE)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: navy.withOpacity(.16),
                  blurRadius: 20,
                  offset: const Offset(0, 9),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'SALDO DO MÊS',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),
                    const Icon(Icons.account_balance_wallet_outlined,
                        color: Colors.white70),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  brl.format(balance),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(child: metric('Entradas', income, Colors.white)),
                    const SizedBox(width: 12),
                    Expanded(child: metric('Saídas', expenses, Colors.white70)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Mês anterior',
                  onPressed: () => setState(
                    () => selected = DateTime(selected.year, selected.month - 1),
                  ),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    DateFormat('MMMM yyyy', 'pt_BR').format(selected),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: navy,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Próximo mês',
                  onPressed: () => setState(
                    () => selected = DateTime(selected.year, selected.month + 1),
                  ),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _dashboardMetric(
                  'Entradas',
                  income,
                  green,
                  Icons.south_west_rounded,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _dashboardMetric(
                  'Despesas',
                  expenses,
                  red,
                  Icons.north_east_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: blue.withOpacity(.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.pending_actions, color: blue),
              ),
              title: const Text(
                'Despesas pendentes',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${list.where((t) => t.type == "Saída" && t.status == "Pendente").length} lançamento(s)',
              ),
              trailing: Text(
                brl.format(pending),
                style: const TextStyle(
                  color: blue,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Movimentações recentes',
                  style: TextStyle(
                    color: navy,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => setState(() => tab = 1),
                child: const Text('Ver todas'),
              ),
            ],
          ),
          if (list.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Column(
                children: [
                  Icon(Icons.receipt_long_outlined, size: 34, color: Colors.black38),
                  SizedBox(height: 8),
                  Text(
                    'Nenhuma movimentação neste mês.',
                    style: TextStyle(color: Colors.black54),
                  ),
                ],
              ),
            )
          else
            ...list.take(6).map(txTile),
        ],
      ),
    );
  }

  Widget _dashboardMetric(
    String label,
    double value,
    Color color,
    IconData icon,
  ) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 10),
          Text(label, style: const TextStyle(color: Colors.black54)),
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
              ),
            ),
          ),
        ],
      ),
    );
  }
 Widget metric(String title,double value,Color color)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:const TextStyle(color:Colors.white70)),Text(brl.format(value),style:TextStyle(color:color,fontWeight:FontWeight.w800,fontSize:16))]);
 Widget txTile(Tx t) {
   final isIncome = t.type == 'Entrada';
   final color = isIncome ? green : red;
   final title = t.description.trim().isEmpty ? t.category : t.description;
   return Card(
     elevation: 0,
     color: Colors.white,
     margin: const EdgeInsets.only(bottom: 9),
     shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
     child: ListTile(
       onTap: () => addTx(t),
       contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
       leading: Container(
         width: 44, height: 44,
         decoration: BoxDecoration(color: color.withOpacity(.10), borderRadius: BorderRadius.circular(14)),
         child: Icon(isIncome ? Icons.south_west_rounded : Icons.north_east_rounded, color: color),
       ),
       title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, color: navy)),
       subtitle: Padding(
         padding: const EdgeInsets.only(top: 4),
         child: Text('${t.category} · ${DateFormat('dd/MM/yyyy').format(DateTime.parse(t.date))} · ${t.status}${t.createdAt == null ? '' : ' · Registrado ${formatBrazilTimestamp(t.createdAt!)}'}', maxLines: 1, overflow: TextOverflow.ellipsis),
       ),
       trailing: Text('${isIncome ? '+' : '−'} ${brl.format(t.amount)}', style: TextStyle(fontWeight: FontWeight.w800, color: color, fontSize: 13)),
     ),
   );
 }
 Widget transactions() {
   final filtered = txs.where((t) => ('${t.description} ${t.category} ${t.status}').toLowerCase().contains(query.toLowerCase())).toList();
   final income = filtered.where((t) => t.type == 'Entrada').length;
   final expenses = filtered.length - income;
   return Column(
     crossAxisAlignment: CrossAxisAlignment.start,
     children: [
       Padding(
         padding: const EdgeInsets.fromLTRB(18, 20, 18, 12),
         child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
           const Text('Lançamentos', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: navy)),
           const SizedBox(height: 4),
           Text('${filtered.length} movimentação(ões) encontradas', style: const TextStyle(color: Colors.black54)),
           const SizedBox(height: 16),
           Container(
             decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15)),
             child: TextField(
               decoration: InputDecoration(
                 prefixIcon: const Icon(Icons.search, color: blue),
                 hintText: 'Buscar por descrição, categoria ou situação',
                 hintStyle: const TextStyle(fontSize: 13),
                 border: InputBorder.none,
                 contentPadding: const EdgeInsets.symmetric(vertical: 16),
                 suffixIcon: query.isEmpty ? null : IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => query = '')),
               ),
               onChanged: (v) => setState(() => query = v),
             ),
           ),
           const SizedBox(height: 12),
           Row(children: [
             _transactionCount('$income', 'Entradas', green),
             const SizedBox(width: 9),
             _transactionCount('$expenses', 'Saídas', red),
           ]),
         ]),
       ),
       Expanded(
         child: filtered.isEmpty
           ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
               const Icon(Icons.search_off_rounded, size: 42, color: Colors.black26),
               const SizedBox(height: 10),
               const Text('Nenhum lançamento encontrado', style: TextStyle(fontWeight: FontWeight.w700, color: navy)),
               const SizedBox(height: 4),
               const Text('Tente outra busca ou adicione um lançamento.', style: TextStyle(color: Colors.black54)),
             ]))
           : ListView.builder(
               padding: const EdgeInsets.fromLTRB(14, 2, 14, 100),
               itemCount: filtered.length,
               itemBuilder: (_, i) => Dismissible(
                 key: ValueKey(filtered[i].id),
                 background: Container(color: red, alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 20), child: const Icon(Icons.delete_outline, color: Colors.white)),
                 direction: DismissDirection.endToStart,
                 confirmDismiss: (_) async {
                   final transaction = filtered[i];
                   return await showDialog<bool>(
                     context: context,
                     builder: (dialogContext) => AlertDialog(
                       title: const Text('Excluir lançamento?'),
                       content: Text('O lançamento "${transaction.description.trim().isEmpty ? transaction.category : transaction.description}" será removido permanentemente deste aparelho.'),
                       actions: [
                         TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
                         FilledButton(
                           style: FilledButton.styleFrom(backgroundColor: red),
                           onPressed: () => Navigator.pop(dialogContext, true),
                           child: const Text('Excluir'),
                         ),
                       ],
                     ),
                   ) ?? false;
                 },
                 onDismissed: (_) async {
                   await Store.deleteTx(filtered[i].id!);
                   await refresh();
                 },
                 child: txTile(filtered[i]),
               ),
             ),
       ),
     ],
   );
 }
 Widget _transactionCount(String count, String label, Color color) => Expanded(
   child: Container(
     padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
     decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(13)),
     child: Row(children: [
       Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
       const SizedBox(width: 7),
       Text(count, style: TextStyle(color: color, fontWeight: FontWeight.w800)),
       const SizedBox(width: 5),
       Expanded(child: Text(label, style: const TextStyle(color: Colors.black54, fontSize: 12), overflow: TextOverflow.ellipsis)),
     ]),
   ),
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

 Widget goalsPage() => ListView(
   padding: const EdgeInsets.all(16),
   children: [
     Row(
       children: [
         const Expanded(
           child: Text('Minhas metas', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
         ),
         FilledButton.icon(
           onPressed: () => addGoal(),
           icon: const Icon(Icons.add),
           label: const Text('Nova meta'),
         ),
       ],
     ),
     const SizedBox(height: 12),
     if (goals.isEmpty)
       const Center(
         child: Padding(
           padding: EdgeInsets.all(30),
           child: Text('Crie uma meta para acompanhar seu progresso.'),
         ),
       ),
     ...goals.map((goal) => Card(
       child: Padding(
         padding: const EdgeInsets.all(16),
         child: Column(
           crossAxisAlignment: CrossAxisAlignment.start,
           children: [
             Row(
               children: [
                 Expanded(
                   child: Text(
                     goal.name,
                     style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                   ),
                 ),
                 IconButton(
                   tooltip: 'Editar meta',
                   onPressed: () => addGoal(goal),
                   icon: const Icon(Icons.edit),
                 ),
                 IconButton(
                   tooltip: 'Excluir meta',
                   onPressed: () async {
                     final confirmed = await showDialog<bool>(
                       context: context,
                       builder: (dialogContext) => AlertDialog(
                         title: const Text('Excluir meta?'),
                         content: Text('A meta "${goal.name}" será removida permanentemente.'),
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
                     if (confirmed == true) {
                       try {
                         await Store.deleteGoal(goal.id!);
                         await refresh();
                       } catch (error, stackTrace) {
                         debugPrint('Falha ao excluir meta: $error');
                         debugPrintStack(stackTrace: stackTrace);
                         if (mounted) msg(context, 'Não foi possível excluir a meta.');
                       }
                     }
                   },
                   icon: const Icon(Icons.delete_outline),
                 ),
               ],
             ),
             LinearProgressIndicator(
               value: goal.target <= 0 ? 0 : (goal.saved / goal.target).clamp(0, 1).toDouble(),
             ),
             const SizedBox(height: 8),
             Text(
               '${brl.format(goal.saved)} de ${brl.format(goal.target)} · ${(goal.target <= 0 ? 0 : goal.saved / goal.target * 100).toStringAsFixed(0)}%',
             ),
             Align(
               alignment: Alignment.centerRight,
               child: TextButton.icon(
                 onPressed: () => _addToGoal(goal),
                 icon: const Icon(Icons.savings_outlined),
                 label: const Text('Guardar valor'),
               ),
             ),
           ],
         ),
       ),
     )),
   ],
 );
 Widget insights(){final list=monthTx;final inc=sum(list,'Entrada',status:'Recebido'),exp=sum(list,'Saída',status:'Pago'),pend=sum(list,'Saída',status:'Pendente');final now=nowBrazil();final isCurrentMonth=selected.year==now.year&&selected.month==now.month;final elapsedDays=isCurrentMonth?now.day:DateTime(selected.year,selected.month+1,0).day;final forecast=exp/max(1,elapsedDays)*DateTime(selected.year,selected.month+1,0).day;final groups=<String,double>{};for(final t in list.where((x)=>x.type=='Saída'&&x.status=='Pago')){groups[t.category]=(groups[t.category]??0)+t.amount;}final top=groups.entries.toList()..sort((a,b)=>b.value.compareTo(a.value));return ListView(padding:const EdgeInsets.all(16),children:[const Text('Inteligência financeira',style:TextStyle(fontSize:22,fontWeight:FontWeight.w800)),const SizedBox(height:12),metricCard('Entradas recebidas',inc,green),metricCard('Despesas pagas',exp,red),metricCard('Despesas pendentes',pend,blue),metricCard('Projeção de gastos do mês',forecast,navy),const SizedBox(height:16),const Text('Gastos por categoria',style:TextStyle(fontWeight:FontWeight.w800,fontSize:17)),...top.map((e)=>Card(child:ListTile(title:Text(e.key),trailing:Text(brl.format(e.value),style:const TextStyle(fontWeight:FontWeight.bold))))) ]);}
 Widget metricCard(String label,double value,Color c)=>Card(child:ListTile(title:Text(label),trailing:Text(brl.format(value),style:TextStyle(color:c,fontWeight:FontWeight.w800))));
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
 Widget settings()=>ListView(padding:const EdgeInsets.all(16),children:[
   const Text('Ajustes',style:TextStyle(fontSize:22,fontWeight:FontWeight.w800)),
   const SizedBox(height:8),
   Card(child:ListTile(leading:const Icon(Icons.category_outlined),title:const Text('Categorias'),subtitle:const Text('Crie categorias para entradas e despesas'),trailing:const Icon(Icons.chevron_right),onTap:manageCategories)),
   Card(child:ListTile(leading:const Icon(Icons.backup),title:const Text('Exportar backup'),subtitle:const Text('Salve uma cópia dos seus dados'),onTap:backup)),
   Card(child:ListTile(leading:const Icon(Icons.restore),title:const Text('Restaurar backup'),subtitle:const Text('Importar dados de um arquivo'),onTap:restore)),
   Card(child:ListTile(leading:const Icon(Icons.lock_outline),title:const Text('Configurar ou alterar PIN'),subtitle:const Text('Proteja a abertura do aplicativo'),onTap:()async{
     final c=TextEditingController();
     final v=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:const Text('PIN de 6 dígitos'),content:TextField(controller:c,keyboardType:TextInputType.number,inputFormatters:[FilteringTextInputFormatter.digitsOnly,LengthLimitingTextInputFormatter(6)],maxLength:6,obscureText:true,decoration:const InputDecoration(hintText:'Digite o novo PIN')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),FilledButton(onPressed:()=>Navigator.pop(ctx,c.text),child:const Text('Salvar'))]));
     if (v != null &&
         v.length == 6 &&
         v.codeUnits.every((unit) => unit >= 48 && unit <= 57)) {
       final prefs = await SharedPreferences.getInstance();
       await prefs.setString('pin_hash', sha256.convert(utf8.encode(v)).toString());
       if (mounted) msg(context, 'PIN atualizado.');
     } else if (v != null && mounted) {
       msg(context, 'O PIN precisa ter exatamente 6 números.');
     }
     c.dispose();
   })),
   const Padding(padding:EdgeInsets.all(12),child:Text('Os dados são armazenados localmente neste aparelho. Exporte backups regularmente. O PIN protege o acesso à interface, mas não criptografa o banco de dados.')),
 ]);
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
  late TextEditingController amount, description, notes;
  List<String> cats = [];
  Timer? autosaveTimer;
  int? draftId;
  bool autosaving = false;
  int editVersion = 0;
  int savedVersion = 0;

  @override
  void initState() {
    super.initState();
    final o = widget.old;
    type = o?.type ?? 'Saída';
    status = o?.status ?? 'Pago';
    date = o?.date ?? day(nowBrazil());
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
      if (mounted && request == categoryRequest) {
        msg(context, 'Não foi possível carregar as categorias.');
      }
    }
  }

  @override
  void dispose() {
    autosaveTimer?.cancel();
    amount.dispose();
    description.dispose();
    notes.dispose();
    super.dispose();
  }

  void normalizeAmount() {
    final value = parseMoney(amount.text);
    if (value != null && value >= 0) amount.value = TextEditingValue(text: moneyInputText(value), selection: TextSelection.collapsed(offset: moneyInputText(value).length));
    scheduleAutosave();
  }

  Future<bool> _flushAutosave() async {
    autosaveTimer?.cancel();
    while (autosaving) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (!mounted) return false;
    }

    while (mounted) {
      autosaveTimer?.cancel();
      final currentForm = form.currentState;
      if (currentForm == null || !currentForm.validate() || category.isEmpty) {
        return true;
      }
      final value = parseMoney(amount.text);
      if (value == null || value <= 0) return true;
      if (savedVersion >= editVersion && draftId != null) return true;

      final versionBeingSaved = editVersion;
      final draft = Tx(
        id: draftId,
        type: type,
        date: date.trim(),
        category: category,
        description: description.text.trim(),
        amount: value,
        status: status,
        notes: notes.text.trim(),
        createdAt: widget.old?.createdAt,
      );
      try {
        autosaving = true;
        await Store.saveTx(draft);
        draftId = draft.id;
        savedVersion = versionBeingSaved;
      } catch (error, stackTrace) {
        debugPrint('Falha ao concluir salvamento do lançamento: $error');
        debugPrintStack(stackTrace: stackTrace);
        if (mounted) msg(context, 'Não foi possível salvar. Tente novamente.');
        return false;
      } finally {
        autosaving = false;
      }

      if (savedVersion >= editVersion) return true;
    }
    return false;
  }

  void scheduleAutosave() {
    editVersion++;
    _queueAutosave();
  }

  void _queueAutosave() {
    autosaveTimer?.cancel();
    autosaveTimer = Timer(const Duration(milliseconds: 700), () async {
      if (!mounted) return;
      if (autosaving) {
        _queueAutosave();
        return;
      }
      final currentForm = form.currentState;
      if (currentForm == null || !currentForm.validate() || category.isEmpty) return;
      final value = parseMoney(amount.text);
      if (value == null || value <= 0) return;
      final versionBeingSaved = editVersion;
      autosaving = true;
      final draft = Tx(id: draftId, type: type, date: date.trim(), category: category, description: description.text.trim(), amount: value, status: status, notes: notes.text.trim(), createdAt: widget.old?.createdAt);
      try {
        await Store.saveTx(draft);
        draftId = draft.id;
        savedVersion = versionBeingSaved;
      } catch (error, stackTrace) {
        debugPrint('Falha ao salvar lançamento automaticamente: $error');
        debugPrintStack(stackTrace: stackTrace);
      } finally {
        autosaving = false;
        if (mounted && savedVersion < editVersion) _queueAutosave();
      }
    });
  }

  InputDecoration field(String label, IconData icon, {String? hint}) =>
      InputDecoration(labelText: label, hintText: hint, prefixIcon: Icon(icon),
        filled: true, fillColor: const Color(0xFFF5F7FB),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: blue, width: 1.5)));

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: Colors.white,
    surfaceTintColor: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
    titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 8),
    contentPadding: const EdgeInsets.fromLTRB(22, 8, 22, 8),
    actionsPadding: const EdgeInsets.fromLTRB(22, 8, 22, 20),
    title: Row(children: [
      Container(width: 44, height: 44, decoration: BoxDecoration(color: blue.withOpacity(.10), borderRadius: BorderRadius.circular(14)),
        child: Icon(widget.old == null ? Icons.add_card_rounded : Icons.edit_note_rounded, color: blue)),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.old == null ? 'Novo lançamento' : 'Editar lançamento', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: navy)),
        const SizedBox(height: 2),
        const Text('Preencha os detalhes da movimentação', style: TextStyle(fontSize: 11, color: Colors.black54, fontWeight: FontWeight.w400)),
      ])),
    ]),
    content: SizedBox(width: 420, child: SingleChildScrollView(child: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
      DropdownButtonFormField<String>(value: type, decoration: field('Tipo de movimentação', Icons.swap_vert_rounded),
        items: const [DropdownMenuItem(value: 'Entrada', child: Text('Entrada')), DropdownMenuItem(value: 'Saída', child: Text('Saída'))],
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
            scheduleAutosave();
          } catch (error, stackTrace) {
            debugPrint('Falha ao trocar categorias: $error');
            debugPrintStack(stackTrace: stackTrace);
            if (mounted && request == categoryRequest) {
              msg(context, 'Não foi possível carregar as categorias.');
            }
          }
        }),
      const SizedBox(height: 12),
      TextFormField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) => scheduleAutosave(),
        onEditingComplete: normalizeAmount,
        decoration: field('Valor', Icons.payments_outlined, hint: '0,00'),
        validator: (v) => parseMoney(v ?? '') == null || parseMoney(v ?? '')! <= 0 ? 'Informe um valor maior que zero' : null),
      const SizedBox(height: 12),
      TextFormField(controller: description, onChanged: (_) => scheduleAutosave(), decoration: field('Descrição', Icons.edit_outlined, hint: 'Ex.: Compra no mercado')),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(value: cats.contains(category) ? category : null, decoration: field('Categoria', Icons.category_outlined),
        items: cats.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) { category = v ?? ''; scheduleAutosave(); }),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(value: status, decoration: field('Situação', Icons.flag_outlined),
        items: (type == 'Entrada' ? ['Recebido', 'Pendente'] : ['Pago', 'Pendente']).map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) { status = v!; scheduleAutosave(); }),
      const SizedBox(height: 12),
      TextFormField(initialValue: date, decoration: field('Data da movimentação', Icons.calendar_today_outlined, hint: 'AAAA-MM-DD'),
        onChanged: (v) { date = v; scheduleAutosave(); }, validator: (v) => isValidIsoDate((v ?? '').trim()) ? null : 'Use uma data válida: AAAA-MM-DD'),
      const SizedBox(height: 12),
      TextFormField(controller: notes, maxLines: 2, onChanged: (_) => scheduleAutosave(), decoration: field('Observações (opcional)', Icons.notes_rounded)),
    ])))),
    actions: [
      OutlinedButton(onPressed: () async { if (await _flushAutosave() && mounted) Navigator.pop(context); }, style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13)), child: const Text('Concluir')),
      FilledButton.icon(onPressed: () async {
        if (!form.currentState!.validate() || category.isEmpty) return;
        if (!await _flushAutosave() || !mounted) return;
        Navigator.pop(context, Tx(id: draftId ?? widget.old?.id, type: type, date: date.trim(), category: category, description: description.text.trim(), amount: parseMoney(amount.text)!, status: status, notes: notes.text.trim(), createdAt: widget.old?.createdAt));
      },
        style: FilledButton.styleFrom(backgroundColor: blue, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13)),
        icon: const Icon(Icons.check_rounded, size: 18), label: const Text('Salvar lançamento')),
    ],
  );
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
    deadline = TextEditingController(text: o?.deadline ?? '');
  }

  @override
  void dispose() {
    autosaveTimer?.cancel();
    name.dispose();
    target.dispose();
    deadline.dispose();
    super.dispose();
  }

  void normalizeTarget() {
    final value = parseMoney(target.text);
    if (value != null && value >= 0) target.value = TextEditingValue(text: moneyInputText(value), selection: TextSelection.collapsed(offset: moneyInputText(value).length));
    scheduleAutosave();
  }

  Future<bool> _flushAutosave() async {
    autosaveTimer?.cancel();
    while (autosaving) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (!mounted) return false;
    }

    while (mounted) {
      autosaveTimer?.cancel();
      final currentForm = form.currentState;
      if (currentForm == null || !currentForm.validate()) return true;
      final value = parseMoney(target.text);
      if (value == null || value <= 0) return true;
      if (savedVersion >= editVersion && draftId != null) return true;

      final versionBeingSaved = editVersion;
      final draft = Goal(
        id: draftId,
        name: name.text.trim(),
        deadline: deadline.text.trim(),
        target: value,
        saved: widget.old?.saved ?? 0,
      );
      try {
        autosaving = true;
        await Store.saveGoal(draft);
        draftId = draft.id;
        savedVersion = versionBeingSaved;
      } catch (error, stackTrace) {
        debugPrint('Falha ao concluir salvamento da meta: $error');
        debugPrintStack(stackTrace: stackTrace);
        if (mounted) msg(context, 'Não foi possível salvar. Tente novamente.');
        return false;
      } finally {
        autosaving = false;
      }

      if (savedVersion >= editVersion) return true;
    }
    return false;
  }

  void scheduleAutosave() {
    editVersion++;
    _queueAutosave();
  }

  void _queueAutosave() {
    autosaveTimer?.cancel();
    autosaveTimer = Timer(const Duration(milliseconds: 700), () async {
      if (!mounted) return;
      if (autosaving) {
        _queueAutosave();
        return;
      }
      final currentForm = form.currentState;
      if (currentForm == null || !currentForm.validate()) return;
      final value = parseMoney(target.text);
      if (value == null || value <= 0) return;
      final versionBeingSaved = editVersion;
      autosaving = true;
      final draft = Goal(id: draftId, name: name.text.trim(), deadline: deadline.text.trim(), target: value, saved: widget.old?.saved ?? 0);
      try {
        await Store.saveGoal(draft);
        draftId = draft.id;
        savedVersion = versionBeingSaved;
      } catch (error, stackTrace) {
        debugPrint('Falha ao salvar meta automaticamente: $error');
        debugPrintStack(stackTrace: stackTrace);
      } finally {
        autosaving = false;
        if (mounted && savedVersion < editVersion) _queueAutosave();
      }
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: Colors.white,
    surfaceTintColor: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
    title: Row(children: [
      Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(color: green.withOpacity(.10), borderRadius: BorderRadius.circular(14)),
        child: const Icon(Icons.flag_rounded, color: green),
      ),
      const SizedBox(width: 12),
      Expanded(child: Text(widget.old == null ? 'Nova meta' : 'Editar meta', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: navy))),
    ]),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: name,
              onChanged: (_) => scheduleAutosave(),
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nome da meta', prefixIcon: Icon(Icons.track_changes_rounded)),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Informe o nome da meta' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: target,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => scheduleAutosave(),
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
              onChanged: (_) => scheduleAutosave(),
              decoration: const InputDecoration(labelText: 'Prazo (opcional)', hintText: 'AAAA-MM-DD', prefixIcon: Icon(Icons.event_outlined)),
              validator: (v) {
                final value = (v ?? '').trim();
                return value.isNotEmpty && !isValidIsoDate(value) ? 'Use uma data válida: AAAA-MM-DD' : null;
              },
            ),
          ]),
        ),
      ),
    ),
    actions: [
      OutlinedButton(
        onPressed: () async {
          if (await _flushAutosave() && mounted) Navigator.pop(context);
        },
        child: const Text('Concluir'),
      ),
      FilledButton.icon(
        onPressed: () async {
          if (!form.currentState!.validate()) return;
          if (!await _flushAutosave() || !mounted) return;
          Navigator.pop(context, Goal(
            id: draftId ?? widget.old?.id,
            name: name.text.trim(),
            deadline: deadline.text.trim(),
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

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: navy,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, color: Colors.white, size: 48),
                const SizedBox(height: 20),
                const Text(
                  'Meu Financeiro',
                  style: TextStyle(
                    color: Colors.white,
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
                  obscureText: true,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    errorText: error,
                    counterStyle: const TextStyle(color: Colors.white70),
                  ),
                ),
                FilledButton(
                  onPressed: () async {
                    final prefs = await SharedPreferences.getInstance();
                    final hash = sha256.convert(utf8.encode(c.text)).toString();
                    if (hash == prefs.getString('pin_hash')) {
                      widget.onUnlock();
                    } else {
                      setState(() => error = 'PIN incorreto');
                    }
                  },
                  child: const Text('Desbloquear'),
                ),
              ],
            ),
          ),
        ),
      );}
void msg(BuildContext c,String s)=>ScaffoldMessenger.of(c).showSnackBar(SnackBar(content:Text(s)));
class FileX{final String path;FileX(this.path);Future<void> write(String text)async{final f=File(path);await f.create(recursive:true);await f.writeAsString(text);}}
);
    if (thousands.hasMatch(input)) {
      normalized = input.replaceAll('.', '');
    } else if (decimal.hasMatch(input)) {
      normalized = input;
    } else {
      return null;
    }
  } else {
    if (!RegExp(r'^\\d+

class Tx {
  int? id; String type, date, category, description, status, method, notes; String? createdAt;
  double amount;
  Tx({this.id, required this.type, required this.date, required this.category, required this.description, required this.status, required this.amount, this.method='', this.notes='', this.createdAt});
  Map<String,Object?> toMap()=>{'id':id,'type':type,'date':date,'category':category,'description':description,'status':status,'amount':amount,'method':method,'notes':notes,'created_at':createdAt};
  factory Tx.fromMap(Map<String,Object?> m)=>Tx(id:m['id'] as int?,type:m['type'] as String,date:m['date'] as String,category:m['category'] as String,description:m['description'] as String,status:m['status'] as String,amount:(m['amount'] as num).toDouble(),method:(m['method']??'') as String,notes:(m['notes']??'') as String,createdAt:m['created_at'] as String?);
}
class Goal {
  int? id; String name, deadline; double target, saved;
  Goal({this.id,required this.name,required this.deadline,required this.target,required this.saved});
    Map<String,Object?> toMap()=>{'id':id,'name':name,'deadline':deadline,'target':target,'saved':saved};
  factory Goal.fromMap(Map<String,Object?> m)=>Goal(id:m['id'] as int?,name:m['name'] as String,deadline:m['deadline'] as String,target:(m['target'] as num).toDouble(),saved:(m['saved'] as num).toDouble());
}
class Store {
  static Database? _db;
  static Future<Database> get db async {
    if(_db!=null)return _db!;
    final dir=await getDatabasesPath();
    _db=await openDatabase(p.join(dir,'meu_financeiro.db'),version:2,onUpgrade:(d,oldVersion,newVersion) async { if(oldVersion<2) await d.execute('ALTER TABLE transactions ADD COLUMN created_at TEXT'); },onCreate:(d,v) async {
      await d.execute('CREATE TABLE transactions(id INTEGER PRIMARY KEY AUTOINCREMENT,type TEXT NOT NULL,date TEXT NOT NULL,category TEXT NOT NULL,description TEXT NOT NULL,status TEXT NOT NULL,amount REAL NOT NULL,method TEXT,notes TEXT,created_at TEXT)');
      await d.execute('CREATE TABLE goals(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,deadline TEXT,target REAL NOT NULL,saved REAL NOT NULL DEFAULT 0)');
      await d.execute('CREATE TABLE categories(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,type TEXT NOT NULL,UNIQUE(name,type))');
      for(final c in defaults){await d.insert('categories',{'name':c.$1,'type':c.$2},conflictAlgorithm:ConflictAlgorithm.ignore);}
    });
    return _db!;
  }
  static const defaults=[('Benefício','Entrada'),('Salário','Entrada'),('Trabalho / serviço','Entrada'),('Publicidade / divulgação','Entrada'),('Parceria','Entrada'),('Venda','Entrada'),('Reembolso','Entrada'),('Outras entradas','Entrada'),('Moradia','Saída'),('Alimentação','Saída'),('Família','Saída'),('Transporte','Saída'),('Saúde','Saída'),('Academia','Saída'),('Assinaturas','Saída'),('Lazer','Saída'),('Compras pessoais','Saída'),('Educação','Saída'),('Outras despesas','Saída')];
  static Future<List<Tx>> txs() async => (await (await db).query('transactions',orderBy:'date DESC,id DESC')).map(Tx.fromMap).toList();
  static Future<List<Goal>> goals() async => (await (await db).query('goals',orderBy:'id DESC')).map(Goal.fromMap).toList();
  static Future<void> saveTx(Tx t) async {final d=await db;if(t.id==null){t.createdAt=nowBrazil().toIso8601String();t.id=await d.insert('transactions',t.toMap());}else{await d.update('transactions',t.toMap(),where:'id=?',whereArgs:[t.id]);}}
  static Future<void> deleteTx(int id) async { await (await db).delete('transactions',where:'id=?',whereArgs:[id]); }
  static Future<void> saveGoal(Goal g) async {final d=await db;if(g.id==null){g.id=await d.insert('goals',g.toMap());}else{await d.update('goals',g.toMap(),where:'id=?',whereArgs:[g.id]);}}
  static Future<void> deleteGoal(int id) async { await (await db).delete('goals',where:'id=?',whereArgs:[id]); }
  static Future<bool> addCategory(String name, String type) async {
    final normalizedName = name.trim();
    if (normalizedName.isEmpty) return false;
    final database = await db;
    final existing = await database.query(
      'categories',
      columns: ['name'],
      where: 'type = ?',
      whereArgs: [type],
    );
    final alreadyExists = existing.any(
      (row) => (row['name'] as String).trim().toLowerCase() ==
          normalizedName.toLowerCase(),
    );
    if (alreadyExists) return false;
    await database.insert('categories', {
      'name': normalizedName,
      'type': type,
    });
    return true;
  }
  static Future<List<String>> categories(String t) async => (await (await db).query('categories',columns:['name'],where:'type=?',whereArgs:[t],orderBy:'name')).map((e)=>e['name'] as String).toList();
  static Future<Map<String,dynamic>> backup() async {final d=await db;return {'format':'meu-financeiro-backup-v1','createdAt':nowBrazil().toIso8601String(),'transactions':await d.query('transactions'),'goals':await d.query('goals'),'categories':await d.query('categories')};}
  static Future<void> restore(Map<String,dynamic> data) async {
    if (data['format'] != 'meu-financeiro-backup-v1') {
      throw Exception('Arquivo de backup não reconhecido.');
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
          saved is! num || !saved.isFinite || saved < 0) {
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
      if (!categoryKeys.add('${type.toString()}::${name.trim().toLowerCase()}')) {
        throw Exception('O backup contém categorias repetidas.');
      }
      categories.add(row);
    }

    final availableCategories = categories
        .map((row) => '${row['type']}::${(row['name'] as String).trim().toLowerCase()}')
        .toSet();
    for (final row in transactions) {
      final key = '${row['type']}::${(row['category'] as String).trim().toLowerCase()}';
      if (!availableCategories.contains(key)) {
        throw Exception('Um lançamento usa uma categoria ausente no backup.');
      }
    }

    final d = await db;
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
    });
  }
}
class App extends StatefulWidget {const App({super.key});@override State<App> createState()=>_AppState();}
class _AppState extends State<App> {
 int tab=0; DateTime selected=nowBrazil(); List<Tx> txs=[];List<Goal> goals=[];bool loading=true,locked=false;String query='';String? loadError;
 @override void initState(){super.initState();_load();_checkPin();}
 Future<void> _checkPin() async {final prefs=await SharedPreferences.getInstance();if(prefs.getString('pin_hash')!=null&&mounted)setState(()=>locked=true);}
 Future<void> _load() async {
   if (mounted) setState(() { loading = true; loadError = null; });
   try {
     final loadedTxs = await Store.txs();
     final loadedGoals = await Store.goals();
     if (!mounted) return;
     setState(() {
       txs = loadedTxs;
       goals = loadedGoals;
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
 Future<void> addTx([Tx? old]) async {final result=await showDialog<Tx>(context:context,builder:(_)=>TxDialog(old:old));if(result!=null) await Store.saveTx(result);await refresh();}
 Future<void> addGoal([Goal? old]) async {final result=await showDialog<Goal>(context:context,builder:(_)=>GoalDialog(old:old));if(result!=null) await Store.saveGoal(result);await refresh();}
 Future<void> backup() async {
   try {
     final data = await Store.backup();
     final dir = await getApplicationDocumentsDirectory();
     final file = FileX('${dir.path}/meu-financeiro-backup-${day(nowBrazil())}.json');
     await file.write(jsonEncode(data));
     if (!mounted) return;
     await Share.shareXFiles(
       [XFile(file.path)],
       text: 'Backup do Meu Financeiro',
     );
   } catch (error, stackTrace) {
     debugPrint('Falha ao criar backup: $error\\n$stackTrace');
     if (mounted) msg(context, 'Não foi possível criar o backup. Tente novamente.');
   }
 }

 Future<void> restore() async {
   try {
     final pick = await FilePicker.platform.pickFiles(
       type: FileType.custom,
       allowedExtensions: ['json'],
       withData: true,
     );
     if (pick == null || !mounted) return;
     final bytes = pick.files.single.bytes;
     if (bytes == null) {
       throw Exception('Não foi possível ler o arquivo selecionado.');
     }
     final decoded = jsonDecode(utf8.decode(bytes));
     if (decoded is! Map<String, dynamic>) {
       throw Exception('Formato inválido.');
     }
     final confirm = await showDialog<bool>(
       context: context,
       builder: (dialogContext) => AlertDialog(
         title: const Text('Restaurar backup?'),
         content: const Text(
           'Os dados atuais serão substituídos pelos dados do arquivo. '
           'Faça um backup antes de continuar.',
         ),
         actions: [
           TextButton(
             onPressed: () => Navigator.pop(dialogContext, false),
             child: const Text('Cancelar'),
           ),
           FilledButton(
             onPressed: () => Navigator.pop(dialogContext, true),
             child: const Text('Restaurar'),
           ),
         ],
       ),
     );
     if (confirm != true || !mounted) return;
     await Store.restore(decoded);
     await refresh();
     if (mounted) msg(context, 'Backup restaurado com sucesso.');
   } catch (error, stackTrace) {
     debugPrint('Falha ao restaurar backup: $error\\n$stackTrace');
     if (mounted) {
       msg(context, 'Não foi possível restaurar o backup: $error');
     }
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
          'Meu Financeiro',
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
      floatingActionButton: tab == 1
          ? FloatingActionButton.extended(
              onPressed: () => addTx(),
              icon: const Icon(Icons.add),
              label: const Text('Lançamento'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
        selectedIndex: tab,
        onDestinationSelected: (value) => setState(() => tab = value),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            label: 'Início',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long),
            label: 'Lançamentos',
          ),
          NavigationDestination(
            icon: Icon(Icons.flag_outlined),
            label: 'Metas',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_graph),
            label: 'Análises',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            label: 'Ajustes',
          ),
        ],
      ),
    );
  }
  Widget dashboard() {
    final list = monthTx;
    final income = sum(list, 'Entrada', status: 'Recebido');
    final expenses = sum(list, 'Saída', status: 'Pago');
    final pending = sum(list, 'Saída', status: 'Pendente');
    final balance = income - expenses;

    return RefreshIndicator(
      onRefresh: refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Visão geral',
                      style: TextStyle(
                        color: navy,
                        fontSize: 25,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Acompanhe sua vida financeira',
                      style: TextStyle(color: Colors.black54),
                    ),
                  ],
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: IconButton(
                  tooltip: 'Exportar backup',
                  onPressed: backup,
                  icon: const Icon(Icons.cloud_upload_outlined, color: navy),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF172B49), Color(0xFF315FAE)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: navy.withOpacity(.16),
                  blurRadius: 20,
                  offset: const Offset(0, 9),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'SALDO DO MÊS',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),
                    const Icon(Icons.account_balance_wallet_outlined,
                        color: Colors.white70),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  brl.format(balance),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(child: metric('Entradas', income, Colors.white)),
                    const SizedBox(width: 12),
                    Expanded(child: metric('Saídas', expenses, Colors.white70)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Mês anterior',
                  onPressed: () => setState(
                    () => selected = DateTime(selected.year, selected.month - 1),
                  ),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    DateFormat('MMMM yyyy', 'pt_BR').format(selected),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: navy,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Próximo mês',
                  onPressed: () => setState(
                    () => selected = DateTime(selected.year, selected.month + 1),
                  ),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _dashboardMetric(
                  'Entradas',
                  income,
                  green,
                  Icons.south_west_rounded,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _dashboardMetric(
                  'Despesas',
                  expenses,
                  red,
                  Icons.north_east_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: blue.withOpacity(.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.pending_actions, color: blue),
              ),
              title: const Text(
                'Despesas pendentes',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${list.where((t) => t.type == "Saída" && t.status == "Pendente").length} lançamento(s)',
              ),
              trailing: Text(
                brl.format(pending),
                style: const TextStyle(
                  color: blue,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Movimentações recentes',
                  style: TextStyle(
                    color: navy,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => setState(() => tab = 1),
                child: const Text('Ver todas'),
              ),
            ],
          ),
          if (list.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Column(
                children: [
                  Icon(Icons.receipt_long_outlined, size: 34, color: Colors.black38),
                  SizedBox(height: 8),
                  Text(
                    'Nenhuma movimentação neste mês.',
                    style: TextStyle(color: Colors.black54),
                  ),
                ],
              ),
            )
          else
            ...list.take(6).map(txTile),
        ],
      ),
    );
  }

  Widget _dashboardMetric(
    String label,
    double value,
    Color color,
    IconData icon,
  ) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 10),
          Text(label, style: const TextStyle(color: Colors.black54)),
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
              ),
            ),
          ),
        ],
      ),
    );
  }
 Widget metric(String title,double value,Color color)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:const TextStyle(color:Colors.white70)),Text(brl.format(value),style:TextStyle(color:color,fontWeight:FontWeight.w800,fontSize:16))]);
 Widget txTile(Tx t) {
   final isIncome = t.type == 'Entrada';
   final color = isIncome ? green : red;
   final title = t.description.trim().isEmpty ? t.category : t.description;
   return Card(
     elevation: 0,
     color: Colors.white,
     margin: const EdgeInsets.only(bottom: 9),
     shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
     child: ListTile(
       onTap: () => addTx(t),
       contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
       leading: Container(
         width: 44, height: 44,
         decoration: BoxDecoration(color: color.withOpacity(.10), borderRadius: BorderRadius.circular(14)),
         child: Icon(isIncome ? Icons.south_west_rounded : Icons.north_east_rounded, color: color),
       ),
       title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, color: navy)),
       subtitle: Padding(
         padding: const EdgeInsets.only(top: 4),
         child: Text('${t.category} · ${DateFormat('dd/MM/yyyy').format(DateTime.parse(t.date))} · ${t.status}${t.createdAt == null ? '' : ' · Registrado ${formatBrazilTimestamp(t.createdAt!)}'}', maxLines: 1, overflow: TextOverflow.ellipsis),
       ),
       trailing: Text('${isIncome ? '+' : '−'} ${brl.format(t.amount)}', style: TextStyle(fontWeight: FontWeight.w800, color: color, fontSize: 13)),
     ),
   );
 }
 Widget transactions() {
   final filtered = txs.where((t) => ('${t.description} ${t.category} ${t.status}').toLowerCase().contains(query.toLowerCase())).toList();
   final income = filtered.where((t) => t.type == 'Entrada').length;
   final expenses = filtered.length - income;
   return Column(
     crossAxisAlignment: CrossAxisAlignment.start,
     children: [
       Padding(
         padding: const EdgeInsets.fromLTRB(18, 20, 18, 12),
         child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
           const Text('Lançamentos', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: navy)),
           const SizedBox(height: 4),
           Text('${filtered.length} movimentação(ões) encontradas', style: const TextStyle(color: Colors.black54)),
           const SizedBox(height: 16),
           Container(
             decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15)),
             child: TextField(
               decoration: InputDecoration(
                 prefixIcon: const Icon(Icons.search, color: blue),
                 hintText: 'Buscar por descrição, categoria ou situação',
                 hintStyle: const TextStyle(fontSize: 13),
                 border: InputBorder.none,
                 contentPadding: const EdgeInsets.symmetric(vertical: 16),
                 suffixIcon: query.isEmpty ? null : IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => query = '')),
               ),
               onChanged: (v) => setState(() => query = v),
             ),
           ),
           const SizedBox(height: 12),
           Row(children: [
             _transactionCount('$income', 'Entradas', green),
             const SizedBox(width: 9),
             _transactionCount('$expenses', 'Saídas', red),
           ]),
         ]),
       ),
       Expanded(
         child: filtered.isEmpty
           ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
               const Icon(Icons.search_off_rounded, size: 42, color: Colors.black26),
               const SizedBox(height: 10),
               const Text('Nenhum lançamento encontrado', style: TextStyle(fontWeight: FontWeight.w700, color: navy)),
               const SizedBox(height: 4),
               const Text('Tente outra busca ou adicione um lançamento.', style: TextStyle(color: Colors.black54)),
             ]))
           : ListView.builder(
               padding: const EdgeInsets.fromLTRB(14, 2, 14, 100),
               itemCount: filtered.length,
               itemBuilder: (_, i) => Dismissible(
                 key: ValueKey(filtered[i].id),
                 background: Container(color: red, alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 20), child: const Icon(Icons.delete_outline, color: Colors.white)),
                 direction: DismissDirection.endToStart,
                 confirmDismiss: (_) async {
                   final transaction = filtered[i];
                   return await showDialog<bool>(
                     context: context,
                     builder: (dialogContext) => AlertDialog(
                       title: const Text('Excluir lançamento?'),
                       content: Text('O lançamento "${transaction.description.trim().isEmpty ? transaction.category : transaction.description}" será removido permanentemente deste aparelho.'),
                       actions: [
                         TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
                         FilledButton(
                           style: FilledButton.styleFrom(backgroundColor: red),
                           onPressed: () => Navigator.pop(dialogContext, true),
                           child: const Text('Excluir'),
                         ),
                       ],
                     ),
                   ) ?? false;
                 },
                 onDismissed: (_) async {
                   await Store.deleteTx(filtered[i].id!);
                   await refresh();
                 },
                 child: txTile(filtered[i]),
               ),
             ),
       ),
     ],
   );
 }
 Widget _transactionCount(String count, String label, Color color) => Expanded(
   child: Container(
     padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
     decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(13)),
     child: Row(children: [
       Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
       const SizedBox(width: 7),
       Text(count, style: TextStyle(color: color, fontWeight: FontWeight.w800)),
       const SizedBox(width: 5),
       Expanded(child: Text(label, style: const TextStyle(color: Colors.black54, fontSize: 12), overflow: TextOverflow.ellipsis)),
     ]),
   ),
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

 Widget goalsPage() => ListView(
   padding: const EdgeInsets.all(16),
   children: [
     Row(
       children: [
         const Expanded(
           child: Text('Minhas metas', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
         ),
         FilledButton.icon(
           onPressed: () => addGoal(),
           icon: const Icon(Icons.add),
           label: const Text('Nova meta'),
         ),
       ],
     ),
     const SizedBox(height: 12),
     if (goals.isEmpty)
       const Center(
         child: Padding(
           padding: EdgeInsets.all(30),
           child: Text('Crie uma meta para acompanhar seu progresso.'),
         ),
       ),
     ...goals.map((goal) => Card(
       child: Padding(
         padding: const EdgeInsets.all(16),
         child: Column(
           crossAxisAlignment: CrossAxisAlignment.start,
           children: [
             Row(
               children: [
                 Expanded(
                   child: Text(
                     goal.name,
                     style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                   ),
                 ),
                 IconButton(
                   tooltip: 'Editar meta',
                   onPressed: () => addGoal(goal),
                   icon: const Icon(Icons.edit),
                 ),
                 IconButton(
                   tooltip: 'Excluir meta',
                   onPressed: () async {
                     final confirmed = await showDialog<bool>(
                       context: context,
                       builder: (dialogContext) => AlertDialog(
                         title: const Text('Excluir meta?'),
                         content: Text('A meta "${goal.name}" será removida permanentemente.'),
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
                     if (confirmed == true) {
                       try {
                         await Store.deleteGoal(goal.id!);
                         await refresh();
                       } catch (error, stackTrace) {
                         debugPrint('Falha ao excluir meta: $error');
                         debugPrintStack(stackTrace: stackTrace);
                         if (mounted) msg(context, 'Não foi possível excluir a meta.');
                       }
                     }
                   },
                   icon: const Icon(Icons.delete_outline),
                 ),
               ],
             ),
             LinearProgressIndicator(
               value: goal.target <= 0 ? 0 : (goal.saved / goal.target).clamp(0, 1).toDouble(),
             ),
             const SizedBox(height: 8),
             Text(
               '${brl.format(goal.saved)} de ${brl.format(goal.target)} · ${(goal.target <= 0 ? 0 : goal.saved / goal.target * 100).toStringAsFixed(0)}%',
             ),
             Align(
               alignment: Alignment.centerRight,
               child: TextButton.icon(
                 onPressed: () => _addToGoal(goal),
                 icon: const Icon(Icons.savings_outlined),
                 label: const Text('Guardar valor'),
               ),
             ),
           ],
         ),
       ),
     )),
   ],
 );
 Widget insights(){final list=monthTx;final inc=sum(list,'Entrada',status:'Recebido'),exp=sum(list,'Saída',status:'Pago'),pend=sum(list,'Saída',status:'Pendente');final now=nowBrazil();final isCurrentMonth=selected.year==now.year&&selected.month==now.month;final elapsedDays=isCurrentMonth?now.day:DateTime(selected.year,selected.month+1,0).day;final forecast=exp/max(1,elapsedDays)*DateTime(selected.year,selected.month+1,0).day;final groups=<String,double>{};for(final t in list.where((x)=>x.type=='Saída'&&x.status=='Pago')){groups[t.category]=(groups[t.category]??0)+t.amount;}final top=groups.entries.toList()..sort((a,b)=>b.value.compareTo(a.value));return ListView(padding:const EdgeInsets.all(16),children:[const Text('Inteligência financeira',style:TextStyle(fontSize:22,fontWeight:FontWeight.w800)),const SizedBox(height:12),metricCard('Entradas recebidas',inc,green),metricCard('Despesas pagas',exp,red),metricCard('Despesas pendentes',pend,blue),metricCard('Projeção de gastos do mês',forecast,navy),const SizedBox(height:16),const Text('Gastos por categoria',style:TextStyle(fontWeight:FontWeight.w800,fontSize:17)),...top.map((e)=>Card(child:ListTile(title:Text(e.key),trailing:Text(brl.format(e.value),style:const TextStyle(fontWeight:FontWeight.bold))))) ]);}
 Widget metricCard(String label,double value,Color c)=>Card(child:ListTile(title:Text(label),trailing:Text(brl.format(value),style:TextStyle(color:c,fontWeight:FontWeight.w800))));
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
 Widget settings()=>ListView(padding:const EdgeInsets.all(16),children:[
   const Text('Ajustes',style:TextStyle(fontSize:22,fontWeight:FontWeight.w800)),
   const SizedBox(height:8),
   Card(child:ListTile(leading:const Icon(Icons.category_outlined),title:const Text('Categorias'),subtitle:const Text('Crie categorias para entradas e despesas'),trailing:const Icon(Icons.chevron_right),onTap:manageCategories)),
   Card(child:ListTile(leading:const Icon(Icons.backup),title:const Text('Exportar backup'),subtitle:const Text('Salve uma cópia dos seus dados'),onTap:backup)),
   Card(child:ListTile(leading:const Icon(Icons.restore),title:const Text('Restaurar backup'),subtitle:const Text('Importar dados de um arquivo'),onTap:restore)),
   Card(child:ListTile(leading:const Icon(Icons.lock_outline),title:const Text('Configurar ou alterar PIN'),subtitle:const Text('Proteja a abertura do aplicativo'),onTap:()async{
     final c=TextEditingController();
     final v=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:const Text('PIN de 6 dígitos'),content:TextField(controller:c,keyboardType:TextInputType.number,inputFormatters:[FilteringTextInputFormatter.digitsOnly,LengthLimitingTextInputFormatter(6)],maxLength:6,obscureText:true,decoration:const InputDecoration(hintText:'Digite o novo PIN')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),FilledButton(onPressed:()=>Navigator.pop(ctx,c.text),child:const Text('Salvar'))]));
     if (v != null &&
         v.length == 6 &&
         v.codeUnits.every((unit) => unit >= 48 && unit <= 57)) {
       final prefs = await SharedPreferences.getInstance();
       await prefs.setString('pin_hash', sha256.convert(utf8.encode(v)).toString());
       if (mounted) msg(context, 'PIN atualizado.');
     } else if (v != null && mounted) {
       msg(context, 'O PIN precisa ter exatamente 6 números.');
     }
     c.dispose();
   })),
   const Padding(padding:EdgeInsets.all(12),child:Text('Os dados são armazenados localmente neste aparelho. Exporte backups regularmente. O PIN protege o acesso à interface, mas não criptografa o banco de dados.')),
 ]);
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
  late TextEditingController amount, description, notes;
  List<String> cats = [];
  Timer? autosaveTimer;
  int? draftId;
  bool autosaving = false;
  int editVersion = 0;
  int savedVersion = 0;

  @override
  void initState() {
    super.initState();
    final o = widget.old;
    type = o?.type ?? 'Saída';
    status = o?.status ?? 'Pago';
    date = o?.date ?? day(nowBrazil());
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
      if (mounted && request == categoryRequest) {
        msg(context, 'Não foi possível carregar as categorias.');
      }
    }
  }

  @override
  void dispose() {
    autosaveTimer?.cancel();
    amount.dispose();
    description.dispose();
    notes.dispose();
    super.dispose();
  }

  void normalizeAmount() {
    final value = parseMoney(amount.text);
    if (value != null && value >= 0) amount.value = TextEditingValue(text: moneyInputText(value), selection: TextSelection.collapsed(offset: moneyInputText(value).length));
    scheduleAutosave();
  }

  Future<bool> _flushAutosave() async {
    autosaveTimer?.cancel();
    while (autosaving) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (!mounted) return false;
    }

    while (mounted) {
      autosaveTimer?.cancel();
      final currentForm = form.currentState;
      if (currentForm == null || !currentForm.validate() || category.isEmpty) {
        return true;
      }
      final value = parseMoney(amount.text);
      if (value == null || value <= 0) return true;
      if (savedVersion >= editVersion && draftId != null) return true;

      final versionBeingSaved = editVersion;
      final draft = Tx(
        id: draftId,
        type: type,
        date: date.trim(),
        category: category,
        description: description.text.trim(),
        amount: value,
        status: status,
        notes: notes.text.trim(),
        createdAt: widget.old?.createdAt,
      );
      try {
        autosaving = true;
        await Store.saveTx(draft);
        draftId = draft.id;
        savedVersion = versionBeingSaved;
      } catch (error, stackTrace) {
        debugPrint('Falha ao concluir salvamento do lançamento: $error');
        debugPrintStack(stackTrace: stackTrace);
        if (mounted) msg(context, 'Não foi possível salvar. Tente novamente.');
        return false;
      } finally {
        autosaving = false;
      }

      if (savedVersion >= editVersion) return true;
    }
    return false;
  }

  void scheduleAutosave() {
    editVersion++;
    _queueAutosave();
  }

  void _queueAutosave() {
    autosaveTimer?.cancel();
    autosaveTimer = Timer(const Duration(milliseconds: 700), () async {
      if (!mounted) return;
      if (autosaving) {
        _queueAutosave();
        return;
      }
      final currentForm = form.currentState;
      if (currentForm == null || !currentForm.validate() || category.isEmpty) return;
      final value = parseMoney(amount.text);
      if (value == null || value <= 0) return;
      final versionBeingSaved = editVersion;
      autosaving = true;
      final draft = Tx(id: draftId, type: type, date: date.trim(), category: category, description: description.text.trim(), amount: value, status: status, notes: notes.text.trim(), createdAt: widget.old?.createdAt);
      try {
        await Store.saveTx(draft);
        draftId = draft.id;
        savedVersion = versionBeingSaved;
      } catch (error, stackTrace) {
        debugPrint('Falha ao salvar lançamento automaticamente: $error');
        debugPrintStack(stackTrace: stackTrace);
      } finally {
        autosaving = false;
        if (mounted && savedVersion < editVersion) _queueAutosave();
      }
    });
  }

  InputDecoration field(String label, IconData icon, {String? hint}) =>
      InputDecoration(labelText: label, hintText: hint, prefixIcon: Icon(icon),
        filled: true, fillColor: const Color(0xFFF5F7FB),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: blue, width: 1.5)));

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: Colors.white,
    surfaceTintColor: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
    titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 8),
    contentPadding: const EdgeInsets.fromLTRB(22, 8, 22, 8),
    actionsPadding: const EdgeInsets.fromLTRB(22, 8, 22, 20),
    title: Row(children: [
      Container(width: 44, height: 44, decoration: BoxDecoration(color: blue.withOpacity(.10), borderRadius: BorderRadius.circular(14)),
        child: Icon(widget.old == null ? Icons.add_card_rounded : Icons.edit_note_rounded, color: blue)),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.old == null ? 'Novo lançamento' : 'Editar lançamento', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: navy)),
        const SizedBox(height: 2),
        const Text('Preencha os detalhes da movimentação', style: TextStyle(fontSize: 11, color: Colors.black54, fontWeight: FontWeight.w400)),
      ])),
    ]),
    content: SizedBox(width: 420, child: SingleChildScrollView(child: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
      DropdownButtonFormField<String>(value: type, decoration: field('Tipo de movimentação', Icons.swap_vert_rounded),
        items: const [DropdownMenuItem(value: 'Entrada', child: Text('Entrada')), DropdownMenuItem(value: 'Saída', child: Text('Saída'))],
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
            scheduleAutosave();
          } catch (error, stackTrace) {
            debugPrint('Falha ao trocar categorias: $error');
            debugPrintStack(stackTrace: stackTrace);
            if (mounted && request == categoryRequest) {
              msg(context, 'Não foi possível carregar as categorias.');
            }
          }
        }),
      const SizedBox(height: 12),
      TextFormField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) => scheduleAutosave(),
        onEditingComplete: normalizeAmount,
        decoration: field('Valor', Icons.payments_outlined, hint: '0,00'),
        validator: (v) => parseMoney(v ?? '') == null || parseMoney(v ?? '')! <= 0 ? 'Informe um valor maior que zero' : null),
      const SizedBox(height: 12),
      TextFormField(controller: description, onChanged: (_) => scheduleAutosave(), decoration: field('Descrição', Icons.edit_outlined, hint: 'Ex.: Compra no mercado')),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(value: cats.contains(category) ? category : null, decoration: field('Categoria', Icons.category_outlined),
        items: cats.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) { category = v ?? ''; scheduleAutosave(); }),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(value: status, decoration: field('Situação', Icons.flag_outlined),
        items: (type == 'Entrada' ? ['Recebido', 'Pendente'] : ['Pago', 'Pendente']).map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) { status = v!; scheduleAutosave(); }),
      const SizedBox(height: 12),
      TextFormField(initialValue: date, decoration: field('Data da movimentação', Icons.calendar_today_outlined, hint: 'AAAA-MM-DD'),
        onChanged: (v) { date = v; scheduleAutosave(); }, validator: (v) => isValidIsoDate((v ?? '').trim()) ? null : 'Use uma data válida: AAAA-MM-DD'),
      const SizedBox(height: 12),
      TextFormField(controller: notes, maxLines: 2, onChanged: (_) => scheduleAutosave(), decoration: field('Observações (opcional)', Icons.notes_rounded)),
    ])))),
    actions: [
      OutlinedButton(onPressed: () async { if (await _flushAutosave() && mounted) Navigator.pop(context); }, style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13)), child: const Text('Concluir')),
      FilledButton.icon(onPressed: () async {
        if (!form.currentState!.validate() || category.isEmpty) return;
        if (!await _flushAutosave() || !mounted) return;
        Navigator.pop(context, Tx(id: draftId ?? widget.old?.id, type: type, date: date.trim(), category: category, description: description.text.trim(), amount: parseMoney(amount.text)!, status: status, notes: notes.text.trim(), createdAt: widget.old?.createdAt));
      },
        style: FilledButton.styleFrom(backgroundColor: blue, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13)),
        icon: const Icon(Icons.check_rounded, size: 18), label: const Text('Salvar lançamento')),
    ],
  );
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
    deadline = TextEditingController(text: o?.deadline ?? '');
  }

  @override
  void dispose() {
    autosaveTimer?.cancel();
    name.dispose();
    target.dispose();
    deadline.dispose();
    super.dispose();
  }

  void normalizeTarget() {
    final value = parseMoney(target.text);
    if (value != null && value >= 0) target.value = TextEditingValue(text: moneyInputText(value), selection: TextSelection.collapsed(offset: moneyInputText(value).length));
    scheduleAutosave();
  }

  Future<bool> _flushAutosave() async {
    autosaveTimer?.cancel();
    while (autosaving) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (!mounted) return false;
    }

    while (mounted) {
      autosaveTimer?.cancel();
      final currentForm = form.currentState;
      if (currentForm == null || !currentForm.validate()) return true;
      final value = parseMoney(target.text);
      if (value == null || value <= 0) return true;
      if (savedVersion >= editVersion && draftId != null) return true;

      final versionBeingSaved = editVersion;
      final draft = Goal(
        id: draftId,
        name: name.text.trim(),
        deadline: deadline.text.trim(),
        target: value,
        saved: widget.old?.saved ?? 0,
      );
      try {
        autosaving = true;
        await Store.saveGoal(draft);
        draftId = draft.id;
        savedVersion = versionBeingSaved;
      } catch (error, stackTrace) {
        debugPrint('Falha ao concluir salvamento da meta: $error');
        debugPrintStack(stackTrace: stackTrace);
        if (mounted) msg(context, 'Não foi possível salvar. Tente novamente.');
        return false;
      } finally {
        autosaving = false;
      }

      if (savedVersion >= editVersion) return true;
    }
    return false;
  }

  void scheduleAutosave() {
    editVersion++;
    _queueAutosave();
  }

  void _queueAutosave() {
    autosaveTimer?.cancel();
    autosaveTimer = Timer(const Duration(milliseconds: 700), () async {
      if (!mounted) return;
      if (autosaving) {
        _queueAutosave();
        return;
      }
      final currentForm = form.currentState;
      if (currentForm == null || !currentForm.validate()) return;
      final value = parseMoney(target.text);
      if (value == null || value <= 0) return;
      final versionBeingSaved = editVersion;
      autosaving = true;
      final draft = Goal(id: draftId, name: name.text.trim(), deadline: deadline.text.trim(), target: value, saved: widget.old?.saved ?? 0);
      try {
        await Store.saveGoal(draft);
        draftId = draft.id;
        savedVersion = versionBeingSaved;
      } catch (error, stackTrace) {
        debugPrint('Falha ao salvar meta automaticamente: $error');
        debugPrintStack(stackTrace: stackTrace);
      } finally {
        autosaving = false;
        if (mounted && savedVersion < editVersion) _queueAutosave();
      }
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: Colors.white,
    surfaceTintColor: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
    title: Row(children: [
      Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(color: green.withOpacity(.10), borderRadius: BorderRadius.circular(14)),
        child: const Icon(Icons.flag_rounded, color: green),
      ),
      const SizedBox(width: 12),
      Expanded(child: Text(widget.old == null ? 'Nova meta' : 'Editar meta', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: navy))),
    ]),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: name,
              onChanged: (_) => scheduleAutosave(),
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nome da meta', prefixIcon: Icon(Icons.track_changes_rounded)),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Informe o nome da meta' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: target,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => scheduleAutosave(),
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
              onChanged: (_) => scheduleAutosave(),
              decoration: const InputDecoration(labelText: 'Prazo (opcional)', hintText: 'AAAA-MM-DD', prefixIcon: Icon(Icons.event_outlined)),
              validator: (v) {
                final value = (v ?? '').trim();
                return value.isNotEmpty && !isValidIsoDate(value) ? 'Use uma data válida: AAAA-MM-DD' : null;
              },
            ),
          ]),
        ),
      ),
    ),
    actions: [
      OutlinedButton(
        onPressed: () async {
          if (await _flushAutosave() && mounted) Navigator.pop(context);
        },
        child: const Text('Concluir'),
      ),
      FilledButton.icon(
        onPressed: () async {
          if (!form.currentState!.validate()) return;
          if (!await _flushAutosave() || !mounted) return;
          Navigator.pop(context, Goal(
            id: draftId ?? widget.old?.id,
            name: name.text.trim(),
            deadline: deadline.text.trim(),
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

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: navy,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, color: Colors.white, size: 48),
                const SizedBox(height: 20),
                const Text(
                  'Meu Financeiro',
                  style: TextStyle(
                    color: Colors.white,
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
                  obscureText: true,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    errorText: error,
                    counterStyle: const TextStyle(color: Colors.white70),
                  ),
                ),
                FilledButton(
                  onPressed: () async {
                    final prefs = await SharedPreferences.getInstance();
                    final hash = sha256.convert(utf8.encode(c.text)).toString();
                    if (hash == prefs.getString('pin_hash')) {
                      widget.onUnlock();
                    } else {
                      setState(() => error = 'PIN incorreto');
                    }
                  },
                  child: const Text('Desbloquear'),
                ),
              ],
            ),
          ),
        ),
      );}
void msg(BuildContext c,String s)=>ScaffoldMessenger.of(c).showSnackBar(SnackBar(content:Text(s)));
class FileX{final String path;FileX(this.path);Future<void> write(String text)async{final f=File(path);await f.create(recursive:true);await f.writeAsString(text);}}
).hasMatch(input)) return null;
    normalized = input;
  }

  final parsed = double.tryParse(normalized);
  return parsed != null && parsed.isFinite ? parsed : null;
}

class Tx {
  int? id; String type, date, category, description, status, method, notes; String? createdAt;
  double amount;
  Tx({this.id, required this.type, required this.date, required this.category, required this.description, required this.status, required this.amount, this.method='', this.notes='', this.createdAt});
  Map<String,Object?> toMap()=>{'id':id,'type':type,'date':date,'category':category,'description':description,'status':status,'amount':amount,'method':method,'notes':notes,'created_at':createdAt};
  factory Tx.fromMap(Map<String,Object?> m)=>Tx(id:m['id'] as int?,type:m['type'] as String,date:m['date'] as String,category:m['category'] as String,description:m['description'] as String,status:m['status'] as String,amount:(m['amount'] as num).toDouble(),method:(m['method']??'') as String,notes:(m['notes']??'') as String,createdAt:m['created_at'] as String?);
}
class Goal {
  int? id; String name, deadline; double target, saved;
  Goal({this.id,required this.name,required this.deadline,required this.target,required this.saved});
    Map<String,Object?> toMap()=>{'id':id,'name':name,'deadline':deadline,'target':target,'saved':saved};
  factory Goal.fromMap(Map<String,Object?> m)=>Goal(id:m['id'] as int?,name:m['name'] as String,deadline:m['deadline'] as String,target:(m['target'] as num).toDouble(),saved:(m['saved'] as num).toDouble());
}
class Store {
  static Database? _db;
  static Future<Database> get db async {
    if(_db!=null)return _db!;
    final dir=await getDatabasesPath();
    _db=await openDatabase(p.join(dir,'meu_financeiro.db'),version:2,onUpgrade:(d,oldVersion,newVersion) async { if(oldVersion<2) await d.execute('ALTER TABLE transactions ADD COLUMN created_at TEXT'); },onCreate:(d,v) async {
      await d.execute('CREATE TABLE transactions(id INTEGER PRIMARY KEY AUTOINCREMENT,type TEXT NOT NULL,date TEXT NOT NULL,category TEXT NOT NULL,description TEXT NOT NULL,status TEXT NOT NULL,amount REAL NOT NULL,method TEXT,notes TEXT,created_at TEXT)');
      await d.execute('CREATE TABLE goals(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,deadline TEXT,target REAL NOT NULL,saved REAL NOT NULL DEFAULT 0)');
      await d.execute('CREATE TABLE categories(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,type TEXT NOT NULL,UNIQUE(name,type))');
      for(final c in defaults){await d.insert('categories',{'name':c.$1,'type':c.$2},conflictAlgorithm:ConflictAlgorithm.ignore);}
    });
    return _db!;
  }
  static const defaults=[('Benefício','Entrada'),('Salário','Entrada'),('Trabalho / serviço','Entrada'),('Publicidade / divulgação','Entrada'),('Parceria','Entrada'),('Venda','Entrada'),('Reembolso','Entrada'),('Outras entradas','Entrada'),('Moradia','Saída'),('Alimentação','Saída'),('Família','Saída'),('Transporte','Saída'),('Saúde','Saída'),('Academia','Saída'),('Assinaturas','Saída'),('Lazer','Saída'),('Compras pessoais','Saída'),('Educação','Saída'),('Outras despesas','Saída')];
  static Future<List<Tx>> txs() async => (await (await db).query('transactions',orderBy:'date DESC,id DESC')).map(Tx.fromMap).toList();
  static Future<List<Goal>> goals() async => (await (await db).query('goals',orderBy:'id DESC')).map(Goal.fromMap).toList();
  static Future<void> saveTx(Tx t) async {final d=await db;if(t.id==null){t.createdAt=nowBrazil().toIso8601String();t.id=await d.insert('transactions',t.toMap());}else{await d.update('transactions',t.toMap(),where:'id=?',whereArgs:[t.id]);}}
  static Future<void> deleteTx(int id) async { await (await db).delete('transactions',where:'id=?',whereArgs:[id]); }
  static Future<void> saveGoal(Goal g) async {final d=await db;if(g.id==null){g.id=await d.insert('goals',g.toMap());}else{await d.update('goals',g.toMap(),where:'id=?',whereArgs:[g.id]);}}
  static Future<void> deleteGoal(int id) async { await (await db).delete('goals',where:'id=?',whereArgs:[id]); }
  static Future<bool> addCategory(String name, String type) async {
    final normalizedName = name.trim();
    if (normalizedName.isEmpty) return false;
    final database = await db;
    final existing = await database.query(
      'categories',
      columns: ['name'],
      where: 'type = ?',
      whereArgs: [type],
    );
    final alreadyExists = existing.any(
      (row) => (row['name'] as String).trim().toLowerCase() ==
          normalizedName.toLowerCase(),
    );
    if (alreadyExists) return false;
    await database.insert('categories', {
      'name': normalizedName,
      'type': type,
    });
    return true;
  }
  static Future<List<String>> categories(String t) async => (await (await db).query('categories',columns:['name'],where:'type=?',whereArgs:[t],orderBy:'name')).map((e)=>e['name'] as String).toList();
  static Future<Map<String,dynamic>> backup() async {final d=await db;return {'format':'meu-financeiro-backup-v1','createdAt':nowBrazil().toIso8601String(),'transactions':await d.query('transactions'),'goals':await d.query('goals'),'categories':await d.query('categories')};}
  static Future<void> restore(Map<String,dynamic> data) async {
    if (data['format'] != 'meu-financeiro-backup-v1') {
      throw Exception('Arquivo de backup não reconhecido.');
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
          saved is! num || !saved.isFinite || saved < 0) {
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
      if (!categoryKeys.add('${type.toString()}::${name.trim().toLowerCase()}')) {
        throw Exception('O backup contém categorias repetidas.');
      }
      categories.add(row);
    }

    final availableCategories = categories
        .map((row) => '${row['type']}::${(row['name'] as String).trim().toLowerCase()}')
        .toSet();
    for (final row in transactions) {
      final key = '${row['type']}::${(row['category'] as String).trim().toLowerCase()}';
      if (!availableCategories.contains(key)) {
        throw Exception('Um lançamento usa uma categoria ausente no backup.');
      }
    }

    final d = await db;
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
    });
  }
}
class App extends StatefulWidget {const App({super.key});@override State<App> createState()=>_AppState();}
class _AppState extends State<App> {
 int tab=0; DateTime selected=nowBrazil(); List<Tx> txs=[];List<Goal> goals=[];bool loading=true,locked=false;String query='';String? loadError;
 @override void initState(){super.initState();_load();_checkPin();}
 Future<void> _checkPin() async {final prefs=await SharedPreferences.getInstance();if(prefs.getString('pin_hash')!=null&&mounted)setState(()=>locked=true);}
 Future<void> _load() async {
   if (mounted) setState(() { loading = true; loadError = null; });
   try {
     final loadedTxs = await Store.txs();
     final loadedGoals = await Store.goals();
     if (!mounted) return;
     setState(() {
       txs = loadedTxs;
       goals = loadedGoals;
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
 Future<void> addTx([Tx? old]) async {final result=await showDialog<Tx>(context:context,builder:(_)=>TxDialog(old:old));if(result!=null) await Store.saveTx(result);await refresh();}
 Future<void> addGoal([Goal? old]) async {final result=await showDialog<Goal>(context:context,builder:(_)=>GoalDialog(old:old));if(result!=null) await Store.saveGoal(result);await refresh();}
 Future<void> backup() async {
   try {
     final data = await Store.backup();
     final dir = await getApplicationDocumentsDirectory();
     final file = FileX('${dir.path}/meu-financeiro-backup-${day(nowBrazil())}.json');
     await file.write(jsonEncode(data));
     if (!mounted) return;
     await Share.shareXFiles(
       [XFile(file.path)],
       text: 'Backup do Meu Financeiro',
     );
   } catch (error, stackTrace) {
     debugPrint('Falha ao criar backup: $error\\n$stackTrace');
     if (mounted) msg(context, 'Não foi possível criar o backup. Tente novamente.');
   }
 }

 Future<void> restore() async {
   try {
     final pick = await FilePicker.platform.pickFiles(
       type: FileType.custom,
       allowedExtensions: ['json'],
       withData: true,
     );
     if (pick == null || !mounted) return;
     final bytes = pick.files.single.bytes;
     if (bytes == null) {
       throw Exception('Não foi possível ler o arquivo selecionado.');
     }
     final decoded = jsonDecode(utf8.decode(bytes));
     if (decoded is! Map<String, dynamic>) {
       throw Exception('Formato inválido.');
     }
     final confirm = await showDialog<bool>(
       context: context,
       builder: (dialogContext) => AlertDialog(
         title: const Text('Restaurar backup?'),
         content: const Text(
           'Os dados atuais serão substituídos pelos dados do arquivo. '
           'Faça um backup antes de continuar.',
         ),
         actions: [
           TextButton(
             onPressed: () => Navigator.pop(dialogContext, false),
             child: const Text('Cancelar'),
           ),
           FilledButton(
             onPressed: () => Navigator.pop(dialogContext, true),
             child: const Text('Restaurar'),
           ),
         ],
       ),
     );
     if (confirm != true || !mounted) return;
     await Store.restore(decoded);
     await refresh();
     if (mounted) msg(context, 'Backup restaurado com sucesso.');
   } catch (error, stackTrace) {
     debugPrint('Falha ao restaurar backup: $error\\n$stackTrace');
     if (mounted) {
       msg(context, 'Não foi possível restaurar o backup: $error');
     }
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
          'Meu Financeiro',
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
      floatingActionButton: tab == 1
          ? FloatingActionButton.extended(
              onPressed: () => addTx(),
              icon: const Icon(Icons.add),
              label: const Text('Lançamento'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
        selectedIndex: tab,
        onDestinationSelected: (value) => setState(() => tab = value),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            label: 'Início',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long),
            label: 'Lançamentos',
          ),
          NavigationDestination(
            icon: Icon(Icons.flag_outlined),
            label: 'Metas',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_graph),
            label: 'Análises',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            label: 'Ajustes',
          ),
        ],
      ),
    );
  }
  Widget dashboard() {
    final list = monthTx;
    final income = sum(list, 'Entrada', status: 'Recebido');
    final expenses = sum(list, 'Saída', status: 'Pago');
    final pending = sum(list, 'Saída', status: 'Pendente');
    final balance = income - expenses;

    return RefreshIndicator(
      onRefresh: refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Visão geral',
                      style: TextStyle(
                        color: navy,
                        fontSize: 25,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Acompanhe sua vida financeira',
                      style: TextStyle(color: Colors.black54),
                    ),
                  ],
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: IconButton(
                  tooltip: 'Exportar backup',
                  onPressed: backup,
                  icon: const Icon(Icons.cloud_upload_outlined, color: navy),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF172B49), Color(0xFF315FAE)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: navy.withOpacity(.16),
                  blurRadius: 20,
                  offset: const Offset(0, 9),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'SALDO DO MÊS',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),
                    const Icon(Icons.account_balance_wallet_outlined,
                        color: Colors.white70),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  brl.format(balance),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(child: metric('Entradas', income, Colors.white)),
                    const SizedBox(width: 12),
                    Expanded(child: metric('Saídas', expenses, Colors.white70)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Mês anterior',
                  onPressed: () => setState(
                    () => selected = DateTime(selected.year, selected.month - 1),
                  ),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    DateFormat('MMMM yyyy', 'pt_BR').format(selected),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: navy,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Próximo mês',
                  onPressed: () => setState(
                    () => selected = DateTime(selected.year, selected.month + 1),
                  ),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _dashboardMetric(
                  'Entradas',
                  income,
                  green,
                  Icons.south_west_rounded,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _dashboardMetric(
                  'Despesas',
                  expenses,
                  red,
                  Icons.north_east_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: blue.withOpacity(.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.pending_actions, color: blue),
              ),
              title: const Text(
                'Despesas pendentes',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${list.where((t) => t.type == "Saída" && t.status == "Pendente").length} lançamento(s)',
              ),
              trailing: Text(
                brl.format(pending),
                style: const TextStyle(
                  color: blue,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Movimentações recentes',
                  style: TextStyle(
                    color: navy,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => setState(() => tab = 1),
                child: const Text('Ver todas'),
              ),
            ],
          ),
          if (list.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Column(
                children: [
                  Icon(Icons.receipt_long_outlined, size: 34, color: Colors.black38),
                  SizedBox(height: 8),
                  Text(
                    'Nenhuma movimentação neste mês.',
                    style: TextStyle(color: Colors.black54),
                  ),
                ],
              ),
            )
          else
            ...list.take(6).map(txTile),
        ],
      ),
    );
  }

  Widget _dashboardMetric(
    String label,
    double value,
    Color color,
    IconData icon,
  ) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 10),
          Text(label, style: const TextStyle(color: Colors.black54)),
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
              ),
            ),
          ),
        ],
      ),
    );
  }
 Widget metric(String title,double value,Color color)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:const TextStyle(color:Colors.white70)),Text(brl.format(value),style:TextStyle(color:color,fontWeight:FontWeight.w800,fontSize:16))]);
 Widget txTile(Tx t) {
   final isIncome = t.type == 'Entrada';
   final color = isIncome ? green : red;
   final title = t.description.trim().isEmpty ? t.category : t.description;
   return Card(
     elevation: 0,
     color: Colors.white,
     margin: const EdgeInsets.only(bottom: 9),
     shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
     child: ListTile(
       onTap: () => addTx(t),
       contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
       leading: Container(
         width: 44, height: 44,
         decoration: BoxDecoration(color: color.withOpacity(.10), borderRadius: BorderRadius.circular(14)),
         child: Icon(isIncome ? Icons.south_west_rounded : Icons.north_east_rounded, color: color),
       ),
       title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, color: navy)),
       subtitle: Padding(
         padding: const EdgeInsets.only(top: 4),
         child: Text('${t.category} · ${DateFormat('dd/MM/yyyy').format(DateTime.parse(t.date))} · ${t.status}${t.createdAt == null ? '' : ' · Registrado ${formatBrazilTimestamp(t.createdAt!)}'}', maxLines: 1, overflow: TextOverflow.ellipsis),
       ),
       trailing: Text('${isIncome ? '+' : '−'} ${brl.format(t.amount)}', style: TextStyle(fontWeight: FontWeight.w800, color: color, fontSize: 13)),
     ),
   );
 }
 Widget transactions() {
   final filtered = txs.where((t) => ('${t.description} ${t.category} ${t.status}').toLowerCase().contains(query.toLowerCase())).toList();
   final income = filtered.where((t) => t.type == 'Entrada').length;
   final expenses = filtered.length - income;
   return Column(
     crossAxisAlignment: CrossAxisAlignment.start,
     children: [
       Padding(
         padding: const EdgeInsets.fromLTRB(18, 20, 18, 12),
         child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
           const Text('Lançamentos', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: navy)),
           const SizedBox(height: 4),
           Text('${filtered.length} movimentação(ões) encontradas', style: const TextStyle(color: Colors.black54)),
           const SizedBox(height: 16),
           Container(
             decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15)),
             child: TextField(
               decoration: InputDecoration(
                 prefixIcon: const Icon(Icons.search, color: blue),
                 hintText: 'Buscar por descrição, categoria ou situação',
                 hintStyle: const TextStyle(fontSize: 13),
                 border: InputBorder.none,
                 contentPadding: const EdgeInsets.symmetric(vertical: 16),
                 suffixIcon: query.isEmpty ? null : IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => query = '')),
               ),
               onChanged: (v) => setState(() => query = v),
             ),
           ),
           const SizedBox(height: 12),
           Row(children: [
             _transactionCount('$income', 'Entradas', green),
             const SizedBox(width: 9),
             _transactionCount('$expenses', 'Saídas', red),
           ]),
         ]),
       ),
       Expanded(
         child: filtered.isEmpty
           ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
               const Icon(Icons.search_off_rounded, size: 42, color: Colors.black26),
               const SizedBox(height: 10),
               const Text('Nenhum lançamento encontrado', style: TextStyle(fontWeight: FontWeight.w700, color: navy)),
               const SizedBox(height: 4),
               const Text('Tente outra busca ou adicione um lançamento.', style: TextStyle(color: Colors.black54)),
             ]))
           : ListView.builder(
               padding: const EdgeInsets.fromLTRB(14, 2, 14, 100),
               itemCount: filtered.length,
               itemBuilder: (_, i) => Dismissible(
                 key: ValueKey(filtered[i].id),
                 background: Container(color: red, alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 20), child: const Icon(Icons.delete_outline, color: Colors.white)),
                 direction: DismissDirection.endToStart,
                 confirmDismiss: (_) async {
                   final transaction = filtered[i];
                   return await showDialog<bool>(
                     context: context,
                     builder: (dialogContext) => AlertDialog(
                       title: const Text('Excluir lançamento?'),
                       content: Text('O lançamento "${transaction.description.trim().isEmpty ? transaction.category : transaction.description}" será removido permanentemente deste aparelho.'),
                       actions: [
                         TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
                         FilledButton(
                           style: FilledButton.styleFrom(backgroundColor: red),
                           onPressed: () => Navigator.pop(dialogContext, true),
                           child: const Text('Excluir'),
                         ),
                       ],
                     ),
                   ) ?? false;
                 },
                 onDismissed: (_) async {
                   await Store.deleteTx(filtered[i].id!);
                   await refresh();
                 },
                 child: txTile(filtered[i]),
               ),
             ),
       ),
     ],
   );
 }
 Widget _transactionCount(String count, String label, Color color) => Expanded(
   child: Container(
     padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
     decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(13)),
     child: Row(children: [
       Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
       const SizedBox(width: 7),
       Text(count, style: TextStyle(color: color, fontWeight: FontWeight.w800)),
       const SizedBox(width: 5),
       Expanded(child: Text(label, style: const TextStyle(color: Colors.black54, fontSize: 12), overflow: TextOverflow.ellipsis)),
     ]),
   ),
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

 Widget goalsPage() => ListView(
   padding: const EdgeInsets.all(16),
   children: [
     Row(
       children: [
         const Expanded(
           child: Text('Minhas metas', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
         ),
         FilledButton.icon(
           onPressed: () => addGoal(),
           icon: const Icon(Icons.add),
           label: const Text('Nova meta'),
         ),
       ],
     ),
     const SizedBox(height: 12),
     if (goals.isEmpty)
       const Center(
         child: Padding(
           padding: EdgeInsets.all(30),
           child: Text('Crie uma meta para acompanhar seu progresso.'),
         ),
       ),
     ...goals.map((goal) => Card(
       child: Padding(
         padding: const EdgeInsets.all(16),
         child: Column(
           crossAxisAlignment: CrossAxisAlignment.start,
           children: [
             Row(
               children: [
                 Expanded(
                   child: Text(
                     goal.name,
                     style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                   ),
                 ),
                 IconButton(
                   tooltip: 'Editar meta',
                   onPressed: () => addGoal(goal),
                   icon: const Icon(Icons.edit),
                 ),
                 IconButton(
                   tooltip: 'Excluir meta',
                   onPressed: () async {
                     final confirmed = await showDialog<bool>(
                       context: context,
                       builder: (dialogContext) => AlertDialog(
                         title: const Text('Excluir meta?'),
                         content: Text('A meta "${goal.name}" será removida permanentemente.'),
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
                     if (confirmed == true) {
                       try {
                         await Store.deleteGoal(goal.id!);
                         await refresh();
                       } catch (error, stackTrace) {
                         debugPrint('Falha ao excluir meta: $error');
                         debugPrintStack(stackTrace: stackTrace);
                         if (mounted) msg(context, 'Não foi possível excluir a meta.');
                       }
                     }
                   },
                   icon: const Icon(Icons.delete_outline),
                 ),
               ],
             ),
             LinearProgressIndicator(
               value: goal.target <= 0 ? 0 : (goal.saved / goal.target).clamp(0, 1).toDouble(),
             ),
             const SizedBox(height: 8),
             Text(
               '${brl.format(goal.saved)} de ${brl.format(goal.target)} · ${(goal.target <= 0 ? 0 : goal.saved / goal.target * 100).toStringAsFixed(0)}%',
             ),
             Align(
               alignment: Alignment.centerRight,
               child: TextButton.icon(
                 onPressed: () => _addToGoal(goal),
                 icon: const Icon(Icons.savings_outlined),
                 label: const Text('Guardar valor'),
               ),
             ),
           ],
         ),
       ),
     )),
   ],
 );
 Widget insights(){final list=monthTx;final inc=sum(list,'Entrada',status:'Recebido'),exp=sum(list,'Saída',status:'Pago'),pend=sum(list,'Saída',status:'Pendente');final now=nowBrazil();final isCurrentMonth=selected.year==now.year&&selected.month==now.month;final elapsedDays=isCurrentMonth?now.day:DateTime(selected.year,selected.month+1,0).day;final forecast=exp/max(1,elapsedDays)*DateTime(selected.year,selected.month+1,0).day;final groups=<String,double>{};for(final t in list.where((x)=>x.type=='Saída'&&x.status=='Pago')){groups[t.category]=(groups[t.category]??0)+t.amount;}final top=groups.entries.toList()..sort((a,b)=>b.value.compareTo(a.value));return ListView(padding:const EdgeInsets.all(16),children:[const Text('Inteligência financeira',style:TextStyle(fontSize:22,fontWeight:FontWeight.w800)),const SizedBox(height:12),metricCard('Entradas recebidas',inc,green),metricCard('Despesas pagas',exp,red),metricCard('Despesas pendentes',pend,blue),metricCard('Projeção de gastos do mês',forecast,navy),const SizedBox(height:16),const Text('Gastos por categoria',style:TextStyle(fontWeight:FontWeight.w800,fontSize:17)),...top.map((e)=>Card(child:ListTile(title:Text(e.key),trailing:Text(brl.format(e.value),style:const TextStyle(fontWeight:FontWeight.bold))))) ]);}
 Widget metricCard(String label,double value,Color c)=>Card(child:ListTile(title:Text(label),trailing:Text(brl.format(value),style:TextStyle(color:c,fontWeight:FontWeight.w800))));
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
 Widget settings()=>ListView(padding:const EdgeInsets.all(16),children:[
   const Text('Ajustes',style:TextStyle(fontSize:22,fontWeight:FontWeight.w800)),
   const SizedBox(height:8),
   Card(child:ListTile(leading:const Icon(Icons.category_outlined),title:const Text('Categorias'),subtitle:const Text('Crie categorias para entradas e despesas'),trailing:const Icon(Icons.chevron_right),onTap:manageCategories)),
   Card(child:ListTile(leading:const Icon(Icons.backup),title:const Text('Exportar backup'),subtitle:const Text('Salve uma cópia dos seus dados'),onTap:backup)),
   Card(child:ListTile(leading:const Icon(Icons.restore),title:const Text('Restaurar backup'),subtitle:const Text('Importar dados de um arquivo'),onTap:restore)),
   Card(child:ListTile(leading:const Icon(Icons.lock_outline),title:const Text('Configurar ou alterar PIN'),subtitle:const Text('Proteja a abertura do aplicativo'),onTap:()async{
     final c=TextEditingController();
     final v=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:const Text('PIN de 6 dígitos'),content:TextField(controller:c,keyboardType:TextInputType.number,inputFormatters:[FilteringTextInputFormatter.digitsOnly,LengthLimitingTextInputFormatter(6)],maxLength:6,obscureText:true,decoration:const InputDecoration(hintText:'Digite o novo PIN')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),FilledButton(onPressed:()=>Navigator.pop(ctx,c.text),child:const Text('Salvar'))]));
     if (v != null &&
         v.length == 6 &&
         v.codeUnits.every((unit) => unit >= 48 && unit <= 57)) {
       final prefs = await SharedPreferences.getInstance();
       await prefs.setString('pin_hash', sha256.convert(utf8.encode(v)).toString());
       if (mounted) msg(context, 'PIN atualizado.');
     } else if (v != null && mounted) {
       msg(context, 'O PIN precisa ter exatamente 6 números.');
     }
     c.dispose();
   })),
   const Padding(padding:EdgeInsets.all(12),child:Text('Os dados são armazenados localmente neste aparelho. Exporte backups regularmente. O PIN protege o acesso à interface, mas não criptografa o banco de dados.')),
 ]);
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
  late TextEditingController amount, description, notes;
  List<String> cats = [];
  Timer? autosaveTimer;
  int? draftId;
  bool autosaving = false;
  int editVersion = 0;
  int savedVersion = 0;

  @override
  void initState() {
    super.initState();
    final o = widget.old;
    type = o?.type ?? 'Saída';
    status = o?.status ?? 'Pago';
    date = o?.date ?? day(nowBrazil());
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
      if (mounted && request == categoryRequest) {
        msg(context, 'Não foi possível carregar as categorias.');
      }
    }
  }

  @override
  void dispose() {
    autosaveTimer?.cancel();
    amount.dispose();
    description.dispose();
    notes.dispose();
    super.dispose();
  }

  void normalizeAmount() {
    final value = parseMoney(amount.text);
    if (value != null && value >= 0) amount.value = TextEditingValue(text: moneyInputText(value), selection: TextSelection.collapsed(offset: moneyInputText(value).length));
    scheduleAutosave();
  }

  Future<bool> _flushAutosave() async {
    autosaveTimer?.cancel();
    while (autosaving) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (!mounted) return false;
    }

    while (mounted) {
      autosaveTimer?.cancel();
      final currentForm = form.currentState;
      if (currentForm == null || !currentForm.validate() || category.isEmpty) {
        return true;
      }
      final value = parseMoney(amount.text);
      if (value == null || value <= 0) return true;
      if (savedVersion >= editVersion && draftId != null) return true;

      final versionBeingSaved = editVersion;
      final draft = Tx(
        id: draftId,
        type: type,
        date: date.trim(),
        category: category,
        description: description.text.trim(),
        amount: value,
        status: status,
        notes: notes.text.trim(),
        createdAt: widget.old?.createdAt,
      );
      try {
        autosaving = true;
        await Store.saveTx(draft);
        draftId = draft.id;
        savedVersion = versionBeingSaved;
      } catch (error, stackTrace) {
        debugPrint('Falha ao concluir salvamento do lançamento: $error');
        debugPrintStack(stackTrace: stackTrace);
        if (mounted) msg(context, 'Não foi possível salvar. Tente novamente.');
        return false;
      } finally {
        autosaving = false;
      }

      if (savedVersion >= editVersion) return true;
    }
    return false;
  }

  void scheduleAutosave() {
    editVersion++;
    _queueAutosave();
  }

  void _queueAutosave() {
    autosaveTimer?.cancel();
    autosaveTimer = Timer(const Duration(milliseconds: 700), () async {
      if (!mounted) return;
      if (autosaving) {
        _queueAutosave();
        return;
      }
      final currentForm = form.currentState;
      if (currentForm == null || !currentForm.validate() || category.isEmpty) return;
      final value = parseMoney(amount.text);
      if (value == null || value <= 0) return;
      final versionBeingSaved = editVersion;
      autosaving = true;
      final draft = Tx(id: draftId, type: type, date: date.trim(), category: category, description: description.text.trim(), amount: value, status: status, notes: notes.text.trim(), createdAt: widget.old?.createdAt);
      try {
        await Store.saveTx(draft);
        draftId = draft.id;
        savedVersion = versionBeingSaved;
      } catch (error, stackTrace) {
        debugPrint('Falha ao salvar lançamento automaticamente: $error');
        debugPrintStack(stackTrace: stackTrace);
      } finally {
        autosaving = false;
        if (mounted && savedVersion < editVersion) _queueAutosave();
      }
    });
  }

  InputDecoration field(String label, IconData icon, {String? hint}) =>
      InputDecoration(labelText: label, hintText: hint, prefixIcon: Icon(icon),
        filled: true, fillColor: const Color(0xFFF5F7FB),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: blue, width: 1.5)));

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: Colors.white,
    surfaceTintColor: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
    titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 8),
    contentPadding: const EdgeInsets.fromLTRB(22, 8, 22, 8),
    actionsPadding: const EdgeInsets.fromLTRB(22, 8, 22, 20),
    title: Row(children: [
      Container(width: 44, height: 44, decoration: BoxDecoration(color: blue.withOpacity(.10), borderRadius: BorderRadius.circular(14)),
        child: Icon(widget.old == null ? Icons.add_card_rounded : Icons.edit_note_rounded, color: blue)),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.old == null ? 'Novo lançamento' : 'Editar lançamento', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: navy)),
        const SizedBox(height: 2),
        const Text('Preencha os detalhes da movimentação', style: TextStyle(fontSize: 11, color: Colors.black54, fontWeight: FontWeight.w400)),
      ])),
    ]),
    content: SizedBox(width: 420, child: SingleChildScrollView(child: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
      DropdownButtonFormField<String>(value: type, decoration: field('Tipo de movimentação', Icons.swap_vert_rounded),
        items: const [DropdownMenuItem(value: 'Entrada', child: Text('Entrada')), DropdownMenuItem(value: 'Saída', child: Text('Saída'))],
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
            scheduleAutosave();
          } catch (error, stackTrace) {
            debugPrint('Falha ao trocar categorias: $error');
            debugPrintStack(stackTrace: stackTrace);
            if (mounted && request == categoryRequest) {
              msg(context, 'Não foi possível carregar as categorias.');
            }
          }
        }),
      const SizedBox(height: 12),
      TextFormField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) => scheduleAutosave(),
        onEditingComplete: normalizeAmount,
        decoration: field('Valor', Icons.payments_outlined, hint: '0,00'),
        validator: (v) => parseMoney(v ?? '') == null || parseMoney(v ?? '')! <= 0 ? 'Informe um valor maior que zero' : null),
      const SizedBox(height: 12),
      TextFormField(controller: description, onChanged: (_) => scheduleAutosave(), decoration: field('Descrição', Icons.edit_outlined, hint: 'Ex.: Compra no mercado')),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(value: cats.contains(category) ? category : null, decoration: field('Categoria', Icons.category_outlined),
        items: cats.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) { category = v ?? ''; scheduleAutosave(); }),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(value: status, decoration: field('Situação', Icons.flag_outlined),
        items: (type == 'Entrada' ? ['Recebido', 'Pendente'] : ['Pago', 'Pendente']).map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) { status = v!; scheduleAutosave(); }),
      const SizedBox(height: 12),
      TextFormField(initialValue: date, decoration: field('Data da movimentação', Icons.calendar_today_outlined, hint: 'AAAA-MM-DD'),
        onChanged: (v) { date = v; scheduleAutosave(); }, validator: (v) => isValidIsoDate((v ?? '').trim()) ? null : 'Use uma data válida: AAAA-MM-DD'),
      const SizedBox(height: 12),
      TextFormField(controller: notes, maxLines: 2, onChanged: (_) => scheduleAutosave(), decoration: field('Observações (opcional)', Icons.notes_rounded)),
    ])))),
    actions: [
      OutlinedButton(onPressed: () async { if (await _flushAutosave() && mounted) Navigator.pop(context); }, style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13)), child: const Text('Concluir')),
      FilledButton.icon(onPressed: () async {
        if (!form.currentState!.validate() || category.isEmpty) return;
        if (!await _flushAutosave() || !mounted) return;
        Navigator.pop(context, Tx(id: draftId ?? widget.old?.id, type: type, date: date.trim(), category: category, description: description.text.trim(), amount: parseMoney(amount.text)!, status: status, notes: notes.text.trim(), createdAt: widget.old?.createdAt));
      },
        style: FilledButton.styleFrom(backgroundColor: blue, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13)),
        icon: const Icon(Icons.check_rounded, size: 18), label: const Text('Salvar lançamento')),
    ],
  );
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
    deadline = TextEditingController(text: o?.deadline ?? '');
  }

  @override
  void dispose() {
    autosaveTimer?.cancel();
    name.dispose();
    target.dispose();
    deadline.dispose();
    super.dispose();
  }

  void normalizeTarget() {
    final value = parseMoney(target.text);
    if (value != null && value >= 0) target.value = TextEditingValue(text: moneyInputText(value), selection: TextSelection.collapsed(offset: moneyInputText(value).length));
    scheduleAutosave();
  }

  Future<bool> _flushAutosave() async {
    autosaveTimer?.cancel();
    while (autosaving) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (!mounted) return false;
    }

    while (mounted) {
      autosaveTimer?.cancel();
      final currentForm = form.currentState;
      if (currentForm == null || !currentForm.validate()) return true;
      final value = parseMoney(target.text);
      if (value == null || value <= 0) return true;
      if (savedVersion >= editVersion && draftId != null) return true;

      final versionBeingSaved = editVersion;
      final draft = Goal(
        id: draftId,
        name: name.text.trim(),
        deadline: deadline.text.trim(),
        target: value,
        saved: widget.old?.saved ?? 0,
      );
      try {
        autosaving = true;
        await Store.saveGoal(draft);
        draftId = draft.id;
        savedVersion = versionBeingSaved;
      } catch (error, stackTrace) {
        debugPrint('Falha ao concluir salvamento da meta: $error');
        debugPrintStack(stackTrace: stackTrace);
        if (mounted) msg(context, 'Não foi possível salvar. Tente novamente.');
        return false;
      } finally {
        autosaving = false;
      }

      if (savedVersion >= editVersion) return true;
    }
    return false;
  }

  void scheduleAutosave() {
    editVersion++;
    _queueAutosave();
  }

  void _queueAutosave() {
    autosaveTimer?.cancel();
    autosaveTimer = Timer(const Duration(milliseconds: 700), () async {
      if (!mounted) return;
      if (autosaving) {
        _queueAutosave();
        return;
      }
      final currentForm = form.currentState;
      if (currentForm == null || !currentForm.validate()) return;
      final value = parseMoney(target.text);
      if (value == null || value <= 0) return;
      final versionBeingSaved = editVersion;
      autosaving = true;
      final draft = Goal(id: draftId, name: name.text.trim(), deadline: deadline.text.trim(), target: value, saved: widget.old?.saved ?? 0);
      try {
        await Store.saveGoal(draft);
        draftId = draft.id;
        savedVersion = versionBeingSaved;
      } catch (error, stackTrace) {
        debugPrint('Falha ao salvar meta automaticamente: $error');
        debugPrintStack(stackTrace: stackTrace);
      } finally {
        autosaving = false;
        if (mounted && savedVersion < editVersion) _queueAutosave();
      }
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: Colors.white,
    surfaceTintColor: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
    title: Row(children: [
      Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(color: green.withOpacity(.10), borderRadius: BorderRadius.circular(14)),
        child: const Icon(Icons.flag_rounded, color: green),
      ),
      const SizedBox(width: 12),
      Expanded(child: Text(widget.old == null ? 'Nova meta' : 'Editar meta', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: navy))),
    ]),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: name,
              onChanged: (_) => scheduleAutosave(),
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nome da meta', prefixIcon: Icon(Icons.track_changes_rounded)),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Informe o nome da meta' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: target,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => scheduleAutosave(),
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
              onChanged: (_) => scheduleAutosave(),
              decoration: const InputDecoration(labelText: 'Prazo (opcional)', hintText: 'AAAA-MM-DD', prefixIcon: Icon(Icons.event_outlined)),
              validator: (v) {
                final value = (v ?? '').trim();
                return value.isNotEmpty && !isValidIsoDate(value) ? 'Use uma data válida: AAAA-MM-DD' : null;
              },
            ),
          ]),
        ),
      ),
    ),
    actions: [
      OutlinedButton(
        onPressed: () async {
          if (await _flushAutosave() && mounted) Navigator.pop(context);
        },
        child: const Text('Concluir'),
      ),
      FilledButton.icon(
        onPressed: () async {
          if (!form.currentState!.validate()) return;
          if (!await _flushAutosave() || !mounted) return;
          Navigator.pop(context, Goal(
            id: draftId ?? widget.old?.id,
            name: name.text.trim(),
            deadline: deadline.text.trim(),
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

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: navy,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, color: Colors.white, size: 48),
                const SizedBox(height: 20),
                const Text(
                  'Meu Financeiro',
                  style: TextStyle(
                    color: Colors.white,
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
                  obscureText: true,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    errorText: error,
                    counterStyle: const TextStyle(color: Colors.white70),
                  ),
                ),
                FilledButton(
                  onPressed: () async {
                    final prefs = await SharedPreferences.getInstance();
                    final hash = sha256.convert(utf8.encode(c.text)).toString();
                    if (hash == prefs.getString('pin_hash')) {
                      widget.onUnlock();
                    } else {
                      setState(() => error = 'PIN incorreto');
                    }
                  },
                  child: const Text('Desbloquear'),
                ),
              ],
            ),
          ),
        ),
      );}
void msg(BuildContext c,String s)=>ScaffoldMessenger.of(c).showSnackBar(SnackBar(content:Text(s)));
class FileX{final String path;FileX(this.path);Future<void> write(String text)async{final f=File(path);await f.create(recursive:true);await f.writeAsString(text);}}
