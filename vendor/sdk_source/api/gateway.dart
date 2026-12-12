// Generated from app/gateway/openapi.yaml. DO NOT EDIT.

import 'api.dart';
import '../data/gateway.dart';

Future<HealthResp> health() =>
    apiRequest('GET', "/api/v1/health", HealthResp.fromJson);

Future<HealthReadyResp> healthReady() =>
    apiRequest('GET', "/api/v1/health/ready", HealthReadyResp.fromJson);

Future<GetPostListResp> getPostList({
  num? pageSize,
  num? sortBy,
  String? cursor,
}) => apiRequest(
  'GET',
  "/api/v1/posts",
  GetPostListResp.fromJson,
  query: {'pageSize': pageSize, 'sortBy': sortBy, 'cursor': cursor},
);

Future<GetPostResp> getPost(Object postId) => apiRequest(
  'GET',
  "/api/v1/post/${Uri.encodeComponent(postId.toString())}",
  GetPostResp.fromJson,
);

Future<RegisterResp> register(RegisterReq request) => apiRequest(
  'POST',
  "/api/v1/auth/register",
  RegisterResp.fromJson,
  data: request,
);

Future<LoginResp> login(LoginReq request) =>
    apiRequest('POST', "/api/v1/auth/login", LoginResp.fromJson, data: request);

Future<SendVerifyCodeResp> sendVerifyCode(SendVerifyCodeReq request) =>
    apiRequest(
      'POST',
      "/api/v1/auth/verify-code",
      SendVerifyCodeResp.fromJson,
      data: request,
    );

Future<RefreshTokenResp> refreshToken(RefreshTokenReq request) => apiRequest(
  'POST',
  "/api/v1/auth/refresh",
  RefreshTokenResp.fromJson,
  data: request,
);

Future<GetUserResp> getUser(Object userId) => apiRequest(
  'GET',
  "/api/v1/user/${Uri.encodeComponent(userId.toString())}",
  GetUserResp.fromJson,
);

Future<GetPostListResp> getUserPosts(
  Object userId, {
  num? pageSize,
  num? sortBy,
  String? cursor,
}) => apiRequest(
  'GET',
  "/api/v1/users/${Uri.encodeComponent(userId.toString())}/posts",
  GetPostListResp.fromJson,
  query: {'pageSize': pageSize, 'sortBy': sortBy, 'cursor': cursor},
);

Future<GetPostListResp> getUserFavorites(
  Object userId, {
  num? page,
  num? pageSize,
  String? cursor,
}) => apiRequest(
  'GET',
  "/api/v1/users/${Uri.encodeComponent(userId.toString())}/favorites",
  GetPostListResp.fromJson,
  query: {'page': page, 'pageSize': pageSize, 'cursor': cursor},
);

Future<UpdateProfileResp> updateProfile(UpdateProfileReq request) => apiRequest(
  'PUT',
  "/api/v1/user/profile",
  UpdateProfileResp.fromJson,
  data: request,
);

Future<FollowResp> follow(FollowReq request) => apiRequest(
  'POST',
  "/api/v1/user/follow",
  FollowResp.fromJson,
  data: request,
);

Future<UnfollowResp> unfollow(UnfollowReq request) => apiRequest(
  'DELETE',
  "/api/v1/user/follow",
  UnfollowResp.fromJson,
  data: request,
);

Future<CreatePostResp> createPostV2(CreatePostReq request) =>
    apiRequest('POST', "/api/v2/post", CreatePostResp.fromJson, data: request);

Future<UpdatePostResp> updatePostV2(Object postId, UpdatePostV2Req request) =>
    apiRequest(
      'PUT',
      "/api/v2/post/${Uri.encodeComponent(postId.toString())}",
      UpdatePostResp.fromJson,
      data: request,
    );

Future<DeletePostResp> deletePostV2(Object postId, DeletePostV2Req request) =>
    apiRequest(
      'DELETE',
      "/api/v2/post/${Uri.encodeComponent(postId.toString())}",
      DeletePostResp.fromJson,
      data: request,
    );

