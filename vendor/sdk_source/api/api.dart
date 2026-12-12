import 'dart:convert';

import 'package:http/http.dart' as http;

import '../vars/kv.dart';
import '../vars/vars.dart';

http.Client _apiClient = http.Client();

/// Overrides the shared client, primarily for local mock mode and tests.
void setApiClient(http.Client client) {
  _apiClient.close();
  _apiClient = client;
}

http.Client get apiClient => _apiClient;

/// Supports the gateway envelope used by both the real API and Mock router.
Map<String, dynamic> apiResponseData(dynamic decoded) {
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('invalid API response');
  }
  int? code;
  if (decoded.containsKey('code')) {
    code = int.tryParse('${decoded['code']}');
    if (code == null || code != 0) {
      throw FormatException('${decoded['message'] ?? 'API request failed'}');
    }
  }
  if (!decoded.containsKey('data')) return decoded;
  final nested = decoded['data'];
  if (nested is Map<String, dynamic>) return nested;
  if (nested == null && code == 0) return <String, dynamic>{};
  throw const FormatException('invalid API response data');
}

/// The standalone SDK uses the same typed request interface as the app.
Future<T> apiRequest<T>(
  String method,
  String path,
  T Function(Map<String, dynamic>) decode, {
  Object? data,
  Map<String, Object?> query = const {},
  Map<String, String>? header,
}) async {
  final tokens = await getTokens();
  final params = <String, String>{
    for (final e in query.entries)
      if (e.value != null) e.key: e.value.toString(),
  };
  final uri = Uri.parse(serverHost + path);
  final request = http.Request(
    method,
    params.isEmpty ? uri : uri.replace(queryParameters: params),
  );
  if (method != 'GET') {
    request.headers['Content-Type'] = 'application/json; charset=utf-8';
  }
  if (tokens != null) request.headers['Authorization'] = tokens.accessToken;
  if (header != null) request.headers.addAll(header);
  if (method != 'GET') request.body = data == null ? '' : jsonEncode(data);
  final response = await _apiClient
      .send(request)
      .then(http.Response.fromStream);
  final body = utf8.decode(response.bodyBytes);
  dynamic decoded;
  try {
    decoded = body.isEmpty ? null : jsonDecode(body);
  } on FormatException {
    decoded = null;
  }
  if (response.statusCode < 200 || response.statusCode >= 300) {
    final (code, message) = _extractError(decoded, body, response.statusCode);
    throw FormatException(jsonEncode({'code': code, 'message': message}));
  }
  return decode(apiResponseData(decoded));
}

(int?, String) _extractError(dynamic decoded, String body, int statusCode) {
  if (decoded is Map<String, dynamic>) {
    final code = decoded['code'];
    final errMsg =
        decoded['message'] ??
        decoded['msg'] ??
        decoded['desc'] ??
        decoded['error'];
    if (errMsg != null && errMsg.toString().trim().isNotEmpty) {
      return (code is int ? code : null, errMsg.toString());
    }
  }
  final trimmed = body.trim();
  if (trimmed.isNotEmpty) {
    return (null, trimmed.length > 200 ? trimmed.substring(0, 200) : trimmed);
  }
  return (null, 'http $statusCode');
}
