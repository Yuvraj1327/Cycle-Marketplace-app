import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/config.dart';
import '../../app/theme.dart';
import '../../core/api/api_exception.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/auth/auth_service.dart';
import '../../core/providers.dart';
import '../../core/utils/images.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/step_progress.dart';
import '../../core/widgets/vendor_widgets.dart';
import 'models.dart';
import 'verification_widgets.dart';

final _phoneRe = RegExp(r'^\+?[0-9]{7,15}$');

String hhmm(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
TimeOfDay? parseHhmm(String? s) {
  if (s == null || s.length < 5) return null;
  final p = s.split(':');
  return TimeOfDay(
    hour: int.tryParse(p[0]) ?? 0,
    minute: int.tryParse(p[1]) ?? 0,
  );
}

/// Indian states and union territories offered by the State dropdown.
const indianStates = [
  'Andaman and Nicobar Islands',
  'Andhra Pradesh',
  'Arunachal Pradesh',
  'Assam',
  'Bihar',
  'Chandigarh',
  'Chhattisgarh',
  'Dadra and Nagar Haveli and Daman and Diu',
  'Delhi',
  'Goa',
  'Gujarat',
  'Haryana',
  'Himachal Pradesh',
  'Jammu and Kashmir',
  'Jharkhand',
  'Karnataka',
  'Kerala',
  'Ladakh',
  'Lakshadweep',
  'Madhya Pradesh',
  'Maharashtra',
  'Manipur',
  'Meghalaya',
  'Mizoram',
  'Nagaland',
  'Odisha',
  'Puducherry',
  'Punjab',
  'Rajasthan',
  'Sikkim',
  'Tamil Nadu',
  'Telangana',
  'Tripura',
  'Uttar Pradesh',
  'Uttarakhand',
  'West Bengal',
];

/// Green on / grey off switch with an equally sized thumb, as in the business-details design.
class _AppSwitch extends StatelessWidget {
  const _AppSwitch({required this.value, required this.onChanged, this.label});
  final bool value;
  final ValueChanged<bool> onChanged;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: label,
      child: _scaled(
        Switch(
          value: value,
          onChanged: onChanged,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          thumbIcon: const WidgetStatePropertyAll(Icon(null)),
          thumbColor: const WidgetStatePropertyAll(Colors.white),
          trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected)
                ? p.primary
                : p.ink.withValues(alpha: .08),
          ),
          trackOutlineColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected)
                ? p.primary
                : p.ink.withValues(alpha: .6),
          ),
          trackOutlineWidth: const WidgetStatePropertyAll(1.5),
        ),
      ),
    );
  }

  static Widget _scaled(Widget w) => SizedBox(
    width: 46,
    height: 30,
    child: Transform.scale(scale: .88, child: w),
  );
}

/// Weekly opening hours. Closed days send `{closed: true}`; open days need open < close (the backend re-validates).
class HoursEditor extends StatelessWidget {
  const HoursEditor({super.key, required this.hours, required this.onChanged});
  final Map<String, DayHours> hours;
  final ValueChanged<Map<String, DayHours>> onChanged;

  Future<void> _pick(BuildContext context, String day, bool isOpen) async {
    final cur = hours[day] ?? const DayHours(open: '09:00', close: '18:00');
    final t = await showTimePicker(
      context: context,
      initialTime:
          parseHhmm(isOpen ? cur.open : cur.close) ??
          const TimeOfDay(hour: 9, minute: 0),
    );
    if (t == null) return;
    onChanged({
      ...hours,
      day: DayHours(
        open: isOpen ? hhmm(t) : cur.open ?? '09:00',
        close: isOpen ? cur.close ?? '18:00' : hhmm(t),
      ),
    });
  }

