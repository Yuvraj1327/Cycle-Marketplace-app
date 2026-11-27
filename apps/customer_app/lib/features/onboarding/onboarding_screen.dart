import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import 'onboarding_store.dart';

class _OnboardingPageData {
  const _OnboardingPageData({
    required this.image,
    required this.title,
    required this.description,
  });
  final String image;
  final String title;
  final String description;
}

const _pages = <_OnboardingPageData>[
  _OnboardingPageData(
    image: 'assets/images/onboarding/onboarding_1_find_your_cycle.jpg',
    title: 'Find Your Perfect Cycle',
    description: 'Discover new and pre-owned bicycles for every ride.',
  ),
  _OnboardingPageData(
    image: 'assets/images/onboarding/onboarding_2_spare_parts.jpg',
    title: 'Everything Your Cycle Needs',
    description:
        'Shop quality spare parts, accessories and cycling essentials in one place.',
  ),
  _OnboardingPageData(
    image: 'assets/images/onboarding/onboarding_3_expert_servicing.jpg',
    title: 'Expert Cycle Servicing',
    description:
        'Book professional repairs and maintenance to keep your cycle in perfect condition.',
  ),
  _OnboardingPageData(
    image: 'assets/images/onboarding/onboarding_4_doorstep_service.jpg',
    title: 'Service at Your Doorstep',
    description:
        'Schedule convenient cycle pickup and delivery without leaving your home.',
  ),
];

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
    return PopScope(
      canPop: _index == 0, // Android back steps to the previous page first
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goTo(_index - 1);
      },
      child: MediaQuery(
        // Keeps the fixed bottom controls from overflowing at extreme accessibility font sizes.
        data: mq.copyWith(textScaler: mq.textScaler.clamp(maxScaleFactor: 1.3)),
        child: Scaffold(
          backgroundColor: context.palette.surface,
          body: Column(
            children: [
              Expanded(
                child: Stack(
                  children: [
                    PageView.builder(
                      controller: _controller,
                      itemCount: _pages.length,
                      onPageChanged: (i) => setState(() => _index = i),
                      itemBuilder: (_, i) => _OnboardingPage(
                        data: _pages[i],
                        index: i,
                        controller: _controller,
                      ),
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
              Padding(
                padding: EdgeInsets.fromLTRB(
                  24,
                  4,
                  24,
                  mq.padding.bottom > 0 ? mq.padding.bottom : 20,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _PageIndicator(
                          count: _pages.length,
                          index: _index,
                          onSelected: _goTo,
                        ),
                        const SizedBox(height: 20),
                        FilledButton(
                          key: const Key('onboarding-primary'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(54),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          onPressed: _isLast
                              ? _finish
                              : () => _goTo(_index + 1),
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            child: Row(
                              key: ValueKey(_isLast),
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(_isLast ? 'Get Started' : 'Next'),
                                const SizedBox(width: 8),
                                const Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 20,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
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

/// Width / height of the supplied artwork (1086 x 1448).
const _artworkAspect = 1086 / 1448;

/// Room the title + description always get; the artwork takes whatever is left (up to its own height).
const _textMinHeight = 190.0;

class _OnboardingPage extends StatelessWidget {
  const _OnboardingPage({
    required this.data,
    required this.index,
    required this.controller,
  });
  final _OnboardingPageData data;
  final int index;
  final PageController controller;

  /// How far this page is from being the current one: 0 when centred, +-1 when a full page away.
  double get _delta {
    if (!controller.hasClients || !controller.position.haveDimensions) {
      return 0;
    }
    return (controller.page ?? index.toDouble()) - index;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, box) {
        // Show the artwork at its own ratio so the bike is never cropped; on short screens it shrinks to leave room for text.
        final ideal = box.maxWidth / _artworkAspect;
        final imageHeight = math.min(
          ideal,
          math.max(box.maxHeight - _textMinHeight, box.maxHeight * .5),
        );
        return Column(
          children: [
            SizedBox(
              height: imageHeight,
              width: double.infinity,
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(32),
                ),
                child: ColoredBox(
                  color: p.primary.withValues(alpha: .08),
                  child: Image.asset(
                    data.image,
                    fit: BoxFit.cover,
                    alignment: Alignment.bottomCenter,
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
            Expanded(
              child: LayoutBuilder(
                builder: (context, area) => SingleChildScrollView(
                  physics: const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(28, 16, 28, 8),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: area.maxHeight - 24),
                    // The copy fades and drifts as the page is dragged, so it reads as a calm hand-over.
                    child: AnimatedBuilder(
                      animation: controller,
                      builder: (context, child) {
                        final d = _delta;
                        return Opacity(
                          opacity: (1 - d.abs() * 1.6).clamp(0.0, 1.0),
                          child: Transform.translate(
                            offset: Offset(d * 48, 0),
                            child: child,
                          ),
                        );
                      },
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 480),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Semantics(
                                header: true,
                                child: Text(
                                  data.title,
                                  textAlign: TextAlign.center,
                                  style: text.headlineSmall?.copyWith(
                                    fontSize: 27,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -.3,
                                    color: p.primary,
                                    height: 1.2,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                data.description,
                                textAlign: TextAlign.center,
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
              ),
            ),
          ],
        );
      },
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
          padding: EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          child: Text(
            'Skip',
            style: TextStyle(
              color: AppColors.primary,
              fontWeight: FontWeight.w700,
              fontSize: 14,
            ),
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
