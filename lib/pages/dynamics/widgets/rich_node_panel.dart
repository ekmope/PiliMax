import 'dart:io' show Platform;

import 'package:PiliMax/utils/extension/theme_ext.dart';
import 'package:PiliMax/common/widgets/emote_tooltip.dart';
import 'package:PiliMax/common/style.dart';
import 'package:PiliMax/common/widgets/gesture/tap_gesture_recognizer.dart';
import 'package:PiliMax/common/widgets/image/network_img_layer.dart';
import 'package:PiliMax/common/widgets/image_grid/image_grid_view.dart';
import 'package:PiliMax/http/dynamics.dart';
import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/http/search.dart';
import 'package:PiliMax/models/common/image_preview_type.dart' show SourceModel;
import 'package:PiliMax/models/dynamics/result.dart';
import 'package:PiliMax/pages/article/view.dart';
import 'package:PiliMax/pages/dynamics/widgets/vote.dart';
import 'package:PiliMax/utils/page_utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

// 富文本
TextSpan? richNode(
  BuildContext context, {
  required ThemeData theme,
  required int floor,
  required bool isDetail,
  required bool isSave,
  required DynamicItemModel item,
}) {
  try {
    late final style = TextStyle(color: theme.colorScheme.primary);
    List<InlineSpan> spanChildren = [];

    final moduleDynamic = item.modules.moduleDynamic;
    final opus = moduleDynamic?.major?.opus;
    TextSpan contentSpan({String? text, TextStyle? textStyle}) {
      return TextSpan(
        children: [
          if (text != null) TextSpan(text: text, style: textStyle),
          ...spanChildren,
          if (opus?.redirect ?? false)
            TextSpan(
              text: '\n${DynamicOpusModel.redirectText}',
              style: style,
              recognizer: NoDeadlineTapGestureRecognizer()
                ..onTap = () =>
                    ArticlePage.toArticlePage(id: item.idStr, type: .opus),
            ),
        ],
        style: const TextStyle(height: 1.65),
      );
    }

    List<RichTextNodeItem>? richTextNodes;
    if (moduleDynamic?.desc case final desc?) {
      richTextNodes = desc.richTextNodes;
      if (richTextNodes == null || richTextNodes.isEmpty) {
        return contentSpan(text: desc.text);
      }
    } else if (opus case DynamicOpusModel(
      :final title,
      :final summary,
    )) {
      // 动态页面 richTextNodes 层级可能与主页动态层级不同
      richTextNodes = summary?.richTextNodes;
      if (title != null && title.isNotEmpty) {
        if (richTextNodes == null || richTextNodes.isEmpty) {
          return contentSpan(
            text: title,
            textStyle: TextStyle(fontWeight: Theme.of(context).bold),
          );
        } else {
          spanChildren.add(
            TextSpan(
              text: '$title\n',
              style: TextStyle(fontWeight: Theme.of(context).bold),
            ),
          );
        }
      }
    }

    if (richTextNodes == null || richTextNodes.isEmpty) {
      return (opus?.redirect ?? false) ? contentSpan() : null;
    } else {
      for (var nodeIndex = 0; nodeIndex < richTextNodes.length; nodeIndex++) {
        final currentNodeIndex = nodeIndex;
        final i = richTextNodes[nodeIndex];
        switch (i.type) {
          case 'RICH_TEXT_NODE_TYPE_TEXT':
            spanChildren.add(TextSpan(text: i.origText));
            break;
          // 表情
          case 'RICH_TEXT_NODE_TYPE_EMOJI' when (i.emoji != null):
            final size = i.emoji!.size * 20.0;
            Widget child = NetworkImgLayer(
              src: i.emoji!.url,
              type: .emote,
              width: size,
              height: size,
            );
            if (floor == 1 && isDetail && !isSave) {
              child = emoteTooltipBuilder(
                triggerMode: .tap,
                url: i.emoji!.url,
                emote: i.origText,
                jumpUrl: i.emoji!.jumpUrl,
                colorScheme: theme.colorScheme,
                child: child,
              );
            }
            spanChildren.add(
              WidgetSpan(child: child),
            );
            break;
          // @用户
          case 'RICH_TEXT_NODE_TYPE_AT':
            spanChildren.add(
              TextSpan(
                text: '${spanChildren.isNotEmpty ? ' ' : ''}${i.text}',
                style: style,
                recognizer: NoDeadlineTapGestureRecognizer()
                  ..onTap = () => Get.toNamed('/member?mid=${i.rid}'),
              ),
            );
            break;
          // 话题
          case 'RICH_TEXT_NODE_TYPE_TOPIC':
            spanChildren.add(
              TextSpan(
                text: i.origText,
                style: style,
                recognizer: NoDeadlineTapGestureRecognizer()
                  ..onTap = () => Get.toNamed(
                    '/searchResult',
                    parameters: {
                      'keyword': i.origText!.substring(
                        1,
                        i.origText!.length - 1,
                      ),
                    },
                  ),
              ),
            );
            break;
          // 网页链接
          case 'RICH_TEXT_NODE_TYPE_WEB':
            final hasLink = i.jumpUrl?.isNotEmpty ?? false;
            spanChildren
              ..add(
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Icon(
                    Icons.link,
                    size: 20,
                    color: theme.colorScheme.primary,
                  ),
                ),
              )
              ..add(
                TextSpan(
                  text: i.text,
                  style: style,
                  recognizer: hasLink
                      ? (NoDeadlineTapGestureRecognizer()
                          ..onTap = () => PageUtils.handleWebview(i.jumpUrl!))
                      : null,
                ),
              );
            break;
          // 投票
          case 'RICH_TEXT_NODE_TYPE_VOTE':
            spanChildren
              ..add(
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Icon(
                    size: 20,
                    Icons.bar_chart_rounded,
                    color: theme.colorScheme.primary,
                  ),
                ),
              )
              ..add(
                TextSpan(
                  text: '投票：${i.text}',
                  style: style,
                  recognizer: NoDeadlineTapGestureRecognizer()
                    ..onTap = () {
                      final dynIdStr = item.basic?.commentIdStr;
                      final dynId = dynIdStr != null
                          ? int.tryParse(dynIdStr)
                          : null;
                      showVoteDialog(
                        context,
                        int.parse(i.rid!),
                        dynamicId: dynId,
                      );
                    },
                ),
              );
            break;
          // 抽奖
          case 'RICH_TEXT_NODE_TYPE_LOTTERY':
            spanChildren
              ..add(
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Icon(
                    Icons.redeem_rounded,
                    size: 16,
                    color: theme.colorScheme.primary,
                  ),
                ),
              )
              ..add(
                TextSpan(
                  text: '${i.origText} ',
                  style: style,
                  recognizer: NoDeadlineTapGestureRecognizer()
                    ..onTap = () => Get.toNamed(
                      '/webview',
                      parameters: {
                        'url':
                            'https://www.bilibili.com/h5/lottery/result?business_id=${item.idStr}',
                      },
                    ),
                ),
              );
            break;
          case 'RICH_TEXT_NODE_TYPE_GOODS':
            spanChildren
              ..add(
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Icon(
                    Icons.shopping_bag_outlined,
                    size: 16,
                    color: theme.colorScheme.primary,
                  ),
                ),
              )
              ..add(
                TextSpan(
                  text: '${i.text} ',
                  style: style,
                  recognizer: i.jumpUrl == null
                      ? null
                      : (NoDeadlineTapGestureRecognizer()
                          ..onTap = () => PageUtils.handleWebview(i.jumpUrl!)),
                ),
              );
            break;
          // 投稿
          case 'RICH_TEXT_NODE_TYPE_BV':
            spanChildren
              ..add(
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Icon(
                    Icons.play_circle_outline_outlined,
                    size: 16,
                    color: theme.colorScheme.primary,
                  ),
                ),
              )
              ..add(
                TextSpan(
                  text: '${i.text} ',
                  style: style,
                  recognizer: NoDeadlineTapGestureRecognizer()
                    ..onTap = () async {
                      try {
                        final res = await SearchHttp.ab2cWithDimension(
                          bvid: i.rid,
                        );
                        final cid = res?.cid;
                        if (cid != null) {
                          PageUtils.toVideoPage(
                            bvid: i.rid,
                            cid: cid,
                            dimension: res!.dimension,
                            title: res.title,
                          );
                        }
                      } catch (err) {
                        SmartDialog.showToast(err.toString());
                      }
                    },
                ),
              );
            break;
          case 'RICH_TEXT_NODE_TYPE_VIEW_PICTURE':
            if (i.pics?.isNotEmpty == true) {
              spanChildren
                ..add(const TextSpan(text: '\n'))
                ..add(
                  WidgetSpan(
                    child: ImageGridView(
                      fullScreen: true,
                      heroTag: item.idStr == null
                          ? null
                          : 'dynamic:${item.idStr}:rich:$currentNodeIndex',
                      picArr: i.pics!
                          .map(
                            (item) => ImageModel(
                              url: item.src ?? '',
                              width: item.width,
                              height: item.height,
                            ),
                          )
                          .toList(),
                    ),
                  ),
                );
            } else {
              spanChildren.add(
                TextSpan(
                  text: i.text,
                  style: style,
                  recognizer: NoDeadlineTapGestureRecognizer()
                    ..onTap = () {
                      void onView(List<OpusPicModel> list) {
                        final heroScope = item.idStr == null
                            ? null
                            : 'dynamic:${item.idStr}:rich:$currentNodeIndex';
                        PageUtils.imageView(
                          imgList: list
                              .map(
                                (e) => SourceModel(
                                  url: e.src!,
                                  width: e.width?.toInt(),
                                  height: e.height?.toInt(),
                                  isLongPic:
                                      ((e.height ?? 0) / (e.width ?? 1)) >
                                      Style.imgMaxRatio,
                                ),
                              )
                              .toList(),
                          heroScope: heroScope,
                        );
                      }

                      if (i.pics?.isNotEmpty == true) {
                        onView(i.pics!);
                        return;
                      }
                      if (i.dynPic?.isNotEmpty == true) {
                        onView(i.dynPic!);
                        return;
                      }

                      DynamicsHttp.dynPic(i.rid).then((res) {
                        if (res case Success(:final response)) {
                          if (Platform.isAndroid) {
                            i.pics = response;
                          } else {
                            i.dynPic = response;
                          }
                          if (response != null && response.isNotEmpty) {
                            onView(response);
                          }
                        } else {
                          res.toast();
                        }
                      });
                    },
                ),
              );
            }
            break;
          case 'RICH_TEXT_NODE_TYPE_OGV_SEASON':
            spanChildren
              ..add(
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Icon(
                    Icons.play_circle_outline_outlined,
                    size: 16,
                    color: theme.colorScheme.primary,
                  ),
                ),
              )
              ..add(
                TextSpan(
                  text: i.text,
                  style: style,
                  recognizer: i.jumpUrl == null
                      ? null
                      : (NoDeadlineTapGestureRecognizer()
                          ..onTap = () => PageUtils.handleWebview(i.jumpUrl!)),
                ),
              );
            break;
          default:
            spanChildren.add(
              TextSpan(
                text: i.text,
                style: style,
                recognizer: i.jumpUrl == null
                    ? null
                    : (NoDeadlineTapGestureRecognizer()
                        ..onTap = () => PageUtils.handleWebview(i.jumpUrl!)),
              ),
            );
            break;
        }
      }
      return contentSpan();
    }
  } catch (err) {
    if (kDebugMode) debugPrint('❌rich_node_panel err: $err');
    return null;
  }
}
