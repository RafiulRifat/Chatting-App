# Kotha Barta

[Open the chat site](https://rafiulrifat.github.io/Chatting-App/) · [Flutter client](https://rafiulrifat.github.io/Chatting-App/app/) · [Build checks](https://github.com/RafiulRifat/Chatting-App/actions/workflows/chat.yml)

Kotha Barta is a Flutter and Firebase messaging beta for Android and the web. The landing page also includes a local practice conversation that uses fictional people and browser storage.

## Try it

1. Open live chat and register with an email address and a unique password. Use a different browser profile or another device for a second account.
2. Choose a display name. Signed-in accounts can discover each other by name. Names can repeat. Verify your contact before sharing anything.
3. Send a message, then open the conversation on the second device. The inbox shows unread conversations. Seen marks the latest message when a recipient opens the chat.
4. Open a message menu to reply, copy, react or change your own message. Replies reference the source message. Search covers loaded history. Load earlier messages in groups of 40.
5. Use the contact menu to block or unblock direct messages. Previous messages remain visible. A direct block does not hide either account in a shared group.

## Groups, media and safety

- Share a group code privately. Anyone with the code can join and read history until the group reaches 32 members. Owners can rename the group, transfer ownership and remove members. Removal blocks that account from rejoining. Allow rejoin restores eligibility without adding them automatically. A different account can still use the code.
- Try pinning, archiving, muting, starring, forwarding and saving a draft. Test delivery and read indicators with a second signed-in device. Mute applies to in-app alerts.
- Use sample JPG or PNG images, short voice notes or small PDFs. Firestore limits in this app cap each stored attachment at 240 KiB and profile pictures at 16 KiB. Monitor free quotas before wider distribution.
- Signed-in users can see profile photos and display information. Text updates disappear from the interface after 24 hours. That does not guarantee deletion from storage.
- Reports include an excerpt. The review queue requires a trusted server-issued moderator claim. Account removal requests can be cancelled while pending and require manual processing. A request alone does not delete an account. Assign a verified reviewer and establish a deletion procedure before accepting real customer data.

## Implementation

- Firebase Authentication handles email, password and recovery. The display directory contains names and identifiers. Email addresses stay out of message payloads.
- The client sorts both Firebase UIDs for a stable room path. A Firestore batch commits each new message and room head together. The client reuses the message ID for retries. Server timestamps drive the timeline.
- Firestore rules check direct participants or group membership and enforce ownership of edits, reactions and read markers. Deleting a message clears its body and keeps a tombstone.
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

Before wider release, test real Android devices, network interruptions, microphone permissions and media playback. Background push notifications, audio and video calls and end-to-end encryption remain future work.
