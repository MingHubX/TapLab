# TapLab

[![macOS](https://github.com/MingHubX/TapLab/actions/workflows/ci.yml/badge.svg)](https://github.com/MingHubX/TapLab/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/MingHubX/TapLab)](https://github.com/MingHubX/TapLab/releases/latest)
[![License](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

**给 Mac 键盘换一种声音。** 在窗口里比较六种音色，调节按下和松手时的音量，也可以打开后台音效，在其他应用里打字时听到相同的声音。

Native keyboard sounds for macOS. Six tones, adjustable release sounds and optional background playback. Runs offline with no typing history or keystroke counts.

[Download TapLab v0.4.0 in English](https://github.com/MingHubX/TapLab/releases/download/v0.4.0/TapLab-0.4.0-macOS-arm64.dmg) for Apple silicon and macOS 14 or later. Open the disk image and drag TapLab to Applications. The app uses an ad hoc signature and has not been notarized by Apple. If macOS blocks it, you can build the included Xcode project locally.

[下载最新版](https://github.com/MingHubX/TapLab/releases/latest) · [试听六种音色](TapLab-Tones.wav?raw=true) · [试听三种模式](TapLab-ABC.wav?raw=true) · [更新记录](CHANGELOG.md)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Panel-Dark.png">
  <img alt="TapLab switch sounds, sample waveforms and playable keyboard" src="Panel.png">
</picture>

## 快速开始

需要 **macOS 14 或更高版本**。预编译包适用于 Apple 芯片的 Mac。v0.4.0 使用英文界面，也可以下载[简体中文版 v0.3.4](https://github.com/MingHubX/TapLab/releases/tag/v0.3.4)。

1. 在 [Releases](https://github.com/MingHubX/TapLab/releases/latest) 下载并打开 `.dmg`，将 TapLab 拖到右侧的「应用程序」文件夹。复制完成后弹出磁盘映像，从「应用程序」打开 TapLab。
2. 在 Blue 和 Silent 下分别敲同一个字母，比较音色。选择 Press & Release，按住空格再松开，用 Release 调节回弹音量。上方波形来自内置录音。
3. 在窗口内试听时可保持 Background Sound 关闭。点击屏幕键帽也能试听，无需输入文字或系统权限。

发布包使用临时签名，未经 Apple 公证。若 macOS 阻止打开，可以按下方步骤从源码构建。更新前请从菜单栏退出旧版。

## 选择声音

[六种音色对比](TapLab-Tones.wav?raw=true)使用相同的打字节奏，每两秒切换一次，依次为青轴、红轴、茶轴、黑轴、静音轴和磁轴模拟。静音轴保留轻微敲击声。磁轴模拟由红轴录音加工而成。

| 模式 | 听到的声音 | [试听文件](TapLab-ABC.wav?raw=true)起点 |
| --- | --- | --- |
| Single · 固定单音 | 每次按下播放同一个声音 | 0 秒 |
| Variation · 多音轮换 | 普通键和空格各自轮换三段录音 | 2.6 秒 |
| Press & Release · 按下与回弹 | 松开时再播放与按下配对的回弹声 | 5.2 秒 |

左右 Command、Control、Shift 和 Option 都可以单独发声。按住不放不会连响。使用 Command 或 Control 组合键时，组合中的字母键不会额外发声。试听文件由音频引擎离线渲染，实际延迟取决于音频设备。

## 后台音效与隐私

- 首次开启 Background Sound 时，在「系统设置 → 隐私与安全性 → 输入监控」中允许 TapLab。按系统提示重启应用，或点击 Try Again。状态显示 Active in other apps 后，切到其他应用试打。
- 开启后台音效时，关闭窗口后仍可从菜单栏切换音色、静音或退出。关闭后台音效、静音或将主音量调至零都会停止全局监听。
- 后台只读监听使用按键代码、修饰键和按下或松开状态来播放声音，不提取输入文字，不保存按键记录或次数。系统安全输入开启时暂停监听。部分密码框可能不启用安全输入，输入敏感内容前可手动关闭后台音效。
- 窗口里的试打文字会在退出时丢弃，请勿在此输入密码。音色、模式、音量和开关偏好只保存在本机。无需联网或麦克风。

**更新后只有窗口内有声音？** 先检查静音、主音量和输入监控。如果旧版授权已经勾选却仍然无效，点击 Show in Finder 确认路径，再到输入监控中用当前应用替换旧条目。音频设备切换后若出现 Retry Audio，请确认系统输出设备可用，再点该按钮。

## 从源码构建

使用 Xcode 27 打开 `TapLab.xcodeproj`，选择 TapLab 和 My Mac，按 ⌘R 运行。项目已包含全部 72 个 WAV 样本，支持离线构建。原有的 Swift Package Manager 入口仍可用于命令行构建和测试。

```sh
git clone https://github.com/MingHubX/TapLab.git
cd TapLab
swift test
./build.sh
open TapLab.app
```

也可以用 Xcode 打开 `Package.swift`。如需测试后台音效，请使用打包后的应用。构建脚本在本机只有一个有效的 Apple Development 身份时使用该身份，否则使用临时签名。可通过 `TAPLAB_SIGN_IDENTITY` 指定签名身份。

## 参与开发与许可

欢迎[报告问题](https://github.com/MingHubX/TapLab/issues/new/choose)或提交改进。测试、工程结构和音频制作步骤见[贡献指南](CONTRIBUTING.md)。

代码采用 [MIT 许可](LICENSE)。原始录音由五位创作者以 CC0 1.0 发布，详见[音源与处理说明](THIRD_PARTY_NOTICES.md)。
