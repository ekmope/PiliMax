import 'package:PiliMax/common/widgets/image/opus_gallery_layout.dart';
import 'package:PiliMax/pages/dynamics/widgets/vote_layout.dart';
import 'package:PiliMax/pages/member/widget/profile_layout.dart';
import 'package:PiliMax/pages/setting/setting_layout.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('selectively adapted layouts honor bounded constraints', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 900,
          height: 600,
          child: SettingLayout(
            left: ColoredBox(color: Colors.red),
            right: ColoredBox(color: Colors.blue),
            dividerColor: Colors.black,
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 900,
          height: 600,
          child: ProfileLayout(
            header: SizedBox(height: 135),
            avatar: SizedBox.square(dimension: 80),
            actions: SizedBox(height: 40),
            userInfo: Text('profile'),
            prInfo: Text('info'),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 900,
          height: 600,
          child: VoteLayout(
            left: Text('left'),
            right: Text('right'),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 400,
          child: OpusGalleryLayout(
            width: 640,
            height: 360,
            child: ColoredBox(color: Colors.black),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
