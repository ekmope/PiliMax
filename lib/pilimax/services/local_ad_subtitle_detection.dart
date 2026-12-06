part of 'local_ad_detector.dart';

enum _CaptionRole {
  sponsor,
  credit,
  action,
  offer,
  pitch,
  adEnd,
  resume,
  topicReturn,
  signOff,
}

typedef _Caption = ({
  LocalAdSubtitle line,
  String text,
  Set<_CaptionRole> roles,
});

const _captionWrapMs = 1500;
const _continuousCaptionMs = 8000;
const _firmBoundaryToleranceMs = 3000;

final _captionClauses = RegExp(r'[。！？!?；;\n]+');
final _captionNegation = RegExp(
  r'(?:没有|不接受|并非|不含|不是|拒绝|从未).{0,8}(?:广告|赞助|商单|推广)'
  r'|(?:别|不要|无需|不建议|请勿|用不着).{0,8}(?:购买|下单|点击|领券|输入|试用)'
  r"|\b(?:not sponsored|no sponsorship|don't buy|do not click)\b",
);
final _captionQuotation = RegExp(
  r'(?:原话|举例|引用|假设|照着念|文案模板|示范).{0,16}(?:广告|赞助|商单)'
  r'|(?:广告词|商业文案|赞助声明).{0,12}(?:示例|示范|举例|模板|原话)'
  r'|^\s*[“「『"].{0,26}(?:赞助|广告|冠名)',
);
final _captionUpcomingEnd = RegExp(
  r'(?:距离|等到|等这段).{0,8}(?:广告|赞助环节).{0,3}(?:结束|完毕)'
  r'|(?:广告|赞助环节).{0,3}(?:结束|完毕)前'
  r'|\b(?:before|until) the end of (?:the )?(?:ad|sponsor segment)\b',
);
final _captionRolePatterns = <_CaptionRole, RegExp>{
  .sponsor: RegExp(
    r'(?:本期|这期|本段|这段|本节目|本视频|今天这个)(?:视频|节目|内容|影片)?'
    r'.{0,9}(?:由.{1,24}(?:赞助|冠名)|的赞助方|的赞助商|是.{0,6}(?:广告|商单))'
    r'|(?:这次|本次|这期|本期).{0,8}(?:和|跟|与).{1,20}(?:商业合作|品牌合作|合作(?:带来|推出)?)'
    r'|(?:接下来|下面|中间插播).{0,10}(?:一段广告|广告时间|品牌广告|进入广告|恰饭时间)'
    r'|(?:这段是广告|接下来是广告|本期视频有赞助|本期赞助商是)'
    r'|(?:今天|本期|这期|这次)(?:的|节目|视频)?.{0,3}(?:赞助商|赞助品牌)(?:是|为)'
    r'|\b(?:sponsored by|paid sponsorship|paid promotion)\b',
  ),
  .credit: RegExp(
    r'(?:感谢|鸣谢|多谢).{1,28}(?:赞助|冠名|对.{0,10}的支持)'
    r'|(?:多亏|承蒙).{1,18}(?:提供|资助)'
    r'|\bthanks to our sponsor\b',
  ),
  .action: RegExp(
    r'(?:点击|打开|扫描|扫一下|前往|访问).{0,12}(?:链接|二维码|商品页|主页|官网|店铺)'
    r'|(?:评论区|置顶|简介|描述).{0,12}(?:链接|下单|购买|领取|领券|优惠)'
    r'|(?:输入|使用|兑换).{0,10}(?:优惠码|折扣码|推广码|兑换码)'
    r'|(?:现在|立即|赶紧|直接|记得|可以).{0,8}(?:抢购|下单|领券|试用)'
    r'|\b(?:click the link|link in (?:the )?description|use (?:my |our |the )?(?:discount|promo) code)\b',
  ),
  .offer: RegExp(
    r'专属折扣|领券|领取.{0,7}(?:优惠|券)|优惠码|折扣码|优惠券|立减'
    r'|(?:试用|体验).{0,8}(?:免费|限时)|(?:免费|限时).{0,8}(?:试用|体验|领)'
    r'|(?:到手|额外再减|仅售|只需).{0,5}[0-9]+\s*(?:元|块|折|%|％)'
    r'|\b(?:free trial|promo code|discount code|percent off)\b',
  ),
  .pitch: RegExp(
    r'首次下单|新用户|限量福利|活动价|包邮|赠送|正品保障|官方旗舰店'
    r'|(?:提供|支持|自带).{0,6}(?:服务|保障|售后)|\b(?:free shipping|special offer)\b',
  ),
  .adEnd: RegExp(
    r'(?:广告|恰饭|赞助环节).{0,3}(?:结束|完毕|就到这|播完)'
    r'|\b(?:end of (?:the )?(?:ad|sponsor segment)|that was our sponsor)\b',
  ),
  .resume: RegExp(
    r'(?:回到|回归|继续)(?:刚才的?|我们今天的?)?(?:正题|正片|正文|节目|话题|故事|主线|视频)'
    r'|接着刚才说|言归正传|接下来(?:聊|说)回'
    r'|\bback to (?:the |our )?(?:video|story|topic|episode)\b',
  ),
  .topicReturn: RegExp(
    r'^(?:那|好了|那么|现在|接下来)?[,，、 ]*(?:说回|讲回)(?:前面|刚才|刚刚)'
    r'|^(?:好了|接下来|那么)[,， ]*我们继续(?:往下看|讲下去)',
  ),
  .signOff: RegExp(
    r'(?:感谢|谢谢)(?:大家|你们)?(?:观看|看到这里|收看)|我们下期再见|本期节目到此'
    r'|\b(?:thanks for watching|see you next time)\b',
  ),
};

