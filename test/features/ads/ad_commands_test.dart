import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xiaobaihe_app/core/analytics/client_identity_store.dart';
import 'package:xiaobaihe_app/core/api/api_exceptions.dart';
import 'package:xiaobaihe_app/core/state/app_provider_scope.dart';
import 'package:xiaobaihe_app/features/ads/application/ad_commands.dart';
import 'package:xiaobaihe_app/features/ads/application/ads_dependencies.dart';
import 'package:xiaobaihe_app/features/ads/application/ads_providers.dart';
import 'package:xiaobaihe_app/features/ads/data/ads_repository.dart';
import 'package:xiaobaihe_app/features/ads/presentation/ad_labels.dart';
import 'package:xiaobaihe_app/sdk/data/gateway.dart';

import '../../helpers/memory_xfile.dart';

// 按脚本依次抛出给定错误（null 表示成功），记录每次写请求携带的幂等键。
class _ScriptedAdsRepository extends AdsRepository {
  final List<ApiException?> outcomes;
  final List<String> keys = [];

  _ScriptedAdsRepository(this.outcomes)
    : super(identityStore: ClientIdentityStore());

  Future<void> _next(String key) async {
    keys.add(key);
    final outcome = outcomes.removeAt(0);
    if (outcome != null) throw outcome;
  }

  @override
  Future<AdvertiserItem> applyAdvertiser(ApplyAdvertiserReq req) async {
    await _next(req.idempotencyKey);
    return AdvertiserItem.fromJson({'name': req.name});
  }

  @override
  Future<AdItem> appealAd(Object adId, String idempotencyKey) async {
    await _next(idempotencyKey);
    return AdItem.fromJson({'adId': adId});
  }

  @override
  Future<AdAssetResp> uploadAsset({
    required AdAssetKind kind,
    required AdAssetFile file,
    required String idempotencyKey,
    bool Function()? isCurrent,
  }) async {
    await _next(idempotencyKey);
    return AdAssetResp.fromJson({'assetId': keys.length});
  }

