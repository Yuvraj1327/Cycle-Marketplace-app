import re
from datetime import datetime
from enum import Enum
from typing import Annotated
from uuid import UUID

from pydantic import BaseModel, Field, StringConstraints, model_validator

from app.schemas.common import StrictModel
from app.schemas.profile import Phone

Text = Annotated[str, StringConstraints(min_length=1, max_length=200)]
Latitude = Annotated[float, Field(ge=-90, le=90)]
Longitude = Annotated[float, Field(ge=-180, le=180)]


def _check_pair(latitude: float | None, longitude: float | None) -> None:
    if (latitude is None) != (longitude is None):
        raise ValueError("latitude and longitude must be sent together")


class AddressType(str, Enum):
    delivery = "delivery"
    pickup = "pickup"
    both = "both"


def _check_postal(country: str, postal: str) -> None:
    if country.strip().lower() == "india":
        if not re.fullmatch(r"[1-9][0-9]{5}", postal):
            raise ValueError("postal_code must be a valid 6-digit Indian PIN code")
    elif not re.fullmatch(r"[A-Za-z0-9 \-]{3,10}", postal):
        raise ValueError("postal_code is invalid")


class AddressCreate(StrictModel):
    label: Annotated[str, StringConstraints(max_length=50)] | None = None
    address_type: AddressType = AddressType.both
    recipient_name: Annotated[str, StringConstraints(min_length=1, max_length=120)]
    phone: Phone
    address_line1: Text
    address_line2: Annotated[str, StringConstraints(max_length=200)] | None = None
    landmark: Annotated[str, StringConstraints(max_length=200)] | None = None
    city: Annotated[str, StringConstraints(min_length=1, max_length=100)]
    state: Annotated[str, StringConstraints(min_length=1, max_length=100)]
    postal_code: str
    country: Annotated[str, StringConstraints(min_length=2, max_length=100)] = "India"
    is_default: bool = False
    # Optional GPS point of the address. Only sent when the customer used "Use Current Location" and chose to share it with the seller.
    latitude: Latitude | None = None
    longitude: Longitude | None = None

    @model_validator(mode="after")
    def _postal(self):
        _check_postal(self.country, self.postal_code)
        _check_pair(self.latitude, self.longitude)
        return self


class AddressUpdate(StrictModel):
    """Partial update (only supplied fields change). Use PATCH .../default to change the default address."""

    label: Annotated[str, StringConstraints(max_length=50)] | None = None
    address_type: AddressType | None = None
    recipient_name: Annotated[str, StringConstraints(min_length=1, max_length=120)] | None = None
    phone: Phone | None = None
    address_line1: Text | None = None
    address_line2: Annotated[str, StringConstraints(max_length=200)] | None = None
    landmark: Annotated[str, StringConstraints(max_length=200)] | None = None
    city: Annotated[str, StringConstraints(min_length=1, max_length=100)] | None = None
    state: Annotated[str, StringConstraints(min_length=1, max_length=100)] | None = None
    postal_code: str | None = None
    country: Annotated[str, StringConstraints(min_length=2, max_length=100)] | None = None
    latitude: Latitude | None = None      # send both as null to remove the saved map location
    longitude: Longitude | None = None

    @model_validator(mode="after")
    def _pair(self):
        sent = self.model_fields_set & {"latitude", "longitude"}
        if sent and sent != {"latitude", "longitude"}:
            raise ValueError("latitude and longitude must be sent together")
        _check_pair(self.latitude, self.longitude)
        return self


class AddressResponse(BaseModel):
    id: UUID
    label: str | None
    address_type: AddressType
    recipient_name: str
    phone: str
    address_line1: str
    address_line2: str | None
    landmark: str | None
    city: str
    state: str
    postal_code: str
    country: str
    is_default: bool
    latitude: float | None = None
    longitude: float | None = None
    created_at: datetime
    updated_at: datetime
