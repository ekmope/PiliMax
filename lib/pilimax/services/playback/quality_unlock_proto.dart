import 'dart:convert' show base64, utf8;
import 'dart:io' show gzip;
import 'dart:typed_data';

import 'package:PiliMax/grpc/bilibili/metadata.pb.dart';
import 'package:PiliMax/grpc/bilibili/metadata/device.pb.dart';
import 'package:PiliMax/grpc/bilibili/metadata/network.pb.dart' as network;
import 'package:PiliMax/models/common/video/base_quality.dart';
import 'package:PiliMax/models/video/play/url.dart';

/// 单个 DASH 视频轨（来自 PlayViewUnite 的 dashVideo）。
class UnlockedVideoStream {
  const UnlockedVideoStream({
    required this.quality,
    required this.baseUrl,
    required this.backupUrls,
    required this.bandwidth,
    required this.codecid,
    required this.frameRate,
    required this.width,
    required this.height,
    required this.format,
    required this.newDescription,
    required this.displayDesc,
  });

  final int quality;
  final String baseUrl;
  final List<String> backupUrls;
  final int bandwidth;
  final int codecid;
  final String frameRate;
  final int width;
  final int height;
  final String format;
  final String newDescription;
  final String displayDesc;

  String get codecsPrefix => switch (codecid) {
    12 => 'hev1',
    13 => 'av01',
    _ => 'avc1',
  };

  String get codecs => switch (codecid) {
    7 => 'avc1.640028',
    12 => 'hev1.1.6.L120.90',
    13 => 'av01.0.08M.08',
    _ => 'avc1',
  };

  VideoItem toVideoItem(List<FormatItem>? supportFormats) => VideoItem(
    id: quality,
    baseUrl: baseUrl,
    backupUrl: backupUrls,
    bandWidth: bandwidth,
    codecs: codecs,
    width: width,
    height: height,
    frameRate: frameRate.isEmpty ? '60.000' : frameRate,
    codecid: codecid,
    isUnlockStream: true,
    isPreview: true,
    quality: VideoQuality.fromFormat(quality, supportFormats),
  );
}

/// 单个音轨（来自 PlayViewUnite 的 dashAudio）。
/// PlayViewUnite 返回的音轨 URL 按粉版鉴权签发：需粉版 UA + 无 Referer（206）。
class UnlockedAudioStream {
  const UnlockedAudioStream({
    required this.id,
    required this.baseUrl,
    required this.backupUrls,
    required this.bandwidth,
    required this.codecid,
  });

  final int id;
  final String baseUrl;
  final List<String> backupUrls;
  final int bandwidth;
  final int codecid;

  AudioItem toAudioItem() => AudioItem()
    ..id = id
    ..baseUrl = baseUrl
    ..backupUrl = backupUrls
    ..bandWidth = bandwidth
    ..codecid = codecid
    ..codecs = 'mp4a.40.2'
    ..quality = AudioQuality.fromCode(id).desc
    ..isUnlockStream = true;
}

/// 粉版 gRPC 请求头 protobuf 构造。
abstract final class PinkGrpcHeaders {
  static String buildMetadata({
    required String accessKey,
    required String buvid,
  }) => base64.encode(
    Metadata(
      accessKey: accessKey,
      mobiApp: 'android',
      device: 'phone',
      build: 7760700,
      channel: 'master',
      buvid: buvid,
      platform: 'android',
    ).writeToBuffer(),
  );

  static String buildDevice({required String buvid}) => base64.encode(
    Device(
      appId: 1,
      build: 7760700,
      buvid: buvid,
      mobiApp: 'android',
      platform: 'android',
      channel: 'master',
      brand: 'Xiaomi',
      model: '2201123C',
      osver: '13',
      versionName: '7.76.0',
    ).writeToBuffer(),
  );

  static String buildNetwork() => base64.encode(
    network.Network(type: network.NetworkType.WIFI).writeToBuffer(),
  );
}

/// PlayViewUniteReq / PlayViewUniteReply 纯 Dart varint 编解码器。
/// 不依赖 protoc 生成，避免 protobuf BuilderInfo 字段拼写问题。
abstract final class PlayViewUniteCodec {
  static const String pinkUa =
      'Mozilla/5.0 BiliDroid/7.76.0 (bbcallen@gmail.com) os/android mobi_app/android build/7760700 channel/master';

