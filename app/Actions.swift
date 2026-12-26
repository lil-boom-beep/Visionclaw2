// The things Lil Boom can do: record a snap and send a text.

import AVFoundation
import Contacts
import CoreMedia
import MessageUI
import Photos
import UIKit

// MARK: - Recording

// Records the glasses video with the microphone. The newest two seconds are held back,
// so the word "done" can be cut off the end.
final class SnapRecorder: @unchecked Sendable {
  static let shared = SnapRecorder()

  private static let holdBack = 2.0
  private static let rates: Set<Double> = [8000, 11025, 12000, 16000, 22050, 24000, 32000, 44100, 48000]

  private let lock = NSLock()
  private var armed = false
  private var micRate = 0.0
  private var soundRate = 0.0
  private var soundFrames: Int64 = 0
  private var lastFrameAt = Date.distantPast
  private var writer: AVAssetWriter?
  private var video: VideoCaptureHandler?
  private var sound: AVAssetWriterInput?
  private var held: [(at: Date, isVideo: Bool, sample: CMSampleBuffer)] = []

  // True once the first picture is in the file.
  var isRunning: Bool {
    lock.lock()
    defer { lock.unlock() }
    return writer != nil
  }

  // Seconds since the camera last gave a frame.
  var quietFor: TimeInterval {
    lock.lock()
    defer { lock.unlock() }
    return Date().timeIntervalSince(lastFrameAt)
  }

  func start() {
    lock.lock()
    defer { lock.unlock() }
    writer?.cancelWriting()
    clear()
    armed = true
    lastFrameAt = Date()
  }

  // Throws the recording away.
  func cancel() {
    lock.lock()
    defer { lock.unlock() }
    writer?.cancelWriting()
    clear()
  }

  // Every camera frame, off the main thread.
  func appendVideo(_ sample: CMSampleBuffer) {
    lock.lock()
    defer { lock.unlock() }
    guard armed else { return }
    lastFrameAt = Date()
    if writer == nil {
      // A video has to begin on a full picture.
      guard sample.isHEVCKeyframe(), open(with: sample) else { return }
    }
    hold(sample, isVideo: true)
  }

  // Every microphone buffer, off the main thread.
  func appendSound(_ buffer: AVAudioPCMBuffer) {
    lock.lock()
    defer { lock.unlock() }
    micRate = buffer.format.sampleRate
    guard armed, writer != nil, sound != nil, micRate == soundRate,
      let sample = Self.sample(from: buffer, at: soundFrames)
    else { return }
    soundFrames += Int64(buffer.frameLength)
    hold(sample, isVideo: false)
  }

  // Closes the file. Anything that arrived after `cut` is left out.
  func finish(cut: Date?) async -> URL? {
    let parts = close()
    guard let writer = parts.writer else { return nil }
    for item in parts.held where item.at <= (cut ?? .distantFuture) {
      if item.isVideo {
        parts.video?.appendVideoFrame(item.sample)
      } else if let input = parts.sound, input.isReadyForMoreMediaData {
        input.append(item.sample)
      }
      // Give the writer a moment so it does not drop the last pieces.
      try? await Task.sleep(for: .milliseconds(3))
    }
    parts.video?.stop()
    parts.sound?.markAsFinished()
    await writer.finishWriting()
    return writer.status == .completed ? writer.outputURL : nil
  }

  private func close() -> (
    writer: AVAssetWriter?, video: VideoCaptureHandler?, sound: AVAssetWriterInput?,
    held: [(at: Date, isVideo: Bool, sample: CMSampleBuffer)]
  ) {
    lock.lock()
    defer { lock.unlock() }
    let parts = (writer: writer, video: video, sound: sound, held: held)
    clear()
    return parts
  }

  private func clear() {
    armed = false
    writer = nil
    video = nil
    sound = nil
    held = []
    soundFrames = 0
    soundRate = 0
  }

