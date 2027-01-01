import 'package:intl/intl.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'models.dart';

class AppDatabase {
  static sqflite.Database? _db;
  static Future<sqflite.Database> get db async => _db ??= await _init();

  static Future<sqflite.Database> _init() async {
    final dir = await getApplicationDocumentsDirectory();
    return await sqflite.openDatabase(
      join(dir.path, 'kakeibo.db'),
      version: 2,
      onCreate: (sqflite.Database d, int v) async {
        await d.execute('''
          CREATE TABLE transactions(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            type INTEGER NOT NULL,
            amount REAL NOT NULL,
            date TEXT NOT NULL,
            desc TEXT NOT NULL,
            routineId INTEGER,
            category TEXT
          )
        ''');
        await d.execute('''
          CREATE TABLE routines(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            amount REAL NOT NULL,
            day INTEGER NOT NULL
          )
        ''');
        await d.execute('''
          CREATE TABLE investments(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            asset_type TEXT NOT NULL,
            amount REAL NOT NULL,
            unit TEXT NOT NULL,
            date TEXT NOT NULL,
            note TEXT
          )
        ''');
      },
      onUpgrade: (sqflite.Database d, int oldV, int newV) async {
        if (oldV < 2) {
          await d.execute('ALTER TABLE transactions ADD COLUMN category TEXT');
          await d.execute('''
            CREATE TABLE investments(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              asset_type TEXT NOT NULL,
              amount REAL NOT NULL,
              unit TEXT NOT NULL,
              date TEXT NOT NULL,
              note TEXT
            )
          ''');
        }
      },
    );
  }

  Future<int> insertTransaction(Transaction t) async {
    final d = await db;
    return await d.insert('transactions', t.toMap());
  }

  Future<List<Transaction>> transactionsForMonth(String month) async {
    // month = yyyy-MM
    final d = await db;
    final maps = await d.query(
      'transactions',
      where: "date LIKE ?",
      whereArgs: ['$month%'],
      orderBy: 'date DESC, id DESC',
    );
    return maps.map((m) => Transaction.fromMap(m)).toList();
  }

  Future<List<Transaction>> transactionsInRange(DateTime start, DateTime end) async {
    final d = await db;
    final f = DateFormat('yyyy-MM-dd');
    final maps = await d.query(
      'transactions',
      where: 'date >= ? AND date <= ?',
      whereArgs: [f.format(start), f.format(end)],
      orderBy: 'date DESC, id DESC',
    );
    return maps.map((m) => Transaction.fromMap(m)).toList();
  }

  Future<int> deleteTransaction(int id) async {
    final d = await db;
    return await d.delete('transactions', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> insertInvestment(Investment inv) async {
    final d = await db;
    return await d.insert('investments', inv.toMap());
  }

  Future<List<Investment>> investments() async {
    final d = await db;
    final maps = await d.query('investments', orderBy: 'date DESC, id DESC');
    return maps.map((m) => Investment.fromMap(m)).toList();
  }

  Future<int> deleteInvestment(int id) async {
    final d = await db;
    return await d.delete('investments', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> insertRoutine(Routine r) async {
    final d = await db;
    return await d.insert('routines', r.toMap());
  }

  Future<List<Routine>> routines() async {
    final d = await db;
    final maps = await d.query('routines', orderBy: 'day ASC, id ASC');
    return maps.map((m) => Routine.fromMap(m)).toList();
  }

  Future<int> deleteRoutine(int id) async {
    final d = await db;
    final count = await d.delete('routines', where: 'id = ?', whereArgs: [id]);
    await d.delete('transactions', where: 'routineId = ?', whereArgs: [id]);
    return count;
  }

  Future<Map<String, double>> totalsForMonth(String month) async {
    final d = await db;
    Future<double> sum(int type) async {
      final r = await d.rawQuery(
          "SELECT COALESCE(SUM(amount),0) AS s FROM transactions WHERE type=? AND date LIKE ?",
          [type, '$month%']);
      return (r.first['s'] as num).toDouble();
    }
    return {
      'income': await sum(0),
      'expense': await sum(1),
      'saving': await sum(2),
    };
  }
}
