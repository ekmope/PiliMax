import 'dart:collection';
import 'dart:io' show File;

import 'package:PiliMax/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliMax/grpc/dm.dart';
import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/models/user/danmaku_rule.dart';
import 'package:PiliMax/pages/danmaku/filter_snapshot.dart';
import 'package:PiliMax/plugin/pl_player/controller.dart';
import 'package:PiliMax/plugin/pl_player/models/data_source.dart';
import 'package:PiliMax/plugin/pl_player/utils/danmaku_options.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts.dart';
import 'package:PiliMax/utils/danmaku_utils.dart';
import 'package:PiliMax/utils/path_utils.dart';
import 'package:PiliMax/utils/utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:path/path.dart' as path;

class PlDanmakuController {
  PlDanmakuController(this._cid, this._plPlayerController, this._isFileSource)
    : _mergeDanmaku = _plPlayerController.mergeDanmaku;

  final int _cid;
  final PlPlayerController _plPlayerController;
  final bool _mergeDanmaku;
  final bool _isFileSource;

  late final _isLogin = Accounts.main.isLogin;

  final Map<int, List<DanmakuElem>> _dmSegMap = HashMap();
  final List<List<DanmakuElem>> _rawBatches = [];
  RuleFilter? _cachedFilters;
  int? _cachedFilterRevision;
  bool? _cachedFilterEnabled;
  int? _cachedWeight;
  bool _filtersCurrent = false;
  // 已请求的段落标记
  late final Set<int> _requestedSeg = HashSet();
  bool _disposed = false;
  bool _shownEmptyHint = false;
  bool _shownErrorHint = false;

  void dispose() {
    _disposed = true;
    _dmSegMap.clear();
    _rawBatches.clear();
    _requestedSeg.clear();
  }

  static int calcSegment(int progress) {
    return DmUtils.calcSegment(progress);
  }

  void _showEmptyHint(String message) {
    if (_disposed || _shownEmptyHint) {
      return;
    }
    _shownEmptyHint = true;
    SmartDialog.showToast(message);
  }

  void _showErrorHint(String message) {
    if (_disposed || _shownErrorHint) {
      return;
    }
    _shownErrorHint = true;
    SmartDialog.showToast(message);
  }

  Future<void> queryDanmaku(int segmentIndex) async {
    if (_disposed || _isFileSource) {
      return;
    }
    if (_requestedSeg.contains(segmentIndex)) {
      return;
    }
    _requestedSeg.add(segmentIndex);
    final res = await DmGrpc.dmSegMobile(
      cid: _cid,
      segmentIndex: segmentIndex + 1,
    );
    if (_disposed) {
      return;
    }

    if (res case Success(:final response)) {
      if (response.state == 1) {
        _plPlayerController.dmState.add(_cid);
      }
      if (response.elems.isEmpty) {
        _showEmptyHint(response.state == 1 ? 'UP主已关闭弹幕' : '当前时间点暂无弹幕');
        return;
      }
      handleDanmaku(response.elems);
    } else {
      _requestedSeg.remove(segmentIndex);
      _showErrorHint('弹幕加载失败');
    }
  }

  void handleDanmaku(List<DanmakuElem> elems) {
    if (elems.isEmpty) return;
    for (final element in elems) {
      if (_isLogin) {
        element.isSelf = element.midHash == _plPlayerController.midHash;
      }
    }
    _rawBatches.add(List.of(elems));
    _filtersCurrent = false;
  }

  List<DanmakuElem>? getCurrentDanmaku(int progress) {
    if (_isFileSource) {
      initFileDmIfNeeded();
    } else {
      final int segmentIndex = DmUtils.calcSegment(progress);
      if (!_requestedSeg.contains(segmentIndex)) {
        queryDanmaku(segmentIndex);
        return null;
      }
    }
    final filters = _plPlayerController.filters;
    final filterEnabled =
        DanmakuOptions.danmakuFilterEnabled && filters.count != 0;
    final weight = DanmakuOptions.danmakuWeight;
    if (_filtersCurrent &&
        identical(_cachedFilters, filters) &&
        _cachedFilterRevision == filters.revision &&
        _cachedFilterEnabled == filterEnabled &&
        _cachedWeight == weight) {
      return _dmSegMap[progress ~/ 100];
    }

    _dmSegMap.clear();
    for (final batch in _rawBatches) {
      for (final elem in filterDanmakuBatch(batch,
        filters: filters, filterEnabled: filterEnabled, weight: weight,
        merge: _mergeDanmaku,
      )) {
        (_dmSegMap[elem.progress ~/ 100] ??= []).add(elem);
      }
    }

    _cachedFilters = filters;
    _cachedFilterRevision = filters.revision;
    _cachedFilterEnabled = filterEnabled;
    _cachedWeight = weight;
    _filtersCurrent = true;
    return _dmSegMap[progress ~/ 100];
  }

  bool _fileDmLoaded = false;

  void initFileDmIfNeeded() {
    if (_fileDmLoaded) return;
    _fileDmLoaded = true;
    _initFileDm();
  }

  @pragma('vm:notify-debugger-on-exception')
  Future<void> _initFileDm() async {
    try {
      final file = File(
        path.join(
          (_plPlayerController.dataSource as FileSource).dir,
          PathUtils.danmakuName,
        ),
      );
      if (_disposed) return;
      if (!file.existsSync()) {
        _showEmptyHint('当前视频暂无弹幕');
        return;
      }
      final bytes = await file.readAsBytes();
      if (_disposed) return;
      if (bytes.isEmpty) {
        _showEmptyHint('当前视频暂无弹幕');
        return;
      }
      final elem = DmSegMobileReply.fromBuffer(bytes).elems;
      handleDanmaku(elem);
    } catch (e, s) {
      Utils.reportError(e, s);
      _showErrorHint('弹幕加载失败');
    }
  }
}
