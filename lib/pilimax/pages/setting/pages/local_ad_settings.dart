import 'package:PiliMax/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliMax/pages/setting/models/model.dart';
import 'package:PiliMax/pages/setting/slide_color_picker.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart';

class LocalAdSettingsPage extends StatelessWidget {
  const LocalAdSettingsPage({super.key});

  static const title = '本地广告识别';

  @override
  Widget build(BuildContext context) => SimpleScaffold(
    appBar: AppBar(title: const Text(title)),
    body: SafeArea(
      top: false,
      child: ListView(
        // The app bar already accounts for the top system inset.
        padding: EdgeInsets.zero,
        children: [
          const SwitchModel(
            title: '本地识别视频广告',
            subtitle: '在进度条标记疑似广告，播放到该片段时可跳过',
            leading: Icon(Icons.smart_display_outlined),
            setKey: SettingBoxKey.enableLocalAdDetection,
          ).widget,
          const SwitchModel(
            title: '自动跳过本地识别的广告',
            subtitle: '自动跳过证据充分的广告片段，其他片段可手动跳过',
            leading: Icon(MdiIcons.debugStepOver),
            setKey: SettingBoxKey.localAdAutoSkip,
            enabledByKey: SettingBoxKey.enableLocalAdDetection,
          ).widget,
          NormalModel(
            title: '本地广告标记颜色',
            leading: const Icon(Icons.palette_outlined),
            refreshOnKey: SettingBoxKey.localAdMarkerColor,
            getTrailing: (theme) => Container(
              width: 24,
              height: 14,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: theme.colorScheme.outline),
                color: Pref.localAdMarkerColor,
              ),
            ),
            onTap: (context, _) => _showMarkerColorDialog(context),
          ).widget,
        ],
      ),
    ),
  );

  void _showMarkerColorDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('本地广告标记颜色'),
        clipBehavior: Clip.hardEdge,
        contentPadding: const EdgeInsets.symmetric(vertical: 16),
        content: SlideColorPicker(
          color: Pref.localAdMarkerColor,
          showResetBtn: true,
          onChanged: (Color? color) async {
            final settings = GStorage.setting;
            if (color == null) {
              await settings.delete(SettingBoxKey.localAdMarkerColor);
            } else {
              await settings.put(
                SettingBoxKey.localAdMarkerColor,
                color.toARGB32(),
              );
            }
          },
        ),
      ),
    );
  }
}
