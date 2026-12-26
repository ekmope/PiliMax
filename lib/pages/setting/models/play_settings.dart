import 'package:PiliMax/plugin/pl_player/utils/vod_saving.dart';

import 'dart:io' show Platform;

import 'package:PiliMax/common/widgets/icon/custom_icons.dart';
import 'package:PiliMax/pilimax/models/common/super_chat_time_type.dart';
import 'package:PiliMax/models/common/super_chat_type.dart';
import 'package:PiliMax/models/common/video/subtitle_pref_type.dart';
import 'package:PiliMax/pages/setting/models/model.dart';
import 'package:PiliMax/pages/setting/pages/fullscreen_sc.dart';
import 'package:PiliMax/pages/setting/pages/toolbar_settings.dart';
import 'package:PiliMax/pages/setting/widgets/select_dialog.dart';
import 'package:PiliMax/plugin/pl_player/controller.dart';
import 'package:PiliMax/pages/setting/widgets/slider_dialog.dart';
import 'package:PiliMax/plugin/pl_player/models/bottom_progress_behavior.dart';
import 'package:PiliMax/plugin/pl_player/models/fullscreen_mode.dart';
import 'package:PiliMax/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliMax/services/service_locator.dart';
import 'package:PiliMax/utils/extension/num_ext.dart';
import 'package:PiliMax/utils/desktop/window_controller.dart';
import 'package:PiliMax/utils/ios/pip_helper.dart';
import 'package:PiliMax/utils/platform_utils.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

