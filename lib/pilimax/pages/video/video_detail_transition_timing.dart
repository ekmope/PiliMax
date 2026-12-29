import 'package:PiliMax/pilimax/pages/video/video_detail_back_progress.dart';
import 'package:flutter/animation.dart';

/// Shared timeline for the video detail Hero, route, entry skeleton and
/// skeleton-to-detail reveal.
///
/// 400 ms maps to 24, 36 and 48 refresh intervals at 60, 90 and 120 Hz.
const videoDetailTransitionDuration = Duration(milliseconds: 400);

/// Skeleton/profile work should finish shortly after the shared geometry.
const videoDetailRevealDuration = Duration(milliseconds: 180);
const videoDetailProfileTransitionDuration = Duration(milliseconds: 120);
const videoDetailMaximumPostTransitionHold = Duration(milliseconds: 600);

/// Programmatic Android back stays deliberate but is shorter than entry.
const videoDetailProgrammaticExitDuration = Duration(milliseconds: 360);

const videoDetailCommitTailMinDuration = Duration(milliseconds: 160);
const videoDetailCommitTailMaxDuration = Duration(milliseconds: 280);
const videoDetailCancelTailMinDuration = Duration(milliseconds: 140);
const videoDetailCancelTailMaxDuration = Duration(milliseconds: 240);

/// The outgoing detail surface hands off during the final 15% of its path.
const videoDetailSourceHandoffStart = 0.85;
const videoDetailSourceHandoffEnd = 0.98;

/// The real detail subtree owns its reveal timing. Once its layout is painted,
/// release the entry handoff cover and let the player's own fallback handle a
/// surface that has not stabilized yet.
bool videoDetailEntryCanReveal({required bool detailLayoutReady}) =>
    detailLayoutReady;

bool videoDetailPlayerHandoffCanRelease({
  required bool playerVisualReady,
  required bool forceRelease,
  required bool detailLayoutReady,
}) => detailLayoutReady || forceRelease;

/// A newly-created desktop video surface can already be advancing while
/// media-kit's Flutter first-frame Future remains pending beneath the route's
/// temporary cover. Reused controllers also cannot use that one-shot Future
/// for a new source. Both cases validate through playback progress followed by
/// the stable-surface gate.
bool videoDetailInitialSurfaceUsesPlaybackProgress({
  required bool isDesktop,
  required bool reusesVideoController,
}) => isDesktop || reusesVideoController;

/// Desktop fullscreen APIs can keep the same Flutter viewport and player
/// rectangle. Mobile rotation still requires an observed geometry change so a
/// pre-rotation surface is never accepted as the settled target.
bool videoDetailFullscreenTransitionObserved({
  required bool requireGeometryChange,
  required bool fullScreenActive,
  required bool metricsChanged,
  required bool viewportChanged,
  required bool playerRectChanged,
}) =>
    metricsChanged ||
    viewportChanged ||
    playerRectChanged ||
    (!requireGeometryChange && fullScreenActive);

/// Keep the live player opaque until release, even at full gesture extent.
double videoDetailExitHandoff({
  required VideoDetailBackPhase phase,
  required double progress,
  required bool installingCommitTail,
  required double commitStartProgress,
  required double remainingFraction,
}) {
  if (phase == VideoDetailBackPhase.predicting ||
      phase == VideoDetailBackPhase.canceling) {
    return 0;
  }
  if (phase == VideoDetailBackPhase.committing) {
    if (installingCommitTail) return 0;
    final duration = videoDetailCommitTailDuration(commitStartProgress)
        .inMilliseconds;
    return Curves.easeInOut.transform(
      _unitInterval(1 - remainingFraction * duration / 105),
    );
  }
  return Curves.easeInOutCubic.transform(
    _unitInterval(
      (progress - videoDetailSourceHandoffStart) /
          (videoDetailSourceHandoffEnd - videoDetailSourceHandoffStart),
    ),
  );
}

Duration videoDetailCommitTailDuration(double exitProgress) {
  final remaining = 1 - _unitInterval(exitProgress);
  final scaledMilliseconds =
      (videoDetailProgrammaticExitDuration.inMilliseconds * remaining).round();
  return Duration(
    milliseconds: scaledMilliseconds
        .clamp(
          videoDetailCommitTailMinDuration.inMilliseconds,
          videoDetailCommitTailMaxDuration.inMilliseconds,
        )
        .toInt(),
  );
}

Duration videoDetailCancelTailDuration(double exitProgress) {
  final distance = _unitInterval(exitProgress);
  final scaledMilliseconds =
      (videoDetailProgrammaticExitDuration.inMilliseconds * distance).round();
  return Duration(
    milliseconds: scaledMilliseconds
        .clamp(
          videoDetailCancelTailMinDuration.inMilliseconds,
          videoDetailCancelTailMaxDuration.inMilliseconds,
        )
        .toInt(),
  );
}

double _unitInterval(double value) => value.clamp(0.0, 1.0).toDouble();
