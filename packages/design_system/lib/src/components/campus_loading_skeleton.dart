import 'package:flutter/material.dart';

/// Lightweight shimmer placeholder (no third-party dependency).
///
/// Respects the platform "disable animations" accessibility flag, in which case
/// it renders a static neutral block.
class CampusLoadingSkeleton extends StatefulWidget {
  const CampusLoadingSkeleton({
    this.width = double.infinity,
    this.height = 14,
    this.borderRadius = 8,
    this.shape = BoxShape.rectangle,
    super.key,
  });

  final double width;
  final double height;
  final double borderRadius;
  final BoxShape shape;

  @override
  State<CampusLoadingSkeleton> createState() => _CampusLoadingSkeletonState();
}

class _CampusLoadingSkeletonState extends State<CampusLoadingSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final base = scheme.surfaceContainerHighest;
    final highlight = Color.alphaBlend(
      scheme.onSurface.withValues(alpha: 0.06),
      base,
    );

    final radius = widget.shape == BoxShape.circle
        ? null
        : BorderRadius.circular(widget.borderRadius);

    if (MediaQuery.disableAnimationsOf(context)) {
      return Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: base,
          shape: widget.shape,
          borderRadius: radius,
        ),
      );
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            shape: widget.shape,
            borderRadius: radius,
            gradient: LinearGradient(
              begin: Alignment(-1 + 2 * _controller.value, 0),
              end: Alignment(1 - 2 * _controller.value, 0),
              colors: <Color>[base, highlight, base],
            ),
          ),
        );
      },
    );
  }
}
