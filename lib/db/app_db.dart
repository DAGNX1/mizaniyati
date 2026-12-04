import 'package:path/path.dart' as p;
import 'dart:convert';

import 'package:sqflite/sqflite.dart';

/// 'دفع لأشخاص' became 'تحويلات داخلية'. Also used after a restore.
Future<void> renameLegacyCategories(dynamic d) async {
  await d.execute(
      "UPDATE transactions SET category='تحويلات داخلية' WHERE category='دفع لأشخاص'");
  for (final k in ['rules', 'trash', 'budgets']) {
    final rows = await d.query('kv', where: 'k = ?', whereArgs: [k]);
    if (rows.isEmpty) continue;
    final v = rows.first['v'] as String;
    if (!v.contains('دفع لأشخاص')) continue;
    await d.update('kv', {'v': v.replaceAll('دفع لأشخاص', 'تحويلات داخلية')},
        where: 'k = ?', whereArgs: [k]);
  }
}

/// Money model v2 (general account, main savings, goals). Runs once, also
/// after restoring an older backup:
/// - every old goal move also becomes a move between the general account and
///   the main savings, so no balance changes;
/// - international transfers sent from now on come out of the main savings
///   (older ones keep reducing the general account).
/// Returns true when it changed something.
Future<bool> migrateMoneyModel(dynamic d) async {
  final rows = await d.query('kv', where: 'k = ?', whereArgs: ['moneyModel']);
  if (rows.isNotEmpty && rows.first['v'] == '2') return false;
  final txs = await d.query('transactions');
  if (txs.isNotEmpty) {
    for (final t in txs) {
      if (t['type'] != 'goal') continue;
      await d.insert('transactions', {
        'title': 'تحويل للادخار الرئيسي',
        'amount': t['amount'],
        'type': 'save',
        'category': 'ادخار',
        'date': t['date'],
        'note': 'ترحيل تلقائي',
        'source': 'manual',
      });
    }
    await d.insert('kv',
        {'k': 'intlCutover', 'v': '${DateTime.now().millisecondsSinceEpoch}'},
        conflictAlgorithm: ConflictAlgorithm.replace);
  } else {
    await d.insert('kv', {'k': 'intlCutover', 'v': '0'},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }
  await d.insert('kv', {'k': 'moneyModel', 'v': '2'},
      conflictAlgorithm: ConflictAlgorithm.replace);
  return true;
}

class AppDb {
  AppDb._();
  static final AppDb instance = AppDb._();

  Database? _db;

  /// Tests only: forget the open database so a fresh one is created.
  Future<void> resetForTest() async {
    try {
      await _db?.close();
    } catch (_) {}
    _db = null;
  }

  Future<Database> get db async {
    final existing = _db;
    if (existing != null) return existing;
    final dir = await getDatabasesPath();
    final path = p.join(dir, 'mizaniyati.db');
    _db = await openDatabase(
      path,
      version: 5,
      onUpgrade: (d, oldV, newV) async {
        if (oldV < 4) {
          // 'تحويلات' now means international transfers only; domestic
          // person-to-person transfers are expenses under 'دفع لأشخاص'.
          await d.execute(
              "UPDATE transactions SET category='دفع لأشخاص' WHERE category='تحويلات'");
          await d.execute(
              "UPDATE transactions SET category='تحويلات' WHERE category='تحويلات دولية'");
        }
        if (oldV < 2) {
          await d.execute(
              'CREATE TABLE IF NOT EXISTS kv(k TEXT PRIMARY KEY, v TEXT NOT NULL)');
        }
        if (oldV < 3) {
          await d.execute(
              'ALTER TABLE transactions ADD COLUMN goal_id TEXT');
          // Fold the old single balance adjustment into an adjustment
          // transaction so it shows in the list like any operation.
          final kv = await d.query('kv');
          final map = {
            for (final r in kv) r['k'] as String: r['v'] as String
          };
          final balAdj = double.tryParse(map['balAdj'] ?? '') ?? 0;
          if (balAdj.abs() >= 0.005) {
            await d.insert('transactions', {
              'title': 'تعديل الرصيد',
              'amount': balAdj,
              'type': 'adjustment',
              'category': 'تعديل الرصيد',
              'date': DateTime.now().millisecondsSinceEpoch,
              'note': '',
              'source': 'manual',
            });
          }
          await d.insert('kv', {'k': 'balAdj', 'v': '0'},
              conflictAlgorithm: ConflictAlgorithm.replace);
          // Existing goal savings become real transfers out of the
          // available balance, so "كل فلوسي" adds up.
          try {
            final goals = jsonDecode(map['goals'] ?? '[]');
            if (goals is List) {
              for (final g in goals) {
                if (g is! Map) continue;
                final saved = (g['saved'] as num?)?.toDouble() ?? 0;
                if (saved <= 0) continue;
                await d.insert('transactions', {
                  'title': 'تحويل لهدف: ${g['name'] ?? ''}',
                  'amount': -saved,
                  'type': 'goal',
                  'category': 'ادخار',
                  'date': DateTime.now().millisecondsSinceEpoch,
                  'note': '',
                  'source': 'manual',
                  'goal_id': (g['id'] ?? '').toString(),
                });
              }
            }
          } catch (_) {}
        }
        if (oldV < 5) {
          await renameLegacyCategories(d);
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
            sms_key TEXT UNIQUE,
            goal_id TEXT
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
