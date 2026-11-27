import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers whether this device has already shown the vendor intro. Overridden in `main()` with the SharedPreferences store.
abstract class OnboardingStore {
  bool get isCompleted;
  Future<void> markCompleted();
}

class SharedPrefsOnboardingStore implements OnboardingStore {
  SharedPrefsOnboardingStore(this._prefs);
  static const key = 'vendor_onboarding_completed';
  final SharedPreferences _prefs;

  static Future<SharedPrefsOnboardingStore> create() async =>
      SharedPrefsOnboardingStore(await SharedPreferences.getInstance());

  @override
  bool get isCompleted => _prefs.getBool(key) ?? false;

  @override
  Future<void> markCompleted() => _prefs.setBool(key, true);
}

/// Not persisted: the default when nothing is wired (tests); `main()` always overrides it.
/// It starts as "already seen" so tests that exercise the auth flow are not diverted to the intro.
class MemoryOnboardingStore implements OnboardingStore {
  MemoryOnboardingStore({bool completed = true}) : _completed = completed;
  bool _completed;
  @override
  bool get isCompleted => _completed;
  @override
  Future<void> markCompleted() async => _completed = true;
}

final onboardingStoreProvider = Provider<OnboardingStore>(
  (ref) => MemoryOnboardingStore(),
);

/// `true` once the intro has been finished or skipped. The router listens to it to decide the first screen.
class OnboardingController extends Notifier<bool> {
  @override
  bool build() => ref.watch(onboardingStoreProvider).isCompleted;

  Future<void> complete() async {
    state = true; // flip first so the UI and router never wait on disk
    try {
      await ref.read(onboardingStoreProvider).markCompleted();
    } catch (_) {
      // Persisting is best-effort: failing must never trap the vendor on the intro.
    }
  }
}

final onboardingCompletedProvider =
    NotifierProvider<OnboardingController, bool>(OnboardingController.new);
