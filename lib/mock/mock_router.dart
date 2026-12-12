import 'dart:convert';

import 'package:characters/characters.dart';
import 'package:flutter/foundation.dart';

import '../core/api/json_int64.dart';
import 'mock_data.dart';

part 'mock_ads.dart';
part 'seeds/mock_ads_seed.dart';
part 'mock_assistant_research.dart';

part 'mock_state.dart';
part 'mock_auth.dart';
part 'mock_content.dart';
part 'mock_profile.dart';
part 'mock_discovery.dart';
part 'mock_messaging.dart';
part 'mock_assistant.dart';
part 'mock_capabilities.dart';
part 'mock_helpers.dart';

/// Mock 网关的一次响应，由 [MockHttpClient] 转成 `http.StreamedResponse`。
class MockRouterResponse {
  final String body;
  final int statusCode;
  final Map<String, String> headers;

  const MockRouterResponse({
    required this.body,
    required this.statusCode,
    required this.headers,
  });
}

// 处理函数抛出的业务错误，由 [dispatchResponse] 统一转成 `{code, message}` 错误响应。
class _MockBiz implements Exception {
  final int statusCode;
  final int code;
  final String message;

  const _MockBiz(this.statusCode, this.code, this.message);
}

// 从 Authorization 头解析出的身份；[state] 取 anonymous/invalid/expired/authenticated，
// 并像网关 OptionalAuth 一样回写到 `x-auth-state` 响应头。
class _Auth {
  final String state;
  final int userId;

  const _Auth(this.state, this.userId);

  bool get isAuthenticated => state == 'authenticated' && userId > 0;
}

/// Mock 网关总入口：首次调用时播种内存状态，解析鉴权与 JSON 请求体后按 `/api/v1`、
/// `/api/v2` 分派到各处理函数；业务错误与未预期异常都转成网关格式的错误响应。
///
/// multipart 请求体由 [MockHttpClient] 替换为 `<multipart-N-files>` 占位串，不做 JSON 解析。
MockRouterResponse dispatchResponse(
  String method,
  String path,
  String requestBody, {
  Map<String, String> headers = const {},
}) {
  _ensureState();
  final uri = Uri.parse('http://mock$path');
  final segments = uri.pathSegments;
  final auth = _parseAuth(headers);
  final isMultipart = requestBody.startsWith('<multipart-');
  try {
    final body = requestBody.isEmpty || isMultipart
        ? const <String, dynamic>{}
        : tryDecodeApiJson(requestBody);
    if (body is! Map<String, dynamic>) {
      throw const _MockBiz(400, 2, '参数错误');
    }
    final verb = method.toUpperCase();
    return switch (segments) {
      ['api', 'v1', ...] => _routeV1(
        verb,
        segments,
        uri.queryParameters,
        body,
        isMultipart,
        auth,
      ),
      ['api', 'v2', ...] => _routeV2(
        verb,
        segments,
        uri.queryParameters,
        body,
        auth,
        headers,
      ),
      _ => throw const _MockBiz(404, 4, '资源不存在'),
    };
  } on _MockBiz catch (error) {
    return _errorResponse(error.statusCode, error.code, error.message, auth);
  } catch (error, stackTrace) {
    // 与后端 errx.SystemError 一致只回「系统错误」；原始异常只打到开发日志。
    debugPrint('[Mock] unexpected error: $error\n$stackTrace');
    return _errorResponse(500, 3, '系统错误', auth);
  }
}

