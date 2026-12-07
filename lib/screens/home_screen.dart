import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import 'departments_screen.dart';
import 'login_screen.dart';
import 'pending_approvals_screen.dart';
import 'reports_screen.dart';
import 'settings_screen.dart';
import 'students_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Map<String, int> _today = {};
  int _totalStudents = 0;
  int _pendingCount = 0;
  Map<int, int> _perDept = {};

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    final db = AppState.instance.db;
    final today = await db.todayStats();
    final total = await db.countStudents();
    final pending = (await db.getSheetsByStatus(SheetStatus.pending)).length;
    final perDept = <int, int>{};
    for (final dep in await db.getDepartments()) {
      perDept[dep.id] = await db.countStudents(departmentId: dep.id);
    }
    if (!mounted) return;
    setState(() {
      _today = today;
      _totalStudents = total;
      _pendingCount = pending;
      _perDept = perDept;
    });
  }

  Future<void> _logout() async {
    await AppState.instance.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    final user = state.currentUser!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;
    final now = DateFormat('EEEE، d MMMM y', 'ar').format(DateTime.now());

    return Scaffold(
      appBar: AppBar(
        title: const Text('🏛️ نظام شؤون الطلاب'),
        actions: [
          IconButton(
            tooltip: 'تسجيل الخروج',
            icon: const Icon(Icons.logout),
            onPressed: _logout,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadStats,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('أهلاً بك، ${user.name} ${user.isAdmin ? '👑' : (user.username == 'arwa' ? '🌹' : '🎓')}',
                        style: const TextStyle(
                            fontSize: 22, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(now,
                        style: TextStyle(
                            color: Colors.grey.shade600, fontSize: 13)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(children: [
              _statCard('إجمالي الطلاب', '$_totalStudents', Icons.groups,
                  accent, isDark),
              _statCard('الحاضرون اليوم', '${_today[AttStatus.present] ?? 0}',
                  Icons.check_circle, Colors.green, isDark),
            ]),
            Row(children: [
              _statCard('الغائبون اليوم', '${_today[AttStatus.absent] ?? 0}',
                  Icons.cancel, Colors.red, isDark),
              _statCard('المتأخرون اليوم', '${_today[AttStatus.late] ?? 0}',
                  Icons.watch_later, Colors.orange, isDark),
            ]),
            if (user.isAdmin) ...[
              const SizedBox(height: 8),
              Card(
                color: _pendingCount > 0 ? Colors.orange.shade50 : null,
                child: ListTile(
                  leading: Badge(
                    isLabelVisible: _pendingCount > 0,
                    label: Text('$_pendingCount'),
                    child: const Icon(Icons.pending_actions, size: 32),
                  ),
                  title: const Text('كشوفات بانتظار الاعتماد'),
                  subtitle: Text(_pendingCount > 0
                      ? 'لديك $_pendingCount كشفاً بانتظار المراجعة'
                      : 'لا توجد كشوفات معلقة'),
                  trailing: const Icon(Icons.arrow_forward_ios),
                  onTap: () async {
                    await Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const PendingApprovalsScreen()));
                    _loadStats();
                  },
                ),
              ),
            ],
            const SizedBox(height: 12),
            _menuCard(
              icon: Icons.fact_check,
              title: 'كشوفات الحضور والغياب',
              subtitle: 'فتح الأقسام وتسجيل الحضور',
              color: Colors.green,
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const DepartmentsScreen())),
            ),
            if (user.isAdmin)
              _menuCard(
                icon: Icons.school,
                title: 'إدارة الطلاب',
                subtitle: 'إضافة وحذف وتعديل ونقل الطلاب',
                color: Colors.indigo,
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const StudentsScreen())),
              ),
            _menuCard(
              icon: Icons.bar_chart,
              title: 'التقارير الشهرية PDF',
              subtitle: 'تقارير الحضور الشهرية لكل طالب وقسم',
              color: Colors.deepPurple,
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const ReportsScreen())),
            ),
            if (user.isAdmin) ...[
              _menuCard(
                icon: Icons.people,
                title: 'إحصاءات الأقسام',
                subtitle: 'عدد الطلاب في كل قسم',
                color: Colors.teal,
                onTap: () => _showDepartmentsStats(context),
              ),
              _menuCard(
                icon: Icons.settings,
                title: 'الإعدادات والنسخ الاحتياطي',
                subtitle: 'قوالب واتساب، المستخدمون، النسخ والاستعادة',
                color: Colors.brown,
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const SettingsScreen())),
              ),
            ],
            const SizedBox(height: 20),
            Center(
              child: Column(
                children: [
                  Text(
                    'المعهد المهني الصناعي – جول مسحة',
                    style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'مطور التطبيق: علي باناعمه',
                    style: TextStyle(
                      color: Colors.amber.shade700,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statCard(
      String title, String value, IconData icon, Color color, bool isDark) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          child: Column(children: [
            Icon(icon, color: color, size: 30),
            const SizedBox(height: 6),
            Text(value,
                style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87)),
            Text(title, style: const TextStyle(fontSize: 12)),
          ]),
        ),
      ),
    );
  }

  Widget _menuCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 5),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.15),
          child: Icon(icon, color: color),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
        onTap: onTap,
      ),
    );
  }

  Future<void> _showDepartmentsStats(BuildContext context) async {
    final db = AppState.instance.db;
    final deps = await db.getDepartments();
    if (!context.mounted) return;
    showModalBottomSheet(
      context: context,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('عدد الطلاب في كل قسم',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ),
          for (final dep in deps)
            ListTile(
              title: Text(dep.name),
              trailing: Text('${_perDept[dep.id] ?? 0} طالب',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16)),
            ),
        ],
      ),
    );
  }
}
