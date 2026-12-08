import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import '../app/api_config.dart';

class ReportService {
  ReportService({http.Client? client, FlutterSecureStorage? storage})
      : _client = client ?? http.Client(),
        _storage = storage ?? const FlutterSecureStorage();
  final http.Client _client;
  final FlutterSecureStorage _storage;

  Future<Map<String, dynamic>> financial(
      {required String from, required String to, String? branchId}) async {
    final token = await _storage.read(key: 'access_token');
    if (token == null || token.isEmpty) {
      throw Exception('Please sign in again.');
    }
    final query = <String, String>{
      'from': from,
      'to': to,
      if (branchId != null) 'branchId': branchId
    };
    final uri = Uri.parse('$apiBaseUrl/reports/financial')
        .replace(queryParameters: query);
    final response =
        await _client.get(uri, headers: {'Authorization': 'Bearer $token'});
    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        payload['success'] != true) {
      throw Exception(
          payload['message']?.toString() ?? 'Unable to load financial report.');
    }
    return Map<String, dynamic>.from(payload['data'] as Map);
  }

  Future<Map<String, dynamic>> analytics(
      {required String from, required String to, String? branchId}) async {
    final token = await _storage.read(key: 'access_token');
    if (token == null || token.isEmpty) {
      throw Exception('Please sign in again.');
    }
    final query = <String, String>{
      'from': from,
      'to': to,
      if (branchId != null) 'branchId': branchId
    };
    final uri = Uri.parse('$apiBaseUrl/reports/analytics')
        .replace(queryParameters: query);
    final response =
        await _client.get(uri, headers: {'Authorization': 'Bearer $token'});
    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        payload['success'] != true) {
      throw Exception(
          payload['message']?.toString() ?? 'Unable to load analytics.');
    }
    return Map<String, dynamic>.from(payload['data'] as Map);
  }

  Future<Map<String, dynamic>> consolidated({
    required String from,
    required String to,
  }) async {
    final token = await _storage.read(key: 'access_token');
    if (token == null || token.isEmpty) {
      throw Exception('Please sign in again.');
    }
    final uri = Uri.parse('$apiBaseUrl/reports/consolidated').replace(
      queryParameters: {'from': from, 'to': to},
    );
    final response = await _client.get(
      uri,
      headers: {'Authorization': 'Bearer $token'},
    );
    Map<String, dynamic> payload;
    try {
      payload = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw Exception('Unable to read consolidated report response.');
    }
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        payload['success'] != true) {
      throw Exception(
        payload['message']?.toString() ??
            'Unable to load consolidated owner report.',
      );
    }
    final data = payload['data'];
    if (data is! Map) {
      throw Exception('Invalid consolidated report response.');
    }
    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> employeeProductivity({
    required String from,
    required String to,
    String? branchId,
  }) async {
    final token = await _storage.read(key: 'access_token');
    if (token == null || token.isEmpty) {
      throw Exception('Please sign in again.');
    }
    final query = <String, String>{
      'from': from,
      'to': to,
      if (branchId != null) 'branchId': branchId,
    };
    final uri = Uri.parse('$apiBaseUrl/reports/employee-productivity')
        .replace(queryParameters: query);
    final response =
        await _client.get(uri, headers: {'Authorization': 'Bearer $token'});
    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        payload['success'] != true) {
      throw Exception(payload['message']?.toString() ??
          'Unable to load employee productivity.');
    }
    return Map<String, dynamic>.from(payload['data'] as Map);
  }

  Future<List<Map<String, dynamic>>> performanceTargets({
    required String periodMonth,
    String? branchId,
  }) async {
    final token = await _storage.read(key: 'access_token');
    if (token == null || token.isEmpty) {
      throw Exception('Please sign in again.');
    }
    final query = <String, String>{
      'periodMonth': periodMonth,
      if (branchId != null) 'branchId': branchId,
    };
    final uri = Uri.parse('$apiBaseUrl/reports/performance-targets')
        .replace(queryParameters: query);
    final response =
        await _client.get(uri, headers: {'Authorization': 'Bearer $token'});
    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        payload['success'] != true) {
      throw Exception(payload['message']?.toString() ??
          'Unable to load performance targets.');
    }
    return (payload['data'] as List? ?? [])
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
  }

  Future<void> savePerformanceTarget({
    required String branchId,
    required String userId,
    required String periodMonth,
    required String targetType,
    required double targetValue,
  }) async {
    final token = await _storage.read(key: 'access_token');
    if (token == null || token.isEmpty) {
      throw Exception('Please sign in again.');
    }
    final uri = Uri.parse('$apiBaseUrl/reports/performance-targets');
    final response = await _client.put(
      uri,
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json'
      },
      body: jsonEncode({
        'branchId': int.parse(branchId),
        'userId': int.parse(userId),
        'periodMonth': periodMonth,
        'targetType': targetType,
        'targetValue': targetValue,
      }),
    );
    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        payload['success'] != true) {
      throw Exception(payload['message']?.toString() ??
          'Unable to save performance target.');
    }
  }
}