  private func open(with sample: CMSampleBuffer) -> Bool {
    guard let format = CMSampleBufferGetFormatDescription(sample) else { return false }
    let size = CMVideoFormatDescriptionGetDimensions(format)
    let url = FileManager.default.temporaryDirectory
      .appendingPathComponent("snap_\(Int(Date().timeIntervalSince1970 * 1000)).mov")
    guard size.width > 0, size.height > 0, let newWriter = try? AVAssetWriter(outputURL: url, fileType: .mov)
    else { return false }
    let newVideo = VideoCaptureHandler(
      writer: newWriter, width: Int(size.width), height: Int(size.height), sourceFormatHint: format)

    var newSound: AVAssetWriterInput?
    if micRate > 0 {
      let settings: [String: Any] = [
        AVFormatIDKey: kAudioFormatMPEG4AAC,
        AVSampleRateKey: Self.rates.contains(micRate) ? micRate : 44100,
        AVNumberOfChannelsKey: 1,
      ]
      let input = AVAssetWriterInput(mediaType: .audio, outputSettings: settings)
      input.expectsMediaDataInRealTime = true
      if newWriter.canAdd(input) {
        newWriter.add(input)
        newSound = input
      }
    }

    guard newWriter.startWriting() else { return false }
    newWriter.startSession(atSourceTime: .zero)
    newVideo.start()
    writer = newWriter
    video = newVideo
    sound = newSound
    soundRate = micRate
    return true
  }

  private func hold(_ sample: CMSampleBuffer, isVideo: Bool) {
    held.append((at: Date(), isVideo: isVideo, sample: sample))
    let cutoff = Date().addingTimeInterval(-Self.holdBack)
    var written = 0
    for item in held {
      if item.at > cutoff { break }
      if item.isVideo {
        video?.appendVideoFrame(item.sample)
      } else if let sound, sound.isReadyForMoreMediaData {
        sound.append(item.sample)
      }
      written += 1
    }
    held.removeFirst(written)
  }

  // Copies the mic buffer into the form the video writer wants.
  private static func sample(from buffer: AVAudioPCMBuffer, at frame: Int64) -> CMSampleBuffer? {
    let rate = buffer.format.sampleRate
    let count = Int(buffer.frameLength)
    guard count > 0, let source = buffer.floatChannelData?[0],
      let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
      let mono = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: buffer.frameLength),
      let target = mono.floatChannelData?[0]
    else { return nil }
    mono.frameLength = buffer.frameLength
    for i in 0..<count { target[i] = source[i * buffer.stride] }

    var timing = CMSampleTimingInfo(
      duration: CMTime(value: 1, timescale: CMTimeScale(rate)),
      presentationTimeStamp: CMTime(value: frame, timescale: CMTimeScale(rate)),
      decodeTimeStamp: .invalid)
    var made: CMSampleBuffer?
    guard
      CMSampleBufferCreate(
        allocator: kCFAllocatorDefault, dataBuffer: nil, dataReady: false, makeDataReadyCallback: nil,
        refcon: nil, formatDescription: format.formatDescription, sampleCount: CMItemCount(count),
        sampleTimingEntryCount: 1, sampleTimingArray: &timing, sampleSizeEntryCount: 0,
        sampleSizeArray: nil, sampleBufferOut: &made) == noErr,
      let made,
      CMSampleBufferSetDataBufferFromAudioBufferList(
        made, blockBufferAllocator: kCFAllocatorDefault, blockBufferMemoryAllocator: kCFAllocatorDefault,
        flags: 0, bufferList: mono.audioBufferList) == noErr
    else { return nil }
    return made
  }
}

// MARK: - Contacts

struct Person {
  let name: String
  let number: String
}

enum PhoneBook {
  // Words said around a name that are usually not part of it.
  private static let extras: Set<String> = [
    "my", "homeboy", "home", "boy", "hb", "homie", "bro", "dawg", "homegirl", "friend",
  ]

  static func allowed() async -> Bool {
    await withCheckedContinuation { continuation in
      CNContactStore().requestAccess(for: .contacts) { @Sendable ok, _ in
        continuation.resume(returning: ok)
      }
    }
  }

  // Contacts that match a spoken name. More than one means it has to ask which.
  static func find(_ spoken: String) -> [Person] {
    if spoken.filter(\.isNumber).count >= 7, !spoken.contains(where: \.isLetter) {
      return [Person(name: spoken, number: spoken)]
    }
    var people: [(person: Person, names: [String], words: Set<String>)] = []
    let keys: [CNKeyDescriptor] = [
      CNContactGivenNameKey as NSString, CNContactFamilyNameKey as NSString,
      CNContactNicknameKey as NSString, CNContactPhoneNumbersKey as NSString,
    ]
    try? CNContactStore().enumerateContacts(with: CNContactFetchRequest(keysToFetch: keys)) { contact, _ in
      let numbers = contact.phoneNumbers
      let mobile = numbers.first { $0.label == CNLabelPhoneNumberiPhone || $0.label == CNLabelPhoneNumberMobile }
      guard let number = (mobile ?? numbers.first)?.value.stringValue else { return }
      let full = "\(contact.givenName) \(contact.familyName)".trimmingCharacters(in: .whitespaces)
      let name = full.isEmpty ? contact.nickname : full
      guard !name.isEmpty else { return }
      let names = [contact.givenName, contact.nickname, full].map { words($0).joined(separator: " ") }
      people.append((Person(name: name, number: number), names, Set(words(full) + words(contact.nickname))))
    }

    func match(_ wanted: [String]) -> [Person] {
      guard !wanted.isEmpty else { return [] }
      let joined = wanted.joined(separator: " ")
      var found = people.filter { $0.names.contains(joined) }
      if found.isEmpty { found = people.filter { Set(wanted).isSubset(of: $0.words) } }
      // The same number saved twice is one person.
      var seen = Set<String>()
      return found.map(\.person).filter { seen.insert(String($0.number.filter(\.isNumber).suffix(10))).inserted }
    }

    let said = words(spoken)
    let exact = match(said)
    return exact.isEmpty ? match(said.filter { !extras.contains($0) }) : exact
  }

