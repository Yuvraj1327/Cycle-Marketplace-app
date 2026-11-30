import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// "STEP 1 OF 2 · label" with a segmented progress bar, used across the sign-up -> business-details flow.
class StepProgress extends StatelessWidget {
  const StepProgress({
    super.key,
    required this.step,
    required this.total,
    this.label,
    this.bold = false,
  });
  final int step, total;
  final String? label;

  /// Sentence-case "Step 2 of 2 · label" with thicker, fully rounded bars (the business-details look).
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (bold) return _buildBold(context);
    return Semantics(
      label: 'Step $step of $total',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'STEP $step OF $total',
                  style: TextStyle(
                    color: p.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .8,
                  ),
                ),
                if (label != null)
                  Flexible(
                    child: Text(
                      '  ·  $label',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (var i = 1; i <= total; i++) ...[
                  Expanded(
                    child: Container(
                      height: 5,
                      decoration: BoxDecoration(
                        color: i <= step ? p.primary : p.line,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  if (i < total) const SizedBox(width: 6),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBold(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: 'Step $step of $total',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: 'Step $step of $total',
                    style: TextStyle(
                      color: p.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (label != null)
                    TextSpan(
                      text: '  ·  $label',
                      style: TextStyle(
                        color: p.ink.withValues(alpha: .72),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                for (var i = 1; i <= total; i++) ...[
                  Expanded(
                    child: Container(
                      height: 7,
                      decoration: BoxDecoration(
                        color: i <= step ? p.primary : p.line,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  if (i < total) const SizedBox(width: 5),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
