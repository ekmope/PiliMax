import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/models/common/search/search_type.dart';
import 'package:PiliMax/models/search/result.dart';
import 'package:PiliMax/models/search/search_esports.dart';
import 'package:PiliMax/pages/search_panel/video/controller.dart';
import 'package:PiliMax/utils/recommend_filter.dart';

class SearchAllController extends SearchVideoController {
  SearchAllController({
    required super.keyword,
    required super.searchType,
    required super.tag,
  });

  List<SearchUser>? searchUser;
  List<SearchPgcItemModel>? searchMedia;
  List<SearchActivity>? searchActivity;
  SearchEsports? searchEsports;

  @override
  bool customHandleResponse(bool isRefresh, Success<SearchVideoData> response) {
    final res = response.response;
    if (isRefresh) {
      searchUser = res.searchUser
          ?.where(
            (user) =>
                !RecommendFilter.searchShouldRemove(user.mid, user.uname ?? ''),
          )
          .toList();
      searchMedia = res.searchMedia;
      searchActivity = res.searchActivity;
      searchEsports = res.searchEsports;
      _actualSearchType = SearchType.video;
    }
    return super.customHandleResponse(isRefresh, response);
  }

  SearchType _actualSearchType = SearchType.all;

  @override
  SearchType get searchType_ => _actualSearchType;

  void _computeActualSearchType() {
    if (order.isNotEmpty ||
        videoDurationType != .all ||
        videoZoneType != .all ||
        pubBegin != null ||
        pubEnd != null) {
      _actualSearchType = SearchType.video;
      return;
    }
    _actualSearchType = SearchType.all;
  }

  @override
  Future<void> onRefresh() {
    _computeActualSearchType();
    searchUser = null;
    searchMedia = null;
    searchActivity = null;
    searchEsports = null;
    return super.onRefresh();
  }
}
