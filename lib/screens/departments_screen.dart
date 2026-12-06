import 'package:flutter/material.dart';

import '../db/database_helper.dart';
import '../models/models.dart';
import 'attendance_screen.dart';

/// شاشة اختيار القسم ثم المستوى للوصول إلى كشف الحضور.
class DepartmentsScreen extends StatefulWidget {
  const DepartmentsScreen({super.key});

  @override
  State<DepartmentsScreen> createState() => _DepartmentsScreenState();
}

class _DepartmentsScreenState extends State<DepartmentsScreen> {
  final _db = DatabaseHelper.instance;
  List<Department> _departments = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _departments = await _db.getDepartments();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الأقسام الدراسية')),
      body: GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 300,
          childAspectRatio: 1.4,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemCount: _departments.length,
        itemBuilder: (context, i) {
          final dep = _departments[i];
          return Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () async {
                final levels = await _db.getLevels(dep.id);
                if (!context.mounted) return;
                showModalBottomSheet(
                  context: context,
                  builder: (ctx) => ListView(
                    shrinkWrap: true,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(dep.name,
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.bold)),
                      ),
                      for (final lvl in levels)
                        ListTile(
                          leading: const Icon(Icons.class_),
                          title: Text(lvl.name),
                          trailing: const Icon(Icons.arrow_forward_ios),
                          onTap: () {
                            Navigator.pop(ctx);
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => AttendanceScreen(
                                  department: dep,
                                  level: lvl,
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                );
              },
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(dep.name,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.bold)),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
