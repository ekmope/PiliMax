import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:PiliMax/pilimax/pages/video/video_page_transitions_builder.dart';

void main() {
  testWidgets(
    'held back gesture yields to live content without a progress change',
    (tester) async {
      var needsPoster = true;
      Widget page() => MediaQuery(
        data: const MediaQueryData(),
        child: ExitPosterGate(
          keepPoster: () => needsPoster,
          child: const SizedBox(key: ValueKey('poster')),
        ),
      );
      final poster = find.byKey(const ValueKey('poster'));
      await tester.pumpWidget(page());
      await tester.pump();
      expect(poster, findsOneWidget);
      needsPoster = false;
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();
      expect(poster, findsNothing);
      needsPoster = true;
      await tester.pumpWidget(page());
      expect(poster, findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(page());
      expect(poster, findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );
}
