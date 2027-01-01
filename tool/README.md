# PiliMax 仓库检查

在仓库根目录执行以下命令。三项检查只需要 Dart 和 Git，不会联网或执行构建。

```sh
dart tool/pilimax/check_setting_bool_defaults.dart
dart tool/pilimax/check_fork_references.dart
dart tool/pilimax/check_upstream_sync.dart
```

- 设置检查核对界面开关与读取器的绑定，并单独比较已评审的默认值。`test/utils/setting_bool_readers_test.dart` 还会在临时数据库中逐键验证读写。
- fork 检查从 `lib/main.dart` 沿导入、导出和 `part` 遍历。条件导入的各个候选都计入，单独出现在测试或工具中的引用不计入。`UNMAPPED-INACTIVE` 仅标记已知未接入的旧卡片。
- 上游检查使用 `fork_map.tsv` 中固定的提交、当前工作树和本地 `upstream/main` 引用。可用环境变量 `PILIMAX_UPSTREAM` 指定另一个本地引用。`ADAPTED-ANCHOR` 表示本地对照文件已有修改，合并前请查阅固定提交的原文。
- `CHECKED` 表示所选引用与本地改动没有重叠。`DRIFT` 表示存在重叠，`LOCAL-ISSUES` 表示登记表有缺口，`SKIPPED` 表示缺少比对所需的提交或引用。后三种状态默认返回非零退出码。`--warn-only` 保留提示，适用于手动工作流。

## 手动工作流

构建入口保持手动触发。选择 Android 时，设置和 fork 检查在打包前执行，其他情况下由共享检查作业执行。共享作业会尝试获取上游引用，并在独立环境准备依赖和 SDK 补丁，检查锁文件、播放工具、静态分析和 Flutter 测试。分析与测试结果列在作业摘要中，失败或跳过会显示警告。

直接使用未应用项目补丁的 Flutter SDK 分析时，部分扩展接口可能无法解析。SDK 版本以 `pubspec.yaml` 为准，依赖版本以 `pubspec.lock` 为准。

## JNI 绑定

run `dart run tool/jnigen.dart`