Set<_CaptionRole> _classifyCaption(String text) {
  final roles = <_CaptionRole>{};
  for (final clause in text.split(_captionClauses)) {
    if (_captionNegation.hasMatch(clause) ||
        _captionQuotation.hasMatch(clause)) {
      continue;
    }
    for (final MapEntry(key: role, value: pattern)
        in _captionRolePatterns.entries) {
      if (role == .adEnd && _captionUpcomingEnd.hasMatch(clause)) continue;
      if (pattern.hasMatch(clause)) roles.add(role);
    }
  }
  return roles;
}

extension on Set<_CaptionRole> {
  bool has(_CaptionRole role) => contains(role);
}

bool _isCaptionAnchor(Set<_CaptionRole> roles) =>
    roles.has(.sponsor) || roles.has(.credit);

bool _isCaptionPromotion(Set<_CaptionRole> roles) =>
    roles.has(.action) || roles.has(.offer) || roles.has(.pitch);

bool _isCaptionBoundary(Set<_CaptionRole> roles) =>
    roles.has(.adEnd) || roles.has(.resume) || roles.has(.signOff);

List<_Caption> _prepareCaptions(
  Iterable<LocalAdSubtitle> subtitles,
  int durationMs,
) {
  final lines =
      subtitles
          .where(
            (line) =>
                line.startMs >= 0 &&
                line.endMs > line.startMs &&
                line.endMs <= durationMs,
          )
          .toSet()
          .toList()
        ..sort((a, b) {
          final start = a.startMs.compareTo(b.startMs);
          return start == 0 ? a.endMs.compareTo(b.endMs) : start;
        });
  final captions = <_Caption>[];
  for (final line in lines) {
    final text = LocalAdDetector._normalize(line.text);
    if (text.isNotEmpty) {
      captions.add((line: line, text: text, roles: _classifyCaption(text)));
    }
  }
  final splitNegation = RegExp(r'(?:不要|没有|并非|不建议|请勿|拒绝)$');
  var quotedUntilMs = -1;
  for (var index = 0; index < captions.length; index++) {
    final caption = captions[index];
    if (_captionQuotation.hasMatch(caption.text)) {
      quotedUntilMs = caption.line.endMs + 12000;
    }
    if (index + 1 < captions.length) {
      final next = captions[index + 1];
      final gap = next.line.startMs - caption.line.endMs;
      if (gap >= 0 && gap <= _captionWrapMs) {
        if (splitNegation.hasMatch(caption.text) &&
            _captionNegation.hasMatch(caption.text + next.text)) {
          next.roles.clear();
        } else {
          final joined = {
            ..._classifyCaption(caption.text + next.text),
            ..._classifyCaption('${caption.text} ${next.text}'),
          };
          caption.roles.addAll(joined.difference(next.roles));
        }
      }
    }
    if (caption.line.startMs <= quotedUntilMs) {
      caption.roles.clear();
    }
  }
  return captions;
}

