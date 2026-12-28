import 'package:PiliMax/common/assets.dart';
import 'package:PiliMax/common/style.dart';
import 'package:PiliMax/models/common/image_type.dart';
import 'package:PiliMax/utils/bili_image_thumbnail.dart';
import 'package:PiliMax/utils/extension/num_ext.dart';
import 'package:PiliMax/utils/image_utils.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

class NetworkImgLayer extends StatelessWidget {
  const NetworkImgLayer({
    super.key,
    required this.src,
    required this.width,
    required this.height,
    this.type = .def,
    this.fadeOutDuration = const Duration(milliseconds: 120),
    this.fadeInDuration = const Duration(milliseconds: 120),
    this.quality = 1,
    this.borderRadius = Style.mdRadius,
    this.getPlaceHolder,
    this.fit = .cover,
    this.alignment = .center,
    this.cacheWidth,
    this.clip = true,
    this.useThumbnailSize = false,
    this.color,
    this.colorBlendMode,
  });

  final String? src;
  final double width;
  final double height;
  final ImageType type;
  final Duration fadeOutDuration;
  final Duration fadeInDuration;
  final int quality;
  final BorderRadius borderRadius;
  final ValueGetter<Widget>? getPlaceHolder;
  final BoxFit fit;
  final Alignment alignment;
  final bool? cacheWidth;
  final bool clip;
  final bool useThumbnailSize;
  final Color? color;
  final BlendMode? colorBlendMode;

  static Color? reduceLuxColor = Pref.reduceLuxColor;
  static bool reduce = false;

  @override
  Widget build(BuildContext context) {
    final isEmote = type == ImageType.emote;
    final isAvatar = type == ImageType.avatar;
    if (src?.isNotEmpty == true) {
      Widget child = _buildImage(context, isEmote: isEmote, isAvatar: isAvatar);
      if (!clip || isEmote) {
        return child;
      } else if (isAvatar) {
        return ClipOval(child: child);
      } else {
        return ClipRRect(borderRadius: borderRadius, child: child);
      }
    } else {
      return getPlaceHolder?.call() ??
          _placeholder(context, isEmote: isEmote, isAvatar: isAvatar);
    }
  }

  Widget _buildImage(
    BuildContext context, {
    required bool isEmote,
    required bool isAvatar,
  }) {
    final useCacheWidth = cacheWidth ?? width <= height;
    final thumbnailWidth = useCacheWidth ? width.cacheSize(context) : null;
    final thumbnailHeight = useCacheWidth ? null : height.cacheSize(context);
    var imageUrl = ImageUtils.thumbnailUrl(src, quality);
    if (useThumbnailSize && type == ImageType.def && quality != 100) {
      imageUrl = BiliImageThumbnail.forLayout(
        imageUrl,
        width: thumbnailWidth,
        height: thumbnailHeight,
      );
    }
    return CachedNetworkImage(
      gaplessPlayback: true,
      imageUrl: imageUrl,
      width: width,
      height: height,
      isCacheWidth: useCacheWidth,
      fit: fit,
      alignment: alignment,
      fadeOutDuration: fadeOutDuration,
      fadeInDuration: fadeInDuration,
      filterQuality: FilterQuality.low,
      placeholder: (_, _) =>
          getPlaceHolder?.call() ??
          _placeholder(context, isEmote: isEmote, isAvatar: isAvatar),
      errorBuilder: (_, _, _) =>
          _placeholder(context, isEmote: isEmote, isAvatar: isAvatar),
      colorBlendMode: colorBlendMode ?? (reduce ? BlendMode.modulate : null),
      color: color ?? (reduce ? reduceLuxColor : null),
    );
  }

  Widget _placeholder(
    BuildContext context, {
    required bool isEmote,
    required bool isAvatar,
  }) {
    return Container(
      width: width,
      height: height,
      clipBehavior: !clip || isEmote ? Clip.none : Clip.antiAlias,
      decoration: BoxDecoration(
        shape: clip && isAvatar ? BoxShape.circle : BoxShape.rectangle,
        color: ColorScheme.of(context).onInverseSurface.withValues(alpha: 0.4),
        borderRadius: !clip || isEmote || isAvatar ? null : borderRadius,
      ),
      child: Center(
        child: Image.asset(
          isAvatar ? Assets.avatarPlaceHolder : Assets.loading,
          width: width,
          height: height,
          cacheWidth: width.cacheSize(context),
          colorBlendMode: reduce ? BlendMode.modulate : null,
          color: reduce ? reduceLuxColor : null,
        ),
      ),
    );
  }
}
