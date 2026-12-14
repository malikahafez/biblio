import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;

class FirebaseStorageMediaService {
  static const String _dedicatedFolderName = 'BiblioAppMedia';
  static const int _maxUploadBytes = 5 * 1024 * 1024; // 5 MB image limit
  static const int _maxEpubUploadBytes = 25 * 1024 * 1024; // 25 MB EPUB limit

  final FirebaseStorage _storage;
  final FirebaseAuth _auth;
  final ImagePicker _picker;

  FirebaseStorageMediaService({
    FirebaseStorage? storage,
    FirebaseAuth? auth,
    ImagePicker? picker,
  })  : _storage = storage ?? FirebaseStorage.instance,
        _auth = auth ?? FirebaseAuth.instance,
        _picker = picker ?? ImagePicker();

  String _requireAuthenticatedUid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('User must be signed in to upload media.');
    }
    return uid;
  }

  /// Uploads or overwrites a file in-place at a deterministic Storage path
  /// so files never multiply, and returns its download URL.
  Future<String> _upsertStorageFile({
    required String storagePath,
    required Uint8List bytes,
    required String mimeType,
    int maxBytes = _maxUploadBytes,
    Map<String, String>? customMetadata,
  }) async {
    if (bytes.lengthInBytes > maxBytes) {
      final limitMb = (maxBytes / (1024 * 1024)).round();
      throw ArgumentError('File exceeds the $limitMb MB upload limit.');
    }

    final ref = _storage.ref(storagePath);
    final metadata = SettableMetadata(
      contentType: mimeType,
      cacheControl: 'public, max-age=3600',
      customMetadata: customMetadata,
    );

    await ref.putData(bytes, metadata);
    final downloadUrl = await ref.getDownloadURL();
    return buildDirectViewUrl(downloadUrl);
  }

  /// Appends a cache-busting query parameter to a Firebase Storage download URL
  /// so updated deterministic files refresh immediately in Image.network.
  String buildDirectViewUrl(String downloadUrl) {
    final ts = DateTime.now().millisecondsSinceEpoch;
    final separator = downloadUrl.contains('?') ? '&' : '?';
    return '$downloadUrl${separator}v=$ts';
  }

  /// Picks, compresses (stripping EXIF metadata), and upserts a user's profile avatar.
  Future<String?> pickAndUploadUserProfileImage({
    required String uid,
    ImageSource source = ImageSource.gallery,
  }) async {
    if (uid.isEmpty) return null;
    final currentUid = _requireAuthenticatedUid();
    if (currentUid != uid) {
      throw StateError('Cannot upload an avatar for another user.');
    }

    final XFile? picked = await _picker.pickImage(
      source: source,
      maxWidth: 600,
      maxHeight: 600,
      imageQuality: 85,
    );
    if (picked == null) return null;

    final Uint8List bytes = await picked.readAsBytes();
    final String path = '$_dedicatedFolderName/avatars/avatar_$uid.jpg';

    return _upsertStorageFile(
      storagePath: path,
      bytes: bytes,
      mimeType: 'image/jpeg',
      customMetadata: {'uploadedBy': currentUid},
    );
  }

  /// Picks, compresses, and upserts a book club cover banner in BiblioAppMedia.
  Future<String?> pickAndUploadClubCoverImage({
    required String clubId,
    ImageSource source = ImageSource.gallery,
  }) async {
    if (clubId.isEmpty) return null;
    final currentUid = _requireAuthenticatedUid();

    final XFile? picked = await _picker.pickImage(
      source: source,
      maxWidth: 1200,
      maxHeight: 800,
      imageQuality: 82,
    );
    if (picked == null) return null;

    final Uint8List bytes = await picked.readAsBytes();
    final String path =
        '$_dedicatedFolderName/club_covers/club_cover_$clubId.jpg';

    return _upsertStorageFile(
      storagePath: path,
      bytes: bytes,
      mimeType: 'image/jpeg',
      customMetadata: {
        'uploadedBy': currentUid,
        'clubId': clubId,
      },
    );
  }

  /// Uploads or updates a custom EPUB file in BiblioAppMedia and returns a direct download URL.
  Future<String> uploadCustomEpubFile({
    required String uid,
    required String serialSlug,
    required Uint8List epubBytes,
  }) async {
    final currentUid = _requireAuthenticatedUid();
    if (currentUid != uid) {
      throw StateError('Cannot upload an EPUB for another user.');
    }

    final safeSlug = serialSlug.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final String path =
        '$_dedicatedFolderName/epubs/$uid/epub_${uid}_$safeSlug.epub';

    final ref = _storage.ref(path);
    if (epubBytes.lengthInBytes > _maxEpubUploadBytes) {
      final limitMb = (_maxEpubUploadBytes / (1024 * 1024)).round();
      throw ArgumentError('File exceeds the $limitMb MB upload limit.');
    }

    await ref.putData(
      epubBytes,
      SettableMetadata(
        contentType: 'application/epub+zip',
        customMetadata: {
          'uploadedBy': currentUid,
          'serialSlug': safeSlug,
        },
      ),
    );

    return ref.getDownloadURL();
  }

  /// Encrypts sensitive bytes with AES-GCM-256 and uploads privately to BiblioAppMedia.
  /// Returns the Firebase Storage path (used as [fileId] when downloading).
  Future<String> uploadEncryptedPrivateFile({
    required String fileName,
    required Uint8List plainBytes,
    required String passphrase,
  }) async {
    final currentUid = _requireAuthenticatedUid();

    final algorithm = AesGcm.with256bits();
    final hashAlgo = Sha256();
    final keyHash = await hashAlgo.hash(utf8.encode(passphrase));
    final secretKey = SecretKey(keyHash.bytes);
    final nonce = algorithm.newNonce();

    final secretBox = await algorithm.encrypt(
      plainBytes,
      secretKey: secretKey,
      nonce: nonce,
    );

    final packed = BytesBuilder()
      ..add(secretBox.nonce)
      ..add(secretBox.mac.bytes)
      ..add(secretBox.cipherText);

    final bytes = packed.toBytes();
    if (bytes.lengthInBytes > _maxUploadBytes) {
      final limitMb = (_maxUploadBytes / (1024 * 1024)).round();
      throw ArgumentError('File exceeds the $limitMb MB upload limit.');
    }

    final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final String path = '$_dedicatedFolderName/private/$currentUid/$safeName.enc';

    await _storage.ref(path).putData(
          bytes,
          SettableMetadata(
            contentType: 'application/octet-stream',
            customMetadata: {'uploadedBy': currentUid},
          ),
        );

    return path;
  }

  /// Downloads and decrypts an AES-GCM-256 encrypted file from BiblioAppMedia.
  /// Accepts either a Storage path or a full `https://` download URL in [fileId].
  Future<Uint8List?> downloadEncryptedPrivateFile({
    required String fileId,
    required String passphrase,
  }) async {
    _requireAuthenticatedUid();

    final ref = fileId.startsWith('http')
        ? _storage.refFromURL(fileId)
        : _storage.ref(fileId);

    final Uint8List? packed = await ref.getData(_maxEpubUploadBytes);
    if (packed == null || packed.length < 28) return null;

    final nonce = packed.sublist(0, 12);
    final mac = Mac(packed.sublist(12, 28));
    final cipherText = packed.sublist(28);

    final algorithm = AesGcm.with256bits();
    final keyHash = await Sha256().hash(utf8.encode(passphrase));
    final secretKey = SecretKey(keyHash.bytes);
    final secretBox = SecretBox(cipherText, nonce: nonce, mac: mac);

    final clearBytes = await algorithm.decrypt(secretBox, secretKey: secretKey);
    return Uint8List.fromList(clearBytes);
  }

  /// Downloads a book cover image from an external URL (such as Gutenberg)
  /// and uploads it to Firebase Storage under BiblioAppMedia/book_covers/.
  /// Returns the Firebase Storage download URL, or null if download/upload fails.
  Future<String?> mirrorBookCoverFromUrl({
    required String bookId,
    required String sourceUrl,
    http.Client? httpClient,
  }) async {
    if (bookId.trim().isEmpty || sourceUrl.trim().isEmpty) return null;

    // Skip if already stored in Firebase Storage
    if (sourceUrl.contains('firebasestorage.googleapis.com') ||
        sourceUrl.contains('firebasestorage.app')) {
      return sourceUrl;
    }

    final client = httpClient ?? http.Client();
    try {
      final response = await client
          .get(Uri.parse(sourceUrl.trim()))
          .timeout(const Duration(seconds: 15));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }

      final bytes = response.bodyBytes;
      if (bytes.isEmpty) return null;

      if (bytes.lengthInBytes > _maxUploadBytes) {
        final limitMb = (_maxUploadBytes / (1024 * 1024)).round();
        throw ArgumentError('Cover image exceeds the $limitMb MB upload limit.');
      }

      final contentType = _detectImageContentType(
        headerContentType: response.headers['content-type'],
        url: sourceUrl,
      );
      final ext = contentType == 'image/png'
          ? 'png'
          : contentType == 'image/webp'
              ? 'webp'
              : 'jpg';

      final safeBookId = bookId.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final storagePath =
          '$_dedicatedFolderName/book_covers/book_cover_$safeBookId.$ext';

      final ref = _storage.ref(storagePath);
      await ref.putData(
        bytes,
        SettableMetadata(
          contentType: contentType,
          cacheControl: 'public, max-age=86400',
          customMetadata: {
            'bookId': bookId,
            'sourceUrl': sourceUrl,
          },
        ),
      );

      final downloadUrl = await ref.getDownloadURL();
      return buildDirectViewUrl(downloadUrl);
    } finally {
      if (httpClient == null) {
        client.close();
      }
    }
  }

  String _detectImageContentType({
    String? headerContentType,
    required String url,
  }) {
    final normalizedHeader = (headerContentType ?? '').toLowerCase();
    if (normalizedHeader.startsWith('image/png') || url.toLowerCase().endsWith('.png')) {
      return 'image/png';
    }
    if (normalizedHeader.startsWith('image/webp') || url.toLowerCase().endsWith('.webp')) {
      return 'image/webp';
    }
    return 'image/jpeg';
  }
}