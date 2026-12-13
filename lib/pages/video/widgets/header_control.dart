import 'dart:async' show StreamSubscription, Timer, unawaited;
import 'dart:convert' show jsonDecode, utf8;
import 'dart:io' show Platform, File;
import 'dart:typed_data' show Uint8List;

import 'package:PiliMax/common/constants.dart';
import 'package:PiliMax/common/widgets/badge.dart';
import 'package:PiliMax/common/widgets/button/icon_button.dart';
import 'package:PiliMax/common/widgets/icon/custom_icons.dart';
import 'package:PiliMax/common/widgets/dialog/dialog.dart';
import 'package:PiliMax/common/widgets/dialog/report.dart';
import 'package:PiliMax/common/widgets/dialog/simple_dialog_option.dart';
import 'package:PiliMax/common/widgets/marquee.dart';
import 'package:PiliMax/common/widgets/player_bar.dart';
import 'package:PiliMax/http/danmaku.dart';
import 'package:PiliMax/http/danmaku_block.dart';
import 'package:PiliMax/pilimax/forks/http/init.dart';
import 'package:PiliMax/http/live.dart';
import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/http/video.dart';
import 'package:PiliMax/models/common/badge_type.dart';
import 'package:PiliMax/models/common/super_resolution_type.dart';
import 'package:PiliMax/models/common/video/base_quality.dart';
import 'package:PiliMax/models/common/video/video_decode_type.dart';
import 'package:PiliMax/models/video/play/url.dart';
import 'package:PiliMax/models_new/video/video_play_info/subtitle.dart';
import 'package:PiliMax/pages/common/common_intro_controller.dart';
import 'package:PiliMax/pages/danmaku/danmaku_model.dart';
import 'package:PiliMax/pages/setting/models/play_settings.dart'
    show showPlayerVolumeDialog;
import 'package:PiliMax/pages/setting/widgets/popup_item.dart';
import 'package:PiliMax/pages/setting/pages/toolbar_settings.dart';
import 'package:PiliMax/pages/setting/widgets/cdn_select_dialog.dart';
import 'package:PiliMax/pages/video/controller.dart';
import 'package:PiliMax/pages/video/introduction/local/controller.dart';
import 'package:PiliMax/pages/video/introduction/pgc/controller.dart';
import 'package:PiliMax/pages/video/introduction/ugc/controller.dart';
import 'package:PiliMax/pages/video/introduction/ugc/widgets/action_item.dart';
import 'package:PiliMax/pages/video/introduction/ugc/widgets/menu_row.dart';
import 'package:PiliMax/pages/video/widgets/header_mixin.dart';
import 'package:PiliMax/pages/video/widgets/local_ad_segments_dialog.dart';
import 'package:PiliMax/plugin/pl_player/controller.dart';
import 'package:PiliMax/plugin/pl_player/models/data_source.dart';
import 'package:PiliMax/plugin/pl_player/models/fullscreen_layout.dart';
import 'package:PiliMax/plugin/pl_player/models/toolbar_preferences.dart';
import 'package:PiliMax/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliMax/plugin/pl_player/models/play_status.dart';
import 'package:PiliMax/plugin/pl_player/utils/danmaku_options.dart';
import 'package:PiliMax/plugin/pl_player/widgets/fullscreen_layout_editor.dart';
import 'package:PiliMax/services/service_locator.dart';
import 'package:PiliMax/services/shutdown_timer_service.dart'
    show shutdownTimerService, ShutdownPanel;
import 'package:PiliMax/pilimax/forks/utils/accounts.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts/account.dart';
import 'package:PiliMax/utils/android/android_helper.dart';
import 'package:PiliMax/utils/connectivity_utils.dart';
import 'package:PiliMax/utils/extension/num_ext.dart';
import 'package:PiliMax/utils/extension/string_ext.dart';
import 'package:PiliMax/utils/image_utils.dart';
import 'package:PiliMax/utils/ios/pip_helper.dart';
import 'package:PiliMax/utils/page_utils.dart';
import 'package:PiliMax/utils/platform_utils.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:PiliMax/utils/storage_utils.dart';
import 'package:PiliMax/utils/subtitle_utils.dart';
import 'package:PiliMax/utils/utils.dart';
import 'package:PiliMax/utils/video_utils.dart';
import 'package:battery_plus/battery_plus.dart';
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:collection/collection.dart';
import 'package:dio/dio.dart';
import 'package:easy_debounce/easy_throttle.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show compute, kDebugMode;
import 'package:material_ui/material_ui.dart' hide showBottomSheet;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:media_kit/media_kit.dart' show NativePlayer;

class _BatteryInfo {
  const _BatteryInfo({
    required this.level,
    required this.state,
  });

  final int level;
  final BatteryState state;

  IconData? get icon => switch (state) {
    BatteryState.charging => Icons.battery_charging_full,
    BatteryState.connectedNotCharging => Icons.power,
    BatteryState.full => Icons.battery_full,
    _ => null,
  };
}

mixin TimeBatteryMixin<T extends StatefulWidget> on State<T> {
  PlPlayerController get plPlayerController;
  late final titleKey = GlobalKey();
  ContextSingleTicker? provider;
  ContextSingleTicker get effectiveProvider => provider ??= ContextSingleTicker(
    context,
    autoStart: () =>
        plPlayerController.showControls.value &&
        !plPlayerController.controlsLock.value,
  );

  bool get isPortrait;
  bool get isFullScreen;
  bool get horizontalScreen;

  Timer? _clock;
  StreamSubscription? _layoutSubscription;
  StreamSubscription? _toolbarSubscription;
  StreamSubscription? _fullscreenSubscription;
  RxString now = ''.obs;

  static final _format = DateFormat('HH:mm');

  @override
  void initState() {
    super.initState();
    _layoutSubscription = plPlayerController.fullscreenLayout.listen((_) {
      if (mounted) {
        setState(() {});
        _refreshLayout();
      }
    });
    _fullscreenSubscription = plPlayerController.isFullScreen.listen((_) {
      if (mounted) {
        setState(() {});
        _refreshLayout();
      }
    });
    _toolbarSubscription = plPlayerController.toolbarPreferences.listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant T oldWidget) {
    super.didUpdateWidget(oldWidget);
    _refreshLayout();
  }

  void onFullscreenLayoutChanged() {}

  void _refreshLayout() {
    showCurrTimeIfNeeded(isFullScreen);
    if (plPlayerController.showControls.value &&
        !plPlayerController.controlsLock.value) {
      if (_showClock) {
        startClock();
      } else {
        stopClock();
      }
      updateBatteryInfoIfNeeded();
    }
    onFullscreenLayoutChanged();
  }

  @override
  void dispose() {
    _layoutSubscription?.cancel();
    _toolbarSubscription?.cancel();
    _fullscreenSubscription?.cancel();
    stopBatteryInfoListener();
    stopClock();
    super.dispose();
  }

  void startClock() {
    if (!_showClock) return;
    if (_clock == null) {
      now.value = _format.format(DateTime.now());
      _clock ??= Timer.periodic(const Duration(seconds: 1), (Timer t) {
        if (!mounted) {
          stopClock();
          return;
        }
        now.value = _format.format(DateTime.now());
      });
    }
  }

  void stopClock() {
    _clock?.cancel();
    _clock = null;
  }

  bool _showCurrTime = false;
  bool get _showClock =>
      _showCurrTime &&
      (!plPlayerController.usesFullscreenLayout ||
          plPlayerController.fullscreenLayout.value.shows(
            PlayerLayoutControl.clock,
          ));
  void showCurrTimeIfNeeded(bool isFullScreen) {
    _showCurrTime = !isPortrait && (isFullScreen || !horizontalScreen);
    if (!_showCurrTime) {
      stopClock();
      stopBatteryInfoListener();
    }
  }

  late final _battery = Battery();
  late final Rxn<_BatteryInfo> _batteryInfo = Rxn<_BatteryInfo>();
  StreamSubscription<BatteryState>? _batterySubscription;
  bool get _showBatteryLevel => plPlayerController.usesFullscreenLayout
      ? plPlayerController.fullscreenLayout.value.shows(
          PlayerLayoutControl.battery,
        )
      : Pref.showBatteryLevel;

  Future<void> _updateBatteryInfo([BatteryState? state]) async {
    try {
      final batteryState = state ?? await _battery.batteryState;
      final batteryLevel = await _battery.batteryLevel;
      if (mounted && _showCurrTime && _showBatteryLevel) {
        _batteryInfo.value = _BatteryInfo(
          level: batteryLevel,
          state: batteryState,
        );
      }
    } catch (_) {}
  }

  bool _startBatteryInfoListenerIfNeeded() {
    if (!_showCurrTime || !_showBatteryLevel) {
      stopBatteryInfoListener();
      return false;
    }
    if (_batterySubscription != null) return false;
    _batterySubscription = _battery.onBatteryStateChanged.listen(
      (state) {
        if (mounted) {
          _updateBatteryInfo(state);
        }
      },
      onError: (_) {},
    );
    _updateBatteryInfo();
    return true;
  }

  void stopBatteryInfoListener() {
    _batterySubscription?.cancel();
    _batterySubscription = null;
  }

  void updateBatteryInfoIfNeeded() {
    if (!_showCurrTime || !_showBatteryLevel) {
      stopBatteryInfoListener();
      return;
    }
    if (_startBatteryInfoListenerIfNeeded()) return;
    if (_batteryInfo.value == null) {
      _updateBatteryInfo();
      return;
    }
    EasyThrottle.throttle(
      'updateBatteryInfo$hashCode',
      const Duration(seconds: 30),
      _updateBatteryInfo,
    );
  }

  Widget _batteryStatusIcon(_BatteryInfo batteryInfo) {
    final icon = batteryInfo.icon;
    if (icon == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(right: 3),
      child: Icon(
        icon,
        color: Colors.white,
        size: 13,
      ),
    );
  }

  List<Widget>? get timeBatteryWidgets {
    if (_showCurrTime) {
      return [
        if (_showBatteryLevel) ...[
          Obx(() {
            final batteryInfo = _batteryInfo.value;
            if (batteryInfo == null) {
              return const SizedBox.shrink();
            }
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _batteryStatusIcon(batteryInfo),
                Text(
                  '${batteryInfo.level}%',
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
              ],
            );
          }),
          if (_showClock) const SizedBox(width: 10),
        ],
        if (_showClock)
          Obx(
            () => Text(
              now.value,
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
          ),
      ];
    }
    return null;
  }
}

