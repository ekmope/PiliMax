import 'package:PiliMax/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliMax/plugin/pl_player/controller.dart';
import 'package:PiliMax/plugin/pl_player/models/toolbar_preferences.dart';
import 'package:PiliMax/utils/platform_utils.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';

Future<void> showToolbarSettings(
  BuildContext context, {
  ToolbarScene? initialScene,
}) async {
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => ToolbarSettingsPage(initialScene: initialScene),
    ),
  );
}

class ToolbarSettingsPage extends StatefulWidget {
  const ToolbarSettingsPage({
    super.key,
    this.initialScene,
    this.initial,
    this.onSave,
  });

  final ToolbarScene? initialScene;
  final ToolbarPreferences? initial;
  final Future<void> Function(ToolbarPreferences preferences)? onSave;

  @override
  State<ToolbarSettingsPage> createState() => _ToolbarSettingsPageState();
}

class _ToolbarSettingsPageState extends State<ToolbarSettingsPage> {
  late ToolbarPreferences _draft = widget.initial ?? Pref.toolbarPreferences;
  late ToolbarScene _scene = widget.initialScene ?? ToolbarScene.videoNormal;
  bool _saving = false;
  String? _error;

  Future<void> _save(ToolbarPreferences next) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final writer = widget.onSave;
      if (writer != null) {
        await writer(next);
      } else {
        await Pref.saveToolbarPreferences(next);
        PlPlayerController.instance?.reloadToolbarPreferences();
      }
      if (mounted) setState(() => _draft = next);
    } catch (_) {
      if (mounted) setState(() => _error = '保存失败，请重试');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  bool _supported(ToolbarItem item) =>
      item != ToolbarItem.pin || PlatformUtils.isDesktop;

  bool _defaultVisible(ToolbarItem item) => _scene.defaultVisible(
    item,
    isDesktop: PlatformUtils.isDesktop,
    isPortrait: MediaQuery.isPortraitOf(context),
  );

  bool _visible(ToolbarItem item) => _draft.shows(
    _scene,
    item,
    defaultVisible: _defaultVisible(item),
  );

  @override
  Widget build(BuildContext context) => SimpleScaffold(
    appBar: AppBar(title: const Text('播放器顶部工具栏项目')),
    body: SafeArea(
      top: false,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final scene in ToolbarScene.values)
                ChoiceChip(
                  key: ValueKey('toolbar-scene-${scene.name}'),
                  label: Text(scene.label),
                  selected: _scene == scene,
                  onSelected: _saving
                      ? null
                      : (_) => setState(() => _scene = scene),
                ),
            ],
          ),
          const SizedBox(height: 12),
          const Text('四种场景分别保存。返回、主页、标题及左侧区域保持原有规则。'),
          const SizedBox(height: 6),
          const Text('勾选只控制按钮显示，不会关闭弹幕、音频、广告检测等功能；实际可用项目取决于平台和播放来源。'),
          const SizedBox(height: 16),
          Text(
            '${_scene.label}预览',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          Container(
            key: ValueKey('toolbar-preview-${_scene.name}'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                const Chip(label: Text('导航与标题保持原样')),
                for (final item in _scene.items)
                  if (_supported(item) && _visible(item))
                    Chip(label: Text(item.label)),
              ],
            ),
          ),
          Wrap(
            spacing: 4,
            children: [
              TextButton(
                key: const ValueKey('toolbar-show-all'),
                onPressed: _saving
                    ? null
                    : () {
                        var next = _draft;
                        for (final item in _scene.items) {
                          next = next.set(_scene, item, true);
                        }
                        _save(next);
                      },
                child: const Text('全部显示'),
              ),
              TextButton(
                key: const ValueKey('toolbar-hide-all'),
                onPressed: _saving
                    ? null
                    : () {
                        var next = _draft;
                        for (final item in _scene.items) {
                          next = next.set(_scene, item, false);
                        }
                        _save(next);
                      },
                child: const Text('全部隐藏'),
              ),
              TextButton(
                key: const ValueKey('toolbar-reset-scene'),
                onPressed: _saving
                    ? null
                    : () => _save(_draft.resetScene(_scene)),
                child: const Text('恢复本组默认'),
              ),
            ],
          ),
          if (_error case final error?)
            Text(
              error,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          for (final item in _scene.items)
            CheckboxListTile(
              key: ValueKey('toolbar-item-${_scene.name}-${item.name}'),
              title: Text(item.label),
              subtitle: !_supported(item)
                  ? const Text('仅桌面支持，当前平台不显示')
                  : !_draft.hasOverride(_scene, item)
                  ? const Text('未自定义时按原规则，可能随方向变化')
                  : null,
              value: _visible(item),
              onChanged: _saving || !_supported(item)
                  ? null
                  : (value) => _save(_draft.set(_scene, item, value!)),
              contentPadding: EdgeInsets.zero,
            ),
        ],
      ),
    ),
  );
}
