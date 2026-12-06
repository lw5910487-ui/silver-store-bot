import 'package:url_launcher/url_launcher.dart';

/// تجهيز رسائل واتساب عبر روابط wa.me الرسمية.
/// يفتح المحادثة والرسالة جاهزة، ويترك الإرسال النهائي للمستخدم.
class WhatsAppHelper {
  /// يحول الأرقام العربية إلى إنجليزية ثم يوحد الرقم إلى مفتاح اليمن.
  static String normalizePhone(String raw) {
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    var value = raw.trim();
    for (var i = 0; i < 10; i++) {
      value = value.replaceAll(arabic[i], '$i');
      value = value.replaceAll(persian[i], '$i');
    }

    var phone = value.replaceAll(RegExp(r'[^0-9]'), '');
    if (phone.startsWith('00')) phone = phone.substring(2);
    if (phone.startsWith('0')) phone = phone.substring(1);
    if (!phone.startsWith('967')) phone = '967$phone';
    return phone;
  }

  /// فتح محادثة واتساب برسالة جاهزة. لا نعتمد على canLaunchUrl لأن
  /// فحص الروابط قد يرجع false على بعض إصدارات Android رغم إمكانية فتحها.
  static Future<bool> sendMessage(String phone, String message) async {
    final number = normalizePhone(phone);
    // أرقام اليمن بعد المفتاح عادةً 9 أرقام؛ نرفض الرقم الفارغ/غير المكتمل.
    if (!RegExp(r'^967\d{9}$').hasMatch(number)) return false;

    final urls = <Uri>[
      Uri.https('wa.me', '/$number', {'text': message}),
      Uri.https('api.whatsapp.com', '/send', {'phone': number, 'text': message}),
    ];

    for (final uri in urls) {
      try {
        if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          return true;
        }
      } catch (_) {
        // جرّب الرابط البديل عند تعذر فتح الرابط الأول.
      }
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
