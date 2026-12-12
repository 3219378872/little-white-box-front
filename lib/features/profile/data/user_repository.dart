import '../../../core/api/api_exceptions.dart';
import '../../../core/api/json_int64.dart';
import '../../../sdk/api/api.dart';
import '../../../sdk/api/gateway.dart' as gw;
import '../../../sdk/data/gateway.dart';

/// 用户帖子/收藏分页读取接口；分页 notifier 只依赖它，测试可替换分页行为。
abstract class UserPostsRepository {
  /// 读取用户发布的帖子，按游标分页；空游标表示第一页。
  Future<GetPostListResp> fetchUserPosts({
    required Object userId,
    required String cursor,
    required int pageSize,
    int sortBy = 1,
  });

  /// 读取用户收藏的帖子，按游标分页；空游标表示第一页。
  Future<GetPostListResp> fetchUserFavorites({
    required Object userId,
    required String cursor,
    required int pageSize,
  });
}

/// 用户资料、关注与个人页列表的 Gateway 封装。
class UserRepository implements UserPostsRepository {
  /// 读取用户资料（`GET /api/v1/user/{id}`），含当前账号对其的关注态。
  Future<GetUserResp> getUserProfile(Object userId) {
    return apiRequest('GET', '/api/v1/user/${jsonInt64Id(userId)}', (data) {
      // 关注态是关注按钮的依据，缺失时宁可报格式错误也不默认成「未关注」。
      if (data['isFollowing'] is! bool) {
        throw const ApiException('用户关注状态响应格式无效');
      }
      return GetUserResp.fromJson(data);
    });
  }

  /// 更新当前用户的昵称、头像与简介（`PUT /api/v1/user/profile`）。
  Future<void> updateUserProfile(UpdateProfileReq req) {
    return gw.updateProfile(req);
  }

  /// 关注用户（`POST /api/v1/user/follow`）。
  Future<void> followUser(Object targetUserId) {
    return gw.follow(FollowReq(targetUserId: targetUserId));
  }

  /// 取消关注（`DELETE /api/v1/user/follow`）。
  Future<void> unfollowUser(Object targetUserId) {
    return gw.unfollow(UnfollowReq(targetUserId: targetUserId));
  }

  @override
  Future<GetPostListResp> fetchUserPosts({
    required Object userId,
    required String cursor,
    required int pageSize,
    int sortBy = 1,
  }) {
    return gw.getUserPosts(
      jsonInt64Id(userId),
      pageSize: pageSize,
      sortBy: sortBy,
      cursor: cursor,
    );
  }

  @override
  Future<GetPostListResp> fetchUserFavorites({
    required Object userId,
    required String cursor,
    required int pageSize,
  }) {
    return gw.getUserFavorites(
      jsonInt64Id(userId),
      pageSize: pageSize,
      cursor: cursor,
    );
  }
}
