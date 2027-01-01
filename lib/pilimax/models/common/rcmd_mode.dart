import 'package:PiliMax/models/common/enum_with_label.dart';

enum RcmdMode with EnumWithLabel {
  app('App端推荐'),
  web('Web端推荐'),
  merged('App+Web 合并'),
  desktop('PC端推荐'),
  ;

  bool get includesApp => this == app || this == merged;

  @override
  final String label;
  const RcmdMode(this.label);
}
