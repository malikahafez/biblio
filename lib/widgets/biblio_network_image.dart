import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class BiblioNetworkImage extends StatelessWidget {
  final String? imageUrl;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final IconData fallbackIcon;
  final String? fallbackLabel;

  const BiblioNetworkImage({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.fallbackIcon = Icons.menu_book_rounded,
    this.fallbackLabel,
  });

  bool get _hasValidUrl {
    final trimmed = imageUrl?.trim() ?? '';
    if (trimmed.isEmpty) return false;
    final uri = Uri.tryParse(trimmed);
    return uri != null &&
        uri.hasScheme &&
        (uri.scheme == 'https' || uri.scheme == 'http');
  }

  Widget _buildPlaceholder(BuildContext context, {bool isLoading = false}) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: borderRadius ?? BorderRadius.circular(12),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Center(
        child: isLoading
            ? SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: colorScheme.primary,
                ),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    fallbackIcon,
                    color: colors.textMuted,
                    size: 28,
                  ),
                  if (fallbackLabel != null && fallbackLabel!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        fallbackLabel!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          color: colors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final content = _hasValidUrl
        ? Image.network(
            imageUrl!.trim(),
            width: width,
            height: height,
            fit: fit,
            loadingBuilder: (context, child, loadingProgress) {
              if (loadingProgress == null) return child;
              return _buildPlaceholder(context, isLoading: true);
            },
            errorBuilder: (context, error, stackTrace) {
              return _buildPlaceholder(context, isLoading: false);
            },
          )
        : _buildPlaceholder(context, isLoading: false);

    if (borderRadius != null) {
      return ClipRRect(
        borderRadius: borderRadius!,
        child: content,
      );
    }
    return content;
  }
}

class BiblioAvatarImage extends StatelessWidget {
  final String? imageUrl;
  final double radius;
  final String? fallbackText;

  const BiblioAvatarImage({
    super.key,
    required this.imageUrl,
    this.radius = 16,
    this.fallbackText,
  });

  bool get _hasValidUrl {
    final trimmed = imageUrl?.trim() ?? '';
    if (trimmed.isEmpty) return false;
    final uri = Uri.tryParse(trimmed);
    return uri != null &&
        uri.hasScheme &&
        (uri.scheme == 'https' || uri.scheme == 'http');
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final initial = (fallbackText != null && fallbackText!.trim().isNotEmpty)
        ? fallbackText!.trim()[0].toUpperCase()
        : null;

    Widget fallbackChild() {
      if (initial != null) {
        return Text(
          initial,
          style: TextStyle(
            fontSize: radius * 0.85,
            fontWeight: FontWeight.w600,
            color: colorScheme.primary,
          ),
        );
      }
      return Icon(
        Icons.person_rounded,
        size: radius * 1.15,
        color: colorScheme.onSurface,
      );
    }

    if (!_hasValidUrl) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: colorScheme.primary.withValues(alpha: 0.18),
        child: fallbackChild(),
      );
    }

    return ClipOval(
      child: SizedBox(
        width: radius * 2,
        height: radius * 2,
        child: Image.network(
          imageUrl!.trim(),
          width: radius * 2,
          height: radius * 2,
          fit: BoxFit.cover,
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) return child;
            return ColoredBox(
              color: colorScheme.primary.withValues(alpha: 0.12),
              child: Center(
                child: SizedBox(
                  width: radius * 0.8,
                  height: radius * 0.8,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    color: colorScheme.primary,
                  ),
                ),
              ),
            );
          },
          errorBuilder: (context, error, stackTrace) {
            return ColoredBox(
              color: colorScheme.primary.withValues(alpha: 0.18),
              child: Center(child: fallbackChild()),
            );
          },
        ),
      ),
    );
  }
}