Future<GetCommentListResp> getCommentList(
  Object postId, {
  num? page,
  num? pageSize,
  num? sortBy,
}) => apiRequest(
  'GET',
  "/api/v1/comments/${Uri.encodeComponent(postId.toString())}",
  GetCommentListResp.fromJson,
  query: {'page': page, 'pageSize': pageSize, 'sortBy': sortBy},
);

Future<GetCommentRepliesResp> getCommentReplies(
  Object commentId, {
  num? page,
  num? pageSize,
}) => apiRequest(
  'GET',
  "/api/v1/comments/${Uri.encodeComponent(commentId.toString())}/replies",
  GetCommentRepliesResp.fromJson,
  query: {'page': page, 'pageSize': pageSize},
);

Future<CreateCommentResp> createComment(CreateCommentReq request) => apiRequest(
  'POST',
  "/api/v1/comment",
  CreateCommentResp.fromJson,
  data: request,
);

Future<DeleteCommentResp> deleteComment(Object commentId) => apiRequest(
  'DELETE',
  "/api/v1/comment/${Uri.encodeComponent(commentId.toString())}",
  DeleteCommentResp.fromJson,
  data: const {},
);

Future<LikeResp> like(LikeReq request) =>
    apiRequest('POST', "/api/v1/like", LikeResp.fromJson, data: request);

Future<UnlikeResp> unlike(UnlikeReq request) =>
    apiRequest('DELETE', "/api/v1/like", UnlikeResp.fromJson, data: request);

Future<FavoriteResp> favorite(FavoriteReq request) => apiRequest(
  'POST',
  "/api/v1/favorite",
  FavoriteResp.fromJson,
  data: request,
);

Future<UnfavoriteResp> unfavorite(UnfavoriteReq request) => apiRequest(
  'DELETE',
  "/api/v1/favorite",
  UnfavoriteResp.fromJson,
  data: request,
);

const uploadImagePath = "/api/v1/media/image";

const uploadVideoPath = "/api/v1/media/video";

const uploadAudioPath = "/api/v1/media/audio";

Future<RecordBehaviorEventsResp> recordBehaviorEvents(
  RecordBehaviorEventsReq request,
) => apiRequest(
  'POST',
  "/api/v2/behavior/events",
  RecordBehaviorEventsResp.fromJson,
  data: request,
);

Future<GetFollowFeedResp> getFollowFeed({
  num? cursorCreatedAt,
  Object? cursorPostId,
  num? pageSize,
}) => apiRequest(
  'GET',
  "/api/v2/feed/follow",
  GetFollowFeedResp.fromJson,
  query: {
    'cursorCreatedAt': cursorCreatedAt,
    'cursorPostId': cursorPostId,
    'pageSize': pageSize,
  },
);

Future<GetRecommendFeedResp> getRecommendFeed({
  String? anonymousId,
  String? scene,
  required String requestId,
  String? sessionId,
  String? cursor,
  num? pageSize,
  String? experimentId,
  num? adSlots,
  String? market,
}) => apiRequest(
  'GET',
  "/api/v2/feed/recommend",
  GetRecommendFeedResp.fromJson,
  query: {
    'anonymousId': anonymousId,
    'scene': scene,
    'requestId': requestId,
    'sessionId': sessionId,
    'cursor': cursor,
    'pageSize': pageSize,
    'experimentId': experimentId,
    'adSlots': adSlots,
    'market': market,
  },
);

Future<SearchResp> search({
  required String keyword,
  num? page,
  num? pageSize,
}) => apiRequest(
  'GET',
  "/api/v2/search",
  SearchResp.fromJson,
  query: {'keyword': keyword, 'page': page, 'pageSize': pageSize},
);

Future<SearchUsersResp> searchUsers({
  required String keyword,
  num? page,
  num? pageSize,
}) => apiRequest(
  'GET',
  "/api/v2/search/users",
  SearchUsersResp.fromJson,
  query: {'keyword': keyword, 'page': page, 'pageSize': pageSize},
);

Future<SearchTagsResp> searchTags({required String keyword, num? limit}) =>
    apiRequest(
      'GET',
      "/api/v2/search/tags",
      SearchTagsResp.fromJson,
      query: {'keyword': keyword, 'limit': limit},
    );

