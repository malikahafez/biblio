# Biblio

Biblio is a Flutter application for discovering books, maintaining reading lists,
joining book clubs, sharing discussions, and reading serial publications. It uses
Firebase for authentication and data services, and includes on-device spoiler
detection assets.

## Requirements

- Flutter SDK compatible with the Dart SDK constraint in `pubspec.yaml`
  (`sdk: ^3.13.5`)
- Android Studio or VS Code with the Flutter and Dart extensions
- An Android device/emulator or another supported Flutter target
- A Firebase project
- Firebase CLI for regenerating Firebase configuration or running emulators
- Node.js 24 and npm for the Firebase Functions package

Verify the local toolchain:

```bash
flutter --version
flutter doctor
dart --version
firebase --version
node --version
npm --version
```

## Installation

1. Clone the repository and open a terminal in the project root.
2. Install Flutter packages:

   ```bash
   flutter pub get
   ```

3. Install Firebase Functions dependencies if you will use or modify Cloud
   Functions:

   ```bash
   cd functions
   npm install
   cd ..
   ```

4. Connect a device or start an emulator:

   ```bash
   flutter devices
   flutter emulators
   ```

## Firebase Configuration

The app initializes Firebase from `lib/firebase_options.dart`. Android also uses
`android/app/google-services.json`.

### Use your own Firebase project

1. Create or select a Firebase project in the Firebase Console.
2. Enable the Firebase services used by the app:
   - Authentication
   - Cloud Firestore
   - Cloud Storage
   - Cloud Messaging
3. For email/password sign-in, enable the **Email/Password** provider in
   Firebase Authentication.
4. If Google sign-in is needed, enable the Google provider and configure the
   platform-specific OAuth settings.
5. Install the FlutterFire CLI and configure this app:

   ```bash
   dart pub global activate flutterfire_cli
   flutterfire configure --project=<YOUR_FIREBASE_PROJECT_ID>
   ```

   This may regenerate `lib/firebase_options.dart` and platform configuration
   files. Review the changes before committing them.

Firestore, Storage, and Functions configuration is defined through
`firebase.json`, `firestore.rules`, `firestore.indexes.json`, and
`storage.rules` when those rule files are present in the project.

For Android Google sign-in, add the development SHA-1 and SHA-256 fingerprints
of your signing certificates to the Android app in Firebase Console. Download
the updated `google-services.json` only through the Firebase Console or
FlutterFire CLI.

### Secrets and local configuration

Never commit service-account keys, private API keys, passwords, OAuth client
secrets, or Firebase Admin credentials. `.env` is ignored by Git, but this app
does not currently read `.env` through a Dart dotenv package.

If you add environment-based configuration, use a public compile-time mechanism
only for non-sensitive values and keep credentials outside the client app.
Firebase client configuration is project configuration rather than an
authentication secret, but private credentials and signing keys must never be
placed in Dart, assets, or source-controlled configuration files.

For Firebase Functions local secrets, use the Firebase CLI secret manager rather
than committing secret values:

```bash
firebase use --add
firebase functions:secrets:set <SECRET_NAME>
```

## Running the App

Run on an available device:

```bash
flutter run
```

Choose a target explicitly:

```bash
flutter run -d windows
flutter run -d chrome
flutter run -d android
```

For Android, custom scheme deep links can be tested through ADB:

```bash
adb shell am start -a android.intent.action.VIEW -d "biblio://join/BIBLIO2026"
adb shell am start -a android.intent.action.VIEW -d "biblio://book/gutendex_84"
adb shell am start -a android.intent.action.VIEW -d "biblio://tbr?uid=<USER_ID>&listId=<LIST_ID>"
```

Do not place real user IDs or credentials in committed scripts or documentation.

## Firebase Emulators

To start the configured Firebase Functions emulator:

```bash
firebase emulators:start
```

To serve Functions only:

```bash
cd functions
npm run serve
```

Emulator host configuration in the Flutter app must be implemented explicitly
before local development if emulator routing is required; the app does not
currently switch Firebase services to emulator hosts automatically.

## Testing and Quality Checks

Run static analysis:

```bash
flutter analyze
```

Run Flutter tests:

```bash
flutter test
```

The repository does not currently contain a standard `test/` directory, so
`flutter test` reports that no tests were found until Flutter tests are added
there. Add widget or unit tests under `test/` and use targeted runs as the suite
grows, for example:

```bash
flutter test test/<test_file>.dart
```

Run tests in coverage mode:

```bash
flutter test --coverage
```

Run the Cloud Functions lint check:

```bash
cd functions
npm run lint
```

Before submitting a change, also build the target you changed:

```bash
flutter build apk
flutter build web
```

Use the most relevant build command for the target platform; building
platform-specific releases may require additional SDK and signing setup.
