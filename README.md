# MoonlitGram

Working repository for an unofficial Telegram client with:

- unlimited local chat ordering (separate from Telegram's server-side pins);
- local text-to-speech;
- Windows and Android first, followed by Linux and macOS.

## Upstreams

- `desktop/`: [Telegram Desktop](https://github.com/telegramdesktop/tdesktop), GPLv3 with OpenSSL exception.
- `android/`: [Telegram X](https://github.com/TGX-Android/Telegram-X), GPLv3.

Both directories are Git submodules so upstream updates remain explicit and reviewable.

## Product constraints

- Use an original name, logo, package ID, signing keys, `api_id`, and `api_hash`.
- Clearly identify the app as an unofficial client using the Telegram API.
- Preserve upstream copyright and license notices.
- Release the complete corresponding source with every distributed binary.
- Do not describe local ordering as Telegram pins: the server still enforces its own pin limit.

## Initial scope

1. Build both upstream clients unchanged.
2. Add local manual ordering on Windows, then Android.
3. Add message-level text-to-speech using the operating-system engines.
4. Validate the desktop changes on Linux and macOS.

## Current status

- Android: “Read aloud” is available from a text message's context menu and
  uses Android's local `TextToSpeech` engine. Long-pressing a chat row and
  dragging it activates unlimited, per-account local ordering for the main
  list, folders, and archive; the context menu can restore Telegram's
  automatic order. The optimized `latestUniversalRelease` build includes
  MoonlitGram's Firebase configuration and is not marked as experimental.
- Desktop: “Read Aloud” is available from a text message's context menu and
  uses Qt TextToSpeech. Dragging any chat vertically in “All chats” activates
  the same per-account local ordering; “Use Automatic Chat Order” in a chat's
  context menu resets it. The complete Windows x64 Release build succeeds.

## Windows installer

After building `desktop/out/Release/Telegram.exe`, create the independent
per-user MoonlitGram installer with:

```powershell
.\packaging\windows\build-installer.ps1
```

The package installs `MoonlitGram.exe` and keeps its data under
`%LOCALAPPDATA%\TeleFax\Data`, preserving existing sessions while remaining
separate from Telegram Desktop.

The production build must be configured locally with its own Telegram
`api_id` and `api_hash`; never commit either credential.

## Repeatable builds

From the repository root:

```bat
build.bat android
build.bat android-full
build.bat windows
build.bat installer
build.bat all
```

`android` creates the signed universal release APK and reuses native
dependencies. It requires the ignored root `google-services.json` for
`com.telefax.client` and an ignored keystore configured through
`android/local.properties`.
`android-full` rebuilds libvpx and FFmpeg and is intended for a clean machine
or dependency upgrades. The optional second argument is the artifact version;
it defaults to `0.1.1`.

`windows` reads the Telegram production credentials from the ignored
`android/local.properties`, configures the Desktop build, and then compiles it.

## Continuous integration

The `Build and release` workflow compiles the signed Android release APK and
the Windows x64 installer. It runs manually for validation and automatically
for tags named `v*`; tagged builds publish both files in one GitHub Release.
The required Actions secrets are `TELEGRAM_API_ID`, `TELEGRAM_API_HASH`,
`GOOGLE_SERVICES_JSON`, and `ANDROID_KEYSTORE_BASE64`. Temporary CI artifacts
are retained for three days.

After merging and testing CI, create a release from a clean, synchronized
`main` branch with:

```bat
release.bat 0.1.2
```

This creates and pushes `v0.1.2`; GitHub builds, verifies, and publishes both
installers together with SHA-256 checksums.
