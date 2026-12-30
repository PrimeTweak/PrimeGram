# SPKSideloadFix

Makes a sideloaded Instagram work like the App Store one. Based on
[zxPluginsInject](https://github.com/asdfzxcvbn/zxPluginsInject), with
[fishhook](https://github.com/facebook/fishhook).

- **Shared folders**: a signed app cannot reach Instagram's shared folders. They are replaced with
  folders the app and its extensions can both open.
- **Shared settings**: what the app writes in a shared list is copied for the notification
  extension, so it knows which accounts are signed in.
- **Keychain**: the requests use the keychain group of the signature, so a sign-in stays saved.
- **Bundle identifier**: inside the app only, Instagram reads its original identifier. The
  extensions keep their own, without which iOS cannot reach them.
- **Links**: mentions and collaborators open even when the signing app removed the URL schemes.

`build.sh ipa --patch` builds it and adds it to the IPA.
