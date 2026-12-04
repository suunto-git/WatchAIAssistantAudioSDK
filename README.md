# WatchAIAssistantAudioSDK

An iOS Swift package for the Suunto Watch AI Assistant. It wraps Alibaba Cloud NUI for streaming speech recognition and text-to-speech and uses Opus to convert between watch audio packets and PCM.

## Requirements

- iOS 16 or later and Swift tools 5.9 or later.
- ARM64 iOS devices and ARM64 iOS simulators. The bundled NUI XCFramework contains those two slices.

Version `1.0.0` bundles Alibaba Cloud NUI `2.7.6` (application `037`) and pins `swift-opus` to `0.0.2`. [Alibaba Cloud NUI SDK documentation](https://www.alibabacloud.com/help/en/model-studio/sdk-selection-and-download)

## Installation

In Xcode, choose **File → Add Package Dependencies**, enter `https://github.com/suunto-git/WatchAIAssistantAudioSDK.git`, and select **Exact Version** `1.0.0`. Add the `WatchAIAssistantAudioSDK` library to each iOS app target that uses it.

For a Swift package, add the dependency to `Package.swift`.

```swift
.package(url: "https://github.com/suunto-git/WatchAIAssistantAudioSDK.git", exact: "1.0.0")
```

Then add the product to the consuming target's dependencies.

```swift
.product(name: "WatchAIAssistantAudioSDK", package: "WatchAIAssistantAudioSDK")
```

## Usage

```swift
import WatchAIAssistantAudioSDK
```

| Swift type | Usage |
| --- | --- |
| `STWatchAISpeechSDK` | Start recognition with `startRecognition(configuration:options:handler:)` and stream PCM with `appendPCM(_:)`. Start text-to-speech with `startSynthesis(ticket:options:text:sessionID:handler:)` and receive PCM through the handler. Call `stopRecognition()` or `stopSynthesis()` when the session ends. |
| `STWatchAIOpusDecoder` | Create one decoder per audio stream with `make()`. Pass 60 ms raw Opus packets to `decode(_:)` to obtain 16 kHz, signed 16-bit mono PCM. Pass `nil` for a missing packet to invoke Opus packet loss concealment. |
| `STWatchAIOpusEncoder` | Use `encodeMonoPCM(_:)` to convert 16 kHz, signed 16-bit little-endian mono PCM to raw Opus packets. `frameDurationMilliseconds()` returns `20`. |

The app supplies the NUI speech configuration and credentials at runtime.