  /// 编码 PlayViewUniteReq：
  /// field 1 VideoVod(aid, cid, qn, fnver=0, fnval=4048, download=0, forceHost=2,
  /// fourk=1, preferCodecType=2, isNeedTrial=1)，field 5 bvid。
  static Uint8List encodePlayViewUniteReq({
    required int aid,
    required int cid,
    required int qn,
    String bvid = '',
  }) {
    final vod = BytesBuilder()
      ..add(_fieldVarint(1, aid))
      ..add(_fieldVarint(2, cid))
      ..add(_fieldVarint(3, qn))
      ..add(_fieldVarint(4, 0))
      // 必须 4048，不能带 bit32（4080）或 16384，否则只返回低清
      ..add(_fieldVarint(5, 4048))
      ..add(_fieldVarint(6, 0))
      ..add(_fieldVarint(7, 2))
      ..add(_fieldVarint(8, 1))
      // 2 = HEVC，125 HDR 才会走 dashVideo
      ..add(_fieldVarint(9, 2))
      ..add(_fieldVarint(11, 1));
    final vodBytes = vod.toBytes();
    final bvidBytes = utf8.encode(bvid);
    final out = BytesBuilder()
      ..add(_tag(1, 2))
      ..add(_varint(vodBytes.length))
      ..add(vodBytes);
    if (bvidBytes.isNotEmpty) {
      out
        ..add(_tag(5, 2))
        ..add(_varint(bvidBytes.length))
        ..add(bvidBytes);
    }
    return out.toBytes();
  }

  /// 打包为未压缩 gRPC 帧：flag=0 + 4 字节大端长度 + protobuf。
  static Uint8List wrapGrpcFrame(Uint8List payload) =>
      (BytesBuilder()
            ..addByte(0)
            ..add(
              (ByteData(
                4,
              )..setUint32(0, payload.length, Endian.big)).buffer.asUint8List(),
            )
            ..add(payload))
          .toBytes();

  /// 解 gRPC 帧并解析出所有 dashVideo 视频轨。
  /// 兼容多帧、flag=0/1 以及传入已解开的原始 protobuf。
  static List<UnlockedVideoStream> parseVideoStreams(Uint8List data) =>
      _parseMessages(data).$1;

  static List<UnlockedAudioStream> parseAudioStreams(Uint8List data) =>
      _parseMessages(data).$2;

  static (List<UnlockedVideoStream>, List<UnlockedAudioStream>) _parseMessages(
    Uint8List data,
  ) {
    final List<Uint8List> messages;
    if (data.length >= 5 && (data[0] == 0 || data[0] == 1)) {
      messages = [];
      var offset = 0;
      while (offset + 5 <= data.length) {
        final flag = data[offset];
        final len = ByteData.sublistView(
          data,
          offset + 1,
          offset + 5,
        ).getUint32(0, Endian.big);
        if (len < 0 || offset + 5 + len > data.length) break;
        var payload = Uint8List.sublistView(data, offset + 5, offset + 5 + len);
        if (flag == 1) {
          payload = _gunzip(payload);
        }
        messages.add(payload);
        offset += 5 + len;
      }
      if (messages.isEmpty) messages.add(_stripGrpcHeader(data));
    } else {
      messages = [data];
    }

    final videos = <UnlockedVideoStream>[];
    final audios = <UnlockedAudioStream>[];
    final seenAudio = <String>{};
    for (final msg in messages) {
      videos.addAll(parseReplyVideoStreams(msg));
      final vodInfo = _firstSubmessage(msg, 1);
      if (vodInfo != null) {
        for (final dashAudio in _submessages(vodInfo, 6)) {
          // DashAudio: 1=id(30280等), 2=baseUrl, 3=backupUrl(可重复), 4=bandwidth
          final baseUrl = _firstString(dashAudio, 2);
          if (baseUrl == null || baseUrl.isEmpty) continue;
          final id = _firstVarint(dashAudio, 1) ?? 0;
          const codecid = 30250; // PlayViewUnite 此处返回 AAC (mp4a.40.2)
          if (!seenAudio.add('$id:$codecid')) continue;
          audios.add(
            UnlockedAudioStream(
              id: id,
              baseUrl: baseUrl,
              backupUrls: _strings(dashAudio, 3),
              bandwidth: _firstVarint(dashAudio, 4) ?? 0,
              codecid: codecid,
            ),
          );
        }
      }
    }
    return (videos, audios);
  }

  static Uint8List _stripGrpcHeader(Uint8List data) {
    if (data.length >= 5) {
      final len = ByteData.sublistView(data, 1, 5).getUint32(0, Endian.big);
      if (len <= data.length - 5) {
        return Uint8List.sublistView(data, 5, 5 + len);
      }
    }
    return data;
  }

  static Uint8List _gunzip(Uint8List bytes) {
    return Uint8List.fromList(gzip.decode(bytes));
  }

