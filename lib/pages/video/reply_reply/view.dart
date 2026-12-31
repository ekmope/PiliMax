import 'dart:io' show Platform;

import 'package:PiliMax/common/widgets/scroll_physics.dart';
import 'package:PiliMax/common/skeleton/video_reply.dart';
import 'package:PiliMax/common/sliver_single_child_delegate.dart';
import 'package:PiliMax/common/style.dart';
import 'package:PiliMax/common/widgets/dialog/dialog.dart';
import 'package:PiliMax/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliMax/common/widgets/loading_widget/http_error.dart';
import 'package:PiliMax/common/widgets/sliver/sliver_pinned_header.dart';
import 'package:PiliMax/common/widgets/view_safe_area.dart';
import 'package:PiliMax/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/pages/common/slide/common_slide_page.dart';
import 'package:PiliMax/pages/video/reply/widgets/reply_item_grpc.dart';
import 'package:PiliMax/pages/video/reply_reply/controller.dart';
import 'package:PiliMax/pages/video/reply_reply/tree.dart';
import 'package:PiliMax/utils/app_scheme.dart';
import 'package:PiliMax/utils/extension/widget_ext.dart';
import 'package:PiliMax/utils/num_utils.dart';
import 'package:PiliMax/utils/utils.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:PiliMax/pilimax/common/widgets/extended_visibility_detector.dart';
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

class VideoReplyReplyPanel extends CommonSlidePage {
  const VideoReplyReplyPanel({
    super.key,
    super.enableSlide,
    this.id,
    required this.oid,
    required this.rpid,
    this.dialog,
    this.firstFloor,
    required this.isVideoDetail,
    required this.replyType,
    this.isNested = false,
    this.heroTag,
    this.upMid,
  });
  final int? id;
  final int oid;
  final int rpid;
  final int? dialog;
  final ReplyInfo? firstFloor;
  final bool isVideoDetail;
  final int replyType;
  final bool isNested;
  final String? heroTag;
  final Int64? upMid;

  @override
  State<VideoReplyReplyPanel> createState() => _VideoReplyReplyPanelState();

