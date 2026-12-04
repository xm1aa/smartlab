import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../widgets/ui.dart';

// Payment methods sheet, there are no paid plans yet so it only shows a message
Future<void> showPaymentSheet(BuildContext context) {
  return showAppSheet(
    context,
    title: 'Payment Methods',
    subtitle: 'Manage your payment cards',
    builder: (_) => const Column(
      children: [
        SizedBox(height: 16),
        IconBox(
            icon: Icons.credit_card,
            background: Tw.blue100,
            color: Tw.blue600,
            size: 28,
            padding: 16),
        SizedBox(height: 16),
        Text('No payment methods yet',
            style: TextStyle(fontSize: 16, color: Tw.gray900)),
        SizedBox(height: 8),
        Text(
          'Paid plans are coming soon. You\'ll be able to pay securely through the App Store or Google Play.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, color: Tw.muted),
        ),
        SizedBox(height: 16),
      ],
    ),
  );
}