// v1 路由：认证、帖子/评论读取、用户资料、点赞收藏关注与图片上传。
// 先按完整路径精确匹配，再处理带路径 ID 的路由。
MockRouterResponse _routeV1(
  String method,
  List<String> segments,
  Map<String, String> query,
  Map<String, dynamic> body,
  bool isMultipart,
  _Auth auth,
) {
  final route = segments.join('/');

  switch (route) {
    case 'api/v1/health':
      _requireMethod(method, 'GET');
      return _jsonResponse({'status': 'ok'});
    case 'api/v1/health/ready':
      _requireMethod(method, 'GET');
      return _jsonResponse({
        'status': 'ready',
        'dependencies': {'mock': 'ok'},
      });
    case 'api/v1/auth/login':
      _requireMethod(method, 'POST');
      return _jsonResponse(_login(body));
    case 'api/v1/auth/register':
      _requireMethod(method, 'POST');
      return _jsonResponse(_register(body));
    case 'api/v1/auth/refresh':
      _requireMethod(method, 'POST');
      return _jsonResponse(_refreshTokens(body));
    case 'api/v1/auth/verify-code':
      _requireMethod(method, 'POST');
      return _sendVerifyCode(body);
    case 'api/v1/posts':
      _requireMethod(method, 'GET');
      return _withAuthState(auth, _jsonResponse(_postList(query, auth)));
    case 'api/v1/user/profile':
      _requireMethod(method, 'PUT', auth: auth);
      return _updateProfile(auth.userId, body);
    case 'api/v1/user/follow':
      final enabled = _toggle(method, auth);
      return _follow(auth.userId, body, follow: enabled);
    case 'api/v1/comment':
      _requireMethod(method, 'POST', auth: auth);
      return _jsonResponse(_createComment(auth.userId, body));
    case 'api/v1/like':
      final enabled = _toggle(method, auth);
      return _like(auth.userId, body, like: enabled);
    case 'api/v1/favorite':
      final enabled = _toggle(method, auth);
      return _favorite(auth.userId, body, favorite: enabled);
    case 'api/v1/media/image':
      _requireMethod(method, 'POST', auth: auth);
      if (!isMultipart) throw const _MockBiz(400, 2, '参数错误');
      return _jsonResponse(_uploadImage());
  }

  // 用户帖子与收藏不带 OptionalAuth，读取时忽略浏览者身份。
  const anonymous = _Auth('anonymous', 0);
  switch (segments) {
    case [_, _, 'post', final id]:
      _requireMethod(method, 'GET');
      return _withAuthState(auth, _jsonResponse(_getPost(_pathId(id), auth)));
    case [_, _, 'comments', final id]:
      _requireMethod(method, 'GET');
      return _withAuthState(
        auth,
        _jsonResponse(_commentList(_pathId(id), query)),
      );
    case [_, _, 'comments', final id, 'replies']:
      _requireMethod(method, 'GET');
      return _withAuthState(
        auth,
        _jsonResponse(_commentReplies(_pathId(id), query)),
      );
    case [_, _, 'comment', final id]:
      _requireMethod(method, 'DELETE', auth: auth);
      return _deleteComment(auth.userId, _pathId(id));
    case [_, _, 'user', final id]:
      _requireMethod(method, 'GET');
      return _withAuthState(auth, _jsonResponse(_getUser(_pathId(id), auth)));
    case [_, _, 'users', final id, final resource]:
      _requireMethod(method, 'GET');
      final userId = _pathId(id);
      if (resource == 'posts') {
        return _jsonResponse(_userPosts(userId, query, anonymous));
      }
      if (resource == 'favorites') {
        return _jsonResponse(_userFavorites(userId, query, anonymous));
      }
  }
  throw const _MockBiz(404, 4, '资源不存在');
}

// 关系变更接口先检查身份，再由 HTTP 动词选择建立或取消。
bool _toggle(String method, _Auth auth) {
  _requireAuth(auth);
  return switch (method) {
    'POST' => true,
    'DELETE' => false,
    _ => throw const _MockBiz(405, 1, '未知错误'),
  };
}

