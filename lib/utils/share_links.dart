import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class BiblioShareLinks {
  static String buildTbrShareLink({
    required String ownerUid,
    required String listId,
  }) {
    return 'https://biblio.app/tbr?uid=$ownerUid&listId=$listId';
  }

  static Future copyTbrShareLink({
    required BuildContext context,
    required String ownerUid,
    required String listId,
    String? listName,
  }) async {
    final link = buildTbrShareLink(ownerUid: ownerUid, listId: listId);
    await Clipboard.setData(ClipboardData(text: link));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            listName != null && listName.isNotEmpty
                ? 'Copied link for "$listName": $link'
                : 'TBR link copied: $link',
          ),
        ),
      );
    }
  }

  static Map? parseTbrUri(Uri uri) {
    final segments = uri.pathSegments;
    final isTbrPath = uri.host == 'tbr' ||
        (segments.isNotEmpty && segments.first == 'tbr');
    if (!isTbrPath) return null;

    String? ownerUid = uri.queryParameters['uid'];
    String? listId = uri.queryParameters['listId'];

    // Also support /tbr/:uid/:listId path style
    if ((ownerUid == null || ownerUid.isEmpty) && segments.length >= 2) {
      ownerUid = segments[1];
    }
    if ((listId == null || listId.isEmpty) && segments.length >= 3) {
      listId = segments[2];
    }

    if (ownerUid == null ||
        ownerUid.isEmpty ||
        listId == null ||
        listId.isEmpty) {
      return null;
    }

    return {'uid': ownerUid, 'listId': listId};
  }
}