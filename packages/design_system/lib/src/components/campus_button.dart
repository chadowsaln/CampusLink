import 'package:flutter/material.dart';

enum CampusButtonVariant { primary, secondary, outline, ghost, danger }

enum CampusButtonSize { small, medium, large }

/// Brand-aligned button with loading and icon support.
class CampusButton extends StatelessWidget {
  const CampusButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.variant = CampusButtonVariant.primary,
    this.size = CampusButtonSize.medium,
    this.isLoading = false,
    this.expands = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final CampusButtonVariant variant;
  final CampusButtonSize size;
  final bool isLoading;
  final bool expands;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final effectiveOnPressed = isLoading ? null : onPressed;

    final (double height, EdgeInsets padding, double fontSize) = switch (size) {
      CampusButtonSize.small => (
        40.0,
        const EdgeInsets.symmetric(horizontal: 14),
        13.0,
      ),
      CampusButtonSize.medium => (
        48.0,
        const EdgeInsets.symmetric(horizontal: 20),
        14.0,
      ),
      CampusButtonSize.large => (
        56.0,
        const EdgeInsets.symmetric(horizontal: 24),
        16.0,
      ),
    };

    final foreground = switch (variant) {
      CampusButtonVariant.primary => scheme.onPrimary,
      CampusButtonVariant.secondary => scheme.onSecondaryContainer,
      CampusButtonVariant.outline ||
      CampusButtonVariant.ghost => scheme.primary,
      CampusButtonVariant.danger => scheme.onError,
    };

    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );

    final content = Row(
      mainAxisSize: expands ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        if (isLoading)
          SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              valueColor: AlwaysStoppedAnimation<Color>(foreground),
            ),
          )
        else if (icon != null)
          Icon(icon, size: 18, color: foreground),
        if (isLoading || icon != null) const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelLarge?.copyWith(
              color: foreground,
              fontSize: fontSize,
            ),
          ),
        ),
      ],
    );

    final minimumSize = Size(expands ? double.infinity : 0, height);

    return switch (variant) {
      CampusButtonVariant.primary => FilledButton(
        onPressed: effectiveOnPressed,
        style: FilledButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          minimumSize: minimumSize,
          padding: padding,
          shape: shape,
        ),
        child: content,
      ),
      CampusButtonVariant.secondary => FilledButton.tonal(
        onPressed: effectiveOnPressed,
        style: FilledButton.styleFrom(
          backgroundColor: scheme.secondaryContainer,
          foregroundColor: scheme.onSecondaryContainer,
          minimumSize: minimumSize,
          padding: padding,
          shape: shape,
        ),
        child: content,
      ),
      CampusButtonVariant.outline => OutlinedButton(
        onPressed: effectiveOnPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: scheme.primary,
          minimumSize: minimumSize,
          padding: padding,
          shape: shape,
          side: BorderSide(color: scheme.outline),
        ),
        child: content,
      ),
      CampusButtonVariant.ghost => TextButton(
        onPressed: effectiveOnPressed,
        style: TextButton.styleFrom(
          foregroundColor: scheme.primary,
          minimumSize: minimumSize,
          padding: padding,
          shape: shape,
        ),
        child: content,
      ),
      CampusButtonVariant.danger => FilledButton(
        onPressed: effectiveOnPressed,
        style: FilledButton.styleFrom(
          backgroundColor: scheme.error,
          foregroundColor: scheme.onError,
          minimumSize: minimumSize,
          padding: padding,
          shape: shape,
        ),
        child: content,
      ),
    };
  }
}
