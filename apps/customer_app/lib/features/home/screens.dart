import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/common.dart';
import '../addresses/providers.dart';
import '../cart/providers.dart';
import '../categories/category_art.dart';
import '../notifications/providers.dart';
import '../products/models.dart';
import '../products/providers.dart';
import '../wishlist/providers.dart';

IconData kindIcon(String kind) => switch (kind) {
  'new_cycle' => Icons.pedal_bike,
  'used_cycle' => Icons.recycling,
  'spare_part' => Icons.settings_outlined,
  'accessory' => Icons.sports_motorsports_outlined,
  _ => Icons.category_outlined,
};

/// The one home banner (bundled artwork): opens the product list.
const _bannerAsset = 'assets/images/home/home_banner_main.jpg';
const _servicingBannerAsset = 'assets/images/home/home_banner_servicing.jpg';

/// Icon for a category tile: the reference's outlined style, chosen by the backend's category kind.
IconData _categoryIcon(String kind) => switch (kind) {
  'new_cycle' || 'used_cycle' => Icons.pedal_bike,
  'spare_part' => Icons.settings_outlined,
  'accessory' => Icons.sports_motorsports_outlined,
  _ => Icons.category_outlined,
};

Color _mint(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? context.palette.primary.withValues(alpha: .18)
    : const Color(0xFFE4F5EE);

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(authControllerProvider).me;
    final address = ref.watch(selectedAddressProvider);
    final first = (me?.profile.fullName ?? '').trim().split(' ').first;
    final p = context.palette;

    Future<void> refresh() async {
      ref.invalidate(rootCategoriesProvider);
      ref.invalidate(trendingCyclesProvider);
      ref.invalidate(latestProductsProvider);
      ref.invalidate(serviceCategoriesProvider);
      ref.invalidate(unreadCountProvider);
      await Future.wait([
        ref.read(cartProvider.notifier).reload(),
        ref.read(wishlistProvider.notifier).reload(),
        ref.read(addressesProvider.notifier).reload(),
      ]);
    }

    return Scaffold(
      backgroundColor: p.surface,
      appBar: AppBar(
        titleSpacing: AppSpacing.lg,
        toolbarHeight: 72,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              first.isEmpty ? 'Hello! 👋' : 'Hello, $first 👋',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 2),
            InkWell(
              onTap: () => context.push('/addresses'),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.location_on, size: 18, color: p.primary),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      address == null
                          ? 'Add a delivery address'
                          : '${address.city}, ${address.state}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const Icon(Icons.keyboard_arrow_down, size: 20),
                ],
              ),
            ),
          ],
        ),
        actions: const [
          NotificationsButton(dot: true),
          CartButton(),
          SizedBox(width: 8),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: refresh,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            const _SearchBar(),
            const _HomeBanner(),
            const _CategoryRow(),
            const _ServicesSection(),
            _ProductRow(
              title: 'Trending Cycles',
              provider: trendingCyclesProvider,
              onAction: () => context.push(
                '/products?type=new_cycle&title=${Uri.encodeComponent('Trending Cycles')}',
              ),
              badgeFor: (p) => p.isFeatured ? 'Featured' : null,
            ),
            _ProductRow(
              title: 'Latest arrivals',
              provider: latestProductsProvider,
              onAction: () => context.push(
                '/products?title=${Uri.encodeComponent('Latest arrivals')}',
              ),
              badgeFor: (_) => 'New Arrival',
            ),
          ],
        ),
      ),
    );
  }
}

/// Section title with the reference's green "View All →" link.
class _Header extends StatelessWidget {
  const _Header(this.title, {this.actionLabel = 'View All', this.onAction});
  final String title;
  final String actionLabel;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 26, AppSpacing.lg, 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
          ),
        ),
        if (onAction != null)
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onAction,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    actionLabel,
                    style: TextStyle(
                      color: context.palette.primary,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.arrow_forward,
                    size: 18,
                    color: context.palette.primary,
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

class _SearchBar extends StatelessWidget {
  const _SearchBar();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.lg,
      AppSpacing.sm,
      AppSpacing.lg,
      AppSpacing.lg,
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => context.push('/search'),
      child: Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: context.palette.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: context.palette.line, width: 1.2),
        ),
        child: Row(
          children: [
            const Icon(Icons.search, size: 26),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Search cycles, parts, accessories...',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: context.palette.muted, fontSize: 15),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The single banner under the search bar.
class _HomeBanner extends StatelessWidget {
  const _HomeBanner();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
    child: AspectRatio(
      aspectRatio: 1400 / 448, // the artwork's own ratio, so nothing is cropped
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: () => context.push('/products?title=Shop'),
          child: Image.asset(
            _bannerAsset,
            fit: BoxFit.cover,
            semanticLabel: 'Gear up, ride on. Shop now',
          ),
        ),
      ),
    ),
  );
}

