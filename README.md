# PiP Shift

PiP Shift is a Mac menu bar app that moves Chrome’s floating video out of the way of text. Keep watching while you scroll through an article, read a PDF or switch to your editor.

**[Download PiP Shift for Mac](https://github.com/gsoni1/pip-shift/releases/latest/download/PiPShift-macOS.zip)** · [Release notes and checksum](https://github.com/gsoni1/pip-shift/releases/latest)

Requires macOS 14 or later and Google Chrome. One download supports Apple silicon and Intel Macs. No Xcode or Terminal needed.

![Illustrated demo of the floating player moving away from text twice as a document changes sides](Examples/PiPShift.gif)

PiP Shift looks for a clearer spot on the same display and keeps the player’s size. It excludes the video from its screen checks. All processing happens on your Mac.

## Install

1. [Download PiPShift-macOS.zip](https://github.com/gsoni1/pip-shift/releases/latest/download/PiPShift-macOS.zip) and double-click the ZIP if your browser hasn't already expanded it.
2. Drag **PiPShift.app** into **Applications**, then open it from there.
3. Follow the permission prompts below. Keep the app in Applications after setup.

> **First launch**
>
> This build is locally signed and has not been notarized by Apple. If macOS says it can’t verify the developer, only proceed if you trust the download. After trying to open the app, go to **System Settings → Privacy & Security** and select **Open Anyway** for PiP Shift if available. See [Apple’s guide to opening downloaded apps](https://support.apple.com/en-us/102445). If macOS reports damage or malware, stop.

## Get started

1. In PiP Shift, click **Allow…** for **Accessibility** to move the window and **Screen Recording** to locate text behind it. Enable PiP Shift in both sections under **System Settings → Privacy & Security**. The sections may be called **Device Control and Data Access** and **Screen & System Audio Recording**. PiP Shift captures no audio. If macOS asks, quit and reopen the app.
2. Open a video in Chrome and start Picture in Picture. If you use the [Picture-in-Picture Extension by Google](https://chromewebstore.google.com/detail/picture-in-picture-extens/hkgfoiooedgoejojocmhlaklaeopbecg), click its icon or press **⌥P**.
3. Leave **Auto-adjust** on and move your cursor away from the player. Try **Real-time mode** for faster checks or **Instant snap** to skip the slide.

Click the PiP icon in the menu bar to pause automatic moves, run **Check Now**, reopen the panel or quit. **Replay** is a simulated example and works without permissions.

## Faster adjustments

The panel and menu bar have two independent switches. PiP Shift remembers both.

- **Instant snap** asks Chrome to move directly to the new spot. It works at either checking speed and with **Check Now**. Turn it off to use Chrome’s usual window motion. **Replay** shows a simulated example of the selected motion.
- **Real-time mode** checks when the display changes. It uses more CPU and battery, especially when you scroll or switch windows.

| | Standard (default) | Real-time |
| --- | --- | --- |
| Checking for changes behind the player | About every 2 seconds | As the screen changes, up to 20 times per second |
| Minimum pause after a confirmed move | 5 seconds | 0.35 seconds |
| Pause after you drag or resize | 12 seconds | 12 seconds |

Real-time mode checks once when a new player appears. After that, it compares the display with the last accepted layout, excluding the player and cursor. Playback, the player moving on the same display and the end of a cooldown do not by themselves trigger a new move. A change outside PiP, including behind it, allows another check. A different display or a change in the usable area also counts. Small changes may be missed by the reduced-resolution comparison. **Check Now** always does one fresh check, even when automatic moves are paused.

The 12-second pause after a manual drag or resize gives you time to use your chosen position. In Real-time mode, the player stays there after the pause if the background is unchanged. Closing the player stops capture.

Instant snap briefly turns off Chrome’s enhanced accessibility interface for the position write if it was enabled, then restores it immediately. This can briefly affect other tools that use Chrome’s accessibility tree. PiP Shift skips this override while VoiceOver or Switch Control is active. Chrome can still animate moves if the override is unavailable.

After a move, hover over the status in the panel to see the time spent choosing a position and the time from requesting the move to confirming it. These timings exclude the wait for the next screen update.

## Try it offline

Open [Examples/ChromePiP.html](Examples/ChromePiP.html) from your local copy of the project in Chrome. Click **Start PiP**, then **Move text left** or **Move text right**. Make sure the browser is wide enough to leave a blank column. The silent video is drawn locally and the test page makes no network requests. Click **Stop PiP** to end the test.

## Behavior and limitations

- The player keeps its size and stays on the display with the largest part of its frame. PiP Shift uses the area available around the menu bar and Dock.
- PiP Shift leaves the player alone while you hover over it or hold down a mouse button.
- The app starts screen checks only for a matching floating Google Chrome player. It excludes that window so it can analyze the content behind it.
- Apple Vision supplies text rectangles. A second pass checks visual detail and estimates text when Vision is unavailable. The search favors clear locations near edges, tries to preserve your preferred side and skips small improvements. Dense pages, very small text and protected content can cause missed text or imperfect placement. A completely clear area might not exist.
- This build targets Google Chrome's standard video PiP, including other sites that use that same window. It does not inspect the video URL. It does not control an in-page YouTube miniplayer, Safari or other browsers.
- If an untitled or localized floating player isn’t recognized, open the panel, click **Choose…**, then hold your cursor over that player for four seconds. Move the cursor away when the countdown ends. This only selects a floating Chrome window for that session. Chrome must expose a writable Accessibility window position.
- If a move fails, verify the two permissions, reopen Chrome’s floating player and choose **Check Now**. Rebuilding a locally signed executable may require granting permissions again. If System Settings shows PiP Shift enabled but the app still shows **Allow…**, remove its old entry from that permission list and add the updated app with the **+** button. Restart PiP Shift if prompted.

## Privacy

The app uses macOS Accessibility for window matching and movement. ScreenCaptureKit captures the player's display in memory with the player excluded. Standard mode uses individual screenshots. Real-time mode uses a local screen stream with audio disabled. The app requests text locations only, discards the pixels after use and keeps a short-lived hash to skip redundant analysis. No screen images or text are saved or sent anywhere. Pausing Auto-adjust stops the stream. You can revoke either permission in System Settings.

## Build from source (optional)

Developers need Swift 5.10 or newer from Xcode or the Xcode Command Line Tools. There are no third-party dependencies.

```sh
git clone https://github.com/gsoni1/pip-shift.git
cd pip-shift
./Scripts/build-app.sh
open dist/PiPShift.app
```

Run `swift test` to check the placement logic, screen analysis and movement behavior. Open `Package.swift` in Xcode to work on the project. Use the packaged app when testing permissions so macOS sees the intended bundle.

Run `./Scripts/build-app.sh --release-zip` to build and verify a universal, app-only `dist/PiPShift-macOS.zip` without replacing the local app. The script signs locally by default. Set `SIGN_IDENTITY` to a valid Developer ID Application identity for distribution signing. Apple notarization is a separate step. For a local archive containing the app and source together, run `./Scripts/archive.sh` after a regular build.