Future<GetConversationsResp> getConversations({num? page, num? pageSize}) =>
    apiRequest(
      'GET',
      "/api/v2/messages/conversations",
      GetConversationsResp.fromJson,
      query: {'page': page, 'pageSize': pageSize},
    );

Future<GetMessagesResp> getMessages(
  Object id, {
  Object? lastId,
  num? pageSize,
}) => apiRequest(
  'GET',
  "/api/v2/messages/conversations/${Uri.encodeComponent(id.toString())}",
  GetMessagesResp.fromJson,
  query: {'lastId': lastId, 'pageSize': pageSize},
);

Future<SendMessageResp> sendMessage(SendMessageReq request) => apiRequest(
  'POST',
  "/api/v2/messages",
  SendMessageResp.fromJson,
  data: request,
);

Future<MarkConversationReadResp> markConversationRead(Object id) => apiRequest(
  'POST',
  "/api/v2/messages/conversations/${Uri.encodeComponent(id.toString())}/read",
  MarkConversationReadResp.fromJson,
  data: const {},
);

Future<GetUnreadSummaryResp> getUnreadSummary() =>
    apiRequest('GET', "/api/v2/messages/unread", GetUnreadSummaryResp.fromJson);

String assistantRunEventsPath(Object id) =>
    "/api/v2/assistant/runs/${Uri.encodeComponent(id.toString())}/events";

Future<GetAgentConsentResp> getAgentConsent() => apiRequest(
  'GET',
  "/api/v2/assistant/consent",
  GetAgentConsentResp.fromJson,
);

Future<SetAgentConsentResp> setAgentConsent(SetAgentConsentReq request) =>
    apiRequest(
      'POST',
      "/api/v2/assistant/consent",
      SetAgentConsentResp.fromJson,
      data: request,
    );

Future<GetAssistantThreadResp> getAssistantThread() => apiRequest(
  'GET',
  "/api/v2/assistant/thread",
  GetAssistantThreadResp.fromJson,
);

Future<ListAssistantMessagesResp> listAssistantMessages({
  Object? sessionId,
  Object? afterId,
  Object? beforeId,
  num? limit,
}) => apiRequest(
  'GET',
  "/api/v2/assistant/messages",
  ListAssistantMessagesResp.fromJson,
  query: {
    'sessionId': sessionId,
    'afterId': afterId,
    'beforeId': beforeId,
    'limit': limit,
  },
);

Future<PostAssistantMessageResp> postAssistantMessage(
  PostAssistantMessageReq request,
) => apiRequest(
  'POST',
  "/api/v2/assistant/messages",
  PostAssistantMessageResp.fromJson,
  data: request,
);

Future<MarkAssistantThreadReadResp> markAssistantThreadRead() => apiRequest(
  'POST',
  "/api/v2/assistant/thread/read",
  MarkAssistantThreadReadResp.fromJson,
  data: const {},
);

Future<DeleteAssistantHistoryResp> deleteAssistantHistory() => apiRequest(
  'DELETE',
  "/api/v2/assistant/history",
  DeleteAssistantHistoryResp.fromJson,
  data: const {},
);

Future<CancelAssistantRunResp> cancelAssistantRun(Object id) => apiRequest(
  'POST',
  "/api/v2/assistant/runs/${Uri.encodeComponent(id.toString())}/cancel",
  CancelAssistantRunResp.fromJson,
  data: const {},
);

Future<ConfirmAssistantRunResp> confirmAssistantRun(
  Object id,
  ConfirmAssistantRunReq request,
) => apiRequest(
  'POST',
  "/api/v2/assistant/runs/${Uri.encodeComponent(id.toString())}/confirm",
  ConfirmAssistantRunResp.fromJson,
  data: request,
);

Future<AnswerAssistantQuestionsResp> answerAssistantQuestions(
  Object id,
  AnswerAssistantQuestionsReq request,
) => apiRequest(
  'POST',
  "/api/v2/assistant/runs/${Uri.encodeComponent(id.toString())}/answers",
  AnswerAssistantQuestionsResp.fromJson,
  data: request,
);

