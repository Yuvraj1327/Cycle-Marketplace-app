"""Chooses the payment provider from configuration (PAYMENT_PROVIDER). Adapters register themselves with `register_adapter`.
Built in: `razorpay` (PAYMENT_PROVIDER=razorpay). With PAYMENT_PROVIDER empty/unknown, or credentials missing, online payments report
'not configured' and nothing is simulated."""
from collections.abc import Callable

from app.core.config import Settings, get_settings
from app.integrations.payments.base import PaymentProvider, UnconfiguredProvider
from app.integrations.payments.razorpay import build_razorpay

_ADAPTERS: dict[str, Callable[[Settings], PaymentProvider]] = {}


def register_adapter(name: str, factory: Callable[[Settings], PaymentProvider]) -> None:
    _ADAPTERS[name.lower()] = factory


register_adapter("razorpay", build_razorpay)


def get_payment_provider() -> PaymentProvider:
    settings = get_settings()
    factory = _ADAPTERS.get(settings.payment_provider.strip().lower())
    return factory(settings) if factory else UnconfiguredProvider()
