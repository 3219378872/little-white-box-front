import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xiaobaihe_app/core/api/api_exceptions.dart';
import 'package:xiaobaihe_app/core/auth/session_tokens.dart';
import 'package:xiaobaihe_app/sdk/api/api.dart';
import 'package:xiaobaihe_app/sdk/vars/kv.dart';

import '../../helpers/gateway_fake.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    onSessionInvalid = null;
  });
  tearDown(() => setApiClient(http.Client()));

  for (final method in ['GET', 'POST', 'PUT', 'PATCH', 'DELETE']) {
    testWidgets('$method has a deadline and ignores late success', (
      tester,
    ) async {
      final response = Completer<http.Response>();
      setApiClient(ScriptedGatewayClient((_) => response.future));
      var decodes = 0;
      final pending = expectLater(
        apiRequest(method, '/slow', (data) {
          decodes++;
          return data;
        }, data: const {}),
        throwsA(_timeout),
      );
      await tester.pump();
      await tester.pump(apiRequestTimeout);
      await pending;
      response.complete(jsonResponse(okEnvelope({'late': true})));
      await tester.pump();
      expect(decodes, 0);
    });
  }

  testWidgets('deadline includes a stalled response body', (tester) async {
    final body = StreamController<List<int>>();
    setApiClient(_StreamingClient(body.stream));
    final pending = expectLater(
      apiRequest('GET', '/slow-body', (data) => data),
      throwsA(_timeout),
    );
    await tester.pump();
    await tester.pump(apiRequestTimeout);
    await pending;
    body.add([123, 125]);
    await body.close();
    await tester.pump();
  });

  testWidgets(
    'refresh timeout releases all waiters, retains tokens and permits another refresh',
    (tester) async {
      await setTokens(
        buildStoredTokens(
          accessToken: 'old-access',
          refreshToken: 'old-refresh',
        ),
      );
      final snapshot = (await getTokenSnapshot())!;
      final old = Completer<http.Response>();
      var refreshes = 0;
      var invalidations = 0;
      onSessionInvalid = (_) async => invalidations++;
      final client = ScriptedGatewayClient((request) async {
        refreshes++;
        if (refreshes == 1) return old.future;
        return jsonResponse(
          okEnvelope({'token': 'new-access', 'refreshToken': 'new-refresh'}),
        );
      });
      setApiClient(client);
      expect(snapshot.tokens.refreshToken, 'old-refresh');
      final first = refreshSessionTokensFor(snapshot);
      final second = refreshSessionTokensFor(snapshot);
      await tester.pump();
      expect(
        refreshes,
        1,
        reason: 'Requests: ${client.requests.map((r) => r.url)}',
      );
      expect(client.requests.single.url.path, '/api/v1/auth/refresh');
      await tester.pump(apiRequestTimeout);
      expect(await first, SessionRefreshResult.unavailable);
      expect(await second, SessionRefreshResult.unavailable);
      expect((await getTokens())!.refreshToken, 'old-refresh');
      expect(invalidations, 0);
      final retry = refreshSessionTokensFor(snapshot);
      await tester.pump();
      expect(await retry, SessionRefreshResult.refreshed);
      expect(refreshes, 2);
      old.complete(
        jsonResponse(
          okEnvelope({'token': 'late-access', 'refreshToken': 'late-refresh'}),
        ),
      );
      await tester.pump();
      expect((await getTokens())!.accessToken, 'new-access');
      expect((await getTokens())!.refreshToken, 'new-refresh');
      onSessionInvalid = null;
    },
  );
}

final _timeout = isA<ApiException>().having(
  (e) => e.message,
  'message',
  '请求超时，请重试',
);

class _StreamingClient extends http.BaseClient {
  final Stream<List<int>> body;
  _StreamingClient(this.body);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async =>
      http.StreamedResponse(body, 200);
}
