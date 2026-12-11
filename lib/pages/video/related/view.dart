import 'dart:math' as math;

import 'package:PiliMax/common/skeleton/video_card_h.dart';
import 'package:PiliMax/common/sliver_single_child_delegate.dart';
import 'package:PiliMax/common/widgets/loading_widget/http_error.dart';
import 'package:PiliMax/pilimax/forks/common/widgets/video_card/video_card_h.dart';
import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/models/model_hot_video_item.dart';
import 'package:PiliMax/pilimax/forks/pages/video/related/controller.dart';
import 'package:PiliMax/pages/video/related/grid_layout.dart';
import 'package:PiliMax/utils/extension/get_ext.dart';
import 'package:PiliMax/utils/grid.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class RelatedVideoPanel extends StatefulWidget {
  const RelatedVideoPanel({super.key, required this.heroTag});
  final String heroTag;
  @override
  State<RelatedVideoPanel> createState() => _RelatedVideoPanelState();
}

class _RelatedVideoPanelState extends State<RelatedVideoPanel> {
  late final RelatedController _relatedController;

  @override
  void initState() {
    super.initState();
    _relatedController = Get.putOrFind(
      RelatedController.new,
      tag: widget.heroTag,
    );
  }

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    final titleSize = Theme.of(context).textTheme.bodyMedium!.fontSize!;
    final textScale = math
        .max(
          1.0,
          math.max(
            textScaler.scale(12) / 12,
            textScaler.scale(titleSize) / titleSize,
          ),
        )
        .toDouble();
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.crossAxisExtent;
        // Avoid narrow two-column cards, especially when system text is enlarged.
        final columns = relatedVideoColumnCount(
          width: width,
          preferredSmallCardWidth: Grid.smallCardWidth,
          textScale: textScale,
        );
        final delegate = SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisExtent: 110 * textScale,
          mainAxisSpacing: 2,
        );
        return SliverPadding(
          padding: const EdgeInsets.only(top: 7, bottom: 100),
          sliver: Obx(
            () => _buildBody(_relatedController.loadingState.value, delegate),
          ),
        );
      },
    );
  }

  Widget _buildBody(
    LoadingState<List<HotVideoItemModel>?> loadingState,
    SliverGridDelegate delegate,
  ) {
    return switch (loadingState) {
      Loading() => SliverGrid(
        gridDelegate: delegate,
        delegate: const SliverSingleChildDelegate(
          count: 10,
          child: Align(
            alignment: .topCenter,
            child: SizedBox(height: 110, child: VideoCardHSkeleton()),
          ),
        ),
      ),
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverGrid.builder(
                gridDelegate: delegate,
                itemBuilder: (context, index) {
                  final item = response[index];
                  return VideoCardH(
                    key: ValueKey(item.bvid),
                    videoItem: item,
                    adaptive: true,
                    heroTag:
                        'video-related-${widget.heroTag}-'
                        '${item.bvid ?? item.aid ?? item.cid}-$index',
                    onRemove: () => _relatedController.loadingState
                      ..value.data!.removeAt(index)
                      ..refresh(),
                  );
                },
                itemCount: response.length,
              )
            : const SliverToBoxAdapter(),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _relatedController.onReload,
      ),
    };
  }
}
