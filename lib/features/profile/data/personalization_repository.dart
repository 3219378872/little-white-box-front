import '../../../sdk/api/gateway.dart' as gw;
import '../../../sdk/data/gateway.dart';

/// 个性化推荐偏好的 Gateway 封装（`/api/v2/me/personalization`）。
class PersonalizationRepository {
  /// 读取当前账号的个性化推荐开关（GET）。
  Future<GetPersonalizationPreferenceResp> getPreference() {
    return gw.getPersonalizationPreference();
  }

  /// 写入个性化推荐开关（PUT）。
  Future<void> setPreference({required bool enabled}) {
    return gw.setPersonalizationPreference(
      SetPersonalizationPreferenceReq(enabled: enabled),
    );
  }
}
