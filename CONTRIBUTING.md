# 参与 TapLab 开发

## 报告问题

请先查看已有的 [Issues](https://github.com/MingHubX/TapLab/issues)。提供 TapLab 和 macOS 版本、芯片类型、音频输出设备、复现步骤和期望结果。涉及后台播放时，请补充窗口底部显示的状态。用无敏感内容的测试按键复现，避免上传真实输入记录、私人路径、证书或令牌。

## 找到相关代码

| 位置 | 职责 |
| --- | --- |
| `Sources/TapLab/App.swift` | 窗口、菜单栏、试听区与本机偏好 |
| `Sources/TapLab/GlobalSound.swift` | 只读键盘事件、授权和暂停状态 |
| `Sources/TapLab/Instrument.swift` | 按下与松开配对、长按去重和样本轮换 |
| `Sources/TapLab/Audio.swift` | 录音加载、缓存和 AVAudioEngine 播放 |
| `Sources/TapLab/Panel.swift`、`Keyboard.swift` | SwiftUI 控件和可试听键盘 |
| `Tools/Info.plist`、`build.sh` | 版本号、打包和签名 |

## 提交前验证

从 `main` 新建分支，每次改动集中解决一个问题。修复 bug 时请加入可以复现问题的测试。涉及键盘事件时使用 `TestSource` 模拟输入，不记录用户输入。涉及声音时优先使用离线渲染，检查按下、松开和静音后的波形。

```sh
swift test
TAPLAB_SIGN_IDENTITY=- ./build.sh .build/Check/TapLab.app
codesign --verify --strict .build/Check/TapLab.app
```

测试会在 `.build/` 生成 `Panel.png`、`TapLab-ABC.wav` 和 `TapLab-Tones.wav`。界面或音色变化时，确认预览正确后再更新仓库根目录的对应文件。请在 Pull Request 中说明复现步骤、修复方法和测试结果。界面修改请附截图，音色修改请注明素材来源和许可。

## 可选的音频制作

日常构建无需重新制作音频。重做样本会覆盖仓库内的 WAV 文件。请准备 Python 3.8 或更新版本、ffmpeg 和[原始录音](THIRD_PARTY_NOTICES.md)的高质量 MP3 预览。剪辑点按这些预览标定，其他编码格式可能存在时间偏差。

将文件放入 `.build/sources/`。青轴录音按 Freesound 编号 421581 到 421584 依次命名为 `key1.mp3` 到 `key4.mp3`。其余按音色命名为 `red.mp3`、`brown.mp3`、`black.mp3`、`silent.mp3`。

```sh
python3 Tools/prepare_samples.py .build/sources
python3 Tools/prepare_tones.py .build/sources
swift test
```
