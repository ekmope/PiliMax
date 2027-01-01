import 'package:PiliMax/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliMax/common/widgets/loading_widget/http_error.dart';
import 'package:PiliMax/pilimax/forks/common/widgets/video_card/video_card_h.dart';
import 'package:PiliMax/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/pages/common/popular_play_all.dart';
import 'package:PiliMax/pages/common/fab_mixin.dart'
    show NoRightMarginFabLocation;
import 'package:PiliMax/models/model_hot_video_item.dart';
import 'package:PiliMax/pages/popular_precious/controller.dart';
import 'package:PiliMax/utils/grid.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class PopularPreciousPage extends StatefulWidget {
  const PopularPreciousPage({super.key});

  @override
  State<PopularPreciousPage> createState() => _PopularPreciousPageState();
}

class _PopularPreciousPageState extends State<PopularPreciousPage>
    with GridMixin, PopularPlayAll {
  final _controller = Get.put(PopularPreciousController());

  @override
  int? get playlistId => _controller.mediaId;
  @override
  String get playlistTitle => '入站必刷';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      floatingActionButtonLocation: const NoRightMarginFabLocation(),
      floatingActionButton: Obx(
        () => popularButton(_controller.loadingState.value.dataOrNull),
      ),
      appBar: AppBar(title: const Text('入站必刷')),
      body: refreshIndicator(
        onRefresh: _controller.onRefresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            ViewSliverSafeArea(
              sliver: Obx(() => _buildBody(_controller.loadingState.value)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(LoadingState<List<HotVideoItemModel>?> value) {
    switch (value) {
      case Loading():
        return gridSkeleton;
      case Success<List<HotVideoItemModel>?>(:final response):
        if (response == null || response.isEmpty) {
          return HttpError(onReload: _controller.onReload);
        }
        return SliverGrid.builder(
          gridDelegate: gridDelegate,
          itemCount: response.length,
          itemBuilder: (context, index) {
            final item = response[index];
            return VideoCardH(
              key: ValueKey(item.bvid),
              videoItem: item,
              heroTag:
                  'popular-precious-${item.bvid ?? item.aid ?? item.cid}-$index',
              onTapWithHeroTag: (heroTag) =>
                  openPopularItem(item, index: index, heroTag: heroTag),
            );
          },
        );
      case Error(:final errMsg):
        return HttpError(errMsg: errMsg, onReload: _controller.onReload);
    }
  }
}
