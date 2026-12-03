# Sideband

A quiet macOS companion beside [Kitty](https://sw.kovidgoyal.net/kitty/). Capture what is happening in a terminal, ask for an explanation, and keep working.

Native SwiftUI. No web server, Electron, Python runtime, or package dependencies.

![Sideband’s native window showing a local demo capture](docs/sideband.png)

## Install

Requires **macOS 14 or later**, Kitty with its standalone `kitten` executable, and Apple's Command Line Tools (`xcode-select --install`).

```sh
git clone https://github.com/ojas/sideband.git
cd sideband
./scripts/install.sh
```

This builds for your Mac, installs into `~/Applications`, and opens Sideband. Quit an existing copy before installing an update. The app is ad-hoc signed; it is not notarized. Build your own copy with the command above, or download the universal app ZIP from a successful [Build & test run](https://github.com/ojas/sideband/actions). A downloaded build may require macOS **Privacy & Security → Open Anyway**.

## Connect Kitty once

Create a private directory for the socket:

```sh
mkdir -p ~/.local/state/sideband
chmod 700 ~/.local/state/sideband
```

Add these settings to `~/.config/kitty/kitty.conf`:

```conf
allow_remote_control password
remote_control_password "" ls get-text
listen_on unix:${HOME}/.local/state/sideband/kitty-{kitty_pid}
```

**Quit and reopen Kitty**; reloading its configuration does not create the socket. In Sideband Settings, click **Discover**, select your Kitty instance if there are several, then press **⌘R** in the companion window. The normal app-bundle path to `kitten` is discovered automatically; Homebrew and user installations are also checked. You can set an explicit path and Unix socket in Settings.

This configuration grants unauthenticated clients access only to `ls` and `get-text`; access to the socket directory is restricted to your account. Review any existing `allow_remote_control`, `listen_on`, and `remote_control_password` settings before combining them: broader existing permissions still apply. [Kitty's authorization documentation](https://sw.kovidgoyal.net/kitty/conf/#opt-kitty.remote_control_password) explains the options.

## Use

1. Choose a terminal from the picker. Sideband stays pinned to that terminal across focus changes.
2. Choose **Screen**, **Scrollback**, **Last command**, or **Selection**. Last command requires [Kitty shell integration](https://sw.kovidgoyal.net/kitty/shell-integration/).
3. Press **⌘R** to refresh, or turn on **Watch** to refresh the local preview periodically.
4. Review or edit the preview, then choose **Explain**, **Find the problem**, **Next step**, or type a question.

Watch is off on launch. It captures locally and makes **no AI requests**. Editing, asking, and copying for ChatGPT pause Watch so the context stays still. Changing terminals or capture scope clears the conversation. If a selected terminal closes, Sideband stops watching and asks you to choose another.

| Shortcut | Action |
| --- | --- |
| ⌘R | Refresh terminal context |
| ⇧⌘W | Toggle Watch |
| ⌘Return | Ask the typed question |
| ⇧⌘C | Copy context and question for ChatGPT |
| ⌘, | Settings |

The menu bar keeps Sideband available after its window closes. Settings includes an optional **Keep above other windows** toggle. Window positioning uses the normal macOS window controls; no Accessibility or Screen Recording permissions are needed.

## Choose an assistant

- **OpenAI:** save an API key in Settings. It is stored in macOS Keychain, separate from preferences. The model is editable (default `gpt-5-mini`). API billing is separate from a ChatGPT subscription.
- **Ollama:** start a local Ollama server and pull a model, for example `ollama pull qwen3:8b`. Choose Ollama and enter the installed model name. Only loopback server addresses are accepted; HTTP redirects are rejected for both providers.
- **ChatGPT:** click **Copy for ChatGPT** and paste into your existing conversation. This needs no API key. It copies the filtered preview, question, and current conversation to your clipboard. It does not send them automatically.

Suggestions include a Copy button. Sideband has no command insertion or execution controls, and supplies no tools to the model.

## Capture and privacy

Sideband reads Kitty's **display text**, not a lossless process I/O stream. It sees echoed commands and combined terminal output; it cannot reliably label stdin, stdout, stderr, or exit status. It does not log keystrokes or read shell-history or project files. Kitty's window-list response can include process arguments and environment fields; Sideband's decoder discards these. Only the editable context and conversation go to the assistant, not window metadata such as titles or working directories.

Known token shapes, credential assignments, authorization headers, credential-bearing URLs, and private-key blocks are filtered before previewing and again before sending or copying. Filtering is best effort: **review the preview** for anything else sensitive. Recent context is capped at 40,000 characters; earlier text is omitted. The subprocess collector has a separate bounded output buffer and timeout.

Captures and conversations live in memory, with no session archive or analytics. Only connection, model, and window preferences are saved. AI requests include the preview, your question, and up to four recent conversation turns. Replies show which capture they refer to. OpenAI requests use `store: false`; this is not a zero-retention guarantee and the provider's policies still apply. Copying puts the same content onto the system clipboard. **File → Forget Capture & Conversation** clears the in-app session; it does not clear the system clipboard or provider-side records.

## Develop

```sh
swift test
./scripts/build.sh                  # dist/Sideband.app and dist/Sideband.zip
./scripts/build.sh --universal      # Apple Silicon + Intel
open dist/Sideband.app --args --demo # local fixture; no Kitty needed
```

Core tests also run on Linux with Swift 5.9+. CI runs the tests on macOS, builds a universal app, and uploads the ZIP. A real Kitty session and a configured AI provider are needed to verify live behavior end to end.

`SidebandCore` owns Kitty decoding, read-only collection, bounded subprocesses, filtering, request construction, and response decoding. The app target owns the native UI, Keychain, preferences, capture lifecycle, and Watch. Neither target exposes a general command-execution API to the assistant.

Protocol references: [Kitty remote control](https://sw.kovidgoyal.net/kitty/remote-control/) · [OpenAI Responses API](https://developers.openai.com/api/reference/resources/responses/methods/create) · [Ollama chat API](https://docs.ollama.com/api/chat).
