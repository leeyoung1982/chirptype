# Butea Voice

Lightweight, native macOS system-level voice input layer written in pure Swift (AppKit + SwiftUI) with zero third-party dependencies.

Hold a global hotkey to speak in any app, transcribe via any OpenAI-compatible ASR endpoint, optionally rewrite or translate with any OpenAI-compatible LLM endpoint, and deliver text via lossless auto-paste or clipboard-only mode.

## Features (MVP v0.1)

- **Menu bar resident (`LSUIElement`)**: Hidden from the Dock; settings and history open on demand.
- **Non-activating floating capsule HUD**: Fixed transparent AppKit `NSPanel` with SwiftUI `.ultraThinMaterial` spring morphing across idle, recording waveform, processing, completion, and fallback alert states. Works across full-screen Spaces without stealing focus.
- **Flexible global triggers**:
  - Push-to-Talk (default: hold Right `Option`)
  - Toggle lock recording (default: `Option + Space` or double-tap Right `Option`)
  - `Esc` cancels active recording (only intercepted while recording)
  - Optional per-mode direct shortcuts
- **BYOK OpenAI-compatible pipeline**:
  - Custom ASR endpoint (`/v1/audio/transcriptions`) with 16 kHz mono WAV upload, optional language, and glossary prompt
  - Optional custom LLM endpoint (`/v1/chat/completions`) for cleanup, formatting, or translation
  - Per-mode LLM endpoint override or direct raw transcription bypass
  - API keys stored exclusively in macOS Keychain (never exported in config JSON)
- **Built-in editable modes**: Agent 指令, 原样精准, 中译英, 多语翻译, plus global glossary and JSON import/export.
- **Lossless clipboard & safe fallback**: Snapshots all pasteboard item types before pasting, writes text with transient marker, sends `Cmd+V`, and restores the original clipboard after a configurable delay. Automatically falls back to clipboard-only when Secure Event Input, password fields, or missing Accessibility permissions are detected.
- **Input device selection**: Follow system default or bind a specific microphone UID without modifying macOS system input settings.
- **Local history & subtle audio cues**: Last 20 transcriptions with one-click copy and optional `< 60 ms` synthesized chimes.

## Architecture

Clean four-layer design ready for future extensions:

1. **Audio & Trigger Layer**: `AudioInputProvider` (CoreAudio + `AVAudioEngine` -> 16 kHz mono WAV + RMS stream) and `TriggerSource` (keyboard PTT/Toggle today; extensible to hardware triggers later).
2. **Pipeline Router**: `ASREngine` and `TransformEngine` protocols backed by OpenAI-compatible `URLSession` clients (extensible to on-device engines).
3. **Mode & Storage Store**: Local JSON configuration and 20-item history in `~/Library/Application Support/ButeaVoice/`, secrets in macOS Keychain.
4. **Output Injector**: `TextInjector` protocol separating `AccessibilityInjector` (direct DMG distribution) from `ClipboardOnlyInjector` (clipboard-only / sandboxed builds).

## Requirements

- macOS 14.0 (Sonoma) or later
- Apple Silicon or Intel Mac with Swift 6 / Xcode toolchain
- Permissions: Microphone + Accessibility (for global modifier PTT and auto-paste)

## Build & Run

Run unit tests:

```bash
swift test
```

Build and package `build/Butea Voice.app`:

```bash
./scripts/build-app.sh release
open "build/Butea Voice.app"
```

Pass `debug` instead of `release` for a faster debug build.

## Sticky Local Code Signing (Recommended for Development)

Without a stable signing identity, ad-hoc rebuilds may require re-granting Accessibility permission in System Settings. You can create a free self-signed certificate once:

1. Open **Keychain Access** (`钥匙串访问`).
2. Menu bar: **Keychain Access -> Certificate Assistant -> Create a Certificate...**
3. Set:
   - **Name**: `Butea Voice Local Dev`
   - **Identity Type**: `Self Signed Root`
   - **Certificate Type**: `Code Signing`
4. Click **Create**.

`scripts/build-app.sh` automatically detects `Butea Voice Local Dev` (or the `SIGN_IDENTITY` environment variable) and falls back to ad-hoc signing if none is present.

## License

MIT License — see [LICENSE](LICENSE).
