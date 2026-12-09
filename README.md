# App Helper
> This app is not sandboxed because it can terminate and relaunch other apps and services.

Project website: https://owenzhao.github.io/App-Helper/

![icon_128pt@2x](assets/icon_128pt@2x.png)



![App Helper menu bar popover with commands, auto-start apps, display controls, and sleep monitoring](website/public/images/app-helper-popover.png)


## What It Does

App Helper is a small, open-source macOS utility for the recurring maintenance tasks
that are easy to forget: cleaning up helper processes after an app quits, watching
for problematic developer-tool activity, keeping companion apps available, and
providing a few useful display and sleep controls. It can run quietly from the menu
bar while applying only the rules that you enable.

## Features

- **Rule-based app cleanup.** Listen for app termination events and, after a short
  delay, restart selected helpers or clean up processes left behind by Xcode, Safari,
  and other applications. The built-in rules include SourceKitService, Open and Save
  Panel Service, QuickLookUIService, Web Content, and Safari-related processes.
- **Xcode monitoring.** Watch for sustained high CPU usage by Xcode and record the
  event or send a local notification when it needs attention. App Helper can also
  clean up SourceKitService after Xcode exits.
- **Auto-start companion apps.** Add applications from the Applications folder,
  enable or disable them individually, and let App Helper reopen an enabled app when
  it is no longer running. Duplicate entries are avoided by bundle identifier or
  application path.
- **Display and sleep tools.** Toggle the system color theme, inspect HDR status,
  prevent the display from sleeping, hide or show the desktop, and configure
  keyboard shortcuts for display sleep (which locks the screen when a password is
  required) and sleep monitoring. The menu bar icon switches to an HDR badge while
  the display's HDR mode is on.