  private static func words(_ text: String) -> [String] {
    text.lowercased().split { !$0.isLetter && !$0.isNumber }.map { String($0) }
  }
}

// MARK: - Sending

enum TextShortcut {
  static let name = "Lil Boom Text"

  // Runs the user's shortcut, which sends the message without a tap.
  static func url(to number: String, message: String) -> URL? {
    guard let data = try? JSONSerialization.data(withJSONObject: ["to": number, "message": message])
    else { return nil }
    func encoded(_ text: String) -> String {
      text.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
    }
    var link = "shortcuts://x-callback-url/run-shortcut?name=\(encoded(name))&input=text"
    link += "&text=\(encoded(String(decoding: data, as: UTF8.self)))"
    link += "&x-success=\(encoded("cameraaccess://lilboom?sent=1"))"
    link += "&x-cancel=\(encoded("cameraaccess://lilboom?sent=0"))"
    link += "&x-error=\(encoded("cameraaccess://lilboom?sent=0"))"
    return URL(string: link)
  }
}

@MainActor
enum TopScreen {
  static var controller: UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    var top = scenes.first { $0.activationState == .foregroundActive }?.keyWindow?.rootViewController
    while let next = top?.presentedViewController { top = next }
    return top
  }
}

// The normal iPhone message sheet, filled in. The user taps send.
@MainActor
final class MessageSheet: NSObject {
  private var waiting: CheckedContinuation<Bool, Never>?

  func send(to number: String, message: String) async -> Bool {
    guard waiting == nil, MFMessageComposeViewController.canSendText(), let screen = TopScreen.controller
    else { return false }
    let sheet = MFMessageComposeViewController()
    sheet.recipients = [number]
    sheet.body = message
    sheet.messageComposeDelegate = self
    sheet.isModalInPresentation = true
    return await withCheckedContinuation { continuation in
      waiting = continuation
      screen.present(sheet, animated: true)
    }
  }
}

extension MessageSheet: @preconcurrency MFMessageComposeViewControllerDelegate {
  func messageComposeViewController(
    _ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult
  ) {
    controller.dismiss(animated: true)
    waiting?.resume(returning: result == .sent)
    waiting = nil
  }
}

// MARK: - Photos and sharing

enum CameraRoll {
  static func allowed() async -> Bool {
    let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
    return status == .authorized || status == .limited
  }

  static func save(_ url: URL) async -> Bool {
    guard await allowed() else { return false }
    do {
      try await PHPhotoLibrary.shared().performChanges { @Sendable in
        _ = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
      }
      return true
    } catch {
      return false
    }
  }

  // The iPhone share sheet. True if they finished sharing.
  @MainActor
  static func share(_ url: URL) async -> Bool {
    guard let screen = TopScreen.controller else { return false }
    let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
    sheet.popoverPresentationController?.sourceView = screen.view
    return await withCheckedContinuation { continuation in
      var finished = false
      sheet.completionWithItemsHandler = { _, completed, _, _ in
        guard !finished else { return }
        finished = true
        continuation.resume(returning: completed)
      }
      screen.present(sheet, animated: true)
    }
  }
}

// MARK: - The iPhone's own voice

// Used for read-backs, so what you hear is exactly what gets sent.
@MainActor
final class SpokenVoice {
  private let voice = AVSpeechSynthesizer()

  func say(_ text: String) async {
    voice.stopSpeaking(at: .immediate)
    voice.speak(AVSpeechUtterance(string: text))
    try? await Task.sleep(for: .milliseconds(400))
    while voice.isSpeaking, !Task.isCancelled {
      try? await Task.sleep(for: .milliseconds(100))
    }
  }

  func hush() {
    voice.stopSpeaking(at: .immediate)
  }
}
