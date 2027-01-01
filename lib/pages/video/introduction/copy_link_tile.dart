import 'package:PiliMax/common/widgets/button/icon_button.dart';
import 'package:PiliMax/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class CopyVideoLinkTile extends StatelessWidget {
  const CopyVideoLinkTile({
    super.key,
    required this.videoUrl,
    required this.playedTimePos,
  });

  final String videoUrl;
  final String playedTimePos;

  @override
  Widget build(BuildContext context) => ListTile(
    dense: true,
    title: const Text('复制链接', style: TextStyle(fontSize: 14)),
    onTap: () {
      Get.back();
      Utils.copyText(videoUrl);
    },
    trailing: playedTimePos.isNotEmpty
        ? iconButton(
            tooltip: '精确分享',
            icon: const Icon(Icons.timer_outlined),
            onPressed: () {
              Get.back();
              Utils.copyText('$videoUrl$playedTimePos');
            },
          )
        : null,
  );
}
