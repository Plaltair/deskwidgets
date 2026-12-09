# Releasing DeskWidgets

For maintainers. A release is a disk image (`.dmg`) with `DeskWidgets.app` for Apple silicon and Intel, macOS 14 or later.

## The short version

```bash
git tag v0.1.0
git push origin v0.1.0
```

The **Release** workflow runs the tests, builds the app and creates a **draft** release on GitHub with the disk image and its SHA-256.
Download it, try it, then press **Publish**. Nothing is public before that.

Tags look like `v1.2.3` (or `v1.2.3-beta.1`). The number becomes the app's version.

## Before you release: the changelog

In [CHANGELOG.md](../CHANGELOG.md), rename **Unreleased** to the new version with today's date, add an empty **Unreleased** above it, and commit.
`Tools/publish.sh` uses that section as the release notes.

## From your Mac, without GitHub Actions

```bash
Tools/publish.sh 0.1.0
```

It checks that everything is committed and pushed, runs the tests, builds the disk image and creates the same **draft** release.
It needs Xcode and the GitHub CLI (`brew install gh`, `gh auth login`). When you publish the draft, GitHub creates the tag; the
Release workflow notices the release already exists and does nothing.

## Signed or unsigned

| What is set up | File | What users see on first launch |
|---|---|---|
| nothing | `DeskWidgets-x.y.z-unsigned.dmg` | macOS refuses; they must allow it in System Settings > Privacy & Security |
| certificate only | `DeskWidgets-x.y.z-not-notarized.dmg` | macOS still refuses, as above |
| certificate and notarization | `DeskWidgets-x.y.z.dmg` | it opens normally |

For a public project, aim for the last row. It needs a paid [Apple Developer Program](https://developer.apple.com/programs/) membership.

## One-time setup for signing and notarization

1. **Create the certificate.** In Xcode: Settings > Accounts > your team > Manage Certificates > **+** > **Developer ID Application**.
2. **Export it.** In Keychain Access, find "Developer ID Application: …" under *My Certificates*, right-click > Export, save as `certificate.p12` and give it a password.
3. **Create an app-specific password** at [account.apple.com](https://account.apple.com) > Sign-In and Security > App-Specific Passwords.
4. **Find your Team ID** on the [membership page](https://developer.apple.com/account#MembershipDetailsCard) (10 characters).
5. **Add five secrets** to the GitHub repository (Settings > Secrets and variables > Actions > New repository secret):

| Secret | Value |
|---|---|
| `MACOS_CERTIFICATE_P12` | the certificate as text: `base64 -i certificate.p12 \| pbcopy`, then paste |
| `MACOS_CERTIFICATE_PASSWORD` | the password you gave the `.p12` |
| `NOTARY_APPLE_ID` | your Apple Account email |
| `NOTARY_TEAM_ID` | your Team ID |
| `NOTARY_PASSWORD` | the app-specific password |

Then delete `certificate.p12` from your disk. Never commit it, and never paste any of these into an issue.

Pull requests from forks do not receive secrets, and the release workflow only runs for tags, which only people with write access can push.

## Building a release on your own Mac

To build the disk image only, without uploading it. Unsigned, with no setup:

```bash
Tools/release.sh 0.1.0
```

The result is in `dist/`. To sign and notarize, set `SIGN_IDENTITY` (see `security find-identity -v -p codesigning`) and the three `NOTARY_*`
variables first. Type the password with `read -rs NOTARY_PASSWORD && export NOTARY_PASSWORD`, so it does not end up in your shell history.

## Permissions the app declares

The app uses the hardened runtime, which notarization requires. Widget scripts run as its children, so
[`packaging/DeskWidgets.entitlements`](../packaging/DeskWidgets.entitlements) allows them to ask for **AppleScript control of other apps**
(music examples) and the **calendar** (next-event example). macOS still asks the user before granting either.
A new example that needs another protected resource (contacts, photos, camera…) needs an entry there and a usage description in the Xcode project.

## Before publishing

- [ ] CI is green on `main`
- [ ] Open the downloaded app from the disk image on a Mac that did not build it, if you can
- [ ] A widget appears, **Open Config Folder** works, and the music example asks for permission
- [ ] The release notes say what changed
