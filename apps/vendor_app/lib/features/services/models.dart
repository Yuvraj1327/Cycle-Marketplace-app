import '../../core/utils/json.dart';

class ServiceCategory {
  const ServiceCategory({required this.id, required this.name});
  final String id, name;
  factory ServiceCategory.fromJson(Map<String, dynamic> j) => ServiceCategory(
    id: j['id'] as String,
    name: (j['name'] as String?) ?? '',
  );
}

/// One item of the workshop job-card checklist (the same 28 items for every dealer).
class ServiceActivity {
  const ServiceActivity({required this.id, required this.name});
  final int id;
  final String name;
  factory ServiceActivity.fromJson(Map<String, dynamic> j) =>
      ServiceActivity(id: asInt(j['id']), name: (j['name'] as String?) ?? '');
}

/// A package slot of the Manage Services screen: a suggested name/hint plus the vendor's own service for it (null = not offered).
/// Templates carry no price and no activities: the dealer sets both.
class ServiceTemplate {
  const ServiceTemplate({
    required this.key,
    required this.name,
    required this.hint,
    this.service,
  });
  final String key, name, hint;
  final VendorService? service;
  bool get isCustom => key == 'custom';
  factory ServiceTemplate.fromJson(Map<String, dynamic> j) => ServiceTemplate(
    key: j['key'] as String,
    name: (j['name'] as String?) ?? '',
    hint: (j['hint'] as String?) ?? '',
    service: j['service'] is Map
        ? VendorService.fromJson(asMap(j['service']))
        : null,
  );
}

const dayCodes = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];

class VendorService {
  const VendorService({
    required this.id,
    required this.categoryId,
    this.categoryName,
    required this.name,
    this.description,
    required this.price,
    this.durationMinutes,
    required this.isActive,
    required this.isAvailable,
    this.availableDays,
    required this.slotMinutes,
    required this.maxPerSlot,
    this.template = 'custom',
    this.activityIds = const [],
  });
  final String id, categoryId, name;
  final String template; // safety | general | overhaul | custom
  final List<int> activityIds; // included checklist items chosen by the dealer
  final String? categoryName, description;
  final double price;
  final int? durationMinutes;
  final bool isActive, isAvailable;
  final List<String>? availableDays; // null = every day the business is open
  final int slotMinutes, maxPerSlot;

  factory VendorService.fromJson(Map<String, dynamic> j) => VendorService(
    id: j['id'] as String,
    categoryId: (j['service_category_id'] as String?) ?? '',
    categoryName: asStringOrNull(asMap(j['category'])['name']),
    name: (j['name'] as String?) ?? '',
    description: asStringOrNull(j['description']),
    price: asDouble(j['price']),
    durationMinutes: j['estimated_duration_minutes'] == null
        ? null
        : asInt(j['estimated_duration_minutes']),
    isActive: j['is_active'] != false,
    isAvailable: j['is_available'] != false,
    availableDays: j['available_days'] is List
        ? (j['available_days'] as List).map((e) => '$e').toList()
        : null,
    slotMinutes: asInt(j['slot_minutes'], 60),
    maxPerSlot: asInt(j['max_bookings_per_slot'], 1),
    template: (j['service_template'] as String?) ?? 'custom',
    activityIds: j['included_activity_ids'] is List
        ? (j['included_activity_ids'] as List).map((e) => asInt(e)).toList()
        : const [],
  );
}

class ServiceInput {
  const ServiceInput({
    this.categoryId,
    this.template = 'custom',
    this.activityIds = const [],
    required this.name,
    this.description,
    required this.price,
    this.durationMinutes,
    required this.isAvailable,
    this.availableDays,
    required this.slotMinutes,
    required this.maxPerSlot,
  });
  final String name, template;
  final String?
  categoryId; // null = the backend's default category (packages) / keep the current one (edit)
  final List<int> activityIds;
  final String? description;
  final double price;
  final int? durationMinutes;
  final bool isAvailable;
  final List<String>? availableDays;
  final int slotMinutes, maxPerSlot;

  Map<String, dynamic> toJson() => {
    'service_category_id': ?categoryId,
    'service_template': template,
    'included_activity_ids': activityIds,
    'name': name,
    'description': (description ?? '').isEmpty ? null : description,
    'price': price,
    'estimated_duration_minutes': durationMinutes,
    'is_available': isAvailable,
    'available_days': availableDays,
    'slot_minutes': slotMinutes,
    'max_bookings_per_slot': maxPerSlot,
  };
}
