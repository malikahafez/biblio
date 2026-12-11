import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:googleapis/drive/v3.dart' as g_api;
import 'package:googleapis_auth/googleapis_auth.dart' as g_auth;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

class _GoogleAuthClient extends http.BaseClient {
  final http.Client _baseClient;
  final Map<String, String> _headers;

  _GoogleAuthClient(this._baseClient, this._headers);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.addAll(_headers);
    return _baseClient.send(request);
  }

  @override
  void close() {
    _baseClient.close();
    super.close();
  }
}

class GoogleDriveMediaService {
  static const String _dedicatedFolderName = 'BiblioAppMedia';
  static const String _folderMime = 'application/vnd.google-apps.folder';
  static const int _maxUploadBytes = 5 * 1024 * 1024; // 5 MB image limit
  static const int _maxEpubUploadBytes = 25 * 1024 * 1024; // 25 MB EPUB limit

  final GoogleSignIn _googleSignIn;
  final ImagePicker _picker;
  String? _cachedFolderId;

  GoogleDriveMediaService({GoogleSignIn? googleSignIn, ImagePicker? picker})
      : _googleSignIn = googleSignIn ??
            GoogleSignIn.standard(
              scopes: <String>[g_api.DriveApi.driveFileScope],
            ),
        _picker = picker ?? ImagePicker();

  /// Authenticates with Google Drive using drive.file scope and returns an authorized DriveApi client.
  Future<g_api.DriveApi> _getDriveApi() async {
    GoogleSignInAccount? account =
        _googleSignIn.currentUser ?? await _googleSignIn.signInSilently();
    account ??= await _googleSignIn.signIn();
    if (account == null) {
      throw StateError('Google Drive sign-in was cancelled by the user.');
    }

    final bool hasScope = await _googleSignIn.requestScopes(<String>[
      g_api.DriveApi.driveFileScope,
    ]);
    if (!hasScope) {
      throw StateError('Google Drive file permission was not granted.');
    }

    final GoogleSignInAuthentication auth = await account.authentication;
    final String? accessToken = auth.accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      throw StateError('Unable to obtain a valid Google Drive access token.');
    }

    final g_auth.AccessCredentials credentials = g_auth.AccessCredentials(
      g_auth.AccessToken(
        'Bearer',
        accessToken,
        DateTime.now().toUtc().add(const Duration(minutes: 55)),
      ),
      null,
      <String>[g_api.DriveApi.driveFileScope],
    );

    final http.Client baseAuthClient = g_auth.authenticatedClient(
      http.Client(),
      credentials,
    );
    final Map<String, String> authHeaders = await account.authHeaders;
    final _GoogleAuthClient headerClient = _GoogleAuthClient(
      baseAuthClient,
      authHeaders,
    );