List<SettingsModel> get playSettings => [
  const SwitchModel(
    title: '双指双击开关弹幕',
    subtitle: '双指连续轻点两次切换弹幕显示，重启播放器生效',
    setKey: SettingBoxKey.enableTwoFingerDoubleTapDm,
  ),
  NormalModel(
    title: '播放器顶部工具栏项目',
    subtitle: '分别设置视频、直播在全屏与非全屏时显示的操作按钮',
    leading: const Icon(Icons.tune),
    onTap: (context, _) => showToolbarSettings(context),
  ),
  const SwitchModel(
    title: '弹幕开关',
    subtitle: '是否展示弹幕',
    leading: Icon(CustomIcons.dm_settings),
    setKey: SettingBoxKey.enableShowDanmaku,
  ),
  if (PlatformUtils.isMobile)
    const SwitchModel(
      title: '启用点击弹幕',
      subtitle: '点击弹幕悬停，支持点赞、复制、+1、举报等操作',
      leading: Icon(Icons.touch_app_outlined),
      setKey: SettingBoxKey.enableTapDm,
    ),
  NormalModel(
    onTap: (context, setState) => Get.toNamed('/playSpeedSet'),
    leading: const Icon(Icons.speed_outlined),
    title: '倍速设置',
    subtitle: '设置视频播放速度',
  ),
  if (Platform.isAndroid)
    NormalModel(
      onTap: _showAngleDegreesDialog,
      leading: const Icon(MdiIcons.angleAcute),
      title: '倾斜角度阈值',
      getSubtitle: () => '当前:「${Pref.angleDegrees}°」',
    ),
  const SwitchModel(
    title: '自动播放',
    subtitle: '进入详情页自动播放',
    leading: Icon(Icons.motion_photos_auto_outlined),
    setKey: SettingBoxKey.autoPlayEnable,
  ),
  if (PlatformUtils.isMobile)
    const SwitchModel(
      title: '仅 Wi-Fi 下自动播放',
      subtitle: '仅限制进入视频详情页时的首次自动播放，手动播放不受影响',
      leading: Icon(Icons.wifi_outlined),
      setKey: SettingBoxKey.autoPlayWifiOnly,
      enabledByKey: SettingBoxKey.autoPlayEnable,
    ),
  SwitchModel(
    title: Pref.hasFullscreenLayout ? '直播及小窗显示锁定按钮' : '全屏显示锁定按钮',
    subtitle: Pref.hasFullscreenLayout ? '视频全屏请通过三点菜单编辑播放器布局' : null,
    leading: const Icon(Icons.lock_outline),
    setKey: SettingBoxKey.showFsLockBtn,
  ),
  SwitchModel(
    title: '锁定按钮显示在右侧',
    subtitle: Pref.hasFullscreenLayout
        ? '用于直播及小窗；视频全屏请通过三点菜单编辑播放器布局'
        : '开启后锁定按钮移至右侧，与截图按钮一同垂直居中排列',
    leading: const Icon(Icons.keyboard_double_arrow_right),
    setKey: SettingBoxKey.showFsLockBtnRight,
  ),
  const SwitchModel(
    title: '锁定后禁止重力感应旋转',
    subtitle: '全屏锁定后不再随设备方向翻转（仅横屏视频生效）',
    leading: Icon(Icons.screen_lock_rotation),
    setKey: SettingBoxKey.lockFsRotation,
  ),
  SwitchModel(
    title: Pref.hasFullscreenLayout ? '直播及小窗显示截图按钮' : '全屏显示截图按钮',
    subtitle: Pref.hasFullscreenLayout ? '视频全屏请通过三点菜单编辑播放器布局' : null,
    leading: const Icon(Icons.photo_camera_outlined),
    setKey: SettingBoxKey.showFsScreenshotBtn,
  ),
  SwitchModel(
    title: Pref.hasFullscreenLayout ? '其他播放界面显示电池电量' : '全屏显示电池电量',
    subtitle: Pref.hasFullscreenLayout ? '视频全屏请通过三点菜单编辑播放器布局' : null,
    leading: const Icon(Icons.battery_3_bar),
    setKey: SettingBoxKey.showBatteryLevel,
  ),
  const SwitchModel(
    title: '双击快退/快进',
    subtitle: '左侧双击快退/右侧双击快进，关闭则双击均为暂停/播放',
    leading: Icon(Icons.touch_app_outlined),
    setKey: SettingBoxKey.enableQuickDouble,
  ),
  const SwitchModel(
    title: '左右侧滑动调节亮度/音量',
    leading: Icon(MdiIcons.tuneVerticalVariant),
    setKey: SettingBoxKey.enableSlideVolumeBrightness,
  ),
  const SwitchModel(
    title: '滚轮调节音量',
    leading: Icon(Icons.mouse_outlined),
    setKey: SettingBoxKey.enableScrollVolume,
  ),
  if (Platform.isAndroid)
    const SwitchModel(
      title: '调节系统亮度',
      leading: Icon(Icons.brightness_6_outlined),
      setKey: SettingBoxKey.setSystemBrightness,
    ),
  if (PlatformUtils.isMobile)
    SwitchModel(
      title: '应用内音量',
      subtitle: '开启后在应用内调节音量不会改变系统音量',
      leading: const Icon(Icons.volume_up_outlined),
      setKey: SettingBoxKey.enableAppVolume,
      onChanged: (value) async {
        await PlPlayerController.instance?.onAppVolumeSettingChanged();
      },
    ),
  if (PlatformUtils.isMobile && Pref.enableAppVolume)
    const SwitchModel(
      title: '音量增强',
      subtitle: '在应用内音量模式下允许放大至 200%',
      leading: Icon(Icons.volume_up_outlined),
      setKey: SettingBoxKey.enableVolumeBoost,
    ),
  if (PlatformUtils.isMobile)
    NormalModel(
      title: '播放器音量',
      leading: const Icon(Icons.volume_up),
      getSubtitle: () =>
          '当前:「${Pref.playerVolume.toStringAsFixed(0)}%」\n'
          '在系统音量基础上增益；开启应用内音量后不生效',
      onTap: showPlayerVolumeDialog,
    )
  else
    NormalModel(
      title: '最高音量',
      leading: const Icon(Icons.volume_up),
      getSubtitle: () => '当前:「${(Pref.maxVolume * 100).toStringAsFixed(0)}%」',
      onTap: _showMaxVolumeDialog,
    ),
  const SwitchModel(
    title: '中间滑动进入/退出全屏',
    leading: Icon(MdiIcons.panVertical),
    setKey: SettingBoxKey.enableSlideFS,
  ),
  getVideoFilterSelectModel(
    title: '双击快进/快退时长',
    suffix: 's',
    key: SettingBoxKey.fastForBackwardDuration,
    values: [5, 10, 15],
    defaultValue: 10,
    isFilter: false,
  ),
  const SwitchModel(
    title: '滑动快进/快退使用相对时长',
    leading: Icon(Icons.swap_horiz_outlined),
    setKey: SettingBoxKey.useRelativeSlide,
  ),
  getVideoFilterSelectModel(
    title: '滑动快进/快退时长',
    subtitle: '从播放器一端滑到另一端的快进/快退时长',
    suffix: Pref.useRelativeSlide ? '%' : 's',
    key: SettingBoxKey.sliderDuration,
    values: [25, 50, 90, 100],
    defaultValue: 90,
    isFilter: false,
  ),
  NormalModel(
    title: '自动启用字幕',
    leading: const Icon(Icons.closed_caption_outlined),
    getSubtitle: () => '当前选择偏好：${Pref.subtitlePreferenceV2.desc}',
    onTap: _showSubtitleDialog,
  ),
  if (PlatformUtils.isDesktop)
    SwitchModel(
      title: '最小化时暂停/还原时播放',
      leading: const Icon(Icons.pause_circle_outline),
      setKey: SettingBoxKey.pauseOnMinimize,
      onChanged: (value) => WindowController.instance.pauseOnMinimize = value,
    ),
  const SwitchModel(
    title: '启用键盘控制',
    leading: Icon(Icons.keyboard_alt_outlined),
    setKey: SettingBoxKey.keyboardControl,
  ),
  const SwitchModel(
    title: '自动佩戴直播间粉丝牌',
    leading: Icon(Icons.workspace_premium_outlined),
    setKey: SettingBoxKey.autoWearMedal,
  ),
  PopupModel(
    title: 'SuperChat (醒目留言) 显示类型',
    leading: const Icon(Icons.live_tv),
    value: () => Pref.superChatType,
    items: SuperChatType.values,
    onSelected: (value, setState) => GStorage.setting
        .put(SettingBoxKey.superChatType, value.index)
        .whenComplete(setState),
  ),
  NormalModel(
    title: 'SuperChat 发送时间显示',
    leading: const Icon(Icons.access_time_outlined),
    getSubtitle: () => '当前:「${Pref.superChatTimeType.title}」',
    onTap: _showSuperChatTimeDialog,
  ),
  NormalModel(
    title: '全屏 SuperChat 设置',
    subtitle: '全屏 SuperChat (醒目留言) 大小、不透明度、缩放设置',
    leading: const Icon(Icons.open_in_full),
    onTap: (_, _) => Get.to(const FullScreenSc()),
  ),
  const SwitchModel(
    title: '竖屏扩大展示',
    subtitle: '小屏竖屏视频宽高比由16:9扩大至1:1（不支持收起）；横屏适配时，扩大至9:16',
    leading: Icon(Icons.expand_outlined),
    setKey: SettingBoxKey.enableVerticalExpand,
  ),
  const SwitchModel(
    title: '自动全屏',
    subtitle: '视频开始播放时进入全屏',
    leading: Icon(Icons.fullscreen_outlined),
    setKey: SettingBoxKey.enableAutoEnter,
  ),
  const SwitchModel(
    title: '自动退出全屏',
    subtitle: '视频结束播放时退出全屏',
    leading: Icon(Icons.fullscreen_exit_outlined),
    setKey: SettingBoxKey.enableAutoExit,
  ),
  const SwitchModel(
    title: '延长播放控件显示时间',
    subtitle: '开启后延长至30秒，便于屏幕阅读器滑动切换控件焦点',
    leading: Icon(Icons.timer_outlined),
    setKey: SettingBoxKey.enableLongShowControl,
  ),
  const SwitchModel(
    title: '手动切集后显示播放控件',
    subtitle: '点击上一集、下一集或分集列表切换后保持控件显示',
    leading: Icon(Icons.touch_app_outlined),
    setKey: SettingBoxKey.showControlsOnManualEpisodeChange,
  ),
  if (PlatformUtils.isMobile)
    const SwitchModel(
      title: '后台播放',
      subtitle: '进入后台时继续播放',
      leading: Icon(Icons.motion_photos_pause_outlined),
      setKey: SettingBoxKey.continuePlayInBackground,
    ),
  if (Platform.isAndroid) ...[
    PopupModel(
      title: '后台播放自动切换纯音频',
      leading: const Icon(Icons.headphones_outlined),
      value: () => Pref.backgroundAudioMode,
      items: BackgroundAudioMode.values,
      onSelected: (value, setState) => GStorage.setting
          .put(SettingBoxKey.backgroundAudioMode, value.index)
          .whenComplete(() {
            setState();
            if (value != BackgroundAudioMode.off &&
                !Pref.continuePlayInBackground) {
              SmartDialog.showToast('请同时开启后台播放');
            }
          }),
    ),
  ],
  const SwitchModel(
    title: '多路播放加速',
    subtitle: '并行加载并预读音视频分段，移动网络也生效，可能增加流量；下次打开视频生效',
    leading: Icon(Icons.speed_outlined),
    setKey: SettingBoxKey.parallelPlayback,
  ),
  if (Platform.isAndroid)
    const SwitchModel(
      title: '分段省流',
      subtitle: '下次打开点播视频或听音频时按需分段请求，弱网卡顿时可关闭',
      leading: Icon(Icons.data_saver_on_outlined),
      setKey: SettingBoxKey.enableHttpRange,
    ),
  const SwitchModel(
    title: '应用内画中画',
    subtitle: '支持在应用内以小窗形式播放视频',
    leading: Icon(Icons.picture_in_picture_alt_outlined),
    setKey: SettingBoxKey.enableInAppPip,
  ),
  if (Platform.isAndroid || IOSPipHelper.isAvailable)
    SwitchModel(
      title: '后台画中画',
      subtitle: '进入后台时以小窗形式（PiP）播放',
      leading: const Icon(Icons.picture_in_picture_outlined),
      setKey: SettingBoxKey.autoPiP,
      onChanged: (val) {
        if (val &&
            Platform.isAndroid &&
            !videoPlayerServiceHandler!.enableBackgroundPlay) {
          SmartDialog.showToast('建议开启后台音频服务');
        }
      },
    ),
  if (Platform.isAndroid) ...[
    const SwitchModel(
      title: '应用内小窗转后台画中画（实验性）',
      subtitle: '实验性功能：应用内小窗存在时，退到后台自动切换为系统 PiP；可能因系统差异出现异常',
      leading: Icon(Icons.science_outlined),
      setKey: SettingBoxKey.enableInAppPipToSystemPip,
    ),
    const SwitchModel(
      title: '画中画不加载弹幕',
      subtitle: '当弹幕开关开启时，小窗屏蔽弹幕以获得较好的体验',
      leading: Icon(CustomIcons.dm_off),
      setKey: SettingBoxKey.pipNoDanmaku,
    ),
  ],
  const SwitchModel(
    title: '全屏手势反向',
    subtitle: '默认播放器中部向上滑动进入全屏，向下退出\n开启后向下全屏，向上退出',
    leading: Icon(Icons.swap_vert),
    setKey: SettingBoxKey.fullScreenGestureReverse,
  ),
  if (!Pref.hasFullscreenLayout || PlatformUtils.isDesktop)
    SwitchModel(
      title: Pref.hasFullscreenLayout
          ? '桌面小窗展示点赞/投币/收藏等操作按钮'
          : '全屏展示点赞/投币/收藏等操作按钮',
      subtitle: Pref.hasFullscreenLayout ? '视频全屏请通过三点菜单编辑播放器布局' : null,
      leading: const Icon(MdiIcons.dotsHorizontalCircleOutline),
      setKey: SettingBoxKey.showFSActionItem,
    ),
  SwitchModel(
    title: '观看人数',
    subtitle: Pref.hasFullscreenLayout ? '视频全屏的显示由播放器布局独立控制' : '展示同时在看人数',
    leading: const Icon(Icons.people_outlined),
    setKey: SettingBoxKey.enableOnlineTotal,
  ),
  SwitchModel(
    title: '弹幕数',
    subtitle: Pref.hasFullscreenLayout ? '视频全屏的显示由播放器布局独立控制' : '展示当前播放分 P 的弹幕数',
    leading: const Icon(CustomIcons.dm_on),
    setKey: SettingBoxKey.enableDmCount,
  ),
  NormalModel(
    title: '默认全屏方向',
    leading: const Icon(Icons.open_with_outlined),
    getSubtitle: () => '当前全屏方向：${Pref.fullScreenMode.desc}',
    onTap: _showFullScreenModeDialog,
  ),
  PopupModel(
    title: '底部进度条展示',
    leading: const Icon(Icons.border_bottom_outlined),
    value: () => Pref.btmProgressBehavior,
    items: BtmProgressBehavior.values,
    onSelected: (value, setState) => GStorage.setting
        .put(SettingBoxKey.btmProgressBehavior, value.index)
        .whenComplete(setState),
  ),
  if (PlatformUtils.isMobile)
    SwitchModel(
      title: '后台音频服务',
      subtitle: '避免画中画没有播放暂停功能',
      leading: const Icon(Icons.volume_up_outlined),
      setKey: SettingBoxKey.enableBackgroundPlay,
      onChanged: (value) =>
          videoPlayerServiceHandler!.enableBackgroundPlay = value,
    ),
  PopupModel(
    title: '播放顺序',
    leading: const Icon(Icons.repeat),
    value: () => Pref.playRepeat,
    items: PlayRepeat.values,
    onSelected: (value, setState) => GStorage.video
        .put(VideoBoxKey.playRepeat, value.index)
        .whenComplete(setState),
  ),
  const SwitchModel(
    title: '播放器设置仅对当前生效',
    subtitle: '弹幕、字幕及部分设置中没有的设置除外',
    leading: Icon(Icons.video_settings_outlined),
    setKey: SettingBoxKey.tempPlayerConf,
  ),
];

