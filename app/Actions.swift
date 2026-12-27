// The iPhone camera, and the things Lil Boom can do: record a snap, send a text,
// read a chart screenshot, keep a trade log and call out market times.

import AVFoundation
import Contacts
import CoreImage
import CoreMedia
import MessageUI
import Photos
import SwiftUI
import UIKit

// MARK: - Recording

// Records the camera with the microphone: glasses video is saved as it arrives,
// iPhone video is encoded. Saying "done" is trimmed off the end.
final class SnapRecorder: @unchecked Sendable {
  static let shared = SnapRecorder()

  private static let rates: Set<Double> = [8000, 11025, 12000, 16000, 22050, 24000, 32000, 44100, 48000]

  private let lock = NSLock()
  private var armed = false
  private var usesPhone = false
  private var micRate = 0.0
  private var soundRate = 0.0
  private var soundFrames: Int64 = 0
  private var openedAt = Date()
  private var lastFrameAt = Date.distantPast
  private var writer: AVAssetWriter?
  private var glassesVideo: VideoCaptureHandler?
  private var phoneVideo: AVAssetWriterInput?
  private var phoneStart = CMTime.zero
  private var sound: AVAssetWriterInput?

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

  func start(phone: Bool) {
    lock.lock()
    defer { lock.unlock() }
    writer?.cancelWriting()
    clear()
    usesPhone = phone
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

  // Every glasses frame (already compressed), off the main thread.
  func appendVideo(_ sample: CMSampleBuffer) {
    lock.lock()
    defer { lock.unlock() }
    guard armed, !usesPhone else { return }
    lastFrameAt = Date()
    if writer == nil {
      // A video has to begin on a full picture.
      guard sample.isHEVCKeyframe(), open(with: sample) else { return }
    }
    glassesVideo?.appendVideoFrame(sample)
  }

  // Every iPhone camera frame, off the main thread.
  func appendPhoneVideo(_ sample: CMSampleBuffer) {
    lock.lock()
    defer { lock.unlock() }
    guard armed, usesPhone else { return }
    lastFrameAt = Date()
    if writer == nil, !open(with: sample) { return }
    guard let input = phoneVideo, input.isReadyForMoreMediaData else { return }
    var timing = CMSampleTimingInfo(
      duration: .invalid,
      presentationTimeStamp: CMTimeSubtract(CMSampleBufferGetPresentationTimeStamp(sample), phoneStart),
      decodeTimeStamp: .invalid)
    var moved: CMSampleBuffer?
    if CMSampleBufferCreateCopyWithNewTiming(
      allocator: kCFAllocatorDefault, sampleBuffer: sample, sampleTimingEntryCount: 1,
      sampleTimingArray: &timing, sampleBufferOut: &moved) == noErr, let moved
    {
      input.append(moved)
    }
  }

  // Every microphone buffer, off the main thread.
  func appendSound(_ buffer: AVAudioPCMBuffer) {
    lock.lock()
    defer { lock.unlock() }
    micRate = buffer.format.sampleRate
    guard armed, writer != nil, let input = sound, input.isReadyForMoreMediaData, micRate == soundRate,
      let sample = Self.sample(from: buffer, at: soundFrames)
    else { return }
    soundFrames += Int64(buffer.frameLength)
    input.append(sample)
  }

  // Closes the file. Anything that arrived after `cut` is trimmed off.
  func finish(cut: Date?) async -> URL? {
    guard let writer = close(cut: cut) else { return nil }
    await writer.finishWriting()
    return writer.status == .completed ? writer.outputURL : nil
  }

  private func close(cut: Date?) -> AVAssetWriter? {
    lock.lock()
    defer { lock.unlock() }
    // Touching a writer that already failed would crash.
    guard let open = writer, open.status == .writing else {
      clear()
      return nil
    }
    glassesVideo?.stop()
    phoneVideo?.markAsFinished()
    sound?.markAsFinished()
    if let cut {
      let seconds = cut.timeIntervalSince(openedAt)
      if seconds > 0.5 { open.endSession(atSourceTime: CMTime(seconds: seconds, preferredTimescale: 600)) }
    }
    clear()
    return open
  }

  private func clear() {
    armed = false
    writer = nil
    glassesVideo = nil
    phoneVideo = nil
    sound = nil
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

    var newGlasses: VideoCaptureHandler?
    var newPhone: AVAssetWriterInput?
    if usesPhone {
      let settings: [String: Any] = [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: Int(size.width),
        AVVideoHeightKey: Int(size.height),
      ]
      let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
      input.expectsMediaDataInRealTime = true
      guard newWriter.canAdd(input) else { return false }
      newWriter.add(input)
      newPhone = input
    } else {
      newGlasses = VideoCaptureHandler(
        writer: newWriter, width: Int(size.width), height: Int(size.height), sourceFormatHint: format)
    }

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
    newGlasses?.start()
    writer = newWriter
    glassesVideo = newGlasses
    phoneVideo = newPhone
    phoneStart = CMSampleBufferGetPresentationTimeStamp(sample)
    sound = newSound
    soundRate = micRate
    openedAt = Date()
    return true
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

// MARK: - iPhone camera

// The back camera, used instead of the glasses only when the switch is on.
// iPhone stops the camera whenever Lil Boom is not on screen.
final class PhoneCamera: NSObject, @unchecked Sendable, AVCaptureVideoDataOutputSampleBufferDelegate {
  static let shared = PhoneCamera()
  let session = AVCaptureSession()

  // Everything below is only touched on this queue.
  private let queue = DispatchQueue(label: "lilboom.phonecamera")
  private let context = CIContext()
  private var configured = false
  private var sharedAt = Date.distantPast

  static func allowed() async -> Bool {
    await AVCaptureDevice.requestAccess(for: .video)
  }

  func start() {
    queue.async { [self] in
      if !configured { configure() }
      if configured, !session.isRunning { session.startRunning() }
    }
  }

  func stop() {
    queue.async { [self] in
      if session.isRunning { session.stopRunning() }
    }
  }

  private func configure() {
    session.beginConfiguration()
    defer { session.commitConfiguration() }
    // Leave the sound setup to the assistant.
    session.automaticallyConfiguresApplicationAudioSession = false
    if session.canSetSessionPreset(.hd1920x1080) { session.sessionPreset = .hd1920x1080 }
    guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
      let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input)
    else { return }
    let output = AVCaptureVideoDataOutput()
    output.alwaysDiscardsLateVideoFrames = true
    output.setSampleBufferDelegate(self, queue: queue)
    session.addInput(input)
    guard session.canAddOutput(output) else { return }
    session.addOutput(output)
    if let connection = output.connection(with: .video), connection.isVideoRotationAngleSupported(90) {
      connection.videoRotationAngle = 90
    }
    configured = true
  }

  func captureOutput(
    _ output: AVCaptureOutput, didOutput sample: CMSampleBuffer, from connection: AVCaptureConnection
  ) {
    SnapRecorder.shared.appendPhoneVideo(sample)
    // The assistant only needs a few pictures a second.
    guard Date().timeIntervalSince(sharedAt) > 0.2, let pixels = CMSampleBufferGetImageBuffer(sample) else { return }
    sharedAt = Date()
    let picture = CIImage(cvPixelBuffer: pixels)
    guard let made = context.createCGImage(picture, from: picture.extent) else { return }
    let image = UIImage(cgImage: made)
    Task { @MainActor in VisionAI.shared.newPhoneFrame(image) }
  }
}

// What the iPhone camera sees.
struct PhonePreview: UIViewRepresentable {
  final class LayerView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
  }

  func makeUIView(context: Context) -> LayerView {
    let view = LayerView()
    let layer = view.layer as? AVCaptureVideoPreviewLayer
    layer?.session = PhoneCamera.shared.session
    layer?.videoGravity = .resizeAspectFill
    return view
  }

  func updateUIView(_ view: LayerView, context: Context) {}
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

// Used for read-backs, so what you hear is exactly what gets sent. With "my own
// voice" on, it is the Personal Voice they recorded in iPhone Settings.
@MainActor
final class SpokenVoice: NSObject {
  private let voice = AVSpeechSynthesizer()
  // True once the newest words have actually begun to play.
  var started = false

  override init() {
    super.init()
    voice.delegate = self
  }

  static func allow() async -> Bool {
    await withCheckedContinuation { continuation in
      AVSpeechSynthesizer.requestPersonalVoiceAuthorization { @Sendable status in
        continuation.resume(returning: status == .authorized)
      }
    }
  }

  // Their voice, if the switch is on and iPhone lets us use it.
  static var mine: AVSpeechSynthesisVoice? {
    guard UserDefaults.standard.bool(forKey: "myVoice"),
      AVSpeechSynthesizer.personalVoiceAuthorizationStatus == .authorized
    else { return nil }
    return AVSpeechSynthesisVoice.speechVoices().first { $0.voiceTraits.contains(.isPersonalVoice) }
  }

  var isSpeaking: Bool { voice.isSpeaking }

  // Adds to the end of what is being said.
  func queue(_ text: String) {
    speak(text, as: Self.mine)
  }

  private func speak(_ text: String, as chosen: AVSpeechSynthesisVoice?) {
    let utterance = AVSpeechUtterance(string: text)
    if let chosen { utterance.voice = chosen }
    voice.speak(utterance)
  }

  func say(_ text: String) async {
    voice.stopSpeaking(at: .immediate)
    started = false
    let mine = Self.mine
    speak(text, as: mine)
    if mine != nil {
      let began = Date()
      while !started, Date().timeIntervalSince(began) < 2.5, !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(100))
      }
      // A read-back must be heard, so fall back to the normal voice.
      if !started, !Task.isCancelled {
        voice.stopSpeaking(at: .immediate)
        speak(text, as: nil)
      }
    }
    try? await Task.sleep(for: .milliseconds(400))
    while voice.isSpeaking, !Task.isCancelled {
      try? await Task.sleep(for: .milliseconds(100))
    }
  }

