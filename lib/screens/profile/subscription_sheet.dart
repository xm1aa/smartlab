import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/theme.dart';
import '../../models/user.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/ui.dart';

// Sheet that shows the subscription plans
Future<void> showSubscriptionSheet(BuildContext context) {
  final limit = context.read<AuthProvider>().currentUser?.analysisLimit ??
      UserModel.defaultAnalysisLimit;
  return showAppSheet(
    context,
    title: 'Choose Your Plan',
    subtitle: 'Upgrade or change anytime',
    builder: (_) => _SubscriptionContent(basicLimit: limit),
  );
}

// Data of one plan
class _Plan {
  final String id;
  final String name;
  final String price;
  final String period;
  final IconData icon;
  final Color color;
  final Color background;
  final Color border;
  final bool popular;
  final List<String> features;

  const _Plan(this.id, this.name, this.price, this.period, this.icon,
      this.color, this.background, this.border, this.popular, this.features);
}

class _SubscriptionContent extends StatefulWidget {
  final int basicLimit;

  const _SubscriptionContent({required this.basicLimit});

  @override
  State<_SubscriptionContent> createState() => _SubscriptionContentState();
}

class _SubscriptionContentState extends State<_SubscriptionContent> {
  String _selected = 'basic';

  // The plans shown to the user (only Basic works for now)
  List<_Plan> get _plans => [
        _Plan('basic', 'Basic', 'Free', '', Icons.bolt, Tw.gray600, Tw.gray100,
            Tw.gray200, false, [
          '${widget.basicLimit} lab analyses',
          'AI result interpretation',
          'Dietary recommendations',
          'Full test history',
        ]),
        const _Plan('pro', 'Pro', '\$9.99', '/month', Icons.star_border,
            Tw.blue600, Tw.blue100, Tw.blue300, true, [
          '50 lab analyses per month',
          'Medical image analysis',
          'Personalized dietary plans',
          'Priority support',
        ]),
        const _Plan(
            'premium',
            'Premium',
            '\$19.99',
            '/month',
            Icons.workspace_premium_outlined,
            Tw.indigo600,
            Tw.indigo100,
            Tw.indigo500,
            false, [
          'Unlimited lab analyses',
          'Unlimited medical image analysis',
          'Personalized dietary plans',
          'Family profiles (up to 5)',
        ]),
      ];

  @override
  Widget build(BuildContext context) {
    final changed = _selected != 'basic';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // One card for each plan, tap it to select
        for (final plan in _plans) ...[
          InkWell(
            onTap: () => setState(() => _selected = plan.id),
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                    color: _selected == plan.id ? plan.border : Tw.gray100,
                    width: 2),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                            color: plan.background,
                            borderRadius: BorderRadius.circular(12)),
                        child: Icon(plan.icon, size: 20, color: plan.color),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(plan.name,
                                    style: const TextStyle(
                                        fontSize: 16, color: Tw.gray900)),
                                if (plan.popular)
                                  const Pill(
                                      text: 'Popular',
                                      background: Tw.blue600,
                                      color: Colors.white),
                                if (plan.id == 'basic')
                                  const Pill(
                                      text: 'Current',
                                      background: Tw.gray100,
                                      color: Tw.gray700),
                              ],
                            ),
                            Text.rich(
                              TextSpan(
                                text: plan.price,
                                style:
                                    TextStyle(fontSize: 20, color: plan.color),
                                children: [
                                  TextSpan(
                                      text: plan.period,
                                      style: const TextStyle(
                                          fontSize: 14, color: Tw.muted)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _selected == plan.id
                              ? Tw.blue600
                              : Colors.transparent,
                          border: Border.all(
                              color: _selected == plan.id
                                  ? Tw.blue600
                                  : Tw.gray300,
                              width: 2),
                        ),
                        child: _selected == plan.id
                            ? const Icon(Icons.check,
                                size: 14, color: Colors.white)
                            : null,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  for (final f in plan.features)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Container(
                            width: 16,
                            height: 16,
                            decoration: const BoxDecoration(
                                color: Tw.green100, shape: BoxShape.circle),
                            child: const Icon(Icons.check,
                                size: 10, color: Tw.green600),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                              child: Text(f,
                                  style: const TextStyle(
                                      fontSize: 14, color: Tw.gray700))),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
        const SizedBox(height: 8),
        // Paid plans are not ready yet so the button is disabled
        BigButton(
          label: changed ? 'Coming soon' : 'Current Plan Selected',
          color: Tw.gray100,
          textColor: Tw.gray400,
          onPressed: null,
        ),
        const SizedBox(height: 12),
        Text(
          changed
              ? 'Paid plans are not available yet. We\'ll let you know when they launch.'
              : 'Cancel anytime. No hidden fees.',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: Tw.muted),
        ),
      ],
    );
  }
}
