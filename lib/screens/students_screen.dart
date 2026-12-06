import 'package:flutter/material.dart';

import '../db/database_helper.dart';
import '../models/models.dart';
import '../state/app_state.dart';

/// إدارة الطلاب – للمدير فقط (تُفرض الصلاحية في الكود).
class StudentsScreen extends StatefulWidget {
  const StudentsScreen({super.key});

  @override
  State<StudentsScreen> createState() => _StudentsScreenState();
}

class _StudentsScreenState extends State<StudentsScreen> {
  final _db = DatabaseHelper.instance;
  List<Department> _departments = [];
  List<Level> _levels = [];
  Department? _selectedDep;
  Level? _selectedLevel;
  List<Student> _students = [];
  bool _showArchived = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    // حماية فعلية: غير المدير لا يصل لهذه الشاشة أصلاً
    if (!AppState.instance.requireAdmin()) {
      Navigator.pop(context);
      return;
    }
    _departments = await _db.getDepartments();
    if (_departments.isNotEmpty) {
      _selectedDep = _departments.first;
      await _loadLevels();
    }
  }

  Future<void> _loadLevels() async {
    _levels = await _db.getLevels(_selectedDep!.id);
    _selectedLevel = _levels.isNotEmpty ? _levels.first : null;
    await _loadStudents();
  }

  Future<void> _loadStudents() async {
    if (_selectedLevel == null) {
      setState(() {
        _students = [];
        _loading = false;
      });
      return;
    }
    _students = await _db.getStudents(_selectedLevel!.id,
        includeInactive: _showArchived);
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _showStudentForm([Student? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.parentPhone ?? '');
    // استخدم نفس كائنات المستويات الموجودة في عناصر القائمة؛
    // لأن تحميل القائمة مرتين ينشئ كائنات مختلفة ويؤدي إلى خطأ DropdownButton.
    Department dep = existing == null
        ? _selectedDep!
        : _departments.firstWhere((d) => d.id == existing.departmentId);
    final allLevels = await _db.getLevels(dep.id);
    final int? selectedLevelId = existing?.levelId ?? _selectedLevel?.id;
    final matchingLevels = selectedLevelId == null
        ? <Level>[]
        : allLevels.where((l) => l.id == selectedLevelId).toList();
    // استخدم رقم المستوى كقيمة للقائمة لتجنب تكرار قيم Level
    // إذا كانت قاعدة البيانات تحتوي على سجلات مستويات مكررة.
    int? lvlId = matchingLevels.isNotEmpty
        ? matchingLevels.first.id
        : (allLevels.isNotEmpty ? allLevels.first.id : null);
    List<Level> uniqueLevels() {
      final seen = <int>{};
      return allLevels.where((l) => seen.add(l.id)).toList();
    }

    if (!mounted) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(
              existing == null ? 'إضافة طالب جديد' : 'تعديل بيانات الطالب'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'اسم الطالب'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'رقم ولي الأمر'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<Department>(
                value: dep,
                decoration: const InputDecoration(labelText: 'القسم'),
                items: [
                  for (final d in _departments)
                    DropdownMenuItem(value: d, child: Text(d.name)),
                ],
                onChanged: (v) async {
                  if (v == null) return;
                  dep = v;
                  final ls = await _db.getLevels(v.id);
                  setD(() {
                    allLevels
                      ..clear()
                      ..addAll(ls);
                    final seen = <int>{};
                    final unique = ls.where((l) => seen.add(l.id)).toList();
                    lvlId = unique.isNotEmpty ? unique.first.id : null;
                  });
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                value: lvlId,
                decoration: const InputDecoration(labelText: 'المستوى'),
                items: [
                  for (final l in uniqueLevels())
                    DropdownMenuItem(value: l.id, child: Text(l.name)),
                ],
                onChanged: (v) => setD(() => lvlId = v),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء')),
            FilledButton(
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty ||
                    phoneCtrl.text.trim().isEmpty ||
                    lvlId == null) {
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );

    if (saved != true || lvlId == null) return;
    final st = Student(
      id: existing?.id ?? 0,
      name: nameCtrl.text.trim(),
      parentPhone: phoneCtrl.text.trim(),
      departmentId: dep.id,
      levelId: lvlId!,
      active: existing?.active ?? 1,
    );
    if (existing == null) {
      await _db.addStudent(st);
      await AppState.instance.logAction('إضافة طالب', st.name);
    } else {
      await _db.updateStudent(st);
      await AppState.instance.logAction('تعديل بيانات طالب', st.name);
    }
    await _loadStudents();
  }

  Future<void> _withdraw(Student st) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('أرشفة الطالب ${st.name}؟'),
        content: const Text(
            'سيتم إخفاؤه من كشوفات الحضور الجديدة مع الاحتفاظ بجميع سجلاته وتقاريره السابقة.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('أرشفة')),
        ],
      ),
    );
    if (ok == true) {
      await _db.withdrawStudent(st.id);
      await AppState.instance.logAction('أرشفة طالب منسحب', st.name);
      await _loadStudents();
    }
  }

  Future<void> _showHistory(Student st) async {
    final history = await _db.studentHistory(st.id);
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text('سجل حضور: ${st.name}',
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ),
          if (history.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('لا يوجد سجل معتمد بعد'),
            ),
          for (final h in history)
            ListTile(
              leading: Icon(
                switch (h['status']) {
                  AttStatus.present => Icons.check_circle,
                  AttStatus.absent => Icons.cancel,
                  _ => Icons.watch_later,
                },
                color: switch (h['status']) {
                  AttStatus.present => Colors.green,
                  AttStatus.absent => Colors.red,
                  _ => Colors.orange,
                },
              ),
              title: Text('${h['day_name']} – ${h['date']}'),
              trailing: Text(AttStatus.label(h['status'] as String)),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('إدارة الطلاب'),
        actions: [
          Row(children: [
            const Text('الأرشيف'),
            Switch(
              value: _showArchived,
              onChanged: (v) {
                setState(() {
                  _showArchived = v;
                  _loading = true;
                });
                _loadStudents();
              },
            ),
          ]),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showStudentForm(),
        icon: const Icon(Icons.person_add),
        label: const Text('إضافة طالب'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<Department>(
                    value: _selectedDep,
                    decoration: const InputDecoration(labelText: 'القسم'),
                    items: [
                      for (final d in _departments)
                        DropdownMenuItem(value: d, child: Text(d.name)),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() {
                        _selectedDep = v;
                        _loading = true;
                      });
                      _loadLevels();
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _selectedLevel?.id,
                    decoration: const InputDecoration(labelText: 'المستوى'),
                    items: [
                      for (final l in _levels.toSet().toList())
                        DropdownMenuItem(value: l.id, child: Text(l.name)),
                    ],
                    onChanged: (id) {
                      if (id == null) return;
                      setState(() {
                        _selectedLevel = _levels.firstWhere((l) => l.id == id);
                        _loading = true;
                      });
                      _loadStudents();
                    },
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _students.isEmpty
                    ? const Center(child: Text('لا يوجد طلاب'))
                    : ListView.builder(
                        itemCount: _students.length,
                        itemBuilder: (context, i) {
                          final st = _students[i];
                          final archived = st.active == 0;
                          return Card(
                            margin: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 3),
                            color: archived ? Colors.grey.shade300 : null,
                            child: ListTile(
                              leading: CircleAvatar(
                                child: Text('${i + 1}'),
                              ),
                              title: Text(st.name,
                                  style: TextStyle(
                                      decoration: archived
                                          ? TextDecoration.lineThrough
                                          : null)),
                              subtitle: Text('ولي الأمر: ${st.parentPhone}'),
                              trailing: PopupMenuButton<String>(
                                onSelected: (v) async {
                                  switch (v) {
                                    case 'edit':
                                      await _showStudentForm(st);
                                    case 'history':
                                      await _showHistory(st);
                                    case 'withdraw':
                                      if (!archived) await _withdraw(st);
                                    case 'restore':
                                      if (archived) {
                                        await _db.reactivateStudent(st.id);
                                        await _loadStudents();
                                      }
                                  }
                                },
                                itemBuilder: (_) => [
                                  const PopupMenuItem(
                                      value: 'edit',
                                      child: Text('✏️ تعديل / نقل')),
                                  const PopupMenuItem(
                                      value: 'history',
                                      child: Text('📜 سجل الحضور')),
                                  if (!archived)
                                    const PopupMenuItem(
                                        value: 'withdraw',
                                        child: Text('🗃️ أرشفة (انسحاب)')),
                                  if (archived)
                                    const PopupMenuItem(
                                        value: 'restore',
                                        child: Text('↩️ إعادة تفعيل')),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
