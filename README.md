<p align="right">
  <strong>English</strong> | <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <img src="Resources/Icons/app-icon-1024.png" width="96" height="96" alt="ChirpType Icon" />
</p>

<h1 align="center">ChirpType</h1>

<p align="center">
  Lightweight native macOS system-level voice input layer.<br />
  Hold a key, speak, and land clean text in any app — with zero third-party dependencies.
</p>

<p align="center">
  <a href="https://github.com/leeyoung1982/chirptype/releases/latest"><img src="https://img.shields.io/badge/release-v0.1.1-FF5A05?style=flat-square" alt="Release v0.1.1" /></a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-202426?style=flat-square" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Swift-6-202426?style=flat-square" alt="Swift 6" />
  <img src="https://img.shields.io/badge/dependencies-0-5C7544?style=flat-square" alt="Zero Dependencies" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-5C7544?style=flat-square" alt="MIT License" /></a>
</p>

---

> *Named after the tree crickets living on a Butea tree outside the window — chirping through the night like a Morse telegraph key. One press transmits your voice and turns it straight into clean text.*

## Why ChirpType?

Most voice dictation apps lock you into a cloud subscription, bundle heavy Electron/WebView runtimes, or rely on GPLv3 codebases that block commercial reuse. ChirpType is built clean-room in pure Swift (AppKit + SwiftUI) as an ultra-light, bring-your-own-key voice input layer that works everywhere on macOS.

| Dimension | ChirpType | Electron / Tauri Dictation | Cloud-locked Dictation |
| --- | --- | --- | --- |
| App Size | **~2 MB** native `arm64` | 60–350 MB | Varies |
| Runtime Dependencies | **Zero** (pure Apple frameworks) | WebView + JS/Rust crates | Cloud service |
| License | **MIT** (clean-room, commercial-friendly) | Varies (often GPLv3) | Proprietary |
| ASR & LLM Backends | **Any OpenAI-compatible** (cloud or self-hosted) | Often partial | Locked to vendor |
| Full-Screen Focus Safety | **Non-activating `NSPanel`** | Often steals focus | Varies |
| Clipboard Protection | **Lossless multi-type snapshot + restore** | Often overwrites clipboard | Varies |

## Features

- **Menu bar resident (`LSUIElement`)**: Hidden from the Dock; opens Settings and History only when needed.
- **Custom 3-state menu bar icon & non-activating HUD**: Fixed-bounds transparent `NSPanel` with SwiftUI `.ultraThinMaterial` spring morphing across recording waveform, transcribing, transforming, completion, and fallback warning states. Works seamlessly across full-screen Spaces without moving your cursor.
- **Flexible global triggers**:
  - Push-to-Talk (default: hold Right `Option`)
  - Toggle lock recording (default: `Option + Space` or double-tap Right `Option`)
  - `Esc` cancels active recording (intercepted *only* while recording)
  - Optional per-mode direct shortcuts
- **BYOK OpenAI-compatible two-stage pipeline**:
  - Custom ASR endpoint (`/v1/audio/transcriptions`) with 16 kHz mono WAV upload, optional language hint, and glossary prompt
  - Optional LLM endpoint (`/v1/chat/completions`) for cleanup, self-correction removal, formatting, or translation
  - Per-mode LLM override or raw-transcript bypass; reasoning `<think>...</think>` blocks are stripped automatically
  - Supports HTTP self-hosted endpoints (LAN / VPN / localhost) as well as HTTPS cloud providers
  - API keys stored exclusively in macOS Keychain (`studio.butea.chirptype`) and never included in exported JSON configs
- **Robust multi-device audio capture**: Backed by `AVCaptureSession` so arbitrary sample rates (e.g., 44.1 kHz built-in mic alongside a 48 kHz interface output) and multi-channel audio interfaces work without modifying macOS system defaults. Includes dominant-channel mono mixdown and fast-fail silence diagnostics with the active microphone name.
- **Lossless clipboard & safe fallback**: Captures all pasteboard item types before pasting, writes output with transient marker, posts `Cmd+V`, and restores the original clipboard after a configurable delay. Automatically falls back to clipboard-only when Secure Event Input, password fields, or missing Accessibility permissions are detected.
- **Built-in editable modes & local history**: Ships with 4 editable modes (`Agent 指令`, `原样精准`, `中译英`, `多语翻译`), global glossary, JSON import/export, optional `< 60 ms` synthesized chimes, and the latest 20 transcriptions with one-click copy.

## Download & Install

