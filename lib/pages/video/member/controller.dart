import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/http/member.dart';
import 'package:PiliMax/models/common/member/archive_order_type_app.dart';
import 'package:PiliMax/models/member/info.dart';
import 'package:PiliMax/models_new/space/space_archive/data.dart';
import 'package:PiliMax/models_new/space/space_archive/item.dart';
import 'package:PiliMax/pages/common/common_list_controller.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts.dart';
import 'package:PiliMax/utils/extension/scroll_controller_ext.dart';
import 'package:get/get.dart';

class HorizontalMemberPageController
    extends CommonListController<SpaceArchiveData, SpaceArchiveItem> {
  HorizontalMemberPageController({
    required this.mid,
    required this.currAid,
  });

  int mid;
  int _authorGeneration = 0;
  int _archiveGeneration = 0;

  void bindVideo({required int author, required String aid}) {
    final changedAuthor = mid != author;
    if (!changedAuthor && currAid == aid) return;
    currAid = aid;
    if (changedAuthor) {
      mid = author;
      _authorGeneration++;
      userStat.clear();
      userState.value = LoadingState<MemberInfoModel>.loading();
      getUserInfo();
    }
    onReload();
  }

  bool _isCurrentAuthor(int generation) =>
      !isClosed && _authorGeneration == generation;

  Future<LoadingState<MemberInfoModel>> fetchProfile(int author) =>
      MemberHttp.memberInfo(mid: author);

  final Rx<LoadingState<MemberInfoModel>> userState =
      LoadingState<MemberInfoModel>.loading().obs;
  final RxMap userStat = {}.obs;

  @override
  void onInit() {
    super.onInit();
    getUserInfo();
    queryData();
  }

  Future<void> getUserInfo() async {
    final generation = _authorGeneration;
    final res = await fetchProfile(mid);
    if (!_isCurrentAuthor(generation)) return;
    userState.value = res;
    if (res.isSuccess) {
      getMemberStat();
      getMemberView();
    }
  }

  Future<void> getMemberStat() async {
    final generation = _authorGeneration;
    final res = await MemberHttp.memberStat(mid: mid);
    if (!_isCurrentAuthor(generation)) return;
    if (res case Success(:final response)) {
      userStat.addAll(response);
    }
  }

  Future<void> getMemberView() async {
    if (!Accounts.main.isLogin) {
      return;
    }
    final generation = _authorGeneration;
    final res = await MemberHttp.memberView(mid: mid);
    if (!_isCurrentAuthor(generation)) return;
    if (res case Success(:final response)) {
      userStat.addAll(response);
    }
  }

  // A new author or cursor can replace an in-flight request. Neither its
  // results nor its finally block may affect the replacement request.
  @override
  Future<void> queryData([bool isRefresh = true]) async {
    if (isLoading || isClosed || (!isRefresh && !hasNext)) return;
    final generation = _archiveGeneration;
    isLoading = true;
    try {
      final result = await customGetData();
      if (isClosed || generation != _archiveGeneration) return;
      if (result case Success<SpaceArchiveData>()) {
        customHandleResponse(isRefresh, result);
      } else if (result is Error && isRefresh) {
        loadingState.value = result;
      }
    } finally {
      if (generation == _archiveGeneration) {
        isLoadPrevious = false;
        isLoading = false;
      }
    }
  }

  @override
  bool customHandleResponse(
    bool isRefresh,
    Success<SpaceArchiveData> response,
  ) {
    SpaceArchiveData data = response.response;
    count = data.count;
    if (page == 1 || isLoadPrevious) hasPrev = data.hasPrev ?? false;
    if (page == 1 || !isLoadPrevious) hasNext = data.hasNext ?? false;
    if (isLoadPrevious) {
      if (loadingState.value case Success(:final response)) {
        (data.item ??= <SpaceArchiveItem>[]).addAll(response!);
      }
    } else if (!isRefresh) {
      if (loadingState.value case Success(:final response)) {
        (data.item ??= <SpaceArchiveItem>[]).insertAll(0, response!);
      }
    }
    firstAid = data.item?.firstOrNull?.param;
    lastAid = data.item?.lastOrNull?.param;
    loadingState.value = Success(data.item);
    isLoadPrevious = false;
    page++;
    return true;
  }

  String? currAid;
  String? firstAid;
  String? lastAid;
  ArchiveOrderTypeApp order = .pubdate;
  int? count;
  bool isLoadPrevious = false;
  bool hasPrev = true;
  bool hasNext = true;

  @override
  Future<LoadingState<SpaceArchiveData>> customGetData() =>
      MemberHttp.spaceArchive(
        type: .video,
        mid: mid,
        aid: page == 1
            ? currAid
            : isLoadPrevious
            ? firstAid
            : lastAid,
        order: order,
        sort: page != 1 && isLoadPrevious ? .asc : null,
        pn: null,
        next: null,
        seasonId: null,
        seriesId: null,
        includeCursor: page == 1 ? true : null,
      );

  @override
  Future<void> onRefresh() {
    if (!hasPrev || isLoading) return Future.value();
    isLoadPrevious = true;
    return queryData();
  }

  @override
  Future<void> onReload() {
    _archiveGeneration++;
    isLoading = false;
    isLoadPrevious = false;
    count = null;
    firstAid = null;
    lastAid = null;
    hasNext = true;
    hasPrev = true;
    isEnd = false;
    page = 1;
    if (scrollController.hasClients) scrollController.jumpToTop();
    loadingState.value = LoadingState<List<SpaceArchiveItem>?>.loading();
    return queryData();
  }

  void queryBySort() {
    if (isLoading) return;
    order = order == .pubdate ? .click : .pubdate;
    onReload();
  }
}
