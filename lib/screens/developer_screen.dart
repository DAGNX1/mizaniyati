import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

const _native = MethodChannel('mizaniyati/native');
const kLinkedInUrl =
    'https://www.linkedin.com/in/youssef-mohamed-245b492a1?utm_source=share_via&utm_content=profile&utm_medium=member_android';

const kDevName = 'يوسف محمد';
const kDevEmail = 'yfmd9090@gmail.com';

/// Add the developer's accounts here as (label, value), for example:
/// ('انستجرام', '@name'). Empty list shows a placeholder.
const List<(String, String)> kDevAccounts = [];

class DeveloperScreen extends StatelessWidget {
  const DeveloperScreen({super.key});

  void _copy(BuildContext context, String v) {
    Clipboard.setData(ClipboardData(text: v));
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('اتنسخ')));
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('المطوّر')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Center(
              child: Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.code_rounded,
                    color: AppColors.primary, size: 40),
              ),
            ),
            const SizedBox(height: 14),
            Center(
              child: Text(kDevName,
                  style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textDark)),
            ),
            const SizedBox(height: 4),
            Center(
              child: Text('مطوّر تطبيق ميزانيتي',
                  style: TextStyle(color: AppColors.textMuted)),
            ),
            const SizedBox(height: 20),
            Card(
              child: Column(children: [
                ListTile(
                  leading: const Icon(Icons.person_rounded,
                      color: AppColors.primary),
                  title: const Text('الاسم'),
                  subtitle: const Text(kDevName),
                ),
                ListTile(
                  leading: const Icon(Icons.email_rounded,
                      color: AppColors.primary),
                  title: const Text('الإيميل'),
                  subtitle: const Text(kDevEmail,
                      textDirection: TextDirection.ltr),
                  trailing: const Icon(Icons.copy_rounded, size: 18),
                  onTap: () => _copy(context, kDevEmail),
                ),
                ListTile(
                  leading: const Icon(Icons.link_rounded,
                      color: AppColors.primary),
                  title: const Text('لينكد إن'),
                  trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                  onTap: () async {
                    try {
                      await _native
                          .invokeMethod('openUrl', {'url': kLinkedInUrl});
                    } catch (_) {
                      if (context.mounted) _copy(context, kLinkedInUrl);
                    }
                  },
                ),
              ]),
            ),
            const SizedBox(height: 14),
            Card(
              child: kDevAccounts.isEmpty
                  ? ListTile(
                      leading: const Icon(Icons.link_rounded,
                          color: AppColors.primary),
                      title: const Text('الحسابات'),
                      subtitle: const Text('هتتضاف قريب'),
                    )
                  : Column(children: [
                      for (final a in kDevAccounts)
                        ListTile(
                          leading: const Icon(Icons.link_rounded,
                              color: AppColors.primary),
                          title: Text(a.$1),
                          subtitle: Text(a.$2,
                              textDirection: TextDirection.ltr),
                          trailing: const Icon(Icons.copy_rounded, size: 18),
                          onTap: () => _copy(context, a.$2),
                        ),
                    ]),
            ),
          ],
        ),
      ),
    );
  }
}
