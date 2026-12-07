import 'package:flutter_test/flutter_test.dart';
import 'package:urban_byte/app/api_config.dart';

void main() {
  group('resolveApiBaseUrl', () {
    test('uses configured endpoint and removes trailing slashes', () {
      expect(
        resolveApiBaseUrl(
          isWeb: true,
          configured: 'https://api.example.com/api/v1///',
          currentUri: Uri.parse('https://app.example.com/'),
        ),
        'https://api.example.com/api/v1',
      );
    });

    test('uses same-origin API path for web when no override is supplied', () {
      expect(
        resolveApiBaseUrl(
          isWeb: true,
          configured: '',
          currentUri: Uri.parse('https://app.example.com/pos/today'),
        ),
        'https://app.example.com/api/v1',
      );
    });

    test('keeps native LAN development endpoint when unset', () {
      expect(
        resolveApiBaseUrl(
          isWeb: false,
          configured: '',
          currentUri: Uri.parse('file:///C:/UrbanByte/'),
        ),
        'http://192.168.1.8:4000/api/v1',
      );
    });

    test('uses explicit endpoint for native desktop production builds', () {
      expect(
        resolveApiBaseUrl(
          isWeb: false,
          configured: 'https://api.urbanbyte.example/api/v1/',
          currentUri: Uri.parse('file:///C:/UrbanByte/'),
        ),
        'https://api.urbanbyte.example/api/v1',
      );
    });
  });
}
