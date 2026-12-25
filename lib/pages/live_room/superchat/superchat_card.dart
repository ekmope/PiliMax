import 'dart:async';

import 'package:PiliMax/common/widgets/image/network_img_layer.dart';
import 'package:PiliMax/pilimax/common/widgets/selectable_text.dart';
import 'package:PiliMax/models/common/image_type.dart';
import 'package:PiliMax/pilimax/models/common/super_chat_time_type.dart';
import 'package:PiliMax/models_new/live/live_superchat/item.dart';
import 'package:PiliMax/pages/member/widget/medal_widget.dart';
import 'package:PiliMax/utils/app_scheme.dart';
import 'package:PiliMax/utils/color_utils.dart';
import 'package:PiliMax/utils/image_utils.dart';
import 'package:PiliMax/utils/page_utils.dart';
import 'package:PiliMax/utils/platform_utils.dart';
import 'package:PiliMax/utils/utils.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

const _kAvatarSize = 45.0;
const _kTopPadding = 8.0;

class SuperChatCard extends StatefulWidget {
  const SuperChatCard({
    super.key,
    required this.item,
    this.onRemove,
    this.persistentSC = false,
    this.superChatTimeType = SuperChatTimeType.disable,
    this.onReport,
  });

  final SuperChatItem item;
  final VoidCallback? onRemove;
  final bool persistentSC;
  final SuperChatTimeType superChatTimeType;
  final VoidCallback? onReport;

  @override
  State<SuperChatCard> createState() => _SuperChatCardState();
}

class _SuperChatCardState extends State<SuperChatCard> {
  Timer? _timer;
  RxInt? _remains;

  @override
  void initState() {
    super.initState();
    if (!widget.persistentSC) {
      if (widget.item.expired) {
        _remove();
        return;
      }
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final offset = widget.item.endTime - now;
      if (offset > 0) {
        _remains = offset.obs;
        _startTimer();
      } else {
        _remove();
      }
    }
  }

