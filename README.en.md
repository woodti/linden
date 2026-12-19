# Linden

[简体中文](README.md) · [Website](https://woodui.com/linden/en/) · [User guide](https://woodui.com/linden/en/docs/) · [Releases](https://github.com/woodti/linden/releases/latest) · [Issues](https://github.com/woodti/linden/issues)

Turn an idea into a mind map without taking your hands off the keyboard. Linden is a free, [MIT-licensed](LICENSE) Swift app for Apple silicon Macs running macOS 26 or later.

![A weekend in Kyoto, mapped in Linden](docs/overview-en.png)

## Install

```sh
brew install --cask woodti/tap/linden
```

Or [download the notarized DMG](https://woodui.com/linden/download/latest.dmg) and drag Linden to Applications. Sparkle checks for signed updates daily. Manage automatic checks and installation in Settings. If you installed the app manually, use **Linden → Check for Updates** to avoid a duplicate installation.

Linden follows your preferred language. To switch between English and Simplified Chinese, choose **System Settings → General → Language & Region → Applications**, add Linden and reopen it. Existing map titles stay unchanged.

## AI terminal below the canvas

Press **⇧⌘T** or click the terminal icon, choose Codex, Cursor or agy and click Start. Install `codex`, `cursor-agent` or `agy` separately. Each runs in its own session. Switch tools or hide the panel without stopping them. Drag the divider to resize. Stop ends the current session and quitting Linden ends all sessions.

Use **Insert Map Prompt** to fill in instructions, add your request, then review it before sending. Launch Options lets you choose an executable and a working folder. The default folder is `~/Library/Application Support/Linden/Agents`. It is not a sandbox. Only run trusted tools. Review their permissions and billing before use.

## Agent CLI

Homebrew also installs `linden`. If Homebrew asks for trust, review [the cask](https://github.com/woodti/homebrew-tap/blob/main/Casks/linden.rb), then run `brew trust --cask woodti/tap/linden` and retry.

Use `linden live read` and `linden live apply --if-revision <revision>` to edit the open map. Changes appear immediately and each batch is one undo step. Press ⌘Z in the app or use `linden live undo` and `linden live redo`. Only grant trusted local tools access.

Run `linden schema` for machine-readable operations. Snapshot a saved map, apply a batch and open the result as a copy. See the [CLI guide](docs/CLI.md#for-agents).

## Make a map

Press ⌘N and type a title. Return finishes editing. Press Tab to add a child, or Return again to add a sibling. Double-click a topic to rename it.

| Action | Shortcut |
| --- | --- |
| Collapse or expand | Space |
| Move a branch | Drag to a new parent, ⇧Tab to promote, ⌥⌘↑ or ⌥⌘↓ to reorder |
| Find a topic or command | ⌘K |
| Brainstorm or paste an indented outline | ⇧⌘I |
| Undo or redo | ⌘Z or ⇧⌘Z |
| Fit to window | ⌘0 |
| Import Markdown, plain text or Linden JSON | ⌘O |

Use the brush to change branch colors, icons and layout. Export JSON to preserve the complete map, Markdown for an outline, or PNG and PDF to share visible branches. The local library lives at `~/Library/Application Support/Linden/Library.json`.

## Optional AI features

- Apple’s on-device model and system Writing Tools are checked independently. If macOS reports `deviceNotEligible`, you can still type, paste an outline or choose another provider. Linden never switches providers automatically.
- For an OpenAI-compatible Chat Completions service, enter its base URL or full chat endpoint, model ID and API key in Settings. Remote endpoints require HTTPS. Local servers such as Ollama can use `http://localhost:11434/v1` without a key. DeepSeek is an optional preset. Testing a connection reads the model list. If unavailable, enter a model ID manually.
- Keys are stored per URL in Keychain. Confirm the destination before sending the selected topic title and fixed instructions. Provider fees may apply. Review and edit the suggested branches before inserting them.

## Build

Use Swift 6.2 or later with the macOS 26 SDK or newer. The embedded terminal uses [SwiftTerm 1.99.6](https://github.com/migueldeicaza/SwiftTerm/tree/v1.99.6) (MIT). SwiftPM downloads [Sparkle](https://github.com/sparkle-project/Sparkle). The core uses only Apple frameworks.

```sh
swift build
swift test
VERSION=0.7.0 scripts/build-app.sh
```

The app and disk image are written to `dist/`. For independent distribution, use your own bundle ID, signing identities, Sparkle key pair and feed. See [architecture and release instructions](docs/ARCHITECTURE.md).
