import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class AppDb {
  AppDb._();
  static final AppDb instance = AppDb._();

  Database? _db;

  Future<Database> get db async {
    final existing = _db;
    if (existing != null) return existing;
    final dir = await getDatabasesPath();
    final path = p.join(dir, 'mizaniyati.db');
    _db = await openDatabase(
      path,
      version: 2,
      onUpgrade: (d, oldV, newV) async {
        if (oldV < 2) {
          await d.execute(
              'CREATE TABLE IF NOT EXISTS kv(k TEXT PRIMARY KEY, v TEXT NOT NULL)');
        }
      },
      onCreate: (d, v) async {
        await d.execute(
            'CREATE TABLE IF NOT EXISTS kv(k TEXT PRIMARY KEY, v TEXT NOT NULL)');
        await d.execute('''
          CREATE TABLE transactions(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL,
            amount REAL NOT NULL,
            type TEXT NOT NULL,
            category TEXT NOT NULL,
            date INTEGER NOT NULL,
            note TEXT NOT NULL DEFAULT '',
            source TEXT NOT NULL DEFAULT 'manual',
            sms_key TEXT UNIQUE
          )
        ''');
        await d.execute('CREATE INDEX idx_txn_date ON transactions(date)');
        await d.execute('''
          CREATE TABLE installments(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            total_amount REAL NOT NULL,
            monthly_amount REAL NOT NULL,
            months INTEGER NOT NULL,
            start_date INTEGER NOT NULL,
            keyword TEXT NOT NULL DEFAULT ''
          )
        ''');
        await d.execute('''
          CREATE TABLE installment_payments(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            installment_id INTEGER NOT NULL,
            month TEXT NOT NULL,
            amount REAL NOT NULL,
            source TEXT NOT NULL DEFAULT 'manual',
            sms_key TEXT,
            paid_at INTEGER NOT NULL,
            UNIQUE(installment_id, month)
          )
        ''');
      },
    );
    return _db!;
  }
}
