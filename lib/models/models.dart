// نماذج البيانات الأساسية لتطبيق نظام شؤون الطلاب.

class AppUser {
  final int id;
  final String username;
  final String password;
  final String name;
  final String role; // admin | teacher
  final String themeKey; // royal | rose | blue

  const AppUser({
    required this.id,
    required this.username,
    required this.password,
    required this.name,
    required this.role,
    required this.themeKey,
  });

  bool get isAdmin => role == 'admin';

  factory AppUser.fromMap(Map<String, dynamic> m) => AppUser(
        id: m['id'] as int,
        username: m['username'] as String,
        password: m['password'] as String,
        name: m['name'] as String,
        role: m['role'] as String,
        themeKey: m['theme_key'] as String,
      );
}

class Department {
  final int id;
  final String name;
  const Department({required this.id, required this.name});

  factory Department.fromMap(Map<String, dynamic> m) =>
      Department(id: m['id'] as int, name: m['name'] as String);
}

class Level {
  final int id;
  final int departmentId;
  final String name;
  const Level(
      {required this.id, required this.departmentId, required this.name});

  factory Level.fromMap(Map<String, dynamic> m) => Level(
        id: m['id'] as int,
        departmentId: m['department_id'] as int,
        name: m['name'] as String,
      );
}

class Student {
  final int id;
  final String name;
  final String parentPhone;
  final int departmentId;
  final int levelId;
  final int active; // 1 نشط، 0 منسحب (مؤرشف)

  const Student({
    required this.id,
    required this.name,
    required this.parentPhone,
    required this.departmentId,
    required this.levelId,
    required this.active,
  });

  factory Student.fromMap(Map<String, dynamic> m) => Student(
        id: m['id'] as int,
        name: m['name'] as String,
        parentPhone: m['parent_phone'] as String,
        departmentId: m['department_id'] as int,
        levelId: m['level_id'] as int,
        active: m['active'] as int,
      );
}

/// حالات الحضور
class AttStatus {
  static const String present = 'present'; // حاضر
  static const String absent = 'absent'; // غائب
  static const String late = 'late'; // متأخر

  static String label(String s) => switch (s) {
        present => 'حاضر',
        absent => 'غائب',
        late => 'متأخر',
        _ => '—',
      };

  static String emoji(String s) => switch (s) {
        present => '🟢',
        absent => '🔴',
        late => '🟠',
        _ => '⚪',
      };
}

/// حالات الكشف
class SheetStatus {
  static const String draft = 'draft'; // مسودة
  static const String pending = 'pending'; // بانتظار اعتماد المدير
  static const String approved = 'approved'; // معتمد
  static const String rejected = 'rejected'; // مرفوض للتعديل

  static String label(String s) => switch (s) {
        draft => '📝 مسودة',
        pending => '🟠 بانتظار اعتماد المدير',
        approved => '✅ معتمد نهائياً',
        rejected => '🔴 مرفوض – يحتاج تعديلاً',
        _ => s,
      };
}

class AttendanceSheet {
  final int id;
  final int departmentId;
  final int levelId;
  final String date; // yyyy-MM-dd
  final String dayName;
  final String status;
  final String? recordedBy;
  final String? approvedBy;
  final String createdAt;

  const AttendanceSheet({
    required this.id,
    required this.departmentId,
    required this.levelId,
    required this.date,
    required this.dayName,
    required this.status,
    this.recordedBy,
    this.approvedBy,
    required this.createdAt,
  });

  factory AttendanceSheet.fromMap(Map<String, dynamic> m) => AttendanceSheet(
        id: m['id'] as int,
        departmentId: m['department_id'] as int,
        levelId: m['level_id'] as int,
        date: m['date'] as String,
        dayName: m['day_name'] as String,
        status: m['status'] as String,
        recordedBy: m['recorded_by'] as String?,
        approvedBy: m['approved_by'] as String?,
        createdAt: m['created_at'] as String,
      );
}

class AttendanceRecord {
  final int id;
  final int sheetId;
  final int studentId;
  final String status; // AttStatus

  const AttendanceRecord({
    required this.id,
    required this.sheetId,
    required this.studentId,
    required this.status,
  });

  factory AttendanceRecord.fromMap(Map<String, dynamic> m) => AttendanceRecord(
        id: m['id'] as int,
        sheetId: m['sheet_id'] as int,
        studentId: m['student_id'] as int,
        status: m['status'] as String,
      );
}
