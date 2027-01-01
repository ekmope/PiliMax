import 'package:PiliMax/utils/extension/theme_ext.dart';
import 'package:material_ui/material_ui.dart';

class ResumeLiveVideoButton extends StatelessWidget {
  const ResumeLiveVideoButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    style: FilledButton.styleFrom(
      backgroundColor: Colors.white,
      foregroundColor: Colors.black,
      padding: const EdgeInsets.symmetric(
        horizontal: 22,
        vertical: 14,
      ),
      textStyle: TextStyle(
        fontSize: 16,
        fontWeight: Theme.of(context).bold,
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(6)),
        side: BorderSide(color: Colors.white, width: 1.2),
      ),
    ),
    onPressed: onPressed,
    icon: const Icon(Icons.live_tv),
    label: const Text('播放画面'),
  );
}