  static Future<T?>? pushReplyRoute<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    String routeName = 'replyReply',
    Object? arguments,
  }) {
    if (Platform.isAndroid) {
      return Navigator.of(context).push<T>(
        MaterialPageRoute<T>(
          settings: RouteSettings(
            name: routeName,
            arguments: arguments,
          ),
          builder: builder,
        ),
      );
    }
    return Get.to<T>(
      () => builder(context),
      routeName: routeName,
      arguments: arguments,
    );
  }

  static Widget routePage({
    int? id,
    required int oid,
    required int rpid,
    int? dialog,
    Uri? uri,
    required int replyType,
    ReplyInfo? firstFloor,
    String? heroTag,
    Int64? upMid,
    Color? dividerColor,
  }) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: Text(dialog == null ? '评论详情' : '对话列表'),
        actions: uri == null
            ? null
            : [
                IconButton(
                  tooltip: '前往',
                  onPressed: () => PiliScheme.routePush(
                    uri,
                    businessId: replyType,
                  ),
                  icon: const Icon(Icons.open_in_browser),
                ),
              ],
        shape: dividerColor == null
            ? null
            : Border(bottom: BorderSide(color: dividerColor)),
      ),
      body: ViewSafeArea(
        child: VideoReplyReplyPanel(
          enableSlide: false,
          id: id,
          oid: oid,
          rpid: rpid,
          dialog: dialog,
          isVideoDetail: false,
          replyType: replyType,
          firstFloor: firstFloor,
          heroTag: heroTag,
          upMid: upMid,
        ),
      ).constraintWidth(),
    );
  }

  static Future<void>? toReplyPage({
    required BuildContext context,
    String routeName = 'replyReply',
    Object? arguments,
    int? id,
    required int oid,
    required int rpid,
    int? dialog,
    Uri? uri,
    required int replyType,
    ReplyInfo? firstFloor,
    String? heroTag,
    Int64? upMid,
    Color? dividerColor,
  }) {
    return pushReplyRoute<void>(
      context: context,
      routeName: routeName,
      arguments: arguments,
      builder: (_) => routePage(
        id: id,
        oid: oid,
        rpid: rpid,
        dialog: dialog,
        uri: uri,
        replyType: replyType,
        firstFloor: firstFloor,
        heroTag: heroTag,
        upMid: upMid,
        dividerColor: dividerColor,
      ),
    )?.then((_) {});
  }

  static Future<void>? toReply({
    required int oid,
    required int rootId,
    String? rpIdStr,
    required int type,
    String? heroTag,
    Uri? uri,
  }) {
    final rpId = rpIdStr == null ? null : int.tryParse(rpIdStr);
    final arguments = {
      'oid': oid,
      'rpid': rootId,
      'id': ?rpId,
      'type': type,
      'heroTag': heroTag,
      'enterUri': ?uri?.toString(), // save panel
    };
    final context = Get.context ?? Get.key.currentContext;
    if (context != null) {
      return toReplyPage(
        context: context,
        arguments: arguments,
        oid: oid,
        rpid: rootId,
        uri: uri,
        replyType: type,
        id: rpId,
        heroTag: heroTag,
      );
    }
    return Get.to(
      arguments: arguments,
      () => Scaffold(
        resizeToAvoidBottomInset: false,
        appBar: AppBar(
          title: const Text('评论详情'),
          actions: [
            IconButton(
              tooltip: '前往',
              onPressed: uri == null
                  ? null
                  : () => PiliScheme.routePush(uri, businessId: type),
              icon: const Icon(Icons.open_in_browser),
            ),
          ],
        ),
        body: ViewSafeArea(
          child: VideoReplyReplyPanel(
            enableSlide: false,
            oid: oid,
            rpid: rootId,
            isVideoDetail: false,
            replyType: type,
            firstFloor: null,
            id: rpId,
            heroTag: heroTag,
          ),
        ).constraintWidth(),
      ),
    );
  }
}

