import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/api/error_codes.dart';
import '../../core/api/api_exceptions.dart';
import '../../core/api/json_int64.dart';
import '../../core/auth/session_tokens.dart';
import '../vars/kv.dart';
import '../vars/vars.dart';

http.Client _apiClient = http.Client();

const String _refreshPath = '/api/v1/auth/refresh';
const apiRequestTimeout = Duration(seconds: 15);

/// 传输层仅携带发生失败时的会话快照通知宿主。宿主必须按 revision
/// 条件更新内存态，不能让迟到的旧请求清除后来登录的账号。
Future<void> Function(SessionTokenSnapshot expired)? onSessionInvalid;

enum SessionRefreshResult { refreshed, unavailable, rejected, stale }

final Map<(int, String), Future<SessionRefreshResult>> _pendingRefreshes = {};

/// Overrides the shared client, primarily for local mock mode and tests.
void setApiClient(http.Client client) {
  _apiClient.close();
  _apiClient = client;
}

http.Client get apiClient => _apiClient;

/// Supports the gateway envelope used by both the real API and Mock router.
Map<String, dynamic> apiResponseData(dynamic decoded) {
  if (decoded is! Map<String, dynamic>) {
    throw const ApiException('响应格式无效');
  }
  int? code;
  if (decoded.containsKey('code')) {
    final raw = decoded['code'];
    code = raw is int ? raw : int.tryParse('$raw');
    if (code == null) throw const ApiException('响应业务码无效');
    if (code != 0) {
      throw ApiException(
        (decoded['message'] ?? decoded['msg'] ?? '请求失败').toString(),
        code: code,
      );
    }
  }
  if (!decoded.containsKey('data')) return decoded;
  final nested = decoded['data'];
  if (nested is Map<String, dynamic>) return nested;
  // Explicit success envelopes may use null for a void response.
  if (nested == null && code == 0) return <String, dynamic>{};
  throw const ApiException('响应数据格式无效');
}

/// Refresh single-flight is scoped to one session revision and refresh token.
/// A different login never joins or waits for an older account's refresh.
Future<SessionRefreshResult> refreshSessionTokensFor(
  SessionTokenSnapshot expected,
) async {
  final refreshToken = expected.tokens.refreshToken.trim();
  if (refreshToken.isEmpty) return SessionRefreshResult.unavailable;
  final current = await getTokenSnapshot();
  if (current == null || !current.hasSameSession(expected)) {
    return SessionRefreshResult.stale;
  }
  // A concurrent request may have already rotated this session before its
  // sibling's 401 arrives. Use the current credentials for that one retry
  // without rotating again or confusing rotation with a different login.
  if (!current.hasSameRefreshCredential(expected)) {
    return SessionRefreshResult.refreshed;
  }
  final key = (expected.revision, refreshToken);
  return _pendingRefreshes.putIfAbsent(
    key,
    () => _doRefreshTokens(expected).whenComplete(() {
      _pendingRefreshes.remove(key);
    }),
  );
}

Future<SessionRefreshResult> _doRefreshTokens(
  SessionTokenSnapshot expected,
) async {
  final refreshToken = expected.tokens.refreshToken.trim();
  try {
    final rp = await _apiClient
        .post(
          apiUri(_refreshPath),
          headers: {'Content-Type': 'application/json; charset=utf-8'},
          body: encodeApiJson({'refreshToken': refreshToken}),
        )
        .timeout(apiRequestTimeout);
    final body = utf8.decode(rp.bodyBytes);
    final decoded = tryDecodeApiJson(body);
    if (rp.statusCode < 200 || rp.statusCode >= 300) {
      if (_isAuthFailure(rp.statusCode, decoded)) {
        final removed = await removeTokensIfRefreshCredentialMatches(expected);
        if (removed) await onSessionInvalid?.call(expected);
        return removed
            ? SessionRefreshResult.rejected
            : SessionRefreshResult.stale;
      }
      return SessionRefreshResult.unavailable;
    }
    final data = apiResponseData(decoded);
    final accessToken = data['token']?.toString() ?? '';
    final nextRefreshToken = data['refreshToken']?.toString() ?? '';
    if (accessToken.isEmpty || nextRefreshToken.isEmpty) {
      return SessionRefreshResult.unavailable;
    }
    final replaced = await replaceTokensIfRefreshCredentialMatches(
      expected,
      buildStoredTokens(
        accessToken: accessToken,
        refreshToken: nextRefreshToken,
      ),
    );
    return replaced == null
        ? SessionRefreshResult.stale
        : SessionRefreshResult.refreshed;
  } catch (_) {
    // 网络/解码失败不代表会话被拒，保留令牌让下一次请求再试。
    return SessionRefreshResult.unavailable;
  }
}