Future<void> _showSubtitleDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<SubtitlePrefType>(
    context: context,
    builder: (context) => SelectDialog<SubtitlePrefType>(
      title: '字幕选择偏好',
      value: Pref.subtitlePreferenceV2,
      values: SubtitlePrefType.values.map((e) => (e, e.desc)).toList(),
    ),
  );
  if (res != null) {
    await GStorage.setting.put(
      SettingBoxKey.subtitlePreferenceV2,
      res.index,
    );
    setState();
  }
}

Future<void> _showSuperChatTimeDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<SuperChatTimeType>(
    context: context,
    builder: (context) => SelectDialog<SuperChatTimeType>(
      title: 'SuperChat 发送时间显示',
      value: Pref.superChatTimeType,
      values: SuperChatTimeType.values.map((e) => (e, e.title)).toList(),
    ),
  );
  if (res != null) {
    await GStorage.setting.put(SettingBoxKey.superChatTimeType, res.index);
    setState();
  }
}

Future<void> _showFullScreenModeDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<FullScreenMode>(
    context: context,
    builder: (context) => SelectDialog<FullScreenMode>(
      title: '默认全屏方向',
      value: Pref.fullScreenMode,
      values: FullScreenMode.values.map((e) => (e, e.desc)).toList(),
    ),
  );
  if (res != null) {
    await GStorage.setting.put(SettingBoxKey.fullScreenMode, res.index);
    setState();
  }
}

