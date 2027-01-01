import 'dart:math';

import 'package:PiliMax/pages/article/view.dart';
import 'package:PiliMax/common/widgets/emote_tooltip.dart';
import 'package:PiliMax/common/assets.dart';
import 'package:PiliMax/common/constants.dart';
import 'package:PiliMax/common/style.dart';
import 'package:PiliMax/common/widgets/badge.dart';
import 'package:PiliMax/common/widgets/icon/custom_icons.dart';
import 'package:PiliMax/common/widgets/dialog/dialog.dart';
import 'package:PiliMax/common/widgets/dialog/report.dart';
import 'package:PiliMax/common/widgets/flutter/text/text.dart' as custom_text;
import 'package:PiliMax/common/widgets/gesture/tap_gesture_recognizer.dart';
import 'package:PiliMax/common/widgets/image/network_img_layer.dart';
import 'package:PiliMax/common/widgets/image_grid/image_grid_view.dart';
import 'package:PiliMax/common/widgets/pendant_avatar.dart';
import 'package:PiliMax/pilimax/common/widgets/selectable_text.dart';
import 'package:PiliMax/common/widgets/translucent_row.dart';
import 'package:PiliMax/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo, ReplyControl, Content, Url, ReplyControl_VoteOption;
import 'package:PiliMax/grpc/reply.dart';
import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/http/reply.dart';
import 'package:PiliMax/http/video.dart';
import 'package:PiliMax/models/common/badge_type.dart';
import 'package:PiliMax/models/common/image_type.dart';
import 'package:PiliMax/pages/dynamics/widgets/vote.dart';
import 'package:PiliMax/pages/member/widget/medal_widget.dart';
import 'package:PiliMax/pages/save_panel/view.dart';
import 'package:PiliMax/pages/audio/controller.dart';
import 'package:PiliMax/pages/video/controller.dart';
import 'package:PiliMax/pages/video/reply/widgets/zan_grpc.dart';
import 'package:PiliMax/pages/video/reply/widgets/reply_threaded_indent_box.dart';
import 'package:PiliMax/pages/video/reply_reply/tree.dart' show ReasonType;
import 'package:PiliMax/pilimax/forks/utils/accounts.dart';
import 'package:PiliMax/pilimax/utils/reply_emote_resolver.dart';
import 'package:PiliMax/utils/reply_author.dart';
import 'package:PiliMax/utils/app_scheme.dart';
import 'package:PiliMax/utils/bili_utils.dart';
import 'package:PiliMax/utils/color_utils.dart';
import 'package:PiliMax/utils/danmaku_utils.dart';
import 'package:PiliMax/utils/date_utils.dart';
import 'package:PiliMax/utils/duration_utils.dart';
import 'package:PiliMax/utils/extension/string_ext.dart';
import 'package:PiliMax/utils/extension/theme_ext.dart';
import 'package:PiliMax/utils/feed_back.dart';
import 'package:PiliMax/pilimax/utils/filter_pattern_compiler.dart';
import 'package:PiliMax/utils/global_data.dart';
import 'package:PiliMax/utils/image_utils.dart';
import 'package:PiliMax/utils/page_utils.dart';
import 'package:PiliMax/utils/platform_utils.dart';
import 'package:PiliMax/utils/reply_cache_codec.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:PiliMax/utils/theme_utils.dart';
import 'package:PiliMax/utils/url_utils.dart';
import 'package:PiliMax/utils/utils.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

final _threadedColorsLight = [
  Colors.redAccent,
  Colors.orangeAccent,
  Colors.yellowAccent.shade400,
  Colors.greenAccent,
  Colors.cyanAccent,
  Colors.blueAccent,
  Colors.purpleAccent,
];

final _threadedColorsDark = [
  Colors.red.shade900,
  Colors.orange.shade900,
  Colors.yellow.shade800,
  Colors.green.shade900,
  Colors.cyan.shade900,
  Colors.blue.shade900,
  Colors.deepPurple.shade900,
];

/// 翻译结果只带文本，会丢掉表情/话题/@/链接映射。
/// 展示翻译时沿用原文的映射，避免 [微笑] 之类内容退化成纯文字。
Content _effectiveReplyContent(ReplyInfo replyItem, ReplyControl replyControl) {
  if (!replyControl.showTranslation) {
    return replyItem.content;
  }
  final original = replyItem.content;
  final translated = replyItem.translatedContent;
  return Content(
    message: translated.message,
    emotes: original.emotes.entries,
    topics: original.topics.entries,
    urls: original.urls.entries,
    vote: original.hasVote() ? original.vote : null,
    atNameToMid: original.atNameToMid.entries,
  );
}

class ReplyItemGrpc extends StatelessWidget {
  const ReplyItemGrpc({
    super.key,
    required this.replyItem,
    required this.replyLevel,
    this.replyReply,
    this.needDivider = true,
    this.onReply,
    this.onDelete,
    this.upMid,
    this.showDialogue,
    this.getTag,
    this.getReplyChain,
    this.onViewImage,
    this.onCheckReply,
    this.onToggleTop,
    this.jumpToDialogue,
    this.depth = -1,
    this.reason,
    this.collapsed = 0,
    this.toggleCollapse,
    this.onScrollLeft,
    this.dialogueCallback,
  });
  final ReplyInfo replyItem;
  final int replyLevel;
  final Function(ReplyInfo replyItem, int? rpid)? replyReply;
  final bool needDivider;
  final ValueChanged<ReplyInfo>? onReply;
  final Function(ReplyInfo replyItem, int? subIndex)? onDelete;
  final Int64? upMid;
  final VoidCallback? showDialogue;
  final Function? getTag;
  final ValueGetter<Iterable<ReplyInfo>>? getReplyChain;
  final VoidCallback? onViewImage;
  final ValueChanged<ReplyInfo>? onCheckReply;
  final ValueChanged<ReplyInfo>? onToggleTop;
  final VoidCallback? jumpToDialogue;
  final int depth;
  final ReasonType? reason;
  final int collapsed;
  final VoidCallback? toggleCollapse;
  final VoidCallback? onScrollLeft;
  final ValueChanged<ReplyInfo>? dialogueCallback;

