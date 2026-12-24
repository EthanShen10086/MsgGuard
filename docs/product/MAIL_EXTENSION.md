# macOS Mail Extension

MsgGuard filters **macOS Mail.app** messages using the same `HybridFilterEngine` as the iOS SMS extension.

## Platform note

iOS does **not** expose a system Mail filter API. This target is **macOS only** (MailKit `MEExtension`).

## Setup

```bash
cd apps/macos
xcodegen generate
xcodebuild -scheme MsgGuardMailHost -destination 'platform=macOS' build
```

Enable in **Mail → Settings → Extensions → MsgGuard Mail**.

## Classification flow

1. First pass: if `rawData` is unavailable → `MEMessageActionDecision.invokeAgainWithBody`
2. Second pass: parse RFC822 plain text + subject, run `HybridFilterEngine`
3. Spam → action chosen by the user in the MsgGuard Mail host app (`flag` / `moveToJunk` / `moveToTrash`; default `moveToJunk`)

## Distribution

- **TestFlight / Mac App Store**: `bundle exec fastlane mac mail_testflight`
- **Developer ID + notarization**: `bundle exec fastlane mac mail_notarize`

See [MACOS_MAIL_ASC.md](../app-store/MACOS_MAIL_ASC.md).

## Behavior

- Reads `FilterConfig` + models from App Group `group.com.ethanshen.msgguard`
- Classifies `subject + preview` via L0/L1/L2
- Spam-like messages → action from the user-configurable **spam handling policy**:
  - `flag` — 仅标记：`MEMessageAction.flag(.red)`, message stays in the inbox
  - `moveToJunk` — 移入垃圾邮件 (default): `MEMessageAction.moveToJunk`
  - `moveToTrash` — 移入废纸篓 (legacy behaviour): `MEMessageAction.moveToTrash`
- Policy is stored in App Group `UserDefaults` (`group.com.ethanshen.msgguard`, key `mailSpamActionPolicy`).
  Missing or unknown values resolve to `moveToJunk`. **Note:** releases before this change always moved spam to Trash;
  after upgrading, users who relied on that should pick “Move to Trash” once in the host app.
- The extension writes a heartbeat (`mailExtensionLastActivity`) on every completed classification; the host app
  shows it as a live status banner with a Re-check button (MailKit has no public API to query whether an extension is enabled).

## Requirements

- macOS 14+
- Mail extension capability (Apple Developer portal)
- Shared App Group with iOS app for rules/model sync
