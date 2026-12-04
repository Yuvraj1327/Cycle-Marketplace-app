import '../../core/api/api_client.dart';
import '../../core/models/paged.dart';
import '../../core/utils/json.dart';
import 'models.dart';

class ServiceRepository {
  ServiceRepository(this._api);
  final ApiClient _api;

  Future<Paged<VendorService>> list(
    int page, {
    bool? isActive,
    String? q,
    String? template,
    int limit = 20,
  }) async => Paged.fromJson(
    await _api.get(
      '/vendor/services',
      query: {
        'is_active': isActive,
        'service_template': template,
        'q': q,
        'page': page,
        'limit': limit,
      },
    ),
    VendorService.fromJson,
  );
  Future<VendorService> get(String id) async =>
      VendorService.fromJson(asMap(await _api.get('/vendor/services/$id')));
  Future<VendorService> create(ServiceInput s) async => VendorService.fromJson(
    asMap(await _api.post('/vendor/services', body: s.toJson())),
  );
  Future<VendorService> replace(
    String id,
    ServiceInput s, {
    required bool isActive,
  }) async => VendorService.fromJson(
    asMap(
      await _api.put(
        '/vendor/services/$id',
        body: {...s.toJson(), 'is_active': isActive},
      ),
    ),
  );
  Future<VendorService> patch(String id, Map<String, dynamic> changes) async =>
      VendorService.fromJson(
        asMap(await _api.patch('/vendor/services/$id', body: changes)),
      );
  Future<void> delete(String id) async => _api.delete('/vendor/services/$id');

  /// Safety / General / Overhaul / Custom, each with the vendor's own service (or null).
  Future<List<ServiceTemplate>> templates() async => asMapList(
    await _api.get('/vendor/services/templates'),
  ).map(ServiceTemplate.fromJson).toList();
  Future<List<ServiceActivity>> activities() async => asMapList(
    await _api.get('/service-activities', auth: false),
  ).map(ServiceActivity.fromJson).toList();
  Future<List<ServiceCategory>> categories() async => asMapList(
    await _api.get('/service-categories', auth: false),
  ).map(ServiceCategory.fromJson).toList();
}
