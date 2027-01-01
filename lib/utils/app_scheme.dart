// ignore_for_file: constant_identifier_names

import 'dart:async' show Completer, StreamSubscription, unawaited;

import 'package:PiliMax/pages/article/view.dart';
import 'package:PiliMax/common/widgets/view_safe_area.dart';
import 'package:PiliMax/grpc/bilibili/app/listener/v1.pbenum.dart'
    show PlaylistSource;
import 'package:PiliMax/http/search.dart';
import 'package:PiliMax/models/common/fav_type.dart';
import 'package:PiliMax/models/common/video/source_type.dart';
import 'package:PiliMax/pages/audio/view.dart';
import 'package:PiliMax/pages/dynamics/widgets/vote.dart';
import 'package:PiliMax/pages/fan/view.dart';
import 'package:PiliMax/pages/follow/view.dart';
import 'package:PiliMax/pages/follow_type/followed/view.dart';
import 'package:PiliMax/pages/live/view.dart';
import 'package:PiliMax/pages/rank/view.dart';
import 'package:PiliMax/pages/subscription_detail/view.dart';
import 'package:PiliMax/pages/video/reply_reply/view.dart';
import 'package:PiliMax/pilimax/utils/external_uri_parser.dart';
import 'package:PiliMax/utils/bili_utils.dart';
import 'package:PiliMax/utils/id_utils.dart';
import 'package:PiliMax/utils/page_utils.dart';
import 'package:PiliMax/utils/reply_scheme_helper.dart';
import 'package:PiliMax/utils/request_utils.dart';
import 'package:PiliMax/utils/url_utils.dart';
import 'package:PiliMax/utils/utils.dart';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

abstract final class PiliScheme {
  static late AppLinks appLinks;
  static StreamSubscription? listener;
  static final uriDigitRegExp = RegExp(r'/(\d+)');
  static final _prefixRegex = RegExp(r'^\S+://');

  static void init() {
    // Register our protocol only on Windows platform
    // registerProtocolHandler('bilibili');
    appLinks = AppLinks();

    listener?.cancel();
    listener = appLinks.uriLinkStream.listen(
      (uri) => unawaited(_handleAppLink(uri)),
      onError: (Object error, StackTrace stackTrace) {
        _reportRouteError(error, stackTrace, 'PiliScheme.appLinks');
      },
    );
  }

  static Future<void> _handleAppLink(Uri uri) async {
    try {
      await routePush(uri);
    } catch (error, stackTrace) {
      _reportRouteError(error, stackTrace, 'PiliScheme.handleAppLink');
    }
  }

  static void _reportRouteError(
    Object error,
    StackTrace stackTrace,
    String operation,
  ) {
    try {
      Utils.reportError(error, stackTrace, operation);
    } catch (_) {
      // Error reporting must not make a rejected external route throw.
    }
  }

  static int? _videoProgress(Map<String, String> queryParameters) {
    if (queryParameters['start_progress'] case final p?) {
      return ExternalUriParser.nonNegativeInt(p);
    } else if (queryParameters['dm_progress'] case final p?) {
      final progress = ExternalUriParser.nonNegativeInt(p);
      if (progress == null) return null;
      return progress > 3000 ? progress - 3000 : 0;
    } else if (queryParameters['t'] case final t0?) {
      return ExternalUriParser.nonNegativeSecondsToMilliseconds(t0);
    }
    return null;
  }

