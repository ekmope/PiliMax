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
- `CHECKED` 表示所选引用与本地改动没有重叠。`DRIFT` 表示存在重叠，`LOCAL-ISSUES` 表示登记表有缺口，`SKIPPED` 表示缺少比对所需的提交或引用。后三种状态默认返回非零退出码。只需查看提示时，可加上 `--warn-only`。

## 手动工作流

`Build` 可手动选择 Android、iOS、macOS、Windows x64 和 Linux x64。Android 在打包前检查设置和 fork 引用。上游比对、静态分析和 Flutter 测试按需在本地运行。

`patch.ps1` 会直接修改 Flutter SDK 源码。Android 和 Linux 构建关闭了 Flutter 缓存，避免复用旧补丁或其他平台的补丁。Android 仍保留 Gradle 缓存。Linux 在补丁成功后才安装系统依赖。

直接使用未应用项目补丁的 Flutter SDK 分析时，部分扩展接口可能无法解析。SDK 版本以 `pubspec.yaml` 为准，依赖版本以 `pubspec.lock` 为准。

## JNI 绑定

需要更新 Android JNI 绑定时，在仓库根目录手动运行 `dart run tool/jnigen.dart`。常规构建使用仓库中的 `lib/utils/android/bindings.g.dart`。