// v2 路由：Feed、行为上报、搜索、Agent、个性化、发帖与私信，
// 精确路径之后依次尝试广告、审核子路由，最后匹配带路径 ID 的路由。
MockRouterResponse _routeV2(
  String method,
  List<String> segments,
  Map<String, String> query,
  Map<String, dynamic> body,
  _Auth auth,
  Map<String, String> headers,
) {
  final route = segments.join('/');

  switch (route) {
    case 'api/v2/feed/recommend':
      _requireMethod(method, 'GET');
      return _withAuthState(auth, _recommendFeed(query, auth));
    case 'api/v2/feed/follow':
      _requireMethod(method, 'GET', auth: auth);
      return _followFeed(query, auth);
    case 'api/v2/behavior/events':
      _requireMethod(method, 'POST');
      return _withAuthState(auth, _behaviorEvents(body, auth));
    case 'api/v2/search':
      _requireMethod(method, 'GET');
      return _search(query, includePosts: true);
    case 'api/v2/search/users':
      _requireMethod(method, 'GET');
      return _search(query, usersOnly: true);
    case 'api/v2/search/tags':
      _requireMethod(method, 'GET');
      return _searchTags(query);
    case 'api/v2/assistant/consent':
      _requireAuth(auth);
      if (method == 'GET') {
        return _jsonResponse(_consentOf(auth.userId));
      }
      _requireMethod(method, 'POST');
      final granted = body['granted'] == true;
      _agentConsent[auth.userId] = {
        'granted': granted,
        'grantedAt': granted ? DateTime.now().millisecondsSinceEpoch : 0,
        'revokedAt': granted ? 0 : DateTime.now().millisecondsSinceEpoch,
        'consentVersion': granted ? 3 : 0,
        'currentVersion': 3,
      };
      return _jsonResponse(const {});
    case 'api/v2/assistant/thread':
      _requireMethod(method, 'GET', auth: auth);
      return _jsonResponse({'thread': _threadOf(auth.userId)});
    case 'api/v2/assistant/thread/read':
      _requireMethod(method, 'POST', auth: auth);
      return _jsonResponse(_markAssistantRead(auth.userId));
    case 'api/v2/assistant/messages':
      _requireAuth(auth);
      if (method == 'GET') {
        return _jsonResponse(_listAssistantMessages(auth.userId, query));
      }
      _requireMethod(method, 'POST');
      return _jsonResponse(_postAssistantMessage(auth.userId, body));
    case 'api/v2/assistant/history':
      _requireMethod(method, 'DELETE', auth: auth);
      _deleteAssistantHistory(auth.userId);
      return _jsonResponse(const {});
    case 'api/v2/assistant/memory':
      _requireAuth(auth);
      if (method == 'GET') {
        return _jsonResponse(_listMemory(auth.userId, query['target']));
      }
      _requireMethod(method, 'POST');
      return _jsonResponse(_addMemory(auth.userId, body));
    case 'api/v2/assistant/memory/batch':
      _requireMethod(method, 'POST', auth: auth);
      return _jsonResponse(_batchMemory(auth.userId, body));
    case 'api/v2/assistant/recommend/feedback':
      _requireMethod(method, 'POST', auth: auth);
      final postId = body['postId'];
      final reason = body['reason']?.toString().trim() ?? '';
      if (!_isPositiveId(postId) || reason.isEmpty) {
        throw const _MockBiz(400, 2, '参数错误');
      }
      return _jsonResponse(const {});
    case 'api/v2/me/personalization':
      _requireAuth(auth);
      if (method == 'GET') {
        final enabled = _personalizationEnabled[auth.userId] ?? true;
        return _jsonResponse({
          'enabled': enabled,
          'optedOutAt': enabled
              ? 0
              : DateTime.now().millisecondsSinceEpoch ~/ 1000,
        });
      }
      if (method == 'PUT') {
        _personalizationEnabled[auth.userId] = body['enabled'] == true;
        return _jsonResponse(const {});
      }
      throw const _MockBiz(405, 1, '未知错误');
    case 'api/v2/post':
      _requireMethod(method, 'POST', auth: auth);
      return _jsonResponse(_createPost(auth.userId, body));
    case 'api/v2/messages':
      _requireMethod(method, 'POST', auth: auth);
      return _jsonResponse(_sendMessage(auth.userId, body));
    case 'api/v2/messages/conversations':
      _requireMethod(method, 'GET', auth: auth);
      return _jsonResponse(_conversationList(query));
    case 'api/v2/messages/unread':
      _requireMethod(method, 'GET', auth: auth);
      return _jsonResponse(_unreadSummary());
  }

  switch (segments) {
    case [_, _, 'ads', ...final rest]:
      return _routeAds(method, rest, body, auth);
    case [_, _, 'review', ...final rest]:
      return _routeReview(method, rest, body, auth);
    case [_, _, 'post', final id]:
      _requireAuth(auth);
      final postId = _pathId(id);
      if (method == 'PUT') {
        return _jsonResponse(_updatePost(auth.userId, postId, body));
      }
      _requireMethod(method, 'DELETE');
      _deletePost(auth.userId, postId, body);
      return _jsonResponse(const {});

    case [_, _, 'messages', 'conversations', final id, ...final tail]:
      _requireAuth(auth);
      final conversationId = _pathId(id);
      if (tail.isEmpty && method == 'GET') {
        return _jsonResponse(_conversationMessages(conversationId, query));
      }
      if (tail.length == 1 && tail.first == 'read' && method == 'POST') {
        return _markRead(conversationId);
      }

    case [_, _, 'assistant', 'runs', final id, final action]:
      _requireAuth(auth);
      final runId = _pathId(id);
      switch ((method, action)) {
        case ('GET', 'events'):
          return _streamAssistantRunEvents(auth.userId, runId, query, headers);
        case ('POST', 'cancel'):
          _cancelAssistantRun(auth.userId, runId);
          return _jsonResponse(const {});
        case ('POST', 'confirm'):
          _confirmAssistantRun(auth.userId, runId, body);
          return _jsonResponse(const {});
        case ('POST', 'answers'):
          return _jsonResponse(
            _answerResearchQuestions(auth.userId, runId, body),
          );
        default:
          throw const _MockBiz(405, 1, '未知错误');
      }

    case [_, _, 'assistant', 'memory', 'changes', final id, 'undo']
        when method == 'POST':
      _requireAuth(auth);
      return _jsonResponse({'entry': _undoMemory(auth.userId, _pathId(id))});

    case [_, _, 'assistant', 'memory', final rawId]:
      _requireAuth(auth);
      final id = _pathId(rawId);
      if (method == 'PATCH') {
        return _jsonResponse(_editMemory(auth.userId, id, body, remove: false));
      }
      _requireMethod(method, 'DELETE');
      return _jsonResponse(
        _editMemory(
          auth.userId,
          id,
          body,
          remove: true,
          version: int.tryParse(query['version'] ?? ''),
        ),
      );
  }
  throw const _MockBiz(404, 4, '资源不存在');
}

// 为可选鉴权的公开接口附上 `x-auth-state`，与网关 OptionalAuth 的行为一致。
MockRouterResponse _withAuthState(_Auth auth, MockRouterResponse response) {
  return MockRouterResponse(
    body: response.body,
    statusCode: response.statusCode,
    headers: {...response.headers, 'x-auth-state': auth.state},
  );
}

// 网关格式的错误响应；同时带上鉴权状态，便于测试区分匿名与令牌失效。
MockRouterResponse _errorResponse(
  int statusCode,
  int code,
  String message,
  _Auth auth,
) {
  return MockRouterResponse(
    body: jsonEncode({'code': code, 'message': message}),
    statusCode: statusCode,
    headers: {
      'content-type': 'application/json; charset=utf-8',
      if (auth.state.isNotEmpty) 'x-auth-state': auth.state,
    },
  );
}

// 成功响应直接返回业务载荷，不套 `{code, data}` 信封。
MockRouterResponse _jsonResponse(
  Map<String, dynamic> payload, {
  int statusCode = 200,
}) {
  return MockRouterResponse(
    body: jsonEncode(payload),
    statusCode: statusCode,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );
}
