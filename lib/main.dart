import 'dart:convert';
import 'dart:math';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

Future<void> main() async { WidgetsFlutterBinding.ensureInitialized(); await initializeDateFormatting('pt_BR'); runApp(const App()); }

const navy = Color(0xFF14243A), blue = Color(0xFF3569E8), green = Color(0xFF138A5B), red = Color(0xFFD84B55);
final brl = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
String day(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
String monthKey(DateTime d) => DateFormat('yyyy-MM').format(d);

class Tx {
  int? id; String type, date, category, description, status, method, notes;
  double amount;
  Tx({this.id, required this.type, required this.date, required this.category, required this.description, required this.status, required this.amount, this.method='', this.notes=''});
  Map<String,Object?> toMap()=>{'id':id,'type':type,'date':date,'category':category,'description':description,'status':status,'amount':amount,'method':method,'notes':notes};
  factory Tx.fromMap(Map<String,Object?> m)=>Tx(id:m['id'] as int?,type:m['type'] as String,date:m['date'] as String,category:m['category'] as String,description:m['description'] as String,status:m['status'] as String,amount:(m['amount'] as num).toDouble(),method:(m['method']??'') as String,notes:(m['notes']??'') as String);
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
    _db=await openDatabase(p.join(dir,'meu_financeiro.db'),version:1,onCreate:(d,v) async {
      await d.execute('CREATE TABLE transactions(id INTEGER PRIMARY KEY AUTOINCREMENT,type TEXT NOT NULL,date TEXT NOT NULL,category TEXT NOT NULL,description TEXT NOT NULL,status TEXT NOT NULL,amount REAL NOT NULL,method TEXT,notes TEXT)');
      await d.execute('CREATE TABLE goals(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,deadline TEXT,target REAL NOT NULL,saved REAL NOT NULL DEFAULT 0)');
      await d.execute('CREATE TABLE categories(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,type TEXT NOT NULL,UNIQUE(name,type))');
      for(final c in defaults){await d.insert('categories',{'name':c.$1,'type':c.$2},conflictAlgorithm:ConflictAlgorithm.ignore);}
    });
    return _db!;
  }
  static const defaults=[('Benefício','Entrada'),('Salário','Entrada'),('Trabalho / serviço','Entrada'),('Publicidade / divulgação','Entrada'),('Parceria','Entrada'),('Venda','Entrada'),('Reembolso','Entrada'),('Outras entradas','Entrada'),('Moradia','Saída'),('Alimentação','Saída'),('Família','Saída'),('Transporte','Saída'),('Saúde','Saída'),('Academia','Saída'),('Assinaturas','Saída'),('Lazer','Saída'),('Compras pessoais','Saída'),('Educação','Saída'),('Outras despesas','Saída')];
  static Future<List<Tx>> txs() async => (await (await db).query('transactions',orderBy:'date DESC,id DESC')).map(Tx.fromMap).toList();
  static Future<List<Goal>> goals() async => (await (await db).query('goals',orderBy:'id DESC')).map(Goal.fromMap).toList();
  static Future<void> saveTx(Tx t) async {final d=await db;if(t.id==null){await d.insert('transactions',t.toMap());}else{await d.update('transactions',t.toMap(),where:'id=?',whereArgs:[t.id]);}}
  static Future<void> deleteTx(int id) async { await (await db).delete('transactions',where:'id=?',whereArgs:[id]); }
  static Future<void> saveGoal(Goal g) async {final d=await db;if(g.id==null){await d.insert('goals',g.toMap());}else{await d.update('goals',g.toMap(),where:'id=?',whereArgs:[g.id]);}}
  static Future<void> deleteGoal(int id) async { await (await db).delete('goals',where:'id=?',whereArgs:[id]); }
  static Future<void> addCategory(String n,String t) async { await (await db).insert('categories',{'name':n,'type':t},conflictAlgorithm:ConflictAlgorithm.ignore); }
  static Future<List<String>> categories(String t) async => (await (await db).query('categories',columns:['name'],where:'type=?',whereArgs:[t],orderBy:'name')).map((e)=>e['name'] as String).toList();
  static Future<Map<String,dynamic>> backup() async {final d=await db;return {'format':'meu-financeiro-backup-v1','createdAt':DateTime.now().toIso8601String(),'transactions':await d.query('transactions'),'goals':await d.query('goals'),'categories':await d.query('categories')};}
  static Future<void> restore(Map<String,dynamic> data) async {if(data['format']!='meu-financeiro-backup-v1')throw Exception('Arquivo de backup não reconhecido.');final d=await db;await d.transaction((txn)async{for(final table in ['transactions','goals','categories']){await txn.delete(table);for(final row in (data[table] as List).cast<Map>()){await txn.insert(table,Map<String,Object?>.from(row));}}});}
}
class App extends StatefulWidget {const App({super.key});@override State<App> createState()=>_AppState();}
class _AppState extends State<App> {
 int tab=0; DateTime selected=DateTime.now(); List<Tx> txs=[];List<Goal> goals=[];bool loading=true,locked=false;String query='';
 @override void initState(){super.initState();_load();_checkPin();}
 Future<void> _checkPin() async {final prefs=await SharedPreferences.getInstance();if(prefs.getString('pin_hash')!=null&&mounted)setState(()=>locked=true);}
 Future<void> _load() async {txs=await Store.txs();goals=await Store.goals();if(mounted)setState(()=>loading=false);}
 Future<void> refresh() async {await _load();}
 List<Tx> get monthTx=>txs.where((t)=>t.date.startsWith(monthKey(selected))).toList();
 double sum(Iterable<Tx> list,String type,{String? status})=>list.where((t)=>t.type==type&&(status==null||t.status==status)).fold<double>(0.0,(a,b)=>a+b.amount);
 Future<void> addTx([Tx? old]) async {final result=await showDialog<Tx>(context:context,builder:(_)=>TxDialog(old:old));if(result!=null){await Store.saveTx(result);await refresh();}}
 Future<void> addGoal([Goal? old]) async {final result=await showDialog<Goal>(context:context,builder:(_)=>GoalDialog(old:old));if(result!=null){await Store.saveGoal(result);await refresh();}}
 Future<void> backup() async {final data=await Store.backup();final dir=await getApplicationDocumentsDirectory();final f=FileX('${dir.path}/meu-financeiro-backup-${day(DateTime.now())}.json');await f.write(jsonEncode(data));await Share.shareXFiles([XFile(f.path)],text:'Backup do Meu Financeiro');}
 Future<void> restore() async {final pick=await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:['json'],withData:true);if(pick==null)return;try{await Store.restore(jsonDecode(utf8.decode(pick.files.single.bytes!)));await refresh();if(mounted)msg(context,'Backup restaurado.');}catch(e){if(mounted)msg(context,'Não foi possível restaurar: $e');}}
 @override Widget build(BuildContext context){if(locked)return PinGate(onUnlock:()=>setState(()=>locked=false));return MaterialApp(theme:ThemeData(useMaterial3:true,colorScheme:ColorScheme.fromSeed(seedColor:blue,brightness:Brightness.light),scaffoldBackgroundColor:const Color(0xFFF4F6FA),appBarTheme:const AppBarTheme(backgroundColor:Color(0xFFF4F6FA),foregroundColor:navy)),home:Scaffold(appBar:AppBar(title:const Text('Meu Financeiro',style:TextStyle(fontWeight:FontWeight.w800)),actions:[IconButton(onPressed:backup,icon:const Icon(Icons.backup_outlined),tooltip:'Backup')]),body:loading?const Center(child:CircularProgressIndicator()):IndexedStack(index:tab,children:[dashboard(),transactions(),goalsPage(),insights(),settings()]),floatingActionButton:tab==1?FloatingActionButton.extended(onPressed:()=>addTx(),icon:const Icon(Icons.add),label:const Text('Lançamento')):null,bottomNavigationBar:NavigationBar(selectedIndex:tab,onDestinationSelected:(v)=>setState(()=>tab=v),destinations:const [NavigationDestination(icon:Icon(Icons.dashboard_outlined),label:'Início'),NavigationDestination(icon:Icon(Icons.receipt_long),label:'Lançamentos'),NavigationDestination(icon:Icon(Icons.flag_outlined),label:'Metas'),NavigationDestination(icon:Icon(Icons.auto_graph),label:'Análises'),NavigationDestination(icon:Icon(Icons.settings_outlined),label:'Ajustes')])));}
 Widget dashboard(){final list=monthTx;final inc=sum(list,'Entrada',status:'Recebido'),exp=sum(list,'Saída',status:'Pago'),pending=sum(list,'Saída',status:'Pendente');return RefreshIndicator(onRefresh:refresh,child:ListView(padding:const EdgeInsets.all(16),children:[Text(DateFormat('MMMM yyyy','pt_BR').format(selected),style:const TextStyle(color:navy,fontSize:22,fontWeight:FontWeight.w800)),const SizedBox(height:10),Card(color:navy,child:Padding(padding:const EdgeInsets.all(20),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('SALDO DO MÊS',style:TextStyle(color:Colors.white70,fontSize:12)),const SizedBox(height:8),Text(brl.format(inc-exp),style:const TextStyle(color:Colors.white,fontSize:30,fontWeight:FontWeight.w800)),const SizedBox(height:12),Row(children:[Expanded(child:metric('Entradas',inc,green)),Expanded(child:metric('Saídas',exp,red))])]))),const SizedBox(height:8),Row(children:[IconButton(onPressed:()=>setState(()=>selected=DateTime(selected.year,selected.month-1)),icon:const Icon(Icons.chevron_left)),const Spacer(),Text(DateFormat('MM/yyyy').format(selected)),const Spacer(),IconButton(onPressed:()=>setState(()=>selected=DateTime(selected.year,selected.month+1)),icon:const Icon(Icons.chevron_right))]),Card(child:ListTile(leading:const Icon(Icons.pending_actions,color:blue),title:const Text('Despesas pendentes'),subtitle:Text('${list.where((t)=>t.type=="Saída"&&t.status=="Pendente").length} lançamento(s)'),trailing:Text(brl.format(pending),style:const TextStyle(fontWeight:FontWeight.bold)))),const SizedBox(height:10),const Text('Movimentações recentes',style:TextStyle(fontWeight:FontWeight.w800,fontSize:17)),...list.take(5).map(txTile)]));}
 Widget metric(String title,double value,Color color)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:const TextStyle(color:Colors.white70)),Text(brl.format(value),style:TextStyle(color:color,fontWeight:FontWeight.w800,fontSize:16))]);
 Widget txTile(Tx t)=>Card(child:ListTile(onTap:()=>addTx(t),leading:CircleAvatar(backgroundColor:(t.type=='Entrada'?green:red).withOpacity(.12),child:Icon(t.type=='Entrada'?Icons.south_west:Icons.north_east,color:t.type=='Entrada'?green:red)),title:Text(t.description.isEmpty?t.category:t.description,maxLines:1,overflow:TextOverflow.ellipsis),subtitle:Text('${t.category} · ${DateFormat('dd/MM/yyyy').format(DateTime.parse(t.date))} · ${t.status}'),trailing:Text('${t.type=="Entrada"?"+":"−"} ${brl.format(t.amount)}',style:TextStyle(fontWeight:FontWeight.w800,color:t.type=='Entrada'?green:red))));
 Widget transactions(){final filtered=txs.where((t)=>('${t.description} ${t.category} ${t.status}').toLowerCase().contains(query.toLowerCase())).toList();return Column(children:[Padding(padding:const EdgeInsets.all(14),child:TextField(decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Buscar lançamentos',border:OutlineInputBorder()),onChanged:(v)=>setState(()=>query=v))),Expanded(child:filtered.isEmpty?const Center(child:Text('Nenhum lançamento encontrado.')):ListView.builder(padding:const EdgeInsets.symmetric(horizontal:12),itemCount:filtered.length,itemBuilder:(_,i)=>Dismissible(key:ValueKey(filtered[i].id),background:Container(color:red,alignment:Alignment.centerRight,padding:const EdgeInsets.only(right:20),child:const Icon(Icons.delete,color:Colors.white)),direction:DismissDirection.endToStart,onDismissed:(_){Store.deleteTx(filtered[i].id!);refresh();},child:txTile(filtered[i]))))]);}
    Map<String,Object?> toMap()=>{'id':id,'name':name,'deadline':deadline,'target':target,'saved':saved};
  factory Goal.fromMap(Map<String,Object?> m)=>Goal(id:m['id'] as int?,name:m['name'] as String,deadline:m['deadline'] as String,target:(m['target'] as num).toDouble(),saved:(m['saved'] as num).toDouble());
}
class Store {
  static Database? _db;
  static Future<Database> get db async {
    if(_db!=null)return _db!;
    final dir=await getDatabasesPath();
    _db=await openDatabase(p.join(dir,'meu_financeiro.db'),version:1,onCreate:(d,v) async {
      await d.execute('CREATE TABLE transactions(id INTEGER PRIMARY KEY AUTOINCREMENT,type TEXT NOT NULL,date TEXT NOT NULL,category TEXT NOT NULL,description TEXT NOT NULL,status TEXT NOT NULL,amount REAL NOT NULL,method TEXT,notes TEXT)');
      await d.execute('CREATE TABLE goals(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,deadline TEXT,target REAL NOT NULL,saved REAL NOT NULL DEFAULT 0)');
      await d.execute('CREATE TABLE categories(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,type TEXT NOT NULL,UNIQUE(name,type))');
      for(final c in defaults){await d.insert('categories',{'name':c.$1,'type':c.$2},conflictAlgorithm:ConflictAlgorithm.ignore);}
    });
    return _db!;
  }
  static const defaults=[('Benefício','Entrada'),('Salário','Entrada'),('Trabalho / serviço','Entrada'),('Publicidade / divulgação','Entrada'),('Parceria','Entrada'),('Venda','Entrada'),('Reembolso','Entrada'),('Outras entradas','Entrada'),('Moradia','Saída'),('Alimentação','Saída'),('Família','Saída'),('Transporte','Saída'),('Saúde','Saída'),('Academia','Saída'),('Assinaturas','Saída'),('Lazer','Saída'),('Compras pessoais','Saída'),('Educação','Saída'),('Outras despesas','Saída')];
  static Future<List<Tx>> txs() async => (await (await db).query('transactions',orderBy:'date DESC,id DESC')).map(Tx.fromMap).toList();
  static Future<List<Goal>> goals() async => (await (await db).query('goals',orderBy:'id DESC')).map(Goal.fromMap).toList();
  static Future<void> saveTx(Tx t) async {final d=await db;if(t.id==null){await d.insert('transactions',t.toMap());}else{await d.update('transactions',t.toMap(),where:'id=?',whereArgs:[t.id]);}}
  static Future<void> deleteTx(int id) async { await (await db).delete('transactions',where:'id=?',whereArgs:[id]); }
  static Future<void> saveGoal(Goal g) async {final d=await db;if(g.id==null){await d.insert('goals',g.toMap());}else{await d.update('goals',g.toMap(),where:'id=?',whereArgs:[g.id]);}}
  static Future<void> deleteGoal(int id) async { await (await db).delete('goals',where:'id=?',whereArgs:[id]); }
  static Future<void> addCategory(String n,String t) async { await (await db).insert('categories',{'name':n,'type':t},conflictAlgorithm:ConflictAlgorithm.ignore); }
  static Future<List<String>> categories(String t) async => (await (await db).query('categories',columns:['name'],where:'type=?',whereArgs:[t],orderBy:'name')).map((e)=>e['name'] as String).toList();
  static Future<Map<String,dynamic>> backup() async {final d=await db;return {'format':'meu-financeiro-backup-v1','createdAt':DateTime.now().toIso8601String(),'transactions':await d.query('transactions'),'goals':await d.query('goals'),'categories':await d.query('categories')};}
  static Future<void> restore(Map<String,dynamic> data) async {if(data['format']!='meu-financeiro-backup-v1')throw Exception('Arquivo de backup não reconhecido.');final d=await db;await d.transaction((txn)async{for(final table in ['transactions','goals','categories']){await txn.delete(table);for(final row in (data[table] as List).cast<Map>()){await txn.insert(table,Map<String,Object?>.from(row));}}});}
}
class App extends StatefulWidget {const App({super.key});@override State<App> createState()=>_AppState();}
class _AppState extends State<App> {
 int tab=0; DateTime selected=DateTime.now(); List<Tx> txs=[];List<Goal> goals=[];bool loading=true,locked=false;String query='';
 @override void initState(){super.initState();_load();_checkPin();}
 Future<void> _checkPin() async {final prefs=await SharedPreferences.getInstance();if(prefs.getString('pin_hash')!=null&&mounted)setState(()=>locked=true);}
 Future<void> _load() async {txs=await Store.txs();goals=await Store.goals();if(mounted)setState(()=>loading=false);}
 Future<void> refresh() async {await _load();}
 List<Tx> get monthTx=>txs.where((t)=>t.date.startsWith(monthKey(selected))).toList();
 double sum(Iterable<Tx> list,String type,{String? status})=>list.where((t)=>t.type==type&&(status==null||t.status==status)).fold<double>(0.0,(a,b)=>a+b.amount);
 Future<void> addTx([Tx? old]) async {final result=await showDialog<Tx>(context:context,builder:(_)=>TxDialog(old:old));if(result!=null){await Store.saveTx(result);await refresh();}}
 Future<void> addGoal([Goal? old]) async {final result=await showDialog<Goal>(context:context,builder:(_)=>GoalDialog(old:old));if(result!=null){await Store.saveGoal(result);await refresh();}}
 Future<void> backup() async {final data=await Store.backup();final dir=await getApplicationDocumentsDirectory();final f=FileX('${dir.path}/meu-financeiro-backup-${day(DateTime.now())}.json');await f.write(jsonEncode(data));await Share.shareXFiles([XFile(f.path)],text:'Backup do Meu Financeiro');}
 Future<void> restore() async {final pick=await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:['json'],withData:true);if(pick==null)return;try{await Store.restore(jsonDecode(utf8.decode(pick.files.single.bytes!)));await refresh();if(mounted)msg(context,'Backup restaurado.');}catch(e){if(mounted)msg(context,'Não foi possível restaurar: $e');}}
 @override Widget build(BuildContext context){if(locked)return PinGate(onUnlock:()=>setState(()=>locked=false));return MaterialApp(theme:ThemeData(useMaterial3:true,colorScheme:ColorScheme.fromSeed(seedColor:blue,brightness:Brightness.light),scaffoldBackgroundColor:const Color(0xFFF4F6FA),appBarTheme:const AppBarTheme(backgroundColor:Color(0xFFF4F6FA),foregroundColor:navy)),home:Scaffold(appBar:AppBar(title:const Text('Meu Financeiro',style:TextStyle(fontWeight:FontWeight.w800)),actions:[IconButton(onPressed:backup,icon:const Icon(Icons.backup_outlined),tooltip:'Backup')]),body:loading?const Center(child:CircularProgressIndicator()):IndexedStack(index:tab,children:[dashboard(),transactions(),goalsPage(),insights(),settings()]),floatingActionButton:tab==1?FloatingActionButton.extended(onPressed:()=>addTx(),icon:const Icon(Icons.add),label:const Text('Lançamento')):null,bottomNavigationBar:NavigationBar(selectedIndex:tab,onDestinationSelected:(v)=>setState(()=>tab=v),destinations:const [NavigationDestination(icon:Icon(Icons.dashboard_outlined),label:'Início'),NavigationDestination(icon:Icon(Icons.receipt_long),label:'Lançamentos'),NavigationDestination(icon:Icon(Icons.flag_outlined),label:'Metas'),NavigationDestination(icon:Icon(Icons.auto_graph),label:'Análises'),NavigationDestination(icon:Icon(Icons.settings_outlined),label:'Ajustes')])));}
 Widget dashboard(){final list=monthTx;final inc=sum(list,'Entrada',status:'Recebido'),exp=sum(list,'Saída',status:'Pago'),pending=sum(list,'Saída',status:'Pendente');return RefreshIndicator(onRefresh:refresh,child:ListView(padding:const EdgeInsets.all(16),children:[Text(DateFormat('MMMM yyyy','pt_BR').format(selected),style:const TextStyle(color:navy,fontSize:22,fontWeight:FontWeight.w800)),const SizedBox(height:10),Card(color:navy,child:Padding(padding:const EdgeInsets.all(20),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('SALDO DO MÊS',style:TextStyle(color:Colors.white70,fontSize:12)),const SizedBox(height:8),Text(brl.format(inc-exp),style:const TextStyle(color:Colors.white,fontSize:30,fontWeight:FontWeight.w800)),const SizedBox(height:12),Row(children:[Expanded(child:metric('Entradas',inc,green)),Expanded(child:metric('Saídas',exp,red))])]))),const SizedBox(height:8),Row(children:[IconButton(onPressed:()=>setState(()=>selected=DateTime(selected.year,selected.month-1)),icon:const Icon(Icons.chevron_left)),const Spacer(),Text(DateFormat('MM/yyyy').format(selected)),const Spacer(),IconButton(onPressed:()=>setState(()=>selected=DateTime(selected.year,selected.month+1)),icon:const Icon(Icons.chevron_right))]),Card(child:ListTile(leading:const Icon(Icons.pending_actions,color:blue),title:const Text('Despesas pendentes'),subtitle:Text('${list.where((t)=>t.type=="Saída"&&t.status=="Pendente").length} lançamento(s)'),trailing:Text(brl.format(pending),style:const TextStyle(fontWeight:FontWeight.bold)))),const SizedBox(height:10),const Text('Movimentações recentes',style:TextStyle(fontWeight:FontWeight.w800,fontSize:17)),...list.take(5).map(txTile)]));}
 Widget metric(String title,double value,Color color)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:const TextStyle(color:Colors.white70)),Text(brl.format(value),style:TextStyle(color:color,fontWeight:FontWeight.w800,fontSize:16))]);
 Widget txTile(Tx t)=>Card(child:ListTile(onTap:()=>addTx(t),leading:CircleAvatar(backgroundColor:(t.type=='Entrada'?green:red).withOpacity(.12),child:Icon(t.type=='Entrada'?Icons.south_west:Icons.north_east,color:t.type=='Entrada'?green:red)),title:Text(t.description.isEmpty?t.category:t.description,maxLines:1,overflow:TextOverflow.ellipsis),subtitle:Text('${t.category} · ${DateFormat('dd/MM/yyyy').format(DateTime.parse(t.date))} · ${t.status}'),trailing:Text('${t.type=="Entrada"?"+":"−"} ${brl.format(t.amount)}',style:TextStyle(fontWeight:FontWeight.w800,color:t.type=='Entrada'?green:red))));
 Widget transactions(){final filtered=txs.where((t)=>('${t.description} ${t.category} ${t.status}').toLowerCase().contains(query.toLowerCase())).toList();return Column(children:[Padding(padding:const EdgeInsets.all(14),child:TextField(decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Buscar lançamentos',border:OutlineInputBorder()),onChanged:(v)=>setState(()=>query=v))),Expanded(child:filtered.isEmpty?const Center(child:Text('Nenhum lançamento encontrado.')):ListView.builder(padding:const EdgeInsets.symmetric(horizontal:12),itemCount:filtered.length,itemBuilder:(_,i)=>Dismissible(key:ValueKey(filtered[i].id),background:Container(color:red,alignment:Alignment.centerRight,padding:const EdgeInsets.only(right:20),child:const Icon(Icons.delete,color:Colors.white)),direction:DismissDirection.endToStart,onDismissed:(_){Store.deleteTx(filtered[i].id!);refresh();},child:txTile(filtered[i]))))]);}
