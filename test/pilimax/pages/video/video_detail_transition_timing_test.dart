import 'package:PiliMax/pilimax/pages/video/video_detail_back_progress.dart';
import 'package:PiliMax/pilimax/pages/video/video_detail_transition_timing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('initial player handoff', () {
    test('detail reveal only waits for the mounted layout', () {
      expect(videoDetailEntryCanReveal(detailLayoutReady: true), isTrue);
    });

    test('detail reveal never exposes an unpainted layout', () {
      expect(videoDetailEntryCanReveal(detailLayoutReady: false), isFalse);
    });

    test('releases when the current player visual and layout are ready', () {
      expect(
        videoDetailPlayerHandoffCanRelease(
          playerVisualReady: true,
          forceRelease: false,
          detailLayoutReady: true,
        ),
        isTrue,
      );
    });

    test('layout readiness alone releases the media cover', () {
      expect(
        videoDetailPlayerHandoffCanRelease(
          playerVisualReady: false,
          forceRelease: false,
          detailLayoutReady: true,
        ),
        isTrue,
      );
    });

    test('hard timeout releases when the layout callback was missed', () {
      expect(
        videoDetailPlayerHandoffCanRelease(
          playerVisualReady: false,
          forceRelease: true,
          detailLayoutReady: false,
        ),
        isTrue,
      );
    });

    test('never releases against an unpainted detail layout', () {
      expect(
        videoDetailPlayerHandoffCanRelease(
          playerVisualReady: false,
          forceRelease: false,
          detailLayoutReady: false,
        ),
        isFalse,
      );
    });

    test('desktop surfaces use playback progress for a fresh controller', () {
      // Desktop media-kit surfaces may not complete the first-frame Future.
      expect(
        videoDetailInitialSurfaceUsesPlaybackProgress(
          isDesktop: true,
          reusesVideoController: false,
        ),
        isTrue,
      );
    });

    test('mobile fresh surfaces still wait for the first-frame signal', () {
      expect(
        videoDetailInitialSurfaceUsesPlaybackProgress(
          isDesktop: false,
          reusesVideoController: false,
        ),
        isFalse,
      );
    });

    test('reused controllers use playback progress on every platform', () {
      expect(
        videoDetailInitialSurfaceUsesPlaybackProgress(
          isDesktop: false,
          reusesVideoController: true,
        ),
        isTrue,
      );
    });
  });

  group('initial fullscreen handoff', () {
    test('desktop fullscreen state can confirm an unchanged viewport', () {
      expect(
        videoDetailFullscreenTransitionObserved(
          requireGeometryChange: false,
          fullScreenActive: true,
          metricsChanged: false,
          viewportChanged: false,
          playerRectChanged: false,
        ),
        isTrue,
      );
    });

    test('mobile fullscreen still requires a geometry signal', () {
      expect(
        videoDetailFullscreenTransitionObserved(
          requireGeometryChange: true,
          fullScreenActive: true,
          metricsChanged: false,
          viewportChanged: false,
          playerRectChanged: false,
        ),
        isFalse,
      );
    });

    test('a player rect change confirms fullscreen on every platform', () {
      expect(
        videoDetailFullscreenTransitionObserved(
          requireGeometryChange: true,
          fullScreenActive: false,
          metricsChanged: false,
          viewportChanged: false,
          playerRectChanged: true,
        ),
        isTrue,
      );
    });
  });

  double handoff(
    VideoDetailBackPhase phase, {
    double progress = 1,
    double remaining = 0,
    bool installing = false,
  }) => videoDetailExitHandoff(
    phase: phase,
    progress: progress,
    installingCommitTail: installing,
    commitStartProgress: .5,
    remainingFraction: remaining,
  );

  test('dragging and cancelling never replace the live video', () {
    expect(handoff(VideoDetailBackPhase.predicting), 0);
    expect(handoff(VideoDetailBackPhase.canceling), 0);
  });

  test('commit hands off only in the final 105ms of a 180ms tail', () {
    const phase = VideoDetailBackPhase.committing;
    expect(handoff(phase, installing: true), 0);
    expect(handoff(phase, remaining: .6), 0);
    expect(handoff(phase, remaining: 52.5 / 180), closeTo(.5, .002));
    expect(handoff(phase), 1);
  });

  test('programmatic exit keeps its own handoff interval', () {
    const phase = VideoDetailBackPhase.programmatic;
    expect(handoff(phase, progress: videoDetailSourceHandoffStart), 0);
    expect(handoff(phase, progress: videoDetailSourceHandoffEnd), 1);
  });
}
