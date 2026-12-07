/// Override for a deployed server with:
/// flutter run --dart-define=API_BASE_URL=https://your-domain.com/api/v1
const apiBaseUrl = String.fromEnvironment('API_BASE_URL',
    defaultValue: 'http://192.168.1.4:4000/api/v1');
import 'package:flutter/foundation.dart';

/// Resolves the API URL once at startup.
///
/// Web deployments can use a same-origin reverse proxy by leaving
/// API_BASE_URL unset. Native builds keep the existing LAN development
/// default; production builds should always pass an HTTPS API_BASE_URL.
String resolveApiBaseUrl({
  required bool isWeb,
  required String configured,
  required Uri currentUri,
}) {
  final override = configured.trim().replaceFirst(RegExp(r'/+$'), '');
  if (override.isNotEmpty) return override;

  if (isWeb) {
    return currentUri.resolve('/api/v1').toString().replaceFirst(
          RegExp(r'/+$'),
          '',
        );
  }

  return 'http://192.168.1.8:4000/api/v1';
}

final String apiBaseUrl = resolveApiBaseUrl(
  isWeb: kIsWeb,
  configured: const String.fromEnvironment('API_BASE_URL'),
  currentUri: Uri.base,
);
