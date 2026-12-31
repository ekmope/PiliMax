import 'package:PiliMax/utils/theme_utils.dart';
import 'package:PiliMax/utils/extension/theme_ext.dart';
import 'package:PiliMax/pilimax/services/playback/player_diagnostics.dart';
import 'package:PiliMax/pilimax/pages/setting/pages/crash_report.dart';
import 'package:PiliMax/pilimax/services/crash/native_crash_bridge.dart';
import 'package:PiliMax/pilimax/services/crash/crash_reporter.dart';
import 'package:PiliMax/pilimax/services/route_restore_service.dart';

import 'dart:async';
import 'dart:convert';

import 'package:PiliMax/build_config.dart';
import 'package:PiliMax/common/constants.dart';
import 'package:PiliMax/common/widgets/button/icon_button.dart';

import 'package:PiliMax/pilimax/common/widgets/selectable_text.dart';

import 'package:PiliMax/pilimax/services/crash/crash_report.dart';
import 'package:PiliMax/pilimax/services/crash/crash_report_store.dart';

import 'package:PiliMax/services/logger.dart';
import 'package:PiliMax/utils/date_utils.dart';
import 'package:PiliMax/pilimax/utils/log_file_export.dart';

import 'package:PiliMax/utils/page_utils.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:PiliMax/utils/json_file_handler.dart';
import 'package:catcher_2/catcher_2.dart';
import 'package:catcher_2/utils/log_printer.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

class LogsPage extends StatefulWidget {
  const LogsPage({super.key});

