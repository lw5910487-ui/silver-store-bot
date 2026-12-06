import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../db/database_helper.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import 'sheet_detail_screen.dart';

/// شاشة كشف الحضور اليومي.
///
/// التحضير باللمس: لمسة واحدة = غائب 🔴، لمستان = متأخر 🟠، ثلاث لمسات = حاضر 🟢.
/// الحفظ تلقائي مع كل تغيير حتى لا تضيع البيانات عند الخروج.
class AttendanceScreen extends StatefulWidget {
  final Department department;
  final Level level;

  const AttendanceScreen({
    super.key,
    required this.department,
    required this.level,
  });

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  final _db = DatabaseHelper.instance;
  late final String _date;
  late final String _dayName;

  AttendanceSheet? _sheet;
  List<Student> _students = [];
  final Map<int, String> _records = {};
  bool _loading = true;
  bool _editable = true;
  String _statusMessage = '';

  // عدّاد اللمسات المتتابعة
  int _tapCount = 0;
  Timer? _tapTimer;
  int? _tappingStudent;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _date = DateFormat('yyyy-MM-dd').format(now);
    _dayName = DateFormat('EEEE', 'ar').format(now);
    _initSheet();
  }

  @override
  void dispose() {
    _tapTimer?.cancel();
    super.dispose();
  }

  Future<void> _initSheet() async {
    final user = AppState.instance.currentUser!;
    final sheet = await _db.getOrCreateSheet(
      departmentId: widget.department.id,
      levelId: widget.level.id,
      date: _date,
      dayName: _dayName,
      recordedBy: user.name,
    );
    _students = await _db.getStudents(widget.level.id);
    _records.addAll(await _db.getSheetRecords(sheet.id));
    // الطلاب الجدد يُسجَّلون افتراضياً حاضرين في المسودة فقط
    if (sheet.status == SheetStatus.draft) {
      for (final st in _students) {
        _records.putIfAbsent(st.id, () => AttStatus.present);
      }
    }
    _applyState(sheet);
    setState(() => _loading = false);
  }

  void _applyState(AttendanceSheet sheet) {
    _sheet = sheet;
    _editable = sheet.status == SheetStatus.draft ||
        sheet.status == SheetStatus.rejected;
    if (!_editable) {
      _statusMessage =
          'هذا الكشف ${SheetStatus.label(sheet.status)} ولا يمكن تعديله.';
    } else if (sheet.status == SheetStatus.rejected) {
      _statusMessage = 'تم رفض الكشف من المدير، عدّل ثم أعد الإرسال.';
    } else {
      _statusMessage = '';
    }
  }

  /// منطق اللمسات: نجمع اللمسات المتتابعة خلال 400ms ثم نطبق القاعدة.
  void _onStudentTap(Student st) {
    if (!_editable) return;
    if (_tappingStudent != st.id) {
      _tappingStudent = st.id;
      _tapCount = 0;
    }
    _tapCount++;
    _tapTimer?.cancel();
    _tapTimer = Timer(const Duration(milliseconds: 400), () {
      final taps = _tapCount;
      _tapCount = 0;
      _tappingStudent = null;
      if (!mounted) return;
      final String newStatus;
      switch (taps) {
        case 1:
          newStatus = AttStatus.absent;
        case 2:
          newStatus = AttStatus.late;
        default:
          newStatus = AttStatus.present;
      }
      _setStatus(st, newStatus);
    });
  }

  Future<void> _setStatus(Student st, String status) async {
    _records[st.id] = status;
    setState(() {});
    await _db.setRecord(_sheet!.id, st.id, status);
  }

  Future<void> _submitForApproval() async {
    await _db.updateSheetStatus(_sheet!.id, SheetStatus.pending);
    await AppState.instance.logAction('إرسال كشف للاعتماد',
        '${widget.department.name} / ${widget.level.name}');
    final fresh = await _db.getSheetById(_sheet!.id);
    if (fresh != null) _applyState(fresh);
    setState(() {});
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('📨 تم إرسال الكشف إلى المدير للمراجعة والاعتماد')),
      );
    }
  }

  Map<String, int> get _stats {
    int p = 0, a = 0, l = 0;
    for (final s in _records.values) {
      if (s == AttStatus.present) p++;
      if (s == AttStatus.absent) a++;
      if (s == AttStatus.late) l++;
    }
    return {'present': p, 'absent': a, 'late': l};
  }

  Color _statusColor(String s) => switch (s) {
        AttStatus.present => Colors.green,
        AttStatus.absent => Colors.red,
        AttStatus.late => Colors.orange,
        _ => Colors.grey,
      };

  @override
  Widget build(BuildContext context) {
    final stats = _stats;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.department.name, style: const TextStyle(fontSize: 15)),
            Text('${widget.level.name} – $_dayName $_date',
                style: const TextStyle(fontSize: 12)),
          ],
        ),
        actions: [
          if (_sheet != null && !_editable)
            IconButton(
              tooltip: 'عرض الكشف',
              icon: const Icon(Icons.visibility),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => SheetDetailScreen(sheetId: _sheet!.id),
                ),
              ),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Row(
                    children: [
                      _chip('🟢 حاضر: ${stats['present']}', Colors.green),
                      _chip('🔴 غائب: ${stats['absent']}', Colors.red),
                      _chip('🟠 متأخر: ${stats['late']}', Colors.orange),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'عدد الطلاب: ${_students.length} | الحالة: ${SheetStatus.label(_sheet?.status ?? '')}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_statusMessage.isNotEmpty)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.all(8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade100,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(_statusMessage,
                        style: const TextStyle(color: Colors.black87)),
                  ),
                Expanded(
                  child: _students.isEmpty
                      ? const Center(child: Text('لا يوجد طلاب في هذا المستوى'))
                      : ListView.builder(
                          itemCount: _students.length,
                          itemBuilder: (context, i) {
                            final st = _students[i];
                            final status = _records[st.id];
                            return Card(
                              margin: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 4),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 20,
                                      backgroundColor:
                                          _statusColor(status ?? '')
                                              .withValues(alpha: 0.18),
                                      child: Text('${i + 1}',
                                          style: TextStyle(
                                              color: _statusColor(status ?? ''),
                                              fontWeight: FontWeight.bold)),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(st.name,
                                              style: const TextStyle(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w600)),
                                          Text('ولي الأمر: ${st.parentPhone}',
                                              style: TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.grey.shade600)),
                                        ],
                                      ),
                                    ),
                                    // زر الحالة باللمسات
                                    GestureDetector(
                                      onTap: _editable
                                          ? () => _onStudentTap(st)
                                          : null,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 14, vertical: 10),
                                        decoration: BoxDecoration(
                                          color: _statusColor(status ?? ''),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        child: Text(
                                          status == null
                                              ? '⚪ لم يُحضَّر'
                                              : '${AttStatus.emoji(status)} ${AttStatus.label(status)}',
                                          style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
                if (_editable)
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: _submitForApproval,
                          icon: const Icon(Icons.send),
                          label: const Text('📨 إرسال الكشف للمدير'),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _chip(String text, Color color) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Text(text,
            textAlign: TextAlign.center,
            style: TextStyle(
                color: color, fontWeight: FontWeight.bold, fontSize: 13)),
      ),
    );
  }
}
