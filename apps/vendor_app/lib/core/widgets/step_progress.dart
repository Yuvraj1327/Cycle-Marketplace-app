import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// "STEP 1 OF 2 · label" with a segmented progress bar, used across the sign-up -> business-details flow.
class StepProgress extends StatelessWidget {
  const StepProgress({
    super.key,
    required this.step,
    required this.total,
    this.label,
  });
  final int step, total;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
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
                  Text(
                    '  ·  $label',
                    style: TextStyle(
                      color: p.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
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
}