  func hush() {
    voice.stopSpeaking(at: .immediate)
  }
}

extension SpokenVoice: AVSpeechSynthesizerDelegate {
  nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
    Task { @MainActor in self.started = true }
  }
}

// MARK: - Chart screenshots

enum Screenshots {
  static var decided: Bool { PHPhotoLibrary.authorizationStatus(for: .readWrite) != .notDetermined }

  static var canRead: Bool {
    let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    return status == .authorized || status == .limited
  }

  // With limited access, new screenshots stay hidden.
  static var limited: Bool { PHPhotoLibrary.authorizationStatus(for: .readWrite) == .limited }

  static func allow() async -> Bool {
    _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
    return canRead
  }

  // The newest screenshot taken after a moment, if there is one.
  static func newest(after: Date) -> PHAsset? {
    let options = PHFetchOptions()
    options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
    options.fetchLimit = 20
    let recent = PHAsset.fetchAssets(with: .image, options: options)
    for i in 0..<recent.count {
      let asset = recent.object(at: i)
      guard let made = asset.creationDate, made > after else { return nil }
      if asset.mediaSubtypes.contains(.photoScreenshot) { return asset }
    }
    return nil
  }

  static func picture(_ asset: PHAsset) async -> UIImage? {
    let options = PHImageRequestOptions()
    options.deliveryMode = .highQualityFormat
    options.isNetworkAccessAllowed = true
    return await withCheckedContinuation { continuation in
      PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) {
        @Sendable data, _, _, _ in
        continuation.resume(returning: data.flatMap { UIImage(data: $0) })
      }
    }
  }
}

