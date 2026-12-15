import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import 'models.dart';

/// Can this customer review the product right now (and what did they write)? Only asked for signed-in users.
final myProductReviewProvider = FutureProvider.family
    .autoDispose<MyProductReview, String>(
      (ref, productId) => ref.read(reviewRepositoryProvider).mine(productId),
      retry: (_, _) => null,
    );

/// Per order item: can it be reviewed yet, and the existing review.
final orderReviewStatusProvider = FutureProvider.family
    .autoDispose<List<OrderItemReview>, String>(
      (ref, orderId) => ref.read(reviewRepositoryProvider).orderStatus(orderId),
      retry: (_, _) => null,
    );