  Widget _timePill(
    BuildContext context,
    String day,
    bool isOpen,
    String? value,
  ) {
    final p = context.palette;
    return Semantics(
      button: true,
      label:
          '${weekdayLabels[day]} ${isOpen ? 'opens' : 'closes'} at ${value ?? 'not set'}',
      child: ExcludeSemantics(
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _pick(context, day, isOpen),
          child: Container(
            constraints: const BoxConstraints(minHeight: 36, minWidth: 62),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: p.ink.withValues(alpha: .04),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: p.line),
            ),
            child: Text(
              value ?? '--:--',
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final d in weekdays)
        Builder(
          builder: (context) {
            final h = hours[d];
            final closed = h == null || h.closed;
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 6,
                children: [
                  SizedBox(
                    width: 92,
                    child: Text(
                      weekdayLabels[d]!,
                      style: const TextStyle(
                        fontWeight: FontWeight.w500,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  _AppSwitch(
                    label: '${weekdayLabels[d]} open',
                    value: !closed,
                    onChanged: (open) => onChanged({
                      ...hours,
                      d: open
                          ? const DayHours(open: '09:00', close: '18:00')
                          : const DayHours(closed: true),
                    }),
                  ),
                  if (closed)
                    Text(
                      'Closed',
                      style: TextStyle(
                        color: context.palette.muted,
                        fontSize: 16,
                      ),
                    )
                  else
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _timePill(context, d, true, h.open),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: Text(
                            '–',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        _timePill(context, d, false, h.close),
                      ],
                    ),
                ],
              ),
            );
          },
        ),
    ],
  );
}

/// Register the business (first time) or edit it. Verification status is never part of the form: only the admin can change it.
class BusinessFormScreen extends ConsumerStatefulWidget {
  const BusinessFormScreen({super.key, required this.editing});
  final bool editing;
  @override
  ConsumerState<BusinessFormScreen> createState() => _BusinessFormScreenState();
}

