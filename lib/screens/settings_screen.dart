import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/models.dart';
import '../state/app_state.dart';

/// إعدادات المدير: قوالب واتساب، المستخدمون، الأقسام، النسخ الاحتياطي والاستعادة، سجل العمليات.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _db = AppState.instance.db;
  final _absentCtrl = TextEditingController();
  final _lateCtrl = TextEditingController();
  List<AppUser> _users = [];
  List<Department> _departments = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _absentCtrl.text = await _db.getSetting('msg_absent') ?? '';
    _lateCtrl.text = await _db.getSetting('msg_late') ?? '';
    _users = await _db.getUsers();
    _departments = await _db.getDepartments();
    if (mounted) setState(() {});
  }

  Future<void> _saveTemplates() async {
    await _db.setSetting('msg_absent', _absentCtrl.text);
    await _db.setSetting('msg_late', _lateCtrl.text);
    await AppState.instance.logAction('تعديل قوالب واتساب');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('✅ تم حفظ قوالب الرسائل')));
    }
  }

  Future<void> _backup() async {
    try {
      final path = await _db.backup();
      await AppState.instance.logAction('نسخ احتياطي', path);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('💾 تم إنشاء نسخة احتياطية:\n$path')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('فشل النسخ: $e')));
      }
    }
  }

  Future<void> _restore() async {
    final pageContext = context;
    final picked = await FilePicker.platform.pickFiles(type: FileType.any);
    final filePath = picked?.files.single.path;
    if (filePath == null) return;
    if (!pageContext.mounted) return;
    final ok = await showDialog<bool>(
      context: pageContext,
      builder: (ctx) => AlertDialog(
        title: const Text('استعادة النسخة الاحتياطية؟'),
        content: const Text(
            'سيتم استبدال جميع البيانات الحالية ببيانات النسخة الاحتياطية. لا يمكن التراجع.'),
        actions: [
          TextButton(
              onPressed: () {
                if (ctx.mounted) Navigator.pop(ctx, false);
              },
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () {
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('استعادة')),
        ],
      ),
    );
    if (ok != true) return;
    await _db.restore(filePath);
    await AppState.instance.logAction('استعادة نسخة احتياطية', filePath);
    if (!pageContext.mounted) return;
    ScaffoldMessenger.of(pageContext).showSnackBar(
      const SnackBar(
          content: Text('✅ تمت الاستعادة، أعد تشغيل التطبيق لتحميل البيانات')),
    );
  }

  Future<void> _changePassword(AppUser u) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('تغيير كلمة مرور ${u.name}'),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة'),
        ),
        actions: [
          TextButton(
              onPressed: () {
                if (ctx.mounted) Navigator.pop(ctx, false);
              },
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () {
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('حفظ')),
        ],
      ),
    );
    if (ok == true && ctrl.text.isNotEmpty) {
      await _db.updateUserPassword(u.id, ctrl.text);
      await AppState.instance.logAction('تغيير كلمة مرور', u.name);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('✅ تم تغيير كلمة المرور')));
      }
    }
  }

  Future<void> _addDepartment() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إضافة قسم جديد'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
              labelText: 'اسم القسم (سيُنشأ بثلاثة مستويات تلقائياً)'),
        ),
        actions: [
          TextButton(
              onPressed: () {
                if (ctx.mounted) Navigator.pop(ctx, false);
              },
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () {
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('إضافة')),
        ],
      ),
    );
    if (ok == true && ctrl.text.trim().isNotEmpty) {
      await _db.addDepartment(ctrl.text.trim());
      await AppState.instance.logAction('إضافة قسم', ctrl.text.trim());
      await _load();
    }
  }

  Future<void> _showAuditLog() async {
    final rows = await _db.getAuditLog();
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('سجل العمليات',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ),
          for (final r in rows)
            ListTile(
              dense: true,
              leading: const Icon(Icons.history, size: 18),
              title: Text('${r['user_name']} – ${r['action']}'),
              subtitle: Text('${r['details'] ?? ''}\n${r['created_at']}'),
              isThreeLine: true,
            ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _absentCtrl.dispose();
    _lateCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('💬 قوالب رسائل واتساب',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          TextField(
            controller: _absentCtrl,
            maxLines: 8,
            decoration: const InputDecoration(
              labelText: 'رسالة الغياب',
              helperText:
                  'المتغيرات: {student} {department} {level} {day} {date}',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _lateCtrl,
            maxLines: 8,
            decoration: const InputDecoration(labelText: 'رسالة التأخير'),
          ),
          const SizedBox(height: 10),
          ElevatedButton.icon(
            onPressed: _saveTemplates,
            icon: const Icon(Icons.save),
            label: const Text('حفظ القوالب'),
          ),
          const Divider(height: 32),
          const Text('👥 حسابات المستخدمين',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          for (final u in _users)
            Card(
              child: ListTile(
                leading:
                    Icon(u.isAdmin ? Icons.admin_panel_settings : Icons.person),
                title: Text(u.name),
                subtitle: Text(
                    'المستخدم: ${u.username} | ${u.isAdmin ? 'مدير (كل الصلاحيات)' : 'معلم (تحضير فقط)'}'),
                trailing: IconButton(
                  icon: const Icon(Icons.lock_reset),
                  tooltip: 'تغيير كلمة المرور',
                  onPressed: () => _changePassword(u),
                ),
              ),
            ),
          const Divider(height: 32),
          const Text('🏫 الأقسام',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          Wrap(
            spacing: 8,
            children: [
              for (final d in _departments) Chip(label: Text(d.name)),
              ActionChip(
                avatar: const Icon(Icons.add, size: 18),
                label: const Text('إضافة قسم'),
                onPressed: _addDepartment,
              ),
            ],
          ),
          const Divider(height: 32),
          const Text('💾 النسخ الاحتياطي والاستعادة',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _backup,
                icon: const Icon(Icons.backup),
                label: const Text('نسخ احتياطي'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _restore,
                icon: const Icon(Icons.restore),
                label: const Text('استعادة'),
              ),
            ),
          ]),
          const Divider(height: 32),
          OutlinedButton.icon(
            onPressed: _showAuditLog,
            icon: const Icon(Icons.receipt_long),
            label: const Text('📜 سجل العمليات'),
          ),
        ],
      ),
    );
  }
}