  /// 解析 PlayViewUniteReply：field 1 vod_info -> field 5 stream_list -> field 2 dash_video。
  static List<UnlockedVideoStream> parseReplyVideoStreams(Uint8List reply) {
    final vodInfo = _firstSubmessage(reply, 1);
    if (vodInfo == null) return const [];
    final result = <UnlockedVideoStream>[];
    final seen = <String>{};
    for (final stream in _submessages(vodInfo, 5)) {
      // 只取 field 2 dash_video（field 3 segment_video 是试看分片，跳过）
      final dashVideo = _firstSubmessage(stream, 2);
      if (dashVideo == null) continue;
      final baseUrl = _firstString(dashVideo, 1);
      if (baseUrl == null || baseUrl.isEmpty) continue;
      final streamInfo = _firstSubmessage(stream, 1);
      final quality = _firstVarint(streamInfo, 1) ?? 0;
      final codecid = _firstVarint(dashVideo, 4) ?? 7;
      if (!seen.add('$quality:$codecid')) continue;
      result.add(
        UnlockedVideoStream(
          quality: quality,
          baseUrl: baseUrl,
          backupUrls: _strings(dashVideo, 2),
          bandwidth: _firstVarint(dashVideo, 3) ?? 0,
          codecid: codecid,
          frameRate: _firstString(dashVideo, 9) ?? '',
          width: _firstVarint(dashVideo, 10) ?? 0,
          height: _firstVarint(dashVideo, 11) ?? 0,
          format: _firstString(streamInfo, 2) ?? '',
          newDescription: _firstString(streamInfo, 11) ?? '',
          displayDesc: _firstString(streamInfo, 12) ?? '',
        ),
      );
    }
    return result;
  }

  /// 将解锁出的流合并进 HTTP PlayUrlModel。
  /// 返回合并后是否确实拿到了 >= 116 的试看高画质流。
  static bool mergeIntoPlayUrl(
    PlayUrlModel data,
    List<UnlockedVideoStream> streams, {
    List<UnlockedAudioStream> audioStreams = const [],
  }) {
    if (streams.isEmpty) return false;
    final formats = data.supportFormats ??= <FormatItem>[];
    final byQuality = <int, List<UnlockedVideoStream>>{};
    for (final s in streams) {
      (byQuality[s.quality] ??= []).add(s);
    }
    for (final entry in byQuality.entries) {
      final q = entry.key;
      final codecSet = <String>{
        for (final s in entry.value) s.codecsPrefix,
      }.toList();
      FormatItem? existing;
      for (final f in formats) {
        if (f.quality == q) {
          existing = f;
          break;
        }
      }
      if (existing == null) {
        final sample = entry.value.first;
        formats.add(
          FormatItem(
            quality: q,
            format: sample.format.isEmpty ? 'flv' : sample.format,
            newDesc: sample.newDescription.isNotEmpty
                ? sample.newDescription
                : VideoQuality.fromCode(q).desc,
            displayDesc: sample.displayDesc.isNotEmpty
                ? sample.displayDesc
                : VideoQuality.fromCode(q).shortDesc,
            codecs: codecSet,
          ),
        );
      } else {
        existing.codecs = {...?existing.codecs, ...codecSet}.toList();
      }
    }
    formats.sort((a, b) => (b.quality ?? 0).compareTo(a.quality ?? 0));

    final dash = data.dash ??= Dash(duration: data.timeLength ?? 0);
    final merged = <String, VideoItem>{};
    for (final v in dash.video ?? const <VideoItem>[]) {
      merged['${v.id}:${v.codecid}'] = v;
    }
    // gRPC 的流覆盖同 (id, codecid) 的 HTTP 流，避免占位或低清地址
    for (final s in streams) {
      final item = s.toVideoItem(formats);
      merged['${item.id}:${item.codecid}'] = item;
    }
    final list = merged.values.toList()
      ..sort((a, b) => (b.id ?? 0).compareTo(a.id ?? 0));
    dash.video = list;

    final qSet = <int>{
      ...?data.acceptQuality,
      for (final s in streams) s.quality,
    }.toList()..sort((a, b) => b.compareTo(a));
    data.acceptQuality = qSet;

    if (audioStreams.isNotEmpty) {
      // 备份原 HTTP 音轨（按 id 分组），切回非解锁低画质视频时可切回纯 HTTP 音轨以保证同源鉴权
      final httpBackups = <int, List<AudioItem>>{
        for (final e
            in data.httpAudioBackups?.entries ??
                const <MapEntry<int, List<AudioItem>>>[])
          e.key: List<AudioItem>.of(e.value),
      };
      for (final a in dash.audio ?? <AudioItem>[]) {
        final id = a.id;
        if (id == null) continue;
        if (!a.isUnlockStream) {
          final list = (httpBackups[id] ??= <AudioItem>[]);
          if (!list.any((x) => x.baseUrl == a.baseUrl)) {
            list.add(a);
          }
        }
      }
      if (httpBackups.isNotEmpty) {
        data.httpAudioBackups = httpBackups;
      }

      // 同 id 覆盖为 PlayViewUnite 版本，保证播放器选到对应音轨时使用粉版签名 URL
      final byId = <int, AudioItem>{};
      for (final a in dash.audio ?? <AudioItem>[]) {
        if (a.id case final id?) byId[id] ??= a;
      }
      for (final a in audioStreams) {
        byId[a.id] = a.toAudioItem();
      }
      dash.audio = byId.values.toList()
        ..sort((x, y) => (y.id ?? 0).compareTo(x.id ?? 0));
    }
    return streams.isNotEmpty;
  }

