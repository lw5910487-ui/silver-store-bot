import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models/models.dart';

/// قاعدة البيانات المحلية الدائمة (SQLite عبر sqflite).
class DatabaseHelper {
  DatabaseHelper._internal();
  static final DatabaseHelper instance = DatabaseHelper._internal();

  static Database? _db;
  static const String _dbName = 'student_affairs.db';

  Future<Database> get db async {
    _db ??= await _initDb();
    return _db!;
  }

  Future<Database> _initDb() async {
    final dir = await getDatabasesPath();
    final path = p.join(dir, _dbName);
    return openDatabase(
      path,
      version: 1,
      onCreate: _onCreate,
    );
  }

  Future<void> _onCreate(Database d, int version) async {
    await d.execute('''
      CREATE TABLE users(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        username TEXT NOT NULL UNIQUE,
        password TEXT NOT NULL,
        name TEXT NOT NULL,
        role TEXT NOT NULL,
        theme_key TEXT NOT NULL
      )
    ''');
    await d.execute('''
      CREATE TABLE departments(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL
      )
    ''');
    await d.execute('''
      CREATE TABLE levels(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        department_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        FOREIGN KEY(department_id) REFERENCES departments(id)
      )
    ''');
    await d.execute('''
      CREATE TABLE students(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        parent_phone TEXT NOT NULL,
        department_id INTEGER NOT NULL,
        level_id INTEGER NOT NULL,
        active INTEGER NOT NULL DEFAULT 1,
        FOREIGN KEY(department_id) REFERENCES departments(id),
        FOREIGN KEY(level_id) REFERENCES levels(id)
      )
    ''');
    await d.execute('''
      CREATE TABLE sheets(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        department_id INTEGER NOT NULL,
        level_id INTEGER NOT NULL,
        date TEXT NOT NULL,
        day_name TEXT NOT NULL,
        status TEXT NOT NULL,
        recorded_by TEXT,
        approved_by TEXT,
        created_at TEXT NOT NULL,
        UNIQUE(level_id, date),
        FOREIGN KEY(department_id) REFERENCES departments(id),
        FOREIGN KEY(level_id) REFERENCES levels(id)
      )
    ''');
    await d.execute('''
      CREATE TABLE records(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sheet_id INTEGER NOT NULL,
        student_id INTEGER NOT NULL,
        status TEXT NOT NULL,
        UNIQUE(sheet_id, student_id),
        FOREIGN KEY(sheet_id) REFERENCES sheets(id),
        FOREIGN KEY(student_id) REFERENCES students(id)
      )
    ''');
    await d.execute('''
      CREATE TABLE audit_log(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_name TEXT NOT NULL,
        action TEXT NOT NULL,
        details TEXT,
        created_at TEXT NOT NULL
      )
    ''');
    await d.execute('''
      CREATE TABLE settings(
        key TEXT PRIMARY KEY,
        value TEXT
      )
    ''');
    await _seed(d);
  }

