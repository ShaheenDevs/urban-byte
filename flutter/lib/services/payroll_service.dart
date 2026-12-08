import 'dart:convert';
import 'package:http/http.dart' as http;
import '../app/api_config.dart';
import '../app/app.locator.dart';
import 'auth_service.dart';

class PayrollService {
  final AuthService _auth = locator<AuthService>();
  Future<Map<String, String>> get _headers async {
    final token = await _auth.getAccessToken();
    if (token == null || token.isEmpty) {
      throw Exception('Please sign in again.');
    }
    return {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json'
    };
  }

  Future<dynamic> _request(String method, String path,
      {Map<String, dynamic>? body}) async {
    final uri = Uri.parse('$apiBaseUrl$path');
    final headers = await _headers;
    final response = switch (method) {
      'GET' => await http.get(uri, headers: headers),
      'POST' =>
        await http.post(uri, headers: headers, body: jsonEncode(body ?? {})),
      'PUT' =>
        await http.put(uri, headers: headers, body: jsonEncode(body ?? {})),
      'PATCH' =>
        await http.patch(uri, headers: headers, body: jsonEncode(body ?? {})),
      _ => throw Exception('Unsupported payroll request.'),
    };
    final decoded = jsonDecode(response.body);
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        decoded is! Map ||
        decoded['success'] != true) {
      throw Exception(decoded is Map
          ? decoded['message'] ?? 'Payroll request failed.'
          : 'Payroll request failed.');
    }
    return decoded['data'];
  }

  List<Map<String, dynamic>> _rows(dynamic value) => value is List
      ? value.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
      : [];
  Future<Map<String, dynamic>> myPayroll() async =>
      Map<String, dynamic>.from(await _request('GET', '/payroll/me') as Map);

  Future<List<Map<String, dynamic>>> salaries({String? branchId}) async {
    final query = branchId == null ? '' : '?branchId=$branchId';
    return _rows(await _request('GET', '/payroll/salaries$query'));
  }

  Future<List<Map<String, dynamic>>> records(
      {String? branchId, required String month}) async {
    final params = <String, String>{
      'periodMonth': month,
      if (branchId != null) 'branchId': branchId
    };
    final uri =
        Uri.parse('$apiBaseUrl/payroll').replace(queryParameters: params);
    final response = await http.get(uri, headers: await _headers);
    final decoded = jsonDecode(response.body);
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        decoded is! Map ||
        decoded['success'] != true) {
      throw Exception(decoded is Map
          ? decoded['message'] ?? 'Unable to load payroll.'
          : 'Unable to load payroll.');
    }
    return _rows(decoded['data']);
  }

  Future<void> saveSalary(
      {required String employeeId,
      required String salaryType,
      required double baseSalary,
      required double allowances,
      required double overtimeRate,
      required String effectiveFrom}) async {
    await _request('PUT', '/payroll/employees/$employeeId/salary', body: {
      'salaryType': salaryType,
      'baseSalary': baseSalary,
      'monthlyAllowances': allowances,
      'overtimeHourlyRate': overtimeRate,
      'effectiveFrom': effectiveFrom,
    });
  }

  Future<Map<String, dynamic>> generate(
          {required String branchId, required String month}) async =>
      Map<String, dynamic>.from(await _request('POST', '/payroll/generate',
              body: {'branchId': int.parse(branchId), 'periodMonth': month})
          as Map);
  Future<List<Map<String, dynamic>>> advances({String? branchId}) async {
    final query = branchId == null ? '' : '?branchId=$branchId';
    return _rows(await _request('GET', '/payroll/advances$query'));
  }

  Future<void> createAdvance(
          {required String employeeId,
          required String branchId,
          required double amount,
          required double monthlyDeduction,
          required String purpose,
          required String startMonth}) async =>
      _request('POST', '/payroll/advances', body: {
        'userId': int.parse(employeeId),
        'branchId': int.parse(branchId),
        'amount': amount,
        'monthlyDeduction': monthlyDeduction,
        'purpose': purpose,
        'startMonth': startMonth,
      });
  Future<void> decideAdvance(String id, String decision) async =>
      _request('POST', '/payroll/advances/$id/decision',
          body: {'decision': decision});
  Future<void> adjustDraft(String id,
          {required double deductions,
          required double advanceDeduction,
          String reason = ''}) async =>
      _request('PATCH', '/payroll/$id/adjustments', body: {
        'deductions': deductions,
        'advanceDeduction': advanceDeduction,
        if (reason.trim().isNotEmpty) 'reason': reason.trim(),
      });
  Future<void> approve(String id) async =>
      _request('POST', '/payroll/$id/approve');
  Future<void> markPaid(String id, String method, String reference) async =>
      _request('POST', '/payroll/$id/pay', body: {
        'paymentMethod': method,
        if (reference.trim().isNotEmpty) 'paymentReference': reference.trim(),
      });
}
