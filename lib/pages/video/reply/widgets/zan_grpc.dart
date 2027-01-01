import 'package:PiliMax/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:PiliMax/http/reply.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts.dart';
import 'package:PiliMax/utils/feed_back.dart';
import 'package:PiliMax/utils/num_utils.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

class ZanButtonGrpc extends StatelessWidget {
  const ZanButtonGrpc({
    super.key,
    required this.replyItem,
  });

  final ReplyInfo replyItem;
  static final swapButtons = ValueNotifier<bool>(Pref.swapReplyLikeDislike);
  // 同一条评论可能在列表、楼中楼或重建后的控件中出现。
  static final _processing = <($fixnum.Int64, $fixnum.Int64)>{};

  Future<void> onHateReply(
    BuildContext context, {
    required bool isLike,
    required bool isDislike,
  }) async {
    feedBack();
    final int oid = replyItem.oid.toInt();
    final int rpid = replyItem.id.toInt();
    final int action = isDislike ? 0 : 1;
    final res = await ReplyHttp.hateReply(
      type: replyItem.type.toInt(),
      action: action,
      oid: oid,
      rpid: rpid,
    );
    if (replyItem.oid.toInt() != oid || replyItem.id.toInt() != rpid) return;
    if (res.isSuccess) {
      if (context.mounted) SmartDialog.showToast(isDislike ? '取消踩' : '点踩成功');
      if (isDislike) {
        replyItem.replyControl.action = $fixnum.Int64.ZERO;
      } else {
        if (isLike) replyItem.like -= $fixnum.Int64.ONE;
        replyItem.replyControl.action = $fixnum.Int64.TWO;
      }
      if (context.mounted) {
        (context as Element).markNeedsBuild();
      }
    } else if (context.mounted) {
      res.toast();
    }
  }

  // 评论点赞
  Future<void> onLikeReply(
    BuildContext context, {
    required bool isLike,
    required bool isDislike,
  }) async {
    feedBack();
    final int oid = replyItem.oid.toInt();
    final int rpid = replyItem.id.toInt();
    // 1 已点赞 2 不喜欢 0 未操作
    final int action = isLike ? 0 : 1;
    final res = await ReplyHttp.likeReply(
      type: replyItem.type.toInt(),
      oid: oid,
      rpid: rpid,
      action: action,
    );
    if (replyItem.oid.toInt() != oid || replyItem.id.toInt() != rpid) return;
    if (res.isSuccess) {
      if (context.mounted) SmartDialog.showToast(isLike ? '取消赞' : '点赞成功');
      if (isLike) {
        replyItem
          ..like -= $fixnum.Int64.ONE
          ..replyControl.action = $fixnum.Int64.ZERO;
      } else {
        replyItem
          ..like += $fixnum.Int64.ONE
          ..replyControl.action = $fixnum.Int64.ONE;
      }
      if (context.mounted) {
        (context as Element).markNeedsBuild();
      }
    } else if (context.mounted) {
      res.toast();
    }
  }

  static void _toastNotLogin() {
    SmartDialog.showToast('账号未登录');
  }

  @override
  Widget build(BuildContext context) {
    final isLogin = Accounts.main.isLogin;
    final ThemeData theme = Theme.of(context);
    final action = replyItem.replyControl.action;
    final isLike = action == $fixnum.Int64.ONE;
    final isDislike = action == $fixnum.Int64.TWO;
    final outline = theme.colorScheme.outline;
    final primary = theme.colorScheme.primary;
    final ButtonStyle style = TextButton.styleFrom(
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
    );

    @pragma('vm:prefer-inline')
    Future<void> wrapProcessing(
      Future<void> Function(
        BuildContext context, {
        required bool isLike,
        required bool isDislike,
      })
      onLikeOrDislike,
    ) async {
      final key = (replyItem.oid, replyItem.id);
      if (!_processing.add(key)) return;
      try {
        await onLikeOrDislike(context, isLike: isLike, isDislike: isDislike);
      } finally {
        _processing.remove(key);
      }
    }

    final dislike = SizedBox(
      height: 32,
      child: TextButton(
        style: const ButtonStyle(
          visualDensity: .compact,
          tapTargetSize: .shrinkWrap,
          padding: WidgetStatePropertyAll(.zero),
          minimumSize: WidgetStatePropertyAll(.square(40)),
        ),
        onPressed: isLogin ? () => wrapProcessing(onHateReply) : _toastNotLogin,
        child: Icon(
          isDislike
              ? FontAwesomeIcons.solidThumbsDown
              : FontAwesomeIcons.thumbsDown,
          size: 16,
          color: isDislike ? primary : outline,
          semanticLabel: isDislike ? '已踩' : '点踩',
        ),
      ),
    );
    final like = SizedBox(
      height: 32,
      child: TextButton(
        style: style,
        onPressed: isLogin ? () => wrapProcessing(onLikeReply) : _toastNotLogin,
        child: Row(
          spacing: 4,
          children: [
            Icon(
              isLike
                  ? FontAwesomeIcons.solidThumbsUp
                  : FontAwesomeIcons.thumbsUp,
              size: 16,
              color: isLike ? primary : outline,
              semanticLabel: isLike ? '已赞' : '点赞',
            ),
            Text(
              NumUtils.numFormat(replyItem.like.toInt()),
              style: TextStyle(
                color: isLike ? primary : outline,
                fontSize: theme.textTheme.labelSmall!.fontSize,
              ),
            ),
          ],
        ),
      ),
    );
    return ValueListenableBuilder<bool>(
      valueListenable: swapButtons,
      builder: (context, swap, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: swap ? [like, dislike] : [dislike, like],
      ),
    );
  }
}
