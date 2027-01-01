import 'package:PiliMax/models_new/download/bili_download_entry_info.dart';
import 'package:path/path.dart' as path;

BiliDownloadEntryInfo downloadFixture(
  String directory, {
  int cid = 11,
  bool cachePlayInfo = true,
}) =>
    BiliDownloadEntryInfo(
        isCompleted: true,
        cachePlayInfo: cachePlayInfo,
        totalBytes: 100,
        downloadedBytes: 100,
        title: '视频',
        cover: '',
        typeTag: '80',
        preferedVideoQuality: 80,
        guessedTotalBytes: 100,
        totalTimeMilli: 1000,
        danmakuCount: 0,
        avid: 1,
        bvid: 'BV1',
        ownerId: 42,
        ownerName: 'UP',
        autoFolderTitle: '我的合集',
        autoFolderSourceKey: 'ugc-season:5',
        autoFolderIndex: 7,
        pageData: PageInfo(cid: cid, page: 1, hasAlias: false, tid: 0),
      )
      ..pageDirPath = path.join(directory, '1')
      ..entryDirPath = path.join(directory, '1', 'c_$cid');
