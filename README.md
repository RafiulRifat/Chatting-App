# Kotha Barta

[Live Firebase app](https://kotha-barta-rafiul79.web.app/) · [Local practice chat](https://kotha-barta-rafiul79.web.app/demo/) · [Build checks](https://github.com/RafiulRifat/Chatting-App/actions/workflows/chat.yml)

Kotha Barta is a Flutter and Firebase messaging beta for Android and the web. The sign-in screen links to a local practice conversation that uses fictional people and browser storage.

## Try it

1. Open live chat and register with an email address and a unique password. Use a different browser profile or another device for a second account.
2. Choose a display name. Signed-in accounts can discover each other by name. Names can repeat. Verify your contact before sharing anything.
3. Send a message, then open the conversation on the second device. The inbox shows unread conversations. Seen marks the latest message when a recipient opens the chat.
4. Open a message menu to reply, copy, react or change your own message. Replies reference the source message. Search covers loaded history. Load earlier messages in groups of 40.
5. Use the contact menu to block or unblock direct messages. Previous messages remain visible. A direct block does not hide either account in a shared group.

## Groups, media and safety

- Share a group code privately. Anyone with the code can join and read history until the group reaches 32 members. Owners can rename the group, transfer ownership and remove members. Removal blocks that account from rejoining. Allow rejoin restores eligibility without adding them automatically. A different account can still use the code.
- Try pinning, archiving, muting, starring, forwarding and saving a draft. Test delivery and read indicators with a second signed-in device. Mute applies to in-app alerts.
- Share JPG or PNG photos and short voice notes up to 240 KiB after processing. PDFs and MP4s support up to 3 MiB through four Firestore documents. Photo and MP4 updates support up to 768 KiB. Profile pictures are limited to 16 KiB. Use sample files and monitor database quotas. Untrusted attachments are not malware-scanned.
- After exchanging a direct message, keep both clients open and tap the phone or video icon. Grant camera and microphone access when prompted. The recipient can accept or decline. Direct WebRTC connections expose network information to peers. Signaling uses Firestore and a public STUN server. No TURN relay is configured, so restrictive networks may fail. Ending a call clears its offer and answer when online. Abandoned sessions may leave signaling data until replaced.
- In a direct conversation, choose **Send encrypted note** and generate a key. Exchange it privately outside this app. Open the note and enter the same key. AES-256-GCM binds the ciphertext to its document path. Plaintext and keys stay out of the Firestore message payload. This optional feature has no key recovery, identity verification, rotation or forward secrecy. It has not received independent security review.
- Signed-in users can see profile photos and display information. Text updates disappear from the interface after 24 hours. That does not guarantee deletion from storage.
- Reports include an excerpt. The review queue requires a trusted server-issued moderator claim. Account removal requests can be cancelled while pending and require manual processing. A request alone does not delete an account. Assign a verified reviewer and establish a deletion procedure before accepting real customer data.

## Implementation

- Firebase Authentication handles email, password and recovery. The display directory contains names and identifiers. Email addresses stay out of message payloads.
- The client sorts both Firebase UIDs for a stable room path. A Firestore batch commits each new message and room head together. The client reuses the message ID for retries. Server timestamps drive the timeline.
- Firestore rules check direct participants or group membership and enforce ownership of edits, reactions and read markers. Deleting a message clears its body and keeps a tombstone.
- Ordinary messages, metadata and media remain readable by the backend. The signed-in directory loads all profiles. Large-scale operation requires bounded discovery, abuse prevention, quota protection and a retention policy.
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

## Optional trusted worker

The static website and APK do not run the server. The demo leaves this worker offline. Run one copy only in a trusted Node 22 environment with scoped Application Default Credentials for the project. Never bundle service credentials in Flutter, Git or Pages. The Firebase CLI session alone does not configure this worker.

```sh
npm ci --prefix worker --ignore-scripts
npx --yes firebase-tools@14.22.0 emulators:exec --only firestore,auth --project demo-kotha "node test/firestore.mjs && node worker/test.mjs"
```

After reviewing access, retention and costs, an operator can set KB_PROJECT to kotha-barta-rafiul79 and start the worker with `npm start --prefix worker`. The worker publishes a heartbeat. Safety & privacy enables the following options when the heartbeat is recent.

- Android can register a single phone per user for generic new-message alerts. The worker observes changes to active room heads and respects mute preferences. Delivery is best effort during uptime. Test registration, background delivery, token renewal and sign-out on physical devices. Offline intervals, simultaneous devices and token changes can cause missed alerts.
- Permanent closure requires a password confirmation and a fresh Firebase login. The worker automatically processes explicit erase jobs. It disables login, deletes the profile tree, device registration and authentication account, redacts sent posts in current rooms, removes their attachments and transfers group ownership when possible. Manual support requests never trigger this flow. Shared identifiers, prior groups, reports, local caches and other users' copies may remain. Before production, define retention rules, protect jobs against concurrent writes and monitor failures.

No reviewer is assigned by default. Only an authorized administrator should run `node worker/worker.mjs grant-reviewer UID` for a verified, trusted account. Sign in again to refresh claims.

## Releases

GitHub Actions runs tests and builds the web app and an Android debug APK. Download the APK artifact from a successful client job for development. Play Store distribution needs a separately managed signing key and release review.

```sh
flutter build web --web-renderer html --base-href / --pwa-strategy=none
```

Copy demo/index.html to build/web/demo/index.html after the build. Run firebase deploy --only hosting --project kotha-barta-rafiul79 from the project directory. Authentication and Firestore stay on the same Firebase project. Hosting does not run the optional privileged worker.

Before public distribution, verify real Android camera and microphone permissions, playback, weak networks, background delivery and cross-network calls. Review the Android application ID and replace the development signing configuration before making a store release.
