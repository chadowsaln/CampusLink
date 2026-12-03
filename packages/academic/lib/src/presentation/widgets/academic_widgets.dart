import 'package:campuslink_design_system/campuslink_design_system.dart';
import 'package:flutter/material.dart';

/// Parses a `#RRGGBB` course color, falling back to the brand purple.
Color courseColor(String hex) {
  final cleaned = hex.replaceFirst('#', '');
  final value = int.tryParse(cleaned, radix: 16);
  if (value == null) {
    return CampusColors.electricPurple;
  }
  return Color(0xFF000000 | value);
}

/// Small colored dot that identifies a course across screens.
class CourseDot extends StatelessWidget {
  const CourseDot({required this.hex, this.size = 10, super.key});

  final String hex;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: courseColor(hex),
        shape: BoxShape.circle,
      ),
    );
  }
}

/// Deadline pill: neutral when far away, amber soon, red when overdue.
class DueChip extends StatelessWidget {
  const DueChip({
    required this.label,
    this.danger = false,
    this.warning = false,
    super.key,
  });

  final String label;
  final bool danger;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = danger
        ? CampusColors.error
        : warning
            ? CampusColors.warning
            : scheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}

/// Consistent page padding + max readable width for phones, tablets and web.
class AcademicPage extends StatelessWidget {
  const AcademicPage({
    required this.children,
    this.padding = const EdgeInsets.fromLTRB(16, 16, 16, 96),
    this.maxWidth = 1100,
    super.key,
  });

  final List<Widget> children;
  final EdgeInsetsGeometry padding;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: ListView(
          padding: padding,
          children: children,
        ),
      ),
    );
  }
}

/// Section heading with an optional trailing action.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    required this.title,
    this.trailing,
    super.key,
  });

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, top: 4),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}
