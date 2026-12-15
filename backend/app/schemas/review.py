from datetime import datetime
from typing import Annotated
from uuid import UUID

from pydantic import BaseModel, Field, StringConstraints, field_validator

from app.schemas.common import Page, StrictModel

ReviewText = Annotated[str, StringConstraints(min_length=3, max_length=2000)]
Rating = Annotated[int, Field(ge=1, le=5)]
MAX_REVIEW_IMAGES = 2


def _paths(v: list[str] | None) -> list[str] | None:
    if v is None:
        return v
    if len(v) > MAX_REVIEW_IMAGES:
        raise ValueError(f"at most {MAX_REVIEW_IMAGES} photos")
    if len(set(v)) != len(v):
        raise ValueError("the same photo was listed twice")
    return v


class ReviewCreate(StrictModel):
    """The product, the customer and all verification come from the order item and the session, never from the request body."""

    order_item_id: UUID
    rating: Rating
    body: ReviewText
    image_paths: list[Annotated[str, StringConstraints(min_length=10, max_length=300)]] = Field(default_factory=list)

    _images = field_validator("image_paths")(_paths)


class ReviewUpdate(StrictModel):
    """PATCH: only the fields sent change. `image_paths` replaces the whole photo list (send [] to remove every photo)."""

    rating: Rating | None = None
    body: ReviewText | None = None
    image_paths: list[Annotated[str, StringConstraints(min_length=10, max_length=300)]] | None = None

    _images = field_validator("image_paths")(_paths)


class ReviewImageOut(BaseModel):
    path: str
    url: str


class ReviewOut(BaseModel):
    id: UUID
    product_id: UUID
    order_item_id: UUID
    rating: int
    body: str
    images: list[ReviewImageOut]
    reviewer_name: str
    verified_purchase: bool = True     # a review can only exist for a delivered, paid order item (database trigger)
    edited: bool
    created_at: datetime
    updated_at: datetime


class RatingSummary(BaseModel):
    average_rating: float
    review_count: int
    distribution: dict[str, int]       # "1".."5" -> number of reviews


class ProductReviewsOut(Page[ReviewOut]):
    summary: RatingSummary


class MyProductReviewOut(BaseModel):
    """What the signed-in customer can do about this product right now."""

    review: ReviewOut | None
    eligible_order_item_id: UUID | None


class OrderItemReviewOut(BaseModel):
    order_item_id: UUID
    product_id: UUID | None
    product_name: str
    can_review: bool
    reason: str | None                 # why not, when can_review is false and there is no review yet
    review: ReviewOut | None