1. Download **`ChirpType-v0.1.1-arm64.zip`** from [GitHub Releases](https://github.com/leeyoung1982/chirptype/releases/latest).
2. Unzip and drag **`ChirpType.app`** into `/Applications`.
3. Because this open-source `v0.1.1` build is not yet notarized with an Apple Developer ID, on first launch **Right-click `ChirpType.app` -> Open -> Open**, or clear quarantine in Terminal:

```bash
xattr -dr com.apple.quarantine /Applications/ChirpType.app
open /Applications/ChirpType.app
```

## Quick Start

### 1. Grant macOS Permissions

On first launch, ChirpType guides you through two permissions:

- **Microphone**: Used strictly while recording is triggered.
- **Accessibility**: Required for global modifier Push-to-Talk (`Right Option`) and automatic `Cmd+V` pasting. Without Accessibility, ChirpType safely falls back to clipboard-only output.

### 2. Connect an OpenAI-Compatible Endpoint

No endpoints or API keys are hardcoded. Enter any OpenAI-compatible ASR service (and optional LLM service) in **Onboarding** or **Settings -> Providers**:

| Provider Type | Example ASR Base URL | Example Model | API Key |
| --- | --- | --- | --- |
| OpenAI | `https://api.openai.com/v1` | `whisper-1` / `gpt-4o-mini-transcribe` | Required |
| Groq | `https://api.groq.com/openai/v1` | `whisper-large-v3-turbo` | Required |
| Self-hosted faster-whisper | `http://<your-host>:<port>` | `large-v3-turbo` | Optional |
| Local / Cloud LLM (for cleanup/translation) | `http://localhost:11434` (Ollama) or any OpenAI gateway | `qwen2.5`, `gpt-4o-mini`, etc. | Optional / Required |

> Note: If you leave the global LLM Base URL empty, ChirpType outputs the raw ASR transcript directly. You can also override the LLM endpoint per mode (for example, pointing a translation mode to a dedicated translation model).

### 3. Default Hotkeys

| Action | Default Hotkey |
| --- | --- |
| Push-to-Talk (hold to speak, release to submit) | Right `Option` |
| Toggle Lock (hands-free long dictation) | `Option + Space` or double-tap Right `Option` |
| Cancel Active Recording | `Esc` |
| Direct Mode Toggle | Configurable per mode in Settings |

## Architecture

Clean four-layer protocol architecture designed for clean-room extensibility:

```text
1. Audio & Trigger Layer
   ├─ AudioInputProvider (AVCaptureSession -> 16 kHz mono WAV + live RMS stream)
   └─ TriggerSource      (CGEventTap PTT / Toggle / mode shortcuts; extensible to hardware triggers)

2. Pipeline Router (OpenAI-compatible)
   ├─ ASREngine          (/v1/audio/transcriptions; extensible to on-device engines)
   └─ TransformEngine    (/v1/chat/completions; optional per-mode override or bypass)

3. Mode & Storage Store
   ├─ ConfigStore        (~/Library/Application Support/ChirpType/config.json)
   ├─ HistoryStore       (latest 20 transcriptions)
   └─ KeychainStore      (API keys only, macOS Keychain)

4. Output Injector
   ├─ AccessibilityInjector  (lossless pasteboard snapshot -> Cmd+V -> restore; Secure Input fallback)
   └─ ClipboardOnlyInjector  (clipboard-only / future sandboxed builds)
```

## Build from Source

Requires **macOS 14.0+**, Apple Silicon or Intel Mac, and **Swift 6 / Xcode**.

```bash
git clone https://github.com/leeyoung1982/chirptype.git
cd chirptype
swift test
./scripts/build-app.sh release
open "build/ChirpType.app"
```

### Sticky Local Code Signing (Optional, Recommended for Developers)

Ad-hoc rebuilds change the binary `cdhash`, which causes macOS to invalidate Accessibility permission after each rebuild. Create a free self-signed certificate once in **Keychain Access**:

1. Open **Keychain Access** (`钥匙串访问`).
2. Menu bar: **Keychain Access -> Certificate Assistant -> Create a Certificate...**
3. Set **Name** to `ChirpType Local Dev`, **Identity Type** to `Self Signed Root`, and **Certificate Type** to `Code Signing`.
4. Click **Create**.

`scripts/build-app.sh` automatically detects `ChirpType Local Dev` (or `SIGN_IDENTITY` env var). Pass `SIGN_IDENTITY="-"` to build a clean ad-hoc bundle for redistribution.

## Roadmap

- [x] **v0.1.0**: Native Swift menu bar app, 3-state icon, non-activating HUD, PTT/Toggle hotkeys, OpenAI-compatible BYOK ASR + LLM, lossless clipboard restore, Secure Input fallback, and `AVCaptureSession` multi-device capture.
- [x] **v0.1.1**: Structured Agent Mode formatting (punctuation, question-mark detection, semantic paragraphing, Markdown lists), `<transcript>` anti-reply guard, low-latency disable-thinking toggle with strict-gateway fallback, and language-aware ASR punctuation hint.
- [ ] **v0.2**: Optional on-device offline ASR engines (Apple `SpeechAnalyzer` / MIT `WhisperKit` / Apache 2.0 `FluidAudio`), per-app automatic mode switching, Developer ID notarization, and Sparkle auto-updates.
- [ ] **v0.3+**: External hardware trigger adapters via `TriggerSource` (e.g., Bluetooth HID rings and USB mic mute-edge triggers).

## Crafted by Butea Studio

<a href="https://github.com/leeyoung1982/chirptype">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Resources/Brand/butea-readme-banner-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="Resources/Brand/butea-readme-banner-light.png">
    <img alt="Butea Studio × oOps" src="Resources/Brand/butea-readme-banner-light.png" width="100%">
  </picture>
</a>

## License

MIT License — Copyright (c) 2026 Butea Studio. See [LICENSE](LICENSE).
