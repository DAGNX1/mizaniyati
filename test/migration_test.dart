import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:path/path.dart' as p;

import 'package:mizaniyati/db/app_db.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('v2 -> v3 migration folds balAdj and goal savings into transactions',
      () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await getDatabasesPath();
    final path = p.join(dir, 'mizaniyati.db');
    await databaseFactoryFfi.deleteDatabase(path);

    // Simulate an existing v2 install.
    final v2 = await databaseFactoryFfi.openDatabase(path,
        options: OpenDatabaseOptions(version: 2, onCreate: (d, v) async {
      await d.execute(
          'CREATE TABLE kv(k TEXT PRIMARY KEY, v TEXT NOT NULL)');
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
        )''');
      await d.execute(
          'CREATE TABLE installments(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, total_amount REAL NOT NULL, monthly_amount REAL NOT NULL, months INTEGER NOT NULL, start_date INTEGER NOT NULL, keyword TEXT NOT NULL DEFAULT "")');
      await d.execute(
          'CREATE TABLE installment_payments(id INTEGER PRIMARY KEY AUTOINCREMENT, installment_id INTEGER NOT NULL, month TEXT NOT NULL, amount REAL NOT NULL, source TEXT NOT NULL DEFAULT "manual", sms_key TEXT, paid_at INTEGER NOT NULL, UNIQUE(installment_id, month))');
    }));
    await v2.insert('kv', {'k': 'balAdj', 'v': '250'});
    await v2.insert('kv', {
      'k': 'goals',
      'v': '[{"id":"g1","name":"عربية","target":20000,"saved":1000}]'
    });
    await v2.insert('transactions', {
      'title': 'راتب',
      'amount': 8500,
      'type': 'income',
      'category': 'راتب',
      'date': 1700000000000,
      'note': '',
      'source': 'sms',
    });
    await v2.close();

    final d = await AppDb.instance.db;
    final txns = await d.query('transactions', orderBy: 'id');
    final adj = txns.where((t) => t['type'] == 'adjustment').toList();
    final goal = txns.where((t) => t['type'] == 'goal').toList();
    final kv = await d.query('kv');
    final map = {for (final r in kv) r['k'] as String: r['v'] as String};

    expect(adj.length, 1);
    expect(adj.first['amount'], 250);
    expect(adj.first['title'], 'تعديل الرصيد');
    expect(goal.length, 1);
    expect(goal.first['amount'], -1000);
    expect(goal.first['goal_id'], 'g1');
    expect(map['balAdj'], '0');
    // existing data intact
    expect(txns.any((t) => t['title'] == 'راتب'), isTrue);
  });
}
