import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/ui.dart';

// Sheet where the user turns notifications on and off
Future<void> showNotificationsSheet(BuildContext context) {
  return showAppSheet(
    context,
    title: 'Notifications',
    subtitle: 'Manage your alert preferences',
    builder: (_) => const _NotificationsForm(),
  );
}

class _NotificationsForm extends StatefulWidget {
  const _NotificationsForm();

  @override
  State<_NotificationsForm> createState() => _NotificationsFormState();
}

class _NotificationsFormState extends State<_NotificationsForm> {
  // copy of the user's settings so we only save when they press Save
  late final Map<String, bool> _prefs = {
    ...context.read<AuthProvider>().currentUser!.notificationPrefs
  };

  // Groups of settings: (key, icon, title, description)
  static const _groups = [
    (
      'General',
      [
        (
          'pushNotifications',
          Icons.smartphone,
          'Push Notifications',
          'Enable all push notifications'
        ),
      ]
    ),
    (
      'Health & Results',
      [
        (
          'labResults',
          Icons.description_outlined,
          'Lab Results Ready',
          'When your analysis is complete'
        ),
        (
          'healthTips',
          Icons.trending_up,
          'Health Insights',
          'Personalized health tips'
        ),
        (
          'testReminders',
          Icons.notifications_none,
          'Test Reminders',
          'Reminders for upcoming tests'
        ),
        (
          'weeklyReport',
          Icons.trending_up,
          'Weekly Report',
          'Weekly health summary'
        ),
      ]
    ),
    (
      'Lifestyle',
      [
        (
          'dietaryReminders',
          Icons.restaurant,
          'Dietary Reminders',
          'Meal and nutrition reminders'
        ),
      ]
    ),
    (
      'Other',
      [
        (
          'promotions',
          Icons.local_offer_outlined,
          'Offers & Promotions',
          'Deals and special offers'
        ),
        (
          'appUpdates',
          Icons.smartphone,
          'App Updates',
          'New features and improvements'
        ),
      ]
    ),
  ];

  // Save the settings in the user's profile then close the sheet
  Future<void> _save() async {
    final auth = context.read<AuthProvider>();
    final ok = await auth
        .updateUserData(auth.currentUser!.copyWith(notificationPrefs: _prefs));
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(auth.error ?? 'Could not save')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (title, items) in _groups) ...[
          SectionLabel(title),
          GroupBox(
            children: [
              for (final (key, icon, label, desc) in items)
                SettingRow(
                  icon: icon,
                  label: label,
                  description: desc,
                  active: _prefs[key] ?? false,
                  trailing: Switch(
                    value: _prefs[key] ?? false,
                    onChanged: (v) => setState(() => _prefs[key] = v),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 24),
        ],
        BigButton(
          label: 'Save Preferences',
          loading: context.watch<AuthProvider>().isLoading,
          onPressed: _save,
        ),
      ],
    );
  }
}
