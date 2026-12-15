import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/common.dart';
import 'models.dart';
import 'providers.dart';

/// Product-page recommendations (Related Products / More from This Category / Similar Products).
/// Everything comes from GET /products/{id}/recommendations; a section with no products is not drawn, and a failure never blocks the page.
class ProductRecommendationsSection extends ConsumerWidget {
  const ProductRecommendationsSection({super.key, required this.productId});
  final String productId;

  static String _list(String title, {String? categoryId, String? type}) {
    final q = <String, String>{
      'title': title,
      'categoryId': ?categoryId,
      if (categoryId == null) 'type': ?type,
    };
    return Uri(path: '/products', queryParameters: q).toString();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(productRecommendationsProvider(productId));
    return data.when(
      loading: () => const _RecommendationsSkeleton(),
      error: (e, _) => Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.xl,
          AppSpacing.lg,
          0,
        ),
        child: Row(
          children: [
            Icon(Icons.info_outline, size: 18, color: context.palette.muted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Couldn\'t load recommendations.',
                style: TextStyle(color: context.palette.muted),
              ),
            ),
            TextButton(
              onPressed: () =>
                  ref.invalidate(productRecommendationsProvider(productId)),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
      data: (r) {
        if (r.isEmpty) return const SizedBox.shrink();
        final cat = r.category, root = r.rootCategory ?? r.category;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Row(
              title: 'Related Products',
              items: r.related,
              onViewAll: cat == null
                  ? null
                  : () => context.push(
                      _list('Related Products', categoryId: cat.id),
                    ),
            ),
            _Row(
              title: root == null
                  ? 'More from This Category'
                  : 'More from ${root.name}',
              items: r.moreFromCategory,
              onViewAll: root == null
                  ? null
                  : () => context.push(_list(root.name, categoryId: root.id)),
            ),
            _Row(
              title: 'Similar Products',
              items: r.similar,
              onViewAll: r.productType.isEmpty
                  ? null
                  : () => context.push(
                      _list('Similar Products', type: r.productType),
                    ),
            ),
          ],
        );
      },
    );
  }
}

double _cardWidth(BuildContext context) =>
    ((MediaQuery.sizeOf(context).width - 2 * AppSpacing.lg - 24) / 2.5).clamp(
      128.0,
      200.0,
    );

class _Title extends StatelessWidget {
  const _Title(this.title, {this.onViewAll});
  final String title;
  final VoidCallback? onViewAll;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 24, AppSpacing.lg, 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          ),
        ),
        if (onViewAll != null)
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onViewAll,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'View All',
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

class _Row extends StatelessWidget {
  const _Row({required this.title, required this.items, this.onViewAll});
  final String title;
  final List<ProductSummary> items;
  final VoidCallback? onViewAll;
  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final w = _cardWidth(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Title(title, onViewAll: onViewAll),
        SizedBox(
          height: 268 * textScaleBoost(context),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, i) => ProductCard(items[i], width: w),
          ),
        ),
      ],
    );
  }
}

/// Placeholder shown while the recommendations load: one row of grey cards under a grey title.
class _RecommendationsSkeleton extends StatelessWidget {
  const _RecommendationsSkeleton();
  @override
  Widget build(BuildContext context) {
    final c = context.palette.line.withValues(alpha: .6);
    final w = _cardWidth(context);
    Widget box(double width, double height, {double radius = 6}) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: c,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
    return Semantics(
      label: 'Loading recommendations',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              24,
              AppSpacing.lg,
              10,
            ),
            child: box(180, 22),
          ),
          SizedBox(
            height: 268 * textScaleBoost(context),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              itemCount: 3,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (_, _) => SizedBox(
                width: w,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: box(w, double.infinity, radius: 14)),
                    const SizedBox(height: 10),
                    box(w * .9, 14),
                    const SizedBox(height: 6),
                    box(w * .5, 14),
                    const SizedBox(height: 14),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