  // ---------- protobuf wire helpers ----------

  static List<int> _varint(int value) {
    final out = <int>[];
    var v = value;
    if (v < 0) {
      // 64-bit two's complement
      v &= 0xFFFFFFFFFFFFFFFF;
    }
    while (v >= 0x80) {
      out.add((v & 0x7F) | 0x80);
      v = v >>> 7;
    }
    out.add(v);
    return out;
  }

  static List<int> _tag(int field, int wireType) =>
      _varint((field << 3) | wireType);

  static List<int> _fieldVarint(int field, int value) => [
    ..._tag(field, 0),
    ..._varint(value),
  ];

  static (int, int)? _readVarint(Uint8List data, int offset) {
    var result = 0;
    var shift = 0;
    var pos = offset;
    while (pos < data.length && shift < 70) {
      final b = data[pos++];
      result |= (b & 0x7F) << shift;
      if ((b & 0x80) == 0) return (result, pos);
      shift += 7;
    }
    return null;
  }

  /// 遍历 message 顶层字段并回调 (fieldNumber, wireType, valueBytesOrVarint)。
  static void _forEachField(
    Uint8List data,
    void Function(int field, int wire, Uint8List bytes, int? number) visit,
  ) {
    var pos = 0;
    while (pos < data.length) {
      final tagRes = _readVarint(data, pos);
      if (tagRes == null) return;
      pos = tagRes.$2;
      final tagVal = tagRes.$1;
      final field = tagVal >> 3;
      final wire = tagVal & 7;
      if (field == 0) return;
      switch (wire) {
        case 0:
          final v = _readVarint(data, pos);
          if (v == null) return;
          visit(field, wire, Uint8List(0), v.$1);
          pos = v.$2;
        case 2:
          final l = _readVarint(data, pos);
          if (l == null) return;
          final len = l.$1;
          pos = l.$2;
          if (len < 0 || pos + len > data.length) return;
          visit(field, wire, Uint8List.sublistView(data, pos, pos + len), null);
          pos += len;
        case 5:
          if (pos + 4 > data.length) return;
          visit(
            field,
            wire,
            Uint8List.sublistView(data, pos, pos + 4),
            ByteData.sublistView(
              data,
              pos,
              pos + 4,
            ).getUint32(0, Endian.little),
          );
          pos += 4;
        case 1:
          if (pos + 8 > data.length) return;
          pos += 8;
        default:
          return;
      }
    }
  }

  static List<Uint8List> _submessages(Uint8List data, int field) {
    final out = <Uint8List>[];
    _forEachField(data, (f, w, bytes, _) {
      if (f == field && w == 2) out.add(bytes);
    });
    return out;
  }

  static Uint8List? _firstSubmessage(Uint8List? data, int field) {
    if (data == null) return null;
    Uint8List? found;
    _forEachField(data, (f, w, bytes, _) {
      if (f == field && w == 2 && found == null) found = bytes;
    });
    return found;
  }

  static int? _firstVarint(Uint8List? data, int field) {
    if (data == null) return null;
    int? found;
    _forEachField(data, (f, w, _, number) {
      if (f == field && w == 0 && found == null) found = number;
    });
    return found;
  }

  static String? _firstString(Uint8List? data, int field) {
    final all = _strings(data, field);
    return all.isEmpty ? null : all.first;
  }

  static List<String> _strings(Uint8List? data, int field) {
    if (data == null) return const [];
    final out = <String>[];
    _forEachField(data, (f, w, bytes, _) {
      if (f == field && w == 2) {
        out.add(utf8.decode(bytes, allowMalformed: true));
      }
    });
    return out;
  }
}
