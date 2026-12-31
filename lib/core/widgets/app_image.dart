import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

class AppImage extends StatelessWidget {
  const AppImage(this.url,
      {super.key,
      this.fit = BoxFit.cover,
      this.error = const Icon(Icons.broken_image_outlined)});
  final String url;
  final BoxFit fit;
  final Widget error;

  @override
  Widget build(BuildContext context) => CachedNetworkImage(
        imageUrl: url,
        fit: fit,
        placeholder: (_, __) =>
            const Center(child: CircularProgressIndicator(strokeWidth: 2)),
        errorWidget: (_, __, ___) => Center(child: error),
      );
}