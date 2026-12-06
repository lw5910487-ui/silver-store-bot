import 'package:flutter/material.dart';

import '../db/database_helper.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../utils/whatsapp.dart';

/// تفاصيل الكشف: المراجعة، الاعتماد/الرفض، إرسال النسخ، إشعارات واتساب.
class SheetDetailScreen extends StatefulWidget {
  final int sheetId;
  const SheetDetailScreen({super.key, required this.sheetId});

  @override
  State<SheetDetailScreen> createState() => _SheetDetailScreenState();
}

class _SheetDetailScreenState extends State<SheetDetailScreen> {
  final _db = DatabaseHelper.instance;
  AttendanceSheet? _sheet;
  Department? _dep;
  Level? _level;
  List<Map<String, dynamic>> _rows = []; // student + status
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final sheet = await _db.getSheetById(widget.sheetId);
    if (sheet == null) {
      setState(() => _loading = false);
      return;
    }
    final deps = await _db.getDepartments();
    _dep = deps.firstWhere((d) => d.id == sheet.departmentId);
    final lvls = await _db.getLevels(sheet.departmentId);
    _level = lvls.firstWhere((l) => l.id == sheet.levelId);
    final records = await _db.getSheetRecords(sheet.id);
    final students =
        await _db.getStudents(sheet.levelId, includeInactive: true);
    _rows = [
      for (final st in students)
        if (records.containsKey(st.id))
          {'student': st, 'status': records[st.id]},
    ];
    _sheet = sheet;
    if (mounted) setState(() => _loading = false);
  }

  bool get _isAdmin => AppState.instance.isAdmin;
  bool get _pending => _sheet?.status == SheetStatus.pending;
  bool get _approved => _sheet?.status == SheetStatus.approved;

  Future<void> _adminChangeStatus(int studentId, String status) async {
    await _db.setRecord(_sheet!.id, studentId, status);
    await AppState.instance.logAction('تعديل حالة طالب في كشف',
        'الطالب رقم $studentId → $status (كشف ${_sheet!.date})');
    await _load();
  }

  Future<void> _approve() async {
    final admin = AppState.instance.currentUser!;
    await _db.updateSheetStatus(_sheet!.id, SheetStatus.approved,
        approvedBy: admin.name);
    await AppState.instance.logAction(
        'اعتماد كشف حضور', '${_dep!.name} / ${_level!.name} / ${_sheet!.date}');
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('✅ تم اعتماد الكشف نهائياً وحفظه في سجل الحضور')),
      );
    }
  }

  Future<void> _reject() async {
    final reasonCtrl = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('رفض الكشف'),
        content: TextField(
          controller: reasonCtrl,
          decoration:
              const InputDecoration(labelText: 'سبب الرفض (يظهر للمعلم)'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, reasonCtrl.text),
              child: const Text('رفض وإعادة')),
        ],
      ),
    );
    if (reason == null) return;
    await _db.updateSheetStatus(_sheet!.id, SheetStatus.rejected);
    await AppState.instance
        .logAction('رفض كشف حضور', '${_sheet!.date} – السبب: $reason');
    await _load();
  }

  Future<void> _sendWhatsApp(Map<String, dynamic> row, bool lateMsg) async {
    final st = row['student'] as Student;
    final template = await _db.getSetting(lateMsg ? 'msg_late' : 'msg_absent');
    final msg = WhatsAppHelper.fillTemplate(
      template ?? '',
      student: st.name,
      department: _dep!.name,
      level: _level!.name,
      day: _sheet!.dayName,
      date: _sheet!.date,
    );
    await WhatsAppHelper.sendMessage(st.parentPhone, msg);
  }

  Future<void> _showMessagePreview(Map<String, dynamic> row) async {
    final st = row['student'] as Student;
    final isLate = row['status'] == AttStatus.late;
    final template = await _db.getSetting(isLate ? 'msg_late' : 'msg_absent');
    final msg = WhatsAppHelper.fillTemplate(
      template ?? '',
      student: st.name,
      department: _dep!.name,
      level: _level!.name,
      day: _sheet!.dayName,
      date: _sheet!.date,
    );
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('مراجعة رسالة ولي أمر: ${st.name}'),
        content: SingleChildScrollView(child: Text(msg)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
          FilledButton.icon(
            icon: const Icon(Icons.send),
            label: const Text('فتح واتساب'),
            onPressed: () async {
              Navigator.pop(ctx);
              final opened = await WhatsAppHelper.sendMessage(st.parentPhone, msg);
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(opened
                      ? 'تم فتح واتساب، راجع الرسالة واضغط إرسال.'
                      : 'تعذر فتح واتساب. تأكد من رقم ولي الأمر بصيغة يمنية صحيحة.'),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sheet = _sheet;
    return Scaffold(
      appBar: AppBar(title: const Text('تفاصيل الكشف')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : sheet == null
              ? const Center(child: Text('الكشف غير موجود'))
              : Column(
                  children: [
                    Card(
                      margin: const EdgeInsets.all(12),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${_dep?.name ?? ''} – ${_level?.name ?? ''}',
                                style: const TextStyle(
                                    fontSize: 17, fontWeight: FontWeight.bold)),
                            Text('${sheet.dayName} – ${sheet.date}'),
                            Text('الحالة: ${SheetStatus.label(sheet.status)}'),
                            Text('سجّل التحضير: ${sheet.recordedBy ?? '—'}'),
                            if (sheet.approvedBy != null)
                              Text('اعتمدته: ${sheet.approvedBy}'),
                            if (_pending && _isAdmin)
                              Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: FilledButton.icon(
                                        onPressed: _approve,
                                        icon: const Icon(Icons.check_circle),
                                        label: const Text('اعتماد الكشف'),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        onPressed: _reject,
                                        icon: const Icon(Icons.cancel,
                                            color: Colors.red),
                                        label: const Text('رفض للتعديل',
                                            style:
                                                TextStyle(color: Colors.red)),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            if (_approved && _isAdmin)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Wrap(spacing: 8, children: [
                                  ActionChip(
                                    avatar: const Icon(Icons.send, size: 18),
                                    label: const Text('إرسال نسخة للأساتذة'),
                                    onPressed: () async {
                                      await AppState.instance.logAction(
                                          'إرسال نسخة من الكشف',
                                          'للأستاذة أروى والأستاذ عبدالله – ${sheet.date}');
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(const SnackBar(
                                              content: Text(
                                                  '✅ تم تسجيل إرسال النسخ للأساتذة')));
                                    },
                                  ),
                                  ActionChip(
                                    avatar: const Icon(Icons.send, size: 18),
                                    label: const Text('إرسال لإدارة المعهد'),
                                    onPressed: () async {
                                      await AppState.instance.logAction(
                                          'إرسال كشف لإدارة المعهد',
                                          sheet.date);
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(const SnackBar(
                                              content: Text(
                                                  '✅ تم تسجيل الإرسال لإدارة المعهد')));
                                    },
                                  ),
                                ]),
                              ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: _rows.length,
                        itemBuilder: (context, i) {
                          final row = _rows[i];
                          final st = row['student'] as Student;
                          final status = row['status'] as String;
                          final color = switch (status) {
                            AttStatus.present => Colors.green,
                            AttStatus.absent => Colors.red,
                            AttStatus.late => Colors.orange,
                            _ => Colors.grey,
                          };
                          final adminEditable = _isAdmin && !_approved;
                          return Card(
                            margin: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 3),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: color.withValues(alpha: 0.15),
                                child:
                                    Icon(Icons.circle, color: color, size: 14),
                              ),
                              title: Text(st.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600)),
                              subtitle: Text('ولي الأمر: ${st.parentPhone}'),
                              trailing: Wrap(spacing: 4, children: [
                                if (adminEditable)
                                  PopupMenuButton<String>(
                                    icon: const Icon(Icons.edit, size: 20),
                                    tooltip: 'تعديل الحالة (المدير)',
                                    onSelected: (v) =>
                                        _adminChangeStatus(st.id, v),
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(
                                          value: AttStatus.present,
                                          child: Text('🟢 حاضر')),
                                      PopupMenuItem(
                                          value: AttStatus.absent,
                                          child: Text('🔴 غائب')),
                                      PopupMenuItem(
                                          value: AttStatus.late,
                                          child: Text('🟠 متأخر')),
                                    ],
                                  ),
                                if (_approved &&
                                    (status == AttStatus.absent ||
                                        status == AttStatus.late))
                                  IconButton(
                                    tooltip: 'مراجعة وإرسال رسالة واتساب',
                                    icon: const Icon(Icons.chat,
                                        color: Colors.green),
                                    onPressed: () => _showMessagePreview(row),
                                  ),
                              ]),
                            ),
                          );
                        },
                      ),
                    ),
                    if (_approved && _isAdmin)
                      SafeArea(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: _sendAllWhatsApp,
                              icon: const Icon(Icons.chat),
                              label: const Text(
                                  '💬 تجهيز رسائل واتساب للغائبين والمتأخرين'),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }

  Future<void> _sendAllWhatsApp() async {
    int sent = 0;
    for (final row in _rows) {
      final status = row['status'] as String;
      if (status == AttStatus.absent || status == AttStatus.late) {
        await _sendWhatsApp(row, status == AttStatus.late);
        sent++;
      }
    }
    await AppState.instance
        .logAction('تجهيز رسائل واتساب جماعية', 'العدد: $sent');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('💬 تم تجهيز $sent رسالة واتساب للمراجعة والإرسال')),
      );
    }
  }
}
