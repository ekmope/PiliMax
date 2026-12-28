import 'package:PiliMax/utils/path_utils.dart';
import 'package:path/path.dart' as path;

typedef CodecOpenErrorHandler = bool Function(String event);

sealed class DataSource {
  final String videoSource;
  final String? audioSource;
  final CodecOpenErrorHandler? onCodecOpenError;

  DataSource({
    required this.videoSource,
    required this.audioSource,
    this.onCodecOpenError,
  });
}

class NetworkSource extends DataSource {
  final List<String> videoFallbacks;
  final List<String> audioFallbacks;

  NetworkSource({
    this.videoFallbacks = const [],
    this.audioFallbacks = const [],
    required super.videoSource,
    required super.audioSource,
    super.onCodecOpenError,
    this.userAgent,
    this.referer,
  });

  /// Per-source headers are used by signed playback streams. They stay out of
  /// the download pipeline and are reset for each subsequent player source.
  final String? userAgent;
  final String? referer;
}

class FileSource extends DataSource {
  final String dir;
  final bool isMp4;
  final bool audioOnly;

  FileSource({
    required this.dir,
    required this.isMp4,
    required bool hasDashAudio,
    this.audioOnly = false,
    required String typeTag,
  }) : super(
         videoSource: path.join(
           dir,
           typeTag,
           isMp4 ? PathUtils.videoNameType1 : PathUtils.videoNameType2,
         ),
         audioSource: audioOnly || isMp4 || !hasDashAudio
             ? null
             : path.join(dir, typeTag, PathUtils.audioNameType2),
       );
}
