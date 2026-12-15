import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/paged_controller.dart';
import '../../core/providers.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import 'models.dart';
import 'providers.dart';
import 'widgets.dart';

/// "Ratings & Reviews" on the product page: average, count, star distribution, the customers' reviews of THIS product (with photos, date and a
/// Verified Purchase badge) and a "Load more" button. "Write a Review" appears only when the backend says the customer has a delivered, paid,
/// not-yet-reviewed order item for this product.
class ProductReviewsSection extends ConsumerStatefulWidget {
  const ProductReviewsSection({
    super.key,
    required this.productId,
    required this.productName,
    this.imageUrl,
  });
  final String productId, productName;
  final String? imageUrl;
  @override
  ConsumerState<ProductReviewsSection> createState() =>
      _ProductReviewsSectionState();
}

class _ProductReviewsSectionState extends ConsumerState<ProductReviewsSection> {
  late PagedController<Review> _paged;
  RatingSummary _summary = const RatingSummary();

  @override
  void initState() {
    super.initState();
    _paged = PagedController((page) async {
      final r = await ref
          .read(reviewRepositoryProvider)
          .forProduct(widget.productId, page);
      _summary = r.summary;
      return r.page;
    })..addListener(_rebuild);
    _paged.loadMore();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _paged
      ..removeListener(_rebuild)
      ..dispose();
    super.dispose();
  }

