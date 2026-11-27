import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'onboarding_store.dart';
import 'onboarding_widgets.dart';

/// Five-page first-launch introduction for vendors. Finishing or skipping it is remembered, so it is shown once.
/// Navigation controls live outside the artwork; the artwork carries its own heading and subtitle.
class VendorOnboardingScreen extends ConsumerStatefulWidget {
  const VendorOnboardingScreen({super.key});
  @override
  ConsumerState<VendorOnboardingScreen> createState() =>
      _VendorOnboardingScreenState();
}

class _VendorOnboardingScreenState
    extends ConsumerState<VendorOnboardingScreen> {
  static const _slide = Duration(milliseconds: 400);
  final _controller = PageController();
  int _index = 0;
  bool _precached = false;

  bool get _isLast => _index == onboardingPages.length - 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_precached) return;
    _precached = true;
    for (final p in onboardingPages) {
      precacheImage(AssetImage(p.image), context);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _goTo(int page) => _controller.animateToPage(
    page,
    duration: _slide,
    curve: Curves.easeOutCubic,
  );

  /// Skip and Get Started both end here: remember it, then hand over to the existing login/signup flow.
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
        // Keeps the fixed controls from overflowing at extreme accessibility font sizes.
        data: mq.copyWith(textScaler: mq.textScaler.clamp(maxScaleFactor: 1.3)),
        child: Scaffold(
          backgroundColor: OnboardingColors.backdrop,
          body: SafeArea(
            child: Column(
              children: [
                OnboardingSkipBar(visible: !_isLast, onSkip: _finish),
                Expanded(
                  child: PageView.builder(
                    controller: _controller,
                    itemCount: onboardingPages.length,
                    onPageChanged: (i) => setState(() => _index = i),
                    itemBuilder: (_, i) => _AnimatedPage(
                      controller: _controller,
                      index: i,
                      initialPage: _index,
                      child: OnboardingArtwork(data: onboardingPages[i]),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          OnboardingIndicator(
                            count: onboardingPages.length,
                            index: _index,
                          ),
                          const SizedBox(height: 16),
                          OnboardingPrimaryButton(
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Gentle scale and fade as a page slides in or out, driven by the swipe itself.
class _AnimatedPage extends StatelessWidget {
  const _AnimatedPage({
    required this.controller,
    required this.index,
    required this.initialPage,
    required this.child,
  });
  final PageController controller;
  final int index;
  final int initialPage;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      child: child,
      builder: (context, child) {
        final page = controller.hasClients && controller.position.haveDimensions
            ? controller.page ?? initialPage.toDouble()
            : initialPage.toDouble();
        final distance = (page - index).abs().clamp(0.0, 1.0);
        return Opacity(
          opacity: 1 - distance * 0.5,
          child: Transform.scale(scale: 1 - distance * 0.06, child: child),
        );
      },
    );
  }
}
