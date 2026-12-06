import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../db/database_helper.dart';
import '../models/models.dart';

/// إنشاء التقارير الشهرية PDF (صفحة مستقلة لكل طالب + تقارير الأقسام والمعهد).
class ReportPdfGenerator {
  static final _db = DatabaseHelper.instance;

  static Future<pw.Font> _arabicFont() async {
    final data =
        await rootBundle.load('assets/fonts/NotoSansArabic-Regular.ttf');
    return pw.Font.ttf(data);
  }

  static Future<pw.Font> _arabicBold() async {
    final data = await rootBundle.load('assets/fonts/NotoSansArabic-Bold.ttf');
    return pw.Font.ttf(data);
  }

  static String _monthName(String monthKey) {
    final parts = monthKey.split('-');
    final date = DateTime(int.parse(parts[0]), int.parse(parts[1]));
    return DateFormat('MMMM y', 'ar').format(date);
  }

  /// إحصاءات طالب واحد في شهر معين من الكشوفات المعتمدة فقط.
  static Future<Map<String, dynamic>> studentMonthlyStats(
      Student st, String month) async {
    final d = await _db.db;
    final rows = await d.rawQuery('''
      SELECT r.status, s.date, s.day_name
      FROM records r JOIN sheets s ON s.id = r.sheet_id
      WHERE r.student_id = ? AND s.status = 'approved' AND substr(s.date,1,7) = ?
      ORDER BY s.date
    ''', [st.id, month]);
    int p = 0, a = 0, l = 0;
    for (final r in rows) {
      if (r['status'] == AttStatus.present) p++;
      if (r['status'] == AttStatus.absent) a++;
      if (r['status'] == AttStatus.late) l++;
    }
    final total = p + a + l;
    return {
      'present': p,
      'absent': a,
      'late': l,
      'presentPct': total == 0 ? 0.0 : (p / total * 100),
      'absentPct': total == 0 ? 0.0 : (a / total * 100),
      'days': rows,
      'total': total,
    };
  }