// MARK: - Trade log

// Notes spoken out loud, one per line, kept only on the phone.
enum TradeLog {
  static var file: URL {
    URL.documentsDirectory.appendingPathComponent("trade-log.txt")
  }

  static var exists: Bool { !lines().isEmpty }

  private static func stamp(_ format: String) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = format
    return formatter.string(from: Date())
  }

  private static func lines() -> [String] {
    let text = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
    return text.split(separator: "\n").map { String($0) }
  }

  private static func write(_ lines: [String]) -> Bool {
    let text = lines.map { $0 + "\n" }.joined()
    return (try? text.write(to: file, atomically: true, encoding: .utf8)) != nil
  }

  static func add(_ note: String) -> Bool {
    // Never write over a log that is there but cannot be read right now.
    if FileManager.default.fileExists(atPath: file.path), (try? Data(contentsOf: file)) == nil { return false }
    return write(lines() + ["\(stamp("yyyy-MM-dd HH:mm"))  \(note)"])
  }

  static func removeLast() -> String? {
    var all = lines()
    guard let last = all.popLast(), write(all) else { return nil }
    return String(last.dropFirst(16)).trimmingCharacters(in: .whitespaces)
  }

  // Today's notes as "09:41, the note".
  static func today() -> [String] {
    let day = stamp("yyyy-MM-dd")
    return lines().filter { $0.hasPrefix(day) }.map { line in
      let time = line.dropFirst(11).prefix(5)
      let note = line.dropFirst(16).trimmingCharacters(in: .whitespaces)
      return "\(time), \(note)"
    }
  }
}

// MARK: - Market time call-outs

enum MarketClock {
  // Weekdays, New York time.
  private static let calls: [(hour: Int, minute: Int, words: String)] = [
    (8, 25, "Five minutes to 8:30. Check for news."),
    (9, 25, "Five minutes to the New York open."),
    (9, 30, "New York is open. Let the first move show itself."),
    (10, 0, "Ten o'clock. Silver bullet window is open."),
    (11, 0, "Eleven o'clock. Morning window is done. No forcing trades."),
  ]

  // The call that is due now, with a key so it is only said once a day.
  static func due(at now: Date, said: Set<String>) -> (key: String, words: String)? {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/New_York") ?? .current
    let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .weekday], from: now)
    guard let weekday = parts.weekday, (2...6).contains(weekday),
      let hour = parts.hour, let minute = parts.minute
    else { return nil }
    let nowMinutes = hour * 60 + minute
    for call in calls {
      let start = call.hour * 60 + call.minute
      // Two minutes of slack, in case it was busy talking right on time.
      guard nowMinutes >= start, nowMinutes < start + 2 else { continue }
      let key = "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0) \(start)"
      if !said.contains(key) { return (key, call.words) }
    }
    return nil
  }
}
