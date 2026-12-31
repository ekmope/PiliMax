import 'package:PiliMax/pilimax/services/playback/cdn_endpoint.dart';
import 'package:PiliMax/models/common/video/base_quality.dart';
import 'package:PiliMax/models/common/video/cdn_type.dart';
import 'package:PiliMax/models/common/video/video_decode_type.dart';
import 'package:PiliMax/models/video/play/url.dart'
    show AudioItem, VideoItem, FormatItem;
import 'package:PiliMax/models_new/live/live_room_play_info/codec.dart';
import 'package:PiliMax/utils/cdn_node_store.dart';
import 'package:PiliMax/utils/extension/iterable_ext.dart';
import 'package:PiliMax/pilimax/utils/log_redactor.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;

abstract final class VideoUtils {
  static final _originalUrls = <String, List<String>>{};

  static List<String> originalCdnUrls(String selected) =>
      List.unmodifiable(_originalUrls[selected] ?? const <String>[]);

  static CDNService cdnService = Pref.defaultCDNService;
  static String? customCDNUrl = Pref.customCDNUrl;
  static String? liveCdnUrl = Pref.liveCdnUrl;
  static bool disableAudioCDN = Pref.disableAudioCDN;

  static const _proxyTf = 'proxy-tf-all-ws.bilivideo.com';

  static final _mirrorRegex = RegExp(
    r'^https?://(?:upos-\w+-(?!302)\w+|(?:upos|proxy)-tf-[^/]+)\.(?:bilivideo|akamaized)\.(?:com|net)(?::\d{1,5})?/upgcxcode',
  );

  static final _mCdnTfRegex = RegExp(
    r'^https?://(?:(?:(?:\d{1,3}\.){3}\d{1,3}|[^/]+\.mcdn\.bilivideo\.(?:com|cn|net))(?:\:\d{1,5})?/v\d/resource)',
  );

  static const _mediaHostSuffixes = [
    '.bilivideo.com',
    '.bilivideo.cn',
    '.acgvideo.com',
    '.akamaized.net',
    '.edge.mountaintoys.cn',
  ];

  // host 首段为 API/上报类前缀的域名不参与自定义节点替换
  static final _blockedHostPrefix = RegExp(r'^(?:bvc|data|pbp|api)\w*\.');

  static bool _isReplaceableMediaHost(String host) {
    final lower = host.toLowerCase();
    if (_blockedHostPrefix.hasMatch(lower)) {
      return false;
    }
    return lower == 'edge.mountaintoys.cn' ||
        _mediaHostSuffixes.any(lower.endsWith);
  }

