# Cycle servicing, repair bookings and doorstep pickup/drop-off (Step 6)

Interactive docs: `/docs`. Errors: `{"error": {"code", "message", "details?"}}`. Money = JSON number (2 decimals), computed with `Decimal`.

## Where the logic lives
| Concern | Where |
|---|---|
| Who may do what, slot/hours/area/address validation, settings, views | FastAPI services |
| Anything that must be atomic or audited: booking creation (price read from the DB), accept + capacity, status machine, charges, notes, logistics, notifications | PL/pgSQL functions (migration 16), `service_role` only |
| Reads | the caller's own JWT (RLS), plus explicit owner filters in the services |

Functions: `create_service_booking`, `accept_service_booking`, `reschedule_service_booking`, `transition_service_booking`, `add_service_charge`, `add_service_note`, `set_service_logistics`, `cm_notify_once`. API roles cannot execute them. Migration 15 also **drops** the Step 2 policies that let vendors update `service_bookings` / `pickup_dropoff_requests` directly through Supabase (that path could rewrite `final_price`, skip history and notifications).

## Categories and services
* Platform categories (seeded: General Servicing, Puncture Repair, Brake Repair, Gear Adjustment, Parts Replacement) are managed **only by admins** (`/admin/service-categories`; slug auto-generated; delete refused while a vendor service or booking uses the category - deactivate instead). Vendors choose from active categories and may offer any subset.
* Vendor services: name, description, price, `estimated_duration_minutes`, `is_active` (visible at all), `is_available` (pause bookings), `available_days`, `slot_minutes` (15-240, multiples of 5), `max_bookings_per_slot` (1-20). Only **approved** vendors can manage them. A service that ever received a booking is **deactivated, never deleted**; bookings snapshot service name, price, duration, category and provider name, so history never changes.
* Public browse shows only active + available services of approved providers; the provider summary has no street address, phone or e-mail.

