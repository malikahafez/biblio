import 'package:flutter/material.dart';

class ImageUploadPicker extends StatelessWidget {
  final String? imageUrl;
  final bool isUploading;
  final bool isCircular;
  final double height;
  final String placeholderLabel;
  final VoidCallback onTap;

  const ImageUploadPicker({
    super.key,
    required this.imageUrl,
    required this.isUploading,
    required this.onTap,
    this.isCircular = false,
    this.height = 150,
    this.placeholderLabel = 'Tap to upload image',
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hasImage = imageUrl != null && imageUrl!.trim().isNotEmpty;

    if (isCircular) {
      return GestureDetector(
        onTap: isUploading ? null : onTap,
        child: Stack(
          alignment: Alignment.bottomRight,
          children: [
            CircleAvatar(
              radius: height / 2,
              backgroundColor: colorScheme.primary.withValues(alpha: 0.16),
              backgroundImage: hasImage ? NetworkImage(imageUrl!) : null,
              child: isUploading
                  ? const CircularProgressIndicator(strokeWidth: 2.5)
                  : (!hasImage
                      ? Icon(
                          Icons.person,
                          size: height * 0.48,
                          color: colorScheme.primary,
                        )
                      : null),
            ),
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: colorScheme.primary,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.camera_alt_outlined,
                size: 16,
                color: colorScheme.onPrimary,
              ),
            ),
          ],
        ),
      );
    }

    return GestureDetector(
      onTap: isUploading ? null : onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: height,
          width: double.infinity,
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: colorScheme.outline.withValues(alpha: 0.35),
            ),
          ),
          child: isUploading
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2.5))
              : (hasImage
                  ? Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.network(
                          imageUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Center(
                            child: Text(placeholderLabel),
                          ),
                        ),
                        Positioned(
                          right: 10,
                          bottom: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.edit_outlined,
                                  size: 14,
                                  color: Colors.white,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'Change cover',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.add_photo_alternate_outlined,
                          size: 32,
                          color: colorScheme.primary,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          placeholderLabel,
                          style: TextStyle(
                            fontSize: 13,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    )),
        ),
      ),
    );
  }
}