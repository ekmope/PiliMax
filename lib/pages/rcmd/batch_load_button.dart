import 'package:material_ui/material_ui.dart';

/// A batch can be shorter than the viewport, so scrolling cannot always reach
/// a load-more threshold. Keep an explicit action available for that case.
class RecommendationBatchLoadButton extends StatefulWidget {
  const RecommendationBatchLoadButton({super.key, required this.onLoadMore});

  final Future<void> Function() onLoadMore;

  @override
  State<RecommendationBatchLoadButton> createState() =>
      _RecommendationBatchLoadButtonState();
}

class _RecommendationBatchLoadButtonState
    extends State<RecommendationBatchLoadButton> {
  bool _loading = false;
  bool _failed = false;

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      await widget.onLoadMore();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Center(
    child: Semantics(
      liveRegion: true,
      child: TextButton.icon(
        onPressed: _loading ? null : _load,
        icon: _loading
            ? const SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.expand_more),
        label: Text(
          _loading
              ? '加载中…'
              : _failed
              ? '加载失败，点击重试'
              : '加载下一批',
        ),
      ),
    ),
  );
}
