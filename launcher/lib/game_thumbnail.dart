import 'dart:io';

import 'package:flutter/material.dart';

class GameThumbnail extends StatelessWidget {
  const GameThumbnail({super.key, this.url, this.path, required this.iconSize});

  final String? url;
  final String? path;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    Widget fallback() => Center(
      child: Icon(
        Icons.sports_esports_rounded,
        size: iconSize,
        color: const Color(0xFF1C1C1E).withValues(alpha: 0.2),
      ),
    );
    Widget remoteOrFallback() {
      if (url == null || url!.isEmpty) return fallback();
      return Image.network(
        url!,
        fit: BoxFit.cover,
        errorBuilder: (_, error, stackTrace) => fallback(),
      );
    }

    if (path != null && path!.isNotEmpty) {
      return Image.file(
        File(path!),
        fit: BoxFit.cover,
        errorBuilder: (_, error, stackTrace) => remoteOrFallback(),
      );
    }
    return remoteOrFallback();
  }
}
