import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import 'onboarding_store.dart';

class _OnboardingPageData {
  const _OnboardingPageData({
    required this.image,
    required this.tag,
    required this.icon,
    required this.title,
    required this.description,
  });
  final String image;
  final String tag;
  final IconData icon;
  final String title;
  final String description;
}

const _pages = <_OnboardingPageData>[
  _OnboardingPageData(
    image: 'assets/images/onboarding/onboarding_1_find_your_cycle.jpg',
    tag: 'New & pre-owned',
    icon: Icons.pedal_bike_rounded,
    title: 'Find Your Perfect Cycle',
    description: 'Discover new and pre-owned bicycles for every ride.',
  ),
  _OnboardingPageData(
    image: 'assets/images/onboarding/onboarding_2_spare_parts.jpg',
    tag: 'Parts & accessories',
    icon: Icons.settings_suggest_rounded,
    title: 'Everything Your Cycle Needs',
    description:
        'Shop quality spare parts, accessories and cycling essentials in one place.',
  ),
  _OnboardingPageData(
    image: 'assets/images/onboarding/onboarding_3_expert_servicing.jpg',
    tag: 'Expert servicing',
    icon: Icons.build_circle_rounded,
    title: 'Expert Cycle Servicing',
    description:
        'Book professional repairs and maintenance to keep your cycle in perfect condition.',
  ),
  _OnboardingPageData(
    image: 'assets/images/onboarding/onboarding_4_doorstep_service.jpg',
    tag: 'Doorstep service',
    icon: Icons.local_shipping_rounded,
    title: 'Service at Your Doorstep',
    description:
        'Schedule convenient cycle pickup and delivery without leaving your home.',
  ),
];

/// How far the white sheet overlaps the bottom of the artwork.
const _sheetOverlap = 32.0;

