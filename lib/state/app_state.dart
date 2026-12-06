import 'package:flutter/material.dart';

import '../db/database_helper.dart';
import '../models/models.dart';

/// حالة الجلسة الحالية: المستخدم المسجل دخوله والصلاحيات.
class AppState extends ChangeNotifier {
  AppUser? currentUser;
  bool isLightMode = false;

  void toggleThemeMode() {
    isLightMode = !isLightMode;
    notifyListeners();
  }

  static final AppState instance = AppState._internal();
  AppState._internal();

  final DatabaseHelper db = DatabaseHelper.instance;

  bool get isLoggedIn => currentUser != null;
  bool get isAdmin => currentUser?.isAdmin ?? false;

  Future<bool> login(String username, String password) async {
    final user = await db.login(username, password);
    if (user == null) return false;
    currentUser = user;
    await db.log(user.name, 'تسجيل دخول');
    notifyListeners();
    return true;
  }

  Future<void> logout() async {
    if (currentUser != null) {
      await db.log(currentUser!.name, 'تسجيل خروج');
    }
    currentUser = null;
    notifyListeners();
  }

  /// التحقق من صلاحية إدارية قبل تنفيذ أي عملية حساسة.
  bool requireAdmin() => isAdmin;

  /// تسجيل عملية في سجل العمليات.
  Future<void> logAction(String action, [String details = '']) async {
    await db.log(currentUser?.name ?? 'غير معروف', action, details);
  }
}

/// لوحات الألوان لكل حساب.
class AppThemes {
  static ThemeData royal() => _base(
        const Color(0xFF0B0B0F),
        const Color(0xFFD4AF37),
        const Color(0xFF1A1A22),
      );

  static ThemeData rose() => _base(
        const Color(0xFFFFF0F5),
        const Color(0xFFE8B4C8),
        const Color(0xFFD4AF37),
      );

  static ThemeData blue() => _base(
        const Color(0xFF0D2B52),
        const Color(0xFFC0C6CE),
        const Color(0xFFFFFFFF),
      );

  static ThemeData _base(Color primary, Color accent, Color third) {
    final isDark = primary.computeLuminance() < 0.3;
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: isDark ? Brightness.dark : Brightness.light,
      primary: accent,
      secondary: third,
      surface: isDark ? const Color(0xFF16161D) : Colors.white,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: primary,
      appBarTheme: AppBarTheme(
        backgroundColor: isDark ? primary : scheme.surface,
        foregroundColor: isDark ? accent : const Color(0xFF333333),
        centerTitle: true,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        color: isDark ? const Color(0xFF1C1C26) : Colors.white,
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: isDark ? Colors.black : Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: isDark ? const Color(0xFF23232E) : const Color(0xFFF7F7FA),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: ZoomPageTransitionsBuilder(),
      }),
    );
  }

  static ThemeData forUser(AppUser? u, {bool lightMode = false}) {
    if (!lightMode) {
      return switch (u?.themeKey) {
        'rose' => rose(),
        'blue' => blue(),
        _ => royal(),
      };
    }
    final accent = switch (u?.themeKey) {
      'rose' => const Color(0xFFE8B4C8),
      'blue' => const Color(0xFF2867A8),
      _ => const Color(0xFFB58B16),
    };
    return _base(const Color(0xFFF5F5F7), accent, const Color(0xFF333333));
  }
}
