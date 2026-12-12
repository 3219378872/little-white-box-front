import '../../../sdk/api/gateway.dart' as gw;
import '../../../sdk/data/gateway.dart';

/// 点赞与收藏写接口仓储：点赞走 `/api/v1/like`（POST 点赞、DELETE 取消），
/// 收藏走 `/api/v1/favorite`（同上），失败统一转为 `ApiException`。
class InteractionRepository {
  /// 点赞目标；[targetType] 1 为帖子。
  Future<void> likeTarget(Object targetId, int targetType) {
    return gw.like(LikeReq(targetId: targetId, targetType: targetType));
  }

  /// 取消点赞。
  Future<void> unlikeTarget(Object targetId, int targetType) {
    return gw.unlike(UnlikeReq(targetId: targetId, targetType: targetType));
  }

  /// 收藏帖子。
  Future<void> favoritePost(Object postId) {
    return gw.favorite(FavoriteReq(postId: postId));
  }

  /// 取消收藏。
  Future<void> unfavoritePost(Object postId) {
    return gw.unfavorite(UnfavoriteReq(postId: postId));
  }
}