  static final _voteRegExp = RegExp(r"^\{vote:\d+?\}$");
  static final _timeRegExp = RegExp(r'^(?:\d+[:：])?\d+[:：]\d+$');
  static bool enableWordRe = Pref.enableWordRe;
  static int? replyLengthLimit = Pref.replyLengthLimit;

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);

    void showMore() => showModalBottomSheet(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxWidth: min(640, MediaQuery.shortestSideOf(context)),
      ),
      builder: (context) {
        return morePanel(
          context: context,
          item: replyItem,
          onDelete: () => onDelete?.call(replyItem, null),
          isSubReply: false,
        );
      },
    );

    Widget child = reason == null
        ? Padding(
            padding: const .fromLTRB(12, 14, 8, 5),
            child: _buildContent(context, colorScheme),
          )
        : Padding(
            padding: const .fromLTRB(12, 14, 8, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    reason!.desc,
                    style: TextStyle(
                      color: colorScheme.error,
                      fontSize: 14,
                    ),
                  ),
                ),
                if (toggleCollapse != null)
                  TextButton(
                    onPressed: toggleCollapse,
                    child: Text(
                      collapsed == 0 ? '折叠' : '展开 $collapsed 条评论',
                    ),
                  ),
              ],
            ),
          );
    if (needDivider) {
      child = Column(
        mainAxisSize: .min,
        children: [
          child,
          Divider(
            indent: 55,
            endIndent: 15,
            height: 0.3,
            color: colorScheme.outline.withValues(alpha: 0.08),
          ),
        ],
      );
    }
    if (depth >= 0) {
      child = ReplyThreadedIndentBox(
        depth: depth,
        colors: colorScheme.isLight
            ? _threadedColorsLight
            : _threadedColorsDark,
        divColor: colorScheme.outline.withValues(alpha: 0.08),
        onTapLine: toggleCollapse,
        onScrollLeft: onScrollLeft,
        child: child,
      );
    }
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: reason != null ? null : () => replyReply?.call(replyItem, null),
        onLongPress: reason != null ? null : showMore,
        onSecondaryTap: reason != null || PlatformUtils.isMobile
            ? null
            : showMore,
        child: child,
      ),
    );
  }

  Widget _buildHeader(BuildContext context, ColorScheme colorScheme) {
    final member = replyItem.authorMember;
    Widget header = GestureDetector(
      onTap: member.mid <= 0
          ? null
          : () {
              feedBack();
              Get.toNamed('/member?mid=${member.mid}');
            },
      child: TranslucentRow(
        spacing: 12,
        extraWidth: 46,
        children: [
          PendantAvatar(
            member.face,
            size: 34,
            badgeSize: 14,
            vipStatus: member.vipStatus.toInt(),
            officialType: member.officialVerifyType.toInt(),
            pendantImage: member.hasGarbPendantImage()
                ? member.garbPendantImage
                : null,
          ),
          Flexible(
            child: Column(
              mainAxisSize: .min,
              crossAxisAlignment: .start,
              children: [
                Row(
                  spacing: 6,
                  mainAxisSize: .min,
                  children: [
                    Flexible(
                      child: Text(
                        member.name,
                        maxLines: 1,
                        overflow: .ellipsis,
                        style: TextStyle(
                          color: (member.vipStatus > 0 && member.vipType == 2)
                              ? colorScheme.vipColor
                              : colorScheme.outline,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    BiliUtils.levelPicture(
                      member.level.toInt(),
                      isSeniorMember: member.isSeniorMember == 1,
                      height: 11,
                    ),
                    if (member.mid > 0 && member.mid == upMid)
                      const PBadge(
                        text: 'UP',
                        size: PBadgeSize.small,
                        isStack: false,
                        fontSize: 9,
                      )
                    else if (GlobalData().showMedal &&
                        member.hasFansMedalLevel())
                      MedalWidget(
                        medalName: member.fansMedalName,
                        level: member.fansMedalLevel.toInt(),
                        backgroundColor: DmUtils.decimalToColor(
                          member.fansMedalColor.toInt(),
                        ),
                        nameColor: DmUtils.decimalToColor(
                          member.fansMedalColorName.toInt(),
                        ),
                        padding: const .symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                      ),
                  ],
                ),
                Text.rich(
                  maxLines: 1,
                  overflow: .ellipsis,
                  style: TextStyle(fontSize: 11, color: colorScheme.outline),
                  TextSpan(
                    text: replyLevel == 0
                        ? DateFormatUtils.format(
                            replyItem.ctime.toInt(),
                            format: DateFormatUtils.longFormatDs,
                          )
                        : DateFormatUtils.dateFormat(replyItem.ctime.toInt()),
                    children: replyItem.replyControl.hasLocation()
                        ? [
                            TextSpan(
                              text: ' • ${replyItem.replyControl.location}',
                            ),
                          ]
                        : null,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (PendantAvatar.showDecorate) {
      final garb = replyItem.memberV2.garb;
      if (garb.hasCardImage()) {
        const double height = 38.0;
        return Stack(
          clipBehavior: .none,
          children: [
            Positioned(
              top: 0,
              right: 0,
              height: height,
              child: CachedNetworkImage(
                height: height,
                isCacheWidth: false,
                imageUrl: ImageUtils.safeThumbnailUrl(garb.cardImage),
                placeholder: (_, _) => const SizedBox.shrink(),
              ),
            ),
            if (garb.hasCardNumber())
              Positioned(
                top: 0,
                right: 0,
                height: height,
                child: Center(
                  child: Text(
                    '${garb.fanNumPrefix}\n${garb.cardNumber}',
                    style: TextStyle(
                      fontSize: 8,
                      fontFamily: Assets.digitalNum,
                      color: ColourUtils.parseColor(garb.cardFanColor),
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const .only(right: 80),
              child: header,
            ),
          ],
        );
      }
    }
    return header;
  }

  Widget _buildVoteOption(
    ColorScheme colorScheme,
    ReplyControl_VoteOption voteOption,
  ) {
    return Text.rich(
      TextSpan(
        children: [
          switch (voteOption.labelKind) {
            .RED => TextSpan(
              text: '红方  ',
              style: TextStyle(color: colorScheme.vipColor),
            ),
            .BLUE => TextSpan(
              text: '蓝方  ',
              style: TextStyle(color: colorScheme.blue),
            ),
            _ => TextSpan(
              text: '投票  ',
              style: TextStyle(color: colorScheme.outline),
            ),
          },
          TextSpan(text: voteOption.desc),
        ],
      ),
      style: TextStyle(
        height: 1.75,
        fontSize: 12,
        color: colorScheme.onSurfaceVariant,
      ),
    );
  }

  Widget _buildContent(BuildContext context, ColorScheme colorScheme) {
    final replyControl = replyItem.replyControl;
    final padding = EdgeInsets.only(left: replyLevel == 0 ? 6 : 45, right: 6);
    return Column(
      mainAxisSize: .min,
      crossAxisAlignment: .start,
      children: [
        _buildHeader(context, colorScheme),
        const SizedBox(height: 10),
        if (replyControl.hasVoteOption())
          Padding(
            padding: padding,
            child: _buildVoteOption(colorScheme, replyControl.voteOption),
          ),
        Padding(
          padding: padding,
          child: ValueListenableBuilder<Map<String, ReplyEmoteFallback>>(
            valueListenable: ReplyEmoteResolver.listenable,
            builder: (context, _, _) => custom_text.Text.rich(
              primary: colorScheme.primary,
              style: const TextStyle(height: 1.75, fontSize: 14),
              maxLines: replyLevel == 1 ? replyLengthLimit : null,
              TextSpan(
                children: [
                  if (replyControl.isUpTop) ...[
                    const WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: PBadge(
                        text: 'TOP',
                        size: PBadgeSize.small,
                        isStack: false,
                        type: PBadgeType.line_primary,
                        fontSize: 9,
                        textScaleFactor: 1,
                      ),
                    ),
                    const TextSpan(text: ' '),
                  ],
                  _buildMessage(
                    context,
                    colorScheme,
                    _effectiveReplyContent(replyItem, replyControl),
                    replyControl,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (replyItem.content.pictures.isNotEmpty) ...[
          Padding(
            padding: padding,
            child: ImageGridView(
              picArr: replyItem.content.pictures
                  .map(
                    (item) => ImageModel(
                      width: item.imgWidth,
                      height: item.imgHeight,
                      url: item.imgSrc,
                    ),
                  )
                  .toList(),
              heroTag: 'reply:${replyItem.oid}:${replyItem.id}',
              onViewImage: onViewImage,
            ),
          ),
          const SizedBox(height: 4),
        ],
        if (replyLevel != 0) ...[
          const SizedBox(height: 4),
          buttonAction(context, colorScheme, replyControl),
        ],
        if (replyLevel == 1 && replyItem.count > Int64.ZERO) ...[
          Padding(
            padding: const EdgeInsets.only(top: 5, bottom: 12),
            child: replyItemRow(context, colorScheme, replyItem.replies),
          ),
        ],
      ],
    );
  }

  static final _translating = <(Int64, Int64)>{};

  Widget _buildTranslateBtn(
    BuildContext context,
    ColorScheme colorScheme,
    ReplyControl replyControl,
    TextStyle textStyle,
    ButtonStyle buttonStyle,
  ) {
    final color = replyControl.showTranslation
        ? colorScheme.primary
        : colorScheme.outline.withValues(alpha: 0.8);
    return SizedBox(
      height: 32,
      child: TextButton(
        style: buttonStyle,
        onPressed: () async {
          if (replyControl.showTranslation) {
            replyControl.showTranslation = false;
            (context as Element).markNeedsBuild();
          } else {
            if (replyItem.hasTranslatedContent()) {
              replyControl.showTranslation = true;
              (context as Element).markNeedsBuild();
              return;
            }
            final key = (replyItem.oid, replyItem.id);
            if (!_translating.add(key)) return;
            try {
              final res = await ReplyGrpc.translateReply(
                type: replyItem.type,
                oid: replyItem.oid,
                rpid: replyItem.id,
              );
              if ((replyItem.oid, replyItem.id) != key) return;
              if (res case Success(:final response)) {
                final item = response.translatedReplies[replyItem.id];
                if (item != null && item.hasTranslatedContent()) {
                  replyControl.showTranslation = true;
                  replyItem.translatedContent = item.translatedContent;
                  if (context.mounted) {
                    (context as Element).markNeedsBuild();
                  }
                } else if (context.mounted) {
                  SmartDialog.showToast('翻译结果为空');
                }
              } else if (res case Error(:final errMsg)) {
                if (context.mounted) SmartDialog.showToast('翻译失败: $errMsg');
              }
            } finally {
              _translating.remove(key);
            }
          }
        },
        child: Row(
          spacing: 3,
          mainAxisSize: .min,
          children: [
            Icon(Icons.translate, size: 16, color: color),
            Text(
              replyControl.showTranslation ? '原文' : '翻译',
              style: textStyle.copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }

  Widget buttonAction(
    BuildContext context,
    ColorScheme colorScheme,
    ReplyControl replyControl,
  ) {
    final textStyle = TextStyle(
      height: 1,
      fontSize: 12,
      fontWeight: .normal,
      color: colorScheme.outline,
    );
    const buttonStyle = ButtonStyle(
      visualDensity: .compact,
      tapTargetSize: .shrinkWrap,
      padding: WidgetStatePropertyAll(.zero),
    );

    Widget? dialogBtn;
    if (toggleCollapse != null) {
      dialogBtn = SizedBox(
        height: 32,
        child: TextButton(
          onPressed: toggleCollapse,
          style: buttonStyle,
          child: Text(
            collapsed == 0 ? '折叠' : '展开 $collapsed 条评论',
            style: textStyle,
          ),
        ),
      );
    } else if (replyLevel == 2 &&
        needDivider &&
        replyItem.id != replyItem.dialog) {
      dialogBtn = SizedBox(
        height: 32,
        child: TextButton(
          onPressed: () {
            if (dialogueCallback case final callback?) {
              callback(replyItem);
            } else {
              showDialogue?.call();
            }
          },
          style: buttonStyle,
          child: Text('查看对话', style: textStyle),
        ),
      );
    } else if (replyLevel == 3 && replyItem.parent != replyItem.root) {
      dialogBtn = SizedBox(
        height: 32,
        child: TextButton(
          onPressed: () {
            if (dialogueCallback case final callback?) {
              callback(replyItem);
            } else {
              jumpToDialogue?.call();
            }
          },
          style: buttonStyle,
          child: Text('跳转回复', style: textStyle),
        ),
      );
    }
    return Row(
      children: [
        const SizedBox(width: 36),
        SizedBox(
          height: 32,
          child: TextButton(
            style: buttonStyle,
            onPressed: () {
              feedBack();
              onReply?.call(replyItem);
            },
            child: Row(
              spacing: 3,
              mainAxisSize: .min,
              children: [
                Icon(
                  Icons.reply,
                  size: 18,
                  color: colorScheme.outline.withValues(alpha: 0.8),
                ),
                Text('回复', style: textStyle),
              ],
            ),
          ),
        ),
        const SizedBox(width: 2),
        if (replyControl.translationSwitch ==
            .TRANSLATION_SWITCH_SHOW_TRANSLATION) ...[
          _buildTranslateBtn(
            context,
            colorScheme,
            replyControl,
            textStyle,
            buttonStyle,
          ),
          const SizedBox(width: 2),
        ] else if (replyControl.cardLabels.isNotEmpty) ...[
          Text(
            dialogBtn != null
                ? replyControl.cardLabels.first.textContent
                : replyControl.cardLabels.map((e) => e.textContent).join('  '),
            style: textStyle.copyWith(color: colorScheme.secondary),
          ),
          const SizedBox(width: 2),
        ],
        ?dialogBtn,
        const Spacer(),
        ZanButtonGrpc(replyItem: replyItem),
        const SizedBox(width: 5),
      ],
    );
  }

  Widget replyItemRow(
    BuildContext context,
    ColorScheme colorScheme,
    List<ReplyInfo> replies,
  ) {
    final extraRow = replies.length < replyItem.count.toInt();
    final length = replies.length + (extraRow ? 1 : 0);
    return Padding(
      padding: const .only(left: 42, right: 4),
      child: Material(
        animationDuration: .zero,
        color: colorScheme.onInverseSurface,
        borderRadius: const .all(.circular(6)),
        child: Column(
          crossAxisAlignment: .stretch,
          children: [
            if (replies.isNotEmpty)
              ...List.generate(replies.length, (index) {
                final childReply = replies[index];
                final EdgeInsets padding;
                BorderRadius? borderRadius;
                if (length == 1) {
                  padding = const .fromLTRB(8, 5, 8, 5);
                  borderRadius = const .all(.circular(6));
                } else {
                  if (index == 0) {
                    padding = const .fromLTRB(8, 8, 8, 4);
                    borderRadius = const .vertical(top: .circular(6));
                  } else if (index == length - 1) {
                    padding = const .fromLTRB(8, 4, 8, 8);
                    borderRadius = const .vertical(bottom: .circular(6));
                  } else {
                    padding = const .fromLTRB(8, 4, 8, 4);
                  }
                }
                void showMore() => showModalBottomSheet(
                  context: context,
                  useSafeArea: true,
                  isScrollControlled: true,
                  constraints: BoxConstraints(
                    maxWidth: min(640, MediaQuery.shortestSideOf(context)),
                  ),
                  builder: (context) {
                    return morePanel(
                      context: context,
                      item: childReply,
                      onDelete: () => onDelete?.call(replyItem, index),
                      isSubReply: true,
                    );
                  },
                );
                return InkWell(
                  borderRadius: borderRadius,
                  onTap: () =>
                      replyReply?.call(replyItem, childReply.id.toInt()),
                  onLongPress: showMore,
                  onSecondaryTap: PlatformUtils.isMobile ? null : showMore,
                  child: Padding(
                    padding: padding,
                    child: Text.rich(
                      style: TextStyle(
                        height: 1.6,
                        fontSize: 14,
                        color: colorScheme.onSurface.withValues(alpha: 0.85),
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 2,
                      TextSpan(
                        children: [
                          TextSpan(
                            text: childReply.authorName,
                            style: TextStyle(color: colorScheme.primary),
                            recognizer: childReply.authorMid <= 0
                                ? null
                                : (NoDeadlineTapGestureRecognizer()
                                    ..onTap = () {
                                      feedBack();
                                      Get.toNamed(
                                        '/member?mid=${childReply.authorMid}',
                                      );
                                    }),
                          ),
                          if (childReply.authorMid == upMid) ...[
                            const TextSpan(text: ' '),
                            const WidgetSpan(
                              alignment: PlaceholderAlignment.middle,
                              child: PBadge(
                                text: 'UP',
                                size: PBadgeSize.small,
                                isStack: false,
                                fontSize: 9,
                                textScaleFactor: 1,
                              ),
                            ),
                            const TextSpan(text: ' '),
                          ],
                          if (childReply.root == childReply.parent)
                            const TextSpan(text: ': ')
                          else if (childReply.authorMid != upMid)
                            const TextSpan(text: ' '),
                          _buildMessage(
                            context,
                            colorScheme,
                            childReply.content,
                            childReply.replyControl,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            if (extraRow)
              InkWell(
                onTap: () => replyReply?.call(replyItem, null),
                borderRadius: length == 1
                    ? const .all(.circular(6))
                    : const .vertical(bottom: .circular(6)),
                child: Padding(
                  padding: length == 1
                      ? const .fromLTRB(8, 6, 8, 6)
                      : const .fromLTRB(8, 5, 8, 8),
                  child: Text.rich(
                    TextSpan(
                      style: const TextStyle(fontSize: 12),
                      children: [
                        if (replyItem.replyControl.upReply)
                          TextSpan(
                            text: 'UP主等人 ',
                            style: TextStyle(
                              color: colorScheme.onSurface.withValues(
                                alpha: 0.85,
                              ),
                            ),
                          ),
                        TextSpan(
                          text: '共${replyItem.count}条回复',
                          style: TextStyle(
                            color: colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  InlineSpan _buildMessage(
    BuildContext context,
    ColorScheme colorScheme,
    Content content,
    ReplyControl replyControl,
  ) {
    final List<InlineSpan> spanChildren = <InlineSpan>[];
    bool hasNote = false;

    final urlKeys = content.urls.keys;
    // 构建正则表达式
    final List<String> specialTokens = [
      ...content.emotes.keys,
      ...content.topics.keys.map((e) => '#$e#'),
      ...content.atNameToMid.keys.map((e) => '@$e'),
      ...urlKeys,
    ];
    String patternStr = [
      ...specialTokens.map(RegExp.escape),
      r'(?:\d+[:：])?\d+[:：]\d+',
      r'\{vote:\d+?\}',
      Constants.urlRegex.pattern,
    ].join('|');
    final RegExp pattern = RegExp(patternStr);

    late List<String> matchedUrls = [];

    void addPlainTextSpan(str) {
      spanChildren.add(TextSpan(text: str));
    }

    void addUrl(String matchStr, Url url, {bool addPlainText = false}) {
      if (url.extra.isWordSearch && !enableWordRe) {
        if (addPlainText) {
          addPlainTextSpan(matchStr);
        }
        return;
      }
      final isCv = url.clickReport.startsWith('{"cvid');
      if (isCv) {
        hasNote = true;
      }
      final children = [
        if (!isCv && url.hasPrefixIcon())
          WidgetSpan(
            child: CachedNetworkImage(
              height: 19,
              isCacheWidth: false,
              color: colorScheme.primary,
              imageUrl: ImageUtils.thumbnailUrl(url.prefixIcon),
              placeholder: (_, _) => const SizedBox.shrink(),
            ),
          ),
        TextSpan(
          text: isCv ? '[笔记] ' : url.title,
          style: TextStyle(color: colorScheme.primary),
          recognizer: NoDeadlineTapGestureRecognizer()
            ..onTap = () {
              if (url.appUrlSchema.isEmpty) {
                if (RegExp(
                  r'^(av|bv)',
                  caseSensitive: false,
                ).hasMatch(matchStr)) {
                  UrlUtils.matchUrlPush(matchStr, '');
                } else {
                  RegExpMatch? match = RegExp(
                    r'^cv(\d+)$|/read/cv(\d+)|note-app/view\?cvid=(\d+)',
                    caseSensitive: false,
                  ).firstMatch(matchStr);
                  String? cvid =
                      match?.group(1) ?? match?.group(2) ?? match?.group(3);
                  if (cvid != null) {
                    ArticlePage.toArticlePage(
                      id: cvid,
                      type: .read,
                    );
                    return;
                  }
                  PageUtils.handleWebview(matchStr);
                }
              } else {
                if (url.extra.isWordSearch) {
                  Get.toNamed(
                    '/searchResult',
                    parameters: {'keyword': url.title},
                  );
                } else {
                  PageUtils.handleWebview(matchStr);
                }
              }
            },
        ),
      ];
      if (isCv) {
        spanChildren.insertAll(0, children);
      } else {
        spanChildren.addAll(children);
      }
    }

    // 分割文本并处理每个部分
    content.message.splitMapJoin(
      pattern,
      onMatch: (Match match) {
        String matchStr = match[0]!;
        late final name = matchStr.substring(1);
        late final topic = matchStr.substring1;
        if (content.emotes.containsKey(matchStr)) {
          // 处理表情
          final emote = content.emotes[matchStr]!;
          final size = emote.size.toInt() * 20.0;
          final url = emote.hasWebpUrl()
              ? emote.webpUrl
              : emote.hasGifUrl()
              ? emote.gifUrl
              : emote.url;
          spanChildren.add(
            WidgetSpan(
              child: emoteTooltipBuilder(
                url: url,
                emote: matchStr,
                triggerMode: .tap,
                jumpUrl: emote.hasJumpUrl() ? emote.jumpUrl : null,
                colorScheme: colorScheme,
                child: NetworkImgLayer(
                  src: url,
                  type: .emote,
                  width: size,
                  height: size,
                ),
              ),
            ),
          );
        } else if (ReplyEmoteResolver.lookup(matchStr) case final fallback?) {
          // 接口或翻译结果缺 emotes 时，用官方表情表兜底渲染。
          spanChildren.add(
            WidgetSpan(
              child: NetworkImgLayer(
                src: fallback.url,
                type: ImageType.emote,
                width: fallback.size,
                height: fallback.size,
              ),
            ),
          );
        } else if (matchStr.startsWith("@") &&
            content.atNameToMid.containsKey(name)) {
          // 处理@用户
          spanChildren.add(
            TextSpan(
              text: matchStr,
              style: TextStyle(color: colorScheme.primary),
              recognizer: NoDeadlineTapGestureRecognizer()
                ..onTap = () =>
                    Get.toNamed('/member?mid=${content.atNameToMid[name]}'),
            ),
          );
        } else if (_voteRegExp.hasMatch(matchStr)) {
          spanChildren.add(
            TextSpan(
              text: '投票: ${content.vote.title}',
              style: TextStyle(color: colorScheme.primary),
              recognizer: NoDeadlineTapGestureRecognizer()
                ..onTap = () =>
                    showVoteDialog(context, content.vote.id.toInt()),
            ),
          );
        } else if (_timeRegExp.hasMatch(matchStr)) {
          matchStr = matchStr.replaceAll('：', ':');
          bool isValid = false;
          final heroTag = getTag?.call() ?? Get.arguments?['heroTag'];
          if (kDebugMode) {
            debugPrint('Validating timestamp: $matchStr with tag: $heroTag');
          }
          try {
            final ctr = Get.find<AudioController>(tag: heroTag);
            isValid =
                DurationUtils.parseDuration(matchStr) * 1000 <=
                ctr.duration.value * 1000;
            if (kDebugMode) {
              debugPrint('Found AudioController, isValid: $isValid');
            }
          } catch (_) {
            try {
              final ctr = Get.find<VideoDetailController>(tag: heroTag);
              isValid =
                  DurationUtils.parseDuration(matchStr) * 1000 <=
                  ctr.data.timeLength!;
              if (kDebugMode) {
                debugPrint('Found VideoDetailController, isValid: $isValid');
              }
            } catch (e) {
              if (kDebugMode) {
                debugPrint('No controller found for tag: $heroTag, error: $e');
              }
            }
          }
          spanChildren.add(
            TextSpan(
              text: isValid ? ' $matchStr ' : matchStr,
              style: isValid ? TextStyle(color: colorScheme.primary) : null,
              recognizer: isValid
                  ? (NoDeadlineTapGestureRecognizer()
                      ..onTap = () {
                        // 跳转到指定位置
                        try {
                          final heroTag =
                              getTag?.call() ?? Get.arguments?['heroTag'];
                          final duration = Duration(
                            seconds: DurationUtils.parseDuration(matchStr),
                          );
                          SmartDialog.showToast('跳转至：$matchStr');
                          if (kDebugMode) {
                            debugPrint(
                              'Seeking to $duration with tag: $heroTag',
                            );
                          }
                          try {
                            final ctr = Get.find<AudioController>(tag: heroTag);
                            if (kDebugMode) {
                              debugPrint('Seeking AudioController');
                            }
                            ctr.seekTo(
                              duration,
                              isSeek: false,
                            );
                          } catch (_) {
                            final ctr = Get.find<VideoDetailController>(
                              tag: heroTag,
                            );
                            if (kDebugMode) {
                              debugPrint('Seeking VideoDetailController');
                            }
                            ctr.plPlayerController.seekTo(
                              duration,
                              isSeek: false,
                            );
                          }
                        } catch (e) {
                          SmartDialog.showToast('跳转失败: $e');
                          if (kDebugMode) debugPrint('Seek error: $e');
                        }
                      })
                  : null,
            ),
          );
        } else {
          final url = content.urls[matchStr];
          if (url != null && !matchedUrls.contains(matchStr)) {
            addUrl(matchStr, url, addPlainText: true);
            // 只显示一次
            matchedUrls.add(matchStr);
          } else if (matchStr.length > 1 && content.topics[topic] != null) {
            spanChildren.add(
              TextSpan(
                text: matchStr,
                style: TextStyle(color: colorScheme.primary),
                recognizer: NoDeadlineTapGestureRecognizer()
                  ..onTap = () {
                    Get.toNamed(
                      '/searchResult',
                      parameters: {'keyword': topic},
                    );
                  },
              ),
            );
          } else if (Constants.urlRegex.hasMatch(matchStr)) {
            spanChildren.add(
              TextSpan(
                text: matchStr,
                style: TextStyle(color: colorScheme.primary),
                recognizer: NoDeadlineTapGestureRecognizer()
                  ..onTap = () => PageUtils.handleWebview(matchStr),
              ),
            );
          } else {
            addPlainTextSpan(matchStr);
          }
        }
        return '';
      },
      onNonMatch: (String nonMatchStr) {
        addPlainTextSpan(nonMatchStr);
        return nonMatchStr;
      },
    );

    // if (urlKeys.isNotEmpty) {
    //   List<String> unmatchedItems = urlKeys
    //       .where((url) => !matchedUrls.contains(url))
    //       .toList();
    //   if (unmatchedItems.isNotEmpty) {
    //     for (final patternStr in unmatchedItems) {
    //       addUrl(patternStr, content.urls[patternStr]!);
    //     }
    //   }
    // }

    if (!hasNote && replyControl.isNote && replyControl.isNoteV2) {
      final Color color;
      NoDeadlineTapGestureRecognizer? recognizer;

      final hasClickUrl = content.richText.note.hasClickUrl();
      if (hasClickUrl || content.richText.opus.hasOpusId()) {
        color = colorScheme.primary;
        recognizer = NoDeadlineTapGestureRecognizer()
          ..onTap = () => hasClickUrl
              ? PiliScheme.routePushFromUrl(content.richText.note.clickUrl)
              : ArticlePage.toArticlePage(
                  id: content.richText.opus.opusId.toString(),
                  type: .opus,
                );
      } else {
        color = colorScheme.secondary;
      }
      spanChildren.insert(
        0,
        TextSpan(
          text: '[笔记] ',
          style: TextStyle(color: color),
          recognizer: recognizer,
        ),
      );
    }

    return TextSpan(children: spanChildren);
  }

  Widget morePanel({
    required BuildContext context,
    required ReplyInfo item,
    required VoidCallback onDelete,
    required bool isSubReply,
  }) {
    late String message = item.content.message;
    final ownerMid = Int64(Accounts.main.mid);
    final author = item.authorMid;
    final chain = isSubReply
        ? null
        : getReplyChain?.call().toList(growable: false);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final errorColor = colorScheme.error;
    final style = theme.textTheme.titleSmall!;

    return Padding(
      padding: .only(
        bottom: MediaQuery.viewPaddingOf(context).bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: Get.back,
            borderRadius: Style.bottomSheetRadius,
            child: SizedBox(
              height: 35,
              child: Center(
                child: Container(
                  width: 32,
                  height: 3,
                  decoration: BoxDecoration(
                    color: colorScheme.outline,
                    borderRadius: const BorderRadius.all(Radius.circular(3)),
                  ),
                ),
              ),
            ),
          ),
          if (kDebugMode && GStorage.reply != null) ...[
            ListTile(
              onTap: () {
                Get.back();
                GStorage.replyCacheStore.put(
                  item.id.toString(),
                  ReplyCacheCodec.toCacheBuffer(item, clearReplies: true),
                );
              },
              title: Text(
                'save to local',
                style: style.copyWith(color: colorScheme.primary),
              ),
            ),
            ListTile(
              onTap: () {
                Get.back();
                onDelete();
                GStorage.replyCacheStore.delete(item.id.toString());
              },
              title: Text(
                'remove from local',
                style: style.copyWith(color: colorScheme.primary),
              ),
            ),
            ListTile(
              onTap: () {
                Get.back();
                final oid = item.oid.toInt();
                final data = ReplyCacheCodec.toCacheBuffer(
                  item,
                  clearReplies: true,
                );
                GStorage.replyCacheStore.putAll({
                  for (var i = oid; i < oid + 1000; i++) i.toString(): data,
                });
              },
              title: Text(
                'save to local (x1000)',
                style: style.copyWith(color: colorScheme.primary),
              ),
            ),
          ],
          if (ownerMid > 0 && (ownerMid == upMid || ownerMid == author))
            ListTile(
              onTap: () async {
                Get.back();
                bool? isDelete = await showDialog<bool>(
                  context: context,
                  builder: (context) {
                    final colorScheme = ColorScheme.of(context);
                    return AlertDialog(
                      title: const Text('删除评论'),
                      content: Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(text: '确定删除这条评论吗？\n\n'),
                            if (ownerMid != author) ...[
                              TextSpan(
                                text: '@${item.authorName}',
                                style: TextStyle(
                                  color: colorScheme.primary,
                                ),
                              ),
                              const TextSpan(text: ':\n'),
                            ],
                            TextSpan(text: message),
                          ],
                        ),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Get.back(result: false),
                          child: Text(
                            '取消',
                            style: TextStyle(
                              color: colorScheme.outline,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => Get.back(result: true),
                          child: const Text('确定'),
                        ),
                      ],
                    );
                  },
                );
                if (isDelete == null || !isDelete) {
                  return;
                }
                SmartDialog.showLoading(msg: '删除中...');
                final res = await VideoHttp.replyDel(
                  type: item.type.toInt(),
                  oid: item.oid.toInt(),
                  rpid: item.id.toInt(),
                );
                SmartDialog.dismiss();
                if (res.isSuccess) {
                  SmartDialog.showToast('删除成功');
                  onDelete();
                } else {
                  SmartDialog.showToast('删除失败, $res');
                }
              },
              minLeadingWidth: 0,
              leading: Icon(Icons.delete_outlined, color: errorColor, size: 19),
              title: Text('删除', style: style.copyWith(color: errorColor)),
            ),
          if (ownerMid == Int64.ZERO && author > 0)
            ListTile(
              onTap: () {
                Get.back();
                Pref.setBlackMid(author.toInt());
                onDelete();
                SmartDialog.showToast('屏蔽成功');
              },
              minLeadingWidth: 0,
              leading: Icon(Icons.block, color: errorColor, size: 19),
              title: Text('屏蔽', style: style.copyWith(color: errorColor)),
            )
          else if (ownerMid > 0)
            ListTile(
              onTap: () {
                Get.back();
                final oid = item.oid;
                final rpid = item.id;
                autoWrapReportDialog(
                  context,
                  ReportOptions.commentReport,
                  mid: author.toInt,
                  onRemove: onDelete,
                  withContent: ReportOptions.withContentReply,
                  contentRequired: ReportOptions.contentRequiredReply,
                  reportUrl:
                      'https://www.bilibili.com/h5/comment/report?oid=$oid&pageType=${item.type}&rpid=$rpid&platform=android&build=8430300&${ThemeUtils.themeUrl(colorScheme.isDark)}',
                  (reasonType, reasonDesc, banUid) async {
                    final res = await ReplyHttp.report(
                      rpid: rpid,
                      oid: oid,
                      reasonType: reasonType,
                      reasonDesc: reasonDesc,
                      banUid: banUid,
                    );
                    if (res.isSuccess) {
                      onDelete();
                    }
                    return res;
                  },
                );
              },
              minLeadingWidth: 0,
              leading: Icon(Icons.error_outline, color: errorColor, size: 19),
              title: Text('举报', style: style.copyWith(color: errorColor)),
            ),
          if (author > 0)
            ListTile(
              onTap: () {
                final mid = author.toInt();
                final rawName = item.authorName.trim();
                final name = rawName.isEmpty ? 'UID:$mid' : rawName;
                final mids = Map<int, String>.from(Pref.replyBlockedMids);
                mids[mid] = name;
                Pref.replyBlockedMids = mids;
                ReplyGrpc.replyBlockedMids = mids;
                Get.back();
                SmartDialog.showToast('已屏蔽 $name');
              },
              minLeadingWidth: 0,
              leading: const Icon(Icons.person_off_outlined, size: 19),
              title: Text('屏蔽用户', style: style),
            ),
          if (replyLevel == 1 && !isSubReply && ownerMid == upMid)
            ListTile(
              onTap: () {
                Get.back();
                onToggleTop?.call(item);
              },
              minLeadingWidth: 0,
              leading: const Icon(Icons.vertical_align_top, size: 19),
              title: Text(
                '${replyItem.replyControl.isUpTop ? '取消' : ''}置顶',
                style: style,
              ),
            ),
          ListTile(
            onTap: () {
              Get.back();
              Utils.copyText(message);
            },
            minLeadingWidth: 0,
            leading: const Icon(Icons.copy_all_outlined, size: 19),
            title: Text('复制全部', style: style),
          ),
          ListTile(
            onTap: () {
              Get.back();
              showDialog(
                context: context,
                builder: (context) => Dialog(
                  child: Padding(
                    padding: const .symmetric(horizontal: 20, vertical: 16),
                    child: SingleChildScrollView(
                      child: SelectionText(
                        message,
                        style: const TextStyle(fontSize: 15, height: 1.7),
                        contextMenuBuilder: _filterMenuBuilder,
                      ),
                    ),
                  ),
                ),
              );
            },
            minLeadingWidth: 0,
            leading: const Icon(Icons.copy_outlined, size: 19),
            title: Text('自由复制', style: style),
          ),
          ListTile(
            onTap: () {
              Get.back();
              SavePanel.toSavePanel(
                upMid: upMid,
                item: item,
              );
            },
            minLeadingWidth: 0,
            leading: const Icon(Icons.save_alt, size: 19),
            title: Text('保存评论', style: style),
          ),
          if (chain != null && chain.length > 1 && chain.last.id == item.id)
            ListTile(
              onTap: () {
                Get.back();
                SavePanel.toSavePanel(upMid: upMid, item: chain);
              },
              minLeadingWidth: 0,
              leading: const Icon(Icons.account_tree_outlined, size: 19),
              title: Text('保存评论链', style: style),
            ),
          if (kDebugMode || (ownerMid > 0 && author == ownerMid))
            ListTile(
              onTap: () {
                Get.back();
                onCheckReply?.call(item);
              },
              minLeadingWidth: 0,
              leading: const Icon(CustomIcons.shield_reply, size: 19),
              title: Text('检查评论', style: style),
            ),
        ],
      ),
    );
  }

  static Widget _filterMenuBuilder(
    BuildContext context,
    SelectableRegionState state,
    String? selectedText,
  ) {
    final items = state.contextMenuButtonItems;
    if (selectedText != null && selectedText.isNotEmpty) {
      // 插入到第四个位置（索引3），即在"复制"、"全选"、"分享"等系统默认项之后
      // 这样在 Android 上可以让"加入过滤"更优先显示，减少被折叠的概率
      final insertIndex = items.length >= 3 ? 3 : items.length;
      items.insert(
        insertIndex,
        ContextMenuButtonItem(
          onPressed: () {
            state.hideToolbar();
            final escapedText = RegExp.escape(selectedText);

            showConfirmDialog(
              context: context,
              title: const Text('是否将以下内容加入评论过滤：'),
              content: Text(
                escapedText,
                style: const TextStyle(
                  color: Colors.green,
                  fontWeight: .bold,
                ),
              ),
              onConfirm: () async {
                final currentStored = Pref.banWordForReply;
                // 检查是否已存在（按行分割检查）
                final existingKeywords = FilterPatternCompiler.parseStoredRules(
                  currentStored,
                );
                if (existingKeywords.contains(escapedText)) {
                  SmartDialog.showToast('该关键词已在过滤列表中');
                  return;
                }
                final newStored = [...existingKeywords, escapedText].join('\n');
                final CompiledFilterPattern compiled;
                try {
                  compiled = FilterPatternCompiler.compileStored(newStored);
                } on FilterPatternException catch (error) {
                  SmartDialog.showToast(error.message);
                  return;
                }
                await GStorage.setting.put(
                  SettingBoxKey.banWordForReply,
                  compiled.storedValue,
                );
                ReplyGrpc.replyRegExp = compiled;
                ReplyGrpc.enableFilter = compiled.isEnabled;
                SmartDialog.showToast('已保存');
              },
            );
          },
          label: '加入过滤',
        ),
      );
    }
    addOpenOrSearchSelectionMenuItem(state, items, selectedText);
    return AdaptiveTextSelectionToolbar.buttonItems(
      buttonItems: items,
      anchors: state.contextMenuAnchors,
    );
  }
}