Future<ListAssistantMemoryResp> listAssistantMemory({String? target}) =>
    apiRequest(
      'GET',
      "/api/v2/assistant/memory",
      ListAssistantMemoryResp.fromJson,
      query: {'target': target},
    );

Future<AddAssistantMemoryResp> addAssistantMemory(
  AddAssistantMemoryReq request,
) => apiRequest(
  'POST',
  "/api/v2/assistant/memory",
  AddAssistantMemoryResp.fromJson,
  data: request,
);

Future<ReplaceAssistantMemoryResp> replaceAssistantMemory(
  Object id,
  ReplaceAssistantMemoryReq request,
) => apiRequest(
  'PATCH',
  "/api/v2/assistant/memory/${Uri.encodeComponent(id.toString())}",
  ReplaceAssistantMemoryResp.fromJson,
  data: request,
);

Future<RemoveAssistantMemoryResp> removeAssistantMemory(
  Object id, {
  required num version,
  String? requestId,
}) => apiRequest(
  'DELETE',
  "/api/v2/assistant/memory/${Uri.encodeComponent(id.toString())}",
  RemoveAssistantMemoryResp.fromJson,
  data: const {},
  query: {'version': version, 'requestId': requestId},
);

Future<BatchAssistantMemoryResp> batchAssistantMemory(
  BatchAssistantMemoryReq request,
) => apiRequest(
  'POST',
  "/api/v2/assistant/memory/batch",
  BatchAssistantMemoryResp.fromJson,
  data: request,
);

Future<UndoAssistantMemoryChangeResp> undoAssistantMemoryChange(
  Object id,
) => apiRequest(
  'POST',
  "/api/v2/assistant/memory/changes/${Uri.encodeComponent(id.toString())}/undo",
  UndoAssistantMemoryChangeResp.fromJson,
  data: const {},
);

Future<AssistantRecommendFeedbackResp> submitAssistantRecommendFeedback(
  AssistantRecommendFeedbackReq request,
) => apiRequest(
  'POST',
  "/api/v2/assistant/recommend/feedback",
  AssistantRecommendFeedbackResp.fromJson,
  data: request,
);

Future<GetPersonalizationPreferenceResp> getPersonalizationPreference() =>
    apiRequest(
      'GET',
      "/api/v2/me/personalization",
      GetPersonalizationPreferenceResp.fromJson,
    );

Future<SetPersonalizationPreferenceResp> setPersonalizationPreference(
  SetPersonalizationPreferenceReq request,
) => apiRequest(
  'PUT',
  "/api/v2/me/personalization",
  SetPersonalizationPreferenceResp.fromJson,
  data: request,
);

Future<AdvertiserResp> getMyAdvertiser() =>
    apiRequest('GET', "/api/v2/ads/advertiser", AdvertiserResp.fromJson);

Future<AdvertiserResp> applyAdvertiser(ApplyAdvertiserReq request) =>
    apiRequest(
      'PUT',
      "/api/v2/ads/advertiser",
      AdvertiserResp.fromJson,
      data: request,
    );

Future<AdvertiserResp> addAdQualification(AddQualificationReq request) =>
    apiRequest(
      'POST',
      "/api/v2/ads/advertiser/qualifications",
      AdvertiserResp.fromJson,
      data: request,
    );

String uploadAdAssetPath(Object kind) =>
    "/api/v2/ads/assets/${Uri.encodeComponent(kind.toString())}";

Future<AdAssetContentResp> getAdAsset(Object assetId) => apiRequest(
  'GET',
  "/api/v2/ads/assets/${Uri.encodeComponent(assetId.toString())}",
  AdAssetContentResp.fromJson,
);

Future<ListAdPoliciesResp> listAdPolicies() =>
    apiRequest('GET', "/api/v2/ads/policies", ListAdPoliciesResp.fromJson);

Future<ListAdsResp> listAds({String? cursor, num? pageSize}) => apiRequest(
  'GET',
  "/api/v2/ads",
  ListAdsResp.fromJson,
  query: {'cursor': cursor, 'pageSize': pageSize},
);

Future<AdResp> createAd(CreateAdReq request) =>
    apiRequest('POST', "/api/v2/ads", AdResp.fromJson, data: request);

