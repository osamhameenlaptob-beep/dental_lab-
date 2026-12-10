import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('dental_lab_pro.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);
    return await openDatabase(path, version: 1, onCreate: _createDB);
  }

  Future _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE years (
        year INTEGER PRIMARY KEY,
        is_current INTEGER
      )
    ''');

    await db.execute('''
      CREATE TABLE doctors (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT,
        currency TEXT NOT NULL,
        year INTEGER NOT NULL,
        opening_balance REAL DEFAULT 0.0
      )
    ''');

    await db.execute('''
      CREATE TABLE pieces (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        doctor_id INTEGER NOT NULL,
        patient_name TEXT NOT NULL,
        piece_type TEXT,
        price REAL NOT NULL,
        received_date TEXT NOT NULL,
        due_date TEXT,
        delivered_date TEXT,
        status TEXT NOT NULL,
        notes TEXT,
        image_path TEXT,
        year INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE payments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        doctor_id INTEGER NOT NULL,
        amount REAL NOT NULL,
        payment_date TEXT NOT NULL,
        notes TEXT,
        year INTEGER NOT NULL
      )
    ''');

    int currentYear = DateTime.now().year;
    await db.insert('years', {'year': currentYear, 'is_current': 1});
  }

  // إدارة السنوات والأرشفة
  Future<List<int>> getAllYears() async {
    final db = await instance.database;
    final res = await db.query('years', orderBy: 'year DESC');
    if (res.isEmpty) {
      int y = DateTime.now().year;
      await db.insert('years', {'year': y, 'is_current': 1});
      return [y];
    }
    return res.map((e) => e['year'] as int).toList();
  }

  Future<int> getCurrentYear() async {
    final db = await instance.database;
    final res = await db.query('years', where: 'is_current = 1');
    if (res.isNotEmpty) return res.first['year'] as int;
    return DateTime.now().year;
  }

  Future<void> startNewYear(
      int oldYear, int newYear, bool carryOverBalances) async {
    final db = await instance.database;
    await db.update('years', {'is_current': 0});
    final existing =
        await db.query('years', where: 'year = ?', whereArgs: [newYear]);
    if (existing.isEmpty) {
      await db.insert('years', {'year': newYear, 'is_current': 1});
    } else {
      await db.update('years', {'is_current': 1},
          where: 'year = ?', whereArgs: [newYear]);
    }

    final oldDoctors =
        await db.query('doctors', where: 'year = ?', whereArgs: [oldYear]);
    for (var doc in oldDoctors) {
      int oldDocId = doc['id'] as int;
      double balance = 0.0;
      if (carryOverBalances) {
        final summary = await getDoctorFinancialSummary(oldDocId, oldYear);
        balance = summary['remaining'] ?? 0.0;
      }
      await db.insert('doctors', {
        'name': doc['name'],
        'phone': doc['phone'],
        'currency': doc['currency'],
        'year': newYear,
        'opening_balance': balance > 0 ? balance : 0.0,
      });
    }
  }

  // إدارة الأطباء
  Future<int> insertDoctor(Map<String, dynamic> row) async {
    final db = await instance.database;
    return await db.insert('doctors', row);
  }

  Future<List<Map<String, dynamic>>> getDoctorsByYear(int year) async {
    final db = await instance.database;
    return await db.query('doctors',
        where: 'year = ?', whereArgs: [year], orderBy: 'id DESC');
  }

  Future<Map<String, dynamic>> getDoctorFinancialSummary(
      int doctorId, int year) async {
    final db = await instance.database;
    final docRes =
        await db.query('doctors', where: 'id = ?', whereArgs: [doctorId]);
    double opening = docRes.isNotEmpty
        ? (docRes.first['opening_balance'] as num).toDouble()
        : 0.0;

    final piecesRes = await db.rawQuery(
        'SELECT SUM(price) as total FROM pieces WHERE doctor_id = ? AND year = ?',
        [doctorId, year]);
    double totalPieces = (piecesRes.first['total'] as num?)?.toDouble() ?? 0.0;

    final payRes = await db.rawQuery(
        'SELECT SUM(amount) as total FROM payments WHERE doctor_id = ? AND year = ?',
        [doctorId, year]);
    double totalPaid = (payRes.first['total'] as num?)?.toDouble() ?? 0.0;

    final pendingPiecesRes = await db.rawQuery(
        "SELECT COUNT(*) as cnt FROM pieces WHERE doctor_id = ? AND year = ? AND status = 'pending'",
        [doctorId, year]);
    int pendingCount = (pendingPiecesRes.first['cnt'] as int?) ?? 0;

    double totalDue = opening + totalPieces;
    double remaining = totalDue - totalPaid;

    return {
      'opening': opening,
      'totalPieces': totalPieces,
      'totalDue': totalDue,
      'totalPaid': totalPaid,
      'remaining': remaining,
      'pendingCount': pendingCount,
    };
  }

  // إدارة القطع
  Future<int> insertPiece(Map<String, dynamic> row) async {
    final db = await instance.database;
    return await db.insert('pieces', row);
  }

  Future<List<Map<String, dynamic>>> getPiecesByDoctor(
      int doctorId, int year, String status) async {
    final db = await instance.database;
    return await db.query(
      'pieces',
      where: 'doctor_id = ? AND year = ? AND status = ?',
      whereArgs: [doctorId, year, status],
      orderBy: 'id DESC',
    );
  }

  Future<List<Map<String, dynamic>>> getAllPiecesByDoctor(
      int doctorId, int year) async {
    final db = await instance.database;
    return await db.query(
      'pieces',
      where: 'doctor_id = ? AND year = ?',
      whereArgs: [doctorId, year],
      orderBy: 'id ASC',
    );
  }

  Future<void> markPieceDelivered(int pieceId, String deliveredDate) async {
    final db = await instance.database;
    await db.update(
      'pieces',
      {'status': 'delivered', 'delivered_date': deliveredDate},
      where: 'id = ?',
      whereArgs: [pieceId],
    );
  }

  Future<void> returnPieceForAdjustment(int pieceId) async {
    final db = await instance.database;
    await db.update(
      'pieces',
      {'status': 'pending', 'delivered_date': null},
      where: 'id = ?',
      whereArgs: [pieceId],
    );
  }

  Future<void> deletePiece(int pieceId) async {
    final db = await instance.database;
    await db.delete('pieces', where: 'id = ?', whereArgs: [pieceId]);
  }

  // إدارة الدفعات
  Future<int> insertPayment(Map<String, dynamic> row) async {
    final db = await instance.database;
    return await db.insert('payments', row);
  }

  Future<List<Map<String, dynamic>>> getPaymentsByDoctor(
      int doctorId, int year) async {
    final db = await instance.database;
    return await db.query(
      'payments',
      where: 'doctor_id = ? AND year = ?',
      whereArgs: [doctorId, year],
      orderBy: 'id DESC',
    );
  }

  Future<void> deletePayment(int paymentId) async {
    final db = await instance.database;
    await db.delete('payments', where: 'id = ?', whereArgs: [paymentId]);
  }

  // إحصائيات الشاشة الرئيسية والبحث
  Future<Map<String, dynamic>> getDashboardStats(int year) async {
    final db = await instance.database;
    final doctors = await getDoctorsByYear(year);
    Map<String, double> totalsByCurrency = {};
    int totalPendingPieces = 0;

    for (var doc in doctors) {
      int docId = doc['id'] as int;
      String curr = doc['currency'] as String;
      final summary = await getDoctorFinancialSummary(docId, year);
      double rem = summary['remaining'] ?? 0.0;
      if (rem > 0) {
        totalsByCurrency[curr] = (totalsByCurrency[curr] ?? 0.0) + rem;
      }
      totalPendingPieces += (summary['pendingCount'] as int? ?? 0);
    }

    final urgentPieces = await db.rawQuery('''
      SELECT pieces.*, doctors.name as doctor_name 
      FROM pieces 
      JOIN doctors ON pieces.doctor_id = doctors.id 
      WHERE pieces.year = ? AND pieces.status = 'pending' AND pieces.due_date IS NOT NULL AND pieces.due_date != ''
      ORDER BY pieces.due_date ASC
    ''', [year]);

    return {
      'totalsByCurrency': totalsByCurrency,
      'totalPendingPieces': totalPendingPieces,
      'urgentPieces': urgentPieces,
    };
  }

  Future<List<Map<String, dynamic>>> searchPatients(
      String query, int year) async {
    final db = await instance.database;
    return await db.rawQuery('''
      SELECT pieces.*, doctors.name as doctor_name, doctors.id as doc_id, doctors.currency as currency
      FROM pieces
      JOIN doctors ON pieces.doctor_id = doctors.id
      WHERE pieces.year = ? AND pieces.patient_name LIKE ?
      ORDER BY pieces.id DESC
    ''', [year, '%$query%']);
  }

  // النسخ الاحتياطي والاستعادة
  Future<String> exportBackupToJson() async {
    final db = await instance.database;
    final years = await db.query('years');
    final doctors = await db.query('doctors');
    final pieces = await db.query('pieces');
    final payments = await db.query('payments');

    Map<String, dynamic> backupData = {
      'years': years,
      'doctors': doctors,
      'pieces': pieces,
      'payments': payments,
    };

    final dir = await getTemporaryDirectory();
    final file = File(
        '${dir.path}/dental_lab_backup_${DateTime.now().millisecondsSinceEpoch}.json');
    await file.writeAsString(jsonEncode(backupData));
    return file.path;
  }

  Future<void> importBackupFromJson(String jsonString) async {
    final db = await instance.database;
    Map<String, dynamic> data = jsonDecode(jsonString);

    await db.transaction((txn) async {
      await txn.delete('payments');
      await txn.delete('pieces');
      await txn.delete('doctors');
      await txn.delete('years');

      for (var row in (data['years'] as List)) {
        await txn.insert('years', Map<String, dynamic>.from(row));
      }
      for (var row in (data['doctors'] as List)) {
        await txn.insert('doctors', Map<String, dynamic>.from(row));
      }
      for (var row in (data['pieces'] as List)) {
        await txn.insert('pieces', Map<String, dynamic>.from(row));
      }
      for (var row in (data['payments'] as List)) {
        await txn.insert('payments', Map<String, dynamic>.from(row));
      }
    });
  }
}
