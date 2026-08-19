import 'package:flutter/material.dart';

class SummaryCard extends StatelessWidget {
  const SummaryCard({
    super.key,
    required this.title,
    required this.subtitle,
    this.overline,
    this.badge,
    this.badgeColor,
    this.leadingIcon,
    this.selected = false,
    this.selectedKey,
    this.onTap,
  });

  final String title;
  final String subtitle;
  final String? overline;
  final String? badge;
  final Color? badgeColor;
  final IconData? leadingIcon;
  final bool selected;
  final Key? selectedKey;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final borderColor =
        selected ? colorScheme.primary : const Color(0xFFD8E0EA);
    final backgroundColor = selected
        ? colorScheme.primaryContainer.withAlpha(88)
        : colorScheme.surfaceContainerLowest;
    final content = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (leadingIcon != null) ...[
          _IconBox(icon: leadingIcon!, selected: selected),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (overline != null) ...[
                Text(
                  overline!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colorScheme.onSurfaceVariant,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
              ],
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF142033),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        if (badge != null || selected)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (badge != null)
                _StatusBadge(
                  label: badge!,
                  color: badgeColor ?? colorScheme.primary,
                ),
              if (selected) ...[
                if (badge != null) const SizedBox(width: 6),
                Icon(
                  Icons.check_circle_outline,
                  key: selectedKey,
                  color: colorScheme.primary,
                  size: 20,
                ),
              ],
            ],
          )
        else if (onTap != null)
          Icon(
            Icons.chevron_right,
            color: colorScheme.outline,
            size: 20,
          ),
      ],
    );

    return Material(
      color: backgroundColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: borderColor, width: selected ? 1.4 : 1),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: content,
        ),
      ),
    );
  }
}

class _IconBox extends StatelessWidget {
  const _IconBox({required this.icon, required this.selected});

  final IconData icon;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: selected
            ? colorScheme.primary.withAlpha(22)
            : colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Icon(
        icon,
        color: selected ? colorScheme.primary : colorScheme.onSurfaceVariant,
        size: 18,
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(28),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
