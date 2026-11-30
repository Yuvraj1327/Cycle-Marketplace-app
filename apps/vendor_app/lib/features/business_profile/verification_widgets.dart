import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Big status badge + headline + explanation on a softly tinted panel.
class StatusHero extends StatelessWidget {
  const StatusHero({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.body,
  });
  final IconData icon;
  final Color color;
  final String title, body;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: .14), color.withValues(alpha: .03)],
        ),
        border: Border.all(color: color.withValues(alpha: .18)),
      ),
      child: Column(
        children: [
          // Two concentric discs make the icon read as a badge rather than a bare glyph.
          Container(
            width: 112,
            height: 112,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: .10),
            ),
            child: Container(
              width: 80,
              height: 80,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: p.surface,
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: .25),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Icon(icon, size: 40, color: color),
            ),
          ),
          const SizedBox(height: 18),
          Semantics(
            header: true,
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -.3,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            body,
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted, height: 1.45, fontSize: 15),
          ),
        ],
      ),
    );
  }
}

enum ProgressState { done, current, failed, todo }

class TimelineStep {
  const TimelineStep(this.title, this.subtitle, this.state);
  final String title, subtitle;
  final ProgressState state;
}

/// Vertical progress list: where the application is on the way to selling.
class VerificationTimeline extends StatelessWidget {
  const VerificationTimeline({super.key, required this.steps, this.accent});
  final List<TimelineStep> steps;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      children: [
        for (var i = 0; i < steps.length; i++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 28,
                  child: Column(
                    children: [
                      _Node(steps[i].state, accent ?? p.primary),
                      if (i < steps.length - 1)
                        Expanded(
                          child: Container(
                            width: 2,
                            margin: const EdgeInsets.symmetric(vertical: 2),
                            color: steps[i].state == ProgressState.done
                                ? AppColors.success.withValues(alpha: .5)
                                : p.line,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      bottom: i < steps.length - 1 ? 18 : 0,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          steps[i].title,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: steps[i].state == ProgressState.todo
                                ? p.muted
                                : null,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          steps[i].subtitle,
                          style: TextStyle(
                            color: switch (steps[i].state) {
                              ProgressState.current => accent ?? p.primary,
                              ProgressState.failed => AppColors.danger,
                              _ => p.muted,
                            },
                            fontSize: 13,
                            fontWeight:
                                steps[i].state == ProgressState.current ||
                                    steps[i].state == ProgressState.failed
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Node extends StatelessWidget {
  const _Node(this.state, this.accent);
  final ProgressState state;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const size = 26.0;
    return switch (state) {
      ProgressState.done => const _Dot(
        size,
        AppColors.success,
        Icons.check_rounded,
      ),
      ProgressState.failed => const _Dot(
        size,
        AppColors.danger,
        Icons.close_rounded,
      ),
      ProgressState.current => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: accent.withValues(alpha: .15),
          border: Border.all(color: accent, width: 2),
        ),
        child: Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(shape: BoxShape.circle, color: accent),
        ),
      ),
      ProgressState.todo => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: p.line, width: 2),
        ),
      ),
    };
  }
}

class _Dot extends StatelessWidget {
  const _Dot(this.size, this.color, this.icon);
  final double size;
  final Color color;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
    child: Icon(icon, size: 16, color: Colors.white),
  );
}

/// Small coloured pill, e.g. the verification status.
class StatusPill extends StatelessWidget {
  const StatusPill(this.label, this.color, {super.key});
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      label,
      style: TextStyle(
        color: color,
        fontSize: 12.5,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

/// A titled card that groups related form fields: soft icon tile, bold title (optional red `*`), optional subtitle.
class FormSection extends StatelessWidget {
  const FormSection({
    super.key,
    required this.icon,
    required this.title,
    required this.child,
    this.subtitle,
    this.required = false,
    this.subtitleBelow = false,
  });
  final IconData icon;
  final String title;
  final String? subtitle;

  /// Adds the red required marker after the title.
  final bool required;

  /// Puts the subtitle under the whole header row instead of beside the icon.
  final bool subtitleBelow;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final sub = subtitle == null
        ? null
        : Text(
            subtitle!,
            style: TextStyle(color: p.muted, fontSize: 14.5, height: 1.3),
          );
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: p.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: p.primary.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 23, color: p.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: title),
                            if (required)
                              const TextSpan(
                                text: ' *',
                                style: TextStyle(color: AppColors.danger),
                              ),
                          ],
                        ),
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              fontWeight: FontWeight.w800,
                              fontSize: 18,
                            ),
                      ),
                    ),
                    if (sub != null && !subtitleBelow) ...[
                      const SizedBox(height: 2),
                      sub,
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (sub != null && subtitleBelow) ...[
            const SizedBox(height: 10),
            sub,
          ],
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}