## Service packages and the job-card checklist (migration 23)
The dealer-based packages reuse `vendor_services` (no second service system, no new categories):
* **Templates:** Safety Service, General Service, Overhaul Service, plus *Other / Custom*. `vendor_services.service_template` = `safety | general | overhaul | custom` (existing services are `custom`). A dealer offers **any subset** of the three packages - **at most one of each** (partial unique index; API answers `409 template_exists`) - and any number of custom services. Templates only suggest a name: **no price, no duration and no activities are pre-filled**; the dealer sets name, description, price, duration and availability.
* **Checklist:** `service_activities` holds the 28 job-card items (public read, admin-only write; `GET /service-activities`). `vendor_services.included_activity_ids` is **chosen by the dealer per service** - nothing is assigned to a package automatically. A trigger validates the ids (active checklist items only; stored de-duplicated and sorted) because dealers can also write through RLS.
* **Category:** optional in the API; packages default to the existing *General Servicing* category (creation fails with `invalid_category` if it was deactivated/removed). Vendors still cannot create categories.
* **Manage services (vendor):** `GET /vendor/services/templates` (the four slots, each with the dealer's own service or `null`), `POST/PUT/PATCH /vendor/services` (new fields `service_template`, `included_activity_ids`), `GET /vendor/services?service_template=custom`. Enable/disable = `is_active` + `is_available` (disabled services vanish from the customer app immediately).
* **Customer listing:** `GET /services`, `/services/{id}`, `/vendors/{id}/services` now return `service_template` and `included_activities` (`[{id, name}]`) next to price, dealer (`provider`, incl. `pickup_available`), description and duration. Only active, available services of approved + active dealers are listed (unchanged rule); custom services appear the same way once enabled.
* **Booking snapshot:** `create_service_booking` copies name, **description, package and included activities (id + name)** and the price into `service_bookings` (`service_description`, `service_template`, `included_activities`). Returned as `service_snapshot` in the customer, vendor and admin booking detail. Later edits of the service or a renamed checklist item never change an existing booking; the guard trigger refuses rewrites. Bookings made before migration 23 keep working with an empty snapshot (`description`/`template` null, `included_activities` `[]`) - nothing is invented for them.
* **Payment:** services have no payment flow in this project (see "Additional repair charges"); packages reuse the existing booking flow unchanged.

## Availability and scheduling (no staff calendars)
Slots are generated from the vendor's own `operating_hours` (Step 3) for that weekday, in `BUSINESS_TIMEZONE` (default `Asia/Kolkata`), at the service's `slot_minutes`. A slot is bookable if: the service is offered that weekday, the date is within `services.max_advance_days` (default 60) and respects `services.min_notice_hours` (default 0), and the number of **accepted** bookings of that service in that slot is below `max_bookings_per_slot`. Pending bookings do **not** hold a slot. `reason` codes explain an empty list (`vendor_hours_not_configured` is explicit: with no hours there is nothing to validate against, so the service cannot be booked).
* **Preferred vs confirmed:** the customer's chosen slot is stored as `preferred_*` and never changes. The provider confirms the appointment when accepting (default: the preferred slot, or another valid slot) and can reschedule while `accepted`; that is `confirmed_*`.
* Capacity is enforced inside the database with the vendor row locked, so simultaneous accepts cannot overbook (verified: 8 parallel accepts into a capacity-2 slot -> exactly 2 succeed).
* A customer cannot hold two open bookings for the same service and slot (unique index); cancelling frees it.

## Booking lifecycle
`pending -> accepted -> [picked_up] -> in_service -> ready_for_delivery -> completed`, plus `rejected` (from pending, reason required) and `cancelled`.
* With doorstep pickup: `accepted -> picked_up -> in_service`. **Without** it: `accepted -> in_service` directly (the customer brings the cycle) - no pointless pickup status.
* Customer cancels while `pending`/`accepted`; vendor cancels while `accepted` (reason required); admin can cancel any open booking, including mid-repair. Cancelling releases the confirmed slot and cancels pickup/drop-off steps.
* Every change is written to `booking_status_history` with actor and note; timestamps `accepted_at`, `completed_at` are stamped; the SQL trigger enforces the same machine.

## Additional repair charges (never silent)
`estimated_price` is a snapshot of the vendor service price at booking time and is **immutable**. Extra work is appended to `service_charges` (amount, reason, who, when; a negative amount records a correction), allowed while accepted..ready_for_delivery. `current_price = estimate + sum(charges)` (stored as `final_price`); the customer is notified; history is append-only. **Nothing is charged or collected** - no payment gateway is involved for bookings. Whether customers must approve extra charges before work continues is **undecided** (client clarification).

## Notes
Vendors (and admins) append `service_booking_notes`; customers see them in their booking.

## Pickup and drop-off (logistics kept apart from repair status)
`pickup_dropoff_requests` is created with the booking when doorstep pickup/drop-off is requested (one flag covers both directions). Customer chooses saved addresses (pickup: type pickup/both; drop-off: delivery/both, default = pickup address); the provider must offer pickup, and if it lists service-area postal codes both addresses must be inside. Address snapshots, instructions and charges are stored on the request.
* **Stages** (API names -> database): requested = `pending`, scheduled, picked_up / delivered = `completed`, failed, cancelled. Two independent fields: `pickup_status` and `delivery_status`.
* **Coordination** (vendor `PATCH /vendor/pickup-requests/{id}`, admin `PATCH /admin/pickup-requests/{id}/status`): schedule/reschedule, mark an attempt `failed`, `cancelled`, add notes.
* **Completion has a single source of truth - the booking status:** `picked_up` records pickup completion, `completed` records delivery completion. This prevents contradictory states; coordination endpoints refuse `completed`.
* No rider app, no GPS, no live map.
* **Charges** come from platform settings `services.pickup_charge` / `services.dropoff_charge` (admin `PUT /admin/settings/{key}`) and are snapshotted on the request. **If unset they are recorded as 0 and the booking says `logistics_charges_configured: false`** - no amount is ever invented.

## Images
Private bucket `service-images` (Step 2). Flow: create the booking -> upload to `<customer_id>/<booking_id>/<file>.jpg|png|webp` with the customer's own Supabase session (5 MB, mime-restricted by the bucket) -> `POST /service-bookings/{id}/images` registers the path (path pattern, existence via Storage, type/size, max 5, only while `pending`). No binaries touch FastAPI or PostgreSQL. Detail views return **short-lived signed URLs created as the viewer**, so storage RLS decides: the customer, the assigned vendor and admins can open them; other vendors/customers cannot.

## Notifications (rows only; no push)
Written in the same transaction as the event, one per (user, `event_key`) so replays cannot duplicate: customer - booking received, accepted, rejected, pickup completed, repair started, ready for delivery, completed, cancelled, charge updated, appointment rescheduled, pickup/delivery scheduled/failed; vendor - new booking, cancellation; admins - new service request, cancellation. FCM/push delivery is a later step.

## Complaints and disputes
`/support-tickets` (customer: create, list, get; may link one of their own bookings/orders) and `/admin/support-tickets` (list, filter, triage: status, assignment, internal notes, resolution). No chat.

## Endpoints
Public: `GET /service-activities`, `GET /service-categories`, `/service-categories/{id}`, `/services`, `/services/{id}`, `/services/{id}/availability?date=`, `/vendors/{id}/services`.
Customer: `POST/GET /service-bookings`, `GET /service-bookings/{id}`, `.../tracking`, `POST .../cancel`, `POST .../images`, `DELETE .../images/{image_id}`, `POST/GET /support-tickets`, `GET /support-tickets/{id}`.
Vendor (approved): `GET /vendor/services/templates`, `POST/GET /vendor/services`, `GET/PUT/PATCH/DELETE /vendor/services/{id}`; `GET /vendor/service-bookings`, `GET .../{id}`, `POST .../accept`, `POST .../reject`, `PATCH .../status`, `PUT .../schedule`, `POST .../charges`, `POST .../notes`; `GET /vendor/pickup-requests`, `GET/PATCH /vendor/pickup-requests/{id}`.
Admin: `GET/POST /admin/service-categories`, `PUT/DELETE .../{id}`; `GET /admin/services`, `.../{id}`; `GET /admin/service-bookings`, `.../{id}`, `PATCH .../{id}/status`; `GET /admin/pickup-requests`, `.../{id}`, `PATCH .../{id}/status`; `GET /admin/support-tickets`, `GET/PATCH .../{id}`.

## Settings used
`services.pickup_charge`, `services.dropoff_charge`, `services.min_notice_hours`, `services.max_advance_days` (see `GET /admin/settings`).

## Open client decisions
Customer approval of additional charges; payment for services (none implemented); whether one flag for pickup+drop-off is enough or customers need pickup-only/drop-off-only; cancellation rules after pickup; whether vendors without configured opening hours should be bookable; who physically performs pickup/return (vendor staff assumed, no rider app); pickup/drop-off charge amounts; staff-level scheduling (deliberately not built).
