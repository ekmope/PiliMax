import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// A dialog for editing a list of strings with add/remove/edit functionality
/// Follows Material Design 3 style
class ListEditorDialog extends StatefulWidget {
  final String title;
  final List<String> initialItems;
  final String hintText;
  final String? searchHint;
  final String itemLabel;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final String? Function(String)? validator;

  /// 判断单项是否能编译为正则，返回 false 的项会在行下方标注错误。
  final bool Function(String)? patternValidator;
  // When false, existing items use SelectableText instead of editable TextField
  final bool allowEdit;

  const ListEditorDialog({
    super.key,
    required this.title,
    required this.initialItems,
    this.hintText = '点击添加按钮添加项目',
    this.searchHint,
    this.itemLabel = '项目',
    this.keyboardType,
    this.inputFormatters,
    this.validator,
    this.patternValidator,
    this.allowEdit = true,
  });

  @override
  State<ListEditorDialog> createState() => _ListEditorDialogState();
}

class _ListEditorDialogState extends State<ListEditorDialog> {
  late final List<TextEditingController> _controllers;
  final _addController = TextEditingController();
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  final _addFocusNode = FocusNode();
  bool _searching = false;
  Set<TextEditingController>? _matches;
  late List<String?> _errors;
  String? _addError;

  @override
  void initState() {
    super.initState();
    _controllers = [
      for (final item in widget.initialItems) TextEditingController(text: item),
    ];
    _validate();
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    _addController.dispose();
    _searchController.dispose();
    _scrollController.dispose();
    _addFocusNode.dispose();
    super.dispose();
  }

  // Read every field together so focused, filtered and off-screen edits have
  // the same meaning. Never rewrite a controller while validating its value.
  List<String> _validate() {
    final values = [
      for (final c in _controllers) widget.allowEdit ? c.text.trim() : c.text,
    ];
    final pending = _addController.text.trim();
    final counts = <String, int>{};
    for (final value in values.followedBy([if (pending.isNotEmpty) pending])) {
      counts[value] = (counts[value] ?? 0) + 1;
    }
    String? error(String value) {
      if (value.isEmpty) return '${widget.itemLabel}不能为空';
      if (counts[value]! > 1) return '该${widget.itemLabel}已存在';
      final message = widget.validator?.call(value);
      if (message != null) return message;
      if (widget.patternValidator?.call(value) == false) return '无效的正则表达式';
      return null;
    }

    _errors = [
      for (final value in values) widget.allowEdit ? error(value) : null,
    ];
    _addError = pending.isEmpty ? null : error(pending);
    return [...values, if (pending.isNotEmpty) pending];
  }

  void _onChanged(String _) => setState(() {
    _validate();
  });

  void _addItem() {
    final value = _addController.text.trim();
    if (value.isEmpty) return;
    setState(() {
      _validate();
      if (_addError != null) return;
      _controllers.add(TextEditingController(text: value));
      _addController.clear();
      _validate();
    });
  }

  void _removeItem(int index) {
    final removed = _controllers.removeAt(index);
    _matches?.remove(removed);
    setState(() {
      _validate();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  void _save() {
    final values = _validate();
    if (_addError != null || _errors.any((message) => message != null)) {
      setState(() {
        _searching = false;
        _searchController.clear();
        _matches = null;
      });
      _resetScroll();
      return;
    }
    Get.back(result: values);
  }

  void _resetScroll() {
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  void _filter(String text) {
    final query = text.trim().toLowerCase();
    // Keep an edited row visible until the search itself changes.
    setState(() {
      _matches = query.isEmpty
          ? null
          : {
              for (final c in _controllers)
                if (c.text.toLowerCase().contains(query)) c,
            };
    });
    _resetScroll();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filter = _matches;
    final matches = filter == null
        ? null
        : [
            for (final (index, c) in _controllers.indexed)
              if (filter.contains(c)) index,
          ];
    return AlertDialog(
      title: Row(
        children: [
          Expanded(child: Text(widget.title)),
          if (_controllers.isNotEmpty || _searching)
            IconButton(
              tooltip: _searching ? '退出筛选' : '筛选',
              icon: Icon(_searching ? Icons.close : Icons.search),
              visualDensity: VisualDensity.compact,
              onPressed: () {
                setState(() {
                  _searching = !_searching;
                  _matches = null;
                  _searchController.clear();
                });
                _resetScroll();
              },
            ),
        ],
      ),
      contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_searching)
              TextField(
                controller: _searchController,
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: widget.searchHint ?? '筛选${widget.itemLabel}',
                  isDense: true,
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: '清空筛选',
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _searchController.clear();
                            _filter('');
                          },
                        ),
                ),
                onChanged: _filter,
              )
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _addController,
                      focusNode: _addFocusNode,
                      keyboardType: widget.keyboardType,
                      inputFormatters: widget.inputFormatters,
                      decoration: InputDecoration(
                        hintText: widget.hintText,
                        isDense: true,
                        errorText: _addError,
                      ),
                      onChanged: _onChanged,
                      onSubmitted: (_) => _addItem(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline),
                    onPressed: _addItem,
                    tooltip: '添加',
                  ),
                ],
              ),
            const SizedBox(height: 12),
            if (_controllers.isEmpty || matches?.isEmpty == true)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: Text(
                    _controllers.isEmpty ? '暂无${widget.itemLabel}' : '没有匹配的结果',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.outline,
                    ),
                  ),
                ),
              )
            else
              Flexible(
                child: Container(
                  constraints: const BoxConstraints(maxHeight: 300),
                  child: ListView.builder(
                    controller: _scrollController,
                    shrinkWrap: true,
                    itemCount: matches?.length ?? _controllers.length,
                    itemBuilder: (context, position) {
                      final index = matches?[position] ?? position;
                      return Card(
                        key: ObjectKey(_controllers[index]),
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.only(
                            left: 12,
                            right: 4,
                            top: 4,
                            bottom: 4,
                          ),
                          title: widget.allowEdit
                              ? TextField(
                                  controller: _controllers[index],
                                  keyboardType: widget.keyboardType,
                                  inputFormatters: widget.inputFormatters,
                                  style: theme.textTheme.bodyMedium,
                                  decoration: InputDecoration(
                                    isDense: true,
                                    border: InputBorder.none,
                                    contentPadding: EdgeInsets.zero,
                                    errorText: _errors[index],
                                  ),
                                  onChanged: _onChanged,
                                  onSubmitted: _onChanged,
                                )
                              : SelectableText(
                                  _controllers[index].text,
                                  style: theme.textTheme.bodyMedium,
                                ),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline, size: 20),
                            onPressed: () => _removeItem(index),
                            tooltip: '删除',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        TextButton(
          onPressed: Get.back,
          child: Text(
            '取消',
            style: TextStyle(color: theme.colorScheme.outline),
          ),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text('保存'),
        ),
      ],
    );
  }
}
