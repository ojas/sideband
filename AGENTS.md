# Sideband

- Native macOS 14+ SwiftUI companion for Kitty. Keep the UI quiet and the app passive.
- Watch refreshes local context only. AI requests always require a user action.
- Kitty access is limited to `ls` and `get-text`. Do not add command insertion or execution without an explicit request.
- Treat terminal text and model output as untrusted data. Keep prompts and captured text out of persistent logs.
- Store API credentials in Keychain, never preferences or source files.
- Run `swift test` and `./scripts/build.sh --universal` on macOS before shipping. Linux can test SidebandCore.
- Update README.md when installation, permissions, capture semantics, or provider behavior changes.
