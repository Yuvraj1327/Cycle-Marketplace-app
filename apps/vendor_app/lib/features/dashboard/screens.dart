import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/providers.dart';
import '../../core/widgets/cards_export.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/vendor_logo.dart';
import '../earnings/models.dart';
import '../notifications/screens.dart';
import '../orders/models.dart';
import '../orders/providers.dart';
import '../orders/screens.dart';
import '../service_bookings/models.dart';
import '../service_bookings/providers.dart';
import '../service_bookings/screens.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final dash = ref.watch(dashboardProvider);
    final name = (auth.me?.fullName ?? '').trim();
    final first = name.isEmpty ? 'there' : name.split(RegExp(r'\s+')).first;
    void refresh() {
      ref.invalidate(dashboardProvider);
      ref.invalidate(recentOrdersProvider);
      ref.invalidate(recentBookingsProvider);
    }

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            const VendorLogo(size: 38),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    auth.vendor?.businessName ?? 'Dashboard',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.2,
                    ),
                  ),
                  Text(
                    'Vendor',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: context.palette.muted,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: const [NotificationsButton()],
      ),
      body: AsyncBody<Dashboard>(
        value: dash,
        onRetry: refresh,
        builder: (d) => RefreshIndicator(
          onRefresh: () async => refresh(),
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              Text(
                'Hello, $first 👋',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.3,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                "Here's your business overview",
                style: TextStyle(color: context.palette.muted),
              ),
              const SizedBox(height: 14),
              if (auth.vendor?.isApproved ?? false)
                _VerifiedCard(onTap: () => context.push('/business')),
              if (d.pendingOrders + d.pendingBookings > 0)
                StatusBanner(
                  '${d.pendingOrders} new order${d.pendingOrders == 1 ? '' : 's'} and ${d.pendingBookings} new booking${d.pendingBookings == 1 ? '' : 's'} waiting for your response.',
                  icon: Icons.notifications_active_outlined,
                ),
              const SectionTitle('Overview'),
              GridView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: MediaQuery.sizeOf(context).width >= 600
                      ? 3
                      : 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  // 1.2 ratio on normal phones; never shorter than the card's content on small ones
                  mainAxisExtent: math.max(
                    (MediaQuery.sizeOf(context).width -
                            2 * AppSpacing.lg -
                            10) /
                        2 /
                        1.2,
                    140 * textScaleBoost(context),
                  ),
                ),
                children: [
                  MetricCard(
                    label: 'Total orders',
                    value: '${d.orderTotal}',
                    icon: Icons.receipt_long_outlined,
                    onTap: () => context.go('/orders'),
                  ),
                  MetricCard(
                    label: 'Pending orders',
                    value: '${d.pendingOrders}',
                    icon: Icons.hourglass_top,
                    color: AppColors.warning,
                    onTap: () => context.go('/orders?status=pending'),
                  ),
                  MetricCard(
                    label: 'Completed orders',
                    value: '${d.completedOrders}',
                    icon: Icons.check_circle_outline,
                    color: AppColors.success,
                  ),
                  MetricCard(
                    label: 'Products',
                    value: '${d.productTotal}',
                    icon: Icons.pedal_bike,
                    caption: '${d.productsActive} active',
                    onTap: () => context.go('/products'),
                  ),
                  MetricCard(
                    label: 'Pending bookings',
                    value: '${d.pendingBookings}',
                    icon: Icons.event_note_outlined,
                    color: AppColors.warning,
                    onTap: () => context.go('/services'),
                  ),
                  MetricCard(
                    label: 'Completed services',
                    value: '${d.completedServices}',
                    icon: Icons.build_circle_outlined,
                    color: AppColors.success,
                  ),
                ],
              ),
              if (d.productsPending +
                      d.productsRejected +
                      d.productsOutOfStock >
                  0) ...[
                const SizedBox(height: 12),
                SectionCard(
                  title: 'Needs attention',
                  child: Column(
                    children: [
                      if (d.productsPending > 0)
                        _Attention(
                          Icons.hourglass_top,
                          '${d.productsPending} product${d.productsPending == 1 ? '' : 's'} waiting for approval',
                          () => context.go('/products'),
                        ),
                      if (d.productsRejected > 0)
                        _Attention(
                          Icons.cancel_outlined,
                          '${d.productsRejected} product${d.productsRejected == 1 ? '' : 's'} rejected',
                          () => context.go('/products'),
                        ),
                      if (d.productsOutOfStock > 0)
                        _Attention(
                          Icons.remove_shopping_cart_outlined,
                          '${d.productsOutOfStock} product${d.productsOutOfStock == 1 ? '' : 's'} out of stock',
                          () => context.push('/inventory'),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              const SectionTitle('Revenue summary'),
              SectionCard(
                title: 'From records held by the platform',
                trailing: TextButton(
                  onPressed: () => context.push('/earnings'),
                  child: const Text('Details'),
                ),
                child: Column(
                  children: [
                    _NetPayableHero(amount: d.netPending),
                    const SizedBox(height: 10),
                    AmountRow('Product sales (completed orders)', d.salesTotal),
                    AmountRow(
                      'Platform commission',
                      d.commissionTotal,
                      negative: true,
                    ),
                    AmountRow(
                      'Service work completed (recorded)',
                      d.serviceValue,
                    ),
                    const Divider(height: 14),
                    AmountRow(
                      'Settlements awaiting payout',
                      d.netPending,
                      bold: true,
                    ),
                    AmountRow(
                      'Paid out (recorded by platform)',
                      d.netPaid,
                      bold: true,
                      color: AppColors.success,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const SectionTitle('Activity'),
              SectionCard(
                title: 'Orders by status',
                child: CountBars(
                  rows: [
                    for (final s in [
                      'pending',
                      'accepted',
                      'preparing',
                      'ready_for_dispatch',
                      'out_for_delivery',
                      'delivered',
                      'rejected',
                      'cancelled',
                    ])
                      (
                        label: vendorOrderStatusLabels[s]!,
                        value: d.orders(s),
                        color: StatusChip.colorFor(s),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              SectionCard(
                title: 'Bookings by status',
                child: CountBars(
                  rows: [
                    for (final s in [
                      'pending',
                      'accepted',
                      'picked_up',
                      'in_service',
                      'ready_for_delivery',
                      'completed',
                      'rejected',
                      'cancelled',
                    ])
                      (
                        label: bookingStatusLabels[s]!,
                        value: d.bookings(s),
                        color: StatusChip.colorFor(s),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const SectionTitle('Quick actions'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.add, size: 18),
                    label: const Text('Add product'),
                    onPressed: () => context.push('/products/new'),
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.inventory_2_outlined, size: 18),
                    label: const Text('Manage products'),
                    onPressed: () => context.go('/products'),
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.receipt_long_outlined, size: 18),
                    label: const Text('View orders'),
                    onPressed: () => context.go('/orders'),
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.build_circle_outlined, size: 18),
                    label: const Text('Manage services'),
                    onPressed: () => context.go('/services'),
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.local_shipping_outlined, size: 18),
                    label: const Text('Pickups'),
                    onPressed: () => context.push('/pickups'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const _RecentOrders(),
              const SizedBox(height: 12),
              const _RecentBookings(),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

/// Highlighted figure at the top of the revenue card.
class _NetPayableHero extends StatelessWidget {
  const _NetPayableHero({required this.amount});
  final num amount;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: dark ? AppColors.success.withValues(alpha: .12) : AppColors.tint,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.success,
            ),
            child: const Text(
              '₹',
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    money(amount),
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  'Awaiting payout',
                  style: TextStyle(
                    color: context.palette.muted,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Business Verified" card: shown to approved vendors, opens the business profile.
class _VerifiedCard extends StatelessWidget {
  const _VerifiedCard({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SoftCard(
        onTap: onTap,
        color: dark ? context.palette.surface : AppColors.tint,
        borderColor: AppColors.success.withValues(alpha: .25),
        padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
        child: Row(
          children: [
            const VerifiedBadge(size: 48),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Business Verified',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    'Your business is approved.',
                    style: TextStyle(
                      color: context.palette.muted,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: context.palette.muted),
          ],
        ),
      ),
    );
  }
}

class _Attention extends StatelessWidget {
  const _Attention(this.icon, this.text, this.onTap);
  final IconData icon;
  final String text;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ListTile(
    dense: true,
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, color: AppColors.warning),
    title: Text(text),
    trailing: const Icon(Icons.chevron_right),
    onTap: onTap,
  );
}

class _RecentOrders extends ConsumerWidget {
  const _RecentOrders();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recent = ref.watch(recentOrdersProvider);
    return recent.when(
      loading: () => const SizedBox.shrink(),
      error: (e, _) => const SizedBox.shrink(),
      data: (orders) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Recent orders',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              TextButton(
                onPressed: () => context.go('/orders'),
                child: const Text('See all'),
              ),
            ],
          ),
          if (orders.isEmpty)
            Text(
              'No orders yet.',
              style: TextStyle(color: context.palette.muted),
            )
          else
            for (final o in orders)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OrderCard(o),
              ),
        ],
      ),
    );
  }
}

class _RecentBookings extends ConsumerWidget {
  const _RecentBookings();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recent = ref.watch(recentBookingsProvider);
    return recent.when(
      loading: () => const SizedBox.shrink(),
      error: (e, _) => const SizedBox.shrink(),
      data: (items) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Recent bookings',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              TextButton(
                onPressed: () => context.go('/services'),
                child: const Text('See all'),
              ),
            ],
          ),
          if (items.isEmpty)
            Text(
              'No service bookings yet.',
              style: TextStyle(color: context.palette.muted),
            )
          else
            for (final b in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: BookingCard(b),
              ),
        ],
      ),
    );
  }
}
