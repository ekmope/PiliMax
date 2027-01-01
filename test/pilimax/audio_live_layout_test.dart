import 'package:PiliMax/pages/audio/audio_layout.dart';
import 'package:PiliMax/pages/live_room/widgets/live_player_layout.dart';
import 'package:PiliMax/pages/live_room/widgets/live_room_layout.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('audio layout places portrait controls below the info panel', (
    tester,
  ) async {
    const infoKey = ValueKey('audio-info');
    const controlsKey = ValueKey('audio-controls');
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 300,
            height: 600,
            child: AudioLayout(
              info: ColoredBox(key: infoKey, color: Color(0xFF000000)),
              controls: SizedBox(
                key: controlsKey,
                height: 120,
                child: ColoredBox(color: Color(0xFFFFFFFF)),
              ),
            ),
          ),
        ),
      ),
    );

    expect(tester.getTopLeft(find.byKey(infoKey)).dy, 0);
    expect(tester.getTopLeft(find.byKey(controlsKey)).dy, 480);
  });

  testWidgets('live player layout updates the superchat width and inset', (
    tester,
  ) async {
    const superChatKey = ValueKey('live-superchat');

    Widget buildLayout({required double width, required double paddingLeft}) {
      return Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 600,
            height: 400,
            child: LivePlayerLayout(
              superChatWidth: width,
              paddingLeft: paddingLeft,
              player: const ColoredBox(color: Color(0xFF000000)),
              superChat: const SizedBox(
                key: superChatKey,
                height: 60,
                child: ColoredBox(color: Color(0xFFFFFFFF)),
              ),
            ),
          ),
        ),
      );
    }

    await tester.pumpWidget(buildLayout(width: 150, paddingLeft: 10));
    expect(tester.getSize(find.byKey(superChatKey)).width, 150);
    double relativeInset() =>
        tester.getTopLeft(find.byKey(superChatKey)).dx -
        tester.getTopLeft(find.byType(LivePlayerLayout)).dx;
    expect(relativeInset(), 35);

    await tester.pumpWidget(buildLayout(width: 220, paddingLeft: 30));
    expect(tester.getSize(find.byKey(superChatKey)).width, 220);
    expect(relativeInset(), 55);

    await tester.pumpWidget(buildLayout(width: 220, paddingLeft: 45));
    expect(relativeInset(), 70);
  });

  testWidgets('live fullscreen layout omits hidden chat from semantics', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          width: 400,
          height: 800,
          child: LiveRoomLayout(
            padding: EdgeInsets.zero,
            isVertical: true,
            isPortrait: true,
            isFullScreen: true,
            hasExternalAppBar: true,
            appBar: const SizedBox.shrink(),
            background: const SizedBox.expand(),
            player: Semantics(
              label: 'visible live player',
              child: const ColoredBox(color: Color(0xFF000000)),
            ),
            chat: Semantics(
              label: 'hidden live chat',
              child: const ColoredBox(color: Color(0xFFFFFFFF)),
            ),
            input: const SizedBox.shrink(),
          ),
        ),
      ),
    );

    expect(find.bySemanticsLabel('visible live player'), findsOneWidget);
    expect(find.bySemanticsLabel('hidden live chat'), findsNothing);
    semantics.dispose();
  });
}
