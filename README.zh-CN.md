<p align="right">
  <a href="README.md">English</a> | <strong>简体中文</strong>
</p>

<p align="center">
  <img src="Resources/Icons/app-icon-1024.png" width="96" height="96" alt="ChirpType Icon" />
</p>

<h1 align="center">ChirpType</h1>

<p align="center">
  极轻量的原生 macOS 系统级语音输入层。<br />
  按住热键说话，把干净的文字直接送到任意输入框 —— 零第三方依赖。
</p>

<p align="center">
  <a href="https://github.com/leeyoung1982/chirptype/releases/latest"><img src="https://img.shields.io/badge/release-v0.1.1-FF5A05?style=flat-square" alt="Release v0.1.1" /></a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-202426?style=flat-square" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Swift-6-202426?style=flat-square" alt="Swift 6" />
  <img src="https://img.shields.io/badge/依赖数-0-5C7544?style=flat-square" alt="Zero Dependencies" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-5C7544?style=flat-square" alt="MIT License" /></a>
</p>

---

> *灵感来自窗外 Butea 树上的夜蟋蟀：整夜像摩斯发报机一样清脆作响。轻轻一按，将声音拍成干净文字。*

## 为什么选择 ChirpType？

市面上的语音输入工具要么锁死云端订阅、要么带着沉重的 Electron / WebView 运行时、要么采用阻碍商用分发的 GPLv3 协议。ChirpType 采用 100% Clean-room 纯原生 Swift（AppKit + SwiftUI）构建，极轻、透明、完全由你自己掌控后端与数据。

| 对比维度 | ChirpType | Electron / Tauri 类工具 | 纯云端锁定工具 |
| --- | --- | --- | --- |
| 应用体积 | **约 2 MB** 原生 `arm64` | 60–350 MB | 视平台而定 |
| 第三方依赖 | **0**（纯 Apple 原生框架） | WebView + 大量依赖 | 依赖云端托管 |
| 开源协议 | **MIT**（可商用、干净自研） | 常见 GPLv3 | 闭源 |
| ASR / LLM 后端 | **任意 OpenAI 兼容协议**（云端或自建） | 部分支持 | 锁死厂商 |
| 全屏焦点保护 | **非激活 `NSPanel` 绝不抢焦点** | 容易抢焦点闪烁 | 视实现而定 |
| 剪贴板保护 | **多类型无损快照 + 自动还原** | 常覆盖原剪贴板 | 视实现而定 |

## 核心特性

- **菜单栏常驻（`LSUIElement`）**：Dock 隐身，设置与历史按需开启。
- **定制三态菜单栏图标与悬浮微胶囊**：固定透明包围盒 `NSPanel` + SwiftUI `.ultraThinMaterial` 弹簧形变，平滑过渡录音实时声波、转写中、处理中、完成与降级提示，跨全屏 Space 不移动光标焦点。
- **灵活的全局触发热键**：
  - 按住说话 PTT（默认右 `Option`，松手即提交）
  - 锁录 Toggle（默认 `Option + Space` 或双击右 `Option`，适合长口述）
  - 录音中按 `Esc` 立即取消（平时绝不拦截 `Esc`）
  - 支持为单个模式绑定直达快捷键
- **BYOK OpenAI 兼容双段流水线**：
  - 自定义 ASR 端点（`/v1/audio/transcriptions`）：直传 16 kHz 单声道 WAV，支持语言提示与专有名词词表 `prompt`
  - 可选 LLM 端点（`/v1/chat/completions`）：自动去口水词、改口自愈、标点格式化与多语翻译；自动剥离推理模型 `<think>...</think>` 块
  - 支持单模式跳过 LLM 或覆盖独立 LLM 端点；同时兼容 HTTPS 云端与局域网 / VPN `http://` 自建端点
  - 所有 API Key 仅存储在 macOS 钥匙串（`studio.butea.chirptype`），导出的配置 JSON 自动脱敏不含密钥
- **多设备音频采集与静音诊断**：底层基于 `AVCaptureSession`，支持任意采样率（如 `44.1 kHz` 内置麦与 `48 kHz` 外置声卡输出并存）和多通道专业声卡而不篡改系统默认输入；内置主声道自适应混音和静音快失败设备名提示。
- **无损剪贴板与安全降级**：自动粘贴前快照剪贴板全部类型数据（文字 / 图片 / 文件等），写入结果并模拟 `Cmd+V`，在可配置延迟后原样还原；遇到密码框、终端 Secure Event Input 或未授辅助功能时自动降级为仅写入剪贴板并给出橙色轻提示。
- **内置可编辑模式与本地历史**：预置 4 套模式（Agent 指令、原样精准、中译英、多语翻译）、全局专有名词词表、JSON 导入导出、可选 `< 60 ms` 极短提示音，以及最近 20 条本地历史一键重复制。

## 下载与安装

