import 'dart:math' as math;

import 'package:PiliMax/models_new/video/video_detail/episode.dart' as ugc;
import 'package:flutter/widgets.dart';

const double _kTopPadding = 7;
const double _kBottomPadding = 100;

const double _kItemHeight = 112;
const double _kMultiItemHeight = 167;

double adjustScrollOffset({
  double extent = _kItemHeight,
  required double offset,
  required double remain,
  required double viewportDimension,
  bool isReversed = false,
}) {
  if (isReversed) {
    final total = offset + extent;
    if (total >= viewportDimension) {
      return total - viewportDimension;
    } else if (total < viewportDimension) {
      return 0.0;
    }
  }
  final total = remain + extent;
  if (total < viewportDimension) {
    return math.max(0.0, offset - viewportDimension + total);
  }
  return offset;
}

double calcItemHeight(ugc.BaseEpisodeItem episode) {
  if (episode is ugc.EpisodeItem && (episode.pages?.length ?? 0) > 1) {
    return _kMultiItemHeight; // 110 + 2 + 10 + 45
  }
  return _kItemHeight;
}

(double height, double offset, double remain) calcItemOffset({
  required int index,
  required List<ugc.BaseEpisodeItem> episodes,
  bool isReversed = false,
  double topPadding = _kTopPadding,
  double bottomPadding = _kBottomPadding,
}) {
  if (episodes.isEmpty || index < 0 || index >= episodes.length) {
    return (_kItemHeight, 0.0, 0.0);
  }
  double offset = 0;
  for (var i = 0; i < index; i++) {
    offset += calcItemHeight(episodes[i]);
  }
  double remain = 0;
  for (var i = index + 1; i < episodes.length; i++) {
    remain += calcItemHeight(episodes[i]);
  }
  return (
    calcItemHeight(episodes[index]),
    offset + (isReversed ? bottomPadding : topPadding),
    remain + (isReversed ? topPadding : bottomPadding),
  );
}

(double offset, double remain) calcFixedItemOffset({
  required int index,
  required int itemCount,
  double extent = _kItemHeight,
  bool isReversed = false,
  double topPadding = _kTopPadding,
  double bottomPadding = _kBottomPadding,
}) {
  if (itemCount <= 0 || index < 0 || index >= itemCount) {
    return (0.0, 0.0);
  }
  double offset = extent * index;
  final remain = (itemCount - index - 1) * extent;
  return (
    offset + (isReversed ? bottomPadding : topPadding),
    remain + (isReversed ? topPadding : bottomPadding),
  );
}

const double kPageItemExtent = 150;

double calcPageItemOffset({
  required int index,
  required int itemCount,
  double extent = kPageItemExtent,
  double itemExtent = kPageItemExtent,
  required double viewportDimension,
}) {
  if (itemCount <= 0 || index <= 0 || !viewportDimension.isFinite) {
    return 0.0;
  }
  index = math.min(index, itemCount - 1);
  final halfExtent = itemExtent / 2.0;
  final offset = math.max(0.0, index * itemExtent - halfExtent);
  final remain = (itemCount - index - 1) * extent;
  final total = remain + extent + halfExtent;
  if (total < viewportDimension) {
    return math.max(0.0, offset - viewportDimension + total);
  }
  return offset;
}

double calcPageItemOffsetSeparated({
  required int index,
  required int itemCount,
  required double extent,
  required double separator,
  double itemExtent = kPageItemExtent,
  required double viewportDimension,
}) {
  if (itemCount <= 0 || index <= 0 || !viewportDimension.isFinite) {
    return 0.0;
  }
  index = math.min(index, itemCount - 1);
  final totalExtent = extent + separator;
  final halfExtent = extent / 2.0;
  final offset = math.max(
    0.0,
    index * totalExtent - halfExtent,
  );
  final remain = (itemCount - index - 1) * totalExtent;
  final total = remain + extent + halfExtent;
  if (total < viewportDimension) {
    return math.max(0.0, offset - viewportDimension + total);
  }
  return offset;
}

mixin ScrollOffsetMixin<T extends StatefulWidget> on State<T> {
  int get itemIndex;
  int get itemCount;
  ScrollController get scrollController;

  double get scrollTopPadding => _kTopPadding;
  double get scrollBottomPadding => _kBottomPadding;

  void jumpToCurrent() {
    if (!mounted ||
        itemCount <= 0 ||
        itemIndex < 0 ||
        itemIndex >= itemCount ||
        !scrollController.hasClients ||
        scrollController.positions.length != 1) {
      return;
    }

    final position = scrollController.positions.single;
    final (double offset, double remain) = calcFixedItemOffset(
      index: itemIndex,
      itemCount: itemCount,
      topPadding: scrollTopPadding,
      bottomPadding: scrollBottomPadding,
    );
    final adjustOffset = adjustScrollOffset(
      offset: offset,
      remain: remain,
      viewportDimension: position.viewportDimension,
    ).clamp(position.minScrollExtent, position.maxScrollExtent).toDouble();
    position.jumpTo(adjustOffset);
  }
}

double calcItemCenteredOffset({
  required int index,
  required int itemCount,
  required double extent,
  required double viewportDimension,
  double padding = 0.0,
}) {
  if (index <= 0) return 0.0;
  final halfExtent = extent / 2.0;
  final halfViewport = viewportDimension / 2;
  final offset = math.max(
    0.0,
    index * extent + padding + halfExtent - halfViewport,
  );
  final remain = (itemCount - index - 1) * extent + padding;
  final total = remain + halfViewport + halfExtent;
  if (total < viewportDimension) {
    return math.max(0.0, offset - viewportDimension + total);
  }
  return offset;
}