  @override
  Future<AdvertiserItem> addQualification(AddQualificationReq req) async {
    await _next(req.idempotencyKey);
    return AdvertiserItem.fromJson({'name': '主体甲'});
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  ProviderContainer containerWith(AdsRepository repository) {
    final container = createAppProviderContainer(
      overrides: [adsRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);
    return container;
  }

  test(
    'advertiser retries reuse the key until input or verdict changes',
    () async {
      final repository = _ScriptedAdsRepository([
        const ApiException('offline'),
        const ApiException('version', code: 2007),
        null,
        null,
      ]);
      final container = containerWith(repository);
      final subscription = container.listen(
        advertiserCommandsProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);
      final commands = subscription.read();

      Future<void> apply(String name) =>
          commands.apply(name: name, markets: {'US'}, current: null);

      // 网络失败 → 同键重试；业务错误码 → 作废；成功后同输入也换新键。
      await expectLater(apply('主体甲'), throwsA(isA<ApiException>()));
      await expectLater(apply('主体甲'), throwsA(isA<ApiException>()));
      await apply('主体甲');
      await apply('主体甲');

      expect(repository.keys[0], repository.keys[1]);
      expect(repository.keys[2], isNot(repository.keys[1]));
      expect(repository.keys[3], isNot(repository.keys[2]));
    },
  );

  test('advertiser validation fails before any request', () async {
    final repository = _ScriptedAdsRepository([]);
    final container = containerWith(repository);
    final commands = container.read(advertiserCommandsProvider);

    await expectLater(
      commands.apply(name: '甲', markets: {'US'}, current: null),
      throwsA(isA<AdFormInvalidException>()),
    );
    await expectLater(
      commands.apply(name: '主体甲', markets: {}, current: null),
      throwsA(isA<AdFormInvalidException>()),
    );
    expect(repository.keys, isEmpty);
  });

  test('qualification accepts today and rejects yesterday', () async {
    final repository = _ScriptedAdsRepository([null]);
    final container = containerWith(repository);
    final commands = container.read(advertiserCommandsProvider);
    final advertiser = AdvertiserItem.fromJson({'name': '主体甲', 'revision': 1});
    final document = AdAssetResp.fromJson({'assetId': 9});
    // 有效期取所选日期的 UTC 当日结束，选今天仍晚于当前时刻，可以提交。
    final now = DateTime.utc(2026, 10, 1, 12);

    Future<void> submit(String validUntil) => commands.addQualification(
      advertiser: advertiser,
      market: 'US',
      industry: 'FINANCIAL',
      document: document,
      validUntil: validUntil,
      now: now,
    );

    await expectLater(
      submit('2026-09-30'),
      throwsA(
        isA<AdFormInvalidException>().having(
          (error) => error.message,
          'message',
          '有效期不能早于今天，格式 YYYY-MM-DD',
        ),
      ),
    );
    expect(repository.keys, isEmpty);
    await submit('2026-10-01');
    expect(repository.keys, hasLength(1));
  });

  test(
    'rejects empty, oversized and changed files before sending private assets',
    () async {
      final repository = _ScriptedAdsRepository([]);
      final commands = containerWith(repository)
          .read(advertiserCommandsProvider);
      for (final file in [
        MemoryXFile([], name: 'empty'),
        MemoryXFile([1], name: 'big', reportedLength: maxAdAssetBytes + 1),
        MemoryXFile([1], name: 'changed', reportedLength: 2),
      ]) {
        await expectLater(
          commands.document.upload(file, isCurrent: () => true),
          throwsA(
            isA<ApiException>().having(
              (error) => error.message,
              'message',
              file.name == 'changed' ? '文件大小已变化，请重新选择' : '文件须为 1 字节至 2 MiB',
            ),
          ),
        );
      }
      expect(repository.keys, isEmpty);
    },
  );

  // 每次选择都得到新的 XFile 实例，模拟用户重新选中同一份或另一份文件。
  XFile picked(List<int> bytes, {String name = 'license.pdf'}) =>
      XFile.fromData(Uint8List.fromList(bytes), name: name);

  for (final kind in AdAssetKind.values) {
    test(
      '$kind reuses a failed upload key only for the same content and filename',
      () async {
        final repository = _ScriptedAdsRepository([
          const ApiException('offline'),
          null,
          null,
          null,
          null,
        ]);
        final container = containerWith(repository);
        final subscription = container.listen(
          kind == AdAssetKind.document
              ? advertiserCommandsProvider.select((value) => value.document)
              : adEditorCommandsProvider(null)
                    .select((value) => value.creative),
          (_, _) {},
        );
        addTearDown(subscription.close);
        Future<AdAssetResp> upload(XFile file) =>
            subscription.read().upload(file, isCurrent: () => true);

        await expectLater(
          upload(picked([1, 2, 3])),
          throwsA(isA<ApiException>()),
        );
        await upload(picked([1, 2, 3]));
        await upload(picked([1, 2, 3]));
        await upload(picked([1, 2, 4]));
        await upload(picked([1, 2, 4], name: 'another.png'));
        final keys = repository.keys;
        expect(keys, hasLength(5));
        expect(keys[1], keys[0]);
        expect(keys.skip(1).toSet(), hasLength(4));
      },
    );
  }

  test('appeal reuses the key only across network failures', () async {
    final repository = _ScriptedAdsRepository([
      const ApiException('offline'),
      null,
      null,
    ]);
    final container = containerWith(repository);
    final subscription = container.listen(
      adAppealCommandsProvider('7'),
      (_, _) {},
    );
    addTearDown(subscription.close);
    final commands = subscription.read();

    await expectLater(commands.appeal(), throwsA(isA<ApiException>()));
    await commands.appeal();
    await commands.appeal();

    expect(repository.keys[0], repository.keys[1]);
    expect(repository.keys[2], isNot(repository.keys[1]));
  });

  test('policy catalog falls back to local labels and lists', () {
    expect(resolveAdPolicyCatalog(null), same(fallbackAdPolicyCatalog));

    final remote = AdPolicyCatalog(
      policyVersion: 'v2',
      codes: [AdPolicyCodeItem(code: 'CONTENT.IP', title: '侵权', category: '')],
      markets: const [],
      industries: const ['GENERAL'],
      demo: false,
    );
    final resolved = resolveAdPolicyCatalog(remote);
    expect(resolved.markets, fallbackAdPolicyCatalog.markets);
    expect(resolved.industries, ['GENERAL']);
    expect(resolved.titleOf('CONTENT.IP'), '侵权');
    expect(resolved.titleOf('LANDING.URL'), '落地页地址不合规');
    expect(resolved.titleOf('X.Y'), 'X.Y');
  });
}
