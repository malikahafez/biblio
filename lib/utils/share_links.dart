import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class BiblioShareLinks {
  static const String webOrigin = 'https://biblio.app';

  static String buildBookShareLink(String bookId) {
    return '$webOrigin/book/$bookId';
  }

  static String buildTbrShareLink({
    required String ownerUid,
    required String listId,
  }) {
    return '$webOrigin/tbr?uid=$ownerUid&listId=$listId';
  }

  static String buildClubInviteLink({
    required String clubId,
    String? inviteCode,
  }) {
    final code = (inviteCode ?? '').trim();
    if (code.isNotEmpty) {
      return '$webOrigin/club/$clubId?code=$code';
    }
    return '$webOrigin/club/$clubId';
  }

  static Future copyLink({
    required BuildContext context,
    required String url,
    required String label,
  }) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$label copied: $url')));
    }
  }

  static Future copyTbrShareLink({
    required BuildContext context,
    required String ownerUid,
    required String listId,
    String? listName,
  }) {
    final link = buildTbrShareLink(ownerUid: ownerUid, listId: listId);
    final label = (listName != null && listName.isNotEmpty)
        ? 'Link for "$listName"'
        : 'TBR link';
    return copyLink(context: context, url: link, label: label);
  }

  /// Normalizes incoming `biblio://...` or `https://biblio.app/...` URIs into
  /// an internal GoRouter path + query string.
  static String? normalizeIncomingUriToRoute(Uri uri) {
    final host = uri.host.toLowerCase();
    final segments = uri.pathSegments;
    final query = uri.query.isNotEmpty ? '?${uri.query}' : '';

    // 1. Custom scheme: biblio://book/<id>, biblio://club/<id>, biblio://join/<code>, biblio://tbr
    if (uri.scheme == 'biblio') {
      if (host == 'book' && segments.isNotEmpty) {
        return '/book/${segments.first}$query';
      }
      if ((host == 'club' || host == 'clubs') && segments.isNotEmpty) {
        return '/club/${segments.first}$query';
      }
      if (host == 'join') {
        if (segments.isNotEmpty) {
          return '/join/${segments.first}$query';
        }
        return '/join$query';
      }
      if (host == 'tbr') {
        final suffix = segments.isNotEmpty ? '/${segments.join('/')}' : '';
        return '/tbr$suffix$query';
      }
    }

    // 2. External HTTPS/HTTP app links (https://biblio.app/...).
    // Ignore internal GoRouter paths where scheme and host are empty.
    final isBiblioWebLink =
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        (host == 'biblio.app' || host == 'www.biblio.app');
    if (!isBiblioWebLink || segments.isEmpty) return null;

    final first = segments.first.toLowerCase();

    if (first == 'book' && segments.length == 2) {
      return '/book/${segments[1]}$query';
    }
    if ((first == 'club' || first == 'clubs') &&
        segments.length == 2 &&
        segments[1] != 'create') {
      return '/club/${segments[1]}$query';
    }
    if (first == 'join') {
      if (segments.length >= 2) {
        return '/join/${segments[1]}$query';
      }
      return '/join$query';
    }
    if (first == 'tbr') {
      return '${uri.path}$query';
    }

    return null;
  }

  static Map? parseTbrUri(Uri uri) {
    final segments = uri.pathSegments;
    final isTbrPath =
        uri.host == 'tbr' || (segments.isNotEmpty && segments.first == 'tbr');
    if (!isTbrPath) return null;

    String? ownerUid = uri.queryParameters['uid'];
    String? listId = uri.queryParameters['listId'];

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
