import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/vendor_widgets.dart';
import 'models.dart';

/// "Deliver to": who and where, with one-tap Call and Open in Maps. Shown only on this seller's own order detail.
class DeliveryCard extends ConsumerWidget {
  const DeliveryCard(this.detail, {super.key});
  final VendorOrderDetail detail;

  Future<void> _open(
    BuildContext context,
    WidgetRef ref,
    Uri? uri,
    String failure,
  ) async {
    final ok =
        uri != null && await ref.read(externalLauncherProvider).open(uri);
    if (!ok && context.mounted) showSnack(context, failure, error: true);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = detail.delivery;
    final muted = TextStyle(color: context.palette.muted, fontSize: 12);

    if (d.redacted) {
      return SectionCard(
        title: 'Deliver to',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              [d.city, d.state].where((e) => e.isNotEmpty).join(', '),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              "The customer's contact and address details are no longer available because you are not handling this order.",
              style: muted,
            ),
          ],
        ),
      );
    }

    return SectionCard(
      title: 'Deliver to',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (d.recipient.isNotEmpty)
            InfoRow('Customer', d.recipient, bold: true),
          if (d.phone.isNotEmpty) InfoRow('Phone', d.phone),
          if (d.line1.isNotEmpty) InfoRow('House / street', d.line1),
          if (d.line2.isNotEmpty) InfoRow('Area / locality', d.line2),
          if (d.landmark.isNotEmpty) InfoRow('Landmark', d.landmark),
          if (d.city.isNotEmpty) InfoRow('City', d.city),
          if (d.state.isNotEmpty) InfoRow('State', d.state),
          if (d.postalCode.isNotEmpty) InfoRow('PIN code', d.postalCode),
          const Divider(height: 24),
          if (d.hasCoordinates) ...[
            InfoRow('GPS location', d.coordinatesText),
            const SizedBox(height: 4),
            Text('Shared by the customer for this delivery.', style: muted),
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.location_off_outlined,
                  size: 18,
                  color: context.palette.muted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'The customer did not share a map location. Use the written address, or search it on the map.',
                    style: muted,
                  ),
                ),
              ],
            ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (d.hasCoordinates || d.addressText.isNotEmpty)
                FilledButton.icon(
                  onPressed: () => _open(
                    context,
                    ref,
                    d.mapsUri,
                    "Couldn't open a maps app. Copy the address instead.",
                  ),
                  icon: const Icon(Icons.map_outlined, size: 18),
                  label: Text(
                    d.hasCoordinates
                        ? 'Open in Maps'
                        : 'Search address in Maps',
                  ),
                ),
              if (d.telUri != null)
                OutlinedButton.icon(
                  onPressed: () => _open(
                    context,
                    ref,
                    d.telUri,
                    "Couldn't open the phone dialer on this device.",
                  ),
                  icon: const Icon(Icons.call_outlined, size: 18),
                  label: const Text('Call Customer'),
                ),
              if (d.addressText.isNotEmpty)
                TextButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: d.addressText));
                    if (context.mounted) showSnack(context, 'Address copied');
                  },
                  icon: const Icon(Icons.copy_outlined, size: 18),
                  label: const Text('Copy address'),
                ),
            ],
          ),
          if ((detail.customerNote ?? '').isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Customer note: ${detail.customerNote}',
              style: const TextStyle(fontStyle: FontStyle.italic),
            ),
          ],
        ],
      ),
    );
  }
}