    return g_api.DriveApi(headerClient);
  }

  /// Finds or creates the single dedicated 'BiblioAppMedia' folder without duplicating it.
  Future<String> _ensureDedicatedFolder(g_api.DriveApi driveApi) async {
    if (_cachedFolderId != null && _cachedFolderId!.isNotEmpty) {
      try {
        final g_api.File existing = await driveApi.files.get(
          _cachedFolderId!,
          $fields: 'id, trashed',
        ) as g_api.File;
        if (existing.id != null && existing.trashed != true) {
          return existing.id!;
        }
      } catch (_) {
        _cachedFolderId = null;
      }
    }

    final g_api.FileList found = await driveApi.files.list(
      q: "name = '$_dedicatedFolderName' and mimeType = '$_folderMime' and trashed = false",
      spaces: 'drive',
      orderBy: 'createdTime asc',
      $fields: 'files(id, name)',
    );

    final List<g_api.File> folders = found.files ?? <g_api.File>[];
    if (folders.isNotEmpty && folders.first.id != null) {
      _cachedFolderId = folders.first.id!;
      for (int i = 1; i < folders.length; i++) {
        final dupId = folders[i].id;
        if (dupId != null) {
          unawaited(driveApi.files.delete(dupId));
        }
      }
      return _cachedFolderId!;
    }

    final g_api.File folderMetadata = g_api.File()
      ..name = _dedicatedFolderName
      ..mimeType = _folderMime;

    final g_api.File created = await driveApi.files.create(
      folderMetadata,
      $fields: 'id',
    );
    if (created.id == null) {
      throw StateError('Failed to create $_dedicatedFolderName folder.');
    }

    _cachedFolderId = created.id!;
    return _cachedFolderId!;
  }

  /// Uploads or updates a file in-place by deterministic name so files never multiply.
  Future<String> _upsertDriveFile({
    required g_api.DriveApi driveApi,
    required String folderId,
    required String deterministicFileName,
    required Uint8List bytes,
    required String mimeType,
    required bool makePubliclyReadable,
    int maxBytes = _maxUploadBytes,
  }) async {
    if (bytes.lengthInBytes > maxBytes) {
      final limitMb = (maxBytes / (1024 * 1024)).round();
      throw ArgumentError('File exceeds the $limitMb MB upload limit.');
    }

    final String safeName = deterministicFileName.replaceAll("'", "\\'");
    final g_api.FileList existingList = await driveApi.files.list(
      q: "name = '$safeName' and '$folderId' in parents and trashed = false",
      spaces: 'drive',
      orderBy: 'modifiedTime desc',
      $fields: 'files(id, name)',
    );

    final List<g_api.File> matches = existingList.files ?? <g_api.File>[];
    final g_api.Media media = g_api.Media(
      Stream<List<int>>.value(bytes),
      bytes.lengthInBytes,
      contentType: mimeType,
    );

    late final String fileId;
    if (matches.isNotEmpty && matches.first.id != null) {
      fileId = matches.first.id!;
      final g_api.File updateMeta = g_api.File()
        ..name = deterministicFileName
        ..mimeType = mimeType;

      await driveApi.files.update(
        updateMeta,
        fileId,
        uploadMedia: media,
        $fields: 'id',
      );

      for (int i = 1; i < matches.length; i++) {
        final dupId = matches[i].id;
        if (dupId != null) {
          unawaited(driveApi.files.delete(dupId));
        }
      }
    } else {
      final g_api.File createMeta = g_api.File()
        ..name = deterministicFileName
        ..mimeType = mimeType
        ..parents = <String>[folderId];

      final g_api.File created = await driveApi.files.create(
        createMeta,
        uploadMedia: media,
        $fields: 'id',
      );
      if (created.id == null) {
        throw StateError('Drive file creation returned a null ID.');
      }
      fileId = created.id!;
    }

    if (makePubliclyReadable) {
      final g_api.Permission permission = g_api.Permission()
        ..type = 'anyone'
        ..role = 'reader';
      await driveApi.permissions.create(permission, fileId);
    }

    return fileId;
  }

  /// Builds a direct image URL usable in Flutter's Image.network / NetworkImage.
  String buildDirectViewUrl(String fileId) {
    final ts = DateTime.now().millisecondsSinceEpoch;
    return 'https://drive.google.com/uc?export=view&id=$fileId&v=$ts';
  }

  /// Picks, compresses (stripping EXIF metadata), and upserts a user's profile avatar.
  Future<String?> pickAndUploadUserProfileImage({
    required String uid,
    ImageSource source = ImageSource.gallery,
  }) async {
    if (uid.isEmpty) return null;
    final XFile? picked = await _picker.pickImage(
      source: source,
      maxWidth: 600,
      maxHeight: 600,
      imageQuality: 85,
    );
    if (picked == null) return null;

    final Uint8List bytes = await picked.readAsBytes();
    final g_api.DriveApi driveApi = await _getDriveApi();
    final String folderId = await _ensureDedicatedFolder(driveApi);

    final String fileId = await _upsertDriveFile(
      driveApi: driveApi,
      folderId: folderId,
      deterministicFileName: 'avatar_$uid.jpg',
      bytes: bytes,
      mimeType: 'image/jpeg',
      makePubliclyReadable: true,
    );

    return buildDirectViewUrl(fileId);
  }

  /// Picks, compresses, and upserts a book club cover banner in BiblioAppMedia.
  Future<String?> pickAndUploadClubCoverImage({
    required String clubId,
    ImageSource source = ImageSource.gallery,
  }) async {
    if (clubId.isEmpty) return null;
    final XFile? picked = await _picker.pickImage(
      source: source,
      maxWidth: 1200,
      maxHeight: 800,
      imageQuality: 82,
    );
    if (picked == null) return null;

    final Uint8List bytes = await picked.readAsBytes();
    final g_api.DriveApi driveApi = await _getDriveApi();
    final String folderId = await _ensureDedicatedFolder(driveApi);

    final String fileId = await _upsertDriveFile(
      driveApi: driveApi,
      folderId: folderId,
      deterministicFileName: 'club_cover_$clubId.jpg',
      bytes: bytes,
      mimeType: 'image/jpeg',
      makePubliclyReadable: true,
    );

    return buildDirectViewUrl(fileId);
  }

  /// Uploads or updates a custom EPUB file in BiblioAppMedia and returns a direct download URL.
  Future<String> uploadCustomEpubFile({
    required String uid,
    required String serialSlug,
    required Uint8List epubBytes,
  }) async {
    final g_api.DriveApi driveApi = await _getDriveApi();
    final String folderId = await _ensureDedicatedFolder(driveApi);
    final String fileId = await _upsertDriveFile(
      driveApi: driveApi,
      folderId: folderId,
      deterministicFileName: 'epub_${uid}_$serialSlug.epub',
      bytes: epubBytes,
      mimeType: 'application/epub+zip',
      makePubliclyReadable: false,
      maxBytes: _maxEpubUploadBytes,
    );

    return 'https://drive.google.com/uc?export=download&id=$fileId';
  }

  /// Encrypts sensitive bytes with AES-GCM-256 and uploads privately to BiblioAppMedia.
  Future<String> uploadEncryptedPrivateFile({
    required String fileName,
    required Uint8List plainBytes,
    required String passphrase,
  }) async {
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

    final g_api.DriveApi driveApi = await _getDriveApi();
    final String folderId = await _ensureDedicatedFolder(driveApi);

    return await _upsertDriveFile(
      driveApi: driveApi,
      folderId: folderId,
      deterministicFileName: '$fileName.enc',
      bytes: packed.toBytes(),
      mimeType: 'application/octet-stream',
      makePubliclyReadable: false,
    );
  }

  /// Downloads and decrypts an AES-GCM-256 encrypted file from BiblioAppMedia.
  Future<Uint8List?> downloadEncryptedPrivateFile({
    required String fileId,
    required String passphrase,
  }) async {
    final g_api.DriveApi driveApi = await _getDriveApi();
    final Object? response = await driveApi.files.get(
      fileId,
      downloadOptions: g_api.DownloadOptions.fullMedia,
    );
    if (response is! g_api.Media) return null;

    final builder = BytesBuilder();
    await for (final chunk in response.stream) {
      builder.add(chunk);
    }

    final Uint8List packed = builder.toBytes();
    if (packed.length < 28) return null;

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
}