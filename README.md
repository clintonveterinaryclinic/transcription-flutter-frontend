# Transcription Flutter Frontend
Frontend for the transcription project, written in Flutter.

## Getting started
```
git clone --recurse-submodules https://github.com/clintonveterinaryclinic/transcription-flutter-frontend.git
```
Then [generate the Dart code](#protobuf) and run `flutter run`.

Shared protos, env files, Bruno requests and the compose stack are in the `local-dev` submodule. See its README for ports and how to change them.

## Build requirements
The session token is kept in the system's secure storage, which needs:
- Linux: `sudo apt install libsecret-1-dev` to build, and a keyring such as GNOME Keyring or KDE Wallet to run
- Windows: the C++ ATL component of the Visual Studio Build Tools

## Protobuf
The Dart code for the `.proto` files in `local-dev/proto` is generated into `lib/generated`, which is gitignored. Generate it after cloning, and again whenever a `.proto` file changes:
```
dart run tool/apply_proto.dart
```
This needs `protoc` on your `PATH`:
- Ubuntu: `sudo apt install protobuf-compiler`
- macOS: `brew install protobuf`
- Windows: `winget install protobuf`