  /// تقرير شهري لكل طالب في مستوى معين – صفحة لكل طالب.
  static Future<String> generateLevelMonthlyReport({
    required Department department,
    required Level level,
    required String month,
  }) async {
    final font = await _arabicFont();
    final bold = await _arabicBold();
    final students = await _db.getStudents(level.id, includeInactive: true);
    final doc = pw.Document();

    for (final st in students) {
      final stats = await studentMonthlyStats(st, month);
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (context) => pw.Directionality(
            textDirection: pw.TextDirection.rtl,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Container(
                  width: double.infinity,
                  padding: const pw.EdgeInsets.all(14),
                  decoration: pw.BoxDecoration(
                    color: PdfColor.fromHex('#0B0B0F'),
                    borderRadius: pw.BorderRadius.circular(8),
                  ),
                  child: pw.Column(children: [
                    pw.Text('المعهد المهني الصناعي – جول مسحة',
                        style: pw.TextStyle(
                            font: bold,
                            fontSize: 18,
                            color: PdfColor.fromHex('#D4AF37'))),
                    pw.SizedBox(height: 4),
                    pw.Text('التقرير الشهري لحضور الطالب',
                        style: pw.TextStyle(
                            font: font, fontSize: 13, color: PdfColors.white)),
                  ]),
                ),
                pw.SizedBox(height: 16),
                _infoRow(font, bold, 'اسم الطالب', st.name),
                _infoRow(font, bold, 'القسم', department.name),
                _infoRow(font, bold, 'المستوى', level.name),
                _infoRow(font, bold, 'الشهر', _monthName(month)),
                pw.SizedBox(height: 12),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
                  children: [
                    _statBox(font, bold, 'أيام الحضور', '${stats['present']}',
                        PdfColors.green),
                    _statBox(font, bold, 'أيام الغياب', '${stats['absent']}',
                        PdfColors.red),
                    _statBox(font, bold, 'أيام التأخير', '${stats['late']}',
                        PdfColors.orange),
                  ],
                ),
                pw.SizedBox(height: 12),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
                  children: [
                    _statBox(
                        font,
                        bold,
                        'نسبة الحضور',
                        '${(stats['presentPct'] as double).toStringAsFixed(1)}%',
                        PdfColors.blue),
                    _statBox(
                        font,
                        bold,
                        'نسبة الغياب',
                        '${(stats['absentPct'] as double).toStringAsFixed(1)}%',
                        PdfColors.red),
                  ],
                ),
                pw.SizedBox(height: 16),
                pw.Text('الجدول التفصيلي اليومي',
                    style: pw.TextStyle(font: bold, fontSize: 14)),
                pw.SizedBox(height: 6),
                pw.Table(
                  border: pw.TableBorder.all(color: PdfColors.grey400),
                  children: [
                    pw.TableRow(
                      decoration:
                          const pw.BoxDecoration(color: PdfColors.grey300),
                      children: [
                        _cell(bold, 'اليوم'),
                        _cell(bold, 'التاريخ'),
                        _cell(bold, 'الحالة'),
                      ],
                    ),
                    for (final day in stats['days'] as List)
                      pw.TableRow(children: [
                        _cell(font, '${day['day_name']}'),
                        _cell(font, '${day['date']}'),
                        _cell(
                          font,
                          '${AttStatus.emoji(day['status'] as String)} ${AttStatus.label(day['status'] as String)}',
                        ),
                      ]),
                  ],
                ),
                pw.Spacer(),
                pw.Divider(),
                pw.Text(
                    'حالة الطالب: ${st.active == 1 ? 'نشط' : 'منسحب (مؤرشف)'} – أُنشئ بتاريخ ${DateFormat('yyyy-MM-dd').format(DateTime.now())}',
                    style: pw.TextStyle(font: font, fontSize: 10)),
              ],
            ),
          ),
        ),
      );
    }

    final dir = await getApplicationDocumentsDirectory();
    final path =
        p.join(dir.path, 'تقرير_${department.name}_${level.name}_$month.pdf');
    final file = File(path);
    await file.writeAsBytes(await doc.save());
    return path;
  }

  /// تقرير شامل لقسم أو المعهد كله في شهر معين.
  static Future<String> generateSummaryReport({
    required String month,
    Department? department,
  }) async {
    final font = await _arabicFont();
    final bold = await _arabicBold();
    final deps = department != null ? [department] : await _db.getDepartments();
    // تجميع صفوف التقرير قبل بناء المستند (build closure متزامن)
    final summaryRows = <pw.TableRow>[];
    for (final dep in deps) {
      for (final lvl in await _db.getLevels(dep.id)) {
        summaryRows.addAll(await _summaryRows(font, dep, lvl, month));
      }
    }
    final doc = pw.Document();

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (context) => pw.Directionality(
          textDirection: pw.TextDirection.rtl,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(14),
                decoration: pw.BoxDecoration(
                  color: PdfColor.fromHex('#0B0B0F'),
                  borderRadius: pw.BorderRadius.circular(8),
                ),
                child: pw.Column(children: [
                  pw.Text('المعهد المهني الصناعي – جول مسحة',
                      style: pw.TextStyle(
                          font: bold,
                          fontSize: 18,
                          color: PdfColor.fromHex('#D4AF37'))),
                  pw.Text(
                      'التقرير الشامل – ${_monthName(month)}${department == null ? ' – المعهد بالكامل' : ''}',
                      style: pw.TextStyle(
                          font: font, fontSize: 13, color: PdfColors.white)),
                ]),
              ),
              pw.SizedBox(height: 16),
              pw.Table(
                border: pw.TableBorder.all(color: PdfColors.grey400),
                children: [
                  pw.TableRow(
                    decoration:
                        const pw.BoxDecoration(color: PdfColors.grey300),
                    children: [
                      _cell(bold, 'القسم / المستوى'),
                      _cell(bold, 'الطلاب'),
                      _cell(bold, 'حضور'),
                      _cell(bold, 'غياب'),
                      _cell(bold, 'تأخير'),
                      _cell(bold, 'نسبة الحضور'),
                    ],
                  ),
                  ...summaryRows,
                ],
              ),
            ],
          ),
        ),
      ),
    );

    final dir = await getApplicationDocumentsDirectory();
    final path = p.join(
        dir.path, 'التقرير_الشامل_${department?.name ?? 'المعهد'}_$month.pdf');
    final file = File(path);
    await file.writeAsBytes(await doc.save());
    return path;
  }

  static Future<List<pw.TableRow>> _summaryRows(
      pw.Font font, Department dep, Level lvl, String month) async {
    final students = await _db.getStudents(lvl.id, includeInactive: true);
    int p = 0, a = 0, l = 0;
    for (final st in students) {
      final s = await studentMonthlyStats(st, month);
      p += s['present'] as int;
      a += s['absent'] as int;
      l += s['late'] as int;
    }
    final total = p + a + l;
    final pct = total == 0 ? '0%' : '${(p / total * 100).toStringAsFixed(1)}%';
    return [
      pw.TableRow(children: [
        _cell(font, '${dep.name} – ${lvl.name}'),
        _cell(font, '${students.length}'),
        _cell(font, '$p'),
        _cell(font, '$a'),
        _cell(font, '$l'),
        _cell(font, pct),
      ]),
    ];
  }

  static pw.Widget _infoRow(
      pw.Font font, pw.Font bold, String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 3),
      child: pw.Row(children: [
        pw.Text('$label: ', style: pw.TextStyle(font: bold, fontSize: 12)),
        pw.Text(value, style: pw.TextStyle(font: font, fontSize: 12)),
      ]),
    );
  }

  static pw.Widget _statBox(
      pw.Font font, pw.Font bold, String label, String value, PdfColor color) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: color, width: 1.5),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(children: [
        pw.Text(value,
            style: pw.TextStyle(font: bold, fontSize: 16, color: color)),
        pw.Text(label, style: pw.TextStyle(font: font, fontSize: 10)),
      ]),
    );
  }

  static pw.Widget _cell(pw.Font font, String text) {
    return pw.Padding(
      padding: const pw.EdgeInsets.all(5),
      child: pw.Text(text,
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(font: font, fontSize: 10)),
    );
  }
}
