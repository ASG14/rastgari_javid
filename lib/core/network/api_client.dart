import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';

class ApiClient {
  ApiClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<Map<String, dynamic>> get(String path, {String? token}) async {
    final uri = _buildUri(path);
    final response = await _client.get(uri, headers: _headers(token: token));

    return _handleResponse(response, method: 'GET', uri: uri);
  }

  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
    String? token,
  }) async {
    final uri = _buildUri(path);
    final response = await _client.post(
      uri,
      headers: _headers(token: token),
      body: jsonEncode(body ?? <String, dynamic>{}),
    );

    return _handleResponse(response, method: 'POST', uri: uri);
  }

  Future<Map<String, dynamic>> put(
    String path, {
    Map<String, dynamic>? body,
    String? token,
  }) async {
    final uri = _buildUri(path);
    final response = await _client.put(
      uri,
      headers: _headers(token: token),
      body: jsonEncode(body ?? <String, dynamic>{}),
    );

    return _handleResponse(response, method: 'PUT', uri: uri);
  }

  Future<Map<String, dynamic>> patch(
    String path, {
    Map<String, dynamic>? body,
    String? token,
  }) async {
    final uri = _buildUri(path);
    final response = await _client.patch(
      uri,
      headers: _headers(token: token),
      body: jsonEncode(body ?? <String, dynamic>{}),
    );

    return _handleResponse(response, method: 'PATCH', uri: uri);
  }

  Future<Map<String, dynamic>> delete(String path, {String? token}) async {
    final uri = _buildUri(path);
    final response = await _client.delete(uri, headers: _headers(token: token));

    return _handleResponse(response, method: 'DELETE', uri: uri);
  }

  Uri _buildUri(String path) {
    final normalizedPath = path.startsWith('/') ? path : '/$path';

    return Uri.parse('${ApiConfig.baseUrl}$normalizedPath');
  }

  Map<String, String> _headers({String? token}) {
    final headers = <String, String>{
      'Content-Type': 'application/json; charset=utf-8',
      'Accept': 'application/json',
    };

    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    return headers;
  }

  Map<String, dynamic> _handleResponse(
    http.Response response, {
    required String method,
    required Uri uri,
  }) {
    final rawBody = utf8.decode(response.bodyBytes, allowMalformed: true);

    final debugDetails =
        'METHOD: $method\n'
        'URL: $uri\n'
        'HTTP STATUS: ${response.statusCode}\n'
        'RESPONSE HEADERS: ${response.headers}\n'
        'RESPONSE BODY:\n${rawBody.isEmpty ? '<empty>' : rawBody}';

    dynamic decoded;

    try {
      decoded = jsonDecode(rawBody);
    } on FormatException {
      throw ApiException(
        'پاسخ سرور در قالب JSON معتبر نیست.',
        statusCode: response.statusCode,
        debugDetails: debugDetails,
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw ApiException(
        'ساختار پاسخ سرور نامعتبر است.',
        statusCode: response.statusCode,
        debugDetails: debugDetails,
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded['error'];

      throw ApiException(
        message is String ? message : 'درخواست با خطا مواجه شد.',
        statusCode: response.statusCode,
        debugDetails: debugDetails,
      );
    }

    return decoded;
  }

  void close() {
    _client.close();
  }
}

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode, this.debugDetails});

  final String message;
  final int? statusCode;
  final String? debugDetails;

  @override
  String toString() {
    return [
      message,
      if (statusCode != null) 'HTTP STATUS: $statusCode',
      if (debugDetails != null && debugDetails!.isNotEmpty) debugDetails!,
    ].join('\n\n');
  }
}
