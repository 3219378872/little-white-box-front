/// 客户端会区分处理的网关错误码，与后端 pkg/errx/codes.go 对齐。
abstract final class ErrorCodes {
  static const int paramError = 2;

  static const int tokenExpired = 1004;
  static const int tokenInvalid = 1005;
  static const int loginRequired = 1006;
  static const int permissionDenied = 1007;

  static const int contentVersionConflict = 2007;
  static const int idempotencyConflict = 2008;

  static const int agentNotAuthorized = 6001;

  static const int reviewLeaseLost = 7001;
  static const int reviewTaskSuperseded = 7002;
  static const int reviewRoleRequired = 7003;
  static const int reviewTaskDecided = 7004;
  static const int advertiserRequired = 7101;
  static const int advertiserExists = 7102;
  static const int adQualificationRequired = 7103;
  static const int adLandingInvalid = 7104;
  static const int adIndustryUnsupported = 7105;
  static const int adAppealNotAllowed = 7106;
  static const int adMediaInvalid = 7107;

  /// 需要刷新令牌或重新登录的认证类错误码。
  static bool isAuthError(int? code) =>
      code == tokenExpired || code == tokenInvalid || code == loginRequired;
}