- **Advanced tab.** Guidance for the macOS 27.3 transparency indicator — the menu
  bar activity pill shown while an app controls another app through System & App
  Protection Override. The indicator cannot be removed, but it can be moved and
  folds away with the other icons when the menu bar runs out of room; the tab
  recommends a menu bar hider such as [Hidden](https://github.com/consolelabs/hidden)
  to keep it out of sight.
- **Menu bar popover.** Open rules and logs from the menu bar icon, with display
  appearance, update, and quit actions in the same compact panel.
- **Notifications and logs.** Optionally receive a local notification when a rule
  matches. Actions are also recorded in the in-app logs so it is possible to see
  what was started, restarted, terminated, or could not be completed.

App Helper is intentionally focused on local macOS automation. It does not require a
server or an account. Because it manages other applications and system services, the
app is not sandboxed and some actions may require the relevant macOS permissions.

## How to Use
1. Click the App Helper icon in the menu bar to open its popover.
2. Enable the rules you want to apply; App Helper keeps running from the menu bar.
3. Switch to **Logs** to search or clear recorded actions.

That's all. 

## Updates

The direct-download macOS build checks for updates automatically. Users can also
choose **Check for Updates…** from the menu bar icon.

Updates are published through the [Sparkle](https://sparkle-project.org/) appcast
at `https://owenzhao.github.io/App-Helper/appcast.xml`. The app only accepts
updates signed with App Helper's EdDSA key, in addition to normal macOS code
signing validation.

To publish a new direct-download build:

1. Archive, Developer ID sign, and notarize the release build. Increase
   `CURRENT_PROJECT_VERSION` for every update.
2. Create a `.dmg` or `.zip` containing only `App Helper.app`, then use
   Sparkle's `generate_appcast` tool to sign the archive and update
   `website/public/appcast.xml`. Keep the archive filenames in a local release
   directory so Sparkle can retain prior update entries and generate deltas:

   ```sh
   generate_appcast \
     --ed-key-file /path/to/sparkle-ed25519.key \
     --download-url-prefix "https://github.com/owenzhao/App-Helper/releases/download/发布X.Y.Z/" \
     --link "https://owenzhao.github.io/App-Helper/" \
     /path/to/app-helper-release-archives
   ```

   Copy the generated `appcast.xml` to `website/public/appcast.xml`.
3. Upload every archive and delta file referenced by the generated appcast to
   the matching GitHub Release. Sparkle may point retained-version archives at
   the new release tag, so include those archives too. GitHub stores asset names
   with spaces as dots (`App Helper107-106.delta` becomes
   `App.Helper107-106.delta`), so the delta URLs in the appcast must use the
   dotted name or they return 404. Commit `appcast.xml` and its release notes
   under `website/public/`; the GitHub Pages workflow publishes them.

`generate_appcast` writes delta filenames with a space and encodes them as
`%20` in the feed, so rename the generated files to the dotted form and update
the URLs in `appcast.xml` before uploading. The EdDSA signature covers the
file contents, not the file name, so renaming is safe; re-running
`generate_appcast` afterwards would restore the space form, so make this the
last step.

Build `generate_appcast` from the Sparkle version the app actually embeds, so
the delta format matches what the installed clients can apply:

```sh
xcodebuild -project Sparkle.xcodeproj -scheme generate_appcast \
  -configuration Release -derivedDataPath /tmp/sparkle-tools \
  MACOSX_DEPLOYMENT_TARGET=12.0 build
```

The matching private EdDSA key is a 32-byte Ed25519 seed, base64-encoded. Its
public key **must** equal the `SUPublicEDKey` embedded in `App Helper/Info.plist`:

```sh
grep -A1 SUPublicEDKey "App Helper/Info.plist"
```

If the two do not match, `generate_appcast` refuses to sign the archive *and
drops the `sparkle:edSignature` of the existing entries it rewrites*, which
breaks the update channel for every installed client. Always check the key
before letting `generate_appcast` touch the live `appcast.xml`.

Pass the key as a file rather than a Keychain account:

```sh
generate_appcast \
  --ed-key-file /path/to/sparkle-ed25519.key \
  --download-url-prefix "https://github.com/owenzhao/App-Helper/releases/download/发布X.Y.Z/" \
  --link "https://owenzhao.github.io/App-Helper/" \
  /path/to/app-helper-release-archives
```

The key file holds the base64 seed as a single line with no trailing newline.
Two reasons to prefer `--ed-key-file`:

- The Keychain item that Sparkle's tooling reads is subject to the login
  Keychain's ACL, so reading it pops an approval dialog, and on a machine
  whose screen is locked macOS defers the private-key operation indefinitely
  — `generate_appcast` then hangs forever with no output.
- The Keychain may also hold *other* Sparkle keys (for example an `ed25519`
  account belonging to a different app). Using the wrong one silently
  breaks the feed as described above, and the damage only shows up after the
  feed has already been published.

Verify a candidate key before using it — re-signing a known archive has to
reproduce the signature already recorded in the previous `appcast.xml`:

```sh
sign_update --ed-key-file /path/to/sparkle-ed25519.key App.Helper-3.2.2.zip
# the edSignature it prints must be identical to the one in appcast.xml
```

Keep the key file out of the repository; never commit or upload it.

The Developer ID Application certificate must be present in the Keychain as
well, otherwise `codesign` fails with "no identity found" even though the
certificate still exists in the Apple Developer account. Renew it there and
add the downloaded `.cer` back to the login Keychain; Xcode can issue the
certificate and its private key directly from
**Settings → Accounts → Manage Certificates → + → Developer ID Application**.

Notarization accepts an App Store Connect API key, which avoids the
app-specific password and the Keychain profile entirely:

```sh
xcrun notarytool submit MyApp.zip \
  --key ~/.appstoreconnect/private_keys/AuthKey_<KEY_ID>.p8 \
  --key-id <KEY_ID> \
  --issuer <ISSUER_ID> \
  --wait
```

The key file stays in `~/.appstoreconnect/private_keys/` with mode `600`; only
the private key is sensitive, the issuer ID is only an identifier.

Check both before starting a release:

```sh
security find-identity -v -p codesigning
```

## Release signing notes

Four things about signing a release build that are easy to get wrong, produce
confusing failures, and cost a long time to diagnose.

### A locked screen makes signing hang forever

macOS defers private-key operations in the login Keychain while the screen is
locked. `codesign` then blocks inside `SecKeyCreateSignature` and never
returns — no output, no error, no timeout. The build is waiting, not failing.
The same happens to `generate_appcast` when it reads the Sparkle key from the
Keychain.

Keep the signing key in a separate Keychain that is unlocked with a known
password, and point the build at it:

```sh
security create-keychain -p <password> ~/.appstoreconnect/signing/app-helper.keychain-db
security unlock-keychain -p <password> ~/.appstoreconnect/signing/app-helper.keychain-db
security import developer-id.p12 -k ~/.appstoreconnect/signing/app-helper.keychain-db -P <p12 password> -A
```

`-A` lets any application use the key, which is what removes the
authorization prompt — only do that for a key that is safe to use unattended.

```sh
xcodebuild -project "App Helper.xcodeproj" -scheme "App Helper" \
  -configuration Release -derivedDataPath <derived-data> \
  CODE_SIGN_STYLE=Manual \
  CODE_SIGN_IDENTITY="Developer ID Application" \
  DEVELOPMENT_TEAM=96NM39SGJ5 \
  OTHER_CODE_SIGN_FLAGS="--keychain ~/.appstoreconnect/signing/app-helper.keychain-db" \
  build
```

### Xcode adds `--timestamp=none` to manual Developer ID signing

The signature then has no secure timestamp, and notarization rejects the
submission with "The signature does not include a secure timestamp" and "The
binary is not signed with a valid Developer ID certificate". The same build
also leaves the components inside `Sparkle.framework` with the upstream
ad-hoc signatures.

Re-sign the nested code after the Xcode build, from the inside out, with
`--timestamp`, giving every item the same designated requirement:

```sh
codesign --force --sign <SHA1> --keychain <keychain> --timestamp \
  --options runtime --requirements "<designated requirement>" <item>
```

Order: the XPC services, then `Updater.app`, then `Autoupdate`, then
`Sparkle.framework`, then the app bundle **last** — signing the outer bundle
re-seals the inner signatures.

### The release build must not carry `com.apple.security.get-task-allow`

Xcode injects it because `CODE_SIGN_INJECT_BASE_ENTITLEMENTS` defaults to
`YES`, and notarization rejects it with "The executable requests the
com.apple.security.get-task-allow entitlement". Build with
`CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO`; the entitlements then match the
previous release exactly.

### `generate_appcast` can silently strip signatures from existing entries

If the signing key does not match the `SUPublicEDKey` in the app, it refuses
to sign the new archive *and* drops the `sparkle:edSignature` of the entries
it rewrites. The feed still looks complete, but every complete archive in it
is unsigned and no installed client can install an update. Verify the key
first (see above) and keep a copy of the current `appcast.xml` so it can be
restored.

### Checks before publishing

```sh
# every executable carries a Developer ID signature and a secure timestamp
find "App Helper.app" -type f -perm -111 | while read -r f; do
  file -b "$f" | grep -q Mach-O && \
    codesign -dv --verbose=4 "$f" 2>&1 | grep -E 'Authority=|Timestamp='
done

# notarized and stapled
xcrun stapler staple "App Helper.app"
spctl -a -vvv -t exec "App Helper.app"   # expect: accepted / Notarized Developer ID

# the feed still signs every enclosure
curl -fsSL "https://owenzhao.github.io/App-Helper/appcast.xml" | grep -c 'sparkle:edSignature'
```

## Suggestions
If you have other rules you want to apply, please file them on Github issues.

## Images
<a href="https://www.flaticon.com/free-icons/lion" title="lion icons">Lion icons created by justicon - Flaticon</a>
<a href="https://www.flaticon.com/free-icons/lion" title="lion icons">Lion icons created by Freepik - Flaticon</a>
