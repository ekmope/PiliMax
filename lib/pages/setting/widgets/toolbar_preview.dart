import 'package:PiliMax/common/widgets/icon/custom_icons.dart';
import 'package:PiliMax/plugin/pl_player/models/toolbar_preferences.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// An interactive schematic, not a native-player screenshot. Hidden tools stay
/// in place so users can identify and re-enable them directly from the preview.
class ToolbarPreview extends StatelessWidget {
  const ToolbarPreview({
    super.key,
    required this.scene,
    required this.isVisible,
    required this.isSupported,
    required this.onChanged,
  });

  final ToolbarScene scene;
  final bool Function(ToolbarItem item) isVisible;
  final bool Function(ToolbarItem item) isSupported;
  final void Function(ToolbarItem item, bool visible)? onChanged;

  static const _actions = {
    ToolbarItem.like,
    ToolbarItem.coin,
    ToolbarItem.favorite,
    ToolbarItem.download,
    ToolbarItem.share,
  };

  // Constant icon references also allow Flutter's release icon tree shaker to
  // retain only the glyphs used by the application.
  IconData _iconFor(ToolbarItem item) => switch (item) {
    .localAd => Icons.smart_display_outlined,
    .sponsorSubmit => CustomIcons.shield_play_arrow,
    .sponsorInfo => MdiIcons.advertisements,
    .audio =>
      scene.isLive ? MdiIcons.musicCircleOutline : Icons.headphones_outlined,
    .cast => Icons.cast,
    .sendDm => Icons.comment_outlined,
    .toggleDm => CustomIcons.dm_on,
    .dmSettings => CustomIcons.dm_settings,
    .pip => Icons.picture_in_picture_outlined,
    .pin => Icons.push_pin_outlined,
    .more => Icons.more_vert_outlined,
    .background => Icons.play_circle_outline,
    .sleep => Icons.schedule,
    .like => FontAwesomeIcons.thumbsUp,
    .coin => FontAwesomeIcons.b,
    .favorite => FontAwesomeIcons.star,
    .download => CustomIcons.download,
    .share => FontAwesomeIcons.shareFromSquare,
  };

  Widget _tool(ToolbarItem item) {
    final supported = isSupported(item);
    final visible = isVisible(item);
    final active = supported && visible;
    final enabled = supported && onChanged != null;
    final status = !supported
        ? '当前平台不支持'
        : visible
        ? '已显示'
        : '已隐藏';
    void toggle() => onChanged?.call(item, !visible);
    return Semantics(
      key: ValueKey('toolbar-preview-item-${scene.name}-${item.name}'),
      label: '${item.label}，$status',
      toggled: visible,
      enabled: enabled,
      button: true,
      onTap: enabled ? toggle : null,
      child: ExcludeSemantics(
        child: Tooltip(
          message: '${item.label}：$status',
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: InkWell(
              onTap: enabled ? toggle : null,
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: active ? const Color(0x26FFFFFF) : Colors.transparent,
                  border: Border.all(
                    color: active ? Colors.white38 : Colors.white12,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Icon(
                      _iconFor(item),
                      size: 21,
                      color: active ? Colors.white : Colors.white38,
                    ),
                    Positioned(
                      right: 2,
                      bottom: 2,
                      child: Icon(
                        !supported
                            ? Icons.block
                            : visible
                            ? Icons.check_circle
                            : Icons.visibility_off_outlined,
                        size: 13,
                        color: active
                            ? const Color(0xFF9FE8BD)
                            : Colors.white54,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(Iterable<ToolbarItem> items, String label) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
      const SizedBox(height: 6),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [for (final item in items) _tool(item)]),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final items = scene.items;
    return Material(
      color: const Color(0xFF202630),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  scene.isLive ? Icons.live_tv : Icons.ondemand_video,
                  color: Colors.white70,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${scene.label} · 工具栏示意',
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _row(items.where((item) => !_actions.contains(item)), '顶部操作按钮'),
            if (scene == ToolbarScene.videoFullscreen) ...[
              const SizedBox(height: 12),
              _row(items.where(_actions.contains), '第二排互动按钮'),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                const _PreviewLegend(
                  icon: Icons.check_circle,
                  color: Color(0xFF9FE8BD),
                  label: '显示',
                ),
                const _PreviewLegend(
                  icon: Icons.visibility_off_outlined,
                  color: Colors.white54,
                  label: '隐藏',
                ),
                if (items.any((item) => !isSupported(item)))
                  const _PreviewLegend(
                    icon: Icons.block,
                    color: Colors.white54,
                    label: '平台不支持',
                  ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              '左右滑动查看，点击图标切换；灰色图标仅在此示意中保留位置。',
              style: TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _PreviewLegend extends StatelessWidget {
  const _PreviewLegend({
    required this.icon,
    required this.color,
    required this.label,
  });

  final IconData icon;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 14, color: color),
      const SizedBox(width: 4),
      Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
    ],
  );
}
