import 'package:flutter/material.dart';
import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/shared/widgets/summary_card.dart';

class ConversationList extends StatelessWidget {
  const ConversationList({super.key, required this.conversations});

  final List<ConversationSummary> conversations;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final conversation in conversations) ...[
          SummaryCard(
            leadingIcon: Icons.chat_bubble_outline,
            title: conversation.title,
            subtitle: conversation.updatedAt,
            overline: 'Project: ${conversation.projectName}',
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}
