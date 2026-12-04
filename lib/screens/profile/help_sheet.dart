import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../config/theme.dart';
import '../../widgets/ui.dart';

// Help & Support sheet with FAQs and contact info
Future<void> showHelpSheet(BuildContext context) {
  return showAppSheet(
    context,
    title: 'Help & Support',
    subtitle: 'We\'re here to help you',
    builder: (_) => const _HelpContent(),
  );
}

class _HelpContent extends StatefulWidget {
  const _HelpContent();

  @override
  State<_HelpContent> createState() => _HelpContentState();
}

class _HelpContentState extends State<_HelpContent> {
  // true = FAQs tab, false = Contact Us tab
  bool _faqTab = true;
  // which question is open
  int? _open;

  // Tab button
  Widget _tab(String label, bool active, VoidCallback onTap) {
    return Expanded(
      child: Material(
        color: active ? Tw.blue600 : Tw.gray100,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 14, color: active ? Colors.white : Tw.gray600),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _tab('FAQs', _faqTab, () => setState(() => _faqTab = true)),
            const SizedBox(width: 8),
            _tab('Contact Us', !_faqTab, () => setState(() => _faqTab = false)),
          ],
        ),
        const SizedBox(height: 16),
        // Questions list, tap to show the answer
        if (_faqTab)
          for (var i = 0; i < _faqs.length; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                  color: Tw.gray50, borderRadius: BorderRadius.circular(16)),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InkWell(
                    onTap: () => setState(() => _open = _open == i ? null : i),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 24,
                            height: 24,
                            decoration: const BoxDecoration(
                                color: Tw.blue100, shape: BoxShape.circle),
                            child: const Icon(Icons.menu_book_outlined,
                                size: 12, color: Tw.blue600),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                              child: Text(_faqs[i].$1,
                                  style: const TextStyle(
                                      fontSize: 14, color: Tw.gray900))),
                          Icon(
                              _open == i
                                  ? Icons.expand_less
                                  : Icons.expand_more,
                              size: 16,
                              color: Tw.gray400),
                        ],
                      ),
                    ),
                  ),
                  if (_open == i)
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                      decoration: const BoxDecoration(
                          border: Border(top: BorderSide(color: Tw.gray100))),
                      child: Text(_faqs[i].$2,
                          style: const TextStyle(
                              fontSize: 14, height: 1.6, color: Tw.muted)),
                    ),
                ],
              ),
            )
        // Contact tab
        else ...[
          GroupBox(
            children: [
              SettingRow(
                icon: Icons.mail_outline,
                label: 'Email Support',
                description: 'support@smartlab.app',
                trailing: IconButton(
                  icon: const Icon(Icons.copy, size: 16, color: Tw.gray400),
                  tooltip: 'Copy email',
                  // copy the email to the clipboard
                  onPressed: () {
                    Clipboard.setData(
                        const ClipboardData(text: 'support@smartlab.app'));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Email address copied')),
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Tw.amber50,
              border: Border.all(color: Tw.amber100),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Text(
              'For medical emergencies, call your local emergency number immediately (997 in Saudi Arabia).',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Tw.amber700),
            ),
          ),
        ],
      ],
    );
  }
}

// Questions and answers shown in the FAQs tab
const _faqs = [
  (
    'How does SmartLAB analyze my lab results?',
    'SmartLAB sends your report or the values you enter to an AI model, which reads each value, compares it with '
        'the reference range, and explains what it means in plain language.',
  ),
  (
    'Is my health data safe and private?',
    'Your data is sent over an encrypted connection and stored in your own account. Security rules ensure only '
        'you can read your results. We do not sell your data.',
  ),
  (
    'Can SmartLAB replace a doctor?',
    'No. SmartLAB is an informational tool to help you understand your results. Always consult a qualified '
        'healthcare professional for medical advice, diagnosis, or treatment.',
  ),
  (
    'Which types of tests can I analyze?',
    'Blood panels (CBC, lipids, glucose), hormone tests, organ function tests (liver, kidney), urinalysis, and '
        'medical images such as X-rays.',
  ),
  (
    'How do I upload a report or medical image?',
    'Tap New Test on the home screen, then tap the upload box and choose a photo or PDF of your report. You can '
        'also type values in by hand.',
  ),
  (
    'How do I delete my account?',
    'Open Profile, then Privacy & Security, then Delete Account. This removes your profile and all your results.',
  ),
];
