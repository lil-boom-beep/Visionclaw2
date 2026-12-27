"""Turns Meta's Camera Access sample into Lil Boom.

Run from the toolkit's samples/CameraAccess folder:  python3 -I patch.py <folder with our files>
Every edit must match, so a changed sample stops the build instead of shipping a broken app.
"""

import json
import pathlib
import plistlib
import shutil
import sys

ours = pathlib.Path(sys.argv[1])


def swap(path, old, new, times=1):
    path = pathlib.Path(path)
    text = path.read_text()
    if text.count(old) != times:
        raise SystemExit(f"Could not patch {path.name}: expected {times} match(es) for {old!r}")
    path.write_text(text.replace(old, new))


# Our screen and assistant.
# The project only builds files it already lists, so both of ours go into one.
pathlib.Path("CameraAccess/Views/MainAppView.swift").write_text(
    (ours / "MainAppView.swift").read_text() + "\n" + (ours / "Actions.swift").read_text())

# Settings iOS reads from the app.
plist = pathlib.Path("CameraAccess/Info.plist")
info = plistlib.loads(plist.read_bytes())
# Wi-Fi streaming needs a paid Apple permission, so use Bluetooth only.
for key in ("NSLocalNetworkUsageDescription", "NSBonjourServices",
            "NSAccessorySetupKitSupports", "WiFiAwareServices"):
    info.pop(key, None)
info["UIBackgroundModes"].append("external-accessory")
info["UISupportedExternalAccessoryProtocols"] = ["com.meta.ar.wearable"]
info["CFBundleDisplayName"] = "Lil Boom"
info["NSMicrophoneUsageDescription"] = "Lets you talk to the AI."
info["NSSpeechRecognitionUsageDescription"] = "Listens for your wake word and question."
info["NSContactsUsageDescription"] = "Finds who you want to text."
info["NSCameraUsageDescription"] = "Uses the iPhone camera when you switch it on."
info["NSPhotoLibraryAddUsageDescription"] = "Saves the videos you record."
info["NSPhotoLibraryUsageDescription"] = "Reads your newest screenshot so it can go over your chart."
info["PHPhotoLibraryPreventAutomaticLimitedAccessAlert"] = True
plist.write_bytes(plistlib.dumps(info))

view_model = "CameraAccess/ViewModels/CameraViewModel.swift"
# Hand every frame to the assistant, also while the phone is locked.
swap(view_model,
     "  private func presentVideoFrame(_ image: UIImage) {\n",
     "  private func presentVideoFrame(_ image: UIImage) {\n    VisionAI.shared.newFrame(image)\n")
# The sample shuts the camera off when you leave the app. Keep it on while the assistant is on.
swap(view_model,
     "    guard hasSession, hasStream, sessionState != .stopping else { return }\n",
     "    guard !VisionAI.shared.isOn, hasSession, hasStream, sessionState != .stopping else { return }\n")

# Hand compressed frames to the snap recorder.
swap(view_model,
     "      self.appendVideoFrame(frame)\n",
     "      self.appendVideoFrame(frame)\n      SnapRecorder.shared.appendVideo(frame.sampleBuffer)\n")

# Better picture: the biggest video size, at a frame rate that keeps each frame clean.
swap(view_model,
     "      resolution: StreamingResolution.low,\n      frameRate: 24\n",
     "      resolution: StreamingResolution.high,\n      frameRate: 15\n")
# Let the assistant take a real photo while the video keeps running.
swap(view_model,
     "  func capturePhoto() {\n",
     "  func photoForAssistant() -> Bool {\n"
     "    guard isStreaming, !isCapturingPhoto else { return false }\n"
     "    return camera?.stream.capturePhoto(format: .jpeg) ?? false\n"
     "  }\n\n"
     "  func capturePhoto() {\n")
# The assistant's photo goes to the assistant, not to the on-screen preview.
swap(view_model,
     "  private func handlePhotoData(_ data: PhotoData) {\n",
     "  private func handlePhotoData(_ data: PhotoData) {\n"
     "    if !isCapturingPhoto, let image = UIImage(data: data.data) {\n"
     "      VisionAI.shared.gotPhoto(image)\n"
     "      return\n"
     "    }\n")
# A missed assistant photo is not worth a pop-up; a video frame is used instead.
swap(view_model,
     "  private func handleStreamError(_ error: StreamError) {\n",
     "  private func handleStreamError(_ error: StreamError) {\n"
     "    if VisionAI.shared.isOn, !isCapturingPhoto, error == .photoCaptureFailed { return }\n")

swap("CameraAccess/Views/CameraView.swift",
     "    .navigationBarHidden(true)\n",
     "    .navigationBarHidden(true)\n    .onAppear { VisionAI.shared.attach(viewModel) }\n")

# Our own app ID (Debug and Release).
swap("CameraAccess.xcodeproj/project.pbxproj",
     "PRODUCT_BUNDLE_IDENTIFIER = com.meta.wearables.external.CameraAccess;",
     "PRODUCT_BUNDLE_IDENTIFIER = local.visionclaw.gen2;",
     times=2)

# Our app icon.
icons = pathlib.Path("CameraAccess/Assets.xcassets/AppIcon.appiconset")
for old in icons.glob("*.jpeg"):
    old.unlink()
shutil.copy(ours / "icon.png", icons / "icon.png")
(icons / "Contents.json").write_text(json.dumps({
    "images": [{"filename": "icon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
    "info": {"author": "xcode", "version": 1},
}, indent=2))
