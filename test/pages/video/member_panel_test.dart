import 'dart:async';

import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/models/member/info.dart';
import 'package:PiliMax/models_new/space/space_archive/data.dart';
import 'package:PiliMax/pages/video/controller.dart';
import 'package:PiliMax/pages/video/introduction/ugc/controller.dart';
import 'package:PiliMax/pages/video/member/controller.dart';
import 'package:PiliMax/pages/video/member/view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class FakeVideo extends GetxController implements VideoDetailController {
  @override
  final String heroTag = 'test-tag';
  @override
  int aid = 777;
  @override
  String bvid = 'this-video';
  @override
  final RxInt cid = 22.obs;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class FakeIntro implements UgcIntroController {
  @override
  final RxInt cid = 22.obs;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class ExistingMember extends HorizontalMemberPageController {
  ExistingMember() : super(mid: 10, currAid: '666');
  @override
  void onInit() {}
  @override
  Future<void> getUserInfo() async {}
  @override
  Future<void> queryData([bool isRefresh = true]) async {}
}

class DelayedMember extends HorizontalMemberPageController {
  DelayedMember() : super(mid: 10, currAid: '666');
  final profiles = <Completer<LoadingState<MemberInfoModel>>>[];
  final archives = <Completer<LoadingState<SpaceArchiveData>>>[];
  @override
  Future<LoadingState<MemberInfoModel>> fetchProfile(int author) {
    final c = Completer<LoadingState<MemberInfoModel>>();
    profiles.add(c);
    return c.future;
  }

  @override
  Future<LoadingState<SpaceArchiveData>> customGetData() {
    final c = Completer<LoadingState<SpaceArchiveData>>();
    archives.add(c);
    return c.future;
  }

  @override
  Future<void> getMemberStat() async {}
  @override
  Future<void> getMemberView() async {}
}

void main() {
  setUp(() {
    Get.testMode = true;
  });
  tearDown(() {
    Get.reset();
  });
  testWidgets(
    'reopening the panel and updating an existing page use the current author and aid',
    (tester) async {
      final video = FakeVideo();
      final saved = Get.put<HorizontalMemberPageController>(
        ExistingMember(),
        tag: video.heroTag,
      );
      Future<void> show(int mid) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HorizontalMemberPage(
              mid: mid,
              videoDetailController: video,
              ugcIntroController: FakeIntro(),
            ),
          ),
        ),
      );
      await show(20);
      expect([saved.mid, saved.currAid], [20, '777']);
      video
        ..aid = 888
        ..bvid = 'next';
      await show(20);
      expect([saved.mid, saved.currAid], [20, '888']);
      video
        ..aid = 999
        ..bvid = 'third';
      await show(30);
      expect([saved.mid, saved.currAid], [30, '999']);
      expect(tester.takeException(), isNull);
    },
  );
  test('late author and archive responses cannot overwrite current data or release a new load', () async {
    final c = DelayedMember();
    addTearDown(c.onClose);
    final profileA = c.getUserInfo();
    final archiveA = c.queryData();
    c.userStat['follower'] = 40;
    c.bindVideo(author: 20, aid: '777');
    expect(c.userStat, isEmpty);
    c.profiles.last.complete(Success(MemberInfoModel(mid: 20)));
    c.profiles.first.complete(Success(MemberInfoModel(mid: 10)));
    c.archives.first.complete(Success(SpaceArchiveData(count: 9)));
    await Future.wait([profileA, archiveA]);
    expect(c.userState.value.data.mid, 20);
    expect(c.count, isNull);
    expect(c.isLoading, isTrue);
    c.bindVideo(author: 20, aid: '888');
    expect(c.profiles, hasLength(2));
    c.archives.last.complete(
      Success(SpaceArchiveData(count: 33, hasNext: false)),
    );
    c.archives[1].complete(const Error('late'));
    await Future<void>.delayed(Duration.zero);
    expect(c.loadingState.value.isSuccess, isTrue);
    expect(c.count, 33);
    expect(c.hasNext, isFalse);
    expect(c.isLoading, isFalse);
    expect(c.currAid, '888');
  });
}