  Future<void> _seed(Database d) async {
    // الحسابات الثلاثة
    await d.insert('users', {
      'username': 'admin',
      'password': '369',
      'name': 'المدير',
      'role': 'admin',
      'theme_key': 'royal',
    });
    await d.insert('users', {
      'username': 'arwa',
      'password': '879',
      'name': 'الأستاذة أروى',
      'role': 'teacher',
      'theme_key': 'rose',
    });
    await d.insert('users', {
      'username': 'abdullah',
      'password': '443',
      'name': 'الأستاذ عبدالله بابكيلي',
      'role': 'teacher',
      'theme_key': 'blue',
    });

    // الأقسام والمستويات
    const deps = [
      'قسم الكهرباء ⚡',
      'قسم الحاسوب 💻',
      'قسم الخياطة 🧵',
      'قسم اللحام 🔧'
    ];
    const lvls = ['المستوى الأول', 'المستوى الثاني', 'المستوى الثالث'];
    for (final dep in deps) {
      final depId = await d.insert('departments', {'name': dep});
      for (final lvl in lvls) {
        await d.insert('levels', {'department_id': depId, 'name': lvl});
      }
    }

    // قوالب رسائل واتساب (قابلة للتعديل من الإعدادات)
    await d.insert('settings', {
      'key': 'msg_absent',
      'value':
          'السلام عليكم ورحمة الله وبركاته.\n\nنود إشعاركم بأن ابنكم الطالب {student} قد تم تسجيله غائباً لهذا اليوم.\n\nالقسم: {department}\nالمستوى: {level}\nاليوم: {day}\nالتاريخ: {date}\n\nنرجو منكم متابعة حضور ابنكم والحرص على انتظامه في المعهد.\n\nإدارة المعهد المهني الصناعي – جول مسحة.'
    });
    await d.insert('settings', {
      'key': 'msg_late',
      'value':
          'السلام عليكم ورحمة الله وبركاته.\n\nنود إشعاركم بأن ابنكم الطالب {student} قد تم تسجيله متأخراً لهذا اليوم.\n\nالقسم: {department}\nالمستوى: {level}\nاليوم: {day}\nالتاريخ: {date}\n\nنرجو منكم الحرص على وصول ابنكم في الوقت المحدد.\n\nإدارة المعهد المهني الصناعي – جول مسحة.'
    });
  }

