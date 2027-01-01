import 'dart:convert';
import 'dart:io';

import 'package:PiliMax/models_new/video/video_play_info/subtitle.dart';
import 'package:PiliMax/pilimax/models_new/download/playback_meta.dart';
import 'package:PiliMax/utils/path_utils.dart';
import 'package:path/path.dart' as path;

/// The cache reader and updater use the same local track names. Only the index
/// determines which files are selectable, including in pre-upgrade caches.
abstract final class DownloadPlaybackFiles {
  static final _language = RegExp(r'^[A-Za-z0-9_-]+$');
  static bool validVtt(String? text) =>
      text != null &&
      text.startsWith('WEBVTT') &&
      text.contains(' --> ') &&
      !text.contains('\u0000');

  static Future<List<({Subtitle subtitle, String file})>> readSubtitles(
    String root,
  ) async {
    final dir = path.join(root, PathUtils.subtitlesDirName);
    final index = File(path.join(dir, PathUtils.subtitleIndexName));
    if (!index.existsSync()) return [];
    final data = jsonDecode(await index.readAsString()) as List;
    final result = <({Subtitle subtitle, String file})>[];
    for (final row in data) {
      final subtitle = Subtitle.fromJson(row as Map<String, dynamic>);
      if (!_language.hasMatch(subtitle.lan)) continue;
      final file = File(
        path.join(dir, PathUtils.subtitleVttName(subtitle.lan)),
      );
      if (file.existsSync()) result.add((subtitle: subtitle, file: file.path));
    }
    return result;
  }

  /// Stage and verify the whole set before publishing any file. The caller
  /// holds the download lock, including during rollback and the final check.
  static Future<bool> replace({
    required String root,
    required bool Function() current,
    required Map<Subtitle, String> tracks,
    DownloadPlaybackChapters? chapters,
  }) async {
    final entries = <String, String>{};
    final languages = <String>{};
    final index = <Map<String, dynamic>>[];
    for (final track in tracks.entries) {
      final s = track.key;
      if (!_language.hasMatch(s.lan) ||
          !languages.add(s.lan.toLowerCase()) ||
          !validVtt(track.value)) {
        throw const FormatException('Invalid cached subtitle');
      }
      entries[path.join(
            PathUtils.subtitlesDirName,
            PathUtils.subtitleVttName(s.lan),
          )] =
          track.value;
      index.add({...s.toJson(), 'type': s.isAi ? 1 : (s.type ?? 0)});
    }
    if (index.isNotEmpty) {
      entries[path.join(
        PathUtils.subtitlesDirName,
        PathUtils.subtitleIndexName,
      )] = jsonEncode(
        index,
      );
    }
    if (chapters != null) {
      final meta = File(path.join(root, PathUtils.playbackMetaName));
      final json = meta.existsSync()
          ? jsonDecode(await meta.readAsString()) as Map<String, dynamic>
          : <String, dynamic>{'version': 1};
      json['chapters'] = chapters.toJson();
      DownloadPlaybackMeta.fromJson(json);
      entries[PathUtils.playbackMetaName] = jsonEncode(json);
    }
    if (entries.isEmpty || !current()) return false;
    final temp = await Directory(root).createTemp('.play-info-');
    final staged = <({File pending, File target, File? backup})>[];
    var clean = true;
    try {
      if (tracks.isNotEmpty) {
        final subs = Directory(path.join(root, PathUtils.subtitlesDirName));
        if (FileSystemEntity.isLinkSync(subs.path)) {
          throw const FileSystemException('Invalid subtitle directory');
        }
        if (!subs.existsSync()) await subs.create();
      }
      for (final item in entries.entries) {
        final id = staged.length;
        final target = File(path.join(root, item.key));
        final pending = File(path.join(temp.path, '$id.new'));
        await pending.writeAsString(item.value, flush: true);
        if (await pending.readAsString() != item.value) {
          throw const FileSystemException('Incomplete cache write');
        }
        final backup = target.existsSync()
            ? await target.copy(path.join(temp.path, '$id.old'))
            : null;
        staged.add((pending: pending, target: target, backup: backup));
      }
      if (!current()) return false;
      // Do not yield between publishing the tracks, index and chapter data.
      var published = 0;
      try {
        for (final file in staged) {
          file.pending.renameSync(file.target.path);
          published++;
        }
      } catch (_) {
        for (final file in staged.take(published).toList().reversed) {
          try {
            if (file.backup case final old?) {
              old.renameSync(file.target.path);
            } else {
              file.target.deleteSync();
            }
          } catch (_) {
            // Preserve the backup if a second filesystem error prevents rollback.
            clean = false;
          }
        }
        rethrow;
      }
      return true;
    } finally {
      if (clean) {
        try {
          await temp.delete(recursive: true);
        } on FileSystemException {
          // A cleanup failure must not report already published files as failed.
        }
      }
    }
  }
}
