import 'dart:async';
import 'dart:convert';

import 'package:PiliMax/common/constants.dart';
import 'package:PiliMax/http/api.dart';
import 'package:PiliMax/http/browser_ua.dart';
import 'package:PiliMax/pilimax/forks/http/init.dart';
import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/models/common/account_type.dart';
import 'package:PiliMax/models/common/live/live_contribution_rank_type.dart';
import 'package:PiliMax/models/common/live/live_search_type.dart';
import 'package:PiliMax/models_new/live/live_area_list/area_item.dart';
import 'package:PiliMax/models_new/live/live_area_list/area_list.dart';
import 'package:PiliMax/models_new/live/live_contribution_rank/data.dart';
import 'package:PiliMax/models_new/live/live_danmaku/danmaku_msg.dart';
import 'package:PiliMax/models_new/live/live_dm_block/data.dart';
import 'package:PiliMax/models_new/live/live_dm_block/shield_info.dart';
import 'package:PiliMax/models_new/live/live_dm_block/shield_user_list.dart';
import 'package:PiliMax/models_new/live/live_dm_info/data.dart';
import 'package:PiliMax/models_new/live/live_emote/data.dart';
import 'package:PiliMax/models_new/live/live_emote/datum.dart';
import 'package:PiliMax/models_new/live/live_fans_medal/data.dart';
import 'package:PiliMax/models_new/live/live_fans_medal/config.dart';
import 'package:PiliMax/models_new/live/live_fans_medal/user_medal.dart';
import 'package:PiliMax/models_new/live/live_feed_index/data.dart';
import 'package:PiliMax/models_new/live/live_follow/data.dart';
import 'package:PiliMax/models_new/live/live_medal_wall/data.dart';
import 'package:PiliMax/models_new/live/live_room_info_h5/data.dart';
import 'package:PiliMax/models_new/live/live_room_play_info/data.dart';
import 'package:PiliMax/models_new/live/live_search/data.dart';
import 'package:PiliMax/models_new/live/live_second_list/data.dart';
import 'package:PiliMax/models_new/live/live_superchat/data.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts/account.dart';
import 'package:PiliMax/utils/app_sign.dart';
import 'package:PiliMax/utils/id_utils.dart';
import 'package:PiliMax/utils/utils.dart';
import 'package:PiliMax/pilimax/forks/utils/wbi_sign.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:hashlib/hashlib.dart' show sha3_384, sha3_512, blake2b512;

abstract final class LiveHttp {
  static Account get recommend => Accounts.get(AccountType.recommend);