  // ---------- تسجيل العمليات ----------
  Future<void> log(String user, String action, [String details = '']) async {
    final d = await db;
    await d.insert('audit_log', {
      'user_name': user,
      'action': action,
      'details': details,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<List<Map<String, dynamic>>> getAuditLog() async {
    final d = await db;
    return d.query('audit_log', orderBy: 'id DESC', limit: 300);
  }

  // ---------- المستخدمون ----------
  Future<AppUser?> login(String username, String password) async {
    final d = await db;
    final loginName = username.trim();
    final loginPassword = password.trim();
    // يقبل اسم المستخدم الداخلي أو الاسم العربي الظاهر للمستخدم.
    // هذا يسمح بالدخول حتى عند كتابة "الأستاذة أروى" بدلاً من "arwa".
    final rows = await d.query(
      'users',
      where: '(username = ? COLLATE NOCASE OR name = ?) AND password = ?',
      whereArgs: [loginName, loginName, loginPassword],
    );
    if (rows.isEmpty) return null;
    return AppUser.fromMap(rows.first);
  }

  Future<List<AppUser>> getUsers() async {
    final d = await db;
    final rows = await d.query('users', orderBy: 'id');
    return rows.map(AppUser.fromMap).toList();
  }

  Future<int> updateUserPassword(int id, String newPassword) async {
    final d = await db;
    return d.update('users', {'password': newPassword},
        where: 'id = ?', whereArgs: [id]);
  }

  // ---------- الأقسام والمستويات ----------
  Future<List<Department>> getDepartments() async {
    final d = await db;
    final rows = await d.query('departments', orderBy: 'id');
    return rows.map(Department.fromMap).toList();
  }

  Future<List<Level>> getLevels(int departmentId) async {
    final d = await db;
    final rows = await d.query('levels',
        where: 'department_id = ?', whereArgs: [departmentId], orderBy: 'id');
    return rows.map(Level.fromMap).toList();
  }

  Future<int> addDepartment(String name) async {
    final d = await db;
    final id = await d.insert('departments', {'name': name});
    const lvls = ['المستوى الأول', 'المستوى الثاني', 'المستوى الثالث'];
    for (final l in lvls) {
      await d.insert('levels', {'department_id': id, 'name': l});
    }
    return id;
  }

  Future<int> addLevel(int departmentId, String name) =>
      db.then((d) => d.insert('levels', {
            'department_id': departmentId,
            'name': name,
          }));

  // ---------- الطلاب ----------
  Future<List<Student>> getStudents(int levelId,
      {bool includeInactive = false}) async {
    final d = await db;
    final rows = await d.query('students',
        where: includeInactive ? 'level_id = ?' : 'level_id = ? AND active = 1',
        whereArgs: [levelId],
        orderBy: 'name');
    return rows.map(Student.fromMap).toList();
  }

  Future<List<Student>> searchStudents(String query) async {
    final d = await db;
    final rows = await d.query('students',
        where: 'name LIKE ?', whereArgs: ['%$query%'], orderBy: 'name');
    return rows.map(Student.fromMap).toList();
  }

  Future<int> addStudent(Student s) async {
    final d = await db;
    return d.insert('students', {
      'name': s.name,
      'parent_phone': s.parentPhone,
      'department_id': s.departmentId,
      'level_id': s.levelId,
      'active': s.active,
    });
  }

  Future<int> updateStudent(Student s) async {
    final d = await db;
    return d.update(
        'students',
        {
          'name': s.name,
          'parent_phone': s.parentPhone,
          'department_id': s.departmentId,
          'level_id': s.levelId,
          'active': s.active,
        },
        where: 'id = ?',
        whereArgs: [s.id]);
  }

  /// أرشفة طالب منسحب: يُخفى من الكشوفات الجديدة ويبقى سجله.
  Future<int> withdrawStudent(int id) async {
    final d = await db;
    return d.update('students', {'active': 0},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<int> reactivateStudent(int id) async {
    final d = await db;
    return d.update('students', {'active': 1},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<int> countStudents({int? departmentId, bool activeOnly = true}) async {
    final d = await db;
    String where = activeOnly ? 'active = 1' : '1 = 1';
    final args = <dynamic>[];
    if (departmentId != null) {
      where += ' AND department_id = ?';
      args.add(departmentId);
    }
    final rows =
        await d.rawQuery('SELECT COUNT(*) c FROM students WHERE $where', args);
    return (rows.first['c'] as int?) ?? 0;
  }

  // ---------- كشوفات الحضور ----------
  /// يجلب كشف اليوم لمجموعة معينة أو ينشئه تلقائياً (مسودة).
  Future<AttendanceSheet> getOrCreateSheet({
    required int departmentId,
    required int levelId,
    required String date,
    required String dayName,
    required String recordedBy,
  }) async {
    final d = await db;
    final existing = await d.query('sheets',
        where: 'level_id = ? AND date = ?', whereArgs: [levelId, date]);
    if (existing.isNotEmpty) {
      return AttendanceSheet.fromMap(existing.first);
    }
    final id = await d.insert('sheets', {
      'department_id': departmentId,
      'level_id': levelId,
      'date': date,
      'day_name': dayName,
      'status': SheetStatus.draft,
      'recorded_by': recordedBy,
      'approved_by': null,
      'created_at': DateTime.now().toIso8601String(),
    });
    final rows = await d.query('sheets', where: 'id = ?', whereArgs: [id]);
    return AttendanceSheet.fromMap(rows.first);
  }

  Future<Map<int, String>> getSheetRecords(int sheetId) async {
    final d = await db;
    final rows =
        await d.query('records', where: 'sheet_id = ?', whereArgs: [sheetId]);
    return {
      for (final r in rows) r['student_id'] as int: r['status'] as String
    };
  }

  /// حفظ تلقائي لحالة طالب داخل الكشف (upsert).
  Future<void> setRecord(int sheetId, int studentId, String status) async {
    final d = await db;
    final existing = await d.query('records',
        where: 'sheet_id = ? AND student_id = ?',
        whereArgs: [sheetId, studentId]);
    if (existing.isEmpty) {
      await d.insert('records', {
        'sheet_id': sheetId,
        'student_id': studentId,
        'status': status,
      });
    } else {
      await d.update('records', {'status': status},
          where: 'id = ?', whereArgs: [existing.first['id']]);
    }
  }

  Future<void> updateSheetStatus(int sheetId, String status,
      {String? approvedBy}) async {
    final d = await db;
    await d.update(
        'sheets',
        {
          'status': status,
          if (approvedBy != null) 'approved_by': approvedBy,
        },
        where: 'id = ?',
        whereArgs: [sheetId]);
  }

  Future<List<AttendanceSheet>> getSheetsByStatus(String status) async {
    final d = await db;
    final rows = await d.query('sheets',
        where: 'status = ?',
        whereArgs: [status],
        orderBy: 'date DESC, id DESC');
    return rows.map(AttendanceSheet.fromMap).toList();
  }

  Future<List<AttendanceSheet>> getSheetsForLevel(int levelId,
      {String? month}) async {
    final d = await db;
    final rows = await d.query('sheets',
        where: month == null
            ? 'level_id = ? AND status = ?'
            : 'level_id = ? AND status = ? AND substr(date,1,7) = ?',
        whereArgs: month == null
            ? [levelId, SheetStatus.approved]
            : [levelId, SheetStatus.approved, month],
        orderBy: 'date');
    return rows.map(AttendanceSheet.fromMap).toList();
  }

  Future<AttendanceSheet?> getSheetById(int id) async {
    final d = await db;
    final rows = await d.query('sheets', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    return AttendanceSheet.fromMap(rows.first);
  }

  /// إحصاءات كشف واحد.
  Future<Map<String, int>> sheetStats(int sheetId) async {
    final d = await db;
    final rows = await d.rawQuery(
        'SELECT status, COUNT(*) c FROM records WHERE sheet_id = ? GROUP BY status',
        [sheetId]);
    final stats = <String, int>{
      AttStatus.present: 0,
      AttStatus.absent: 0,
      AttStatus.late: 0,
    };
    for (final r in rows) {
      stats[r['status'] as String] = (r['c'] as int?) ?? 0;
    }
    return stats;
  }

  /// سجل حضور طالب معين (لصفحة سجل الطالب).
  Future<List<Map<String, dynamic>>> studentHistory(int studentId) async {
    final d = await db;
    return d.rawQuery('''
      SELECT r.status, s.date, s.day_name
      FROM records r JOIN sheets s ON s.id = r.sheet_id
      WHERE r.student_id = ? AND s.status = 'approved'
      ORDER BY s.date DESC
    ''', [studentId]);
  }

  /// إحصاءات اليوم الحالي للوحة التحكم.
  Future<Map<String, int>> todayStats() async {
    final now = DateTime.now();
    final date =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT r.status, COUNT(*) c
      FROM records r JOIN sheets s ON s.id = r.sheet_id
      WHERE s.date = ? AND s.status = 'approved'
      GROUP BY r.status
    ''', [date]);
    final stats = <String, int>{
      AttStatus.present: 0,
      AttStatus.absent: 0,
      AttStatus.late: 0,
    };
    for (final r in rows) {
      stats[r['status'] as String] = (r['c'] as int?) ?? 0;
    }
    return stats;
  }

  // ---------- الإعدادات ----------
  Future<String?> getSetting(String key) async {
    final d = await db;
    final rows = await d.query('settings', where: 'key = ?', whereArgs: [key]);
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> setSetting(String key, String value) async {
    final d = await db;
    await d.insert('settings', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // ---------- النسخ الاحتياطي والاستعادة ----------
  Future<String> backup() async {
    final dbFile = p.join(await getDatabasesPath(), _dbName);
    final ext = await getExternalStorageDirectory() ??
        await getApplicationDocumentsDirectory();
    final backupDir = Directory(p.join(ext.path, 'backups'));
    if (!await backupDir.exists()) await backupDir.create(recursive: true);
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .replaceAll('.', '-');
    final target = p.join(backupDir.path, 'backup_$stamp.db');
    await File(dbFile).copy(target);
    return target;
  }

  Future<void> restore(String backupPath) async {
    final dbFile = p.join(await getDatabasesPath(), _dbName);
    // إغلاق القاعدة قبل الاستبدال
    await _db?.close();
    _db = null;
    await File(backupPath).copy(dbFile);
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