class HeaderControl extends StatefulWidget {
  const HeaderControl({
    required this.isPortrait,
    required this.controller,
    required this.videoDetailCtr,
    required this.introController,
    required this.heroTag,
    this.onBack,
    super.key,
  });

  final bool isPortrait;
  final PlPlayerController controller;
  final VideoDetailController videoDetailCtr;
  final CommonIntroController introController;
  final String heroTag;
  final VoidCallback? onBack;

  @override
  State<HeaderControl> createState() => HeaderControlState();

  static Future<bool> likeDanmaku(VideoDanmaku extra, int cid) async {
    if (!Accounts.main.isLogin) {
      SmartDialog.showToast('请先登录');
      return false;
    }
    final isLike = !extra.isLike;
    final res = await DanmakuHttp.danmakuLike(
      isLike: isLike,
      cid: cid,
      id: extra.id,
    );
    if (res.isSuccess) {
      extra.isLike = isLike;
      if (isLike) {
        extra.like++;
      } else {
        extra.like--;
      }
      SmartDialog.showToast('${isLike ? '' : '取消'}点赞成功');
      return true;
    } else {
      res.toast();
      if (res case Error(:final code)) {
        if (code == 65006) {
          extra.isLike = true;
          return true;
        }
        if (code == 65004) {
          extra.isLike = false;
          return true;
        }
      }
      return false;
    }
  }

  static Future<void> plusOneVideoDanmaku({
    required PlPlayerController ctr,
    required String msg,
  }) async {
    if (!Accounts.main.isLogin) {
      SmartDialog.showToast('请先登录');
      return;
    }

    final cid = ctr.cid;
    if (cid == null) return;
    if (ctr.dmState.contains(cid)) {
      SmartDialog.showToast('UP主已关闭弹幕');
      return;
    }

    final res = await DanmakuHttp.shootDanmaku(
      oid: cid,
      bvid: ctr.bvid,
      progress: ctr.positionInMilliseconds,
      msg: msg,
    );
    if (res case Success(:final response)) {
      SmartDialog.showToast('发送成功');
      VideoDanmaku? extra;
      if (response.dmid case final dmid?) {
        extra = VideoDanmaku(id: dmid, mid: ctr.midHash);
      }
      ctr.danmakuController?.addDanmaku(
        DanmakuContentItem(
          msg,
          selfSend: true,
          extra: extra,
        ),
      );
    } else {
      res.toast();
    }
  }

  static Future<void> plusOneLiveDanmaku({
    required Object roomId,
    required String msg,
  }) async {
    if (!Accounts.main.isLogin) {
      SmartDialog.showToast('请先登录');
      return;
    }

    final res = await LiveHttp.sendLiveMsg(roomId: roomId, msg: msg);
    if (res.isSuccess) {
      SmartDialog.showToast('发送成功');
    } else {
      res.toast();
    }
  }

  static Future<bool> deleteDanmaku(int id, int cid) async {
    final res = await DanmakuHttp.danmakuRecall(
      cid: cid,
      id: id,
    );
    if (res.isSuccess) {
      SmartDialog.showToast('删除成功');
      return true;
    } else {
      res.toast();
      return false;
    }
  }

  static Future<void> reportDanmaku(
    BuildContext context, {
    required VideoDanmaku extra,
    required PlPlayerController ctr,
  }) {
    if (Accounts.main.isLogin) {
      return autoWrapReportDialog(
        context,
        ReportOptions.danmakuReport,
        mid: () => int.parse(extra.mid),
        withContent: ReportOptions.danmakuReportCheck,
        contentRequired: ReportOptions.danmakuReportCheck,
        (reasonType, reasonDesc, banUid) {
          if (banUid) {
            final filter = ctr.filters;
            if (filter.addUid(extra.mid)) {
              GStorage.localCache.put(LocalCacheKey.danmakuFilterRules, filter);
              DanmakuOptions.notifyFiltersChanged();
            }
            DanmakuFilterHttp.danmakuFilterAdd(filter: extra.mid, type: 2);
          }
          return DanmakuHttp.danmakuReport(
            reason: reasonType,
            cid: ctr.cid!,
            id: extra.id,
            content: reasonDesc,
          );
        },
      );
    } else {
      return SmartDialog.showToast('请先登录');
    }
  }

  static Future<void> reportLiveDanmaku(
    BuildContext context, {
    required int roomId,
    required String msg,
    required LiveDanmaku extra,
  }) {
    if (Accounts.main.isLogin) {
      return autoWrapReportDialog(
        context,
        ban: false,
        ReportOptions.liveDanmakuReport,
        withContent: ReportOptions.liveDanmakuReportCheck,
        contentRequired: ReportOptions.liveDanmakuReportCheck,
        (reasonType, reasonDesc, banUid) {
          // if (banUid) {
          //   final filter = ctr.filters;
          //   if (filter.dmUid.add(extra.mid)) {
          //     filter.count++;
          //     GStorage.localCache.put(
          //       LocalCacheKey.danmakuFilterRules,
          //       filter,
          //     );
          //   }
          //   DanmakuFilterHttp.danmakuFilterAdd(
          //     filter: extra.mid,
          //     type: 2,
          //   );
          // }
          return LiveHttp.liveDmReport(
            roomId: roomId,
            mid: extra.mid,
            msg: msg,
            reason: ReportOptions.liveDanmakuReport['']![reasonType]!,
            reasonId: reasonType,
            dmType: extra.dmType,
            idStr: extra.id,
            ts: extra.ts,
            sign: extra.ct,
          );
        },
      );
    } else {
      return SmartDialog.showToast('请先登录');
    }
  }
}