class _BusinessFormScreenState extends ConsumerState<BusinessFormScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name,
      _desc,
      _a1,
      _a2,
      _city,
      _pin,
      _phone,
      _email,
      _areas,
      _radius;
  String? _stateValue;
  bool _askContact = true;
  final Set<BusinessType> _types = {};
  Map<String, DayHours> _hours = {
    for (final d in weekdays)
      d: d == 'sun'
          ? const DayHours(closed: true)
          : const DayHours(open: '09:00', close: '18:00'),
  };
  List<String> _images = [];
  bool _pickup = false, _busy = false;
  String? _progress, _error;

  @override
  void initState() {
    super.initState();
    final v = widget.editing ? ref.read(authControllerProvider).vendor : null;
    _name = TextEditingController(text: v?.businessName);
    _desc = TextEditingController(text: v?.description);
    _a1 = TextEditingController(text: v?.addressLine1);
    _a2 = TextEditingController(text: v?.addressLine2);
    _city = TextEditingController(text: v?.city);
    _stateValue = (v?.state ?? '').isEmpty ? null : v!.state;
    _pin = TextEditingController(text: v?.postalCode);
    final me = ref.read(authControllerProvider).me;
    _phone = TextEditingController(
      text: v?.contactPhone ?? me?.phone ?? me?.profilePhone,
    );
    _email = TextEditingController(
      text: v?.contactEmail ?? ref.read(authControllerProvider).me?.email,
    );
    _areas = TextEditingController(text: v?.servicePostalCodes.join(', '));
    _radius = TextEditingController(text: v?.serviceRadiusKm?.toString());
    // The design has no contact card: onboarding reuses the phone given at sign-up and only asks when it is missing or invalid.
    _askContact = widget.editing || !_phoneRe.hasMatch(_phone.text.trim());
    if (v != null) {
      _types.addAll(v.businessTypes);
      if (v.operatingHours.isNotEmpty) {
        _hours = {
          for (final d in weekdays)
            d: v.operatingHours[d] ?? const DayHours(closed: true),
        };
      }
      _images = [...v.shopImagePaths];
      _pickup = v.pickupAvailable;
    }
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _desc,
      _a1,
      _a2,
      _city,
      _pin,
      _phone,
      _email,
      _areas,
      _radius,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _addImages() async {
    final picked = await pickImages(context, max: 10 - _images.length);
    if (picked.isEmpty || !mounted) return;
    final uid = ref.read(authServiceProvider).userId;
    if (uid == null) return;
    setState(() => _busy = true);
    var failed = 0;
    for (var i = 0; i < picked.length; i++) {
      setState(
        () => _progress = 'Uploading image ${i + 1} of ${picked.length}…',
      );
      try {
        final path = await ref
            .read(imageStorageProvider)
            .upload(
              bucket: ImageBucket.shopImages,
              userId: uid,
              folder: 'shop',
              bytes: picked[i].bytes,
              extension: picked[i].extension,
              contentType: picked[i].contentType,
            );
        _images.add(path);
      } catch (_) {
        failed++;
      }
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _progress = null;
    });
    if (failed > 0) {
      showSnack(
        context,
        '$failed image${failed == 1 ? '' : 's'} could not be uploaded.',
        error: true,
      );
    }
  }

  List<String> _codes() => _areas.text
      .split(RegExp(r'[,\s]+'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toSet()
      .toList();

  Future<void> _submit() async {
    if (_busy) return;
    if (!_form.currentState!.validate()) return;
    if (_types.isEmpty) {
      setState(() => _error = 'Choose at least one business type.');
      return;
    }
    for (final e in _hours.entries) {
      final h = e.value;
      if (!h.closed && ((h.open ?? '').compareTo(h.close ?? '') >= 0)) {
        setState(
          () => _error =
              '${weekdayLabels[e.key]}: closing time must be after opening time.',
        );
        return;
      }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final input = BusinessInput(
      businessName: _name.text.trim(),
      businessTypes: _types.toList(),
      description: _desc.text.trim(),
      addressLine1: _a1.text.trim(),
      addressLine2: _a2.text.trim(),
      city: _city.text.trim(),
      state: _stateValue ?? '',
      postalCode: _pin.text.trim(),
      contactPhone: _phone.text.trim(),
      contactEmail: _email.text.trim(),
      operatingHours: _hours,
      shopImagePaths: _images,
      servicePostalCodes: _codes(),
      serviceRadiusKm: double.tryParse(_radius.text.trim()),
      pickupAvailable: _pickup,
    );
    try {
      final repo = ref.read(vendorProfileRepositoryProvider);
      final saved = widget.editing
          ? await repo.update(input)
          : await repo.register(input);
      ref.read(authControllerProvider.notifier).setVendor(saved);
      if (!mounted) return;
      showSnack(
        context,
        widget.editing
            ? 'Business details saved'
            : 'Application submitted for verification',
      );
      if (widget.editing && context.canPop()) context.pop();
    } on ApiException catch (e) {
      if (mounted) {
        setState(
          () => _error = e.details.isEmpty
              ? e.message
              : '${e.message} (${e.details.map((d) => d['field']).join(', ')})',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _required(String? v) => (v ?? '').trim().isEmpty ? 'Required' : null;

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      // Step 1 (the account) is behind the session: going back means leaving it.
      ref.read(authControllerProvider.notifier).signOut();
    }
  }

  /// Rounded outlined field used throughout the form. [label] floats up when typing; [tinted] gives the grey text-area look.
  InputDecoration _dec({
    String? label,
    bool req = false,
    String? hint,
    String? helper,
    IconData? icon,
    bool topIcon = false,
    bool tinted = false,
  }) {
    final p = context.palette;
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: c, width: w),
    );
    final edge = tinted ? p.line : p.ink.withValues(alpha: .14);
    Widget? prefix;
    if (icon != null && !topIcon) {
      prefix = Icon(icon, size: 22, color: p.ink.withValues(alpha: .78));
    }
    return InputDecoration(
      label: label == null
          ? null
          : Text.rich(
              TextSpan(
                text: label,
                children: [
                  if (req)
                    const TextSpan(
                      text: ' *',
                      style: TextStyle(color: AppColors.danger),
                    ),
                ],
              ),
            ),
      hintText: hint,
      hintStyle: TextStyle(color: p.ink.withValues(alpha: .55)),
      helperText: helper,
      helperMaxLines: 2,
      helperStyle: TextStyle(color: p.muted, fontSize: 13.5),
      counterStyle: TextStyle(color: p.muted, fontSize: 13.5),
      labelStyle: TextStyle(color: p.ink.withValues(alpha: .78), fontSize: 16),
      floatingLabelStyle: TextStyle(
        color: p.primary,
        fontWeight: FontWeight.w600,
      ),
      prefixIcon: prefix,
      prefixIconConstraints: const BoxConstraints(minWidth: 48),
      filled: true,
      fillColor: tinted ? p.ink.withValues(alpha: .04) : p.surface,
      contentPadding: EdgeInsets.fromLTRB(topIcon ? 52 : 14, 15, 14, 15),
      border: border(edge),
      enabledBorder: border(edge),
      focusedBorder: border(p.primary, 1.6),
      errorBorder: border(AppColors.danger),
      focusedErrorBorder: border(AppColors.danger, 1.6),
    );
  }

  /// Bold label above a field, with an optional red `*` or a lighter "(optional)".
  Widget _fieldLabel(String text, {bool req = false, bool optional = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text.rich(
          TextSpan(
            text: text,
            children: [
              if (req)
                const TextSpan(
                  text: ' *',
                  style: TextStyle(color: AppColors.danger),
                ),
              if (optional)
                const TextSpan(
                  text: ' (optional)',
                  style: TextStyle(fontWeight: FontWeight.w400),
                ),
            ],
          ),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
      );

  Widget _storefront(AppPalette p) {
    final img = Image.asset(
      'assets/images/business/business_storefront.png',
      height: 150,
      fit: BoxFit.contain,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => const SizedBox(height: 150),
    );
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: dark
          ? ClipRRect(borderRadius: BorderRadius.circular(20), child: img)
          // The artwork has a white backdrop: multiplying by the page colour makes it melt into the screen.
          : ColorFiltered(
              colorFilter: ColorFilter.mode(p.background, BlendMode.multiply),
              child: img,
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final storage = ref.read(imageStorageProvider);
    final states = [
      ...indianStates,
      if (_stateValue != null && !indianStates.contains(_stateValue))
        _stateValue!,
    ];
    return Scaffold(
      appBar: AppBar(
        backgroundColor: p.background,
        scrolledUnderElevation: 0,
        leading: widget.editing
            ? null
            : IconButton(
                tooltip: 'Back',
                icon: const Icon(Icons.arrow_back),
                onPressed: _back,
              ),
        title: Text(widget.editing ? 'Edit business' : 'Business details'),
        actions: [
          if (!widget.editing)
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: p.primary,
                textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              onPressed: () =>
                  ref.read(authControllerProvider.notifier).signOut(),
              child: const Text('Log out'),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, AppSpacing.xl),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!widget.editing)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 6),
                            const StepProgress(
                              step: 2,
                              total: 2,
                              label: 'Your business',
                              bold: true,
                            ),
                            const SizedBox(height: 6),
                            _storefront(p),
                            const SizedBox(height: 2),
                            Text(
                              'Tell us about your business',
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(
                                    fontSize: 27,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -.5,
                                    height: 1.15,
                                  ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'An administrator verifies these details before you can list products or services.',
                              style: TextStyle(
                                color: p.ink.withValues(alpha: .7),
                                fontSize: 16,
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 18),
                          ],
                        ),
                      ),
                    if (_error != null)
                      StatusBanner(
                        _error!,
                        color: AppColors.danger,
                        icon: Icons.error_outline,
                      ),
                    FormSection(
                      icon: Icons.storefront_outlined,
                      title: 'Business type',
                      required: true,
                      subtitle: 'Choose everything that applies',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 10,
                            children: [
                              for (final t in BusinessType.values)
                                _TypeChip(
                                  label: t.label,
                                  selected: _types.contains(t),
                                  onTap: () => setState(
                                    () => _types.contains(t)
                                        ? _types.remove(t)
                                        : _types.add(t),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 26),
                          _fieldLabel('Business name', req: true),
                          TextFormField(
                            controller: _name,
                            decoration: _dec(
                              hint: 'Enter business name',
                              icon: Icons.storefront_outlined,
                            ),
                            maxLength: 150,
                            validator: (v) => (v ?? '').trim().length < 2
                                ? 'At least 2 characters'
                                : null,
                          ),
                          const SizedBox(height: 14),
                          _fieldLabel('About your business', optional: true),
                          Stack(
                            children: [
                              TextFormField(
                                controller: _desc,
                                decoration: _dec(
                                  hint: 'Briefly describe your business...',
                                  icon: Icons.description_outlined,
                                  topIcon: true,
                                  tinted: true,
                                ),
                                minLines: 3,
                                maxLines: 4,
                                maxLength: 2000,
                              ),
                              Positioned(
                                left: 14,
                                top: 15,
                                child: IgnorePointer(
                                  child: Icon(
                                    Icons.description_outlined,
                                    size: 22,
                                    color: p.ink.withValues(alpha: .78),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    FormSection(
                      icon: Icons.place_outlined,
                      title: 'Address',
                      required: true,
                      child: Column(
                        children: [
                          TextFormField(
                            controller: _a1,
                            decoration: _dec(
                              label: 'Address line 1',
                              req: true,
                              icon: Icons.home_outlined,
                            ),
                            validator: _required,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _a2,
                            decoration: _dec(
                              label: 'Address line 2 (optional)',
                              icon: Icons.home_outlined,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 6,
                                child: TextFormField(
                                  controller: _city,
                                  decoration: _dec(
                                    label: 'City',
                                    req: true,
                                    icon: Icons.apartment_outlined,
                                  ),
                                  validator: _required,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                flex: 5,
                                child: DropdownButtonFormField<String>(
                                  initialValue: _stateValue,
                                  isExpanded: true,
                                  menuMaxHeight: 320,
                                  borderRadius: BorderRadius.circular(12),
                                  icon: const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                  ),
                                  decoration: _dec(label: 'State', req: true),
                                  items: [
                                    for (final s in states)
                                      DropdownMenuItem(
                                        value: s,
                                        child: Text(
                                          s,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                  ],
                                  onChanged: (v) =>
                                      setState(() => _stateValue = v),
                                  validator: (v) =>
                                      v == null ? 'Required' : null,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _pin,
                            decoration: _dec(
                              label: 'Postal code',
                              req: true,
                              icon: Icons.markunread_mailbox_outlined,
                            ),
                            validator: (v) =>
                                RegExp(
                                  r'^[A-Za-z0-9 \-]{3,10}$',
                                ).hasMatch((v ?? '').trim())
                                ? null
                                : '3-10 letters/digits',
                          ),
                        ],
                      ),
                    ),
                    if (_askContact)
                      FormSection(
                        icon: Icons.call_outlined,
                        title: 'Contact',
                        child: Column(
                          children: [
                            TextFormField(
                              controller: _phone,
                              keyboardType: TextInputType.phone,
                              decoration: _dec(
                                label: 'Business phone',
                                req: true,
                                hint: '+919876543210',
                                icon: Icons.phone_outlined,
                              ),
                              validator: (v) =>
                                  _phoneRe.hasMatch((v ?? '').trim())
                                  ? null
                                  : 'Enter 7-15 digits',
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _email,
                              keyboardType: TextInputType.emailAddress,
                              decoration: _dec(
                                label: 'Business e-mail (optional)',
                                icon: Icons.mail_outline,
                              ),
                              validator: (v) =>
                                  (v ?? '').trim().isEmpty ||
                                      RegExp(
                                        r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                                      ).hasMatch(v!.trim())
                                  ? null
                                  : 'Enter a valid e-mail',
                            ),
                          ],
                        ),
                      ),
                    FormSection(
                      icon: Icons.schedule_outlined,
                      title: 'Business hours',
                      subtitle: 'Set your shop working days and hours',
                      subtitleBelow: true,
                      child: HoursEditor(
                        hours: _hours,
                        onChanged: (h) => setState(() => _hours = h),
                      ),
                    ),
                    FormSection(
                      icon: Icons.local_shipping_outlined,
                      title: 'Service area & pickup',
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Offer doorstep pickup & drop-off',
                                      style: TextStyle(
                                        fontSize: 17.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Customers can ask you to collect and return their cycle.',
                                      style: TextStyle(
                                        color: p.ink.withValues(alpha: .7),
                                        fontSize: 15,
                                        height: 1.3,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              _AppSwitch(
                                label: 'Offer doorstep pickup and drop-off',
                                value: _pickup,
                                onChanged: (v) => setState(() => _pickup = v),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _areas,
                            decoration: _dec(
                              label: 'Pickup service-area postal codes',
                              hint: '411001, 411002',
                              helper:
                                  'Comma separated. Leave empty to serve any address.',
                              icon: Icons.place_outlined,
                            ),
                            validator: (v) =>
                                _codes().every(
                                  (c) => RegExp(
                                    r'^[A-Za-z0-9 \-]{3,10}$',
                                  ).hasMatch(c),
                                )
                                ? null
                                : 'Check the postal codes',
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _radius,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: _dec(
                              label: 'Service radius in km (optional)',
                              icon: Icons.my_location_outlined,
                            ),
                            validator: (v) {
                              final d = double.tryParse((v ?? '').trim());
                              return (v ?? '').trim().isEmpty ||
                                      (d != null && d >= 0 && d <= 500)
                                  ? null
                                  : '0-500';
                            },
                          ),
                        ],
                      ),
                    ),
                    FormSection(
                      icon: Icons.image_outlined,
                      title: 'Shop photos (${_images.length}/10)',
                      subtitle:
                          'Optional, but shops with photos look more trustworthy',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_progress != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Row(
                                children: [
                                  const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(child: Text(_progress!)),
                                ],
                              ),
                            ),
                          SizedBox(
                            height: 108,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount:
                                  _images.length +
                                  (_images.length < 10 ? 1 : 0),
                              separatorBuilder: (_, _) =>
                                  const SizedBox(width: 8),
                              itemBuilder: (_, i) => i == _images.length
                                  ? _AddPhotoTile(
                                      onTap: _busy ? null : _addImages,
                                    )
                                  : Stack(
                                      children: [
                                        SizedBox(
                                          width: 108,
                                          height: 108,
                                          child: AppNetworkImage(
                                            storage.publicUrl(
                                              ImageBucket.shopImages,
                                              _images[i],
                                            ),
                                            radius: 14,
                                            icon: Icons.storefront,
                                          ),
                                        ),
                                        Positioned(
                                          top: 2,
                                          right: 2,
                                          child: InkWell(
                                            onTap: () => setState(
                                              () => _images.removeAt(i),
                                            ),
                                            child: const CircleAvatar(
                                              radius: 11,
                                              backgroundColor: Colors.black54,
                                              child: Icon(
                                                Icons.close,
                                                size: 14,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(54),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          textStyle: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        onPressed: _busy ? null : _submit,
                        child: _busy && _progress == null
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              )
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (!widget.editing) ...[
                                    const Icon(Icons.verified_user, size: 22),
                                    const SizedBox(width: 10),
                                  ],
                                  Flexible(
                                    child: Text(
                                      widget.editing
                                          ? 'Save changes'
                                          : 'Submit for verification',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                    if (!widget.editing)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.lock_outline, size: 16, color: p.muted),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'You can update these details later from your account.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: p.muted,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pill toggle for one business type: soft green with a check when selected.
class _TypeChip extends StatelessWidget {
  const _TypeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: ExcludeSemantics(
        child: Material(
          color: selected ? p.primary.withValues(alpha: .13) : p.surface,
          shape: StadiumBorder(
            side: BorderSide(
              color: selected ? p.primary.withValues(alpha: .45) : p.line,
              width: selected ? 1.4 : 1.2,
            ),
          ),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selected) ...[
                    Icon(Icons.check_circle, size: 21, color: p.primary),
                    const SizedBox(width: 7),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: selected ? p.primary : p.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Dashed "add photos" tile that sits at the end of the photo strip.
class _AddPhotoTile extends StatelessWidget {
  const _AddPhotoTile({required this.onTap});
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: 'Add photos',
      child: InkWell(
        key: const Key('add-shop-photo'),
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: CustomPaint(
          foregroundPainter: _DashedBorderPainter(
            color: p.primary.withValues(alpha: .45),
            radius: 14,
          ),
          child: Container(
            width: 128,
            height: 108,
            decoration: BoxDecoration(
              color: p.primary.withValues(alpha: .07),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.add_a_photo_outlined, size: 34, color: p.primary),
                const SizedBox(height: 8),
                Text(
                  'Add photos',
                  style: TextStyle(
                    color: p.primary,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color, required this.radius});
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(radius),
        ).deflate(.7),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 10) {
        canvas.drawPath(m.extractPath(d, d + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) =>
      old.color != color || old.radius != radius;
}

/// Pending / rejected / suspended: the vendor cannot operate yet. All facts come from the backend.
class VendorStatusScreen extends ConsumerStatefulWidget {
  const VendorStatusScreen({super.key});
  @override
  ConsumerState<VendorStatusScreen> createState() => _VendorStatusScreenState();
}

class _VendorStatusScreenState extends ConsumerState<VendorStatusScreen> {
  bool _checking = false;

  Future<void> _check() async {
    setState(() => _checking = true);
    await ref.read(authControllerProvider.notifier).refreshVendor();
    if (mounted) setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final v = auth.vendor;
    final (icon, color, title, body) = switch (auth.stage) {
      VendorStage.rejected => (
        Icons.cancel_outlined,
        AppColors.danger,
        'Application not approved',
        'Your business application was not approved.',
      ),
      VendorStage.suspended => (
        Icons.block,
        AppColors.danger,
        'Account suspended',
        'Your vendor account is suspended, so you cannot list products, take orders or manage bookings.',
      ),
      _ => (
        Icons.hourglass_top_rounded,
        AppColors.warning,
        'Verification pending',
        'Your application was submitted and is waiting for an administrator to verify it. You will be able to list products and services once it is approved.',
      ),
    };
    final stage = auth.stage;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Business status'),
        actions: [
          TextButton(
            onPressed: () =>
                ref.read(authControllerProvider.notifier).signOut(),
            child: const Text('Log out'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _check,
        child: ListView(
          // Always scrollable so pull-to-refresh works even when the content is short.
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    StatusHero(
                      icon: icon,
                      color: color,
                      title: title,
                      body: body,
                    ),
                    if ((v?.rejectionReason ?? '').isNotEmpty) ...[
                      const SizedBox(height: 16),
                      StatusBanner(
                        'Reason from the administrator: ${v!.rejectionReason}',
                        color: AppColors.danger,
                      ),
                    ],
                    if (stage != VendorStage.suspended) ...[
                      const SizedBox(height: 16),
                      _Panel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Application progress',
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 16),
                            VerificationTimeline(
                              accent: color,
                              steps: [
                                const TimelineStep(
                                  'Account created',
                                  'Your login is ready',
                                  ProgressState.done,
                                ),
                                const TimelineStep(
                                  'Business details sent',
                                  'Submitted for verification',
                                  ProgressState.done,
                                ),
                                TimelineStep(
                                  'Administrator review',
                                  stage == VendorStage.rejected
                                      ? 'Needs changes'
                                      : 'In progress',
                                  stage == VendorStage.rejected
                                      ? ProgressState.failed
                                      : ProgressState.current,
                                ),
                                const TimelineStep(
                                  'Start selling',
                                  'List products and services',
                                  ProgressState.todo,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (v != null) ...[
                      const SizedBox(height: 16),
                      _Panel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: context.palette.primary.withValues(
                                      alpha: .1,
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    Icons.storefront_outlined,
                                    color: context.palette.primary,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        v.businessName,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                            ),
                                      ),
                                      Text(
                                        v.businessTypes
                                            .map((t) => t.label)
                                            .join(', '),
                                        style: TextStyle(
                                          color: context.palette.muted,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                StatusPill(
                                  humanizeStatus(v.verificationStatus),
                                  color,
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Divider(color: context.palette.line, height: 1),
                            const SizedBox(height: 8),
                            InfoRow('City', '${v.city}, ${v.state}'),
                            InfoRow('Phone', v.contactPhone),
                            if (v.reviewedAt != null)
                              InfoRow(
                                'Reviewed',
                                '${v.reviewedAt!.toLocal()}'.split('.').first,
                              ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    AppButton(
                      label: 'Check status',
                      icon: Icons.refresh,
                      busy: _checking,
                      onPressed: _check,
                    ),
                    if (stage == VendorStage.pending) ...[
                      const SizedBox(height: 10),
                      Text(
                        'You can also pull down to refresh.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: context.palette.muted,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                    if (stage == VendorStage.rejected) ...[
                      const SizedBox(height: 10),
                      AppButton(
                        label: 'Update business details',
                        outlined: true,
                        icon: Icons.edit_outlined,
                        onPressed: () => context.push('/business/edit'),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Your changes are saved to your application. There is no automatic re-submission yet: an administrator decides whether to review it again.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: context.palette.muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    if (stage == VendorStage.suspended &&
                        (AppConfig.supportEmail.isNotEmpty ||
                            AppConfig.supportPhone.isNotEmpty))
                      Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: _Panel(
                          child: Row(
                            children: [
                              Icon(
                                Icons.support_agent_rounded,
                                color: context.palette.primary,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Contact support: ${[AppConfig.supportEmail, AppConfig.supportPhone].where((e) => e.isNotEmpty).join(' · ')}',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bordered surface used by the status screen's cards.
class _Panel extends StatelessWidget {
  const _Panel({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.line),
      ),
      child: child,
    );
  }
}

String humanizeStatus(String s) => s.isEmpty
    ? s
    : '${s[0].toUpperCase()}${s.substring(1).replaceAll('_', ' ')}';

/// Read-only business profile with an Edit action (not available while suspended: the backend refuses it too).
class BusinessProfileScreen extends ConsumerWidget {
  const BusinessProfileScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final v = auth.vendor;
    final storage = ref.read(imageStorageProvider);
    if (v == null) return const Scaffold(body: LoadingView());
    return Scaffold(
      appBar: AppBar(
        title: const Text('Business profile'),
        actions: [
          if (!v.isSuspended)
            IconButton(
              tooltip: 'Edit',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => context.push('/business/edit'),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          if (v.shopImagePaths.isNotEmpty)
            SizedBox(
              height: 150,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: v.shopImagePaths.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) => SizedBox(
                  width: 200,
                  child: AppNetworkImage(
                    storage.publicUrl(
                      ImageBucket.shopImages,
                      v.shopImagePaths[i],
                    ),
                    icon: Icons.storefront,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  v.businessName,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              StatusChip(v.verificationStatus),
            ],
          ),
          if ((v.description ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(v.description!),
            ),
          const SizedBox(height: 14),
          SectionCard(
            title: 'Business',
            child: Column(
              children: [
                InfoRow('Type', v.businessTypes.map((t) => t.label).join(', ')),
                InfoRow(
                  'Address',
                  [
                    v.addressLine1,
                    v.addressLine2,
                    v.city,
                    '${v.state} ${v.postalCode}',
                  ].where((e) => (e ?? '').isNotEmpty).join(', '),
                ),
                InfoRow('Phone', v.contactPhone),
                if ((v.contactEmail ?? '').isNotEmpty)
                  InfoRow('E-mail', v.contactEmail!),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Operating hours',
            child: Column(
              children: [
                for (final d in weekdays)
                  InfoRow(
                    weekdayLabels[d]!,
                    (v.operatingHours[d] == null || v.operatingHours[d]!.closed)
                        ? 'Closed'
                        : '${v.operatingHours[d]!.open} – ${v.operatingHours[d]!.close}',
                  ),
                if (v.operatingHours.isEmpty)
                  const Text(
                    'Not set. Customers cannot book services until opening hours are configured.',
                    style: TextStyle(color: AppColors.warning),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Pickup & service area',
            child: Column(
              children: [
                InfoRow(
                  'Doorstep pickup',
                  v.pickupAvailable ? 'Offered' : 'Not offered',
                ),
                InfoRow(
                  'Postal codes',
                  v.servicePostalCodes.isEmpty
                      ? 'Any address'
                      : v.servicePostalCodes.join(', '),
                ),
                if (v.serviceRadiusKm != null)
                  InfoRow('Radius', '${v.serviceRadiusKm} km'),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Verification',
            child: Column(
              children: [
                InfoRow(
                  'Status',
                  humanizeStatus(v.verificationStatus),
                  bold: true,
                ),
                Text(
                  'Verification and permissions are managed by the platform administrator and cannot be changed in the app.',
                  style: TextStyle(color: context.palette.muted, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