  /// 完整 URL 提取 host；纯 host 不得含路径/查询/锚点；空白视为 null
  static String? normalizeCustomCDNHost(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null) {
      return null;
    }
    if (uri.hasScheme) {
      return uri.host.isEmpty ? null : uri.host;
    }
    if (trimmed.contains('/') ||
        trimmed.contains('?') ||
        trimmed.contains('#') ||
        trimmed.contains(' ')) {
      return null;
    }
    return trimmed;
  }

  /// 当前生效 CDN 的展示文本：自定义节点优先反查节点表标注地区运营商
  static String effectiveCdnDesc() {
    final host = customCDNUrl;
    if (host == null) {
      return cdnService.desc;
    }
    return CdnNodeStore.labelOf(host) ?? '自定义：$host';
  }

  static bool isAkamaiUrl(String url) =>
      Uri.tryParse(url)?.host == CDNService.akamai.host;

  /// Akamai 节点拒绝开放式 Range 请求（如 bytes=0- 或不带 Range 返回 403），
  /// 需要让 FFmpeg 使用有界分段请求；该选项对同一条目所有轨道生效，
  /// 因此仅在实际使用的轨道全部为 Akamai 地址时启用。
  static bool needsAkamaiBoundedRange(
    String videoSource,
    String? audioSource, {
    bool onlyAudio = false,
  }) {
    final useAudioOnly =
        onlyAudio && audioSource != null && audioSource.isNotEmpty;
    final video = useAudioOnly ? audioSource : videoSource;
    final audio = useAudioOnly ? null : audioSource;
    if (!isAkamaiUrl(video)) return false;
    return audio == null || audio.isEmpty || isAkamaiUrl(audio);
  }

  static bool _canReplaceAsUpos(Uri uri) {
    if (!uri.path.startsWith('/upgcxcode/')) return false;
    final requiredKeys = uri.queryParameters['uparams'];
    if (requiredKeys != null) {
      for (final raw in requiredKeys.split(',')) {
        final key = raw.trim();
        if (key.isNotEmpty && (uri.queryParameters[key]?.isEmpty ?? true)) {
          return false;
        }
      }
    }
    return true;
  }

  /// [customHost] 显式指定自定义节点（节点测速用）；未传时按 [applyCustomCDN]
  /// 决定是否采用全局自定义节点。全局自定义生效时完全旁路枚举语义。
  static String getCdnUrl(
    Iterable<String> urls, {
    CDNService? defaultCDNService,
    String? customHost,
    bool applyCustomCDN = true,
    bool isAudio = false,
  }) {
    final originals = urls.toList(growable: false);
    final selected = _selectCdnUrl(
      originals,
      defaultCDNService: defaultCDNService,
      customHost: customHost,
      applyCustomCDN: applyCustomCDN,
      isAudio: isAudio,
    );
    _originalUrls.remove(selected);
    _originalUrls[selected] = originals
        .where((url) {
          final uri = Uri.tryParse(url);
          return uri != null &&
              ['http', 'https'].contains(uri.scheme) &&
              uri.host.isNotEmpty &&
              !_mCdnTfRegex.hasMatch(url) &&
              uri.queryParameters['os'] != 'mcdn';
        })
        .toSet()
        .toList(growable: false);
    while (_originalUrls.length > 64) {
      _originalUrls.remove(_originalUrls.keys.first);
    }
    return selected;
  }

  static String _selectCdnUrl(
    Iterable<String> urls, {
    CDNService? defaultCDNService,
    String? customHost,
    bool applyCustomCDN = true,
    bool isAudio = false,
  }) {
    defaultCDNService ??= cdnService;
    customHost ??= applyCustomCDN ? customCDNUrl : null;
    if (isAudio && disableAudioCDN) {
      return urls.first;
    }

    if (customHost == null && defaultCDNService == CDNService.baseUrl) {
      return urls.first;
    }

    if (customHost == null &&
        defaultCDNService == CDNService.akamai &&
        !(isAudio && disableAudioCDN)) {
      // Akamai URLs have their own signature (e.g. hdnts). Replacing another
      // CDN's host preserves the wrong signature and results in HTTP 403.
      // Keep the API-provided URL intact, including its encoded query string.
      return urls.firstWhere(
        (url) => Uri.tryParse(url)?.host == CDNService.akamai.host,
        orElse: () => urls.first,
      );
    }

    String? mountainFallback;
    String? mcdnTf;
    String? mcdnUpgcxcode;

    String last = '';
    for (final url in urls) {
      last = url;
      final candidate = Uri.tryParse(url);
      if (candidate == null ||
          !['http', 'https'].contains(candidate.scheme) ||
          candidate.host.isEmpty) {
        continue;
      }
      final host = candidate.host.toLowerCase();
      if (host == 'mountaintoys.cn' || host.endsWith('.mountaintoys.cn')) {
        // Preserve edge-specific paths, signatures and ports supplied by playurl.
        mountainFallback ??= url;
        continue;
      }
      if (_mirrorRegex.hasMatch(url)) {
        final uri = Uri.parse(url);
        if (uri.queryParameters['os'] == 'mcdn') {
          // upos-sz-mirrorcoso1.bilivideo.com os=mcdn
          if (_canReplaceAsUpos(Uri.parse(url))) mcdnUpgcxcode ??= url;
        } else {
          if (!_canReplaceAsUpos(uri)) continue;
          if (customHost != null) {
            return replaceCdnEndpoint(uri, customHost);
          }
          if (defaultCDNService == CDNService.backupUrl ||
              (isAudio && disableAudioCDN)) {
            return url;
          }
          return replaceCdnEndpoint(uri, defaultCDNService.host);
        }
      }

      if (_mCdnTfRegex.hasMatch(url)) {
        mcdnTf = url;
        continue;
      }

      // upos-\w*-302.* & bcache & mcdn host but upgcxcode path
      if (url.contains('/upgcxcode/')) {
        if (_canReplaceAsUpos(Uri.parse(url))) mcdnUpgcxcode ??= url;
        continue;
      }

      // may be deprecated
      if (url.contains('szbdyd.com')) {
        final uri = Uri.parse(url);
        final hostname =
            uri.queryParameters['xy_usource'] ??
            customHost ??
            defaultCDNService.host;
        return uri
            .replace(scheme: 'https', host: hostname, port: 443)
            .toString();
      }

      if (kDebugMode) {
        debugPrint(LogRedactor.redactText('unknown cdn type: $url'));
      }
    }

    if (mountainFallback != null) return mountainFallback;
    if (mcdnUpgcxcode != null) {
      final uri = Uri.parse(mcdnUpgcxcode);
      if (customHost != null && _isReplaceableMediaHost(uri.host)) {
        return replaceCdnEndpoint(uri, customHost);
      }
      return replaceCdnEndpoint(
        uri,
        defaultCDNService.host ?? CDNService.ali.host,
      );
    }
    return mcdnTf == null
        ? last
        : Uri(
            scheme: 'https',
            host: _proxyTf,
            queryParameters: {'url': mcdnTf},
          ).toString();
  }

  static String getLiveCdnUrl(CodecItem e, {int index = 0}) {
    final urlInfo = e.urlInfo.getOrFirst(index);
    return (liveCdnUrl ?? urlInfo.host) + e.baseUrl + urlInfo.extra;
  }

  static VideoDecodeFormatType selectCodec(
    Iterable<String> codecs,
    List<VideoDecodeFormatType> preferCodecs,
  ) {
    if (preferCodecs.isNotEmpty) {
      int bestIndex = preferCodecs.length;
      for (final e in codecs) {
        for (int i = 0; i < bestIndex; i++) {
          if (preferCodecs[i].codes.any(e.startsWith)) {
            bestIndex = i;
            if (bestIndex == 0) {
              return preferCodecs[0];
            }
            break;
          }
        }
      }
      if (bestIndex < preferCodecs.length) {
        return preferCodecs[bestIndex];
      }
    }
    return VideoDecodeFormatType.fromString(codecs.first);
  }

  static int _findAvailableVideoQuality(
    List<VideoItem> videoList,
    List<int>? acceptQuality,
    int preferQuality,
  ) {
    final highestVideoQa = videoList.first.quality.code;
    if (preferQuality >= highestVideoQa) {
      return highestVideoQa;
    }

    if (acceptQuality != null && acceptQuality.isNotEmpty) {
      return acceptQuality.findTargetMedia((e) => e, preferQuality);
    }

    return videoList
        .findTargetMedia((e) => e.quality.code, preferQuality)
        .quality
        .code;
  }

  static (
    int targetQuality,
    FormatItem targetFormat,
    VideoDecodeFormatType targetDecode,
    VideoItem targetVideo,
  )
  findTargetVideo(
    List<VideoItem> videoList,
    int preferQuality,
    List<int>? acceptQuality,
    List<FormatItem> supportFormats,
    List<VideoDecodeFormatType> preferCodecs,
  ) {
    assert(videoList.isNotEmpty);

    final targetQuality = _findAvailableVideoQuality(
      videoList,
      acceptQuality,
      preferQuality,
    );

    final targetFormat = supportFormats.firstWhere(
      (e) => e.quality == targetQuality,
      orElse: () => supportFormats.first,
    );

    final targetDecode = VideoUtils.selectCodec(
      targetFormat.codecs!,
      preferCodecs,
    );

    final targetQaVideoList = videoList
        .where((e) => e.quality.code == targetQuality)
        .toList();

    final targetVideo = targetQaVideoList.firstWhere(
      (e) => targetDecode.codes.any(e.codecs!.startsWith),
      orElse: () => targetQaVideoList.first,
    );

    return (
      targetVideo.id ?? targetQuality,
      targetFormat,
      targetDecode,
      targetVideo,
    );
  }

  static AudioItem findTargetAudio(
    List<AudioItem> audioList,
    int preferQuality,
  ) {
    assert(audioList.isNotEmpty);

    final preferredRank = AudioQuality.fromCode(preferQuality).rank;
    return audioList.findTargetMedia(
      (audio) => AudioQuality.fromCode(audio.id ?? 0).rank,
      preferredRank,
    );
  }
}
