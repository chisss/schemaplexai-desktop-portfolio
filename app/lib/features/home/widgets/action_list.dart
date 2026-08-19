import 'package:flutter/material.dart';
import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/shared/widgets/summary_card.dart';

class ActionList extends StatelessWidget {
  const ActionList({super.key, required this.actions});

  final List<PendingAction> actions;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final action in actions) ...[
          SummaryCard(
            leadingIcon: _riskIcon(action.risk),
            title: action.title,
            subtitle: action.scope,
            overline: 'Risk: ${action.risk.name}',
            badge: action.risk.name,
            badgeColor: _riskColor(action.risk),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

IconData _riskIcon(RiskLevel risk) {
  switch (risk) {
    case RiskLevel.low:
      return Icons.verified_outlined;
    case RiskLevel.medium:
      return Icons.warning_amber_outlined;
    case RiskLevel.high:
      return Icons.policy_outlined;
  }
}

Color _riskColor(RiskLevel risk) {
  switch (risk) {
    case RiskLevel.low:
      return const Color(0xFF0F8F7F);
    case RiskLevel.medium:
      return const Color(0xFFB36B00);
    case RiskLevel.high:
      return const Color(0xFFBA2F3F);
  }
}