class _VideoReplyReplyPanelState extends State<VideoReplyReplyPanel>
    with SingleTickerProviderStateMixin, CommonSlideMixin {
  late VideoReplyReplyController _controller;
  late final _tag = Utils.makeHeroTag('${widget.rpid}${widget.dialog}');

  late final bool isDialogue = widget.dialog != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = PrimaryScrollController.of(context);
    _controller
      ..didChangeDependencies(context)
      ..nestedController = controller is ExtendedNestedScrollController
          ? controller
          : null;
  }

  @override
  void initState() {
    super.initState();
    _controller = Get.put(
      VideoReplyReplyController(
        hasRoot: widget.firstFloor != null,
        id: widget.id,
        oid: widget.oid,
        rpid: widget.rpid,
        dialog: widget.dialog,
        replyType: widget.replyType,
      ),
      tag: _tag,
    );
  }

  @override
  void dispose() {
    Get.delete<VideoReplyReplyController>(tag: _tag);
    super.dispose();
  }

  @override
  Widget buildPage(ThemeData theme) {
    Widget child() => enableSlide ? slideList(theme) : buildList(theme);
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: widget.isVideoDetail
          ? Column(
              children: [
                Container(
                  height: 45,
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        width: 1,
                        color: theme.dividerColor.withValues(alpha: 0.1),
                      ),
                    ),
                  ),
                  padding: const EdgeInsets.only(left: 12, right: 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(isDialogue ? '对话列表' : '评论详情'),
                      IconButton(
                        tooltip: '关闭',
                        icon: const Icon(Icons.close, size: 20),
                        onPressed: Get.back,
                      ),
                    ],
                  ),
                ),
                Expanded(child: child()),
              ],
            )
          : child(),
    );
  }

  ReplyInfo? get firstFloor =>
      widget.firstFloor ?? _controller.firstFloor.value;

  ScrollController get scrollController =>
      _controller.nestedController ?? _controller.scrollController;

  @override
  Widget buildList(ThemeData theme) {
    final child = refreshIndicator(
      onRefresh: _controller.onRefresh,
      isClampingScrollPhysics: widget.isNested,
      child: CustomScrollView(
        key: ValueKey(scrollController.hashCode),
        controller: scrollController,
        physics: ReloadScrollPhysics(controller: _controller),
        slivers: [
          if (!isDialogue) ...[
            if ((widget.firstFloor ?? _controller.firstFloor.value)
                case final firstFloor?)
              _header(theme, firstFloor)
            else
              Obx(() {
                final firstFloor = _controller.firstFloor.value;
                if (firstFloor == null) {
                  return const SliverToBoxAdapter();
                }
                return _header(theme, firstFloor);
              }),
            _sortWidget(theme.colorScheme),
          ],
          Obx(
            () => _buildBody(theme.colorScheme, _controller.loadingState.value),
          ),
        ],
      ),
    );
    if (widget.isNested) {
      return ExtendedVisibilityDetector(uniqueKey: Key(_tag), child: child);
    }
    return child;
  }

  Widget _header(ThemeData theme, ReplyInfo firstFloor) {
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: ReplyItemGrpc(
            replyItem: firstFloor,
            replyLevel: 2,
            needDivider: false,
            onReply: (replyItem) => _controller.onReply(replyItem, index: -1),
            upMid: widget.upMid ?? _controller.upMid,
            getTag: () => widget.heroTag,
            onCheckReply: (item) =>
                _controller.onCheckReply(item, isManual: true),
          ),
        ),
        SliverToBoxAdapter(
          child: Divider(
            height: 20,
            color: theme.dividerColor.withValues(alpha: 0.1),
            thickness: 6,
          ),
        ),
      ],
    );
  }

  Widget _sortWidget(ColorScheme colorScheme) {
    return SliverPinnedHeader(
      backgroundColor: colorScheme.surface,
      child: Padding(
        padding: const .fromLTRB(12, 2.5, 6, 2.5),
        child: Row(
          mainAxisAlignment: .spaceBetween,
          children: [
            Obx(
              () {
                final count = _controller.count.value;
                return count != -1
                    ? Text(
                        '相关回复共${NumUtils.numFormat(count)}条',
                        style: const TextStyle(fontSize: 13),
                      )
                    : const SizedBox.shrink();
              },
            ),
            Row(
              mainAxisSize: .min,
              children: [
                Obx(() {
                  final hasTree = _controller.replyTree.value != null;
                  return IconButton(
                    visualDensity: .compact,
                    tooltip: hasTree && _controller.showReplyTree
                        ? '平铺展示'
                        : '线程化展示',
                    isSelected: _controller.showReplyTree,
                    onPressed: () {
                      if (_controller.isLoading ||
                          _controller.isFetchingReplies.value) {
                        SmartDialog.showToast('正在拉取评论，请稍后');
                      } else if (hasTree) {
                        _controller.toggleReplyTree();
                      } else if (_controller.isEnd &&
                          _controller.foldCard == null) {
                        _controller.buildTree();
                      } else {
                        showConfirmDialog(
                          context: context,
                          title: const Text('是否加载全部评论以显示线程化评论？'),
                          content: const Text('这将消耗一定流量，且可能导致 IP 或账号风控'),
                          onConfirm: _controller.nextReplyRound,
                        );
                      }
                    },
                    icon: const Icon(Icons.view_comfortable_outlined, size: 21),
                  );
                }),
                Obx(() {
                  final progress = _controller.progress.value;
                  if (!_controller.isFetchingReplies.value ||
                      _controller.replyTree.rawValue != null ||
                      progress <= 0 ||
                      progress >= 1) {
                    return const SizedBox.shrink();
                  }
                  return SizedBox(
                    width: 42,
                    child: LinearProgressIndicator(
                      value: progress,
                      borderRadius: const .all(.circular(4)),
                    ),
                  );
                }),
                TextButton.icon(
                  style: Style.buttonStyle,
                  onPressed: _controller.queryBySort,
                  icon: Icon(
                    Icons.sort,
                    size: 16,
                    color: colorScheme.secondary,
                  ),
                  label: Obx(
                    () => Text(
                      _controller.sortType.value.label,
                      style: TextStyle(
                        fontSize: 13,
                        color: colorScheme.secondary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(
    ColorScheme colorScheme,
    LoadingState<List<ReplyInfo>?> loadingState,
  ) {
    final jumpIndex = _controller.index.value;
    return switch (loadingState) {
      Loading() => const SliverPrototypeExtentList(
        prototypeItem: VideoReplySkeleton(),
        delegate: SliverSingleChildDelegate(
          count: 8,
          child: VideoReplySkeleton(),
        ),
      ),
      Success(:final response!) => SuperSliverList.builder(
        listController: _controller.listController,
        itemCount:
            (_controller.displayedReplyTree?.length ?? response.length) + 1,
        itemBuilder: (context, index) {
          final tree = _controller.displayedReplyTree;
          final itemCount = tree?.length ?? response.length;
          if (index == itemCount) {
            if (tree == null) _controller.onLoadMore();
            return Container(
              height: 125,
              alignment: Alignment.center,
              margin: .only(bottom: MediaQuery.viewPaddingOf(context).bottom),
              child: Text(
                _controller.isEnd ? '没有更多了' : '加载中...',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: colorScheme.outline,
                ),
              ),
            );
          }
          if (tree != null) {
            final node = tree[index];
            final child = _replyItem(context, node.reply, index, node: node);
            if (jumpIndex == index) {
              return _controller.colorAnimWrapper(colorScheme, child);
            }
            return child;
          }
          final child = _replyItem(context, response[index], index);
          if (jumpIndex == index) {
            return _controller.colorAnimWrapper(colorScheme, child);
          }
          return child;
        },
      ),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _controller.onReload,
      ),
    };
  }

  Widget _replyItem(
    BuildContext context,
    ReplyInfo replyItem,
    int index, {
    ReplyTreeNode? node,
  }) {
    return ReplyItemGrpc(
      replyItem: replyItem,
      replyLevel: node != null ? 2 : (isDialogue ? 3 : 2),
      needDivider: node == null,
      onReply: node == null
          ? (replyItem) => _controller.onReply(replyItem, index: index)
          : node.reason == null
          ? (replyItem) => _controller.onReplyByTreeNode(index, replyItem)
          : null,
      onDelete: node == null
          ? (item, subIndex) => _controller.onRemove(index, item, null)
          : node.reason == null
          ? (item, _) => _controller.onRemoveByTreeNode(index, item)
          : null,
      upMid: widget.upMid ?? _controller.upMid,
      depth: node?.depth ?? -1,
      reason: node?.reason,
      collapsed: node?.collapsed ?? 0,
      toggleCollapse: node == null || node.isLeaf
          ? null
          : () => _controller.toggleCollapseTree(index),
      onScrollLeft: node != null && node.depth > 0
          ? () => _controller.setIndexByTreeNode(index, node.parent)
          : null,
      getReplyChain: node == null
          ? null
          : () => _controller.getTreeParentChain(node, firstFloor),
      showDialogue: () => Scaffold.of(context).showBottomSheet(
        backgroundColor: Colors.transparent,
        constraints: const BoxConstraints(),
        (context) => VideoReplyReplyPanel(
          oid: replyItem.oid.toInt(),
          rpid: replyItem.root.toInt(),
          dialog: replyItem.dialog.toInt(),
          replyType: widget.replyType,
          isVideoDetail: true,
          isNested: widget.isNested,
          heroTag: widget.heroTag,
          upMid: widget.upMid ?? _controller.upMid,
        ),
      ),
      jumpToDialogue: () {
        if (!_controller.setIndexById(replyItem.parent)) {
          SmartDialog.showToast('评论可能已被删除');
        }
      },
      onCheckReply: (item) => _controller.onCheckReply(item, isManual: true),
      getTag: () => widget.heroTag,
    );
  }
}
