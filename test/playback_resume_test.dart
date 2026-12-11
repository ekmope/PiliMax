import 'package:PiliMax/plugin/pl_player/models/playback_resume.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const history = Duration(seconds: 3347);

  test('startup history remains pending until native position reaches it', () {
    final resume = PlaybackResume(history);
    for (var seconds = 0; seconds <= 6; seconds++) {
      expect(resume.confirm(Duration(seconds: seconds)), isFalse);
      expect(resume.pendingTarget, history);
    }

    expect(resume.confirm(const Duration(milliseconds: 3346100)), isTrue);
    expect(resume.pendingTarget, isNull);
  });

  test('user seek during load replaces history and is emitted once', () {
    final resume = PlaybackResume(history)..selectByUser(Duration.zero);

    expect(resume.pendingTarget, Duration.zero);
    expect(resume.hasUserTarget, isTrue);
    expect(resume.takeUserSeek(), Duration.zero);
    expect(resume.takeUserSeek(), isNull);
    expect(resume.confirm(Duration.zero), isTrue);
    expect(resume.pendingTarget, isNull);
  });

  test('automatic skip cannot confirm a pending resume target', () {
    final resume = PlaybackResume(history);
    expect(resume.confirm(const Duration(seconds: 90)), isFalse);
    expect(resume.pendingTarget, history);
  });

  test('failed startup remains protected when the page exits', () {
    final pageResume = PlaybackResume(history);
    expect(pageResume.confirm(const Duration(seconds: 3)), isFalse);
    expect(pageResume.pendingTarget, history);
  });

  test('latest user target wins over older loading-time selections', () {
    final resume = PlaybackResume(history)
      ..selectByUser(const Duration(seconds: 100))
      ..selectByUser(const Duration(seconds: 220));

    expect(resume.takeUserSeek(), const Duration(seconds: 220));
    expect(resume.confirm(const Duration(seconds: 100)), isFalse);
    expect(resume.hasUserTarget, isTrue);
    expect(resume.confirm(const Duration(seconds: 220)), isTrue);
  });

  test('short history cannot be confirmed by an initial zero position', () {
    final resume = PlaybackResume(const Duration(seconds: 1));
    expect(resume.confirm(Duration.zero), isFalse);
    expect(resume.confirm(const Duration(milliseconds: 100)), isFalse);
    expect(resume.confirm(const Duration(seconds: 4)), isFalse);
    expect(resume.confirm(const Duration(milliseconds: 1100)), isTrue);
  });

  test('switching media does not clear a leaving page pending resume', () {
    final oldPage = PlaybackResume(history);
    final currentPage = PlaybackResume(const Duration(seconds: 53));

    expect(currentPage.confirm(const Duration(seconds: 53)), isTrue);
    expect(currentPage.pendingTarget, isNull);
    expect(oldPage.pendingTarget, history);
  });

  test('confirmed or cancelled resume cannot block later short progress', () {
    final resume = PlaybackResume(history);
    expect(resume.confirm(history), isTrue);
    resume.cancel();
    expect(resume.confirm(const Duration(seconds: 2)), isFalse);
    expect(resume.pendingTarget, isNull);
    expect(resume.hasUserTarget, isFalse);
  });

  test('history beyond EOF confirms the native clamped end position', () {
    final resume = PlaybackResume(const Duration(hours: 2))
      ..constrainToDuration(const Duration(minutes: 10));
    expect(resume.pendingTarget, const Duration(minutes: 10));
    expect(resume.confirm(const Duration(milliseconds: 599900)), isTrue);
    expect(resume.pendingTarget, isNull);
  });

  test('unknown duration cannot erase history or a user selection', () {
    final resume = PlaybackResume(history)..constrainToDuration(Duration.zero);
    expect(resume.pendingTarget, history);
    resume
      ..selectByUser(const Duration(hours: 1))
      ..constrainToDuration(Duration.zero);
    expect(resume.takeUserSeek(), const Duration(hours: 1));
  });

  test('pending user seek is clamped before its first native dispatch', () {
    final resume = PlaybackResume(history)
      ..selectByUser(const Duration(hours: 1))
      ..constrainToDuration(const Duration(minutes: 2));
    expect(resume.takeUserSeek(), const Duration(minutes: 2));
    expect(resume.confirm(const Duration(minutes: 2)), isTrue);
  });

  test('failed user seek retries only once and keeps history protected', () {
    final resume = PlaybackResume(history)
      ..selectByUser(const Duration(seconds: 100));
    final revision = resume.revision;
    expect(resume.takeUserSeek(), const Duration(seconds: 100));
    expect(resume.retryUserSeek(revision), isTrue);
    expect(resume.takeUserSeek(), const Duration(seconds: 100));
    expect(resume.retryUserSeek(revision), isFalse);
    expect(resume.takeUserSeek(), isNull);
    expect(resume.pendingTarget, const Duration(seconds: 100));
    expect(resume.confirm(Duration.zero), isFalse);
  });

  test('same-target new selection is not re-armed by a failed older seek', () {
    final resume = PlaybackResume(history)
      ..selectByUser(const Duration(seconds: 100));
    final olderRevision = resume.revision;
    resume
      ..takeUserSeek()
      ..selectByUser(const Duration(seconds: 100));
    expect(resume.retryUserSeek(olderRevision), isFalse);
    expect(resume.takeUserSeek(), const Duration(seconds: 100));
    expect(resume.retryUserSeek(resume.revision), isTrue);
  });

  test('late failure cannot recreate a confirmed or cancelled target', () {
    final resume = PlaybackResume(history)
      ..selectByUser(const Duration(seconds: 100));
    final revision = resume.revision;
    resume.takeUserSeek();
    expect(resume.confirm(const Duration(seconds: 100)), isTrue);
    expect(resume.retryUserSeek(revision), isFalse);
    expect(resume.pendingTarget, isNull);
  });
}
