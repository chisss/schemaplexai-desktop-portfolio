import 'package:flutter/material.dart';
import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/shared/widgets/summary_card.dart';

class ProjectList extends StatelessWidget {
  const ProjectList({
    super.key,
    required this.projects,
    this.selectedProjectId,
    this.onProjectSelected,
  });

  final List<ProjectSummary> projects;
  final String? selectedProjectId;
  final ValueChanged<ProjectSummary>? onProjectSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final project in projects) ...[
          SummaryCard(
            leadingIcon: Icons.folder_open_outlined,
            title: project.name,
            subtitle: project.path,
            overline: project.status,
            badge: '${project.pendingCount}',
            selected: project.id == selectedProjectId,
            selectedKey: Key('project-card-${project.id}-selected'),
            onTap: onProjectSelected == null
                ? null
                : () => onProjectSelected!(project),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}
