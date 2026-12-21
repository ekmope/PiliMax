/// Only trust the media clock as a fallback when audio PTS is unavailable.
/// When audio PTS is present but frozen, video progress can mask an audio stall.
bool liveStreamAdvancing({
  required bool audioOnly,
  required bool playing,
  required bool cacheStalled,
  required bool mediaAdvanced,
  required bool hasAudioClock,
  required bool audioAdvanced,
}) {
  if (!playing || cacheStalled) return false;
  return audioOnly && hasAudioClock ? audioAdvanced : mediaAdvanced;
}
