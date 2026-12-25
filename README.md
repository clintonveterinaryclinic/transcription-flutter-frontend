# Transcription Flutter Frontend
Frontend for the transcription project, written in Flutter.

## Getting started
```
git clone --recurse-submodules https://github.com/clintonveterinaryclinic/transcription-flutter-frontend.git
```
Then [generate the Dart code](#protobuf) and run `flutter run`. You also need a running [server](https://github.com/clintonveterinaryclinic/transcription-server). In development, log in to `localhost:8081` as `admin` with the password `password`.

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
It skips `cvc/transcription/backend`, because those requests are only between our servers.

This needs `protoc` on your `PATH`:
- Ubuntu: `sudo apt install protobuf-compiler`
- macOS: `brew install protobuf`
- Windows: `winget install protobuf`

## What's in it
| Page | Who sees it | What it does |
| --- | --- | --- |
| Login | Logged out | Logs in to a server with a username or a user code |
| Transcription | Everyone | Empty for now |
| Profile | Everyone | Your details, which update by themselves. Edit them, or log out. |
| Admin | Admins | Search for users in every state, add new ones, and open their page |
| User | Whoever can search | Someone's details. Admins can also change their state, privileges, details, and password, and reset their password attempts. |

Staff and doctors are allowed to search for users too, but only the Admin menu opens the search. Rooms and microphone servers don't have a page yet.

Hiding a menu or button is only for looks. The server checks the privileges for every request.

### Servers
| You type | It connects to |
| --- | --- |
| `clinic.local` | Port 8081, without TLS |
| `clinic.local:9000` | That port, without TLS |
| `https://transcription.example.com` | Port 443, with TLS |

Without `https://`, passwords and session tokens aren't encrypted. Only do that in development.

### Sessions
The server and session token are saved, so you stay logged in after closing the app. If the server ends the session, for example because an admin disabled you, the app goes back to the login page right away. If the connection is lost, it tries again every 5 seconds.

## Project layout
| Path | Purpose |
| --- | --- |
| `lib/session.dart` | Logging in and out, and making requests as the logged in user |
| `lib/login_page.dart` | The login page |
| `lib/home/page.dart` | The bottom menu. Each menu has its own directory next to it. |
| `lib/home/my_details.dart` | Your details, kept up to date by the server |
| `lib/home/users` | Searching for users, and showing one |
| `lib/home/admin` | What only admins can do |
| `lib/util` | Popups for requests, showing problems, connecting, and secure storage |
| `lib/generated` | Generated from the protos. Not committed, don't edit it. |

### Making a request
Use `session.request`. It adds the session token, turns errors into a `RequestException` with a message for the user, and logs out if the session ended.

For a popup that changes something, use `RequestDialog` in `lib/util/request_dialog.dart`. Every input has the `Field` from the proto that it's for. If the server says there is a problem with that field, it's shown on that input. Everything else is shown as a general message, so nothing gets lost.

In the generated code, the field of a problem is called `field_3`, because `field` is already taken.

## Tests
```
flutter analyze
flutter test
```
They don't need a server.