  @override
  State<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends State<LogsPage>
    with SingleTickerProviderStateMixin {
  late final TabController tabs = TabController(length: 3, vsync: this);
  final search = TextEditingController();
  List<_Entry> entries = [];
  String query = '', kind = '', stats = '正在加载';
  int generation = 0, limit = 50;
  bool searching = false;
  Timer? _refresh;
  void _archiveChanged() {
    _refresh ??= Timer(const Duration(milliseconds: 350), () {
      _refresh = null;
      if (mounted) {
        unawaited(reload());
      }
    });
  }

  _ExpandedItem<_DeviceInfo>? info;
  @override
  void initState() {
    super.initState();
    if (Catcher2.instance case final c?) {
      info = _ExpandedItem((
        c.deviceParameters,
        c.applicationParameters,
        c.customParameters,
      ));
    }
    CrashReportStore.changes.addListener(_archiveChanged);
    reload();
  }

  @override
  void dispose() {
    _refresh?.cancel();
    CrashReportStore.changes.removeListener(_archiveChanged);
    tabs.dispose();
    search.dispose();
    super.dispose();
  }

  Future<void> reload() async {
    final id = ++generation;
    final next = <_Entry>[];
    final notes = <String>[];
    try {
      final data = await CrashReportStore.inspect();
      notes.add(
        '异常报告 ${data.reports.length}/30 · ${data.bytes ~/ 1024} KiB / 2 MiB${data.damaged ? " · 归档损坏" : ""}',
      );
      for (final report in data.reports) {
        next.add(_Entry(report, null, report.crashedAtMillis));
      }
    } catch (_) {
      notes.add('异常报告读取失败，请刷新');
    }
    try {
      final data = await JsonFileHandler.read();
      notes.add(
        '普通错误 ${data.lines.length} 条 · ${data.bytes ~/ 1024} KiB / 6 MiB · 损坏或截断 ${data.damaged}',
      );
      for (final line in data.lines) {
        final report = Report.fromJson(jsonDecode(line));
        next.add(
          _Entry(
            null,
            _ExpandedItem(report),
            report.dateTime.millisecondsSinceEpoch,
          ),
        );
      }
    } catch (_) {
      notes.add('普通错误读取失败，请刷新');
    }
    next.sort((a, b) => b.time.compareTo(a.time));
    notes.add(await NativeCrashBridge.status());
    if (mounted && generation == id) {
      setState(() {
        entries = next;
        stats = notes.join('\n');
      });
    }
  }

  List<_Entry> filtered(int index) => entries
      .where(
        (e) =>
            (index == 0 || (index == 1) == (e.crash != null)) &&
            (kind.isEmpty || kind == e.label) &&
            (query.isEmpty || e.content.toLowerCase().contains(query)),
      )
      .toList();
  Future<void> clear(int scope) async {
    final name = ['全部日志', '异常报告', '普通错误'][scope];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('清空$name？'),
        content: const Text('包含所有版本和筛选范围之外的记录，无法撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    ++generation;
    var success = true;
    try {
      if (scope != 2) {
        await CrashReporter.clearHistory();
      }
    } catch (_) {
      success = false;
    }
    if (scope != 1 && !await LoggerUtils.clearLogs()) {
      success = false;
    }
    SmartDialog.showToast(success ? '已清空$name' : '清空未完成，请查看剩余记录');
    if (mounted) {
      await reload();
    }
  }

  Future<void> action(String value) async {
    if (value.startsWith('delete')) {
      await clear(int.parse(value.substring(6)));
      return;
    }
    if (value.startsWith('filter')) {
      setState(() {
        kind = value.substring(6);
        limit = 50;
      });
      return;
    }
    if (value == 'refresh') {
      await reload();
      return;
    }
    if (value == 'feedback') {
      PageUtils.launchURL('${Constants.sourceCodeUrl}/issues');
      return;
    }
    if (value == 'info') {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('日志统计与设备信息'),
          content: SizedBox(
            width: 360,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$stats\n${CrashReporter.health}\n本次普通日志${JsonFileHandler.active ? "已启用" : "已关闭"} · 文件操作失败 ${JsonFileHandler.failures} · 轮换 ${JsonFileHandler.rotations}\n最近写入 ${JsonFileHandler.lastWrite ?? "暂无"}\n普通日志设置重启生效，异常报告独立采集。',
                  ),
                  if (info case final device?) _InfoCard(info: device),
                ],
              ),
            ),
          ),
        ),
      );
      return;
    }
    try {
      if (value == 'log' || value == 'network') {
        final ordinary = value == 'log';
        await GStorage.setting.put(
          ordinary ? SettingBoxKey.enableLog : SettingBoxKey.enableNetworkLog,
          ordinary ? !Pref.enableLog : !Pref.enableNetworkLog,
        );
        if (mounted) {
          setState(() {});
        }
        SmartDialog.showToast('设置已保存，重启生效');
        return;
      }
      final full = value == 'full';
      final list = full ? entries : filtered(tabs.index);
      final extra = full
          ? await RouteRestoreService.exportStartupDiagnostics()
          : '';
      final output = [
        PlayerDiagnostics.exportText(),
        if (full) stats,
        if (extra.isNotEmpty) extra,
        for (final e in list)
          value == 'brief'
              ? '${DateTime.fromMillisecondsSinceEpoch(e.time)} ${e.label} ${e.crash?.rootCause ?? e.log?.item.error}'
              : e.content,
      ].join('\n\n');
      if (output.isEmpty) {
        SmartDialog.showToast('暂无匹配记录');
        return;
      }
      if (value == 'copy') {
        await LogFileExport.copy(output);
      } else {
        await LogFileExport.share(
          content: output,
          filePrefix: 'pilimax_diagnostics',
          subject: 'PiliMax 错误日志',
        );
      }
    } catch (_) {
      SmartDialog.showToast('操作失败，请稍后重试');
    }
  }

  Future<void> open(CrashReport report) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => CrashReportPage(report: report)),
    );
    if (mounted) {
      await reload();
    }
  }

  Widget card(_Entry e, int tab) {
    final report = e.crash;
    if (report == null) {
      return _ReportCard(report: e.log!);
    }
    final related = entries
        .where(
          (item) =>
              item.log != null &&
              (item.time - e.time).abs() <= 120000 &&
              (report.sessionId.startsWith('native:') ||
                  report.sessionId == 'legacy' ||
                  item.log!.item.customParameters['diagnosticSession'] ==
                      null ||
                  item.log!.item.customParameters['diagnosticSession'] ==
                      report.sessionId),
        )
        .toList();
    final scheme = ColorScheme.of(context);
    return Card(
      child: Column(
        children: [
          ListTile(
            onTap: () => open(report),
            leading: Icon(
              report.isFatalCandidate
                  ? Icons.error_outline
                  : Icons.info_outline,
              color: report.isFatalCandidate ? scheme.error : scheme.primary,
            ),
            title: Text(
              '${e.label} · ${report.exceptionType}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              '${report.crashedAtText}\n${report.rootCause}',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: const Icon(Icons.chevron_right),
          ),
          LogTimeline(
            tab: tab,
            reportId: report.reportId,
            title: Text('故障时间线 · 附近 ${related.length} 条错误'),
            children: [
              for (final event in report.recentEvents)
                ListTile(dense: true, title: Text(event)),
              for (final item in ([
                ...related,
                e,
              ]..sort((a, b) => a.time.compareTo(b.time))))
                ListTile(
                  dense: true,
                  leading: Icon(
                    item == e ? Icons.error_outline : Icons.schedule,
                  ),
                  title: Text(
                    item == e
                        ? report.exceptionType
                        : item.log!.item.error.toString(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${DateTime.fromMillisecondsSinceEpoch(item.time)} · ${item == e
                        ? "报告发生"
                        : item.log!.item.customParameters["diagnosticSession"] == report.sessionId
                        ? "同会话"
                        : "仅时间相近"}',
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget page(int i) {
    final items = filtered(i);
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView.builder(
        key: PageStorageKey<String>('logs-list-$i'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(12),
        itemCount: items.isEmpty
            ? 1
            : items.length > limit
            ? limit + 1
            : items.length,
        itemBuilder: (context, index) {
          if (items.isEmpty) {
            return Center(
              child: Text(
                stats == '正在加载' || stats.contains('失败') ? stats : '暂无匹配记录',
              ),
            );
          }
          if (index == limit) {
            return TextButton(
              onPressed: () => setState(() => limit += 50),
              child: const Text('再加载 50 条'),
            );
          }
          final entry = items[index];
          final key =
              entry.crash?.reportId ??
              entry.log?.item.customParameters['eventId'] ??
              '${entry.time}-$index';
          try {
            return KeyedSubtree(
              key: ValueKey((i, entry.crash != null, key)),
              child: card(entry, i),
            );
          } catch (_) {
            return ListTile(
              title: const Text('此条日志无法显示'),
              trailing: IconButton(
                tooltip: '复制日志',
                icon: const Icon(Icons.copy_outlined),
                onPressed: () => LogFileExport.copy(entry.content),
              ),
            );
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    PopupMenuItem<String> option(String key, String label) =>
        PopupMenuItem(value: key, child: Text(label));
    return Scaffold(
      appBar: AppBar(
        title: searching
            ? TextField(
                controller: search,
                autofocus: true,
                decoration: const InputDecoration(hintText: '搜索错误、版本、会话'),
                onSubmitted: (v) => setState(() {
                  query = v.trim().toLowerCase();
                  limit = 50;
                }),
              )
            : const Text('错误日志'),
        actions: [
          IconButton(
            tooltip: searching ? '关闭搜索' : '搜索',
            icon: Icon(searching ? Icons.close : Icons.search),
            onPressed: () => setState(() {
              searching = !searching;
              query = '';
              search.clear();
            }),
          ),
          PopupMenuButton<String>(
            tooltip: '筛选',
            icon: const Icon(Icons.filter_list),
            onSelected: action,
            itemBuilder: (_) => [
              option('filter', '所有分类'),
              for (final label in entries.map((e) => e.label).toSet())
                option('filter$label', label),
            ],
          ),
          PopupMenuButton<String>(
            onSelected: action,
            itemBuilder: (_) => [
              option('refresh', '刷新日志'),
              option('info', '日志统计与设备信息'),
              option('copy', '复制当前筛选结果'),
              option('export', '导出当前筛选结果'),
              option('brief', '导出精简日志'),
              option('full', '导出完整诊断日志'),
              const PopupMenuDivider(),
              option('log', '${Pref.enableLog ? "关闭" : "开启"}普通日志'),
              if (BuildConfig.localDiagnostics)
                option('network', '${Pref.enableNetworkLog ? "关闭" : "开启"}网络日志'),
              option('delete2', '清空普通错误'),
              option('delete1', '清空异常报告'),
              option('delete0', '清空全部日志'),
              option('feedback', '错误反馈'),
            ],
          ),
        ],
        bottom: TabBar(
          controller: tabs,
          tabs: const [
            Tab(text: '全部'),
            Tab(text: '异常报告'),
            Tab(text: '普通错误'),
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            ExpansionTile(
              title: const Text('本次播放器诊断（含无错误记录的状态）'),
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: SizedBox(
                    height: 180,
                    child: SingleChildScrollView(
                      child: SelectableText(PlayerDiagnostics.exportText()),
                    ),
                  ),
                ),
              ],
            ),
            if (kind.isNotEmpty)
              InputChip(label: Text(kind), onDeleted: () => action('filter')),
            if (stats.contains('失败') || stats.contains('归档损坏'))
              TextButton(onPressed: reload, child: Text(stats)),
            Expanded(
              child: TabBarView(
                controller: tabs,
                children: [for (int i = 0; i < 3; i++) page(i)],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class LogTimeline extends StatelessWidget {
  const LogTimeline({
    super.key,
    required this.tab,
    required this.reportId,
    required this.title,
    required this.children,
  });
  final int tab;
  final String reportId;
  final Widget title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => ExpansionTile(
    // Otherwise ExpansionTile reads the enclosing scroll offset as a bool.
    key: PageStorageKey<String>('logs-timeline-$tab-$reportId'),
    title: title,
    children: children,
  );
}

class _Entry {
  final CrashReport? crash;
  final _ExpandedItem<Report>? log;
  final int time;
  _Entry(this.crash, this.log, this.time);
  String get content => crash?.toClipboardText() ?? log.toString();
  String get label {
    final r = crash;
    if (r == null) return '普通错误';
    if (r.reason.toLowerCase() == 'anr') return '应用无响应';
    if (r.isFatalCandidate) return '致命异常';
    if (r.source.name == 'androidExitInfo') return '系统退出';
    return '诊断';
  }
}

typedef _DeviceInfo = (
  Map<String, dynamic>,
  Map<String, dynamic>,
  Map<String, dynamic>,
);

class _InfoCard extends StatelessWidget {
  final _ExpandedItem<_DeviceInfo> info;

  const _InfoCard({required this.info});

  Widget _buildMapSection(
    Color color,
    String title,
    Map<String, dynamic> map,
  ) {
    if (map.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      spacing: 4,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Text(
          title,
          style: TextStyle(
            fontWeight: ThemeUtils.theme.bold,
            color: color,
            fontSize: 15,
          ),
        ),
        ...map.entries.map(
          (entry) => Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '• ${entry.key}: ',
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
                TextSpan(
                  text: entry.value.toString(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    return _card([
      Row(
        spacing: 8,
        children: [
          Icon(
            Icons.info_outline,
            size: 22,
            color: colorScheme.primary,
          ),
          Expanded(
            child: Text(
              '相关信息',
              style: TextStyle(
                fontWeight: Theme.of(context).bold,
                fontSize: 15,
              ),
              maxLines: 1,
              overflow: .ellipsis,
            ),
          ),
          iconButton(
            size: 34,
            iconSize: 22,
            tooltip: '复制相关信息',
            onPressed: () {
              final report = Report(
                '',
                null,
                DateTime(1970),
                info.item.$1,
                info.item.$2,
                info.item.$3,
                null,
              ).formatInfo();
              LogFileExport.copy(report);
            },
            icon: const Icon(Icons.copy_outlined, size: 16),
          ),
          iconButton(
            size: 34,
            iconSize: 22,
            tooltip: info.isExpanded ? '收起' : '展开',
            icon: Icon(
              info.isExpanded ? Icons.expand_less : Icons.expand_more,
            ),
            onPressed: () {
              info.isExpanded = !info.isExpanded;
              (context as Element).markNeedsBuild();
            },
          ),
        ],
      ),
      if (info.isExpanded) ...[
        _buildMapSection(colorScheme.primary, '设备信息', info.item.$1),
        _buildMapSection(colorScheme.primary, '应用信息', info.item.$2),
        _buildMapSection(colorScheme.primary, '编译信息', info.item.$3),
      ],
    ]);
  }
}

class _ReportCard extends StatelessWidget {
  final _ExpandedItem<Report> report;

  const _ReportCard({required this.report});

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    late final stackTrace = PrettyLogPrinter.formatStackString(
      report.item.stackTrace?.toString(),
      -1,
    );
    final dateTime = DateFormatUtils.longFormatDs.format(report.item.dateTime);
    return _card([
      Row(
        crossAxisAlignment: .start,
        children: [
          Expanded(
            child: Column(
              spacing: 6,
              crossAxisAlignment: .start,
              children: [
                Text(
                  report.item.error.toString(),
                  style: TextStyle(
                    fontWeight: Theme.of(context).bold,
                    fontSize: 15,
                  ),
                  maxLines: 2,
                  overflow: .ellipsis,
                ),
                Text(
                  dateTime,
                  style: TextStyle(
                    height: 1.2,
                    color: colorScheme.outline,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          iconButton(
            size: 34,
            iconSize: 22,
            tooltip: '复制',
            onPressed: () => LogFileExport.copy(report.toString()),
            icon: const Icon(Icons.copy_outlined, size: 16),
          ),
          iconButton(
            size: 34,
            iconSize: 22,
            tooltip: report.isExpanded ? '收起' : '展开',
            icon: Icon(
              report.isExpanded ? Icons.expand_less : Icons.expand_more,
            ),
            onPressed: () {
              report.isExpanded = !report.isExpanded;
              (context as Element).markNeedsBuild();
            },
          ),
        ],
      ),
      if (report.isExpanded) ...[
        const SizedBox(height: 16),
        Text(
          '错误详情',
          style: TextStyle(
            fontWeight: Theme.of(context).bold,
            color: colorScheme.error,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const .all(12),
          decoration: BoxDecoration(
            color: colorScheme.surface,
            borderRadius: const .all(.circular(8)),
            border: .all(color: colorScheme.outline.withValues(alpha: 0.5)),
          ),
          child: SelectionText(
            report.item.error.toString(),
            style: TextStyle(
              fontFamily: 'Monospace',
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        // stackTrace may be null or String("null") or blank
        if (stackTrace != null && stackTrace.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            '堆栈跟踪',
            style: TextStyle(
              fontWeight: Theme.of(context).bold,
              color: colorScheme.error,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const .all(12),
            decoration: BoxDecoration(
              color: colorScheme.surface,
              borderRadius: const .all(.circular(8)),
              border: .all(color: colorScheme.outline.withValues(alpha: 0.5)),
            ),
            child: SelectionText.rich(
              TextSpan(
                children: stackTrace
                    .map(
                      (i) => TextSpan(
                        text: '$i\n',
                        style: i.contains('(package:${Constants.appName}')
                            ? TextStyle(
                                color: colorScheme.onSurface,
                                fontWeight: .w600,
                              )
                            : TextStyle(color: colorScheme.onSurfaceVariant),
                      ),
                    )
                    .toList(),
              ),
              style: const TextStyle(fontFamily: 'Monospace', fontSize: 13),
            ),
          ),
        ],
      ],
    ]);
  }
}

Widget _card(List<Widget> contents) {
  return Card(
    child: Padding(
      padding: const .all(12),
      child: Column(
        crossAxisAlignment: .stretch,
        children: contents,
      ),
    ),
  );
}

class _ExpandedItem<T> {
  bool isExpanded = false;
  final T item;

  _ExpandedItem(this.item);

  @override
  String toString() => item.toString();
}
