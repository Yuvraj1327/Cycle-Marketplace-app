from uuid import UUID

from fastapi import APIRouter, Depends, Query, status
from postgrest import SyncPostgrestClient

from app.api.v1.responses import E404, E409, E422, PROTECTED
from app.core.dependencies import CurrentUser, get_admin_db, get_public_db, require_customer
from app.schemas.review import MyProductReviewOut, OrderItemReviewOut, ProductReviewsOut, ReviewCreate, ReviewOut, ReviewUpdate
from app.services.review_service import ReviewService

router = APIRouter(tags=["Reviews"])
_NOTE = "**Protected - customer role.**"


def get_service(db: SyncPostgrestClient = Depends(get_public_db), admin_db: SyncPostgrestClient = Depends(get_admin_db)) -> ReviewService:
    return ReviewService(db, admin_db)


@router.get(
    "/products/{product_id}/reviews", response_model=ProductReviewsOut, summary="Ratings & reviews of a product",
    description="**Public.** Only reviews of THIS product, newest first, paginated (`page`, `limit` 1-50). `summary` is computed from the real reviews: average "
    "rating, review count and the 1-5 star distribution. Every review is a verified purchase (a delivered, paid order item). Reviewer names are "
    "shortened ('Asha K.'). 404 if the product is not publicly visible.",
    responses={**E404, **E422},
)
def product_reviews(product_id: UUID, page: int = Query(1, ge=1, le=10_000), limit: int = Query(10, ge=1, le=50), service: ReviewService = Depends(get_service)):
    return service.list_for_product(product_id, page, limit)


@router.get(
    "/products/{product_id}/reviews/mine", response_model=MyProductReviewOut, summary="My review / can I review this product?",
    description=_NOTE + " `review` is your own review of this product (or null); `eligible_order_item_id` is a delivered, paid, not-yet-reviewed order item "
    "of yours for this product (or null), i.e. whether to show 'Write a Review'.",
    responses={**PROTECTED, **E404, **E422},
)
def my_product_review(product_id: UUID, user: CurrentUser = Depends(require_customer), service: ReviewService = Depends(get_service)):
    return service.mine_for_product(user, product_id)


@router.get(
    "/orders/{order_id}/review-status", response_model=list[OrderItemReviewOut], summary="Review status of each item of my order",
    description=_NOTE + " Per order item: `can_review`, the reason when not, and your existing review. Another customer's order is a 404.",
    responses={**PROTECTED, **E404, **E422},
)
def order_review_status(order_id: UUID, user: CurrentUser = Depends(require_customer), service: ReviewService = Depends(get_service)):
    return service.order_status(user, order_id)


@router.post(
    "/reviews", response_model=ReviewOut, status_code=status.HTTP_201_CREATED, summary="Write a review",
    description=_NOTE + " Body: `order_item_id`, `rating` 1-5, `body` (3-2000 characters) and up to 2 `image_paths` already uploaded to Storage bucket "
    "`review-images` under `<your id>/<order_item_id>/`. The product comes from the order item. 409 `review_not_eligible` unless the item was delivered "
    "and paid (pending, cancelled, undelivered or unpaid orders are refused); 409 `review_exists` for a second review of the same item; 404 for an "
    "order item that is not yours.",
    responses={**PROTECTED, **E404, **E409, **E422},
)
def create_review(body: ReviewCreate, user: CurrentUser = Depends(require_customer), service: ReviewService = Depends(get_service)):
    return service.create(user, body)


@router.patch(
    "/reviews/{review_id}", response_model=ReviewOut, summary="Edit my review",
    description=_NOTE + " Only your own review (anyone else's is a 404). `rating`, `body` and `image_paths` (replaces the photo list) are optional; the "
    "product and order item never change.",
    responses={**PROTECTED, **E404, **E422},
)
def update_review(review_id: UUID, body: ReviewUpdate, user: CurrentUser = Depends(require_customer), service: ReviewService = Depends(get_service)):
    return service.update(user, review_id, body)
