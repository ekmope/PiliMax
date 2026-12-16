import 'dart:async';

import 'package:PiliMax/common/widgets/dialog/dialog.dart';
import 'package:PiliMax/http/fav.dart';
import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/http/search.dart';
import 'package:PiliMax/models/common/fav_order_type.dart';
import 'package:PiliMax/models/common/video/source_type.dart';
import 'package:PiliMax/models_new/fav/fav_detail/data.dart';
import 'package:PiliMax/models_new/fav/fav_detail/media.dart';
import 'package:PiliMax/models_new/fav/fav_folder/list.dart';
import 'package:PiliMax/pages/common/common_list_controller.dart';
import 'package:PiliMax/pages/common/multi_select/base.dart';
import 'package:PiliMax/pages/common/multi_select/multi_select_controller.dart';
import 'package:PiliMax/pages/common/page_order/page_order_mixin.dart';
import 'package:PiliMax/pages/fav_sort/view.dart';
import 'package:PiliMax/services/download/download_service.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts.dart';
import 'package:PiliMax/pilimax/utils/download_dialog_utils.dart';
import 'package:PiliMax/utils/extension/scroll_controller_ext.dart';
import 'package:PiliMax/utils/page_utils.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:flutter/widgets.dart' show BuildContext, Text, ValueChanged;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

mixin BaseFavController
    on
        CommonListController<FavDetailData, FavDetailItemModel>,
        DeleteItemMixin<FavDetailData, FavDetailItemModel> {
  bool get isOwner;
  int get mediaId;

  ValueChanged<int>? updateCount;

  void onViewFav(FavDetailItemModel item, int? index, {String? heroTag});

  Future<void> onCancelFav(int index, int id, int type) async {
    final res = await FavHttp.favVideo(
      resources: '$id:$type',
      delIds: mediaId.toString(),
    );
    if (res.isSuccess) {
      loadingState
        ..value.data!.removeAt(index)
        ..refresh();
      updateCount?.call(1);
      SmartDialog.showToast('取消收藏');
    } else {
      res.toast();
    }
  }

  @override
  void onRemove() {
    showConfirmDialog(
      context: Get.context!,
      title: const Text('提示'),
      content: const Text('确认删除所选收藏吗？'),
      onConfirm: () async {
        final removeList = allChecked.toSet();
        final res = await FavHttp.favVideo(
          resources: removeList
              .map((item) => '${item.id}:${item.type}')
              .join(','),
          delIds: mediaId.toString(),
        );
        if (res.isSuccess) {
          updateCount?.call(removeList.length);
          afterDelete(removeList);
          SmartDialog.showToast('取消收藏');
        } else {
          res.toast();
        }
      },
    );
  }
}