Future<bool> invalidateSessionIfCredentialsMatch(
  SessionTokenSnapshot expected,
) async {
  final removed = await removeTokensIfCredentialsMatch(expected);
  if (removed) await onSessionInvalid?.call(expected);
  return removed;
}

bool _isAuthFailure(int statusCode, dynamic decoded) {
  if (decoded is Map<String, dynamic>) {
    final code = decoded['code'];
    final parsed = code is int ? code : int.tryParse('$code');
    // 带业务码的错误（如密码错误 1003）不触发刷新，只认认证类码。
    return parsed == null ? statusCode == 401 : ErrorCodes.isAuthError(parsed);
  }
  return statusCode == 401;
}

/// Each transport decides which responses signal authentication failure.
/// Only the first attempt may retry, and only for the original credentials.
Future<bool> retryAfterAuthFailure(
  SessionTokenSnapshot session, {
  required bool canRetry,
}) async {
  if (!canRetry || session.tokens.refreshToken.trim().isEmpty) {
    await invalidateSessionIfCredentialsMatch(session);
    return false;
  }
  return switch (await refreshSessionTokensFor(session)) {
    SessionRefreshResult.refreshed => true,
    SessionRefreshResult.rejected => false,
    SessionRefreshResult.unavailable => throw const ApiException('会话刷新失败，请重试'),
    SessionRefreshResult.stale => throw const ApiException('请求会话已变化，请重试'),
  };
}

/// JSON requests return the decoded value or throw a user-facing ApiException.
/// The current access token always takes precedence over a caller's header.
Future<T> apiRequest<T>(
  String method,
  String path,
  T Function(Map<String, dynamic>) decode, {
  Object? data,
  Map<String, Object?> query = const {},
  Map<String, String>? header,
  int? expectedSessionRevision,
}) async {
  try {
    final initial = await getTokenSessionContext();
    final revision = expectedSessionRevision ?? initial.revision;
    final params = <String, String>{
      for (final e in query.entries)
        if (e.value != null) e.key: e.value.toString(),
    };
    final uri = params.isEmpty
        ? apiUri(path)
        : apiUri(path).replace(queryParameters: params);
    for (var attempt = 1; ; attempt++) {
      final context = attempt == 1 ? initial : await getTokenSessionContext();
      if (context.revision != revision) {
        throw const ApiException('请求会话已变化，请重试');
      }
      final session = context.snapshot;
      final request = http.Request(method, uri);
      if (method != 'GET') {
        request.headers['Content-Type'] = 'application/json; charset=utf-8';
      }
      if (header != null) request.headers.addAll(header);
      if (session != null) {
        request.headers['Authorization'] = bearerAuthorization(
          session.tokens.accessToken,
        );
      }
      if (method != 'GET') request.body = encodeApiJson(data);
      final response = await _apiClient
          .send(request)
          .then(http.Response.fromStream)
          .timeout(apiRequestTimeout);
      final body = utf8.decode(response.bodyBytes);
      final decoded = tryDecodeApiJson(body);
      final status = response.statusCode;
      if (session != null && _isAuthFailure(status, decoded)) {
        if (await retryAfterAuthFailure(
          session,
          canRetry: attempt == 1 && path != _refreshPath,
        )) {
          continue;
        }
      }
      if (status < 200 || status >= 300) {
        final (code, message) = _extractError(decoded, body, status);
        throw ApiException.http(message, code: code);
      }
      return decode(apiResponseData(decoded));
    }
  } on ApiException {
    rethrow;
  } catch (e) {
    throw ApiException.fromClientError(e);
  }
}

String bearerAuthorization(String token) {
  final trimmed = token.trim();
  if (trimmed.isEmpty) return trimmed;
  return trimmed.toLowerCase().startsWith('bearer ')
      ? trimmed
      : 'Bearer $trimmed';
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