1. 前往 [GitHub Releases](https://github.com/leeyoung1982/chirptype/releases/latest) 下载 **`ChirpType-v0.1.1-arm64.zip`**。
2. 解压后将 **`ChirpType.app`** 拖入 `/Applications`（应用程序）目录。
3. 当前 `v0.1.1` 开源构建尚未接入 Apple Developer ID 公证，首次打开请 **右键 `ChirpType.app` → 打开 → 仍要打开**，或在终端执行：

```bash
xattr -dr com.apple.quarantine /Applications/ChirpType.app
open /Applications/ChirpType.app
```

## 快速上手

### 1. 授予系统权限

首次启动会弹出引导页，完成两项授权即可：

- **麦克风权限**：仅在你触发录音时采集语音。
- **辅助功能权限**：用于全局修饰键按住说话（PTT）与无损自动粘贴；未授权时会自动降级为仅写入剪贴板。

### 2. 配置 OpenAI 兼容端点

出厂不内置任何云端地址或密钥，可在引导页或「设置 → 模型端点」中填入任意兼容服务：

| 服务类型 | ASR Base URL 示例 | 模型示例 | API Key |
| --- | --- | --- | --- |
| OpenAI | `https://api.openai.com/v1` | `whisper-1` / `gpt-4o-mini-transcribe` | 必填 |
| Groq | `https://api.groq.com/openai/v1` | `whisper-large-v3-turbo` | 必填 |
| 自建 faster-whisper | `http://<你的主机>:<端口>` | `large-v3-turbo` | 可留空 |
| 本地 / 云端 LLM（润色或翻译） | `http://localhost:11434`（Ollama）或任意 OpenAI 网关 | `qwen2.5`、`gpt-4o-mini` 等 | 可选 / 必填 |

> 提示：全局默认 LLM 地址留空时，会直接输出 ASR 原始转写；你也可以在「模式与词表」中为某个翻译模式单独覆盖专用翻译模型端点。

### 3. 默认快捷键

| 操作 | 默认热键 |
| --- | --- |
| 按住说话（PTT，松手提交） | 右 `Option` |
| 锁录开关（长口述） | `Option + Space` 或双击右 `Option` |
| 取消当前录音 | `Esc` |
| 模式直达切换 | 可在设置页按模式自定义 |

## 四层模块化架构

```text
1. Audio & Trigger Layer
   ├─ AudioInputProvider (AVCaptureSession -> 16 kHz mono WAV + 实时 RMS 电平流)
   └─ TriggerSource      (CGEventTap PTT / Toggle / 模式热键；预留外设触发扩展点)

2. Pipeline Router（OpenAI 兼容）
   ├─ ASREngine          (/v1/audio/transcriptions；预留端侧离线引擎扩展点)
   └─ TransformEngine    (/v1/chat/completions；支持模式级覆盖或跳过)

3. Mode & Storage Store
   ├─ ConfigStore        (~/Library/Application Support/ChirpType/config.json)
   ├─ HistoryStore       (最近 20 条转写历史)
   └─ KeychainStore      (仅存 API Key，macOS 钥匙串)

4. Output Injector
   ├─ AccessibilityInjector  (无损快照剪贴板 -> Cmd+V -> 还原；安全输入自动降级)
   └─ ClipboardOnlyInjector  (纯剪贴板输出 / 兼容未来沙盒构建)
```

## 从源码构建

需要 **macOS 14.0+** 及 **Swift 6 / Xcode 工具链**：

```bash
git clone https://github.com/leeyoung1982/chirptype.git
cd chirptype
swift test
./scripts/build-app.sh release
open "build/ChirpType.app"
```

### 本地固定自签名证书（开发推荐，防止重编掉权限）

临时 ad-hoc 签名每次重编译都会更换程序指纹，导致系统重置「辅助功能」授权。在系统自带 **「钥匙串访问」** 中新建一张免费证书即可根治：

1. 打开 **钥匙串访问**（Keychain Access）。
2. 菜单栏：**钥匙串访问 → 证书助理 → 创建证书...**
3. **名称**填 `ChirpType Local Dev`、**身份类型**选 `自签名根证书`、**证书类型**选 `代码签名`，点击 **创建**。

`scripts/build-app.sh` 会自动识别该证书（也支持 `SIGN_IDENTITY` 环境变量；传 `SIGN_IDENTITY="-"` 可打出纯净的对外 ad-hoc 包）。

## 路线图

- [x] **v0.1.0**：纯原生 Swift 菜单栏常驻、定制三态图标、不抢焦点悬浮微胶囊、PTT/Toggle 热键、OpenAI 兼容 BYOK 双段流水线、无损剪贴板还原、安全框降级与 `AVCaptureSession` 多设备采集。
- [x] **v0.1.1**：升级 Agent 模式结构化排版（全角标点、问句打问号、自然分段、枚举自动转 Markdown 列表）、`<transcript>` 防抢答隔离、低延迟关闭推理思考开关（兼容严格网关 400 自动回退）以及按语种注入 ASR 标点引导词。
- [ ] **v0.2**：按需接入端侧离线 ASR 引擎（Apple `SpeechAnalyzer` / MIT `WhisperKit` / Apache 2.0 `FluidAudio`）、按前台 App 自动切模式、Developer ID 公证与 Sparkle 自动更新。
- [ ] **v0.3+**：通过 `TriggerSource` 接口扩展外接硬件触发适配器（如蓝牙 HID 指环与 USB 麦静音电平边沿触发）。

## Crafted by Butea Studio

<a href="https://github.com/leeyoung1982/chirptype">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Resources/Brand/butea-readme-banner-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="Resources/Brand/butea-readme-banner-light.png">
    <img alt="Butea Studio × oOps" src="Resources/Brand/butea-readme-banner-light.png" width="100%">
  </picture>
</a>

## 开源协议

MIT License — Copyright (c) 2026 Butea Studio，详见 [LICENSE](LICENSE)。
