// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

/// Rahyar brand logo rendering the official 3D mint-diary & golden crown emblem.
class RahyarLogo extends StatelessWidget {
  const RahyarLogo({this.size = 38, this.showBadge = false, super.key});

  final double size;
  final bool showBadge;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(size * 0.26);
    final img = ClipRRect(
      borderRadius: radius,
      child: Image.asset(
        'assets/icons/rahyar_logo.png',
        width: size,
        height: size,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => Icon(
          Icons.auto_stories_rounded,
          size: size * 0.72,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
    if (!showBadge) return img;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: .22),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: img,
    );
  }
}
