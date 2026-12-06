import 'package:flutter/material.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import 'sheet_detail_screen.dart';

/// شاشة المدير: الكشوفات بانتظار الاعتماد + سجل الكشوفات السابقة.
class PendingApprovalsScreen extends StatefulWidget {
  const PendingApprovalsScreen({super.key});

  @override
  State<PendingApprovalsScreen> createState() => _PendingApprovalsScreenState();
}

class _PendingApprovalsScreenState extends State<PendingApprovalsScreen> {
  final _db = AppState.instance.db;
  List<AttendanceSheet> _pending = [];
  List<AttendanceSheet> _history = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _pending = await _db.getSheetsByStatus(SheetStatus.pending);
    _history = await _db.getSheetsByStatus(SheetStatus.approved);
    _history.addAll(await _db.getSheetsByStatus(SheetStatus.rejected));
    _history.sort((a, b) => b.date.compareTo(a.date));
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('اعتماد التحضير'),
          bottom: const TabBar(tabs: [
            Tab(text: '🟠 بانتظار الاعتماد'),
            Tab(text: '📋 سجل الكشوفات'),
          ]),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  _sheetList(_pending,
                      emptyMsg: 'لا توجد كشوفات بانتظار الاعتماد'),
                  _sheetList(_history, emptyMsg: 'لا توجد كشوفات سابقة'),
                ],
              ),
      ),
    );
  }

  Widget _sheetList(List<AttendanceSheet> sheets, {required String emptyMsg}) {
    if (sheets.isEmpty) return Center(child: Text(emptyMsg));
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: sheets.length,
        itemBuilder: (context, i) {
          final s = sheets[i];
          return Card(
            child: FutureBuilder<Map<String, int>>(
              future: _db.sheetStats(s.id),
              builder: (context, snap) {
                final st = snap.data ?? {};
                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor: s.status == SheetStatus.pending
                        ? Colors.orange
                        : s.status == SheetStatus.approved
                            ? Colors.green
                            : Colors.red,
                    child: Icon(
                        s.status == SheetStatus.pending
                            ? Icons.pending
                            : s.status == SheetStatus.approved
                                ? Icons.check
                                : Icons.close,
                        color: Colors.white),
                  ),
                  title: Text('${s.dayName} – ${s.date}'),
                  subtitle: Text(
                      'سجّله: ${s.recordedBy ?? '—'} | حاضر ${st[AttStatus.present] ?? 0} – غائب ${st[AttStatus.absent] ?? 0} – متأخر ${st[AttStatus.late] ?? 0}'),
                  trailing: const Icon(Icons.arrow_forward_ios),
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => SheetDetailScreen(sheetId: s.id),
                      ),
                    );
                    _load();
                  },
                );
              },
            ),
          );
        },
      ),
    );
  }
}
