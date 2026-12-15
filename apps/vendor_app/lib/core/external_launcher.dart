import 'package:url_launcher/url_launcher.dart';

/// Opens a link in another app (dialer, maps app, browser). Behind an interface so screens can be tested without a device.
abstract class ExternalLauncher {
  /// True when something was opened. Never throws.
  Future<bool> open(Uri uri);
}

class UrlLauncherExternal implements ExternalLauncher {
  const UrlLauncherExternal();
  @override
  Future<bool> open(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false; // no app can handle it (e.g. a tablet without a dialer)
    }
  }
}
