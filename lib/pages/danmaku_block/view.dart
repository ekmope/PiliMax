import 'package:PiliMax/common/widgets/button/icon_button.dart';
import 'package:PiliMax/common/widgets/dialog/dialog.dart';
import 'package:PiliMax/common/widgets/dialog/export_import.dart';
import 'package:PiliMax/common/widgets/keep_alive_wrapper.dart';
import 'package:PiliMax/common/widgets/loading_widget/loading_widget.dart';
import 'package:PiliMax/common/widgets/scroll_physics.dart';
import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/models/common/dm_block_type.dart';
import 'package:PiliMax/models/user/danmaku_block.dart';
import 'package:PiliMax/models/user/danmaku_rule.dart';
import 'package:PiliMax/pages/danmaku_block/controller.dart';
import 'package:PiliMax/plugin/pl_player/controller.dart';
import 'package:PiliMax/plugin/pl_player/utils/danmaku_options.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class DanmakuBlockPage extends StatefulWidget {
  const DanmakuBlockPage({super.key});

  @override
  State<DanmakuBlockPage> createState() => _DanmakuBlockPageState();
}

class _DanmakuBlockPageState extends State<DanmakuBlockPage> {
  final DanmakuBlockController _controller = Get.put(DanmakuBlockController());
  late PlPlayerController plPlayerController;

  @override
  void initState() {
    super.initState();
    plPlayerController = Get.arguments as PlPlayerController;
  }

  @override
  void dispose() {
    if (_controller.hasLoadedRules) {
      final ruleFilter = RuleFilter.fromRuleTypeEntries(_controller.rules);
      plPlayerController.filters = ruleFilter;
      GStorage.localCache.put(LocalCacheKey.danmakuFilterRules, ruleFilter);
      DanmakuOptions.notifyFiltersChanged();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: const Text('弹幕屏蔽'),
        actions: [
          IconButton(
            tooltip: '导入/导出',
            icon: const Icon(Icons.import_export),
            onPressed: () {
              if (!_controller.ensureRulesLoaded()) return;
              showImportExportDialog<List<dynamic>>(
                context,
                title: '弹幕屏蔽规则',
                onExport: () =>
                    Utils.jsonEncoder.convert(_controller.exportRules()),
                onImport: _controller.importDanmakuFilter,
                localFileName: () => 'danmaku_block',
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.only(left: 4, right: 12),
            child: Tooltip(
              message: '启用个人屏蔽规则',
              child: Semantics(
                label: '个人屏蔽规则',
                child: Switch(
                  value: DanmakuOptions.danmakuFilterEnabled,
                  onChanged: (value) {
                    setState(() {
                      DanmakuOptions.danmakuFilterEnabled = value;
                    });
                    DanmakuOptions.saveFilterEnabled();
                  },
                ),
              ),
            ),
          ),
        ],
        bottom: TabBar(
          controller: _controller.tabController,
          tabs: DmBlockType.values
              .map(
                (e) => Obx(
                  () => Tab(
                    text: _controller.hasLoadedRules
                        ? '${e.label}(${_controller.rules[e.index].length})'
                        : e.label,
                  ),
                ),
              )
              .toList(),
        ),
      ),
      body: Obx(
        () => switch (_controller.syncState.value) {
          Loading() => m3eLoading,
          Error(:final errMsg) => scrollErrorWidget(
            errMsg: errMsg ?? '',
            onReload: _controller.queryDanmakuFilter,
          ),
          Success() => tabBarView(
            controller: _controller.tabController,
            children: DmBlockType.values
                .map(
                  (e) => KeepAliveWrapper(
                    child: Obx(
                      () => tabViewBuilder(e.index, _controller.rules[e.index]),
                    ),
                  ),
                )
                .toList(),
          ),
        },
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: '添加',
        onPressed: () {
          if (!_controller.ensureRulesLoaded()) return;
          _showAddDialog(DmBlockType.values[_controller.tabController.index]);
        },
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget tabViewBuilder(int tabIndex, List<SimpleRule> list) {
    if (list.isEmpty) {
      return scrollableError;
    }
    return ListView.builder(
      itemCount: list.length,
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewPaddingOf(context).bottom + 100,
      ),
      itemBuilder: (context, itemIndex) {
        final SimpleRule item = list[itemIndex];
        final child = iconButton(
          iconSize: 20,
          tooltip: '删除',
          icon: const Icon(Icons.delete_outlined),
          onPressed: () => showConfirmDialog(
            context: context,
            title: const Text('确定删除该规则？'),
            onConfirm: () =>
                _controller.danmakuFilterDel(tabIndex, itemIndex, item.id),
          ),
        );
        return ListTile(
          title: Text(
            item.filter,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          trailing: tabIndex == 2
              ? child
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    iconButton(
                      iconSize: 20,
                      tooltip: '编辑',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _showAddDialog(
                        DmBlockType.values[_controller.tabController.index],
                        initFilter: item.filter,
                        itemIndex: itemIndex,
                        itemId: item.id,
                      ),
                    ),
                    child,
                  ],
                ),
        );
      },
    );
  }

  void _showAddDialog(
    DmBlockType type, {
    String initFilter = '',
    int? itemIndex,
    int? itemId,
  }) {
    if (!_controller.ensureRulesLoaded()) return;
    assert((itemIndex == null) == (itemId == null));
    String filter = initFilter;
    final hintText = switch (type) {
      DmBlockType.keyword => '输入过滤的关键词，其它类别请切换标签页后添加',
      DmBlockType.regex => '输入//之间的正则表达式，无需包含头尾的"/"',
      DmBlockType.uid => '输入用户UID',
    };
    final isUid = type == DmBlockType.uid;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${itemId != null ? "编辑" : "添加新的"}${type.label}规则'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(hintText),
            TextFormField(
              autofocus: true,
              initialValue: filter,
              onChanged: (value) => filter = value,
              keyboardType: isUid ? TextInputType.number : null,
              inputFormatters: isUid
                  ? [FilteringTextInputFormatter.digitsOnly]
                  : null,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: Get.back,
            child: Text(
              '取消',
              style: TextStyle(color: Theme.of(context).colorScheme.outline),
            ),
          ),
          TextButton(
            child: const Text('确定'),
            onPressed: () async {
              if (filter != initFilter) {
                Get.back();
                if (itemId != null) {
                  await _controller.danmakuFilterDel(
                    type.index,
                    itemIndex!,
                    itemId,
                  );
                }
                await _controller.danmakuFilterAdd(
                  filter: filter,
                  type: type.index,
                );
              } else {
                SmartDialog.showToast(
                  '输入内容${filter.isEmpty ? "不能为空" : "与上次相同"}',
                );
              }
            },
          ),
        ],
      ),
    );
  }
}