Future<AdResp> getAd(Object adId) => apiRequest(
  'GET',
  "/api/v2/ads/${Uri.encodeComponent(adId.toString())}",
  AdResp.fromJson,
);

Future<AdResp> updateAd(Object adId, UpdateAdReq request) => apiRequest(
  'PUT',
  "/api/v2/ads/${Uri.encodeComponent(adId.toString())}",
  AdResp.fromJson,
  data: request,
);

Future<AdActionResp> hideAd(Object adId, HideAdReq request) => apiRequest(
  'POST',
  "/api/v2/ads/${Uri.encodeComponent(adId.toString())}/hide",
  AdActionResp.fromJson,
  data: request,
);

Future<ReportAdResp> reportAd(Object adId, ReportAdReq request) => apiRequest(
  'POST',
  "/api/v2/ads/${Uri.encodeComponent(adId.toString())}/report",
  ReportAdResp.fromJson,
  data: request,
);

Future<AdResp> appealAd(Object adId, AppealAdReq request) => apiRequest(
  'POST',
  "/api/v2/ads/${Uri.encodeComponent(adId.toString())}/appeal",
  AdResp.fromJson,
  data: request,
);

Future<ReviewerProfileResp> getReviewerProfile() =>
    apiRequest('GET', "/api/v2/review/me", ReviewerProfileResp.fromJson);

Future<ReviewQueueResp> getReviewQueue() =>
    apiRequest('GET', "/api/v2/review/queue", ReviewQueueResp.fromJson);

Future<ReviewTaskResp> claimReviewTask(ClaimReviewTaskReq request) =>
    apiRequest(
      'POST',
      "/api/v2/review/tasks/claim",
      ReviewTaskResp.fromJson,
      data: request,
    );

Future<ReviewTaskResp> getReviewTask(Object taskId) => apiRequest(
  'GET',
  "/api/v2/review/tasks/${Uri.encodeComponent(taskId.toString())}",
  ReviewTaskResp.fromJson,
);

Future<ReviewTaskResp> renewReviewTask(Object taskId, ReviewLeaseReq request) =>
    apiRequest(
      'POST',
      "/api/v2/review/tasks/${Uri.encodeComponent(taskId.toString())}/renew",
      ReviewTaskResp.fromJson,
      data: request,
    );

Future<ReviewActionResp> releaseReviewTask(
  Object taskId,
  ReviewLeaseReq request,
) => apiRequest(
  'POST',
  "/api/v2/review/tasks/${Uri.encodeComponent(taskId.toString())}/release",
  ReviewActionResp.fromJson,
  data: request,
);

Future<ReviewDecisionResp> submitReviewDecision(
  Object taskId,
  SubmitReviewDecisionReq request,
) => apiRequest(
  'POST',
  "/api/v2/review/tasks/${Uri.encodeComponent(taskId.toString())}/decision",
  ReviewDecisionResp.fromJson,
  data: request,
);

Future<AdAssetContentResp> getReviewEvidenceMedia(
  Object taskId,
  Object mediaId,
) => apiRequest(
  'GET',
  "/api/v2/review/tasks/${Uri.encodeComponent(taskId.toString())}/media/${Uri.encodeComponent(mediaId.toString())}",
  AdAssetContentResp.fromJson,
);

Future<ListReviewSeedsResp> listReviewSeeds({String? status, num? limit}) =>
    apiRequest(
      'GET',
      "/api/v2/review/seeds",
      ListReviewSeedsResp.fromJson,
      query: {'status': status, 'limit': limit},
    );

Future<ReviewSeedResp> confirmReviewSeed(Object seedId) => apiRequest(
  'POST',
  "/api/v2/review/seeds/${Uri.encodeComponent(seedId.toString())}/confirm",
  ReviewSeedResp.fromJson,
  data: const {},
);

Future<ReviewSeedResp> retireReviewSeed(Object seedId) => apiRequest(
  'POST',
  "/api/v2/review/seeds/${Uri.encodeComponent(seedId.toString())}/retire",
  ReviewSeedResp.fromJson,
  data: const {},
);
