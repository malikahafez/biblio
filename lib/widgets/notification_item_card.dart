import 'package:flutter/material.dart';

class NotificationItemCard extends StatelessWidget {
  final String id;
  final String title;
  final String body;
  final bool isRead;
  final VoidCallback onTap;
  final VoidCallback? onToggleRead;
  final VoidCallback? onDelete;
  final bool compact;

  const NotificationItemCard({
    super.key,
    required this.id,
    required this.title,
    required this.body,
    required this.isRead,
    required this.onTap,
    this.onToggleRead,
    this.onDelete,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: EdgeInsets.symmetric(
          horizontal: 14,
          vertical: compact ? 12 : 14,
        ),
        decoration: BoxDecoration(
          color: isRead ? const Color(0xFFE5E5E5) : const Color(0xFFD2ECE9),
          borderRadius: BorderRadius.circular(12),
          border: isRead
              ? null
              : Border.all(color: const Color(0xFF67B9B1), width: 1.2),
        ),
        child: Row(
          children: [
            if (!isRead)
              Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(right: 10),
                decoration: const BoxDecoration(
                  color: Color(0xFF67B9B1),
                  shape: BoxShape.circle,
                ),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: compact ? 13 : 14,
                      fontWeight: isRead ? FontWeight.w500 : FontWeight.bold,
                      color: const Color(0xFF2B2B2B),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    body,
                    maxLines: compact ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF5F5F5F),
                    ),
                  ),
                ],
              ),
            ),
            if (!compact && (onToggleRead != null || onDelete != null))
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, size: 18, color: Color(0xFF555555)),
                onSelected: (val) {
                  if (val == 'toggle' && onToggleRead != null) onToggleRead!();
                  if (val == 'delete' && onDelete != null) onDelete!();
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'toggle',
                    child: Text(isRead ? 'Mark as unread' : 'Mark as read'),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text('Delete', style: TextStyle(color: Colors.red)),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}