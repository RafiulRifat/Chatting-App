# Kotha Barta

[Open the chat site](https://rafiulrifat.github.io/Chatting-App/) · [Flutter client](https://rafiulrifat.github.io/Chatting-App/app/) · [Build checks](https://github.com/RafiulRifat/Chatting-App/actions/workflows/chat.yml)

Kotha Barta is a Flutter and Firebase app for one-to-one conversations on Android and the web. The landing page also includes a local practice conversation that uses fictional people and browser storage.

## Try it

1. Open live chat and register with an email address and a unique password. Use a different browser profile or another device for a second account.
2. Choose a display name. Signed-in accounts can discover each other by name. Names can repeat. Verify your contact before sharing anything.
3. Send a message, then open the conversation on the second device. The inbox shows unread conversations. Seen marks the latest message when a recipient opens the chat.
4. Open a message menu to reply, copy, react or change your own message. Replies reference the source message. Search covers loaded history. Load earlier messages in groups of 40.
5. Use the contact menu to block or unblock. Blocking prevents new messages in either direction. Previously stored messages remain visible to participants.

## Implementation

- Firebase Authentication handles email, password and recovery. The display directory contains names and identifiers. Email addresses stay out of message payloads.
- The client sorts both Firebase UIDs for a stable room path. A Firestore batch commits each new message and room head together. The client reuses the message ID for retries. Server timestamps drive the timeline.
- Firestore rules restrict reads to the pair, enforce ownership of edits, reactions and read markers, and check private block lists. Deleting a message clears its body and keeps a tombstone.
- Messages are stored in Firestore without end-to-end encryption. Use sample data for portfolio testing. The signed-in directory currently loads all profiles. Large-scale operation would require bounded discovery, abuse prevention and a retention policy.
- The new project has a separate account store. Previous Firebase accounts and messages were not imported. Only Android and web are connected. Existing Apple scaffolding requires new client registration.

## Development

Use Flutter 3.24.5, Java 17 for Android, Node 22 and Java 21 for local emulators. Run from the repository root.

```sh
flutter pub get
flutter analyze --no-fatal-infos
flutter test
npx --yes firebase-tools@14.22.0 emulators:exec --only firestore,auth --project demo-kotha "node test/firestore.mjs"
```

For interactive local testing, start the same emulators with emulators:start and run the following command in another terminal.

```sh
flutter run -d chrome --dart-define=EMULATOR_HOST=127.0.0.1
```

Leaving EMULATOR_HOST unset selects the hosted backend. Never commit service account keys, tokens or passwords. Public Firebase client configuration is included so both platforms connect to the same project.

## Releases

GitHub Actions runs tests and builds the web app and an Android debug APK. Download the APK artifact from a successful client job for development. Play Store distribution needs a separately managed signing key and release review.

```sh
flutter build web --web-renderer html --base-href /Chatting-App/app/ --pwa-strategy=none
```

Publish the web build in Chatting-App/app/ and demo/index.html in Chatting-App/ on the portfolio Pages repository. Verify the original CV URL and both modes. Keep the existing Pages URL stable.

Future work includes phone testing, group conversations, media and voice notes, push notifications, calls and a separate encryption design.