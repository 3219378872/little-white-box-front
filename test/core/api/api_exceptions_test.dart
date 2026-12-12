import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:xiaobaihe_app/core/api/api_exceptions.dart';

void main() {
  group('ApiException', () {
    test('HTTP 401 提示重新登录，业务错误保留原文和业务码', () {
      expect(ApiException.http('http 401').message, '登录已失效，请重新登录');
      final business = ApiException.http('unavailable', code: 6);
      expect(business.message, 'unavailable');
      expect(business.code, 6);
      expect(ApiException.http('会话刷新失败，请重试').message, '会话刷新失败，请重试');
    });

    test('fromClientError: 已是 ApiException 时原样返回，超时单独提示', () {
      const original = ApiException('已有文案', code: 2001);
      expect(ApiException.fromClientError(original), same(original));
      expect(
        ApiException.fromClientError(TimeoutException('slow')).message,
        '请求超时，请重试',
      );
      expect(
        ApiException.fromClientError(const FormatException('missing list'))
            .message,
        '服务返回了无法识别的数据',
      );
    });

    test('isAuthError: code 1004/1005/1006 返回 true', () {
      expect(const ApiException('', code: 1004).isAuthError, isTrue);
      expect(const ApiException('', code: 1005).isAuthError, isTrue);
      expect(const ApiException('', code: 1006).isAuthError, isTrue);
    });

    test('isAuthError: 其他 code 返回 false', () {
      expect(const ApiException('', code: 1001).isAuthError, isFalse);
      expect(const ApiException('', code: 1003).isAuthError, isFalse);
      expect(const ApiException('').isAuthError, isFalse);
    });
  });

  group('friendlyErrorMessage', () {
    test('ApiException 直接返回 message', () {
      const e = ApiException('密码错误', code: 1003);
      expect(friendlyErrorMessage(e), '密码错误');
    });

    test('普通 Exception 去掉前缀', () {
      expect(friendlyErrorMessage(Exception('网络超时')), '网络超时');
    });

    test('非 Exception 对象返回 toString', () {
      expect(friendlyErrorMessage('some error'), 'some error');
    });

    test('漏到界面的解码错误按无法识别的数据提示', () {
      expect(
        friendlyErrorMessage(const FormatException('missing list')),
        '服务返回了无法识别的数据',
      );
      Object notAString = 1;
      try {
        notAString as String;
        fail('cast should throw');
      } on TypeError catch (error) {
        expect(friendlyErrorMessage(error), '服务返回了无法识别的数据');
      }
    });

    test('漏到界面的网络与超时异常复用 fromClientError 的分类', () {
      expect(
        friendlyErrorMessage(http.ClientException('Connection refused')),
        '网络连接失败，请检查网络后重试',
      );
      expect(friendlyErrorMessage(TimeoutException('slow')), '请求超时，请重试');
    });
  });
}