class FavDetailController
    extends MultiSelectController<FavDetailData, FavDetailItemModel>
    with BaseFavController, PageOrderMixin<FavDetailData, FavDetailItemModel> {
  @override
  late int mediaId;
  late String heroTag;
  final Rx<FavFolderInfo> folderInfo = FavFolderInfo().obs;
  final RxBool _isOwner = false.obs;
  final Rx<FavOrderType> order = FavOrderType.mtime.obs;

  @override
  bool get isOwner => _isOwner.value;

  late final account = Accounts.main;

  late double dx = 0;
  late final RxBool isPlayAll = Pref.enablePlayAll.obs;

  void setIsPlayAll(bool isPlayAll) {
    if (this.isPlayAll.value == isPlayAll) return;
    this.isPlayAll.value = isPlayAll;
    GStorage.setting.put(SettingBoxKey.enablePlayAll, isPlayAll);
  }

  @override
  int get count => folderInfo.value.mediaCount;

  @override
  int get ps => _ps;

  static const _ps = 20;

  @override
  void onInit() {
    super.onInit();

    mediaId = int.parse(Get.parameters['mediaId']!);
    heroTag = Get.parameters['heroTag']!;
    final initial = Get.arguments;
    if (initial is FavFolderInfo && initial.id == mediaId) {
      // Keep detail edits isolated from the source grid while loading.
      folderInfo.value = FavFolderInfo(
        id: initial.id,
        fid: initial.fid,
        mid: initial.mid,
        title: initial.title,
        cover: initial.cover,
        mediaCount: initial.mediaCount,
        attr: initial.attr,
        upper: initial.upper,
        intro: initial.intro,
        favState: initial.favState,
      );
    }

    queryData();
  }

  @override
  bool get hasFooter => true;

  @override
  List<FavDetailItemModel>? getDataList(FavDetailData response) {
    if (pageDesc) {
      if (page == 1) {
        isEnd = true;
      }
    } else if (response.hasMore == false) {
      isEnd = true;
    }
    return response.medias;
  }

  @override
  void checkIsEnd(int length) {
    if (length >= folderInfo.value.mediaCount) {
      isEnd = true;
    }
  }

  @override
  bool customHandleResponse(bool isRefresh, Success<FavDetailData> response) {
    if (isRefresh) {
      FavDetailData data = response.response;
      folderInfo.value = data.info!;
      _isOwner.value = data.info?.mid == account.mid;
    }
    return false;
  }

  @override
  ValueChanged<int>? get updateCount =>
      (count) => folderInfo
        ..value.mediaCount -= count
        ..refresh();

  @override
  Future<LoadingState<FavDetailData>> customGetData() =>
      FavHttp.userFavFolderDetail(
        pn: page,
        ps: _ps,
        mediaId: mediaId,
        order: order.value,
        pageDesc: pageDesc,
      );

  void toViewPlayAll() {
    if (loadingState.value case Success(:final response)) {
      if (response == null || response.isEmpty) return;

      for (FavDetailItemModel element in response) {
        if (element.ugc?.firstCid == null) {
          continue;
        } else {
          onViewFav(element, null);
          break;
        }
      }
    }
  }

  @override
  Future<void> onReload() {
    scrollController.jumpToTop();
    return super.onReload();
  }

  Future<void> onFav(bool isFav) async {
    if (!account.isLogin) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    final res = isFav
        ? await FavHttp.unfavFavFolder(mediaId)
        : await FavHttp.favFavFolder(mediaId);

    if (res.isSuccess) {
      folderInfo
        ..value.favState = isFav ? 0 : 1
        ..refresh();
      SmartDialog.showToast('${isFav ? '取消' : ''}收藏成功');
    } else {
      res.toast();
    }
  }

  Future<void> cleanFav() async {
    final res = await FavHttp.cleanFav(mediaId: mediaId);
    if (res.isSuccess) {
      SmartDialog.showToast('清除成功');
      Timer(const Duration(milliseconds: 200), onReload);
    } else {
      res.toast();
    }
  }

  void onSort() {
    if (loadingState.value case Success(:final response)) {
      if (response != null && response.isNotEmpty) {
        if (folderInfo.value.mediaCount > 1000) {
          SmartDialog.showToast('内容太多啦！超过1000不支持排序');
          return;
        }
        Get.to(FavSortPage(favDetailController: this));
      }
    }
  }

  Future<void> batchDownloadSelected(BuildContext context) async {
    final selected = allChecked.toList();
    if (selected.isEmpty) {
      SmartDialog.showToast('未选择条目');
      return;
    }

    final quality = await DownloadDialogUtils.confirmDownloadQuality(context);
    if (quality == null) {
      return;
    }

    var added = 0;
    var skipped = 0;
    SmartDialog.showLoading(msg: '正在加入下载队列');
    try {
      final downloadService = Get.find<DownloadService>();
      for (final item in selected) {
        try {
          final bvid = item.bvid?.trim();
          final duration = item.duration;
          if (bvid == null ||
              bvid.isEmpty ||
              duration == null ||
              duration <= 0 ||
              item.type != 2) {
            skipped++;
            continue;
          }

          final cid = item.ugc?.firstCid ?? await SearchHttp.ab2c(bvid: bvid);
          if (cid == null) {
            skipped++;
            continue;
          }

          await downloadService.downloadByIdentifiers(
            cid: cid,
            bvid: bvid,
            totalTimeMilli: duration * 1000,
            aid: item.id,
            title: item.title,
            cover: item.cover,
            ownerId: item.upper?.mid,
            ownerName: item.upper?.name,
            quality: quality,
          );
          added++;
        } catch (_) {
          skipped++;
        }
      }
    } finally {
      SmartDialog.dismiss();
    }

    SmartDialog.showToast(
      '已加入 $added 个缓存任务${skipped > 0 ? '，跳过 $skipped 个' : ''}',
    );
    handleSelect(checked: false);
  }

  @override
  void onViewFav(FavDetailItemModel item, int? index, {String? heroTag}) {
    final folder = folderInfo.value;
    // TODO: dimension
    PageUtils.toVideoPage(
      bvid: item.bvid,
      cid: item.ugc!.firstCid!,
      cover: item.cover,
      title: item.title,
      heroTag: heroTag,
      extraArguments: isPlayAll.value
          ? {
              'sourceType': SourceType.fav,
              'mediaId': folder.id,
              'oid': item.id,
              'favTitle': folder.title,
              'count': folder.mediaCount,
              'desc': !pageDesc,
              if (index != null) 'isContinuePlaying': index != 0,
              'isOwner': isOwner,
            }
          : null,
    );
  }
}
