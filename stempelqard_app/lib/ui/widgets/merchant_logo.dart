import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

class MerchantLogo extends StatelessWidget {
  const MerchantLogo({
    super.key,
    required this.name,
    required this.logoUrl,
    required this.size,
    this.shape = BoxShape.rectangle,
    this.borderRadius = 8,
    this.backgroundColor = appCoral,
    this.foregroundColor = appInk,
  });

  final String name;
  final String? logoUrl;
  final double size;
  final BoxShape shape;
  final double borderRadius;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    final url = logoUrl?.trim();
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: backgroundColor,
        shape: shape,
        borderRadius:
            shape == BoxShape.circle
                ? null
                : BorderRadius.circular(borderRadius),
      ),
      child:
          url == null || url.isEmpty
              ? _MerchantLogoFallback(
                name: name,
                foregroundColor: foregroundColor,
              )
              : Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder:
                    (_, __, ___) => _MerchantLogoFallback(
                      name: name,
                      foregroundColor: foregroundColor,
                    ),
              ),
    );
  }
}

class _MerchantLogoFallback extends StatelessWidget {
  const _MerchantLogoFallback({
    required this.name,
    required this.foregroundColor,
  });

  final String name;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        _initials(name),
        maxLines: 1,
        overflow: TextOverflow.clip,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: foregroundColor,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

String _initials(String value) {
  final parts = value
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .toList(growable: false);
  if (parts.isEmpty) {
    return '?';
  }
  if (parts.length == 1) {
    final part = parts.first;
    return part.substring(0, part.length < 2 ? part.length : 2).toUpperCase();
  }
  return parts.take(2).map((part) => part.substring(0, 1)).join().toUpperCase();
}
