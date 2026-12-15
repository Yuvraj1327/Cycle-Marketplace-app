import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/location/location_service.dart';
import '../../core/providers.dart';
import '../../core/widgets/common.dart';
import 'models.dart';
import 'providers.dart';

/// Saved addresses. With `selectMode` it returns the tapped address to the caller (checkout / booking) instead of just listing.
class AddressesScreen extends ConsumerWidget {
  const AddressesScreen({super.key, this.selectMode = false});
  final bool selectMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(addressesProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(selectMode ? 'Choose an address' : 'My addresses'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/address-form'),
        icon: const Icon(Icons.add),
        label: const Text('Add address'),
      ),
      body: AsyncBody<List<Address>>(
        value: list,
        onRetry: () => ref.read(addressesProvider.notifier).reload(),
        builder: (items) => items.isEmpty
            ? EmptyState(
                icon: Icons.location_off_outlined,
                title: 'No saved addresses',
                message: 'Add an address for delivery and for cycle pickup.',
                actionLabel: 'Add address',
                onAction: () => context.push('/address-form'),
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.lg,
                  96,
                ),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, i) => AddressCard(
                  address: items[i],
                  onTap: selectMode ? () => context.pop(items[i]) : null,
                ),
              ),
      ),
    );
  }
}

class AddressCard extends ConsumerWidget {
  const AddressCard({
    super.key,
    required this.address,
    this.onTap,
    this.selected = false,
    this.manage = true,
  });
  final Address address;
  final VoidCallback? onTap;
  final bool selected, manage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = address;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? context.palette.primary : context.palette.line,
          width: selected ? 2 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    a.label?.toLowerCase() == 'work'
                        ? Icons.work_outline
                        : Icons.home_outlined,
                    color: context.palette.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      a.label?.isNotEmpty == true ? a.label! : a.recipientName,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  if (a.isDefault)
                    const StatusChip('confirmed', label: 'Default'),
                  if (manage)
                    PopupMenuButton<String>(
                      onSelected: (v) async {
                        if (v == 'edit') {
                          context.push('/address-form?id=${a.id}');
                        } else if (v == 'default') {
                          try {
                            await ref
                                .read(addressesProvider.notifier)
                                .setDefault(a.id);
                          } catch (e) {
                            if (context.mounted) {
                              showSnack(context, errorText(e), error: true);
                            }
                          }
                        } else if (v == 'delete' &&
                            await confirmDialog(
                              context,
                              title: 'Delete address?',
                              message:
                                  'This address will be removed. Past orders keep their own copy.',
                              confirmLabel: 'Delete',
                              destructive: true,
                            )) {
                          try {
                            await ref
                                .read(addressesProvider.notifier)
                                .delete(a.id);
                          } catch (e) {
                            if (context.mounted) {
                              showSnack(context, errorText(e), error: true);
                            }
                          }
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(value: 'edit', child: Text('Edit')),
                        if (!a.isDefault)
                          const PopupMenuItem(
                            value: 'default',
                            child: Text('Make default'),
                          ),
                        const PopupMenuItem(
                          value: 'delete',
                          child: Text('Delete'),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${a.recipientName} · ${a.phone}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(a.oneLine, style: TextStyle(color: context.palette.muted)),
              if ((a.landmark ?? '').isNotEmpty)
                Text(
                  'Landmark: ${a.landmark}',
                  style: TextStyle(color: context.palette.muted, fontSize: 12),
                ),
              const SizedBox(height: 6),
              Text(
                switch (a.addressType) {
                  'delivery' => 'Delivery only',
                  'pickup' => 'Pickup only',
                  _ => 'Delivery & pickup',
                },
                style: TextStyle(
                  color: context.palette.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AddressFormScreen extends ConsumerStatefulWidget {
  const AddressFormScreen({super.key, this.addressId});
  final String? addressId;
  @override
  ConsumerState<AddressFormScreen> createState() => _AddressFormScreenState();
}

class _AddressFormScreenState extends ConsumerState<AddressFormScreen> {
  final _form = GlobalKey<FormState>();
  final _label = TextEditingController(),
      _name = TextEditingController(),
      _phone = TextEditingController(),
      _line1 = TextEditingController(),
      _line2 = TextEditingController(),
      _landmark = TextEditingController(),
      _city = TextEditingController(),
      _state = TextEditingController(),
      _postal = TextEditingController();
  final _line1Focus = FocusNode();
  String _type = 'both';
  bool _default = false, _busy = false, _loaded = false;
  _Detect _detect = _Detect.idle;
  LocationFailure? _failure;
  List<String> _missing = const [];

  /// GPS position the form may share with the seller. It describes the address as it was when detected, so it is dropped if the city or PIN is
  /// edited afterwards, and only sent while [_share] is on.
  double? _lat, _lng;
  bool _share = false;
  String _baseCity = '', _basePin = '';

  @override
  void dispose() {
    for (final c in [
      _label,
      _name,
      _phone,
      _line1,
      _line2,
      _landmark,
      _city,
      _state,
      _postal,
    ]) {
      c.dispose();
    }
    _line1Focus.dispose();
    super.dispose();
  }

  /// "Use Current Location": GPS + on-device reverse geocoding, requested only now (never at screen open). Fields the user already filled are
  /// never overwritten without asking.
  Future<void> _useCurrentLocation() async {
    if (_detect == _Detect.detecting) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _detect = _Detect.detecting;
      _failure = null;
    });
    final DetectedAddress found;
    try {
      found = await ref.read(locationServiceProvider).detectAddress();
    } on LocationFailure catch (e) {
      if (mounted) {
        setState(() {
          _detect = _Detect.failed;
          _failure = e;
        });
      }
      return;
    } catch (_) {
      if (mounted) {
        setState(() {
          _detect = _Detect.failed;
          _failure = const LocationFailure(LocationProblem.lookupFailed);
        });
      }
      return;
    }
    if (!mounted) return;
    final fields = {
      _line1: found.line1,
      _line2: found.line2,
      _city: found.city,
      _state: found.state,
      _postal: found.postalCode,
    };
    final conflicts = fields.entries.any(
      (e) =>
          e.value.isNotEmpty &&
          e.key.text.trim().isNotEmpty &&
          e.key.text.trim() != e.value,
    );
    var replace = false;
    if (conflicts) {
      setState(
        () => _detect = _Detect.idle,
      ); // stop the spinner behind the question
      final choice = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Replace the address you entered?'),
          content: const Text(
            'Some address fields already have text. Replace them with your current location, or only fill the empty ones?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Fill empty only'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Replace'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (choice == null) return; // cancelled: nothing changed
      replace = choice;
    }
    final filledEmptyOnly = conflicts && !replace;
    for (final e in fields.entries) {
      if (e.value.isEmpty) continue;
      if (e.key.text.trim().isEmpty || replace) e.key.text = e.value;
    }
    setState(() {
      // The position only matches the address when the detected address was used as is: after "Fill empty only" the form is a mix of what the
      // customer typed and what was detected, so no position is attached.
      final usable =
          !filledEmptyOnly && found.latitude != null && found.longitude != null;
      _lat = usable ? found.latitude : null;
      _lng = usable ? found.longitude : null;
      _share = usable;
      _baseCity = _city.text.trim();
      _basePin = _postal.text.trim();
      _detect = _Detect.done;
      _missing = [
        if (_line1.text.trim().isEmpty) 'House / street',
        if (_city.text.trim().isEmpty) 'City',
        if (_state.text.trim().isEmpty) 'State',
        if (_postal.text.trim().isEmpty) 'PIN code',
      ];
    });
  }

  void _enterManually() {
    setState(() {
      _detect = _Detect.idle;
      _failure = null;
    });
    _line1Focus.requestFocus();
  }

  void _prefill(Address a) {
    _loaded = true;
    _label.text = a.label ?? '';
    _name.text = a.recipientName;
    _phone.text = a.phone;
    _line1.text = a.line1;
    _line2.text = a.line2 ?? '';
    _landmark.text = a.landmark ?? '';
    _city.text = a.city;
    _state.text = a.state;
    _postal.text = a.postalCode;
    _type = a.addressType;
    _default = a.isDefault;
    _lat = a.latitude;
    _lng = a.longitude;
    _share = a.hasCoordinates;
    _baseCity = a.city;
    _basePin = a.postalCode;
  }

  /// The position that goes to the server: only while sharing is on and the address still is the one the position was taken for.
  bool get _sendPosition =>
      _share &&
      _lat != null &&
      _lng != null &&
      _city.text.trim().toLowerCase() == _baseCity.toLowerCase() &&
      _postal.text.trim() == _basePin;

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final input = AddressInput(
      label: _label.text.trim(),
      addressType: _type,
      recipientName: _name.text.trim(),
      phone: _phone.text.trim(),
      line1: _line1.text.trim(),
      line2: _line2.text.trim(),
      landmark: _landmark.text.trim(),
      city: _city.text.trim(),
      state: _state.text.trim(),
      postalCode: _postal.text.trim(),
      makeDefault: _default,
      latitude: _sendPosition ? _lat : null,
      longitude: _sendPosition ? _lng : null,
    );
    try {
      final n = ref.read(addressesProvider.notifier);
      widget.addressId == null
          ? await n.create(input)
          : await n.edit(widget.addressId!, input);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _req(String? v, String what) =>
      (v == null || v.trim().isEmpty) ? '$what is required' : null;

  @override
  Widget build(BuildContext context) {
    if (widget.addressId != null && !_loaded) {
      final existing = ref
          .watch(addressesProvider)
          .value
          ?.where((a) => a.id == widget.addressId);
      if (existing != null && existing.isNotEmpty) _prefill(existing.first);
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.addressId == null ? 'Add address' : 'Edit address'),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            if (widget.addressId == null) ...[
              _LocationCard(
                state: _detect,
                failure: _failure,
                missing: _missing,
                onDetect: _useCurrentLocation,
                onManual: _enterManually,
                onOpenAppSettings: () =>
                    ref.read(locationServiceProvider).openAppSettings(),
                onOpenLocationSettings: () =>
                    ref.read(locationServiceProvider).openLocationSettings(),
              ),
              const SizedBox(height: 16),
            ],
            TextFormField(
              controller: _label,
              decoration: const InputDecoration(
                labelText: 'Label (e.g. Home, Work)',
                prefixIcon: Icon(Icons.label_outline),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Recipient name',
                prefixIcon: Icon(Icons.person_outline),
              ),
              validator: (v) => _req(v, 'Name'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Mobile number',
                prefixIcon: Icon(Icons.phone_outlined),
              ),
              validator: (v) =>
                  RegExp(r'^\+?[0-9]{7,15}$').hasMatch((v ?? '').trim())
                  ? null
                  : 'Enter 7-15 digits',
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _line1,
              focusNode: _line1Focus,
              decoration: const InputDecoration(
                labelText: 'House / street',
                prefixIcon: Icon(Icons.home_outlined),
              ),
              validator: (v) => _req(v, 'Address'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _line2,
              decoration: const InputDecoration(
                labelText: 'Area / locality (optional)',
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _landmark,
              decoration: const InputDecoration(
                labelText: 'Landmark (optional)',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _city,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'City'),
                    validator: (v) => _req(v, 'City'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _state,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'State'),
                    validator: (v) => _req(v, 'State'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _postal,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: const InputDecoration(
                labelText: 'PIN code',
                counterText: '',
              ),
              validator: (v) =>
                  RegExp(r'^[1-9][0-9]{5}$').hasMatch((v ?? '').trim())
                  ? null
                  : 'Enter a valid 6-digit PIN code',
            ),
            const SizedBox(height: 12),
            const Text(
              'Use this address for',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'both', label: Text('Both')),
                ButtonSegment(value: 'delivery', label: Text('Delivery')),
                ButtonSegment(value: 'pickup', label: Text('Pickup')),
              ],
              selected: {_type},
              onSelectionChanged: (s) => setState(() => _type = s.first),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Make this my default address'),
              value: _default,
              onChanged: (v) => setState(() => _default = v),
            ),
            if (_lat != null && _lng != null)
              ListenableBuilder(
                listenable: Listenable.merge([_city, _postal]),
                builder: (context, _) {
                  final stillMatches =
                      _city.text.trim().toLowerCase() ==
                          _baseCity.toLowerCase() &&
                      _postal.text.trim() == _basePin;
                  return stillMatches
                      ? SwitchListTile(
                          key: const Key('share-location'),
                          contentPadding: EdgeInsets.zero,
                          secondary: const Icon(Icons.location_on_outlined),
                          title: const Text(
                            'Share my map location for delivery',
                          ),
                          subtitle: const Text(
                            'Only the seller delivering your order can see it, and only for that order. Turn off to share just the written address.',
                          ),
                          value: _share,
                          onChanged: (v) => setState(() => _share = v),
                        )
                      : Padding(
                          key: const Key('location-dropped'),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'The map location is not saved because the city or PIN code changed. Use Current Location again to share it.',
                            style: TextStyle(
                              color: context.palette.muted,
                              fontSize: 12,
                            ),
                          ),
                        );
                },
              ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Save address'),
            ),
          ],
        ),
      ),
    );
  }
}

enum _Detect { idle, detecting, done, failed }

/// The prominent "Use Current Location" button + its loading / success / error states (with retry and manual-entry fallback).
class _LocationCard extends StatelessWidget {
  const _LocationCard({
    required this.state,
    required this.failure,
    required this.missing,
    required this.onDetect,
    required this.onManual,
    required this.onOpenAppSettings,
    required this.onOpenLocationSettings,
  });
  final _Detect state;
  final LocationFailure? failure;
  final List<String> missing;
  final VoidCallback onDetect,
      onManual,
      onOpenAppSettings,
      onOpenLocationSettings;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final detecting = state == _Detect.detecting;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.tonalIcon(
          onPressed: detecting ? null : onDetect,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          icon: detecting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                )
              : const Icon(Icons.my_location),
          label: Text(
            detecting ? 'Detecting your location…' : 'Use Current Location',
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Fills in the address from your GPS. You can edit everything before saving.',
          textAlign: TextAlign.center,
          style: TextStyle(color: p.muted, fontSize: 12),
        ),
        if (state == _Detect.done)
          _Banner(
            icon: Icons.check_circle_outline,
            color: AppColors.success,
            message: missing.isEmpty
                ? 'Location detected. Please check the details below.'
                : 'Location detected, but we could not find: ${missing.join(', ')}. Please fill ${missing.length == 1 ? 'it' : 'them'} in.',
          ),
        if (state == _Detect.failed && failure != null)
          _Banner(
            icon: Icons.location_off_outlined,
            color: AppColors.danger,
            message: failure!.message,
            actions: [
              if (failure!.problem == LocationProblem.deniedForever)
                TextButton(
                  onPressed: onOpenAppSettings,
                  child: const Text('Open settings'),
                ),
              if (failure!.problem == LocationProblem.servicesOff)
                TextButton(
                  onPressed: onOpenLocationSettings,
                  child: const Text('Turn on location'),
                ),
              FilledButton.tonal(
                onPressed: onDetect,
                child: const Text('Retry'),
              ),
              TextButton(
                onPressed: onManual,
                child: const Text('Enter manually'),
              ),
            ],
          ),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.icon,
    required this.color,
    required this.message,
    this.actions = const [],
  });
  final IconData icon;
  final Color color;
  final String message;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .08),
      border: Border.all(color: color.withValues(alpha: .35)),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
        if (actions.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 4, children: actions),
        ],
      ],
    ),
  );
}
