import '../../../core/api/json_int64.dart';
import '../../../sdk/api/gateway.dart' as gw;
import '../../../sdk/data/gateway.dart';

/// 评论和楼中楼的分页读取与发表，路径和筛选参数由 Gateway SDK 编码。
class CommentRepository {
  /// 读取帖子的一级评论。
  Future<GetCommentListResp> fetchComments({
    required Object postId,
    required int page,
    required int pageSize,
    required int sortBy,
  }) {
    return gw.getCommentList(
      jsonInt64Id(postId),
      page: page,
      pageSize: pageSize,
      sortBy: sortBy,
    );
  }

  /// 楼中楼全量分页（时间正序）。
  Future<GetCommentRepliesResp> fetchReplies({
    required Object commentId,
    required int page,
    required int pageSize,
  }) {
    return gw.getCommentReplies(
      jsonInt64Id(commentId),
      page: page,
      pageSize: pageSize,
    );
  }

  /// 发表评论或回复（`POST /api/v1/comment`）；幂等键由调用方放在请求体里。
  Future<CreateCommentResp> createNewComment(CreateCommentReq req) {
    return gw.createComment(req);
  }
}
