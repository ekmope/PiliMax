import 'dart:io';

import 'package:PiliMax/grpc/bilibili/app/listener/v1.pb.dart'
    show DetailItem, PlayItem, BKArchive;
import 'package:PiliMax/models_new/download/bili_download_entry_info.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/plugin/pl_player/models/data_source.dart';
import 'package:PiliMax/utils/path_utils.dart';
import 'package:fixnum/fixnum.dart';
import 'package:path/path.dart' as path;

/// The order is a snapshot of the visible collection. IDs are per-part, not
/// per-video, so a season can contain multiple CIDs belonging to the same aid.
class OfflineAudioQueue {
  OfflineAudioQueue._(this.entries, this.initialIndex);
  final Map<int, BiliDownloadEntryInfo> entries;
  final int initialIndex;
  BiliDownloadEntryInfo? openVideoOnExit;
  BiliDownloadEntryInfo get initial => entries.values.elementAt(initialIndex);

  static OfflineAudioQueue? from(
    Iterable<BiliDownloadEntryInfo> items,
    BiliDownloadEntryInfo selected,
  ) {
    final entries = <int, BiliDownloadEntryInfo>{};
    for (final item in items) {
      if (item.isCompleted && item.typeTag?.isNotEmpty == true) {
        entries.putIfAbsent(item.cid, () => item);
      }
    }
    final index = entries.keys.toList().indexOf(selected.cid);
    if (index < 0 ||
        !identical(entries[selected.cid], selected) ||
        source(selected) == null) {
      return null;
    }
    return OfflineAudioQueue._(Map.unmodifiable(entries), index);
  }

  static String? source(BiliDownloadEntryInfo item) {
    final tag = item.typeTag;
    if (!item.isCompleted ||
        tag == null ||
        tag.isEmpty ||
        path.basename(tag) != tag ||
        tag == '.' ||
        tag == '..') {
      return null;
    }
    final files = FileSource(
      dir: item.entryDirPath,
      typeTag: tag,
      isMp4: item.mediaType == 1,
      hasDashAudio: item.hasDashAudio,
      audioOnly: item.audioOnly,
    );
    final file = File(files.audioSource ?? files.videoSource);
    try {
      if (file.existsSync() && file.lengthSync() > 0) return file.absolute.path;
    } on FileSystemException {
      return null;
    }
    return null;
  }

  static File? cover(BiliDownloadEntryInfo entry) {
    final file = File(path.join(entry.entryDirPath, PathUtils.coverName));
    return file.existsSync() ? file : null;
  }

  List<DetailItem> playlist() => [
    for (final entry in entries.values)
      DetailItem(
        item: PlayItem(oid: Int64(entry.avid), subId: [Int64(entry.cid)]),
        arc: BKArchive(
          title: entry.showTitle,
          duration: Int64(entry.totalTimeMilli ~/ 1000),
        ),
      ),
  ];

  static Duration? resume(BiliDownloadEntryInfo item) {
    final ms = GStorage.watchProgressStore.get(item.cid.toString());
    if (ms == null || ms <= 0 || ms >= item.totalTimeMilli - 400) return null;
    return Duration(milliseconds: ms);
  }

  static Future<void> save(
    BiliDownloadEntryInfo item,
    Duration position, {
    bool completed = false,
  }) async {
    if (source(item) == null) return;
    final ms = completed ? item.totalTimeMilli : position.inMilliseconds;
    if (ms < 0 || item.totalTimeMilli <= 0) return;
    await GStorage.watchProgressStore.put(
      item.cid.toString(),
      ms.clamp(0, item.totalTimeMilli),
    );
  }
}
