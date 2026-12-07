import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// صفحة تعريف المطور وروابطه الرسمية.
class DeveloperScreen extends StatelessWidget {
  const DeveloperScreen({super.key});

  static final Uri _telegram = Uri.parse('https://t.me/TKRjdhdh');
  static final Uri _channelOne = Uri.parse('https://t.me/YJ_AP');
  static final Uri _channelTwo = Uri.parse('https://t.me/TKRjdhdh854');

  Future<void> _open(BuildContext context, Uri uri) async {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر فتح تيليجرام، تحقق من اتصالك بالإنترنت')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('المطور')), 
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [colors.surface, colors.primary.withValues(alpha: .22)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: colors.primary.withValues(alpha: .45)),
              boxShadow: [BoxShadow(color: colors.primary.withValues(alpha: .12), blurRadius: 22, offset: const Offset(0, 8))],
            ),
            child: Column(children: [
              Container(
                width: 92,
                height: 92,
                decoration: BoxDecoration(shape: BoxShape.circle, color: colors.primary.withValues(alpha: .16), border: Border.all(color: colors.primary, width: 2)),
                child: Icon(Icons.workspace_premium, size: 48, color: colors.primary),
              ),
              const SizedBox(height: 18),
              const Text('علي باناعمه', style: TextStyle(fontSize: 27, fontWeight: FontWeight.bold)),
              const SizedBox(height: 7),
              Text('مطور التطبيق', style: TextStyle(color: colors.primary, fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 12),
              const Text('تطوير • ابتكار • تجربة رقمية متقنة', textAlign: TextAlign.center),
            ]),
          ),
          const SizedBox(height: 24),
          _linkTile(context, Icons.telegram, 'التواصل مع علي باناعمه', 'مراسلة المطور عبر تيليجرام', () => _open(context, _telegram)),
          const SizedBox(height: 10),
          _linkTile(context, Icons.campaign_outlined, 'قناتي التلجرام', 'القناة الرسمية الأولى', () => _open(context, _channelOne)),
          const SizedBox(height: 10),
          _linkTile(context, Icons.groups_2_outlined, 'قناتي الثانية', 'تابع القناة الأخرى', () => _open(context, _channelTwo)),
          const SizedBox(height: 24),
          Center(child: Text('© علي باناعمه', style: TextStyle(color: colors.onSurface.withValues(alpha: .55)))),
        ],
      ),
    );
  }

  Widget _linkTile(BuildContext context, IconData icon, String title, String subtitle, VoidCallback onTap) {
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: CircleAvatar(child: Icon(icon)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
        onTap: onTap,
      ),
    );
  }
}
