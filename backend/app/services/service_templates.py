"""The standard service packages a dealer may offer. These are only STARTING POINTS for the vendor app's form:
a suggested name and a neutral one-line hint. They carry NO price, NO duration and NO checklist activities - the dealer decides all of that,
and a dealer may offer any subset of them (or none) plus custom services."""
from typing import Literal

TemplateKey = Literal["safety", "general", "overhaul", "custom"]

TEMPLATES: list[dict[str, str]] = [
    {"key": "safety", "name": "Safety Service", "hint": "A quick safety check. You choose which checklist activities it includes."},
    {"key": "general", "name": "General Service", "hint": "A regular service. You choose which checklist activities it includes."},
    {"key": "overhaul", "name": "Overhaul Service", "hint": "A full overhaul. You choose which checklist activities it includes."},
    {"key": "custom", "name": "Other / Custom Service", "hint": "Any other service you offer. Name it, price it and pick its activities."},
]
STANDARD_KEYS = tuple(t["key"] for t in TEMPLATES if t["key"] != "custom")
DEFAULT_CATEGORY_SLUG = "general-servicing"     # existing seeded platform category: templates reuse it, no new categories are created
