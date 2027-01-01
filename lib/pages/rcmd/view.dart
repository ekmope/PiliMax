import 'package:PiliMax/common/skeleton/video_card_v.dart';
import 'package:PiliMax/common/sliver_single_child_delegate.dart';
import 'package:PiliMax/common/style.dart';
import 'package:PiliMax/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliMax/common/widgets/loading_widget/http_error.dart';
import 'package:PiliMax/common/widgets/video_card/video_card_v.dart';
import 'package:PiliMax/pilimax/common/widgets/video_card/video_hero_tag.dart';
import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/pages/rcmd/controller.dart';
import 'package:PiliMax/pages/rcmd/batch_load_button.dart';
import 'package:PiliMax/pages/home/home_preview_scope.dart';
import 'package:PiliMax/utils/grid.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/platform_utils.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class RcmdPage extends StatefulWidget {
  const RcmdPage({super.key});

  @override
  State<RcmdPage> createState() => _RcmdPageState();
}

class _RcmdPageState extends State<RcmdPage>
    with AutomaticKeepAliveClientMixin {
  final RcmdController controller = Get.put(RcmdController());

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colorScheme = ColorScheme.of(context);
    final preview = HomePreviewScope.of(context);
    final child = Container(
      clipBehavior: .hardEdge,
      margin: const .symmetric(horizontal: Style.safeSpace),
      decoration: const BoxDecoration(borderRadius: Style.mdRadius),
      child: refreshIndicator(
        key: preview ? null : controller.refreshKey,
        onRefresh: controller.onRefresh,
        child: CustomScrollView(
          controller: controller.scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: EdgeInsets.only(
                top: Style.cardSpace,
                bottom: Pref.rcmdLoadLimit > 0 ? 12 : 100,
              ),
              sliver: Obx(
                () => _buildBody(colorScheme, controller.loadingState.value),
              ),
            ),
            SliverToBoxAdapter(
              child: Obx(() {
                // Loading and Error have no data. Always observe the state,
                // including when batching is disabled, to keep Obx reactive.
                final response = controller.loadingState.value.dataOrNull;
                return Pref.rcmdLoadLimit > 0 && response?.isNotEmpty == true
                    ? Padding(
                        padding: const EdgeInsets.only(bottom: 88),
                        child: RecommendationBatchLoadButton(
                          onLoadMore: controller.onLoadMore,
                        ),
                      )
                    : const SizedBox.shrink();
              }),
            ),
          ],
        ),
      ),
    );
    if (!PlatformUtils.isDesktop || preview) return child;
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        Positioned(
          right: 16,
          bottom: MediaQuery.paddingOf(context).bottom + 88,
          child: StreamBuilder(
            stream: GStorage.setting.watch(key: SettingBoxKey.showRefreshFAB),
            builder: (context, _) => Pref.showRefreshFAB
                ? FloatingActionButton(
                    heroTag: null,
                    tooltip: '刷新',
                    onPressed: controller.toTopAndRefresh,
                    backgroundColor: colorScheme.secondaryContainer,
                    foregroundColor: colorScheme.onSecondaryContainer,
                    child: const Icon(Icons.refresh),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }

  late final gridDelegate = SliverGridDelegateWithExtentAndRatio(
    mainAxisSpacing: Style.cardSpace,
    crossAxisSpacing: Style.cardSpace,
    maxCrossAxisExtent: Pref.recommendCardWidth,
    childAspectRatio: Style.aspectRatio,
    mainAxisExtent: MediaQuery.textScalerOf(context).scale(90),
  );

  Widget _buildBody(
    ColorScheme colorScheme,
    LoadingState<List<dynamic>?> loadingState,
  ) {
    final lastRefreshAt = controller.lastRefreshAt;
    return switch (loadingState) {
      Loading() => _buildSkeleton,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverGrid.builder(
                gridDelegate: gridDelegate,
                itemBuilder: (context, index) {
                  if (index == response.length - 1 && Pref.rcmdLoadLimit == 0) {
                    controller.onLoadMore();
                  }
                  if (lastRefreshAt != null) {
                    if (lastRefreshAt == index) {
                      return GestureDetector(
                        onTap: controller.toTopAndRefresh,
                        child: Card(
                          child: Container(
                            alignment: Alignment.center,
                            padding: const .symmetric(horizontal: 10),
                            child: Text(
                              '上次看到这里\n点击刷新',
                              textAlign: .center,
                              style: TextStyle(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      );
                    }
                    final actualIndex = index > lastRefreshAt
                        ? index - 1
                        : index;
                    final item = response[actualIndex];
                    final heroTag = VideoHeroTag.forItem(
                      scope: 'rcmd',
                      item: item,
                      contentId: item.bvid ?? item.aid ?? item.cid ?? 'unknown',
                    );
                    return VideoCardV(
                      key: ValueKey(heroTag),
                      videoItem: item,
                      heroTag: heroTag,
                      onRemove: () {
                        if (controller.lastRefreshAt != null &&
                            actualIndex < controller.lastRefreshAt!) {
                          controller.lastRefreshAt =
                              controller.lastRefreshAt! - 1;
                        }
                        controller.loadingState
                          ..value.data!.removeAt(actualIndex)
                          ..refresh();
                      },
                    );
                  } else {
                    final item = response[index];
                    final heroTag = VideoHeroTag.forItem(
                      scope: 'rcmd',
                      item: item,
                      contentId: item.bvid ?? item.aid ?? item.cid ?? 'unknown',
                    );
                    return VideoCardV(
                      key: ValueKey(heroTag),
                      videoItem: item,
                      heroTag: heroTag,
                      onRemove: () => controller.loadingState
                        ..value.data!.removeAt(index)
                        ..refresh(),
                    );
                  }
                },
                itemCount: lastRefreshAt != null
                    ? response.length + 1
                    : response.length,
              )
            : HttpError(onReload: controller.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: controller.onReload,
      ),
    };
  }

  Widget get _buildSkeleton => SliverGrid(
    gridDelegate: gridDelegate,
    delegate: const SliverSingleChildDelegate(
      count: 10,
      child: VideoCardVSkeleton(),
    ),
  );
}
