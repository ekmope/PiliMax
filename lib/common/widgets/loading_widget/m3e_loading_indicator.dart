import 'package:material_ui/material_ui.dart';

class M3ELoadingIndicator extends StatelessWidget {
  const M3ELoadingIndicator({
    super.key,
    this.size = const Size.square(40),
    this.color,
  });

  final Size size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return LoadingIndicator(
      polygons: _indeterminatePolygons,
      color: color ?? ColorScheme.of(context).secondaryFixedDim,
      constraints: BoxConstraints.tight(size),
    );
  }
}

final List<RoundedPolygon> _indeterminatePolygons =
    List<RoundedPolygon>.unmodifiable(<RoundedPolygon>[
      MaterialShapes.cookie9Sided,
      MaterialShapes.pentagon,
      MaterialShapes.pill,
      MaterialShapes.sunny,
      MaterialShapes.cookie4Sided,
      MaterialShapes.oval,
      MaterialShapes.softBurst,
    ]);
