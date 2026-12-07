import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/developer_screen.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // تهيئة بيانات التاريخ والوقت باللغة العربية قبل بناء الواجهة.
  // يمنع ظهور شاشة Flutter الحمراء عند فتح الصفحة الرئيسية بعد تسجيل الدخول.
  await initializeDateFormatting('ar');
  runApp(const StudentAffairsApp());
}

class StudentAffairsApp extends StatelessWidget {
  const StudentAffairsApp({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        return MaterialApp(
          title: 'نظام شؤون الطلاب – المعهد المهني الصناعي جول مسحة',
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: Stack(
              children: [
                Positioned.fill(child: child ?? const SizedBox.shrink()),
                if (state.isLoggedIn)
                  Positioned(
                    left: 14,
                    bottom: 86,
                    child: SafeArea(
                      child: Material(
                        color: Theme.of(context).colorScheme.surface,
                        elevation: 5,
                        borderRadius: BorderRadius.circular(28),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(28),
                          onTap: state.toggleThemeMode,
                          child: Padding(
                            padding: const EdgeInsets.all(11),
                            child: Icon(state.isLightMode ? Icons.dark_mode : Icons.light_mode, size: 21),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (state.isLoggedIn)
                  Positioned(
                    right: 14,
                    bottom: 86,
                    child: SafeArea(
                      child: Material(
                        color: Theme.of(context).colorScheme.surface,
                        elevation: 5,
                        shape: const CircleBorder(),
                        child: IconButton(
                          tooltip: 'المطور علي باناعمه',
                          icon: const Icon(Icons.workspace_premium),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const DeveloperScreen()),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          theme: AppThemes.forUser(state.currentUser, lightMode: state.isLightMode),
          home: state.isLoggedIn ? const HomeScreen() : const LoginScreen(),
        );
      },
    );
  }
}