Iterable<LocalAdCandidate> _detectSubtitleAds({
  required Iterable<LocalAdSubtitle> subtitles,
  required Iterable<LocalAdChapter> chapters,
  required Iterable<LocalAdCandidate> danmakuBoundaries,
  required int durationMs,
  Iterable<int> arrivalMs = const [],
  String title = '',
}) sync* {
  final captions = _prepareCaptions(subtitles, durationMs);
  if (captions.isEmpty) return;
  final titleText = LocalAdDetector._normalize(title);
  final review = RegExp(r'开箱|测评|评测|好物推荐|课程|教学|教程').hasMatch(titleText);
  final candidates = <LocalAdCandidate>[];
  for (var index = 0; index < captions.length; index++) {
    final opening = captions[index];
    if (!_isCaptionAnchor(opening.roles)) continue;
    final startMs = opening.line.startMs;
    final promotion = <_Caption>[];
    var discontinuity = false;
    var previous = opening;
    int? observedEnd;
    var explicitAdEnd = false;
    var clearReturn = false;
    var rows = 1;
    var boundaryLimit = (startMs + 240000).clamp(0, durationMs);
    for (var i = index + 1; i < captions.length; i++) {
      final cue = captions[i];
      if (cue.line.startMs > boundaryLimit) break;
      if (_isCaptionAnchor(cue.roles)) {
        if (i == index + 1 &&
            cue.line.startMs - opening.line.endMs <= _captionWrapMs) {
          continue;
        }
        boundaryLimit = cue.line.startMs;
        break;
      }
      final gap = cue.line.startMs - previous.line.endMs;
      discontinuity |= gap > _continuousCaptionMs;
      rows++;
      final returnsAfterOffer =
          cue.roles.has(.topicReturn) &&
          promotion.isNotEmpty &&
          cue.line.startMs - promotion.last.line.endMs <= 5000;
      if (cue.roles.has(.adEnd) ||
          cue.roles.has(.resume) ||
          returnsAfterOffer ||
          (cue.roles.has(.signOff) &&
              promotion.length >= 2 &&
              gap <= _continuousCaptionMs)) {
        explicitAdEnd = cue.roles.has(.adEnd);
        clearReturn = explicitAdEnd || cue.roles.has(.resume);
        observedEnd = gap > _continuousCaptionMs && promotion.length >= 2
            ? promotion.last.line.endMs
            : cue.line.startMs;
        break;
      }
      if (_isCaptionPromotion(cue.roles)) promotion.add(cue);
      previous = cue;
    }
    final strongStart = opening.roles.has(.sponsor);
    final distinctPromotion = promotion.map((cue) => cue.text).toSet().length;
    final hasAction = promotion.any((cue) => cue.roles.has(.action));
    final lastAdCue = promotion.lastOrNull?.line.endMs ?? opening.line.endMs;
    var endMs = observedEnd;
    var verifiedEnd = observedEnd != null && clearReturn;
    var uncertainEnd = false;
    if (endMs == null && promotion.isNotEmpty) {
      final supportedEnds = <int>[];
      for (final chapter in chapters) {
        if ((chapter.startMs - startMs).abs() <= 5000 &&
            chapter.endMs >= lastAdCue &&
            chapter.endMs - lastAdCue <= 12000 &&
            chapter.endMs <= boundaryLimit) {
          supportedEnds.add(chapter.endMs);
        }
      }
      for (final segment in danmakuBoundaries) {
        if ((segment.startMs - startMs).abs() <= 12000 &&
            segment.endMs >= lastAdCue &&
            segment.endMs - lastAdCue <= 20000 &&
            segment.endMs <= boundaryLimit) {
          if (segment.autoEligible) supportedEnds.add(segment.endMs);
          endMs ??= segment.endMs;
        }
      }
      if (supportedEnds.isNotEmpty) {
        supportedEnds.sort();
        endMs = supportedEnds.first;
        uncertainEnd =
            supportedEnds.last - supportedEnds.first > _firmBoundaryToleranceMs;
        verifiedEnd = !uncertainEnd;
      } else {
        endMs ??= arrivalMs
            .where(
              (time) =>
                  time >= lastAdCue &&
                  time - lastAdCue <= _continuousCaptionMs &&
                  time <= boundaryLimit,
            )
            .firstOrNull;
        if (distinctPromotion >= 2 || endMs != null) {
          endMs ??= lastAdCue;
        }
      }
    }
    if (endMs == null ||
        (review && !strongStart && !explicitAdEnd) ||
        (promotion.isEmpty && !(strongStart && explicitAdEnd))) {
      continue;
    }
    final length = endMs - startMs;
    final explicitSequence = explicitAdEnd && strongStart && hasAction;
    final sustained =
        rows >= 4 &&
        distinctPromotion >= 2 &&
        hasAction &&
        (strongStart || distinctPromotion >= 3) &&
        length >= 10000;
    candidates.add((
      startMs: startMs,
      endMs: endMs,
      source: .subtitle,
      autoEligible:
          verifiedEnd &&
          !uncertainEnd &&
          !discontinuity &&
          length <= 120000 &&
          (explicitSequence || sustained),
    ));
  }
  yield* candidates;
  if (!review) yield* _findCaptionOnlyPromotions(captions, candidates);
}

Iterable<LocalAdCandidate> _findCaptionOnlyPromotions(
  List<_Caption> captions,
  List<LocalAdCandidate> detected,
) sync* {
  final cluster = <_Caption>[];
  LocalAdCandidate? finish() {
    if (cluster.length < 2) return null;
    final startMs = cluster.first.line.startMs;
    final endMs = cluster.last.line.endMs;
    final roles = cluster.expand((cue) => cue.roles).toSet();
    if (!roles.has(.action) ||
        !roles.has(.offer) ||
        endMs - startMs < 6000 ||
        cluster.map((cue) => cue.text).toSet().length < 2 ||
        detected.any((item) => startMs < item.endMs && item.startMs < endMs)) {
      return null;
    }
    return (
      startMs: startMs,
      endMs: endMs,
      source: .subtitle,
      autoEligible: false,
    );
  }

  for (final caption in captions) {
    if (cluster.isNotEmpty &&
        (_isCaptionAnchor(caption.roles) ||
            _isCaptionBoundary(caption.roles) ||
            caption.line.startMs - cluster.last.line.endMs > 16000)) {
      if (finish() case final candidate?) yield candidate;
      cluster.clear();
    }
    if (_isCaptionPromotion(caption.roles)) cluster.add(caption);
  }
  if (finish() case final candidate?) yield candidate;
}
