import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:get/get_rx/get_rx.dart';
import 'package:material_ui/material_ui.dart';

import 'package:PiliMax/models/common/video/source_type.dart';
import 'package:PiliMax/models/model_hot_video_item.dart';
import 'package:PiliMax/utils/page_utils.dart';

mixin PopularPlayAll {
  int? get playlistId;
  String get playlistTitle;

  void openPopularItem(
    HotVideoItemModel item, {
    int index = 0,
    String? heroTag,
  }) {
    final id = playlistId;
    PageUtils.toVideoPage(
      aid: item.aid,
      bvid: item.bvid,
      cid: item.cid,
      cover: item.cover,
      title: item.title,
      dimension: item.dimension,
      heroTag: heroTag,
      extraArguments: isPlayAll.value && id != null && id > 0
          ? {
              'sourceType': SourceType.playlist,
              'favTitle': playlistTitle,
              'mediaId': id,
              'desc': true,
              'oid': item.aid,
              'isContinuePlaying': index != 0,
            }
          : null,
    );
  }

  Widget popularButton(List<HotVideoItemModel>? items) {
    if (items == null || items.isEmpty || (playlistId ?? 0) <= 0) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(right: kFloatingActionButtonMargin),
      child: _playAllBtn(() => openPopularItem(items.first)),
    );
  }

  late double dx = 0;
  late final RxBool isPlayAll = Pref.enablePlayAll.obs;

  void setIsPlayAll(bool isPlayAll) {
    if (this.isPlayAll.value == isPlayAll) return;
    this.isPlayAll.value = isPlayAll;
    GStorage.setting.put(SettingBoxKey.enablePlayAll, isPlayAll);
  }

  Widget _playAllBtn(VoidCallback onPlayAll) {
    return AnimatedSlide(
      offset: isPlayAll.value ? Offset.zero : const Offset(0.75, 0),
      duration: const Duration(milliseconds: 120),
      child: GestureDetector(
        onHorizontalDragDown: (details) => dx = details.globalPosition.dx,
        onHorizontalDragStart: (details) => setIsPlayAll(
          details.globalPosition.dx < dx,
        ),
        child: FloatingActionButton.extended(
          onPressed: () {
            if (isPlayAll.value) {
              onPlayAll();
            } else {
              setIsPlayAll(true);
            }
          },
          label: const Text('播放全部'),
          icon: const Icon(Icons.playlist_play),
        ),
      ),
    );
  }
}