class _CategoryRow extends ConsumerWidget {
  const _CategoryRow();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cats = ref.watch(rootCategoriesProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Header('Shop by Category', onAction: () => context.go('/categories')),
        cats.when(
          loading: () => const SizedBox(height: 96, child: LoadingView()),
          error: (e, _) => SizedBox(
            height: 120,
            child: ErrorView(
              e,
              onRetry: () => ref.invalidate(rootCategoriesProvider),
            ),
          ),
          data: (list) {
            if (list.isEmpty) {
              return Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Text(
                  'Categories will appear here once they are set up.',
                  style: TextStyle(color: context.palette.muted),
                ),
              );
            }
            // six tiles fill the row like the reference; more than six scroll sideways
            const gap = 10.0;
            final width = MediaQuery.sizeOf(context).width;
            final tile = ((width - 2 * AppSpacing.lg - 5 * gap) / 6).clamp(
              56.0,
              84.0,
            );
            return SizedBox(
              height: tile + 40 * textScaleBoost(context),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(width: gap),
                itemBuilder: (_, i) {
                  final c = list[i];
                  return InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => context.push(
                      '/products?categoryId=${c.id}&title=${Uri.encodeComponent(c.name)}',
                    ),
                    child: SizedBox(
                      width: tile,
                      child: Column(
                        children: [
                          _CategoryTileArt(c, size: tile),
                          const SizedBox(height: 8),
                          Text(
                            c.name,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            );
          },
        ),
      ],
    );
  }
}

class _ProductRow extends ConsumerWidget {
  const _ProductRow({
    required this.title,
    required this.provider,
    required this.onAction,
    this.badgeFor,
  });
  final String title;
  final FutureProvider<List<ProductSummary>> provider;
  final VoidCallback onAction;
  final String? Function(ProductSummary)? badgeFor;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(provider);
    return data.when(
      loading: () => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Header(title),
          const SizedBox(height: 120, child: LoadingView()),
        ],
      ),
      error: (e, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Header(title),
          SizedBox(
            height: 140,
            child: ErrorView(e, onRetry: () => ref.invalidate(provider)),
          ),
        ],
      ),
      data: (items) {
        if (items.isEmpty) {
          return const SizedBox.shrink(); // nothing to show yet: hide the section instead of faking items
        }
        // about two and a half cards across, so the next card peeks in as in the reference
        final cardWidth =
            ((MediaQuery.sizeOf(context).width - 2 * AppSpacing.lg - 24) / 2.5)
                .clamp(128.0, 200.0);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Header(title, onAction: onAction),
            SizedBox(
              height: 268 * textScaleBoost(context),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (_, i) => ProductCard(
                  items[i],
                  width: cardWidth,
                  badge: badgeFor?.call(items[i]),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// "Cycle Servicing & Repair": the doorstep pickup banner (bundled artwork), linking into the real services tab.
class _ServicesSection extends StatelessWidget {
  const _ServicesSection();
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _Header(
        'Cycle Servicing & Repair',
        actionLabel: 'Book Now',
        onAction: () => context.go('/services'),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        child: AspectRatio(
          aspectRatio: 3,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              onTap: () => context.go('/services'),
              child: Image.asset(
                _servicingBannerAsset,
                fit: BoxFit.cover,
                semanticLabel:
                    'Doorstep pickup and drop-off. We pick up your cycle, service or repair it, and deliver it back to you.',
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

/// The tile art for a category: the backend's image if the admin set one, else the bundled icon tile, else a Material icon.
class _CategoryTileArt extends StatelessWidget {
  const _CategoryTileArt(this.c, {required this.size});
  final Category c;
  final double size;
  @override
  Widget build(BuildContext context) {
    final asset = categoryIconAsset(c);
    if (c.imageUrl == null && asset != null) {
      return Image.asset(
        asset,
        width: size,
        height: size,
        fit: BoxFit.contain,
        excludeFromSemantics: true,
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: _mint(context),
        borderRadius: BorderRadius.circular(16),
      ),
      child: c.imageUrl != null
          ? AppNetworkImage(c.imageUrl, radius: 16, icon: _categoryIcon(c.kind))
          : Icon(
              _categoryIcon(c.kind),
              color: context.palette.primary,
              size: size * .5,
            ),
    );
  }
}