  void _remove() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Timer(const Duration(seconds: 1), _onRemove);
    });
  }

  void _onRemove() {
    widget
      ..item.expired = true
      ..onRemove?.call();
  }

  void _callback(_) {
    final remains = _remains!.value;
    if (remains > 0) {
      _remains!.value = remains - 1;
    } else {
      _cancelTimer();
      _onRemove();
    }
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), _callback);
  }

  void _cancelTimer() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _cancelTimer();
    super.dispose();
  }

  void _showMenu(Offset offset, SuperChatItem item) {
    final flag = _timer != null;
    if (flag) {
      _cancelTimer();
    }
    showMenu(
      context: context,
      position: PageUtils.menuPosition(offset),
      items: [
        PopupMenuItem(
          height: 38,
          onTap: () => Get.toNamed('/member?mid=${item.uid}'),
          child: Text(
            '访问: ${item.userInfo.uname}',
            style: const TextStyle(fontSize: 13),
          ),
        ),
        if (item.message.isNotEmpty)
          PopupMenuItem(
            height: 38,
            onTap: () => Utils.copyText(item.message),
            child: const Text(
              '复制 SC 文本',
              style: TextStyle(fontSize: 13),
            ),
          ),
        PopupMenuItem(
          height: 38,
          onTap: () => Utils.copyText(Utils.jsonEncoder.convert(item.toJson())),
          child: const Text(
            '复制 SC 信息',
            style: TextStyle(fontSize: 13),
          ),
        ),
        PopupMenuItem(
          height: 38,
          onTap: widget.onReport,
          child: const Text(
            '举报',
            style: TextStyle(fontSize: 13),
          ),
        ),
      ],
    ).whenComplete(() {
      if (flag && mounted) {
        _startTimer();
      }
    });
  }

  bool get _showTime => switch (widget.superChatTimeType) {
    SuperChatTimeType.disable => false,
    SuperChatTimeType.whenPersist => widget.persistentSC,
    SuperChatTimeType.always => true,
  };

  String _formatTime(int ts) {
    final dt = DateTime.fromMillisecondsSinceEpoch(ts * 1000);
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final bottomColor = ColourUtils.parseColor(item.backgroundBottomColor);
    final border = BorderSide(color: bottomColor);
    void showMenu(TapUpDetails e) => _showMenu(e.globalPosition, item);

    Widget name = Text(
      item.userInfo.uname,
      maxLines: 1,
      overflow: .ellipsis,
      style: TextStyle(
        color: ColourUtils.parseColor(item.userInfo.nameColor),
      ),
    );
    if (item.medalInfo case final medal?) {
      try {
        name = Row(
          spacing: 5,
          children: [
            MedalWidget.fromMedalInfo(
              medal: medal,
              padding: MedalWidget.mediumPadding,
            ),
            Flexible(child: name),
          ],
        );
      } catch (e, s) {
        if (kDebugMode) {
          Utils.reportError(e, s);
        }
      }
    }

    return Column(
      mainAxisSize: .min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          onTapUp: showMenu,
          onSecondaryTapUp: PlatformUtils.isDesktop ? showMenu : null,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: const .vertical(top: .circular(8)),
              color: ColourUtils.parseColor(item.backgroundColor),
              border: Border(top: border, left: border, right: border),
              image: item.backgroundImage == null
                  ? null
                  : DecorationImage(
                      alignment: .topRight,
                      image: CachedNetworkImageProvider(
                        ImageUtils.safeThumbnailUrl(item.backgroundImage),
                      ),
                    ),
            ),
            height: _kAvatarSize + 2 * _kTopPadding,
            padding: const EdgeInsets.all(_kTopPadding),
            child: Row(
              spacing: 12,
              children: [
                _avatar(item.userInfo.face, item.userInfo.faceFrame),
                Expanded(
                  child: Column(
                    mainAxisSize: .min,
                    crossAxisAlignment: .start,
                    children: [
                      name,
                      Text(
                        "￥${item.price}",
                        style: TextStyle(
                          color: ColourUtils.parseColor(
                            item.backgroundPriceColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_showTime)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_remains != null)
                        Obx(
                          () => Text(
                            _remains.toString(),
                            style: const TextStyle(
                              fontSize: 14,
                              color: Colors.grey,
                            ),
                          ),
                        ),
                      Text(
                        _formatTime(
                          item.startTime > 0 ? item.startTime : item.ts,
                        ),
                        style: TextStyle(
                          fontSize: 11,
                          color: ColourUtils.parseColor(
                            item.backgroundPriceColor,
                          ).withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  )
                else if (_remains != null)
                  Obx(
                    () => Text(
                      _remains.toString(),
                      style: const TextStyle(
                        fontSize: 14,
                        color: Colors.grey,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            borderRadius: const .vertical(bottom: .circular(8)),
            color: bottomColor,
          ),
          padding: const EdgeInsets.all(8),
          child: TextSelectionTheme(
            data: TextSelectionThemeData(
              selectionColor: Color.lerp(bottomColor, Colors.black, .26),
              selectionHandleColor: Color.lerp(bottomColor, Colors.white, .26),
            ),
            child: SelectionText(
              item.message,
              contextMenuBuilder: _superChatMenuBuilder,
              style: TextStyle(
                color: ColourUtils.parseColor(item.messageFontColor),
                decoration: widget.persistentSC && item.deleted
                    ? .lineThrough
                    : null,
                decorationThickness: 1.5,
                decorationStyle: .double,
                decorationColor: Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }

  static Widget _superChatMenuBuilder(
    BuildContext context,
    SelectableRegionState state,
    String? selectedText,
  ) {
    final buttonItems = state.contextMenuButtonItems;
    final text = selectedText?.trim();
    if (text != null && text.isNotEmpty) {
      void closeMenu() {
        state
          ..hideToolbar()
          ..clearSelection();
      }

      buttonItems
        ..insert(
          buttonItems.length < 3 ? buttonItems.length : 3,
          ContextMenuButtonItem(
            label: '视频',
            onPressed: () {
              closeMenu();
              unawaited(PiliScheme.videoPush(null, text));
            },
          ),
        )
        ..insert(
          buttonItems.length < 4 ? buttonItems.length : 4,
          ContextMenuButtonItem(
            label: '搜索',
            onPressed: () {
              closeMenu();
              Get.toNamed<void>(
                '/searchResult',
                parameters: {'keyword': text},
              );
            },
          ),
        );
    }
    return AdaptiveTextSelectionToolbar.buttonItems(
      buttonItems: buttonItems,
      anchors: state.contextMenuAnchors,
    );
  }

  static Widget _avatar(String face, String? faceFrame) {
    const size = _kAvatarSize;
    final avatar = NetworkImgLayer(
      src: face,
      width: size,
      height: size,
      type: ImageType.avatar,
    );
    if (faceFrame == null || faceFrame.isEmpty) return avatar;

    const ratio = 1.16;
    const pendantSize = size * ratio;
    const offset = ((1 - ratio) * size) / 2;
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        avatar,
        Positioned(
          top: offset,
          child: NetworkImgLayer(
            type: ImageType.emote,
            width: pendantSize,
            height: pendantSize,
            src: faceFrame,
            getPlaceHolder: () => const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }
}