  Future<void> _openEditor(ReviewTarget target) async {
    final done = await context.push<bool>('/review', extra: target);
    if (done == true && mounted) {
      await _paged.refresh();
      ref.invalidate(myProductReviewProvider(widget.productId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final signedIn = ref.watch(currentUserIdProvider) != null;
    final mine = signedIn
        ? ref.watch(myProductReviewProvider(widget.productId)).asData?.value
        : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 24, AppSpacing.lg, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Ratings & Reviews',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          if (_paged.isInitialLoading)
            const _ReviewsSkeleton()
          else if (_paged.error != null && _paged.items.isEmpty)
            Row(
              children: [
                Icon(Icons.info_outline, size: 18, color: p.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "Couldn't load reviews.",
                    style: TextStyle(color: p.muted),
                  ),
                ),
                TextButton(
                  onPressed: _paged.refresh,
                  child: const Text('Retry'),
                ),
              ],
            )
          else ...[
            if (_summary.count > 0) _SummaryCard(_summary) else _NoReviews(),
            if (mine != null && mine.canWrite) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  icon: const Icon(Icons.rate_review_outlined),
                  label: const Text('Write a Review'),
                  onPressed: () => _openEditor(
                    ReviewTarget(
                      orderItemId: mine.orderItemId!,
                      productName: widget.productName,
                      imageUrl: widget.imageUrl,
                    ),
                  ),
                ),
              ),
            ],
            if (mine?.review case final r?) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Edit your review'),
                onPressed: () => _openEditor(
                  ReviewTarget(
                    orderItemId: r.orderItemId,
                    productName: widget.productName,
                    imageUrl: widget.imageUrl,
                    existing: r,
                  ),
                ),
              ),
            ],
            for (final r in _paged.items) ...[
              const Divider(height: 28),
              ReviewTile(r),
            ],
            if (_paged.hasMore || _paged.loading && _paged.items.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Center(
                  child: OutlinedButton(
                    onPressed: _paged.loading ? null : _paged.loadMore,
                    child: _paged.loading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            _paged.error != null
                                ? 'Retry'
                                : 'Load more reviews',
                          ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _NoReviews extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Icon(Icons.star_outline_rounded, color: context.palette.muted),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'No reviews yet. Customers who received this product can rate it.',
              style: TextStyle(color: context.palette.muted),
            ),
          ),
        ],
      ),
    ),
  );
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard(this.s);
  final RatingSummary s;
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  s.average.toStringAsFixed(1),
                  style: const TextStyle(
                    fontSize: 38,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                StarRating(s.average, size: 16),
                const SizedBox(height: 4),
                Text(
                  '${s.count} review${s.count == 1 ? '' : 's'}',
                  style: TextStyle(color: p.muted, fontSize: 12),
                ),
              ],
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                children: [
                  for (var star = 5; star >= 1; star--)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 14,
                            child: Text(
                              '$star',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          const Icon(
                            Icons.star_rounded,
                            size: 12,
                            color: Color(0xFFF2A91E),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                minHeight: 6,
                                value: s.count == 0
                                    ? 0
                                    : s.countFor(star) / s.count,
                                backgroundColor: p.line,
                                color: p.primary,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 28,
                            child: Text(
                              '${s.countFor(star)}',
                              textAlign: TextAlign.end,
                              style: TextStyle(fontSize: 12, color: p.muted),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One customer review: name, Verified Purchase badge, stars, date, text and photos.
class ReviewTile extends StatelessWidget {
  const ReviewTile(this.review, {super.key});
  final Review review;
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: p.line,
              child: Text(
                review.reviewerName.isEmpty
                    ? '?'
                    : review.reviewerName[0].toUpperCase(),
                style: TextStyle(color: p.primary, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                review.reviewerName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            StarRating(review.rating.toDouble(), size: 16),
            Text(
              dateShort(review.createdAt) + (review.edited ? ' · Edited' : ''),
              style: TextStyle(color: p.muted, fontSize: 12),
            ),
            if (review.verifiedPurchase)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.verified_outlined,
                    size: 14,
                    color: AppColors.success,
                  ),
                  const SizedBox(width: 3),
                  const Text(
                    'Verified Purchase',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.success,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(review.body, style: const TextStyle(height: 1.4)),
        if (review.images.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final i in review.images)
                GestureDetector(
                  onTap: () => showPhoto(context, i.url),
                  child: SizedBox(
                    width: 84,
                    height: 84,
                    child: AppNetworkImage(i.url, radius: 10),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _ReviewsSkeleton extends StatelessWidget {
  const _ReviewsSkeleton();
  @override
  Widget build(BuildContext context) {
    final c = context.palette.line.withValues(alpha: .6);
    Widget bar(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: c,
        borderRadius: BorderRadius.circular(6),
      ),
    );
    return Semantics(
      label: 'Loading reviews',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          bar(double.infinity, 96),
          const SizedBox(height: 18),
          bar(120, 14),
          const SizedBox(height: 8),
          bar(180, 12),
          const SizedBox(height: 8),
          bar(double.infinity, 12),
          const SizedBox(height: 6),
          bar(240, 12),
        ],
      ),
    );
  }
}

/// Order Details: the "Write a Review" / "Edit review" action under one delivered item.
class OrderItemReviewAction extends ConsumerWidget {
  const OrderItemReviewAction({
    super.key,
    required this.orderId,
    required this.orderItemId,
    required this.productName,
    this.imageUrl,
  });
  final String orderId, orderItemId, productName;
  final String? imageUrl;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(orderReviewStatusProvider(orderId)).asData?.value;
    final item = status?.where((s) => s.orderItemId == orderItemId).firstOrNull;
    if (item == null || (item.review == null && !item.canReview)) {
      return const SizedBox.shrink();
    }
    Future<void> open() async {
      final done = await context.push<bool>(
        '/review',
        extra: ReviewTarget(
          orderItemId: orderItemId,
          productName: productName,
          imageUrl: imageUrl,
          existing: item.review,
        ),
      );
      if (done == true) ref.invalidate(orderReviewStatusProvider(orderId));
    }

    final r = item.review;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (r != null)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                StarRating(r.rating.toDouble(), size: 16),
                const SizedBox(width: 6),
                const Text('Your review', style: TextStyle(fontSize: 12)),
              ],
            ),
          TextButton.icon(
            onPressed: open,
            icon: Icon(
              r == null ? Icons.rate_review_outlined : Icons.edit_outlined,
              size: 18,
            ),
            label: Text(r == null ? 'Write a Review' : 'Edit review'),
          ),
        ],
      ),
    );
  }
}
