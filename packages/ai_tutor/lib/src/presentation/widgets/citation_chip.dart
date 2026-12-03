import 'package:flutter/material.dart';
import 'package:campuslink_design_system/campuslink_design_system.dart';
import '../../domain/entities/ai_session.dart';

/// A compact chip that shows a page-number citation from a document.
/// Tapping it could navigate to the referenced page (future deep-link).
class CitationChip extends StatelessWidget {
  const CitationChip({
    super.key,
    required this.citation,
    this.onTap,
  });

  final Citation citation;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Tooltip(
        message: citation.excerpt,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: CampusColors.electricPurple.withOpacity(0.12),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: CampusColors.electricPurple.withOpacity(0.35),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.menu_book_rounded,
                  size: 12, color: CampusColors.electricPurple),
              const SizedBox(width: 4),
              Text(
                'ص ${citation.pageNumber}',
                style: TextStyle(
                  fontSize: 11,
                  color: CampusColors.electricPurple,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Wraps a list of citations into a horizontal scrollable row of chips.
class CitationRow extends StatelessWidget {
  const CitationRow({
    super.key,
    required this.citations,
    this.onCitationTap,
  });

  final List<Citation> citations;
  final void Function(Citation)? onCitationTap;

  @override
  Widget build(BuildContext context) {
    if (citations.isEmpty) return const SizedBox.shrink();

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: citations
            .map(
              (c) => Padding(
                padding: const EdgeInsets.only(right: 6),
                child: CitationChip(
                  citation: c,
                  onTap: onCitationTap != null ? () => onCitationTap!(c) : null,
                ),
              ),
            )
            .toList(),
      ),
    );
  }
}
