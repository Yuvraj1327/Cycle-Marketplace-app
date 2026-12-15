import '../../core/api/api_client.dart';
import '../../core/utils/json.dart';
import 'models.dart';

class ReviewRepository {
  ReviewRepository(this._api);
  final ApiClient _api;

  Future<ProductReviewsPage> forProduct(
    String productId,
    int page, {
    int limit = 5,
  }) async => ProductReviewsPage.fromJson(
    await _api.get(
      '/products/$productId/reviews',
      query: {'page': page, 'limit': limit},
      auth: false,
    ),
  );

  Future<MyProductReview> mine(String productId) async =>
      MyProductReview.fromJson(
        asMap(await _api.get('/products/$productId/reviews/mine')),
      );

  Future<List<OrderItemReview>> orderStatus(String orderId) async => asMapList(
    await _api.get('/orders/$orderId/review-status'),
  ).map(OrderItemReview.fromJson).toList();

  Future<Review> create({
    required String orderItemId,
    required int rating,
    required String body,
    required List<String> imagePaths,
  }) async => Review.fromJson(
    asMap(
      await _api.post(
        '/reviews',
        body: {
          'order_item_id': orderItemId,
          'rating': rating,
          'body': body,
          'image_paths': imagePaths,
        },
      ),
    ),
  );

  Future<Review> update(
    String reviewId, {
    required int rating,
    required String body,
    required List<String> imagePaths,
  }) async => Review.fromJson(
    asMap(
      await _api.patch(
        '/reviews/$reviewId',
        body: {'rating': rating, 'body': body, 'image_paths': imagePaths},
      ),
    ),
  );
}