Future<void> _showAngleDegreesDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<double>(
    context: context,
    builder: (context) => SliderDialog(
      title: const Text('倾斜角度阈值'),
      min: 10.0,
      max: 90.0,
      divisions: 90,
      precise: 0,
      value: Pref.angleDegrees.toDouble(),
      suffix: '°',
    ),
  );
  if (res != null) {
    await GStorage.setting.put(SettingBoxKey.angleDegrees, res.toInt());
    setState();
  }
}

Future<void> showPlayerVolumeDialog(
  BuildContext context,
  VoidCallback setState, {
  ValueChanged<double>? onChanged,
}) {
  if (Pref.enableAppVolume) {
    SmartDialog.showToast('应用内音量开启时，播放器音量设置不生效');
    return Future.value();
  }
  return showVolumeDialog(
    context,
    title: const Text('播放器音量'),
    value: Pref.playerVolume,
    onChanged: (value) => GStorage.setting
        .put(SettingBoxKey.playerVolume, value)
        .whenComplete(() {
          setState();
          onChanged?.call(value);
        }),
  );
}

Future<void> _showMaxVolumeDialog(
  BuildContext context,
  VoidCallback setState,
) {
  return showVolumeDialog(
    context,
    title: const Text('最高音量'),
    value: Pref.maxVolume * 100,
    onChanged: (rawValue) {
      final maxVolume = (rawValue / 100).toPrecision(2);
      if (Pref.desktopVolume > maxVolume) {
        GStorage.setting.put(SettingBoxKey.desktopVolume, maxVolume);
      }
      GStorage.setting
          .put(SettingBoxKey.maxVolume, maxVolume)
          .whenComplete(setState);
    },
  );
}

const kMinVolume = 100.0;
const kMaxVolume = 300.0;

Future<void> showVolumeDialog(
  BuildContext context, {
  required Widget title,
  required double value,
  required ValueChanged<double> onChanged,
}) async {
  final res = await showDialog<double>(
    context: context,
    builder: (context) => SliderDialog(
      title: title,
      min: kMinVolume,
      max: kMaxVolume,
      divisions: 40,
      precise: 0,
      value: value,
      suffix: '%',
    ),
  );
  if (res != null) {
    onChanged(res);
  }
}
