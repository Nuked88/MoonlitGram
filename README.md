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

- Android upstream baseline: Telegram X `v0.29.1.1817` (stable, 2026-10-11).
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

## Linux desktop build

Built natively on Debian 13 (trixie) against the system Qt 6.8 and libraries,
without Docker. Install the `-dev` packages once (see
`packaging/linux/build-deps.sh` for the full list of what is compiled locally),
then from the repository root:

```bash
packaging/linux/build-deps.sh   # ada, rnnoise, tde2e, tg_owt -> Libraries/linux
packaging/linux/build.sh        # Release build -> desktop/out/linux/bin/Telegram
packaging/linux/install.sh      # ~/.local, add --desktop and/or --dock
```

- Dependency versions match the official Docker build
  (`desktop/Telegram/build/docker/centos_env/Dockerfile`).
- `build.sh` reads `telegram.api_id` / `telegram.api_hash` from the ignored
  `android/local.properties` (or `TDESKTOP_API_ID` / `TDESKTOP_API_HASH`);
  without them it falls back to tdesktop's public test credentials.
- Compatibility patches for upstream submodules that are not part of the fork
  (for example Qt 6.8 fixes in `lib_ui`) live in `packaging/linux/patches/` and
  are applied automatically by `build.sh`.
- The Linux app ID is `io.github.nuked88.moonlitgram` and data lives in
  `~/.local/share/MoonlitGram`, so it does not replace the launcher, icon or
  notifications of an installed Telegram Desktop (including Flatpak).
- Auto-update and crash reports are disabled in Linux builds.

## Repeatable builds

From the repository root:

```bat
build.bat android
build.bat android-full
build.bat windows
build.bat installer
build.bat all
```

`android` creates the signed universal release APK. Gradle builds native
dependencies when needed and caches them. It requires the ignored root `google-services.json` for
`com.telefax.client` and an ignored keystore configured through
`android/local.properties`.
With Telegram X 0.29.1.1817, use JDK 25 and the SDK/NDK versions from
`android/version.properties`. On Windows, set `msys2.dir` in the ignored
`android/local.properties` (for example `K:/VARIE/DEV/TeleFax/ThirdParty/msys64`).
Build scripts also recognize an optional portable JDK in `ThirdParty/java/jdk-25*`.

`android-deps` builds the native dependencies through Gradle;
`android-full` then also builds the APK. Both reuse Gradle's up-to-date outputs.
The optional second argument is the artifact version;
it defaults to `0.1.1`.

`windows` reads the Telegram production credentials from the ignored
`android/local.properties`, configures the Desktop build, and then compiles it.

## Local releases and updates

### Android upstream updates

Use a dedicated branch in `android`, fetch official tags with
`git fetch --no-recurse-submodules origin --tags`, and merge the chosen stable
tag. A merge preserves already-published MoonlitGram commits without a force
push. Resolve conflicts, then run `git submodule update --init --recursive`
and build/verify the APK before advancing `moonlitgram` and the parent pointer.

The migration to 0.29.1 moves code generation and native builds out of source
directories. Existing checkouts may contain old, ignored generated Java/Kotlin
files and libvpx/FFmpeg configuration files. Back those up outside the source
tree before the first build; do not discard local source changes with a blanket
`git clean` or reset. Fresh checkouts do not need this migration.

### Publishing

Double-click `rilascia.bat` from a clean checkout. It builds Windows and
Android, signs the Windows updater package, creates `current4`, and publishes
all artifacts in a public GitHub Release.

```bat
rilascia.bat
```

Back up the ignored `DesktopPrivate` directory: losing that private key means
already-installed clients can no longer verify future automatic updates.
