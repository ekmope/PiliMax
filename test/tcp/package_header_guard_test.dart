import 'dart:typed_data';

import 'package:PiliMax/pilimax/tcp/live_protocol.dart';
import 'package:flutter_test/flutter_test.dart';

/// 按调用方指定值造帧头（用来构造长度/字段非法的帧）。
Uint8List headerBytes({
  int totalSize = 0x10,
  int headerSize = 0x10,
  int protocolVer = 1,
  int operationCode = 5,
  int seq = 1,
  int length = 0x10,
}) {
  final bytes = ByteData(length);
  if (length >= 16) {
    bytes
      ..setUint32(0, totalSize, Endian.big)
      ..setUint16(4, headerSize, Endian.big)
      ..setUint16(6, protocolVer, Endian.big)
      ..setUint32(8, operationCode, Endian.big)
      ..setUint32(12, seq, Endian.big);
  }
  return bytes.buffer.asUint8List();
}

void main() {
  group('LivePacketParser 边界守卫', () {
    test('16 字节完整空包正常解析', () {
      final parsed = LivePacketParser.parse(
        headerBytes(totalSize: 0x10, headerSize: 0x10, operationCode: 5),
      );
      expect(parsed.isMalformed, isFalse);
      expect(parsed.packets, hasLength(1));
      expect(parsed.packets.single.header.totalSize, 0x10);
      expect(parsed.packets.single.header.headerSize, 0x10);
      expect(parsed.packets.single.header.operationCode, 5);
      expect(parsed.packets.single.header.sequence, 1);
    });

    test('少于 16 字节返回截断错误且不抛异常', () {
      for (var len = 0; len < 16; len++) {
        final result = LivePacketParser.parse(Uint8List(len));
        expect(
          result.error,
          LivePacketParseError.truncatedHeader,
          reason: 'len=$len',
        );
        expect(result.errorOffset, 0);
        expect(result.packets, isEmpty);
      }
    });

    test('保留截断前的有效帧和错误位置', () {
      final result = LivePacketParser.parse(
        Uint8List.fromList([...headerBytes(), 1, 2, 3]),
      );
      expect(result.error, LivePacketParseError.truncatedHeader);
      expect(result.packets.single.body, isEmpty);
      expect(result.errorOffset, LivePacketHeader.wireSize);
    });

    test('headerSize < 16 返回错误', () {
      expect(
        LivePacketParser.parse(
          headerBytes(totalSize: 16, headerSize: 15),
        ).error,
        LivePacketParseError.invalidHeaderSize,
      );
    });

    test('声明长度超出实际字节数返回错误', () {
      expect(
        LivePacketParser.parse(
          headerBytes(totalSize: 0x20, headerSize: 0x20, length: 0x18),
        ).error,
        LivePacketParseError.packetOutOfBounds,
      );
    });

    test('totalSize < headerSize 返回错误', () {
      expect(
        LivePacketParser.parse(
          headerBytes(totalSize: 0x0c, headerSize: 0x10),
        ).error,
        LivePacketParseError.invalidTotalSize,
      );
    });
  });
}