  static Uri? _parseReplyEnterUri(String? value) {
    if (value == null || value.isEmpty) return null;
    final uri = Uri.tryParse(value);
    if (uri == null || uri.userInfo.isNotEmpty) return null;

    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'bilibili') {
      return uri.host.isEmpty ? null : uri;
    }
    if (!ExternalUriParser.isWebUri(uri)) return null;
    final host = uri.host;
    return ExternalUriParser.biliRouteHost(host) != null ||
            ExternalUriParser.isShortHost(host)
        ? uri
        : null;
  }

  static Future<bool> routePushFromUrl(
    String url, {
    bool selfHandle = false,
    bool off = false,
    Map? parameters,
    int? businessId,
    int? oid,
  }) async {
    Uri? uri;
    try {
      if (url.startsWith('//')) {
        url = 'https:$url';
      } else if (!_prefixRegex.hasMatch(url)) {
        url = 'https://$url';
      }
      uri = Uri.tryParse(url);
    } on FormatException {
      return false;
    }
    if (uri == null || uri.scheme.isEmpty) {
      return false;
    }
    if (uri.scheme == 'http' || uri.scheme == 'https') {
      try {
        if (!ExternalUriParser.isWebUri(uri)) {
          return false;
        }
      } on FormatException {
        return false;
      }
    }

    try {
      return await routePush(
        uri,
        selfHandle: selfHandle,
        off: off,
        parameters: parameters,
        businessId: businessId,
        oid: oid,
      );
    } on FormatException catch (_) {
      return false;
    } on ArgumentError catch (_) {
      return false;
    } catch (error, stackTrace) {
      _reportRouteError(error, stackTrace, 'PiliScheme.routePushFromUrl');
      return false;
    }
  }

  /// Opens a resolved clipboard video only after its route has been installed.
  static Future<bool> openClipboardVideo(
    String url, {
    required bool off,
    required bool Function() canNavigate,
  }) async {
    late final Uri uri;
    late final String normalizedHost;
    try {
      if (url.startsWith('//')) {
        url = 'https:$url';
      } else if (!_prefixRegex.hasMatch(url)) {
        url = 'https://$url';
      }
      uri = Uri.parse(url);
      normalizedHost = uri.host.toLowerCase();
      if (!validCommentIds(uri)) return false;
    } catch (_) {
      return false;
    }

    if ((uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.userInfo.isNotEmpty ||
        (normalizedHost != 'bilibili.com' &&
            normalizedHost != 'www.bilibili.com' &&
            normalizedHost != 'm.bilibili.com')) {
      return false;
    }
    final pathSegments = uri.pathSegments
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
    if (pathSegments.length != 2 ||
        pathSegments.first.toLowerCase() != 'video') {
      return false;
    }
    final ids = IdUtils.matchAvorBv(input: uri.path);
    if (ids.av == null && ids.bv == null) {
      return false;
    }

    try {
      final (rootRpId, secondRpId) = parseCommentId(uri.queryParameters);
      final result = await SearchHttp.ab2cWithDimension(
        aid: ids.av,
        bvid: ids.bv,
        part: ExternalUriParser.positiveInt(uri.queryParameters['p']),
      );
      final cid = result?.cid;
      if (cid == null || !canNavigate()) {
        return false;
      }

      final installed = Completer<bool>();
      final navigation = PageUtils.toVideoPage(
        aid: ids.av,
        bvid: ids.bv,
        cid: cid,
        progress: _videoProgress(uri.queryParameters),
        off: off,
        dimension: result!.dimension,
        title: result.title,
        rpid: rootRpId,
        rootRpId: rootRpId,
        secondRpId: secondRpId,
        canInstallRoute: canNavigate,
        onNavigationResult: (success) {
          if (!installed.isCompleted) {
            installed.complete(success);
          }
        },
      );
      if (navigation == null) {
        return false;
      }
      unawaited(
        navigation.then<void>(
          (_) {},
          onError: (Object error, StackTrace stackTrace) {
            if (!installed.isCompleted) {
              installed.complete(false);
            }
          },
        ),
      );
      return await installed.future;
    } catch (_) {
      return false;
    }
  }

  /// 路由跳转
  static Future<bool> routePush(
    Uri uri, {
    bool selfHandle = false,
    bool off = false,
    Map? parameters,
    int? businessId,
    int? oid,
  }) async {
    // if (kDebugMode) debugPrint('onAppLink: $uri');

    final String scheme = uri.scheme;
    final String host = uri.host;
    final String path = uri.path;

    switch (scheme) {
      case 'bilibili':
        if (!validCommentIds(uri)) return false;
        switch (host) {
          case 'root' || 'home':
            Get.key.currentState!.popUntil(
              (Route<dynamic> route) => route.isFirst,
            );
            return true;
          case 'pgc':
            // bilibili://pgc/season/ep/123456?h5_awaken_params=random
            String? id = uriDigitRegExp.firstMatch(path)?.group(1);
            if (id != null) {
              bool isEp = path.contains('/ep/');
              PageUtils.viewPgc(
                seasonId: isEp ? null : id,
                epId: isEp ? int.parse(id) : null,
                progress: _videoProgress(uri.queryParameters),
              );
              return true;
            }
            return false;
          case 'space':
            // bilibili://space/12345678?frommodule=XX&h5awaken=random
            String? mid = uriDigitRegExp.firstMatch(path)?.group(1);
            if (mid != null) {
              if (path.startsWith('/realname')) {
                RequestUtils.showUserRealName(mid);
                return true;
              }
              PageUtils.toDupNamed('/member?mid=$mid', off: off);
              return true;
            }
            return false;
          case 'video':
            // bilibili://video/12345678?page=0&h5awaken=random
            // bilibili://video/12345678?dm_progress=123000&cid=12345678&dmid=12345678
            // bilibili://video/{aid}/?comment_root_id=***&comment_secondary_id=***
            final queryParameters = uri.queryParameters;
            final (rootRpId, secondRpId) = parseCommentId(queryParameters);

            // to video
            // bilibili://video/12345678?page=0&h5awaken=random
            String? aid = uriDigitRegExp.firstMatch(path)?.group(1);
            String? bvid = IdUtils.bvRegex.firstMatch(path)?.group(0);
            if (aid != null || bvid != null) {
              final parsedAid = aid == null
                  ? null
                  : ExternalUriParser.positiveInt(aid);
              if (aid != null && parsedAid == null) {
                return false;
              }
              final cid = queryParameters['cid'];
              if (cid != null) {
                final parsedCid = ExternalUriParser.positiveInt(cid);
                if (parsedCid == null) {
                  return false;
                }
                bvid ??= IdUtils.av2bv(parsedAid!);
                PageUtils.toVideoPage(
                  aid: aid != null ? int.parse(aid) : null,
                  bvid: bvid,
                  cid: parsedCid,
                  progress: _videoProgress(queryParameters),
                  rpid: rootRpId,
                  off: off,
                  rootRpId: rootRpId,
                  secondRpId: secondRpId,
                  dimension: null,
                );
              } else {
                videoPush(
                  parsedAid,
                  bvid,
                  off: off,
                  progress: _videoProgress(queryParameters),
                  rpid: rootRpId,
                  rootRpId: rootRpId,
                  secondRpId: secondRpId,
                );
              }
              return true;
            }
            return false;
          case 'live':
            // bilibili://live/12345678?extra_jump_from=1&from=1&is_room_feed=1&h5awaken=random
            String? roomId = uriDigitRegExp.firstMatch(path)?.group(1);
            final parsedRoomId = ExternalUriParser.positiveInt(roomId);
            if (parsedRoomId != null) {
              PageUtils.toLiveRoom(parsedRoomId, off: off);
              return true;
            }
            return false;
          case 'bangumi':
            // bilibili://bangumi/season/12345678?h5_awaken_params=random
            if (path.startsWith('/season')) {
              String? seasonId = uriDigitRegExp.firstMatch(path)?.group(1);
              if (seasonId != null) {
                PageUtils.viewPgc(seasonId: seasonId, epId: null);
                return true;
              }
            }
            return false;
          case 'opus':
            bool hasMatch = _onPushDynDetail(uri, off);
            return hasMatch;
          case 'search':
            final keyword = uri.queryParameters['keyword'];
            if (keyword != null) {
              PageUtils.toDupNamed(
                '/searchResult',
                parameters: {'keyword': keyword},
                off: off,
              );
              return true;
            }
            Get.toNamed('/search');
            return true;
          case 'article':
            // bilibili://article/40679479?jump_opus=1&jump_opus_type=1&opus_type=article&h5awaken=random
            String? id = uriDigitRegExp.firstMatch(path)?.group(1);
            if (id != null) {
              ArticlePage.toArticlePage(
                id: id,
                type: .read,

                off: off,
              );
              return true;
            }
            return false;
          case 'comment':
            if (path.startsWith("/detail/") || path.startsWith("/msg_fold/")) {
              // bilibili://comment/detail/17/832703053858603029/238686570016/?subType=0&anchor=238686628816&showEnter=1&extraIntentId=0&scene=1&enterName=%E6%9F%A5%E7%9C%8B%E5%8A%A8%E6%80%81%E8%AF%A6%E6%83%85&enterUri=bilibili://following/detail/832703053858603029
              // bilibili://comment/msg_fold/1/22222/33333/11111/?enterUri=bilibili://video/22222 //(aid)
              // bilibili://comment/msg_fold/11/22222/33333/11111/?enterUri=bilibili://following/detail/44444 (dynId)
              final pathSegments = uri.pathSegments;
              if (pathSegments.length < 4) {
                return false;
              }
              final type = pathSegments[1];
              final oid = pathSegments[2];
              final parsedType = ExternalUriParser.positiveInt(type);
              final parsedOid = ExternalUriParser.positiveInt(oid);
              final rootId = ExternalUriParser.positivePathSegment(
                pathSegments,
                3,
              );
              final secondRpId =
                  ExternalUriParser.positiveInt(
                    uri.queryParameters['anchor'],
                  ) ??
                  parseCommentId(uri.queryParameters).$2;
              if (parsedType == null || parsedOid == null || rootId == null) {
                return false;
              }
              // int subType = int.parse(queryParameters['subType'] ?? '0');
              // int extraIntentId =
              // int.parse(queryParameters['extraIntentId'] ?? '0');
              if (BiliUtils.isDynOrArticle(parsedType)) {
                PageUtils.pushDynFromId(
                  id: oid,
                  rpid: rootId,
                  rootRpId: rootId,
                  secondRpId: secondRpId,
                  off: off,
                );
              } else if (parsedType == 1) {
                videoPush(
                  parsedOid,
                  null,
                  rpid: rootId,
                  rootRpId: rootId,
                  secondRpId: secondRpId,
                  off: off,
                );
              } else {
                final enterUri = _parseReplyEnterUri(
                  uri.queryParameters['enterUri'],
                );
                VideoReplyReplyPanel.toReply(
                  oid: parsedOid,
                  rootId: rootId,
                  rpIdStr: secondRpId?.toString(),
                  type: parsedType,
                  uri:
                      enterUri ??
                      (const [11, 16, 17].contains(parsedType)
                          ? Uri(
                              scheme: 'bilibili',
                              host: 'following',
                              path: 'detail/$oid',
                            )
                          : null),
                );
              }
              return true;
            }
            return false;
          case 'following':
            // businessId == 17 => dynId == oid
            // bilibili://following/detail/832703053858603029 (dynId)
            // bilibili://following/detail/12345678?comment_root_id=654321\u0026comment_on=1
            String? cvid = RegExp(
              r'^/detail/cv(\d+)',
              caseSensitive: false,
            ).matchAsPrefix(path)?.group(1);
            if (cvid != null) {
              ArticlePage.toArticlePage(
                id: cvid,
                type: .read,

                off: off,
              );
              return true;
            }
            if ((oid != null || BiliUtils.isDynOrArticle(businessId)) &&
                path.startsWith("/detail/")) {
              final queryParameters = uri.queryParameters;
              final (rootRpId, secondRpId) = parseCommentId(queryParameters);
              if (rootRpId != null) {
                String? dynId = uriDigitRegExp.firstMatch(path)?.group(1);
                final parsedDynId = ExternalUriParser.positiveInt(dynId);
                final parsedOid = oid ?? parsedDynId;
                if (parsedOid != null) {
                  PageUtils.pushDynFromId(
                    id: dynId ?? parsedOid.toString(),
                    rootRpId: rootRpId,
                    secondRpId: secondRpId,
                    rpid: rootRpId,
                  );
                  return true;
                }
              }
            }
            return _onPushDynDetail(uri, off);
          case 'album':
            final rid = uriDigitRegExp.firstMatch(path)?.group(1);
            if (ExternalUriParser.positiveInt(rid) != null) {
              PageUtils.pushDynFromId(rid: rid, off: off);
              return true;
            }
            return false;
          case 'medialist':
            final mediaId = uriDigitRegExp.firstMatch(path)?.group(1);
            if (mediaId != null &&
                ExternalUriParser.positiveInt(mediaId) != null) {
              PageUtils.toDupNamed(
                '/favDetail',
                parameters: {
                  'mediaId': mediaId,
                  'heroTag': Utils.makeHeroTag(mediaId),
                },
                off: off,
              );
              return true;
            }
            return false;
          // bilibili://browser/?url=https%3A%2F%2Fwww.bilibili.com%2F
          case 'browser':
            if (selfHandle) return false;
            final url = uri.queryParameters['url'];
            final web = url == null ? null : Uri.tryParse(url);
            if (web != null && ExternalUriParser.isWebUri(web)) {
              _toWebview(web.toString(), off, parameters);
              return true;
            }
            return false;
          case bilibili_m:
            // bilibili://m.bilibili.com/topic-detail?topic_id=1028161&frommodule=H5&h5awaken=xxx
            final id = uri.queryParameters['topic_id'];
            if (id != null) {
              PageUtils.toDupNamed(
                '/dynTopic',
                parameters: {'id': id},
                off: off,
              );
              return true;
            }
            return false;
          case 'cheese':
            // bilibili://cheese/season/123456
            String? seasonId = uriDigitRegExp.firstMatch(path)?.group(1);
            if (seasonId != null) {
              PageUtils.viewPugv(seasonId: seasonId);
              return true;
            }
            return false;
          case 'history':
            Get.toNamed('/history');
            return true;
          case 'main':
            if (path.startsWith('/favorite')) {
              final tab = uri.queryParameters['tab'];
              int index = 0;
              if (tab != null) {
                try {
                  index = FavTabType.values.byName(tab).index;
                } catch (e) {
                  if (kDebugMode) debugPrint('favorite jump: $e');
                }
              }
              Get.toNamed('/fav', arguments: index);
              return true;
            }
            return false;
          case 'livearea':
            Get.to(
              Scaffold(
                resizeToAvoidBottomInset: false,
                appBar: AppBar(title: const Text('直播')),
                body: const ViewSafeArea.horizontal(child: LivePage()),
              ),
            );
            return true;
          case 'rank':
            Get.to(
              Scaffold(
                resizeToAvoidBottomInset: false,
                appBar: AppBar(title: const Text('排行榜')),
                body: const ViewSafeArea.horizontal(child: RankPage()),
              ),
            );
            return true;
          case 'login':
            Get.toNamed('/loginPage');
            return true;
          case 'music':
            if (path.startsWith('/playlist/')) {
              final mediaId = uriDigitRegExp.firstMatch(path)?.group(1);
              if (mediaId != null) {
                Get.toNamed(
                  '/favDetail',
                  parameters: {
                    'mediaId': mediaId,
                    'heroTag': Utils.makeHeroTag(mediaId),
                  },
                );
                return true;
              }
            }
            return false;
          case 'download':
            Get.toNamed('/download');
            return true;
          default:
            if (!selfHandle) {
              // if (kDebugMode) debugPrint('$uri');
              SmartDialog.showToast('暂不支持此类链接，请在原应用中打开');
            }
            return false;
        }
      case 'http' || 'https':
        return _fullPathPush(
          uri,
          selfHandle: selfHandle,
          off: off,
          parameters: parameters,
        );
      default:
        String? aid = IdUtils.avRegexExact.matchAsPrefix(path)?.group(1);
        String? bvid = IdUtils.bvRegexExact.matchAsPrefix(path)?.group(0);
        if (aid != null || bvid != null) {
          final parsedAid = aid == null
              ? null
              : ExternalUriParser.positiveInt(aid);
          if (aid != null && parsedAid == null) {
            return false;
          }
          videoPush(parsedAid, bvid, off: off);
          return true;
        }
        if (!selfHandle) {
          // if (kDebugMode) debugPrint('$uri');
          SmartDialog.showToast('暂不支持此类链接，请在原应用中打开');
        }
        return false;
    }
  }

  static const bilibili_m = 'm.bilibili.com';
  static const bilibili_t = 't.bilibili.com';
  static const bilibili_live = 'live.bilibili.com';
  static const bilibili_space = 'space.bilibili.com';
  static const bilibili_search = 'search.bilibili.com';
  static const bilibili_music = 'music.bilibili.com';

  static Future<bool> _fullPathPush(
    Uri uri, {
    bool selfHandle = false,
    bool off = false,
    Map? parameters,
  }) async {
    // https://m.bilibili.com/bangumi/play/ss39708
    // https | m.bilibili.com | /bangumi/play/ss39708

    if (!ExternalUriParser.isWebUri(uri)) return false;

    void launchURL() {
      if (!selfHandle) {
        _toWebview(uri.toString(), off, parameters);
      }
    }

    if (!validCommentIds(uri)) return false;
    if (ExternalUriParser.isShortHost(uri.host)) {
      final redirect = await UrlUtils.parseRedirectUrl(uri.toString());
      if (redirect != null) {
        final next = Uri.tryParse(redirect);
        if (next == null ||
            !ExternalUriParser.isWebUri(next) ||
            !validCommentIds(next)) {
          return false;
        }
        uri = next;
      }
    }
    final host = ExternalUriParser.biliRouteHost(uri.host);
    if (host == null) {
      launchURL();
      return false;
    }

    final String path = uri.path;
    late final queryParameters = uri.queryParameters;

    if (ExternalUriParser.matchesHost(host, bilibili_t)) {
      if (_onPushDynDetail(uri, off)) {
        return true;
      } else if (path.startsWith('/vote')) {
        // t.bilibili.com/vote/h5/index?vote_id={{vote_id}}#/result
        if (queryParameters['vote_id'] case final voteIdStr?) {
          final voteId = ExternalUriParser.positiveInt(voteIdStr);
          if (voteId != null) {
            if (Get.context != null) {
              showVoteDialog(Get.context!, voteId);
            }
            return true;
          }
        }
      }
      launchURL();
      return false;
    } else if (ExternalUriParser.matchesHost(host, bilibili_live)) {
      String? roomId = uriDigitRegExp.firstMatch(path)?.group(1);
      final parsedRoomId = ExternalUriParser.positiveInt(roomId);
      if (parsedRoomId != null) {
        PageUtils.toLiveRoom(parsedRoomId, off: off);
        return true;
      }
      launchURL();
      return false;
    } else if (ExternalUriParser.matchesHost(host, bilibili_space)) {
      void toType({required String mid, required String? type}) {
        switch (type) {
          case 'follow':
            FollowPage.toFollowPage(mid: mid);
            break;
          case 'fans':
            FansPage.toFansPage(mid: mid);
            break;
          case 'followed':
            FollowedPage.toFollowedPage(mid: mid);
            break;
          default:
            PageUtils.toDupNamed('/member?mid=$mid', off: off);
        }
      }

      // space.bilibili.com/h5/follow?mid={{mid}}&type={{type}}
      if (path.startsWith('/h5/follow')) {
        final mid = queryParameters['mid'];
        final type = queryParameters['type'];
        if (mid != null) {
          toType(mid: mid, type: type);
          return true;
        }
      }

      // space.bilibili.com/{{uid}}/lists/{{season_id}}
      // space.bilibili.com/{{uid}}/lists?sid={{season_id}}
      // space.bilibili.com/{{uid}}/channel/collectiondetail?sid={{season_id}}
      final sid =
          queryParameters['sid'] ??
          RegExp(r'lists/(\d+)').firstMatch(path)?.group(1);
      final parsedSid = ExternalUriParser.positiveInt(sid);
      if (parsedSid != null) {
        SubDetailPage.toSubDetailPage(parsedSid);
        return true;
      }

      // space.bilibili.com/{{mid}}/relation/{{type}}
      final mid = uriDigitRegExp.firstMatch(path)?.group(1);
      final type = RegExp(r'relation/([a-z]+)').firstMatch(path)?.group(1);
      if (mid != null) {
        toType(mid: mid, type: type);
        return true;
      }
      launchURL();
      return false;
    } else if (ExternalUriParser.matchesHost(host, bilibili_search)) {
      String? keyword = uri.queryParameters['keyword'];
      if (keyword != null) {
        PageUtils.toDupNamed(
          '/searchResult',
          parameters: {'keyword': keyword},
          off: off,
        );
        return true;
      }
      launchURL();
      return false;
    } else if (ExternalUriParser.matchesHost(host, bilibili_music)) {
      // music.bilibili.com/pc/music-detail?music_id=MA***
      // music.bilibili.com/h5-music-detail?music_id=MA***
      if (path.contains('music-detail')) {
        final musicId = uri.queryParameters['music_id'];
        if (musicId != null && musicId.startsWith('MA')) {
          PageUtils.toDupNamed(
            '/musicDetail',
            parameters: {'musicId': musicId},
          );
          return true;
        }
      }
      launchURL();
      return false;
    }

    final pathSegments = uri.pathSegments;
    if (pathSegments.isEmpty) {
      launchURL();
      return false;
    }
    final first = pathSegments.first;
    final String? area = const ['mobile', 'h5', 'v'].contains(first)
        ? pathSegments.elementAtOrNull(1)
        : first;
    // if (kDebugMode) debugPrint('area: $area');
    switch (area) {
      case 'note' || 'note-app':
        String? id = uri.queryParameters['cvid'];
        if (id != null) {
          ArticlePage.toArticlePage(
            id: id,
            type: .read,

            off: off,
          );
          return true;
        }
        launchURL();
        return false;
      case 'dynamic' || 'opus':
        bool hasMatch = _onPushDynDetail(uri, off);
        if (!hasMatch) {
          launchURL();
        }
        return hasMatch;
      case 'playlist':
        // http://m.bilibili.com/playlist/pl12345678?bvid=BVxxxxxxxx&page_type=4
        String? mediaId = RegExp(
          r'/pl(\d+)',
          caseSensitive: false,
        ).firstMatch(path)?.group(1);
        String? bvid =
            uri.queryParameters['bvid'] ??
            IdUtils.bvRegex.firstMatch(path)?.group(0);
        if (bvid != null) {
          if (mediaId != null) {
            final res = await SearchHttp.ab2cWithDimension(bvid: bvid);
            final cid = res?.cid;
            if (cid != null) {
              PageUtils.toVideoPage(
                bvid: bvid,
                cid: cid,
                dimension: res!.dimension,
                title: res.title,
                extraArguments: {
                  'sourceType': SourceType.playlist,
                  'favTitle': '播放列表',
                  'mediaId': mediaId,
                  'desc': true,
                  'isContinuePlaying': true,
                },
              );
            }
          } else {
            videoPush(null, bvid, off: off);
          }
          return true;
        }
        launchURL();
        return false;
      case 'bangumi':
        // www.bilibili.com/bangumi/play/ep{eid}?start_progress={offset}&thumb_up_dm_id={dmid}
        // if (kDebugMode) debugPrint('番剧');
        bool hasMatch = PageUtils.viewPgcFromUri(
          path,
          progress: _videoProgress(uri.queryParameters),
        );
        if (hasMatch) {
          return true;
        }
        launchURL();
        return false;
      case 'video':
        // if (kDebugMode) debugPrint('投稿');
        final res = IdUtils.matchAvorBv(input: path);
        if (res.isNotEmpty) {
          final queryParameters = uri.queryParameters;
          final part = queryParameters['p'];
          final (rootRpId, secondRpId) = parseCommentId(queryParameters);
          videoPush(
            res.av,
            res.bv,
            off: off,
            progress: _videoProgress(queryParameters),
            part: part,
            rpid: rootRpId,
            rootRpId: rootRpId,
            secondRpId: secondRpId,
          );
          return true;
        }
        launchURL();
        return false;
      case 'read':
        if (path.contains('readlist')) {
          String? id = RegExp(
            r'/rl(\d+)',
            caseSensitive: false,
          ).firstMatch(path)?.group(1);
          if (id != null) {
            PageUtils.toDupNamed(
              '/articleList',
              parameters: {'id': id},
              off: off,
            );
            return true;
          }
          launchURL();
          return false;
        }
        // if (kDebugMode) debugPrint('专栏');
        String? id = RegExp(
          r'cv(\d+)',
          caseSensitive: false,
        ).firstMatch(path)?.group(1);
        if (id != null) {
          ArticlePage.toArticlePage(
            id: id,
            type: .read,

            off: off,
          );
          return true;
        }
        launchURL();
        return false;
      case 'space':
        // if (kDebugMode) debugPrint('个人空间');
        String? mid = uriDigitRegExp.firstMatch(path)?.group(1);
        if (mid != null) {
          PageUtils.toDupNamed('/member?mid=$mid', off: off);
          return true;
        }
        launchURL();
        return false;
      case 'medialist':
        String? mediaId = RegExp(r'/ml(\d+)').firstMatch(path)?.group(1);
        if (mediaId != null) {
          PageUtils.toDupNamed(
            '/favDetail',
            parameters: {
              'mediaId': mediaId,
              'heroTag': Utils.makeHeroTag(mediaId),
            },
            off: off,
          );
          return true;
        }
        launchURL();
        return false;
      case 'topic' || 'topic-detail':
        String? id = uri.queryParameters['topic_id'];
        if (id != null) {
          PageUtils.toDupNamed('/dynTopic', parameters: {'id': id}, off: off);
          return true;
        }
        launchURL();
        return false;
      case 'comment':
        // https://www.bilibili.com/h5/comment/sub?oid=123456&pageType=1&root=87654321
        // https://www.bilibili.com/h5/comment/sub?oid=***&pageType=***&root=***&comment_secondary_id=***
        final queryParameters = uri.queryParameters;
        final oid = queryParameters['oid'];
        final root = queryParameters['root'];
        final pageType = queryParameters['pageType'];
        final secondRpId = ExternalUriParser.positiveInt(
          queryParameters[secondRpIdKey],
        );
        if (oid != null && root != null) {
          final parsedOid = ExternalUriParser.positiveInt(oid);
          final parsedRoot = ExternalUriParser.positiveInt(root);
          final parsedPageType = pageType == null
              ? null
              : ExternalUriParser.positiveInt(pageType);
          if (parsedOid == null ||
              parsedRoot == null ||
              (pageType != null && parsedPageType == null)) {
            return false;
          }
          if (parsedPageType != null &&
              BiliUtils.isDynOrArticle(parsedPageType)) {
            PageUtils.pushDynFromId(
              id: oid,
              rpid: parsedRoot,
              rootRpId: parsedRoot,
              secondRpId: secondRpId,
              off: off,
            );
          } else if (parsedPageType == null || parsedPageType == 1) {
            videoPush(
              parsedOid,
              null,
              rpid: parsedRoot,
              rootRpId: parsedRoot,
              secondRpId: secondRpId,
              off: off,
            );
          } else {
            VideoReplyReplyPanel.toReply(
              oid: parsedOid,
              rootId: parsedRoot,
              rpIdStr: secondRpId?.toString(),
              type: parsedPageType,
              uri: _parseReplyEnterUri(queryParameters['enterUri']),
            );
          }
          return true;
        }
        launchURL();
        return false;
      case 'match' || 'game':
        if (path.contains('match/data/detail') ||
            path.contains('match/singledata')) {
          String? cid = uriDigitRegExp.firstMatch(path)?.group(1);
          if (cid != null) {
            PageUtils.toDupNamed(
              '/matchInfo',
              parameters: {'cid': cid},
              off: off,
            );
            return true;
          }
        }
        launchURL();
        return false;
      case 'cheese':
        // https://www.bilibili.com/cheese/play/ss123456
        bool hasMatch = PageUtils.viewPgcFromUri(path, isPgc: false);
        if (hasMatch) {
          return true;
        }
        launchURL();
        return false;
      case 'audio':
        // https://www.bilibili.com/audio/au123456
        String? oid = RegExp(
          r'/au(\d+)',
          caseSensitive: false,
        ).firstMatch(path)?.group(1);
        final parsedOid = ExternalUriParser.positiveInt(oid);
        if (parsedOid != null) {
          AudioPage.toAudioPage(
            itemType: 3,
            oid: parsedOid,
            from: PlaylistSource.AUDIO_CARD,
          );
          return true;
        }
        launchURL();
        return false;
      case 'bubble' || 'tribee':
        // https://www.bilibili.com/bubble/home/1
        // https://www.bilibili.com/tribee/home/1
        final id = uriDigitRegExp.firstMatch(path)?.group(1);
        if (id != null) {
          Get.toNamed('/bubble', arguments: {'id': id});
          return true;
        }
        launchURL();
        return false;
      default:
        final res = IdUtils.matchAvorBv(input: area?.split('?').first);
        if (res.isNotEmpty) {
          videoPush(res.av, res.bv, off: off);
          return true;
        }
        launchURL();
        return false;
    }
  }

  static bool _onPushDynDetail(Uri uri, bool off) {
    String? id = uriDigitRegExp.firstMatch(uri.path)?.group(1);
    final isRid = uri.queryParameters['type'] == '2';
    final (rootRpId, secondRpId) = parseCommentId(uri.queryParameters);
    if (id != null) {
      PageUtils.pushDynFromId(
        id: isRid ? null : id,
        rid: isRid ? id : null,
        off: off,
        rpid: rootRpId,
        rootRpId: rootRpId,
        secondRpId: secondRpId,
      );
      return true;
    }
    return false;
  }

  static void _toWebview(String url, bool off, Map? parameters) {
    PageUtils.toDupNamed(
      '/webview',
      parameters: {'url': url, ...?parameters},
      off: off,
    );
  }

  // 投稿跳转
  static Future<void> videoPush(
    int? aid,
    String? bvid, {
    bool showDialog = true,
    bool off = false,
    int? progress, // milliseconds
    String? part,
    int? rpid,
    int? rootRpId,
    int? secondRpId,
  }) async {
    try {
      aid ??= IdUtils.bv2av(bvid!);
      bvid ??= IdUtils.av2bv(aid);
      if (showDialog) {
        SmartDialog.showLoading<dynamic>(msg: '获取中...');
      }
      final res = await SearchHttp.ab2cWithDimension(
        bvid: bvid,
        aid: aid,
        part: ExternalUriParser.positiveInt(part),
      );
      final cid = res?.cid;
      if (showDialog) {
        SmartDialog.dismiss();
      }
      if (cid != null) {
        PageUtils.toVideoPage(
          aid: aid,
          bvid: bvid,
          cid: cid,
          progress: progress,
          off: off,
          dimension: res!.dimension,
          title: res.title,
          rpid: rpid,
          rootRpId: rootRpId,
          secondRpId: secondRpId,
        );
      }
    } catch (e) {
      SmartDialog.dismiss();
      SmartDialog.showToast('video获取失败: $e');
    }
  }
}
