import 'package:PiliMax/grpc/bilibili/main/community/reply/v1.pb.dart'
    show Member, ReplyInfo;
import 'package:fixnum/fixnum.dart';

/// New replies carry memberV2, while older cache entries can contain only
/// member. Resolve individual fields without modifying the protobuf or cache.
extension ReplyAuthor on ReplyInfo {
  Int64 get authorMid {
    final id = memberV2.basic.mid;
    if (id > 0) return id;
    return mid > 0 ? mid : member.mid;
  }

  String get authorName {
    final name = memberV2.basic.name;
    return name.trim().isEmpty ? member.name : name;
  }

  Int64 get authorLevel =>
      memberV2.basic.hasLevel() ? memberV2.basic.level : member.level;

  Member get authorMember {
    if (!hasMemberV2() && member.mid == authorMid) return member;
    final legacy = member;
    final v2 = memberV2;
    final medal = v2.medal;
    return Member(
      mid: authorMid,
      name: authorName,
      face: v2.basic.face.isNotEmpty ? v2.basic.face : legacy.face,
      level: authorLevel,
      vipType: v2.vip.hasType() ? v2.vip.type : legacy.vipType,
      vipStatus: v2.vip.hasStatus() ? v2.vip.status : legacy.vipStatus,
      officialVerifyType: v2.official.hasVerifyType()
          ? v2.official.verifyType
          : legacy.officialVerifyType,
      isSeniorMember: v2.senior.hasIsSeniorMember()
          ? v2.senior.isSeniorMember
          : legacy.isSeniorMember,
      garbPendantImage: v2.garb.pendantImage.isNotEmpty
          ? v2.garb.pendantImage
          : legacy.hasGarbPendantImage()
          ? legacy.garbPendantImage
          : null,
      fansMedalName: medal.name.isNotEmpty ? medal.name : legacy.fansMedalName,
      fansMedalLevel: medal.hasLevel()
          ? medal.level
          : legacy.hasFansMedalLevel()
          ? legacy.fansMedalLevel
          : null,
      fansMedalColor: medal.hasColorStart()
          ? medal.colorStart
          : legacy.fansMedalColor,
      fansMedalColorName: medal.hasColorName()
          ? medal.colorName
          : legacy.fansMedalColorName,
    );
  }
}
