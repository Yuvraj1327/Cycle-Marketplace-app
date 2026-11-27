import 'package:flutter/material.dart';

/// Onboarding-only palette, taken from the supplied artwork (teal, green, navy, white). The app theme is untouched.
class OnboardingColors {
  const OnboardingColors._();
  static const navy = Color(0xFF0B1B3A);
  static const green = Color(0xFF0E8F68);
  static const teal = Color(0xFF14B889);
  static const mint = Color(0xFFBFEBDD);
  static const backdrop = Color(0xFFF2FAF8);
}

/// One onboarding slide. The artwork already contains its heading and subtitle, so they are kept here only
/// as the accessibility description of the image and are never drawn a second time.
class OnboardingPageData {
  const OnboardingPageData({
    required this.image,
    required this.title,
    required this.subtitle,
  });
  final String image;
  final String title;
  final String subtitle;
}

const onboardingPages = <OnboardingPageData>[
  OnboardingPageData(
    image: 'assets/images/onboarding/onboarding_1_grow_cycle_business.png',
    title: 'Grow Your Cycle Business',
    subtitle: 'Take your business online.',
  ),
  OnboardingPageData(
    image: 'assets/images/onboarding/onboarding_2_manage_products.png',
    title: 'Manage Your Products Easily',
    subtitle: 'Your entire inventory, in one place.',
  ),
  OnboardingPageData(
    image: 'assets/images/onboarding/onboarding_3_manage_orders.png',
    title: 'Manage Orders Seamlessly',
    subtitle: 'Stay updated with every order.',
  ),
  OnboardingPageData(
    image: 'assets/images/onboarding/onboarding_4_grow_service_business.png',
    title: 'Grow Your Service Business',
    subtitle: 'Manage repairs with ease.',
  ),
  OnboardingPageData(
    image: 'assets/images/onboarding/onboarding_5_track_performance.png',
    title: 'Track Your Business Performance',
    subtitle: 'Know how your business is doing.',
  ),
];

/// Width / height of the supplied artwork (1024 x 1535/1536). The image is always shown at exactly this ratio.
const onboardingImageAspect = 1024 / 1535;

/// Shows one artwork complete: scaled to the largest size that fits the available box, never stretched or cropped.
class OnboardingArtwork extends StatelessWidget {
  const OnboardingArtwork({super.key, required this.data});
  final OnboardingPageData data;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Center(
        child: AspectRatio(
          aspectRatio: onboardingImageAspect,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              boxShadow: [
                BoxShadow(
                  color: OnboardingColors.green.withValues(alpha: .18),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: Image.asset(
                data.image,
                fit: BoxFit
                    .cover, // the box already has the image's own ratio, so nothing is cropped or stretched
                filterQuality: FilterQuality.high,
                gaplessPlayback: true,
                semanticLabel: '${data.title}. ${data.subtitle}',
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pagination dots: the current page is a wide pill.
class OnboardingIndicator extends StatelessWidget {
  const OnboardingIndicator({
    super.key,
    required this.count,
    required this.index,
  });
  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Page ${index + 1} of $count',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < count; i++)
              AnimatedContainer(
                key: Key('onboarding-dot-$i'),
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutCubic,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                height: 8,
                width: i == index ? 26 : 8,
                decoration: BoxDecoration(
                  color: i == index
                      ? OnboardingColors.green
                      : OnboardingColors.mint,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The Skip action. Always occupies its space (so nothing jumps) but is hidden and inert on the last page.
class OnboardingSkipBar extends StatelessWidget {
  const OnboardingSkipBar({
    super.key,
    required this.visible,
    required this.onSkip,
  });
  final bool visible;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: const EdgeInsets.only(right: 12),
          child: AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: const Duration(milliseconds: 200),
            child: IgnorePointer(
              ignoring: !visible,
              child: ExcludeSemantics(
                excluding: !visible,
                child: TextButton(
                  key: const Key('onboarding-skip'),
                  onPressed: onSkip,
                  style: TextButton.styleFrom(
                    foregroundColor: OnboardingColors.green,
                    minimumSize: const Size(64, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    textStyle: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  child: const Text('Skip'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The Next / Get Started button.
class OnboardingPrimaryButton extends StatelessWidget {
  const OnboardingPrimaryButton({
    super.key,
    required this.isLast,
    required this.onPressed,
  });
  final bool isLast;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      key: const Key('onboarding-primary'),
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: OnboardingColors.green,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: Row(
          key: ValueKey(isLast),
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(isLast ? 'Get Started' : 'Next'),
            const SizedBox(width: 8),
            const Icon(Icons.arrow_forward_rounded, size: 20),
          ],
        ),
      ),
    );
  }
}