/// Four-page first-launch introduction. Finishing or skipping it is remembered, so it is only ever shown once.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});
  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  static const _slide = Duration(milliseconds: 350);
  final _controller = PageController();
  int _index = 0;
  bool _imagesPrecached = false;

  bool get _isLast => _index == _pages.length - 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_imagesPrecached) return;
    _imagesPrecached = true;
    for (final p in _pages) {
      precacheImage(AssetImage(p.image), context);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _goTo(int page) =>
      _controller.animateToPage(page, duration: _slide, curve: Curves.easeOut);

  /// Skip and Get Started both end here: remember it, then hand over to the existing auth flow.
  Future<void> _finish() async {
    final router = GoRouter.of(context);
    await ref.read(onboardingCompletedProvider.notifier).complete();
    router.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final p = context.palette;
    return PopScope(
      canPop: _index == 0, // Android back steps to the previous page first
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goTo(_index - 1);
      },
      child: MediaQuery(
        // Keeps the fixed bottom controls from overflowing at extreme accessibility font sizes.
        data: mq.copyWith(textScaler: mq.textScaler.clamp(maxScaleFactor: 1.3)),
        child: Scaffold(
          backgroundColor: p.surface,
          body: Column(
            children: [
              // Artwork: fills whatever the sheet below leaves, and runs _sheetOverlap underneath it.
              Expanded(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      bottom: -_sheetOverlap,
                      child: PageView.builder(
                        controller: _controller,
                        itemCount: _pages.length,
                        onPageChanged: (i) {
                          HapticFeedback.selectionClick();
                          setState(() => _index = i);
                        },
                        itemBuilder: (_, i) => _OnboardingArtwork(
                          data: _pages[i],
                          index: i,
                          controller: _controller,
                        ),
                      ),
                    ),
                    Positioned(
                      top: mq.padding.top + 12,
                      left: 16,
                      child: _StepCounter(index: _index, count: _pages.length),
                    ),
                    Positioned(
                      top: mq.padding.top + 12,
                      right: 16,
                      child: AnimatedOpacity(
                        opacity: _isLast ? 0 : 1,
                        duration: const Duration(milliseconds: 200),
                        child: IgnorePointer(
                          ignoring: _isLast,
                          child: _SkipButton(onPressed: _finish),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Sheet: copy, progress and the call to action all live together so there is no dead space between them.
              DecoratedBox(
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(_sheetOverlap),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: .12),
                      blurRadius: 24,
                      offset: const Offset(0, -6),
                    ),
                  ],
                ),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    24,
                    28,
                    24,
                    mq.padding.bottom > 0 ? mq.padding.bottom : 20,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _CopyBlock(index: _index),
                          const SizedBox(height: 20),
                          _PageIndicator(
                            count: _pages.length,
                            index: _index,
                            onSelected: _goTo,
                          ),
                          const SizedBox(height: 12),
                          _PrimaryButton(
                            isLast: _isLast,
                            onPressed: _isLast
                                ? _finish
                                : () => _goTo(_index + 1),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full-bleed artwork with a gentle parallax: the picture drifts slower than the page, so swiping feels layered.
class _OnboardingArtwork extends StatelessWidget {
  const _OnboardingArtwork({
    required this.data,
    required this.index,
    required this.controller,
  });
  final _OnboardingPageData data;
  final int index;
  final PageController controller;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ColoredBox(
      color: p.primary.withValues(alpha: .08),
      child: ClipRect(
        child: LayoutBuilder(
          builder: (context, box) => AnimatedBuilder(
            animation: controller,
            builder: (context, child) {
              var d = 0.0;
              if (controller.hasClients && controller.position.haveDimensions) {
                d = (controller.page ?? index.toDouble()) - index;
              }
              return Transform.translate(
                offset: Offset(-d * box.maxWidth * .12, 0),
                child: Transform.scale(scale: 1.2, child: child),
              );
            },
            child: Image.asset(
              data.image,
              fit: BoxFit.cover,
              alignment: Alignment.center,
              filterQuality: FilterQuality.high,
              gaplessPlayback: true,
              excludeFromSemantics: true,
              frameBuilder: (_, child, frame, sync) => sync
                  ? child
                  : AnimatedOpacity(
                      opacity: frame == null ? 0 : 1,
                      duration: const Duration(milliseconds: 300),
                      child: child,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tag chip, title and description for the current page. Every page is laid out in a stack so the tallest one sets the
/// sheet height; the sheet therefore never jumps while the copy cross-fades.
class _CopyBlock extends StatelessWidget {
  const _CopyBlock({required this.index});
  final int index;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    return Stack(
      children: [
        for (var i = 0; i < _pages.length; i++)
          ExcludeSemantics(
            excluding: i != index,
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: i == index ? 1 : 0,
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOut,
                child: AnimatedSlide(
                  offset: i == index
                      ? Offset.zero
                      : Offset(i < index ? -.06 : .06, 0),
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  child: SizedBox(
                    width: double.infinity,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.fromLTRB(10, 6, 14, 6),
                          decoration: BoxDecoration(
                            color: p.primary.withValues(alpha: .1),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(_pages[i].icon, size: 16, color: p.primary),
                              const SizedBox(width: 6),
                              Text(
                                _pages[i].tag.toUpperCase(),
                                style: text.labelSmall?.copyWith(
                                  color: p.primary,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: .8,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        Semantics(
                          header: true,
                          child: Text(
                            _pages[i].title,
                            style: text.headlineSmall?.copyWith(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -.4,
                              color: p.ink,
                              height: 1.15,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _pages[i].description,
                          style: text.bodyLarge?.copyWith(
                            color: p.muted,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({required this.isLast, required this.onPressed});
  final bool isLast;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: p.primary.withValues(alpha: .35),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: FilledButton(
        key: const Key('onboarding-primary'),
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(56),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: .2,
          ),
        ),
        onPressed: onPressed,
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
      ),
    );
  }
}

/// "1 / 4" glass pill, top-left, mirroring the Skip pill on the right.
class _StepCounter extends StatelessWidget {
  const _StepCounter({required this.index, required this.count});
  final int index;
  final int count;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: .28),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '${index + 1}',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
              TextSpan(
                text: ' / $count',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .7),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          style: const TextStyle(fontSize: 13, letterSpacing: .3),
        ),
      ),
    );
  }
}

class _SkipButton extends StatelessWidget {
  const _SkipButton({required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: .92),
      elevation: 2,
      shadowColor: Colors.black.withValues(alpha: .25),
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('onboarding-skip'),
        onTap: onPressed,
        child: const Padding(
          padding: EdgeInsets.fromLTRB(18, 9, 12, 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Skip',
                style: TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              SizedBox(width: 2),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: AppColors.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PageIndicator extends StatelessWidget {
  const _PageIndicator({
    required this.count,
    required this.index,
    required this.onSelected,
  });
  final int count;
  final int index;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: 'Page ${index + 1} of $count',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < count; i++)
              // Padded so each dot is an easy tap target for jumping to that page.
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelected(i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 10,
                  ),
                  child: AnimatedContainer(
                    key: Key('onboarding-dot-$i'),
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOutCubic,
                    height: 8,
                    width: i == index ? 28 : 8,
                    decoration: BoxDecoration(
                      color: i == index
                          ? p.primary
                          : p.primary.withValues(alpha: .22),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
