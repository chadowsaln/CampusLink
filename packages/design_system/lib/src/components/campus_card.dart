import 'package:flutter/material.dart';

/// A surface card used for academic items, settings groups and AI answers.
class CampusCard extends StatelessWidget {
  const CampusCard({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color,
    this.borderColor,
    this.radius,
    this.elevated = false,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;
  final double? radius;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final effectiveRadius = radius ?? 20;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(effectiveRadius),
      side: BorderSide(
        color: borderColor ?? scheme.outline.withValues(alpha: 0.35),
      ),
    );

    final content = Padding(padding: padding, child: child);

    return Material(
      color: color ?? scheme.surface,
      elevation: elevated ? 2 : 0,
      shadowColor: scheme.shadow,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
  }
}
