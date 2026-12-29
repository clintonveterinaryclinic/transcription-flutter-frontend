# Transcription Flutter Frontend
Frontend for the transcription project, written in Flutter.

## Getting started
```
git clone --recurse-submodules https://github.com/clintonveterinaryclinic/transcription-flutter-frontend.git
```
Then run `make run`. It [generates the Dart code](#protobuf) and starts the app. `make help` shows what else there is, like `make build`. You also need a running [server](https://github.com/clintonveterinaryclinic/transcription-server). In development, log in to `localhost:8081` as `admin` with the password `password`.

Shared protos, env files, Bruno requests and the compose stack are in the `local-dev` submodule. See its README for ports and how to change them.

## Build requirements
The session token is kept in the system's secure storage, which needs:
- Linux: `sudo apt install libsecret-1-dev` to build, and a keyring such as GNOME Keyring or KDE Wallet to run
- Windows: the C++ ATL component of the Visual Studio Build Tools

Listening to a microphone uses [mp_audio_stream](https://pub.dev/packages/mp_audio_stream), which is built from source. On Linux that only needs the C++ compiler that Flutter already needs, no audio libraries. To hear something, it needs PulseAudio, PipeWire with `pipewire-pulse`, or ALSA. On iOS and macOS it needs CocoaPods.

It's only tested on Linux. The package also supports Android, Windows, iOS and macOS. The app itself doesn't work in a browser, because it uses gRPC without a proxy.

## Releases
GitHub makes a release for every tag like `v1.2.0`. Nothing is built for other pushes. To release what is on `main`:
```
git switch main
git pull
git tag v1.2.0
git push origin v1.2.0
```
The number has to be higher than the last one. The **Release** workflow then runs the tests and builds the app, which takes about 10 minutes. If something doesn't work, nothing is released. The version in the app comes from the tag, not from `pubspec.yaml`.

Under **Releases** there is then:
- `transcription-frontend-v1.2.0-windows.zip`, for Windows on x86. Unzip it and start `frontend.exe`. It needs the other files in the folder, so keep them together. It isn't signed, so Windows can show a warning the first time.
- `transcription-frontend-v1.2.0-android-debug.apk`, for phones with 64-bit ARM. It's a debug version, which is slower and bigger than a normal one. Copy it to the phone and open it. Android asks if you allow installing apps from there. To update it, open the APK of a newer release.

The workflow doesn't download `local-dev`. It uses a copy of the protos in `.github/local-dev`. After updating `local-dev`, run `make copy-protos` and commit the changes together. If you forget it, the workflow fails and says so. Everything else still uses `local-dev`.

The APK is always signed with the same key, or phones refuse to update the app. The workflow gets it from the secret `ANDROID_KEYSTORE`, which is the keystore as base64, and checks the APK with `ANDROID_KEY_SHA256`. The secret can't be downloaded from GitHub, so keep a copy of the keystore somewhere safe. An app that was built on your own computer has a different key, so uninstall it before installing a release.

After updating Flutter, also change `FLUTTER_VERSION` in `.github/workflows/release.yml`.

## Protobuf
The Dart code for the `.proto` files in `local-dev/proto` is generated into `lib/generated`, which is gitignored. Generate it after cloning, and again whenever a `.proto` file changes. `make proto` does the same:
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
| Rooms | Staff and up | Every room. Start, pause and stop recording in it, and read what is said. |
| Transcriptions | Staff and up | Everything that was recorded, newest first. Open one to analyze it, or to ask the AI about it. Doctors and up can correct the answers. |
| Chats | Staff and up | Your chats with the AI about transcriptions, the last used first. Admins can also see the ones of everyone. |
| Profile | Everyone | Your details, which update by themselves. Edit them, tell the AI about yourself, open the question trees, manage your API keys, or log out, here or on another device. |
| Question trees | Everyone | The question trees of everyone, your favorites and your own first. Doctors and up can add, copy, edit, and delete them. |
| Admin, Users | Admins | Search for users in every state, add new ones, and open their page |
| Admin, Rooms | Admins | Every room and its microphone. Add, edit, or delete them. |
| Admin, Microphones | Admins | Every microphone server and its microphones. Add, edit, or delete servers, listen to a microphone, and change its settings. |
| Admin, Webhooks | Admins | Every webhook, and when it was last called. View, add, edit, disable, or delete them. |
| Admin, API keys | Admins | The API keys of every user, and whose they are. Pause, resume, or delete them. |
| Admin, Sessions | Admins | Where every user is logged in, grouped by user. Log out one device or a whole user. |
| User | Whoever can search | Someone's details. Admins can also change their state, privileges, details, and password, and reset their password attempts. |

Staff and doctors are allowed to search for users too, but only the Admin menu opens the search.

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

**Sessions** at the bottom of the profile shows every device where you're logged in, and when that expires. You can log out one of them, or everywhere. The server limits how many you can have. If you can't log in because of that, log out on a device that you don't use anymore, or ask an admin.

Admins can see and end the sessions of everyone in the Admin menu, also the ones of other admins. The device goes back to the login page right away. They can log in again, and their API keys still work. To stop that too, disable the user.

### Recording
Start recording in the Rooms menu. The server does it, so it goes on when you close the app, and everyone sees it. Anyone can pause or stop what someone else started.

**View transcription** shows what is said in that room, live while it's recording. When it isn't, the button is **View latest transcription** and shows the last one. What is being said right now is gray and can still change. It keeps scrolling along, unless you scroll up. Older ones, also of rooms that were deleted, are in the Transcriptions menu.

If the microphone or the transcription service doesn't work, the room says why. What is said until that's solved is lost. Only text is saved, never the audio.

### Chats
When a recording is stopped, **Ask AI** in its transcription starts a chat about it, for example to write a medical note. It's not there if nothing was said. Your chats are in the Chats menu, and you can go on with one later.

The AI gets the text of the transcription, and what you wrote in **About you, for the AI** in your profile. Both are copied when the chat starts, so changing it only counts for new chats. **What the AI knows** in the chat shows them. Staff and up can write something about themselves, like what they do or how they like their notes.

**Answers can be wrong**, so check them with the transcription. They are plain text, to copy into the notes. The server gets the answer, so it goes on when you close the app. If it gives up, the chat says why, and you can try again.

Everyone only sees their own chats. Admins can see the ones of everyone, but they can only read those.

### Analyzing a transcription
**Analyze**, next to **Ask AI**, answers the questions of a question tree from the transcription. Pick any tree that has questions, also of someone else. Your favorites are first, and you can search by name, description, or username.

The answers show up as they come in, and questions that follow an answer are added when that answer is known. The server gets the answers, so it goes on when you close the app. If it gives up, the page says why, and you can try again.

**Answers can be wrong**, so check them with the transcription. If the AI is less than 60% sure of an answer, it says **Unsure**. Click that to see how sure it is, or point at it. Something that wasn't said is **Not mentioned**.

**Copy answers** copies all of them as a table, to paste into the notes. Every row has two questions with their answers, and questions that follow an answer are in the same cell as that answer. In an editor that only takes plain text, you get a line for every question instead. That's also what is copied on iOS and macOS. The unsure ones say so there too. It doesn't work while the AI is still going, because then there are answers missing.

Doctors and up can **correct** an answer: click the question, or go to it with Tab and press Enter. Pick another option, type the answer, or pick **Not mentioned**, and save it with the button or Enter. This also works for a question without an answer, and while the AI is still going. If an unsure answer is right, save it without changing it. A corrected answer says who did it, and isn't unsure anymore.

If the answer is another one, **all answers to the questions that follow it are thrown out**, also the corrected ones, because they were about something that isn't true. The popup warns about that. They don't come back if you change it back. The AI then answers the questions that apply now, and doesn't touch the other answers.

**Analyze again** gets new answers from the AI when an analysis is done. Corrected answers stay, and so do the ones above them.

**Earlier analyses** opens the ones that were made before. Everyone from staff can see all of them. Later changes to a tree don't change them.

### Question trees
The questions about an exam, for filling it in from a transcription. A question has a list of options, is yes or no, or is answered in free text. Every answer can have follow-up questions, which are only asked then. For example, one for dogs and another one for cats. Every question with a list of options or yes or no also has **Not mentioned**, so don't add an option for that. For everything that isn't in the list, add an option like "Something else".

Open them in the profile. You can search by name, description, or username. Everyone can see all of them, but only the owner can edit or delete one, also if you're an admin. For that you need to be a doctor or higher. To change one of someone else, **Copy to my library** makes your own copy. Later changes to one of them don't change the other.

The star makes one of your own trees a favorite, so it's first in the list and when you analyze something. That's saved right away. For a favorite of someone else, copy it first.

Click a question to change it, its type, or its options. Yes and no are normal options for the server, so a question with exactly those two shows as yes or no.

Except for the star, nothing is sent until you save. If that doesn't work, the page says why and keeps what you typed. The server checks the limits, like how many questions there can be.

### Editing rooms
In the Admin menu. Click a room to change its name or microphone. A microphone can only be in one room, so the ones that are already in another room aren't shown. If two microphones on the same server have the same name, the port they are plugged into is shown too. A microphone stays in its room when it's unplugged.

Deleting a room can't be undone.

### Webhooks
In the Admin menu. With a webhook, another program or a button on the wall can start, pause, or stop recording in a room. Pick the room and the action, and you get a URL. Everyone who has it can use it, so keep it secret.

Click a webhook to see its URL, and if the last call worked. The switch disables it for a while, and calling it does nothing then. Editing one doesn't change its URL. Deleting it can't be undone, and a new one has another URL.

If its room was deleted, it stops working until you pick another one.

### API keys
In the profile. With an API key, a device or program can make requests without logging in, like a button in an exam room. It belongs to the user who created it, and always has their privileges. The app itself doesn't use one.

When you create one, pick how long it works: 30 days, 90 days, 1 year, until the end of a date, or never expiring. It starts with 90 days. **The key is only shown once**, so copy it right away. Everyone who has it can use it, so keep it secret like a password. If you lose it, delete it and create another one. The server limits how many you can have, also counting the ones that are paused or expired.

Pausing a key stops the devices that use it right away, until you resume it. Deleting it can't be undone. An expired one doesn't work anymore, but stays in the list until you delete it.

Admins can see the keys of everyone in the Admin menu, but not the secret part. **Pause keys of every user** and **Delete keys of every user** there are also for their own. They can only create keys for themselves, in their profile.

### Microphone servers
Click a server to change its name or URL. The URL needs the port of the microphone server, like `http://10.0.0.5:50051`. A new one shows as offline until the transcription server is connected to it, which tries again every 5 seconds.

Deleting one can't be undone, and removes its microphones from their rooms.

### Listening to a microphone
You hear one microphone at a time, live. A bar at the bottom shows that you're listening, how loud it is, and if it's too loud or silent. Settings are changed right away, so you can hear what they do. They are saved for everyone, not only for you.

It stops when you open another tab or menu, log out, aren't an admin anymore, or hide or close the app. Minimizing counts as hiding. If it stops for another reason, the bar says why. It doesn't start again by itself.

Audio is never saved. About 120 ms is kept in memory, so it doesn't stutter. If more than 250 ms is waiting, new audio is dropped, so you never fall behind. Audio that arrives more than a second late is skipped, and if that keeps happening for 5 seconds, it asks the server for a new stream.

## Project layout
| Path | Purpose |
| --- | --- |
| `lib/session.dart` | Logging in and out, and making requests as the logged in user |
| `lib/login_page.dart` | The login page |
| `lib/home/page.dart` | The bottom menu. Each menu has its own directory next to it. |
| `lib/home/my_details.dart` | Your details, kept up to date by the server |
| `lib/home/rooms` | The rooms, to record in them |
| `lib/home/transcription` | The requests and buttons for recording, a transcription, and the list of them |
| `lib/home/chat` | The requests for chats, a chat, and the list of them |
| `lib/home/analysis` | The requests for analyses, the menu to pick a question tree, the page with the answers, and the popup to correct one |
| `lib/home/profile` | Your details, and your own API keys and sessions |
| `lib/home/api_keys` | The requests for API keys, what both lists of them can do, and the popup to create one |
| `lib/home/sessions` | The requests for sessions, and what both lists of them can do |
| `lib/home/trees` | The requests for question trees, the list of them, and the page to edit one |
| `lib/home/users` | Searching for users, and showing one |
| `lib/home/admin` | What only admins can do. `fragment.dart` has the tabs. |
| `lib/home/live_list.dart` | A list that the server keeps up to date, like the rooms |
| `lib/home/paged_list.dart` | A long list that gets more when you scroll down, like the transcriptions |
| `lib/home/admin/rooms` | The rooms, and the popup to add or edit one |
| `lib/home/admin/webhooks` | The webhooks, and the popups to view, add, or edit one |
| `lib/home/admin/api_keys` | The API keys of every user |
| `lib/home/admin/sessions` | The sessions of every user |
| `lib/home/admin/microphones` | The microphone servers and the popup to add or edit one, listening, and the settings of a microphone |
| `lib/audio` | Playing live audio, and measuring how loud it is |
| `lib/util` | Popups for requests, showing problems and dates, copying tables, scrolling along, connecting, and secure storage |
| `lib/generated` | Generated from the protos. Not committed, don't edit it. |

### Making a request
Use `session.request`. It adds the session token, turns errors into a `RequestException` with a message for the user, and logs out if the session ended.

For a request that keeps getting responses, use `session.watch`. Cancel it when you're done, or the server keeps sending.

For a popup that changes something, use `RequestDialog` in `lib/util/request_dialog.dart`. Every input has the `Field` from the proto that it's for. If the server says there is a problem with that field, it's shown on that input. Everything else is shown as a general message, so nothing gets lost. For an input that it doesn't have, like a date, use `CustomInput`.

In the generated code, the field of a problem is called `field_3`, because `field` is already taken.

## Tests
```
make test
```
This also runs `flutter analyze`. The tests don't need a server or a speaker, and never make a sound.