  static Future<LoadingState<void>> sendLiveMsg({
    required Object roomId,
    required Object msg,
    Object? dmType,
    Object? emoticonOptions,
    int replyMid = 0,
    String replayDmid = '',
  }) async {
    String csrf = Accounts.main.csrf;
    final res = await Request().post(
      Api.sendLiveMsg,
      queryParameters: await WbiSign.makSign({'web_location': 444.8}),
      data: FormData.fromMap({
        'bubble': 0,
        'msg': msg,
        'color': 16777215,
        'mode': 1,
        'dm_type': ?dmType,
        if (emoticonOptions != null)
          'emoticonOptions': emoticonOptions
        else ...{
          'room_type': 0,
          'jumpfrom': 0,
          'reply_mid': replyMid,
          'reply_attr': 0,
          'replay_dmid': replayDmid,
          'statistics': '{"appId":100,"platform":5}',
          'reply_type': 0,
          'reply_uname': '',
        },
        'fontsize': 25,
        'rnd': DateTime.now().millisecondsSinceEpoch ~/ 1000,
        'roomid': roomId,
        'csrf': csrf,
        'csrf_token': csrf,
      }),
    );
    if (res.data['code'] == 0) {
      return const Success(null);
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<RoomPlayInfoData>> liveRoomInfo({
    required Object roomId,
    int? qn,
    bool onlyAudio = false,
  }) async {
    final res = await Request().get(
      Api.liveRoomInfo,
      queryParameters: await WbiSign.makSign({
        'room_id': roomId,
        'protocol': '0,1',
        'format': '0,1,2',
        'codec': '0,1,2',
        'qn': ?qn,
        'platform': 'web',
        'ptype': 8,
        'dolby': 5,
        'panorama': 1,
        if (onlyAudio) 'only_audio': 1,
        'web_location': 444.8,
      }),
    );
    if (res.data['code'] == 0) {
      try {
        return Success(RoomPlayInfoData.fromJson(res.data['data']));
      } catch (e) {
        return Error(e.toString());
      }
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<RoomInfoH5Data>> liveRoomInfoH5({
    required Object roomId,
  }) async {
    final res = await Request().get(
      Api.liveRoomInfoH5,
      queryParameters: {'room_id': roomId},
    );
    if (res.data['code'] == 0) {
      return Success(RoomInfoH5Data.fromJson(res.data['data']));
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<List<DanmakuMsg>?>> liveRoomDmPrefetch({
    required Object roomId,
  }) async {
    final res = await Request().get(
      Api.liveRoomDmPrefetch,
      queryParameters: {'roomid': roomId},
      options: Options(
        headers: {
          'referer': 'https://live.bilibili.com/$roomId',
          'user-agent': BrowserUa.pc,
        },
      ),
    );
    if (res.data['code'] == 0) {
      try {
        return Success(
          (res.data['data']?['room'] as List?)
              ?.map((e) => DanmakuMsg.fromPrefetch(e))
              .toList(),
        );
      } catch (e) {
        return Error(e.toString());
      }
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<LiveDmInfoData>> liveRoomGetDanmakuToken({
    required Object roomId,
  }) async {
    final res = await Request().get(
      Api.liveRoomDmToken,
      queryParameters: await WbiSign.makSign({
        'id': roomId,
        'web_location': 444.8,
      }),
    );
    if (res.data['code'] == 0) {
      try {
        return Success(LiveDmInfoData.fromJson(res.data['data']));
      } catch (e) {
        return Error(e.toString());
      }
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<List<LiveEmoteDatum>?>> getLiveEmoticons({
    required int roomId,
  }) async {
    final res = await Request().get(
      Api.getLiveEmoticons,
      queryParameters: {
        'platform': 'pc',
        'room_id': roomId,
      },
    );
    if (res.data['code'] == 0) {
      return Success(LiveEmoteData.fromJson(res.data['data']).data);
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<LiveIndexData>> liveFeedIndex({
    required int pn,
    bool moduleSelect = false,
  }) async {
    final params = {
      'access_key': ?recommend.accessKey,
      'channel': 'master',
      'actionKey': 'appkey',
      'build': 8430300,
      'version': '8.43.0',
      'c_locale': 'zh_CN',
      'device': 'android',
      'device_name': 'android',
      'device_type': 0,
      'fnval': 912,
      'disable_rcmd': 0,
      'https_url_req': 1,
      if (moduleSelect) 'module_select': 1,
      'mobi_app': 'android',
      'network': 'wifi',
      'page': pn,
      'platform': 'android',
      if (recommend.isLogin) 'relation_page': 1,
      's_locale': 'zh_CN',
      'scale': 2,
      'statistics': Constants.statisticsApp,
    };
    AppSign.appSign(params);
    final res = await Request().get(
      Api.liveFeedIndex,
      queryParameters: params,
      options: Options(
        headers: {
          'buvid': recommend.buvid,
          'fp_local': '1111111111111111111111111111111111111111111111111111111111111111',
          'fp_remote': '1111111111111111111111111111111111111111111111111111111111111111',
          'session_id': '11111111',
          'env': 'prod',
          'app-key': 'android',
          'User-Agent': Constants.userAgentApp,
          'x-bili-trace-id': IdUtils.genTraceId(),
          'x-bili-aurora-eid': '',
          'x-bili-aurora-zone': '',
          'bili-http-engine': 'cronet',
        },
      ),
    );
    if (res.data['code'] == 0) {
      return Success(LiveIndexData.fromJson(res.data['data']));
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<LiveFollowData>> liveFollow(int page) async {
    final res = await Request().get(
      Api.liveFollow,
      queryParameters: {
        'page': page,
        'page_size': 9,
        'ignoreRecord': 1,
        'hit_ab': true,
      },
    );
    if (res.data['code'] == 0) {
      return Success(LiveFollowData.fromJson(res.data['data']));
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<LiveSecondData>> liveSecondList({
    required int pn,
    required Object? areaId,
    required Object? parentAreaId,
    String? sortType,
  }) async {
    final params = {
      'access_key': ?recommend.accessKey,
      'actionKey': 'appkey',
      'channel': 'master',
      'area_id': ?areaId,
      'parent_area_id': ?parentAreaId,
      'build': 8430300,
      'version': '8.43.0',
      'c_locale': 'zh_CN',
      'device': 'android',
      'device_name': 'android',
      'device_type': 0,
      'fnval': 912,
      'disable_rcmd': 0,
      'https_url_req': 1,
      'mobi_app': 'android',
      'module_select': 0,
      'network': 'wifi',
      'page': pn,
      'page_size': 20,
      'platform': 'android',
      'qn': 0,
      'sort_type': ?sortType,
      'tag_version': 1,
      's_locale': 'zh_CN',
      'scale': 2,
      'statistics': Constants.statisticsApp,
    };
    AppSign.appSign(params);
    final res = await Request().get(
      Api.liveSecondList,
      queryParameters: params,
      options: Options(
        headers: {
          'buvid': recommend.buvid,
          'fp_local': '1111111111111111111111111111111111111111111111111111111111111111',
          'fp_remote': '1111111111111111111111111111111111111111111111111111111111111111',
          'session_id': '11111111',
          'env': 'prod',
          'app-key': 'android',
          'User-Agent': Constants.userAgentApp,
          'x-bili-trace-id': IdUtils.genTraceId(),
          'x-bili-aurora-eid': '',
          'x-bili-aurora-zone': '',
          'bili-http-engine': 'cronet',
        },
      ),
    );
    if (res.data['code'] == 0) {
      return Success(LiveSecondData.fromJson(res.data['data']));
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<List<AreaList>?>> liveAreaList() async {
    final params = {
      'access_key': ?recommend.accessKey,
      'actionKey': 'appkey',
      'build': 8430300,
      'channel': 'master',
      'version': '8.43.0',
      'c_locale': 'zh_CN',
      'device': 'android',
      'disable_rcmd': 0,
      'mobi_app': 'android',
      'platform': 'android',
      's_locale': 'zh_CN',
      'statistics': Constants.statisticsApp,
    };
    AppSign.appSign(params);
    final res = await Request().get(
      Api.liveAreaList,
      queryParameters: params,
    );
    if (res.data['code'] == 0) {
      return Success(
        (res.data['data']?['list'] as List?)
            ?.map((e) => AreaList.fromJson(e))
            .toList(),
      );
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<List<AreaItem>>> getLiveFavTag() async {
    final params = {
      'access_key': ?Accounts.main.accessKey,
      'actionKey': 'appkey',
      'build': 8430300,
      'channel': 'master',
      'version': '8.43.0',
      'c_locale': 'zh_CN',
      'device': 'android',
      'disable_rcmd': 0,
      'mobi_app': 'android',
      'platform': 'android',
      's_locale': 'zh_CN',
      'statistics': Constants.statisticsApp,
    };
    AppSign.appSign(params);
    final res = await Request().get(
      Api.getLiveFavTag,
      queryParameters: params,
    );

    if (res.data['code'] == 0) {
      return Success(
        (res.data['data']?['tags'] as List?)
                ?.map((e) => AreaItem.fromJson(e))
                .toList() ??
            <AreaItem>[],
      );
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<void>> setLiveFavTag({
    required String ids,
  }) async {
    final data = {
      'tags': ids,
      'access_key': Accounts.main.accessKey,
      'actionKey': 'appkey',
      'build': 8430300,
      'channel': 'master',
      'version': '8.43.0',
      'c_locale': 'zh_CN',
      'device': 'android',
      'disable_rcmd': 0,
      'mobi_app': 'android',
      'platform': 'android',
      's_locale': 'zh_CN',
      'statistics': Constants.statisticsApp,
    };
    AppSign.appSign(data);
    final res = await Request().post(
      Api.setLiveFavTag,
      data: data,
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );

    if (res.data['code'] == 0) {
      return const Success(null);
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<List<AreaItem>?>> liveRoomAreaList({
    required Object parentid,
  }) async {
    final params = {
      'access_key': ?recommend.accessKey,
      'actionKey': 'appkey',
      'build': 8430300,
      'channel': 'master',
      'version': '8.43.0',
      'c_locale': 'zh_CN',
      'device': 'android',
      'disable_rcmd': 0,
      'need_entrance': 1,
      'parent_id': parentid,
      'source_id': 2,
      'mobi_app': 'android',
      'platform': 'android',
      's_locale': 'zh_CN',
      'statistics': Constants.statisticsApp,
    };
    AppSign.appSign(params);
    final res = await Request().get(
      Api.liveRoomAreaList,
      queryParameters: params,
    );
    if (res.data['code'] == 0) {
      return Success(
        (res.data['data'] as List?)?.map((e) => AreaItem.fromJson(e)).toList(),
      );
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<LiveSearchData>> liveSearch({
    required int page,
    required String keyword,
    required LiveSearchType type,
  }) async {
    final params = {
      'access_key': ?recommend.accessKey,
      'actionKey': 'appkey',
      'build': 8430300,
      'channel': 'master',
      'version': '8.43.0',
      'c_locale': 'zh_CN',
      'device': 'android',
      'page': page,
      'pagesize': 30,
      'keyword': keyword,
      'disable_rcmd': 0,
      'mobi_app': 'android',
      'platform': 'android',
      's_locale': 'zh_CN',
      'statistics': Constants.statisticsApp,
      'type': type.name,
    };
    AppSign.appSign(params);
    // 绕过 Dio 的 queryParameters 编码（会把空格变成 +）
    // 复用 AppSign.makeQuery 保证排序、编码与签名计算完全一致（空格→%20）
    final res = await Request().get(
      '${Api.liveSearch}?${AppSign.makeQuery(params)}',
    );
    if (res.data['code'] == 0) {
      return Success(LiveSearchData.fromJson(res.data['data']));
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<ShieldInfo?>> getLiveInfoByUser(
    Object roomId,
  ) async {
    final res = await Request().get(
      Api.getLiveInfoByUser,
      queryParameters: await WbiSign.makSign({
        'room_id': roomId,
        'from': 0,
        'not_mock_enter_effect': 1,
        'web_location': 444.8,
      }),
    );
    if (res.data['code'] == 0) {
      return Success(LiveDmBlockData.fromJson(res.data['data']).shieldInfo);
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<void>> liveSetSilent({
    required String type,
    required int level,
  }) async {
    final csrf = Accounts.main.csrf;
    final res = await Request().post(
      Api.liveSetSilent,
      data: {
        'type': type,
        'level': level,
        'csrf': csrf,
        'csrf_token': csrf,
      },
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );
    if (res.data['code'] == 0) {
      return const Success(null);
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<void>> addShieldKeyword({
    required String keyword,
  }) async {
    final csrf = Accounts.main.csrf;
    final res = await Request().post(
      Api.addShieldKeyword,
      data: {
        'keyword': keyword,
        'csrf': csrf,
        'csrf_token': csrf,
      },
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );
    if (res.data['code'] == 0) {
      return const Success(null);
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<void>> delShieldKeyword({
    required String keyword,
  }) async {
    final csrf = Accounts.main.csrf;
    final res = await Request().post(
      Api.delShieldKeyword,
      data: {
        'keyword': keyword,
        'csrf': csrf,
        'csrf_token': csrf,
      },
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );
    if (res.data['code'] == 0) {
      return const Success(null);
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<ShieldUserList>> liveShieldUser({
    required Object uid,
    required Object roomid,
    required int type,
  }) async {
    final csrf = Accounts.main.csrf;
    final res = await Request().post(
      Api.liveShieldUser,
      data: {
        'uid': uid,
        'roomid': roomid,
        'type': type,
        'csrf': csrf,
        'csrf_token': csrf,
      },
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );
    if (res.data['code'] == 0) {
      return Success(ShieldUserList.fromJson(res.data['data']));
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<void>> liveLikeReport({
    required int clickTime,
    required Object roomId,
    required Object uid,
    Object? anchorId,
  }) async {
    final res = await Request().post(
      Api.liveLikeReport,
      data: await WbiSign.makSign({
        'click_time': clickTime,
        'room_id': roomId,
        'uid': uid,
        'anchor_id': ?anchorId,
        'web_location': 444.8,
        'csrf': Accounts.heartbeat.csrf,
      }),
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );
    if (res.data['code'] == 0) {
      return const Success(null);
    } else {
      return Error(res.data['message']);
    }
  }

  @pragma('vm:notify-debugger-on-exception')
  static Future<LoadingState<SuperChatData>> superChatMsg(
    Object roomId,
  ) async {
    final res = await Request().get(
      Api.superChatMsg,
      queryParameters: {
        'room_id': roomId,
      },
    );
    if (res.data['code'] == 0) {
      try {
        return Success(SuperChatData.fromJson(res.data['data']));
      } catch (e, s) {
        return Error('$e\n\n$s');
      }
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<void>> liveDmReport({
    required int roomId,
    required Object mid,
    required String msg,
    required String reason,
    required int reasonId,
    required int dmType,
    required Object idStr,
    required Object ts,
    required Object sign,
  }) async {
    final csrf = Accounts.main.csrf;
    final data = {
      'id': 0,
      'roomid': roomId,
      'tuid': mid,
      'msg': msg,
      'reason': reason,
      'ts': ts,
      'sign': sign,
      'reason_id': reasonId,
      'token': '',
      'dm_type': dmType,
      'id_str': idStr,
      'csrf_token': csrf,
      'csrf': csrf,
      'visit_id': '',
    };
    final res = await Request().post(
      Api.liveDmReport,
      data: data,
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );
    if (res.data['code'] == 0) {
      return const Success(null);
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<LiveContributionRankData>> liveContributionRank({
    required Object ruid,
    required Object roomId,
    required int page,
    required LiveContributionRankType type,
  }) async {
    final res = await Request().get(
      Api.liveContributionRank,
      queryParameters: await WbiSign.makSign({
        'ruid': ruid,
        'room_id': roomId,
        'page': page,
        'page_size': 100,
        'type': type.name,
        'switch': type.sw1tch,
        'platform': 'web',
        'web_location': 444.8,
      }),
    );
    if (res.data['code'] == 0) {
      try {
        return Success(LiveContributionRankData.fromJson(res.data['data']));
      } catch (e, s) {
        return Error('$e\n\n$s');
      }
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<void>> superChatReport({
    required int id,
    required Object roomId,
    required Object uid,
    required String msg,
    required String reason,
    required int ts,
    required String token,
  }) async {
    final csrf = Accounts.main.csrf;
    final res = await Request().post(
      Api.superChatReport,
      data: {
        'id': id,
        'roomid': roomId,
        'uid': uid,
        'msg': msg,
        'reason': reason,
        'ts': ts,
        'sign': '',
        'reason_id': reason,
        'token': token,
        'id_str': id.toString(),
        'csrf_token': csrf,
        'csrf': csrf,
        'visit_id': '',
      },
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );
    if (res.data['code'] == 0) {
      return const Success(null);
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<MedalWallData>> liveMedalWall({
    required Object mid,
  }) async {
    final res = await Request().get(
      Api.liveMedalWall,
      queryParameters: {'target_id': mid},
    );
    if (res.data['code'] == 0) {
      return Success(MedalWallData.fromJson(res.data['data']));
    } else {
      return Error(res.data['message']);
    }
  }

  // 直播心跳 - 使用 Constants 中的 appKey/appSec

  static String _generateUuidV4() {
    return '${_hex(8)}-${_hex(4)}-4${_hex(3)}-'
        '${_hexVariant()}${_hex(3)}-${_hex(12)}';
  }

  static String _hex(int length) {
    return List.generate(
      length,
      (_) => Utils.secureRandom.nextInt(16).toRadixString(16),
    ).join();
  }

  static String _hexVariant() {
    return (8 + Utils.secureRandom.nextInt(4)).toRadixString(16);
  }

  static String _randomString(int length) {
    const chars =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    return List.generate(
      length,
      (_) => chars[Utils.secureRandom.nextInt(chars.length)],
    ).join();
  }

  static String _clientSign(Map<String, dynamic> data) {
    var d = jsonEncode(data);
    // SHA-512 -> SHA3-512 -> SHA-384 -> SHA3-384 -> BLAKE2b-512
    d = sha512.convert(utf8.encode(d)).toString();
    d = sha3_512.hex(utf8.encode(d));
    d = sha384.convert(utf8.encode(d)).toString();
    d = sha3_384.hex(utf8.encode(d));
    d = blake2b512.hex(utf8.encode(d));
    return d;
  }

  static Future<LoadingState<void>> _mobileHeartBeat({
    required Account account,
    required int roomId,
    required int upId,
    required String uuid,
    required String clickId,
    required int sequence,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;

    final data = <String, dynamic>{
      'platform': 'android',
      'uuid': uuid,
      'buvid': _randomString(37).toUpperCase(),
      'seq_id': '$sequence',
      'room_id': '$roomId',
      'parent_id': '6',
      'area_id': '283',
      'timestamp': '${now - 60}',
      'secret_key': 'axoaadsffcazxksectbbb',
      'watch_time': '60',
      'up_id': '$upId',
      'up_level': '40',
      'jump_from': '30000',
      'gu_id': _randomString(43).toLowerCase(),
      'play_type': '0',
      'play_url': '',
      's_time': '0',
      'data_behavior_id': '',
      'data_source_id': '',
      'up_session': 'l:one:live:record:$roomId:${now - 88888}',
      'visit_id': _randomString(32).toLowerCase(),
      'watch_status': '',
      'click_id': clickId,
      'session_id': '',
      'player_type': '0',
      'client_ts': '$now',
    };

    // client_sign: 固定哈希链
    final cs = _clientSign(Map<String, dynamic>.from(data));
    data['client_sign'] = cs;

    // AppSign
    final accessKey = account.accessKey;
    if (accessKey != null) {
      data['access_key'] = accessKey;
    }
    data['actionKey'] = 'appkey';
    AppSign.appSign(data);

    try {
      final res = await Request().post(
        Api.mobileHeartBeat,
        data: data,
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          extra: {'account': account},
          headers: {'user-agent': Constants.userAgent},
        ),
      );
      if (res.data?['code'] == 0) {
        return const Success(null);
      }
      return Error(res.data?['message'] ?? 'heartbeat failed');
    } catch (e) {
      return Error(e.toString());
    }
  }

  static Future<LoadingState<void>> liveFeedback(
    Object roomId,
    Object id,
    String type, {
    int page = 1,
  }) async {
    final params = {
      'access_key': ?recommend.accessKey,
      'actionKey': 'appkey',
      'build': 8430300,
      'channel': 'master',
      'c_locale': 'zh_CN',
      'device': 'android',
      'disable_rcmd': 0,
      'mobi_app': 'android',
      'platform': 'android',
      's_locale': 'zh_CN',
      'statistics': Constants.statisticsApp,
      'version': '8.43.0',
      'id': id,
      'id_type': type,
      'room_id': roomId,
      'type': 'dislike',
      'page': page,
    };
    AppSign.appSign(params);
    final res = await Request().get(
      Api.liveFeedback,
      queryParameters: params,
    );
    if (res.data['code'] == 0) {
      return const Success(null);
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<FansMedalPanelData>> fansMedalPanel({
    Object? roomId,
    Object? targetId,
    int page = 1,
    Account? account,
  }) async {
    account ??= Accounts.main;
    final params = <String, dynamic>{
      'access_key': ?account.accessKey,
      'actionKey': 'appkey',
      'platform': 'android',
      'statistics': Constants.statisticsApp,
      'room_id': ?roomId,
      'target_id': ?targetId,
      'page': page,
      'page_size': 50,
    };
    AppSign.appSign(params);
    final res = await Request().get(
      Api.liveFansMedalPanel,
      queryParameters: params,
      options: Options(extra: {'account': account}),
    );
    final body = _jsonMap(res.data);
    if (_responseCode(body?['code']) != 0) {
      return Error(body?['message']?.toString() ?? '获取粉丝勋章失败');
    }
    final data = _jsonMap(body?['data']);
    if (data == null) return const Error('粉丝勋章数据格式错误');
    try {
      return Success(FansMedalPanelData.fromJson(data));
    } catch (error) {
      return Error('粉丝勋章数据解析失败: $error');
    }
  }

  static Future<LoadingState<void>> _fansMedalAction(
    String url, {
    required Object medalId,
    required Object targetId,
    Account? account,
  }) async {
    account ??= Accounts.main;
    final params = <String, dynamic>{
      'access_key': ?account.accessKey,
      'actionKey': 'appkey',
      'platform': 'android',
      'statistics': Constants.statisticsApp,
      'medal_id': medalId,
      'medal_type': 1,
      'source': 1,
      'target_id': targetId,
      'csrf_token': account.csrf,
      'csrf': account.csrf,
    };
    AppSign.appSign(params);
    final res = await Request().post(
      url,
      data: params,
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        extra: {'account': account},
      ),
    );
    final body = _jsonMap(res.data);
    if (_responseCode(body?['code']) == 0) return const Success(null);
    return Error(body?['message']?.toString() ?? '粉丝勋章操作失败');
  }

  static Future<LoadingState<void>> fansMedalWear({
    required Object medalId,
    required Object targetId,
    Account? account,
  }) => _fansMedalAction(
    Api.liveFansMedalWear,
    medalId: medalId,
    targetId: targetId,
    account: account,
  );

  static Future<LoadingState<void>> fansMedalTakeOff({
    required Object medalId,
    required Object targetId,
    Account? account,
  }) => _fansMedalAction(
    Api.liveFansMedalTakeOff,
    medalId: medalId,
    targetId: targetId,
    account: account,
  );

  static Future<LoadingState<UserMedalInfo>> userMedalInfo({
    required Object upId,
    Account? account,
  }) async {
    account ??= Accounts.main;
    final res = await Request().get(
      Api.liveUserMedalInfo,
      queryParameters: {'uid': account.mid, 'up_uid': upId},
      options: Options(extra: {'account': account}),
    );
    final body = _jsonMap(res.data);
    if (_responseCode(body?['code']) != 0) {
      return Error(body?['message']?.toString() ?? '获取当前粉丝牌失败');
    }
    final data = _jsonMap(body?['data']);
    return data == null
        ? const Error('当前粉丝牌数据格式错误')
        : Success(UserMedalInfo.fromJson(data));
  }

  static Future<LoadingState<FansMedalConfig>> fansMedalConfig({
    Account? account,
  }) async {
    account ??= Accounts.main;
    final res = await Request().get(
      Api.liveConfigPlugs,
      options: Options(extra: {'account': account}),
    );
    final body = _jsonMap(res.data);
    if (_responseCode(body?['code']) != 0) {
      return Error(body?['message']?.toString() ?? '获取展示设置失败');
    }
    final data = _jsonMap(body?['data']);
    return data == null
        ? const Error('展示设置数据格式错误')
        : Success(FansMedalConfig.fromJson(data));
  }

  static Future<LoadingState<void>> setFansMedalConfig({
    required String key,
    required bool enabled,
    Account? account,
  }) async {
    if (key != FansMedalConfig.closeSpaceMedalKey &&
        key != FansMedalConfig.onlyShowWearingKey) {
      return const Error('未知展示设置');
    }
    account ??= Accounts.main;
    final res = await Request().post(
      Api.liveEditPlugs,
      data: {
        'key': key,
        'status': enabled ? 1 : 0,
        'csrf': account.csrf,
        'csrf_token': account.csrf,
      },
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        extra: {'account': account},
      ),
    );
    final body = _jsonMap(res.data);
    return _responseCode(body?['code']) == 0
        ? const Success(null)
        : Error(body?['message']?.toString() ?? '保存展示设置失败');
  }

  static Future<LoadingState<String?>> liveMedalName(Object uid) async {
    final res = await Request().get(
      Api.liveMasterInfo,
      queryParameters: {'uid': uid},
    );
    final body = _jsonMap(res.data);
    if (_responseCode(body?['code']) != 0) {
      return Error(body?['message']?.toString() ?? '获取勋章名称失败');
    }
    final data = _jsonMap(body?['data']);
    return Success(data?['medal_name']?.toString());
  }

  static Map<String, dynamic>? _jsonMap(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is! Map) return null;
    return {
      for (final entry in value.entries) entry.key.toString(): entry.value,
    };
  }

  static int? _responseCode(Object? value) => switch (value) {
    int value => value,
    num value => value.toInt(),
    bool value => value ? 1 : 0,
    String value => int.tryParse(value),
    _ => null,
  };
}

/// A room owns its timer. Recheck the live source and the captured account
/// before every send, including while the page is detached in PiP.
class LiveHeartbeat {
  LiveHeartbeat({
    required this.isPlaying,
    this.send = LiveHttp._mobileHeartBeat,
  });

  final bool Function(int roomId, int upId, int source) isPlaying;
  final Future<LoadingState<void>> Function({
    required Account account,
    required int roomId,
    required int upId,
    required String uuid,
    required String clickId,
    required int sequence,
  })
  send;

  Timer? _timer;
  ({Account account, int mid, int room, int up, int source})? _target;

  void sync({required int roomId, required int? upId, required int? source}) {
    final account = Accounts.heartbeat;
    if (source == null ||
        roomId <= 0 ||
        upId == null ||
        upId <= 0 ||
        !account.isLogin ||
        account.mid <= 0 ||
        !isPlaying(roomId, upId, source)) {
      stop();
      return;
    }
    final target = (
      account: account,
      mid: account.mid,
      room: roomId,
      up: upId,
      source: source,
    );
    if (_target == target && identical(_target?.account, account)) return;
    stop();
    _target = target;
    final uuid = LiveHttp._generateUuidV4();
    final clickId = LiveHttp._generateUuidV4();
    var sequence = 0;
    void tick() {
      if (!identical(Accounts.heartbeat, account) ||
          !account.isLogin ||
          account.mid != target.mid ||
          !isPlaying(roomId, upId, source)) {
        stop();
        return;
      }
      unawaited(
        send(
          account: account,
          roomId: roomId,
          upId: upId,
          uuid: uuid,
          clickId: clickId,
          sequence: ++sequence,
        ),
      );
    }

    _timer = Timer.periodic(const Duration(minutes: 1), (_) => tick());
    tick();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _target = null;
  }
}
