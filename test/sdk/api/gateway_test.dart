import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xiaobaihe_app/core/api/api_exceptions.dart';
import 'package:xiaobaihe_app/sdk/api/api.dart';
import 'package:xiaobaihe_app/sdk/api/gateway.dart' as gateway;

import '../../helpers/gateway_fake.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => setApiClient(http.Client()));

  test('路径和游标各自编码一次，保留空字符串并省略未提供的查询参数', () async {
    final client = ScriptedGatewayClient.always({'nextCursor': 'next'});
    setApiClient(client);
    const id = 'ab/c?d#e%';
    const cursor = '新 +/&=?#';
    final page = await gateway.getUserPosts(id, cursor: cursor, pageSize: 12);
    expect(page.nextCursor, 'next');
    expect(client.requests.single.url.pathSegments, [
      'api',
      'v1',
      'users',
      id,
      'posts',
    ]);
    expect(client.requests.single.url.queryParameters, {
      'cursor': cursor,
      'pageSize': '12',
    });
    await gateway.getUserFavorites(id, cursor: '');
    expect(client.requests.last.url.queryParameters, {'cursor': ''});
    expect(
      Uri.parse(gateway.assistantRunEventsPath(id)).pathSegments.sublist(4),
      [id, 'events'],
    );
    expect(Uri.parse(gateway.uploadAdAssetPath(id)).pathSegments.last, id);
  });

  test('无请求体的删除操作只通过路径和查询传参，保留 64 位返回值', () async {
    final client = ScriptedGatewayClient(
      (_) async => http.Response(
        '{"code":0,"data":{"changeId":9223372036854775806}}',
        200,
      ),
    );
    setApiClient(client);
    const id = '9223372036854775805';
    final result = await gateway.removeAssistantMemory(
      id,
      version: 2,
      requestId: 'a/b',
    );
    final request = client.requests.single as http.Request;
    expect(request.method, 'DELETE');
    expect(request.url.path, '/api/v2/assistant/memory/$id');
    expect(request.url.queryParameters, {'version': '2', 'requestId': 'a/b'});
    expect(jsonDecode(request.body), isEmpty);
    expect(result.changeId, '9223372036854775806');
  });

  test('网关成功状态下的业务失败保留错误码和提示', () async {
    setApiClient(
      ScriptedGatewayClient(
        (_) async => jsonResponse({'code': 1003, 'message': '密码错误'}),
      ),
    );
    await expectLater(
      gateway.markAssistantThreadRead(),
      throwsA(
        isA<ApiException>()
            .having((e) => e.code, 'code', 1003)
            .having((e) => e.message, 'message', '密码错误'),
      ),
    );
  });
}