class HeaderControlState extends State<HeaderControl>
    with HeaderMixin, TimeBatteryMixin {
  @override
  late final PlPlayerController plPlayerController = widget.controller;
  late final VideoDetailController videoDetailCtr = widget.videoDetailCtr;
  PlayUrlModel get videoInfo => videoDetailCtr.data;
  static const TextStyle subTitleStyle = TextStyle(fontSize: 12);
  static const TextStyle titleStyle = TextStyle(fontSize: 14);

  String get heroTag => widget.heroTag;
  CommonIntroController get introController => widget.introController;

  @override
  bool get isPortrait => widget.isPortrait;
  @override
  late final horizontalScreen = videoDetailCtr.horizontalScreen;

  Box setting = GStorage.setting;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) onFullscreenLayoutChanged();
    });
  }

  @override
  void onFullscreenLayoutChanged() {
    if (introController.isClosed || videoDetailCtr.isClosed) return;
    final layout = plPlayerController.usesFullscreenLayout
        ? plPlayerController.fullscreenLayout.value
        : null;
    introController.setFullscreenOnlineTotal(
      !isFileSource && (layout?.shows(PlayerLayoutControl.online) ?? false),
      owner: this,
    );
    if (layout?.shows(PlayerLayoutControl.dmCount) ?? false) {
      videoDetailCtr.ensureDmCount();
    }
  }

  @override
  void dispose() {
    if (!introController.isClosed) {
      introController.setFullscreenOnlineTotal(false, owner: this);
    }
    super.dispose();
  }

  Future<void> _editFullscreenLayout() async {
    final controller = plPlayerController;
    if (!controller.usesFullscreenLayout ||
        controller.editingFullscreenLayout) {
      return;
    }
    final player = controller.videoPlayerController;
    final source = controller.dataSource;
    final generation = controller.activeSourceGeneration;
    final resume = controller.playerStatus.isPlaying;
    bool sameSession() =>
        mounted &&
        !videoDetailCtr.isClosed &&
        identical(controller, videoDetailCtr.plPlayerController) &&
        identical(player, controller.videoPlayerController) &&
        identical(source, controller.dataSource) &&
        generation == controller.activeSourceGeneration &&
        controller.isSourceOwnerActive(videoDetailCtr);
    controller.editingFullscreenLayout = true;
    try {
      if (resume) await controller.pause();
      if (!mounted || !sameSession()) return;
      await showGeneralDialog<void>(
        context: context,
        requestFocus: true,
        transitionDuration: const Duration(milliseconds: 150),
        pageBuilder: (context, animation, secondaryAnimation) =>
            FullscreenLayoutEditor(
              initial: controller.fullscreenLayout.value,
              initialToolbar: controller.toolbarPreferences.value,
              title: introController.videoDetail.value.title ?? '视频标题',
              removeSafeArea: controller.removeSafeArea,
              isMobile: PlatformUtils.isMobile,
              supportsPip:
                  (Platform.isAndroid && PiliAndroidHelper.isPipAvailable) ||
                  (Platform.isIOS && IOSPipHelper.isAvailable),
              onSave: controller.saveFullscreenLayout,
              onSaveWithToolbar: controller.saveFullscreenLayoutAndToolbar,
            ),
      );
    } finally {
      final current = sameSession();
      final foreground =
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
      final canRestore =
          mounted &&
          current &&
          foreground &&
          ModalRoute.of(context)?.isCurrent == true &&
          controller.usesFullscreenLayout &&
          !controller.isNativePip.value;
      controller.finishFullscreenLayoutEditing(applyOrientation: canRestore);
      if (canRestore) {
        controller.controls = true;
        if (resume) await controller.play(hideControls: false);
      }
    }
  }

  void _handleBack() {
    final canUseRouteBack =
        widget.onBack != null &&
        !plPlayerController.controlsLock.value &&
        !plPlayerController.isDesktopPip &&
        !plPlayerController.isPipMode &&
        !plPlayerController.isFullScreen.value &&
        (horizontalScreen || isPortrait);
    if (canUseRouteBack) {
      widget.onBack!();
      return;
    }
    plPlayerController.onPopInvokedWithResult(false, null);
  }

  /// 设置面板
  void _syncCurrentMediaSessionOnResume() {
    if (videoPlayerServiceHandler == null) {
      return;
    }

    if (introController case final LocalIntroController localIntroController) {
      localIntroController.onVideoDetailChange(videoDetailCtr.entry);
      return;
    }

    if (introController case final UgcIntroController ugcIntroController) {
      videoPlayerServiceHandler?.onVideoDetailChange(
        ugcIntroController.videoDetail.value,
        videoDetailCtr.cid.value,
        heroTag,
      );
      return;
    }

    if (introController case final PgcIntroController pgcIntroController) {
      pgcIntroController.queryVideoIntro();
    }
  }

  void showSettingSheet() {
    showBottomSheet((context, setState) {
      final theme = Theme.of(context);

      return Padding(
        padding: const EdgeInsets.all(12),
        child: Material(
          clipBehavior: Clip.hardEdge,
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.all(Radius.circular(12)),
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 14),
            children: [
              ListTile(
                dense: true,
                leading: const Icon(Icons.tune, size: 20),
                title: const Text('播放器顶部工具栏项目', style: titleStyle),
                onTap: () {
                  final scene = plPlayerController.toolbarScene;
                  Get.back();
                  showToolbarSettings(this.context, initialScene: scene);
                },
              ),
              if (plPlayerController.usesFullscreenLayout)
                ListTile(
                  dense: true,
                  leading: const Icon(
                    Icons.dashboard_customize_outlined,
                    size: 20,
                  ),
                  title: const Text('编辑全屏播放器布局', style: titleStyle),
                  onTap: () {
                    Get.back();
                    _editFullscreenLayout();
                  },
                ),
              ListTile(
                dense: true,
                onTap: () {
                  Get.back();
                  introController.viewLater();
                },
                leading: const Icon(Icons.watch_later_outlined, size: 20),
                title: const Text('添加至「稍后再看」', style: titleStyle),
              ),
              if (!plPlayerController.isDesktopPip &&
                  !plPlayerController.isPipMode &&
                  (isFullScreen ||
                      videoDetailCtr.canPopPage(isPortrait: isPortrait)))
                ListTile(
                  dense: true,
                  onTap: () {
                    Get.back();
                    final request = videoDetailCtr.onRequestInAppPip?.call();
                    if (request != null) unawaited(request);
                  },
                  leading: const Icon(
                    Icons.picture_in_picture_alt_outlined,
                    size: 20,
                  ),
                  title: const Text('应用内画中画', style: titleStyle),
                ),
              if (videoDetailCtr.epId == null)
                ListTile(
                  dense: true,
                  onTap: () {
                    Get.back();
                    videoDetailCtr.showNoteList(context);
                  },
                  leading: const Icon(Icons.note_alt_outlined, size: 20),
                  title: const Text('查看笔记', style: titleStyle),
                ),
              if (!isFileSource)
                ListTile(
                  dense: true,
                  onTap: () async {
                    final pageContext = this.context;
                    Get.back();
                    final confirmed = await showConfirmDialog(
                      context: pageContext,
                      title: const Text('确认缓存视频？'),
                      content: const Text('将打开离线缓存选择面板。'),
                    );
                    if (confirmed && pageContext.mounted) {
                      videoDetailCtr.onDownload(pageContext);
                    }
                  },
                  leading: const Icon(MdiIcons.folderDownloadOutline, size: 20),
                  title: const Text('离线缓存', style: titleStyle),
                ),
              if (widget.videoDetailCtr.cover.value.isNotEmpty)
                ListTile(
                  dense: true,
                  onTap: () {
                    Get.back();
                    ImageUtils.downloadImg([widget.videoDetailCtr.cover.value]);
                  },
                  leading: const Icon(Icons.image_outlined, size: 20),
                  title: const Text('保存封面', style: titleStyle),
                ),
              if (!isFileSource && videoDetailCtr.isUgc)
                ListTile(
                  dense: true,
                  onTap: () {
                    Get.back();
                    videoDetailCtr.toAudioPage();
                  },
                  leading: const Icon(Icons.headphones_outlined, size: 20),
                  title: const Text('听视频', style: titleStyle),
                ),
              if (PlatformUtils.isMobile)
                Obx(
                  () => ListTile(
                    dense: true,
                    onTap: () => plPlayerController.setContinuePlayInBackground(
                      onEnable: _syncCurrentMediaSessionOnResume,
                    ),
                    leading: const Icon(Icons.play_circle_outline, size: 20),
                    title: const Text('后台播放', style: titleStyle),
                    trailing: IgnorePointer(
                      child: Switch(
                        value:
                            plPlayerController.continuePlayInBackground.value,
                        onChanged: (_) {},
                      ),
                    ),
                  ),
                ),
              ListTile(
                dense: true,
                onTap: () {
                  Get.back();
                  shutdownTimerService.showScheduleExitDialog(
                    this.context,
                    isFullScreen: isFullScreen,
                  );
                },
                leading: const Icon(Icons.hourglass_top_outlined, size: 20),
                title: const Text('定时关闭', style: titleStyle),
                subtitle: shutdownTimerService.isActive
                    ? ShutdownPanel(
                        buildCountdownText: (text) =>
                            Text(text == null ? '已结束' : '剩余 $text'),
                        builder: (context, countdown, onCountdown, setState) =>
                            countdown,
                      )
                    : null,
              ),
              if (!isFileSource) ...[
                ListTile(
                  dense: true,
                  onTap: () {
                    Get.back();
                    videoDetailCtr.onCast();
                  },
                  leading: const Icon(Icons.cast, size: 20),
                  title: const Text('投屏', style: titleStyle),
                ),
                ListTile(
                  dense: true,
                  onTap: () {
                    Get.back();
                    videoDetailCtr.editPlayUrl();
                  },
                  leading: const Icon(Icons.link, size: 20),
                  title: const Text('播放地址', style: titleStyle),
                ),
                ListTile(
                  dense: true,
                  onTap: () {
                    Get.back();
                    videoDetailCtr.queryVideoUrl(fromReset: true);
                  },
                  leading: const Icon(Icons.refresh_outlined, size: 20),
                  title: const Text('重载视频', style: titleStyle),
                ),
              ],
              PopupListTile<SuperResolutionType>(
                dense: true,
                leading: const Icon(
                  Icons.stay_current_landscape_outlined,
                  size: 20,
                ),
                title: const Text('超分辨率', style: titleStyle),
                titleStyle: theme.textTheme.bodyLarge,
                value: () {
                  final value = plPlayerController.superResolutionType.value;
                  return (value, value.label);
                },
                itemBuilder: (_) => enumItemBuilder(SuperResolutionType.values),
                onSelected: (value, setState) {
                  plPlayerController.setShader(value);
                  setState();
                },
                descPosType: .subtitle,
                descStyle: subTitleStyle,
              ),
              if (PlatformUtils.isMobile)
                if (plPlayerController.videoPlayerController case final player?)
                  Builder(
                    builder: (context) => ListTile(
                      dense: true,
                      leading: const Icon(Icons.volume_up, size: 20),
                      title: const Text('播放器音量'),
                      subtitle: Text(
                        Pref.enableAppVolume
                            ? '应用内音量开启时不生效'
                            : '当前: ${Pref.playerVolume.toStringAsFixed(0)}%',
                      ),
                      onTap: () => showPlayerVolumeDialog(
                        context,
                        () => (context as Element).markNeedsBuild(),
                        onChanged: (value) => plPlayerController
                            .setVolumeCapped(player, value / 100),
                      ),
                    ),
                  ),
              if (!isFileSource)
                ListTile(
                  dense: true,
                  title: const Text('CDN 设置', style: titleStyle),
                  leading: const Icon(MdiIcons.cloudPlusOutline, size: 20),
                  subtitle: Text(
                    '当前：${VideoUtils.effectiveCdnDesc()}，无法播放请切换',
                    style: subTitleStyle,
                  ),
                  onTap: () async {
                    Get.back();
                    final result = await showDialog<CdnSelectResult>(
                      context: context,
                      builder: (context) => CdnSelectDialog(
                        sample: videoInfo.dash?.video?.firstWhereOrNull(
                          (item) =>
                              item.playUrls.any((url) => url.trim().isNotEmpty),
                        ),
                      ),
                    );
                    if (result != null) {
                      await applyCdnSelectResult(
                        result,
                        toastSuffix: '，正在重载视频',
                      );
                      videoDetailCtr.queryVideoUrl(fromReset: true);
                    }
                  },
                ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  spacing: 10,
                  children: [
                    if (PlatformUtils.isDesktop) ...[
                      ActionIconItem(
                        tooltip: '向左旋转',
                        onTap: () => videoDetailCtr.rotate = videoDetailCtr
                            .calcRotate(-90),
                        iconData: Icons.rotate_left,
                      ),
                      ActionIconItem(
                        tooltip: '向右旋转',
                        onTap: () => videoDetailCtr.rotate = videoDetailCtr
                            .calcRotate(90),
                        iconData: Icons.rotate_right,
                      ),
                    ],
                    Obx(
                      () => ActionRowLineItem(
                        text: " 左右翻转 ",
                        iconData: Icons.flip,
                        onTap: plPlayerController.flipX.toggle,
                        selectStatus: plPlayerController.flipX.value,
                      ),
                    ),
                    Obx(
                      () => ActionRowLineItem(
                        text: " 上下翻转 ",
                        iconData: CustomIcons.flip_rotate_90,
                        onTap: plPlayerController.flipY.toggle,
                        selectStatus: plPlayerController.flipY.value,
                      ),
                    ),
                    if ((isFileSource &&
                            !(plPlayerController.dataSource as FileSource)
                                .isMp4) ||
                        (!isFileSource &&
                            videoDetailCtr.audioUrl?.isNotEmpty == true))
                      Obx(() {
                        final onlyPlayAudio =
                            plPlayerController.onlyPlayAudio.value;
                        return ActionRowLineItem(
                          iconData: Icons.headphones,
                          onTap: () async {
                            plPlayerController.onlyPlayAudio.value =
                                !onlyPlayAudio;
                            final player =
                                plPlayerController.videoPlayerController;
                            if (player == null) {
                              await videoDetailCtr.playerInit();
                              return;
                            }
                            // If the player was opened with the standalone
                            // audio URL, there is no video track to restore.
                            if (onlyPlayAudio &&
                                player.state.tracks.video.length <= 2) {
                              await videoDetailCtr.playerInit();
                            } else {
                              await plPlayerController
                                  .applyOnlyPlayAudioTrack();
                            }
                          },
                          text: " 听视频 ",
                          selectStatus: onlyPlayAudio,
                        );
                      }),
                    if (PlatformUtils.isMobile)
                      Obx(
                        () => ActionRowLineItem(
                          iconData: Icons.play_circle_outline,
                          onTap: () =>
                              plPlayerController.setContinuePlayInBackground(
                                onEnable: _syncCurrentMediaSessionOnResume,
                              ),
                          text: " 后台播放 ",
                          selectStatus:
                              plPlayerController.continuePlayInBackground.value,
                        ),
                      ),
                  ],
                ),
              ),
              if (!isFileSource) ...[
                ListTile(
                  dense: true,
                  onTap: () {
                    Get.back();
                    showSetVideoQa();
                  },
                  leading: const Icon(Icons.play_circle_outline, size: 20),
                  title: const Text('选择画质', style: titleStyle),
                  subtitle: Text(
                    '当前画质 ${videoDetailCtr.currentVideoQa.value?.desc}',
                    style: subTitleStyle,
                  ),
                ),
                if (videoDetailCtr.currentAudioQa != null)
                  ListTile(
                    dense: true,
                    onTap: () {
                      Get.back();
                      showSetAudioQa();
                    },
                    leading: const Icon(Icons.album_outlined, size: 20),
                    title: const Text('选择音质', style: titleStyle),
                    subtitle: Text(
                      '当前音质 ${videoDetailCtr.currentAudioQa!.desc}',
                      style: subTitleStyle,
                    ),
                  ),
                ListTile(
                  dense: true,
                  onTap: () {
                    Get.back();
                    showSetDecodeFormats();
                  },
                  leading: const Icon(Icons.av_timer_outlined, size: 20),
                  title: const Text('解码格式', style: titleStyle),
                  subtitle: Text(
                    '当前解码格式 ${videoDetailCtr.currentDecodeFormats.description}',
                    style: subTitleStyle,
                  ),
                ),
              ],
              PopupListTile(
                dense: true,
                leading: const Icon(Icons.repeat, size: 20),
                title: const Text('播放顺序', style: titleStyle),
                titleStyle: theme.textTheme.bodyLarge,
                value: () {
                  final value = plPlayerController.playRepeat;
                  return (value, value.label);
                },
                itemBuilder: (_) => enumItemBuilder(PlayRepeat.values),
                onSelected: (value, setState) {
                  plPlayerController.setPlayRepeat(value);
                  setState();
                },
                descPosType: .subtitle,
                descStyle: subTitleStyle,
              ),
              ListTile(
                dense: true,
                onTap: () {
                  Get.back();
                  showDanmakuPool();
                },
                leading: const Icon(CustomIcons.dm_on, size: 20),
                title: const Text('弹幕列表', style: titleStyle),
              ),
              ListTile(
                dense: true,
                onTap: () {
                  Get.back();
                  showSetDanmaku();
                },
                leading: const Icon(CustomIcons.dm_settings, size: 20),
                title: const Text('弹幕设置', style: titleStyle),
              ),
              ListTile(
                dense: true,
                onTap: () {
                  Get.back();
                  showSetSubtitle();
                },
                leading: const Icon(Icons.subtitles_outlined, size: 20),
                title: const Text('字幕设置', style: titleStyle),
              ),
              ListTile(
                dense: true,
                onTap: () async {
                  Get.back();
                  try {
                    final result = await FilePicker.pickFile(
                      type: .custom,
                      allowedExtensions: const [
                        'json',
                        'vtt',
                        'srt',
                        'ass',
                        'bcc',
                      ],
                    );
                    if (result != null) {
                      final file = result.xFile;
                      final path = file.path;
                      final name = file.name;
                      final length = videoDetailCtr.subtitles.length;
                      if (name.endsWith('.json') || name.endsWith('.bcc')) {
                        final file = File(path);
                        final stream = file.openRead().transform(utf8.decoder);
                        final buffer = StringBuffer();
                        await for (final chunk in stream) {
                          if (!mounted) return;
                          buffer.write(chunk);
                        }
                        if (!mounted) return;
                        String sub = buffer.toString();
                        sub = await compute<List, String>(
                          SubtitleUtils.json2Vtt,
                          jsonDecode(sub)['body'],
                        );
                        if (!mounted) return;
                        videoDetailCtr.vttSubtitles[length] = (
                          isData: true,
                          id: sub,
                        );
                      } else {
                        videoDetailCtr.vttSubtitles[length] = (
                          isData: false,
                          id: path,
                        );
                      }
                      videoDetailCtr.subtitles.add(
                        Subtitle(
                          lan: '',
                          lanDoc: name.split('.').firstOrNull ?? name,
                        ),
                      );
                      await videoDetailCtr.setSubtitle(length + 1);
                    }
                  } catch (e) {
                    SmartDialog.showToast('加载失败: $e');
                  }
                },
                leading: const Icon(Icons.file_open_outlined, size: 20),
                title: const Text('加载字幕', style: titleStyle),
              ),
              if (!videoDetailCtr.isFileSource &&
                  videoDetailCtr.subtitles.isNotEmpty)
                ListTile(
                  dense: true,
                  onTap: () {
                    Get.back();
                    onExportSubtitle();
                  },
                  leading: const Icon(Icons.download_outlined, size: 20),
                  title: const Text('保存字幕', style: titleStyle),
                ),
              if (plPlayerController.videoPlayerController != null &&
                  !plPlayerController.onlyPlayAudio.value)
                ListTile(
                  dense: true,
                  title: const Text('视频参数', style: titleStyle),
                  leading: const Icon(Icons.tune, size: 20),
                  onTap: () {
                    Get.back();
                    showVideoPictureParameters();
                  },
                ),
              if (plPlayerController.videoPlayerController case final player?)
                ListTile(
                  dense: true,
                  title: const Text('播放信息', style: titleStyle),
                  leading: const Icon(Icons.info_outline, size: 20),
                  onTap: () => showPlayerInfo(context, player: player),
                ),
              ListTile(
                dense: true,
                onTap: () {
                  if (!Accounts.main.isLogin) {
                    SmartDialog.showToast('账号未登录');
                    return;
                  }
                  Get.back();
                  PageUtils.reportVideo(videoDetailCtr.aid);
                },
                leading: const Icon(Icons.error_outline, size: 20),
                title: const Text('举报', style: titleStyle),
              ),
            ],
          ),
        ),
      );
    });
  }

  static void showPlayerInfo(
    BuildContext context, {
    required NativePlayer player,
  }) {
    final hwdec = player.getProperty('hwdec-current');
    final volume = player.getProperty('volume');
    showDialog(
      context: context,
      builder: (context) {
        final state = player.state;
        final colorScheme = ColorScheme.of(context);
        return AlertDialog(
          title: const Text('播放信息'),
          contentPadding: const EdgeInsets.only(top: 16),
          content: Material(
            type: MaterialType.transparency,
            child: ListTileTheme(
              contentPadding: const .symmetric(horizontal: 24),
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    ListTile(
                      dense: true,
                      title: const Text("Resolution"),
                      subtitle: Text('${state.width}x${state.height}'),
                      onTap: () => Utils.copyText(
                        'Resolution\n${state.width}x${state.height}',
                      ),
                    ),
                    ListTile(
                      dense: true,
                      title: const Text("VideoParams"),
                      subtitle: Text(state.videoParams.toString()),
                      onTap: () =>
                          Utils.copyText('VideoParams\n${state.videoParams}'),
                    ),
                    ListTile(
                      dense: true,
                      title: const Text("AudioParams"),
                      subtitle: Text(state.audioParams.toString()),
                      onTap: () =>
                          Utils.copyText('AudioParams\n${state.audioParams}'),
                    ),
                    ListTile(
                      dense: true,
                      title: const Text("Media"),
                      subtitle: Text(state.playlist.toString()),
                      onTap: () => Utils.copyText('Media\n${state.playlist}'),
                    ),
                    ListTile(
                      dense: true,
                      title: const Text("AudioTrack"),
                      subtitle: Text(state.track.audio.toString()),
                      onTap: () =>
                          Utils.copyText('AudioTrack\n${state.track.audio}'),
                    ),
                    ListTile(
                      dense: true,
                      title: const Text("VideoTrack"),
                      subtitle: Text(state.track.video.toString()),
                      onTap: () =>
                          Utils.copyText('VideoTrack\n${state.track.video}'),
                    ),
                    ListTile(
                      dense: true,
                      title: const Text("rate"),
                      subtitle: Text(state.rate.toString()),
                      onTap: () => Utils.copyText('rate\n${state.rate}'),
                    ),
                    ListTile(
                      dense: true,
                      title: const Text("Volume"),
                      subtitle: Text(volume),
                      onTap: () => Utils.copyText('Volume\n$volume'),
                    ),
                    ListTile(
                      dense: true,
                      title: const Text('hwdec'),
                      subtitle: Text(hwdec),
                      onTap: () => Utils.copyText('hwdec\n$hwdec'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: Get.back,
              child: Text(
                '确定',
                style: TextStyle(color: colorScheme.outline),
              ),
            ),
          ],
        );
      },
    );
  }

  /// 选择画质
  void showSetVideoQa() {
    if (videoInfo.dash == null) {
      SmartDialog.showToast('当前视频不支持选择画质');
      return;
    }
    final VideoQuality? currentVideoQa = videoDetailCtr.currentVideoQa.value;
    if (currentVideoQa == null) return;

    final videoFormat = (videoInfo.supportFormats ?? const <FormatItem>[])
        .where((item) => item.quality != null)
        .toList(growable: false);
    if (videoFormat.isEmpty) {
      SmartDialog.showToast('当前视频没有可选画质');
      return;
    }

    /// 总质量分类
    final int totalQaSam = videoFormat.length;
    final playableQualityIds = videoInfo.playableQualityIds;

    showBottomSheet(
      (context, setState) {
        final theme = Theme.of(context);
        return Padding(
          padding: const EdgeInsets.all(12),
          child: Material(
            clipBehavior: Clip.hardEdge,
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.all(Radius.circular(12)),
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 45,
                    child: GestureDetector(
                      onTap: () => SmartDialog.showToast(
                        '“试看”由官方接口决定；标灰表示未返回可播放流。4K 和杜比视界播放效果可能不佳',
                      ),
                      child: Row(
                        spacing: 8,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text('选择画质', style: titleStyle),
                          Icon(
                            Icons.info_outline,
                            size: 16,
                            color: theme.colorScheme.outline,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                SliverList.builder(
                  itemCount: totalQaSam,
                  itemBuilder: (context, index) {
                    final item = videoFormat[index];
                    final isCurr = currentVideoQa.code == item.quality;
                    final enabled = playableQualityIds.contains(item.quality);
                    final isPreview = videoInfo.isPreviewQuality(item.quality);
                    final capabilityLabel = isPreview
                        ? videoInfo.playableCapabilityLabel(item.quality)
                        : null;
                    final badgeLabel = !isPreview
                        ? null
                        : capabilityLabel == null
                        ? '试看'
                        : '试看/$capabilityLabel';
                    return ListTile(
                      dense: true,
                      onTap: () {
                        if (isCurr) {
                          return;
                        }
                        Get.back();
                        final int quality = item.quality!;
                        videoDetailCtr.switchVideoQuality(quality);
                      },
                      enabled: enabled,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 20,
                      ),
                      title: Row(
                        spacing: 6,
                        children: [
                          Flexible(child: Text(item.newDesc ?? '')),
                          if (badgeLabel != null)
                            PBadge(
                              isStack: false,
                              text: badgeLabel,
                              type: PBadgeType.primary,
                            ),
                        ],
                      ),
                      trailing: isCurr
                          ? Icon(
                              Icons.done,
                              color: theme.colorScheme.primary,
                            )
                          : Text(
                              item.format ?? '',
                              style: subTitleStyle,
                            ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// 选择音质
  void showSetAudioQa() {
    final currentAudioQa = videoDetailCtr.currentAudioQa;
    final audio = (videoInfo.dash?.audio ?? const <AudioItem>[])
        .where(
          (item) =>
              item.id != null &&
              item.playUrls.any((url) => url.trim().isNotEmpty),
        )
        .toList(growable: false);
    if (currentAudioQa == null || audio.isEmpty) {
      SmartDialog.showToast('当前视频没有可选音质');
      return;
    }
    showBottomSheet(
      (context, setState) {
        final theme = Theme.of(context);
        return Padding(
          padding: const EdgeInsets.all(12),
          child: Material(
            clipBehavior: Clip.hardEdge,
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.all(Radius.circular(12)),
            child: CustomScrollView(
              slivers: [
                const SliverToBoxAdapter(
                  child: SizedBox(
                    height: 45,
                    child: Center(
                      child: Text('选择音质', style: titleStyle),
                    ),
                  ),
                ),
                SliverList.builder(
                  itemCount: audio.length,
                  itemBuilder: (context, index) {
                    final item = audio[index];
                    final isCurr = currentAudioQa.code == item.id;
                    return ListTile(
                      dense: true,
                      onTap: () async {
                        if (isCurr) {
                          return;
                        }
                        Get.back();
                        final int quality = item.id!;
                        final newQa = AudioQuality.fromCode(quality);
                        videoDetailCtr
                          ..plPlayerController.cacheAudioQa = newQa.code
                          ..currentAudioQa = newQa
                          ..updatePlayer();

                        SmartDialog.showToast("音质已变为：${newQa.desc}");

                        // update
                        if (!plPlayerController.tempPlayerConf) {
                          setting.put(
                            await ConnectivityUtils.isWiFi
                                ? SettingBoxKey.defaultAudioQa
                                : SettingBoxKey.defaultAudioQaCellular,
                            quality,
                          );
                        }
                      },
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 20,
                      ),
                      title: Text(item.quality),
                      subtitle: Text(
                        item.codecs ?? '',
                        style: subTitleStyle,
                      ),
                      trailing: isCurr
                          ? Icon(
                              Icons.done,
                              color: theme.colorScheme.primary,
                            )
                          : null,
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // 选择解码格式
  void showSetDecodeFormats() {
    final firstCode = videoDetailCtr.firstVideo.quality.code;
    // 当前视频可用的解码格式
    final videoFormat = videoInfo.supportFormats!;

    final list = videoFormat.firstWhere((e) => e.quality == firstCode).codecs;
    if (list == null) {
      SmartDialog.showToast('当前视频不支持选择解码格式');
      return;
    }

    // 当前选中的解码格式
    final curCodecs = videoDetailCtr.currentDecodeFormats.codes;
    showBottomSheet(
      (context, setState) {
        final colorScheme = ColorScheme.of(context);
        return Padding(
          padding: const EdgeInsets.all(12),
          child: Material(
            clipBehavior: Clip.hardEdge,
            color: colorScheme.surface,
            borderRadius: const BorderRadius.all(Radius.circular(12)),
            child: Column(
              children: [
                const SizedBox(
                  height: 45,
                  child: Center(
                    child: Text('选择解码格式', style: titleStyle),
                  ),
                ),
                Expanded(
                  child: CustomScrollView(
                    slivers: [
                      SliverList.builder(
                        itemCount: list.length,
                        itemBuilder: (context, index) {
                          final item = list[index];
                          final format = VideoDecodeFormatType.fromString(item);
                          final isCurr = curCodecs.any(item.startsWith);
                          return ListTile(
                            dense: true,
                            onTap: () {
                              if (isCurr) return;
                              Get.back();
                              videoDetailCtr
                                ..currentDecodeFormats = format
                                ..updatePlayer();
                              SmartDialog.showToast("解码已变为：${format.name}");
                            },
                            contentPadding: const .symmetric(horizontal: 20),
                            title: Text(format.description),
                            subtitle: Text(item, style: subTitleStyle),
                            trailing: isCurr
                                ? Icon(Icons.done, color: colorScheme.primary)
                                : null,
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void onExportSubtitle() {
    showDialog(
      context: context,
      builder: (context) {
        SubtitleFormat format = .vtt;
        final subtitles = videoDetailCtr.subtitles;
        final secondary = ColorScheme.of(context).secondary;
        return SimpleDialog(
          clipBehavior: .hardEdge,
          contentPadding: const .only(bottom: 12),
          titlePadding: const .fromLTRB(20, 20, 20, 12),
          title: Row(
            children: [
              const Expanded(child: Text('保存字幕')),
              const Text('格式: ', style: TextStyle(fontSize: 14)),
              Builder(
                builder: (context) => PopupMenuButton<SubtitleFormat>(
                  tooltip: '',
                  initialValue: format,
                  onSelected: (value) {
                    format = value;
                    (context as Element).markNeedsBuild();
                  },
                  itemBuilder: (_) => SubtitleFormat.values
                      .map(
                        (e) => PopupMenuItem(
                          value: e,
                          height: 35,
                          child: Text(e.label),
                        ),
                      )
                      .toList(),
                  child: Padding(
                    padding: const .symmetric(horizontal: 2, vertical: 5),
                    child: Text.rich(
                      style: .new(fontSize: 14, color: secondary),
                      TextSpan(
                        children: [
                          TextSpan(text: format.label),
                          WidgetSpan(
                            alignment: .middle,
                            child: Icon(
                              size: 14,
                              MdiIcons.unfoldMoreHorizontal,
                              color: secondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          children: List.generate(subtitles.length, (i) {
            final item = subtitles[i];
            return DialogOption(
              onPressed: () async {
                Get.back();
                final url = item.subtitleUrl;
                if (url == null || url.isEmpty) return;
                try {
                  final Uint8List bytes;
                  switch (format) {
                    case .vtt || .srt:
                      var subtitle = format == .vtt
                          ? videoDetailCtr.vttSubtitles[i]?.id
                          : null;
                      if (subtitle == null) {
                        final res = await VideoHttp.getSubtitles(
                          item.subtitleUrl!,
                          format: format,
                        );
                        if (res == null) return;
                        subtitle = res;
                        if (format == .vtt) {
                          videoDetailCtr.vttSubtitles[i] = (
                            isData: true,
                            id: res,
                          );
                        }
                      }
                      bytes = utf8.encode(subtitle);
                    case .json:
                      final res = await Request.dio.get<Uint8List>(
                        url.http2https,
                        options: Options(
                          responseType: .bytes,
                          headers: Constants.baseHeaders,
                          extra: {'account': const NoAccount()},
                        ),
                      );
                      if (res.statusCode != 200) return;
                      bytes = Uint8List.fromList(
                        Request.responseBytesDecoder(
                          res.data!,
                          res.headers.map,
                        ),
                      );
                  }
                  final videoDetail = introController.videoDetail.value;
                  final name =
                      '${videoDetail.title}-${videoDetail.owner?.name}(${videoDetail.owner?.mid})-${videoDetailCtr.bvid}-${videoDetailCtr.cid.value}-${item.lanDoc}.${format.name}'
                          .replaceAll(
                            Platform.isWindows ? RegExp(r'[<>:/\\|?*"]') : '/',
                            '_',
                          );
                  // Reserved characters may not be used in file names. See: https://docs.microsoft.com/en-us/windows/win32/fileio/naming-a-file#naming-conventions
                  StorageUtils.saveBytes2File(name: name, bytes: bytes);
                } catch (e, s) {
                  Utils.reportError(e, s);
                  SmartDialog.showToast(e.toString());
                }
              },
              child: Text(item.lanDoc ?? item.lan),
            );
          }),
        );
      },
    );
  }

  double get subtitleFontScale => plPlayerController.subtitleFontScale;
  double get subtitleFontScaleFS => plPlayerController.subtitleFontScaleFS;
  int get subtitlePaddingH => plPlayerController.subtitlePaddingH;
  int get subtitlePaddingB => plPlayerController.subtitlePaddingB;
  double get subtitleBgOpacity => plPlayerController.subtitleBgOpacity;
  double get subtitleStrokeWidth => plPlayerController.subtitleStrokeWidth;
  int get subtitleFontWeight => plPlayerController.subtitleFontWeight;

  /// 字幕设置
  void showSetSubtitle() {
    int segment = 0;
    showBottomSheet(
      padding: () => isFullScreen ? const .only(bottom: 70) : .zero,
      (context, setState) {
        final theme = Theme.of(context);

        const EdgeInsets sliderPadding = .symmetric(vertical: 16);

        final sliderTheme = SliderThemeData(
          trackHeight: 10,
          padding: const .symmetric(horizontal: 6),
          trackShape: const MSliderTrackShape(),
          thumbColor: theme.colorScheme.primary,
          activeTrackColor: theme.colorScheme.primary,
          inactiveTrackColor: theme.colorScheme.onInverseSurface,
          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.0),
        );

        final isPrimary = segment == 0;
        final subtitleFontScale = isPrimary
            ? this.subtitleFontScale
            : plPlayerController.subtitleSecondaryFontScale;
        final subtitleFontScaleFS = isPrimary
            ? this.subtitleFontScaleFS
            : plPlayerController.subtitleSecondaryFontScaleFS;
        final subtitleFontWeight = isPrimary
            ? this.subtitleFontWeight
            : plPlayerController.subtitleSecondaryFontWeight;
        final subtitleStrokeWidth = isPrimary
            ? this.subtitleStrokeWidth
            : plPlayerController.subtitleSecondaryStrokeWidth;
        final subtitleBgOpacity = isPrimary
            ? this.subtitleBgOpacity
            : plPlayerController.subtitleSecondaryBgOpacity;

        void update(VoidCallback apply) {
          apply();
          plPlayerController.updateSubtitleStyle();
          setState(() {});
        }

        void updateStrokeWidth(double val) => update(() {
          if (isPrimary) {
            plPlayerController.subtitleStrokeWidth = val;
          } else {
            plPlayerController.subtitleSecondaryStrokeWidth = val;
          }
        });

        void updateOpacity(double val) => update(() {
          if (isPrimary) {
            plPlayerController.subtitleBgOpacity = val.toPrecision(2);
          } else {
            plPlayerController.subtitleSecondaryBgOpacity = val.toPrecision(2);
          }
        });

        void updateBottomPadding(double val) => update(() {
          plPlayerController.subtitlePaddingB = val.round();
        });

        void updateHorizontalPadding(double val) => update(() {
          plPlayerController.subtitlePaddingH = val.round();
        });

        void updateFontScaleFS(double val) => update(() {
          if (isPrimary) {
            plPlayerController.subtitleFontScaleFS = val.toPrecision(2);
          } else {
            plPlayerController.subtitleSecondaryFontScaleFS = val.toPrecision(
              2,
            );
          }
        });

        void updateFontScale(double val) => update(() {
          if (isPrimary) {
            plPlayerController.subtitleFontScale = val.toPrecision(2);
          } else {
            plPlayerController.subtitleSecondaryFontScale = val.toPrecision(2);
          }
        });

        void updateFontWeight(double val) => update(() {
          if (isPrimary) {
            plPlayerController.subtitleFontWeight = val.toInt();
          } else {
            plPlayerController.subtitleSecondaryFontWeight = val.toInt();
          }
        });

        void updateSecondarySpacing(double val) => update(() {
          plPlayerController.subtitleSecondarySpacing = val;
        });

        return Padding(
          padding: const EdgeInsets.all(12),
          child: Material(
            clipBehavior: Clip.hardEdge,
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.all(Radius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: SliderTheme(
                data: sliderTheme,
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    const SizedBox(
                      height: 45,
                      child: Center(child: Text('字幕设置', style: titleStyle)),
                    ),
                    Center(
                      child: SegmentedButton<int>(
                        showSelectedIcon: false,
                        style: const ButtonStyle(
                          visualDensity: VisualDensity.compact,
                        ),
                        segments: const [
                          ButtonSegment(value: 0, label: Text('主字幕')),
                          ButtonSegment(value: 1, label: Text('副字幕')),
                        ],
                        selected: {segment},
                        onSelectionChanged: (value) =>
                            setState(() => segment = value.first),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '字体大小 ${(subtitleFontScale * 100).toStringAsFixed(1)}%',
                        ),
                        resetBtn(
                          theme,
                          isPrimary ? '100.0%' : '80.0%',
                          () => updateFontScale(isPrimary ? 1.0 : 0.8),
                        ),
                      ],
                    ),
                    Padding(
                      padding: sliderPadding,
                      child: Slider(
                        min: 0.5,
                        max: 2.5,
                        value: subtitleFontScale,
                        divisions: 200,
                        label:
                            '${(subtitleFontScale * 100).toStringAsFixed(1)}%',
                        onChanged: updateFontScale,
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '全屏字体大小 ${(subtitleFontScaleFS * 100).toStringAsFixed(1)}%',
                        ),
                        resetBtn(
                          theme,
                          isPrimary ? '150.0%' : '110.0%',
                          () => updateFontScaleFS(isPrimary ? 1.5 : 1.1),
                        ),
                      ],
                    ),
                    Padding(
                      padding: sliderPadding,
                      child: Slider(
                        min: 0.5,
                        max: 2.5,
                        value: subtitleFontScaleFS,
                        divisions: 200,
                        label:
                            '${(subtitleFontScaleFS * 100).toStringAsFixed(1)}%',
                        onChanged: updateFontScaleFS,
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('字体粗细 ${subtitleFontWeight + 1}（可能无法精确调节）'),
                        resetBtn(theme, 6, () => updateFontWeight(5)),
                      ],
                    ),
                    Padding(
                      padding: sliderPadding,
                      child: Slider(
                        min: 0,
                        max: 8,
                        value: subtitleFontWeight.toDouble(),
                        divisions: 8,
                        label: '${subtitleFontWeight + 1}',
                        onChanged: updateFontWeight,
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('描边粗细 $subtitleStrokeWidth'),
                        resetBtn(theme, 2.0, () => updateStrokeWidth(2.0)),
                      ],
                    ),
                    Padding(
                      padding: sliderPadding,
                      child: Slider(
                        min: 0,
                        max: 5,
                        value: subtitleStrokeWidth,
                        divisions: 10,
                        label: '$subtitleStrokeWidth',
                        onChanged: updateStrokeWidth,
                      ),
                    ),
                    if (isPrimary) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('左右边距 $subtitlePaddingH'),
                          resetBtn(
                            theme,
                            24,
                            () => updateHorizontalPadding(24),
                          ),
                        ],
                      ),
                      Padding(
                        padding: sliderPadding,
                        child: Slider(
                          min: 0,
                          max: 100,
                          value: subtitlePaddingH.toDouble(),
                          divisions: 100,
                          label: '$subtitlePaddingH',
                          onChanged: updateHorizontalPadding,
                        ),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('底部边距 $subtitlePaddingB'),
                          resetBtn(theme, 24, () => updateBottomPadding(24)),
                        ],
                      ),
                      Padding(
                        padding: sliderPadding,
                        child: Slider(
                          min: 0,
                          max: 200,
                          value: subtitlePaddingB.toDouble(),
                          divisions: 200,
                          label: '$subtitlePaddingB',
                          onChanged: updateBottomPadding,
                        ),
                      ),
                    ] else ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '与主字幕间距 ${plPlayerController.subtitleSecondarySpacing.toStringAsFixed(1)}',
                          ),
                          resetBtn(
                            theme,
                            4.0,
                            () => updateSecondarySpacing(4.0),
                          ),
                        ],
                      ),
                      Padding(
                        padding: sliderPadding,
                        child: Slider(
                          min: 0,
                          max: 40,
                          divisions: 40,
                          value: plPlayerController.subtitleSecondarySpacing,
                          label: plPlayerController.subtitleSecondarySpacing
                              .toStringAsFixed(1),
                          onChanged: updateSecondarySpacing,
                        ),
                      ),
                    ],
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '背景不透明度 ${(subtitleBgOpacity * 100).toStringAsFixed(1)}%',
                        ),
                        resetBtn(theme, '67%', () => updateOpacity(0.67)),
                      ],
                    ),
                    Padding(
                      padding: sliderPadding,
                      child: Slider(
                        min: 0,
                        max: 1,
                        divisions: 100,
                        value: subtitleBgOpacity,
                        onChanged: updateOpacity,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    )?.whenComplete(plPlayerController.putSubtitleSettings);
  }

  void showDanmakuPool() {
    final ctr = plPlayerController.danmakuController;
    if (ctr == null) return;
    showBottomSheet((context, setState) {
      final theme = Theme.of(context);
      return Container(
        margin: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.all(Radius.circular(12)),
        ),
        child: Column(
          children: [
            Container(
              height: 45,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: theme.colorScheme.outline.withValues(alpha: 0.1),
                  ),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('弹幕列表'),
                  iconButton(
                    onPressed: () => setState(() {}),
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Material(
                type: .transparency,
                clipBehavior: .hardEdge,
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(12),
                ),
                child: CustomScrollView(
                  slivers: [
                    ?_buildDanmakuList(ctr.staticDanmaku.nonNulls.toList()),
                    ?_buildDanmakuList(
                      ctr.scrollDanmaku.expand((e) => e).toList(),
                    ),
                    ?_buildDanmakuList(ctr.specialDanmaku.toList()),
                    const SliverToBoxAdapter(child: SizedBox(height: 12)),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    });
  }

  Widget? _buildDanmakuList(List<DanmakuItem<DanmakuExtra>> list) {
    if (list.isEmpty) return null;

    return SliverList.builder(
      itemCount: list.length,
      itemBuilder: (context, index) {
        final item = list[index];
        final extra = item.content.extra! as VideoDanmaku;
        return ListTile(
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14),
          onLongPress: () => Utils.copyText(item.content.text),
          title: Text(
            item.content.text,
            style: const TextStyle(fontSize: 14),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Builder(
                builder: (context) => Stack(
                  clipBehavior: Clip.none,
                  children: [
                    iconButton(
                      onPressed: () async {
                        if (await HeaderControl.likeDanmaku(
                              extra,
                              plPlayerController.cid!,
                            ) &&
                            context.mounted) {
                          (context as Element).markNeedsBuild();
                        }
                      },
                      icon: extra.isLike
                          ? const Icon(CustomIcons.player_dm_tip_like_solid)
                          : const Icon(CustomIcons.player_dm_tip_like),
                    ),
                    if (extra.like > 0)
                      Positioned(
                        left: 24.5,
                        top: 1.5,
                        child: Text(
                          extra.like.toString(),
                          style: const TextStyle(
                            fontSize: 10.5,
                            letterSpacing: 0,
                            // fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (item.content.selfSend)
                iconButton(
                  onPressed: () => HeaderControl.deleteDanmaku(
                    extra.id,
                    plPlayerController.cid!,
                  ).then((_) => item.expired = true),
                  icon: const Icon(CustomIcons.player_dm_tip_recall),
                )
              else
                iconButton(
                  onPressed: () => HeaderControl.reportDanmaku(
                    context,
                    extra: extra,
                    ctr: plPlayerController,
                  ),
                  icon: const Icon(CustomIcons.player_dm_tip_back),
                ),
            ],
          ),
        );
      },
    );
  }

  late final isFileSource = videoDetailCtr.isFileSource;

  void _showLocalAdSegments() {
    final controller = videoDetailCtr;
    final revision = controller.localAdSourceRevision.value;
    bool isCurrent() =>
        mounted &&
        !controller.isClosed &&
        controller.localAdSourceRevision.value == revision &&
        controller.supportsLocalAdDetection &&
        Pref.enableLocalAdDetection;

    unawaited(
      showLocalAdSegmentsDialog(
        context,
        isCurrent: isCurrent,
        segments: () => controller.localAdSegments,
        isLoading: () => controller.localAdIsLoading.value,
        refreshFailed: () => controller.localAdRefreshFailed.value,
        onRefresh: () async {
          if (isCurrent()) await controller.refreshLocalAdSegments();
        },
        durationMs: () => controller.localAdDurationMs,
        canJump: controller.canJumpToLocalAd,
        onPreview: (item) async {
          if (isCurrent()) await controller.jumpToLocalAd(item, toEnd: false);
        },
        onSkip: (item) async {
          if (isCurrent()) await controller.jumpToLocalAd(item, toEnd: true);
        },
      ),
    );
  }

  static const btnWidth = 40.0;
  static const btnHeight = 34.0;
  static const btnStyle = ButtonStyle(padding: WidgetStatePropertyAll(.zero));

  Widget _buildSponsorStatusControl() => Obx(() {
    if (videoDetailCtr.sponsorBlockIsLoading) {
      return const SizedBox(
        width: btnWidth,
        height: btnHeight,
        child: Center(
          child: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          ),
        ),
      );
    }
    if (videoDetailCtr.sponsorBlockCanRetry) {
      return SizedBox(
        width: btnWidth,
        height: btnHeight,
        child: IconButton(
          tooltip: '重试加载片段',
          style: btnStyle,
          onPressed: videoDetailCtr.retrySponsorBlock,
          icon: const Icon(Icons.refresh, size: 19, color: Colors.white),
        ),
      );
    }
    return videoDetailCtr.segmentList.isNotEmpty
        ? SizedBox(
            width: btnWidth,
            height: btnHeight,
            child: IconButton(
              tooltip: '片段信息',
              style: btnStyle,
              onPressed: videoDetailCtr.showSBDetail,
              icon: const Icon(
                MdiIcons.advertisements,
                size: 19,
                color: Colors.white,
              ),
            ),
          )
        : const SizedBox.shrink();
  });

  @override
  Widget build(BuildContext context) {
    final isFullScreen = this.isFullScreen;
    final isFSOrPip = isFullScreen || plPlayerController.isDesktopPip;
    final layout = plPlayerController.usesFullscreenLayout
        ? plPlayerController.fullscreenLayout.value
        : null;
    final showFSActionItem =
        !isFileSource &&
        isFSOrPip &&
        (layout != null || plPlayerController.showFSActionItem);
    final showOnline =
        !isFileSource &&
        (layout?.shows(PlayerLayoutControl.online) ??
            introController.isShowOnlineTotal);
    final showDmCount =
        !isFileSource &&
        (layout?.shows(PlayerLayoutControl.dmCount) ??
            introController.isShowDmCount);
    showCurrTimeIfNeeded(isFullScreen);

    final actionWidgets = <PlayerLayoutControl, Widget>{
      PlayerLayoutControl.like: SizedBox(
        width: btnWidth,
        height: btnHeight,
        child: Obx(
          () => ActionItem(
            expand: false,
            icon: const Icon(FontAwesomeIcons.thumbsUp, color: Colors.white),
            selectIcon: const Icon(FontAwesomeIcons.solidThumbsUp),
            selectStatus: introController.hasLike.value,
            semanticsLabel: '点赞',
            animation: introController.tripleAnimation,
            onStartTriple: () {
              plPlayerController.tripling = true;
              introController.onStartTriple();
            },
            onCancelTriple: ([bool isTapUp = false]) {
              plPlayerController
                ..tripling = false
                ..hideTaskControls();
              introController.onCancelTriple(isTapUp);
            },
          ),
        ),
      ),
      PlayerLayoutControl.coin: SizedBox(
        width: btnWidth,
        height: btnHeight,
        child: Obx(
          () => ActionItem(
            expand: false,
            animation: introController.tripleAnimation,
            icon: const Icon(FontAwesomeIcons.b, color: Colors.white),
            selectIcon: const Icon(FontAwesomeIcons.b),
            onTap: introController.actionCoinVideo,
            selectStatus: introController.hasCoin,
            semanticsLabel: '投币',
          ),
        ),
      ),
      PlayerLayoutControl.favorite: SizedBox(
        width: btnWidth,
        height: btnHeight,
        child: Obx(
          () => ActionItem(
            expand: false,
            animation: introController.tripleAnimation,
            icon: const Icon(FontAwesomeIcons.star, color: Colors.white),
            selectIcon: const Icon(FontAwesomeIcons.solidStar),
            onTap: () => introController.showFavBottomSheet(context),
            onLongPress: () =>
                introController.showFavBottomSheet(context, isLongPress: true),
            selectStatus: introController.hasFav.value,
            semanticsLabel: '收藏',
          ),
        ),
      ),
      PlayerLayoutControl.download: SizedBox(
        width: btnWidth,
        height: btnHeight,
        child: ActionItem(
          expand: false,
          icon: const Icon(CustomIcons.download, color: Colors.white),
          onTap: () => videoDetailCtr.onDownload(context),
          text: '缓存',
          semanticsLabel: '缓存',
        ),
      ),
      PlayerLayoutControl.share: SizedBox(
        width: btnWidth,
        height: btnHeight,
        child: ActionItem(
          expand: false,
          icon: const Icon(
            FontAwesomeIcons.shareFromSquare,
            color: Colors.white,
          ),
          onTap: () => introController.actionShareVideo(context),
          semanticsLabel: '分享',
        ),
      ),
    };

    final headerWidgets = <PlayerLayoutControl, Widget>{
      if (PlatformUtils.isDesktop && !plPlayerController.isDesktopPip)
        PlayerLayoutControl.pin: Obx(() {
          final isAlwaysOnTop = plPlayerController.isAlwaysOnTop.value;
          return SizedBox(
            width: btnWidth,
            height: btnHeight,
            child: IconButton(
              style: btnStyle,
              tooltip: '${isAlwaysOnTop ? '取消' : ''}置顶',
              onPressed: () =>
                  plPlayerController.setAlwaysOnTop(!isAlwaysOnTop),
              icon: isAlwaysOnTop
                  ? const Icon(size: 19, Icons.push_pin, color: Colors.white)
                  : const Icon(
                      size: 19,
                      Icons.push_pin_outlined,
                      color: Colors.white,
                    ),
            ),
          );
        }),
      if (!isFileSource &&
          (kDebugMode || plPlayerController.enableSponsorBlock))
        PlayerLayoutControl.sponsorSubmit: SizedBox(
          width: btnWidth,
          height: btnHeight,
          child: IconButton(
            tooltip: '提交片段',
            style: btnStyle,
            onPressed: () => videoDetailCtr.onBlock(context),
            icon: const Icon(
              CustomIcons.shield_play_arrow,
              size: 20,
              color: Colors.white,
            ),
          ),
        ),
      PlayerLayoutControl.sponsorInfo: _buildSponsorStatusControl(),
      if ((Platform.isAndroid && PiliAndroidHelper.isPipAvailable) ||
          (Platform.isIOS && IOSPipHelper.isAvailable) ||
          (PlatformUtils.isDesktop && !isFullScreen))
        PlayerLayoutControl.pip: SizedBox(
          width: btnWidth,
          height: btnHeight,
          child: IconButton(
            tooltip: '画中画',
            style: btnStyle,
            onPressed: () {
              if (PlatformUtils.isDesktop) {
                plPlayerController.toggleDesktopPip();
              } else {
                plPlayerController.enterPip();
              }
            },
            icon: const Icon(
              Icons.picture_in_picture_outlined,
              size: 19,
              color: Colors.white,
            ),
          ),
        ),
    };

    Iterable<Widget> headerControls(Iterable<PlayerLayoutControl> items) sync* {
      for (final item in items) {
        if (plPlayerController.showToolbarItem(
          toolbarLayoutControls.entries
              .firstWhere((entry) => entry.value == item)
              .key,
          defaultVisible: layout!.shows(item),
        )) {
          if (headerWidgets[item] case final child?) yield child;
        }
      }
    }

    Widget? title;
    if (introController.videoDetail.value.title != null &&
        (isFullScreen ||
            ((!horizontalScreen || plPlayerController.isDesktopPip) &&
                !isPortrait))) {
      title = Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            key: titleKey,
            padding: isPortrait
                ? EdgeInsets.zero
                : const EdgeInsets.only(right: 10),
            child: Obx(() {
              final videoDetail = introController.videoDetail.value;
              final String title;
              if (isFileSource || videoDetail.videos == 1) {
                title = videoDetail.title!;
              } else {
                title =
                    videoDetail.pages
                        ?.firstWhereOrNull(
                          (e) => e.cid == videoDetailCtr.cid.value,
                        )
                        ?.part ??
                    videoDetail.title!;
              }
              return MarqueeText(
                title,
                spacing: 30,
                velocity: 30,
                strutStyle: const StrutStyle(fontSize: 16, leading: 0),
                style: const TextStyle(color: Colors.white, fontSize: 16),
                provider: effectiveProvider,
              );
            }),
          ),
          if (showOnline || showDmCount)
            Positioned(
              left: 0,
              bottom: 0,
              child: FractionalTranslation(
                translation: const Offset(0, 1),
                child: Obx(() {
                  final parts = <String>[
                    if (showOnline) '${introController.total.value}人正在看',
                    if (showDmCount && videoDetailCtr.dmCount.value != null)
                      '${videoDetailCtr.dmCount.value}条弹幕',
                  ];
                  return Text(
                    parts.join('  '),
                    style: const TextStyle(color: Colors.white, fontSize: 11),
                  );
                }),
              ),
            ),
        ],
      );
    }

    return Padding(
      padding: const .symmetric(vertical: 12),
      child: Column(
        mainAxisSize: .min,
        children: [
          LayoutBuilder(
            builder: (context, constraints) => PlayerBar(
              left: Row(
                mainAxisSize: .min,
                children: [
                  SizedBox(
                    width: btnWidth,
                    height: btnHeight,
                    child: IconButton(
                      tooltip: '返回',
                      style: btnStyle,
                      icon: const Icon(
                        FontAwesomeIcons.arrowLeft,
                        size: 15,
                        color: Colors.white,
                      ),
                      onPressed: _handleBack,
                    ),
                  ),
                  if (!plPlayerController.isDesktopPip &&
                      (!isFullScreen || !isPortrait))
                    SizedBox(
                      width: btnWidth,
                      height: btnHeight,
                      child: IconButton(
                        tooltip: '返回主页',
                        style: btnStyle,
                        icon: const Icon(
                          FontAwesomeIcons.house,
                          size: 15,
                          color: Colors.white,
                        ),
                        onPressed: plPlayerController.onCloseAll,
                      ),
                    ),
                ],
              ),
              right: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth:
                      (constraints.maxWidth -
                              btnWidth * 2 -
                              (title == null ? 0 : 80))
                          .clamp(0.0, double.infinity),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: .min,
                    children: [
                      // show current datetime
                      ...?timeBatteryWidgets,
                      if (!isFileSource &&
                          Pref.enableLocalAdDetection &&
                          videoDetailCtr.supportsLocalAdDetection &&
                          plPlayerController.showToolbarItem(
                            ToolbarItem.localAd,
                          ))
                        SizedBox(
                          width: btnWidth,
                          height: btnHeight,
                          child: IconButton(
                            tooltip: '本地广告片段',
                            style: btnStyle,
                            onPressed: _showLocalAdSegments,
                            icon: const Icon(
                              Icons.smart_display_outlined,
                              size: 20,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      if (layout != null)
                        ...headerControls(
                          layout.items(PlayerLayoutRegion.header).take(3),
                        )
                      else if (plPlayerController.showToolbarItem(
                        ToolbarItem.pin,
                      ))
                        ?headerWidgets[PlayerLayoutControl.pin],
                      if (!isFileSource) ...[
                        if (videoDetailCtr.isUgc &&
                            plPlayerController.showToolbarItem(
                              ToolbarItem.audio,
                              defaultVisible: !isFSOrPip,
                            ))
                          SizedBox(
                            width: btnWidth,
                            height: btnHeight,
                            child: IconButton(
                              tooltip: '听音频',
                              style: btnStyle,
                              onPressed: videoDetailCtr.toAudioPage,
                              icon: const Icon(
                                Icons.headphones_outlined,
                                size: 19,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        if (plPlayerController.showToolbarItem(
                          ToolbarItem.cast,
                          defaultVisible: !isFSOrPip,
                        ))
                          SizedBox(
                            width: btnWidth,
                            height: btnHeight,
                            child: IconButton(
                              tooltip: '投屏',
                              style: btnStyle,
                              onPressed: videoDetailCtr.onCast,
                              icon: const Icon(
                                Icons.cast,
                                size: 19,
                                color: Colors.white,
                              ),
                            ),
                          ),
                      ],
                      if (layout == null) ...[
                        if (plPlayerController.showToolbarItem(
                          ToolbarItem.sponsorSubmit,
                        ))
                          ?headerWidgets[PlayerLayoutControl.sponsorSubmit],
                        if (plPlayerController.showToolbarItem(
                          ToolbarItem.sponsorInfo,
                        ))
                          ?headerWidgets[PlayerLayoutControl.sponsorInfo],
                      ],
                      if (plPlayerController.showToolbarItem(
                        ToolbarItem.sendDm,
                        defaultVisible:
                            !isPortrait ||
                            isFullScreen ||
                            PlatformUtils.isDesktop,
                      ))
                        SizedBox(
                          width: btnWidth,
                          height: btnHeight,
                          child: IconButton(
                            tooltip: '发弹幕',
                            style: btnStyle,
                            onPressed: videoDetailCtr.showShootDanmakuSheet,
                            icon: const Icon(
                              Icons.comment_outlined,
                              size: 19,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      if (plPlayerController.showToolbarItem(
                        ToolbarItem.toggleDm,
                        defaultVisible:
                            !isPortrait ||
                            isFullScreen ||
                            PlatformUtils.isDesktop,
                      ))
                        SizedBox(
                          width: btnWidth,
                          height: btnHeight,
                          child: Obx(() {
                            final enableShowDanmaku =
                                plPlayerController.enableShowDanmaku.value;
                            return IconButton(
                              tooltip: "${enableShowDanmaku ? '关闭' : '开启'}弹幕",
                              style: btnStyle,
                              onPressed: () {
                                final newVal = !enableShowDanmaku;
                                plPlayerController.enableShowDanmaku.value =
                                    newVal;
                                if (!plPlayerController.tempPlayerConf) {
                                  setting.put(
                                    SettingBoxKey.enableShowDanmaku,
                                    newVal,
                                  );
                                }
                              },
                              icon: enableShowDanmaku
                                  ? const Icon(
                                      size: 20,
                                      CustomIcons.dm_on,
                                      color: Colors.white,
                                    )
                                  : const Icon(
                                      size: 20,
                                      CustomIcons.dm_off,
                                      color: Colors.white,
                                    ),
                            );
                          }),
                        ),
                      if (plPlayerController.showToolbarItem(
                        ToolbarItem.dmSettings,
                      ))
                        SizedBox(
                          width: btnWidth,
                          height: btnHeight,
                          child: IconButton(
                            tooltip: '弹幕设置',
                            style: btnStyle,
                            onPressed: showSetDanmaku,
                            icon: const Icon(
                              size: 20,
                              CustomIcons.dm_settings,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      if (layout != null)
                        ...headerControls(
                          layout.items(PlayerLayoutRegion.header).skip(3),
                        )
                      else if (plPlayerController.showToolbarItem(
                        ToolbarItem.pip,
                      ))
                        ?headerWidgets[PlayerLayoutControl.pip],
                      if (plPlayerController.showToolbarItem(ToolbarItem.more))
                        SizedBox(
                          width: btnWidth,
                          height: btnHeight,
                          child: IconButton(
                            tooltip: "更多设置",
                            style: btnStyle,
                            onPressed: showSettingSheet,
                            icon: const Icon(
                              Icons.more_vert_outlined,
                              size: 19,
                              color: Colors.white,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              title: title,
            ),
          ),
          if (showFSActionItem)
            Align(
              alignment: Alignment.centerRight,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisAlignment: .end,
                  crossAxisAlignment: .start,
                  children: [
                    for (final item
                        in layout?.items(PlayerLayoutRegion.actions) ??
                            actionWidgets.keys)
                      if (plPlayerController.showToolbarItem(
                        toolbarLayoutControls.entries
                            .firstWhere((entry) => entry.value == item)
                            .key,
                        defaultVisible: layout?.shows(item) ?? true,
                      ))
                        actionWidgets[item]!,
                  ],
                ),
              ),
            ),
          // 计入人数行的高度，收起顶部控制栏时避免溢出内容残留。
          if (showOnline || showDmCount)
            const Visibility(
              visible: false,
              maintainAnimation: true,
              maintainState: true,
              maintainSize: true,
              child: Text(
                '0人正在看  0条弹幕',
                maxLines: 1,
                style: TextStyle(color: Colors.white, fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }
}
