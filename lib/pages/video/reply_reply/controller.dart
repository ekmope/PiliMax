import 'dart:async';
import 'dart:collection';

import 'package:PiliMax/pages/common/common_controller.dart';
import 'package:PiliMax/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo, DetailListReply;
import 'package:PiliMax/grpc/reply.dart';
import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/models_new/dynamic/dyn_mention/item.dart';
import 'package:PiliMax/models/common/reply/reply_sort_type.dart';
import 'package:PiliMax/pages/common/publish/publish_route.dart';
import 'package:PiliMax/pages/common/reply/fold/reply_fold_mixin.dart';
import 'package:PiliMax/pages/common/reply/reply_controller.dart';
import 'package:PiliMax/pages/video/reply_new/view.dart';
import 'package:PiliMax/pages/video/reply_reply/tree.dart';
import 'package:PiliMax/utils/id_utils.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/scheduler.dart';
import 'package:get/get.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

class VideoReplyReplyController extends ReplyController
    with
        GetSingleTickerProviderStateMixin,
        ReplyLocateMixin,
        BaseReplyFoldMixin,
        CommonReloadMixin {
  VideoReplyReplyController({
    required this.hasRoot,
    required this.id,
    required this.oid,
    required this.rpid,
    required this.dialog,
    required this.replyType,
  });
  final int? dialog;
  int? id;
  // 视频aid 请求时使用的oid
  @override
  int oid;
  // rpid 请求楼中楼回复
  int rpid;
  @override
  int replyType;

  bool hasRoot = false;
  final firstFloor = Rxn<ReplyInfo>();

  final index = RxnInt();

  final listController = ListController();

  late final horizontalPreview = Pref.horizontalPreview;

  @override
  dynamic get sourceId => replyType == 1 ? IdUtils.av2bv(oid) : oid;

  @override
  ReplySortType get defaultSortType => Pref.replyReplySortType;

  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  @override
  List<ReplyInfo>? getDataList(response) {
    return dialog != null ? response.replies : response.root.replies;
  }

  @override
  bool customHandleResponse(bool isRefresh, Success response) {
    final data = response.response;
    final previousOffset = nextOffset;

    if (isRefresh) {
      handleSubjectControl(data.subjectControl);
    }

    // reply2Reply // isDialogue.not
    if (data is DetailListReply) {
      count.value = data.root.count.toInt();
      getFoldCard(data.mixedCards);
      if (isRefresh && !hasRoot) {
        firstFloor.value ??= data.root;
      }
      if (id != null) {
        setIndexById(Int64(id!), data.root.replies);
        id = null;
      }
    }

    handlePagination(
      cursor: data.cursor,
      offset: data.paginationReply.nextOffset,
      previousOffset: previousOffset,
    );

    return false;
  }

  bool setIndexById(Int64 id64, [List<ReplyInfo>? replies]) {
    final index = (replies ?? loadingState.value.data!).indexWhere(
      (item) => item.id == id64,
    );
    if (index != -1) {
      this.index.value = index;
      jumpToItem(index);
      return true;
    }
    return false;
  }

  ExtendedNestedScrollController? nestedController;

  @pragma('vm:notify-debugger-on-exception')
  void jumpToItem(int index) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      colorAnimController.forward(from: 0);
      try {
        // ignore: invalid_use_of_visible_for_testing_member
        final offset = listController.getOffsetToReveal(index, 0.25);
        if (offset.isFinite) {
          if (nestedController case final nestedController?) {
            nestedController.nestedPositions.last.localJumpTo(offset);
          } else {
            scrollController.jumpTo(offset);
          }
        }
      } catch (_) {}
    });
  }

  @override
  Future<LoadingState> customGetData() => dialog != null
      ? ReplyGrpc.dialogList(
          type: replyType,
          oid: oid,
          root: rpid,
          dialog: dialog!,
          offset: nextOffset,
        )
      : ReplyGrpc.detailList(
          type: replyType,
          oid: oid,
          root: rpid,
          rpid: id ?? 0,
          mode: mode,
          offset: nextOffset,
          removed: removedReply,
        );

  @override
  Future<void> onReload() {
    if (loadingState.value.isSuccess) {
      index.value = null;
    }
    return super.onReload();
  }

  Future<ReplyInfo?> _sendReply(
    ReplyInfo replyItem, {
    MentionItem? mentionItem,
  }) async {
    final (bool inputDisable, String? hint) = replyHint;
    if (inputDisable) return null;

    final oid = replyItem.oid.toInt();
    final root = replyItem.id.toInt();
    final key = oid + root;

    final replyInfo = await Get.key.currentState!.push<ReplyInfo>(
      PublishRoute<ReplyInfo>(
        pageBuilder: (buildContext, animation, secondaryAnimation) {
          return ReplyPage(
            hint: hint,
            oid: oid,
            root: root,
            parent: root,
            replyType: replyType,
            replyItem: replyItem,
            mentionItem: mentionItem,
            items: savedReplies[key],
            onSave: (reply) {
              if (reply.isEmpty) {
                savedReplies.remove(key);
              } else {
                savedReplies[key] = reply.toList();
              }
            },
          );
        },
      ),
    );

    if (replyInfo != null) {
      savedReplies.remove(key);
      count.value += 1;
      if (enableCommAntifraud) onCheckReply(replyInfo, isManual: false);
    }
    return replyInfo;
  }

  @override
  Future<void> onReply(
    covariant ReplyInfo replyItem, {
    int? oid,
    int? replyType,
    covariant int index = -1,
    MentionItem? mentionItem,
  }) async {
    assert(index != -1 || replyItem.root == replyItem.id);
    if (await _sendReply(replyItem, mentionItem: mentionItem)
        case final replyInfo?) {
      final data = loadingState.value.dataOrNull;
      if (data != null) {
        data.insert(index + 1, replyInfo);
        loadingState.refresh();
      }
    }
  }

  Iterable<ReplyInfo> getParentChain(int index, ReplyInfo? root) {
    final data = loadingState.value.dataOrNull;
    if (data == null || index < 0 || index >= data.length) return const [];
    final item = data[index];
    final replies = <ReplyInfo>[item];
    for (var i = index - 1, parent = item.parent; i >= 0; i--) {
      final candidate = data[i];
      if (candidate.id == parent) {
        replies.add(candidate);
        parent = candidate.parent;
      }
    }
    if (root != null && root.id != replies.last.id) replies.add(root);
    return replies.reversed;
  }

  Iterable<ReplyInfo> getTreeParentChain(
    ReplyTreeNode node,
    ReplyInfo? root,
  ) {
    final replies = <ReplyInfo>[node.reply];
    for (var parent = node.parent; parent != null; parent = parent.parent) {
      replies.add(parent.reply);
    }
    if (root != null && root.id != replies.last.id) replies.add(root);
    return replies.reversed;
  }

  Timer? _replyTimer;
  Future<void>? _inflightReply;
  final progress = RxDouble(0);
  final isFetchingReplies = false.obs;

  bool get inFetchReply => _replyTimer != null || _inflightReply != null;

  void _cancelReplyTimer() {
    _replyTimer?.cancel();
    _replyTimer = null;
    if (_inflightReply == null) isFetchingReplies.value = false;
  }

  void nextReplyRound() {
    _replyTimer = null;
    if (isClosed || _inflightReply != null) return;
    isFetchingReplies.value = true;
    _inflightReply = _fetchNextReply();
  }

  void _createReplyTimer() {
    if (!isClosed && _replyTimer == null && _inflightReply == null) {
      isFetchingReplies.value = true;
      _replyTimer = Timer(const Duration(milliseconds: 300), nextReplyRound);
    }
  }

  Future<void> _fetchNextReply() async {
    final previousOffset = nextOffset;
    final previousLength = loadingState.value.dataOrNull?.length ?? 0;
    try {
      if (isEnd && foldCard != null) {
        await loadFoldList(toast: false);
      } else if (!isEnd) {
        await queryData(false);
      }
    } finally {
      _inflightReply = null;
    }
    if (isClosed) return;

    final hasError = loadingState.value is Error;
    final currentLength = loadingState.value.dataOrNull?.length ?? 0;
    final progressed =
        currentLength > previousLength || nextOffset != previousOffset || isEnd;
    if (isEnd && foldCard == null) {
      isFetchingReplies.value = false;
      buildTree();
    } else if (!hasError && progressed) {
      _createReplyTimer();
    } else {
      // Stop on failures or a cursor that did not advance.
      isFetchingReplies.value = false;
      buildTree();
    }
  }

  @override
  Future<void> queryData([bool isRefresh = true]) async {
    await super.queryData(isRefresh);
    if (isEnd) {
      progress.value = 1;
    } else if (count.rawValue > 0) {
      progress.value =
          ((loadingState.rawValue.dataOrNull?.length ?? 0) / count.rawValue)
              .clamp(0.0, 1.0)
              .toDouble();
    }
  }

  @override
  Future<void> onLoadMore() {
    if (_replyTimer != null) {
      _cancelReplyTimer();
      return _inflightReply = _fetchNextReply();
    } else if (_inflightReply case final future?) {
      return future;
    }
    return super.onLoadMore();
  }

  @override
  void queryBySort() {
    if (showReplyTree) return;
    super.queryBySort();
  }

  @override
  Future<void> onRefresh() async {
    if (showReplyTree) return Future.syncValue(null);
    if (_inflightReply != null) await _inflightReply;
    _cancelReplyTimer();
    return super.onRefresh();
  }

  @override
  void onClose() {
    _cancelReplyTimer();
    isFetchingReplies.value = false;
    super.onClose();
  }

  final removedReply = HashMap<Int64, ReplyInfo>();
  bool showReplyTree = false;
  final replyTree = Rxn<ReplyTree>();

  ReplyTree? get displayedReplyTree {
    final tree = replyTree.value;
    return showReplyTree ? tree : null;
  }

  void toggleReplyTree() {
    if (replyTree.rawValue == null || isLoading || isFetchingReplies.value) {
      return;
    }
    if (!showReplyTree) {
      // Flat mode can receive new pages, replies and deletions. Rebuild from
      // that data instead of reviving the snapshot from the previous tree.
      buildTree();
      index.value = null;
      return;
    }
    showReplyTree = false;
    index.value = null;
    replyTree.refresh();
  }

  void buildTree() {
    if (isLoading || isFetchingReplies.value) return;
    final data = loadingState.rawValue.dataOrNull;
    if (data == null || data.isEmpty) return;
    final seen = HashSet<Int64>();
    data.retainWhere((reply) => seen.add(reply.id));
    showReplyTree = true;
    replyTree.value = ReplyTree.build(
      data: data,
      seen: seen,
      rootId: firstFloor.rawValue?.id ?? data.first.root,
      removed: removedReply,
      foldDepth: Pref.foldDepth,
    );
  }

  void toggleCollapseTree(int index) {
    replyTree
      ..rawValue!.toggleCollapse(index)
      ..refresh();
  }

  bool setIndexByTreeNode(int end, ReplyTreeNode? node) {
    final tree = displayedReplyTree;
    if (node == null || tree == null) return false;
    final index = tree.reverseIdentityIndexOf(node, end);
    if (index == -1) return false;
    this.index.value = index;
    jumpToItem(index);
    return true;
  }

  Future<void> onReplyByTreeNode(int index, ReplyInfo replyItem) async {
    if (await _sendReply(replyItem) case final replyInfo?) {
      replyTree
        ..rawValue!.appendLeaf(replyInfo, index)
        ..refresh();
      final data = loadingState.rawValue.dataOrNull;
      if (data != null) {
        final itemIndex = data.reverseIdentityIndexOf(replyItem);
        if (itemIndex != -1) data.insert(itemIndex + 1, replyInfo);
      }
    }
  }

  void onRemoveByTreeNode(int index, ReplyInfo replyItem) {
    replyTree
      ..rawValue!.remove(index)
      ..refresh();
    final data = loadingState.rawValue.dataOrNull;
    if (data != null) {
      final itemIndex = data.reverseIdentityIndexOf(replyItem);
      if (itemIndex != -1) onRemove(itemIndex, replyItem, null);
    }
  }
}
