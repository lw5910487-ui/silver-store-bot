import 'package:url_launcher/url_launcher.dart';

/// تجهيز رسائل واتساب عبر روابط wa.me الرسمية.
/// ملاحظة تقنية: يتم فتح محادثة واتساب مع الرسالة جاهزة للمراجعة والإرسال
/// اليدوي، ولا يتم ادعاء إرسال تلقائي دون WhatsApp Business API.
class WhatsAppHelper {
  /// تطبيع رقم الهاتف إلى صيغة دولية (يفترض بداية بالصيغة المحلية 967).
  static String normalizePhone(String raw) {
    var p = raw.replaceAll(RegExp(r'[^\d+]'), '');
    if (p.startsWith('+')) p = p.substring(1);
    if (p.startsWith('00')) p = p.substring(2);
    if (p.startsWith('0')) p = '967${p.substring(1)}';
    if (!p.startsWith('967')) p = '967$p';
    return p;
  }

  /// فتح محادثة واتساب برسالة جاهزة.
  static Future<bool> sendMessage(String phone, String message) async {
    final uri = Uri.parse(
        'https://wa.me/${normalizePhone(phone)}?text=${Uri.encodeComponent(message)}');
    if (await canLaunchUrl(uri)) {
      return launchUrl(uri, mode: LaunchMode.externalApplication);
    }
    return false;
  }

  /// تعبئة قالب رسالة بالبيانات.
  static String fillTemplate(
    String template, {
    required String student,
    required String department,
    required String level,
    required String day,
    required String date,
  }) {
    return template
        .replaceAll('{student}', student)
        .replaceAll('{department}', department)
        .replaceAll('{level}', level)
        .replaceAll('{day}', day)
        .replaceAll('{date}', date);
  }
}
