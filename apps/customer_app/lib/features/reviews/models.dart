import '../../core/models/paged.dart';
import '../../core/utils/json.dart';

class ReviewImage {
  const ReviewImage({required this.path, required this.url});
  final String path, url;
  factory ReviewImage.fromJson(Map<String, dynamic> j) =>
      ReviewImage(path: j['path'] as String, url: j['url'] as String);
}

class Review {
  const Review({
    required this.id,
    required this.productId,
    required this.orderItemId,
    required this.rating,
    required this.body,
    required this.images,
    required this.reviewerName,
    required this.verifiedPurchase,
    required this.edited,
    this.createdAt,
  });
  final String id, productId, orderItemId, body, reviewerName;
  final int rating;
  final List<ReviewImage> images;
  final bool verifiedPurchase, edited;
  final DateTime? createdAt;

  factory Review.fromJson(Map<String, dynamic> j) => Review(
    id: j['id'] as String,
    productId: j['product_id'] as String,
    orderItemId: j['order_item_id'] as String,
    rating: asInt(j['rating']),
    body: (j['body'] as String?) ?? '',
    images: asMapList(j['images']).map(ReviewImage.fromJson).toList(),
    reviewerName: (j['reviewer_name'] as String?) ?? 'Customer',
    verifiedPurchase: j['verified_purchase'] != false,
    edited: j['edited'] == true,
    createdAt: asDate(j['created_at']),
  );
}

/// Average / count / 1-5 star distribution, computed by the backend from the real reviews.
class RatingSummary {
  const RatingSummary({
    this.average = 0,
    this.count = 0,
    this.distribution = const {},
  });
  final double average;
  final int count;
  final Map<int, int> distribution;

  int countFor(int stars) => distribution[stars] ?? 0;

  factory RatingSummary.fromJson(Object? json) {
    final j = asMap(json);
    final d = asMap(j['distribution']);
    return RatingSummary(
      average: asDouble(j['average_rating']),
      count: asInt(j['review_count']),
      distribution: {for (var s = 1; s <= 5; s++) s: asInt(d['$s'])},
    );
  }
}

class ProductReviewsPage {
  const ProductReviewsPage(this.page, this.summary);
  final Paged<Review> page;
  final RatingSummary summary;
  factory ProductReviewsPage.fromJson(Object? json) => ProductReviewsPage(
    Paged.fromJson(json, Review.fromJson),
    RatingSummary.fromJson(asMap(json)['summary']),
  );
}

/// What the signed-in customer can do about one product ("Write a Review" is shown only when [orderItemId] is set).
class MyProductReview {
  const MyProductReview({this.review, this.orderItemId});
  final Review? review;
  final String? orderItemId;
  bool get canWrite => review == null && orderItemId != null;
  factory MyProductReview.fromJson(Map<String, dynamic> j) => MyProductReview(
    review: j['review'] is Map ? Review.fromJson(asMap(j['review'])) : null,
    orderItemId: asStringOrNull(j['eligible_order_item_id']),
  );
}

class OrderItemReview {
  const OrderItemReview({
    required this.orderItemId,
    required this.productName,
    required this.canReview,
    this.reason,
    this.review,
  });
  final String orderItemId, productName;
  final bool canReview;
  final String? reason;
  final Review? review;
  factory OrderItemReview.fromJson(Map<String, dynamic> j) => OrderItemReview(
    orderItemId: j['order_item_id'] as String,
    productName: (j['product_name'] as String?) ?? '',
    canReview: j['can_review'] == true,
    reason: asStringOrNull(j['reason']),
    review: j['review'] is Map ? Review.fromJson(asMap(j['review'])) : null,
  );
}

/// Everything the write/edit screen needs. [existing] set = editing.
class ReviewTarget {
  const ReviewTarget({
    required this.orderItemId,
    required this.productName,
    this.imageUrl,
    this.existing,
  });
  final String orderItemId, productName;
  final String? imageUrl;
  final Review? existing;
}
