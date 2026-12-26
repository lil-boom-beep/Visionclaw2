// Lil Boom: voice + vision assistant for Ray-Ban Meta glasses.
// This file replaces MainAppView.swift in Meta's Camera Access sample.

import AVFoundation
import MWDATCore
import Observation
import Speech
import SwiftUI
import UIKit

struct MainAppView: View {
  let wearables: WearablesInterface
  var viewModel: WearablesViewModel

  var body: some View {
    VStack(spacing: 0) {
      if viewModel.registrationState == .registered {
        CameraView(wearables: wearables, wearablesVM: viewModel)
          .frame(maxHeight: .infinity)
      } else {
        HomeScreenView(viewModel: viewModel)
          .frame(maxHeight: .infinity)
      }
      VisionAIBar()
    }
    .background(Color.black.ignoresSafeArea())
  }
}

// MARK: - The panel at the bottom of the screen

struct VisionAIBar: View {
  @AppStorage("wakeWord") private var wakeWord = "Lil Boom"
  @State private var showSettings = false

  private static let brand = LinearGradient(
    colors: [.cyan, .purple, .pink], startPoint: .leading, endPoint: .trailing)

  var body: some View {
    let ai = VisionAI.shared
    let name = wakeWord.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Lil Boom" : wakeWord
    VStack(spacing: 10) {
      HStack(spacing: 12) {
        Orb(phase: ai.phase)
        VStack(alignment: .leading, spacing: 3) {
          HStack(spacing: 6) {
            Text(name.uppercased())
              .font(.caption.weight(.heavy))
              .tracking(2)
              .foregroundStyle(Self.brand)
            Spacer(minLength: 0)
            if ai.phase != .off {
              Label(
                ai.cameraLive ? "Camera on" : "No camera",
                systemImage: ai.cameraLive ? "video.fill" : "video.slash.fill"
              )
              .font(.caption2.weight(.semibold))
              .foregroundStyle(ai.cameraLive ? Color.green : Color.orange)
            }
          }
          Text(ai.status)
            .font(.subheadline.weight(.semibold))
            .lineLimit(3)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
      }
      if ai.sentPhoto != nil || !ai.caption.isEmpty {
        HStack(alignment: .top, spacing: 10) {
          if let photo = ai.sentPhoto {
            Image(uiImage: photo)
              .resizable()
              .scaledToFill()
              .frame(width: 42, height: 58)
              .clipShape(RoundedRectangle(cornerRadius: 10))
          }
          Text(ai.caption)
            .font(.footnote)
            .lineLimit(4)
            .truncationMode(.head)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
      }
      HStack(spacing: 10) {
        Button {
          if ai.phase == .off { ai.start() } else { ai.stop() }
        } label: {
          Label(ai.phase == .off ? "Start \(name)" : "Turn off", systemImage: "power")
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .frame(height: 30)
        }
        .buttonStyle(.borderedProminent)
        .tint(ai.phase == .off ? Color.purple : Color.gray)

        if ai.phase == .waiting {
          action("Ask", icon: "mic.fill", color: .blue) { ai.askNow() }
        }
        if ai.phase == .hearing {
          if ai.waitingForFollowUp {
            action("End", icon: "xmark", color: .orange) { ai.cancelQuestion() }
          } else {
            action("Send", icon: "arrow.up", color: .green) { ai.finishQuestion() }
          }
        }
        if ai.phase == .thinking || ai.phase == .speaking {
          action("Stop", icon: "stop.fill", color: .red) { ai.stopReply() }
        }
        Button {
          showSettings = true
        } label: {
          Image(systemName: "gearshape.fill").frame(height: 30)
        }
        .buttonStyle(.bordered)
        .tint(Color.white)
        .accessibilityLabel("Settings")
      }
      .buttonBorderShape(.capsule)
    }
    .foregroundStyle(.white)
    .padding(.horizontal, 20)
    .padding(.vertical, 10)
    .frame(maxWidth: .infinity)
    .background(Color.black)
    .sheet(isPresented: $showSettings, onDismiss: { ai.settingsChanged() }) { VisionAISettings() }
  }

  private func action(
    _ title: String, icon: String, color: Color, run: @escaping @MainActor () -> Void
  ) -> some View {
    Button(action: run) {
      Label(title, systemImage: icon).frame(height: 30)
    }
    .buttonStyle(.borderedProminent)
    .tint(color)
  }
}

// The glowing ball that shows what it is doing.
struct Orb: View {
  let phase: VisionAI.Phase

  var body: some View {
    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: phase == .off)) { timeline in
      let time = timeline.date.timeIntervalSinceReferenceDate
      let pulse = phase == .off ? 0 : (sin(time * speed) + 1) / 2
      let turn = phase == .off ? 0 : (time * spin).truncatingRemainder(dividingBy: 360)
      ZStack {
        Circle()
          .fill(colors[0].opacity(0.45))
          .scaleEffect(1 + 0.2 * pulse)
          .blur(radius: 8)
        Circle()
          .fill(AngularGradient(colors: colors + [colors[0]], center: .center))
          .rotationEffect(.degrees(turn))
          .scaleEffect(0.86 + 0.08 * pulse)
        Image(systemName: icon)
          .font(.system(size: 19, weight: .bold))
          .foregroundStyle(.white)
      }
    }
    .frame(width: 52, height: 52)
    .accessibilityHidden(true)
  }

  private var colors: [Color] {
    switch phase {
    case .off: [Color(white: 0.4), Color(white: 0.2)]
    case .waiting: [.blue, .cyan]
    case .hearing: [.green, .mint]
    case .thinking: [.purple, .indigo]
    case .speaking: [.pink, .orange]
    }
  }

  private var icon: String {
    switch phase {
    case .off: "power"
    case .waiting: "waveform"
    case .hearing: "mic.fill"
    case .thinking: "sparkles"
    case .speaking: "speaker.wave.2.fill"
    }
  }

  private var speed: Double {
    switch phase {
    case .off: 0
    case .waiting: 1.6
    case .hearing: 6
    case .thinking: 3
    case .speaking: 8
    }
  }

  private var spin: Double {
    switch phase {
    case .off: 0
    case .waiting: 30
    case .hearing: 90
    case .thinking: 360
    case .speaking: 120
    }
  }
}

struct VisionAISettings: View {
  @AppStorage("geminiKey") private var key = ""
  @AppStorage("wakeWord") private var wakeWord = "Lil Boom"
  @AppStorage("extraInstructions") private var extra = ""
  @AppStorage("conversation") private var conversation = true
  @AppStorage("micBeep") private var micBeep = true
  @AppStorage("micBeepLevel") private var micBeepLevel = 0.03
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      Form {
        Section("Gemini key") {
          SecureField("Paste your key here", text: $key)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
          if !key.isEmpty {
            Label("Key saved", systemImage: "checkmark.circle.fill")
              .foregroundStyle(.green)
          }
          Link("Get a free key", destination: URL(string: "https://aistudio.google.com/apikey")!)
        }
        Section("Wake word") {
          TextField("Lil Boom", text: $wakeWord)
        }
        Section("How should it talk? (optional)") {
          TextField("Example: short and blunt", text: $extra, axis: .vertical)
        }
        Section("Conversation") {
          Toggle("Keep listening after answers", isOn: $conversation)
        }
        Section("Mic beep") {
          Toggle("Soft beep every 5 seconds", isOn: $micBeep)
          if micBeep {
            Slider(value: $micBeepLevel, in: 0.01...0.15) {
              Text("Beep loudness")
            } minimumValueLabel: {
              Image(systemName: "speaker.fill")
            } maximumValueLabel: {
              Image(systemName: "speaker.wave.3.fill")
            }
          }
        }
        Section("How to use it") {
          Text("Look at something, say your wake word, and ask. Stop talking and it answers.")
          Text("Then just keep talking. Say \"stop\" or \"goodbye\" to end, or stay quiet for 10 seconds.")
          Text("A chime means it started listening. The soft beep means the mic is on.")
          Text("Each question sends your words and one photo to Google. While it waits for a follow-up, anything it hears can be sent.")
        }
      }
      .navigationTitle("Settings")
      .toolbar {
        Button("Done") { dismiss() }
      }
    }
  }
}

// MARK: - The assistant

@Observable
@MainActor
final class VisionAI {
  static let shared = VisionAI()

  enum Phase { case off, waiting, hearing, thinking, speaking }

  private(set) var phase = Phase.off
  private(set) var status = "Tap Start to wake it up"
  private(set) var caption = ""
  private(set) var sentPhoto: UIImage?
  private(set) var cameraLive = false
  private(set) var waitingForFollowUp = false

  var isOn: Bool { phase != .off }

  // Set by the camera screen so one tap can start the glasses camera too.
  @ObservationIgnored private weak var camera: CameraViewModel?
  @ObservationIgnored private var startedCamera = false
  @ObservationIgnored private var startingCamera = false

  @ObservationIgnored private var generation = 0
  @ObservationIgnored private var audio: VoiceAudio?
  @ObservationIgnored private var ticker: Task<Void, Never>?

  @ObservationIgnored private let feed = SpeechFeed()
  @ObservationIgnored private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
  @ObservationIgnored private var recognition: SFSpeechRecognitionTask?
  @ObservationIgnored private var recognitionID = 0
  @ObservationIgnored private var recognitionEnded = false
  @ObservationIgnored private var recognitionStarted = Date()
  @ObservationIgnored private var wholeTranscript = false
  @ObservationIgnored private var carried = ""
  @ObservationIgnored private var lastWords: [String] = []
  @ObservationIgnored private var wakeEnd = 0
  @ObservationIgnored private var followUp = false
  @ObservationIgnored private var maybeEcho = false

  @ObservationIgnored private var question = ""
  @ObservationIgnored private var heardAt = Date()
  @ObservationIgnored private var changedAt = Date()
  @ObservationIgnored private var askedAt = Date()

  @ObservationIgnored private var socket: URLSessionWebSocketTask?
  @ObservationIgnored private var usingOldSocket = false
  @ObservationIgnored private var lastExchangeAt = Date.distantPast
  @ObservationIgnored private var exchangeTask: Task<Void, Never>?
  @ObservationIgnored private var configIndex = 0
  @ObservationIgnored private var reply = ""
  @ObservationIgnored private var replyDone = true
  @ObservationIgnored private var playbackEndsAt = Date()

  @ObservationIgnored private var latestFrame: UIImage?
  @ObservationIgnored private var latestFrameAt = Date.distantPast
  @ObservationIgnored private var bestFrame: UIImage?
  @ObservationIgnored private var bestSharpness = -1.0
  @ObservationIgnored private var hiResPhoto: UIImage?
  @ObservationIgnored private var photoAskedAt = Date.distantPast
  @ObservationIgnored private var photoPending = false
  @ObservationIgnored private var beepedAt = Date.distantPast

  // Tried in order, so one retired model or setting does not break the app.
  private static let configs: [(model: String, search: Bool, sharp: Bool)] = [
    ("models/gemini-3.8-live", true, true),
    ("models/gemini-3.8-live", true, false),
    ("models/gemini-2.5-flash-native-audio-preview-12-2025", true, false),
    ("models/gemini-3.8-live", false, false),
  ]

  // Saying just one of these ends the conversation.
  private static let endings: Set<String> = [
    "stop", "cancel", "never mind", "nevermind", "bye", "goodbye", "thanks", "thank you",
    "no thanks", "okay thanks", "ok thanks", "thats all", "thats it", "im done",
    "no thank you", "okay thank you", "ok thank you", "thank you so much", "im good", "no im good",
    "stop talking", "stop listening",
  ]

  private static let endpoint =
    "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent"

  private init() {}

  private var apiKey: String {
    (UserDefaults.standard.string(forKey: "geminiKey") ?? "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private var wakeWord: String {
    let saved = (UserDefaults.standard.string(forKey: "wakeWord") ?? "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    return saved.isEmpty ? "Lil Boom" : saved
  }

  private var instructions: String {
    var text = "You are \(wakeWord), a voice assistant in someone's Ray-Ban Meta glasses. "
    text += "The picture is what they are looking at right now. Answer in one to three short sentences. "
    text += "If they ask about a product, name it, and use Google Search for where to buy it and the price. "
    text += "If you cannot tell from the picture, say so."
    let extra = (UserDefaults.standard.string(forKey: "extraInstructions") ?? "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    if !extra.isEmpty { text += " Also: \(extra)" }
    return text
  }

  // MARK: On and off

  func start() {
    guard phase == .off else { return }
    guard !apiKey.isEmpty else {
      status = "First tap the gear and paste your Gemini key"
      return
    }
    generation += 1
    let mine = generation
    phase = .waiting
    status = "Starting..."
    UIApplication.shared.isIdleTimerDisabled = true
    Task { await self.setUp(mine) }
  }

  func stop() {
    shutDown("Off. Tap Start to wake it up")
  }

  // New key, wake word or style: use them from the next question on.
  func settingsChanged() {
    if phase == .off {
      if !apiKey.isEmpty { status = "Tap Start to wake it up" }
      return
    }
    guard replyDone else { return }
    closeSocket()
    configIndex = 0
    if phase == .waiting { waitForWakeWord() }
  }

  // The camera screen calls this when it appears.
  func attach(_ model: CameraViewModel) {
    camera = model
    // Video recording would otherwise take the microphone away from the assistant.
    model.includeAudioInStream = false
    if isOn { Task { await self.startCamera() } }
  }

  private func setUp(_ mine: Int) async {
    let mic = await AVAudioApplication.requestRecordPermission()
    let speech = await Self.speechAllowed()
    guard mine == generation else { return }
    guard mic, speech, recognizer != nil else {
      shutDown("Allow Microphone and Speech Recognition for this app in iPhone Settings")
      return
    }
    do {
      try startAudio()
    } catch {
      shutDown("Mic problem: \(error.localizedDescription)")
      return
    }
    waitForWakeWord()
    ticker = Task {
      while !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(250))
        if !Task.isCancelled { self.tick() }
      }
    }
    // Give the glasses' Bluetooth audio a moment to settle before the camera starts.
    if AVAudioSession.sharedInstance().currentRoute.inputs.contains(where: { $0.portType == .bluetoothHFP }) {
      try? await Task.sleep(for: .seconds(2))
    }
    guard mine == generation else { return }
    playChime()
    await startCamera()
  }

  private func shutDown(_ message: String) {
    generation += 1
    phase = .off
    status = message
    caption = ""
    sentPhoto = nil
    cameraLive = false
    followUp = false
    waitingForFollowUp = false
    hiResPhoto = nil
    photoPending = false
    ticker?.cancel()
    ticker = nil
    cancelExchange()
    replyDone = true
    recognitionID += 1
    recognition?.cancel()
    recognition = nil
    feed.replace(with: nil)
    audio?.stop()
    audio = nil
    if startedCamera { camera?.endSession() }
    startedCamera = false
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    UIApplication.shared.isIdleTimerDisabled = false
  }

  private func startCamera() async {
    guard !startingCamera, let camera, !camera.hasStream else { return }
    startingCamera = true
    defer { startingCamera = false }
    if !camera.hasSession {
      guard camera.hasActiveDevice else { return }
      camera.startSession()
      startedCamera = true
    }
    for _ in 0..<40 where !camera.isSessionActive {
      try? await Task.sleep(for: .milliseconds(250))
    }
    if isOn, camera.isSessionActive, !camera.hasStream {
      await camera.startStreaming()
    }
  }

  // MARK: Clock

  private func tick() {
    if audio?.isRunning != true {
      // A call, Siri or a Bluetooth change stopped the audio. Bring it back.
      audio?.stop()
      audio = nil
      do {
        try startAudio()
        listenAgain()
        if Date().timeIntervalSince(beepedAt) > 3 { playChime() }
      } catch {
        // Tried again on the next tick.
      }
    }
    if recognitionEnded, Date().timeIntervalSince(recognitionStarted) > 1 {
      listenAgain()
    }
    let live = Date().timeIntervalSince(latestFrameAt) < 2
    if live != cameraLive { cameraLive = live }
    micBeep()

    switch phase {
    case .off:
      break
    case .waiting:
      // The iPhone stops listening after about a minute, so start fresh before that.
      if Date().timeIntervalSince(recognitionStarted) > 55 { listenAgain() }
    case .hearing:
      takePicture()
      let silent = Date().timeIntervalSince(changedAt)
      let total = Date().timeIntervalSince(heardAt)
      if question.isEmpty {
        if total > (followUp ? 10 : 7) { cancelQuestion() }
      } else if silent > 1.6 || total > 20 {
        finishQuestion()
      }
    case .thinking:
      if Date().timeIntervalSince(askedAt) > 30 {
        if !usingOldSocket { configIndex = (configIndex + 1) % Self.configs.count }
        giveUp("No answer. Check your internet and try again.")
      }
    case .speaking:
      if replyDone {
        if Date() > playbackEndsAt.addingTimeInterval(0.5) { afterReply() }
      } else if Date() > playbackEndsAt.addingTimeInterval(12) {
        giveUp("Lost the connection. Try again.")
      }
    }
  }

  private func playChime() {
    audio?.chime()
    beepedAt = Date()
  }

  // A quiet reminder that the mic is on.
  private func micBeep() {
    if phase == .speaking {
      beepedAt = Date()
      return
    }
    guard phase != .off, audio?.isRunning == true, Date().timeIntervalSince(beepedAt) >= 5 else { return }
    beepedAt = Date()
    let settings = UserDefaults.standard
    guard settings.object(forKey: "micBeep") as? Bool ?? true else { return }
    audio?.beep(level: Float(settings.object(forKey: "micBeepLevel") as? Double ?? 0.03))
  }

  private func giveUp(_ message: String) {
    cancelExchange()
    replyDone = true
    audio?.clear()
    waitForWakeWord()
    status = message
  }

  // MARK: Listening (on the phone, nothing is sent anywhere yet)

  private func listenAgain() {
    recognitionID += 1
    let id = recognitionID
    recognition?.cancel()
    recognition = nil
    recognitionEnded = false
    recognitionStarted = Date()
    wholeTranscript = phase == .hearing
    carried = phase == .hearing ? question : ""
    lastWords = []
    guard let recognizer, phase != .off else { return }

    let request = SFSpeechAudioBufferRecognitionRequest()
    request.shouldReportPartialResults = true
    request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
    request.contextualStrings = [wakeWord, "stop"]
    feed.replace(with: request)
    recognition = recognizer.recognitionTask(with: request) { @Sendable [weak self] result, error in
      let text = result?.bestTranscription.formattedString
      let ended = error != nil || result?.isFinal == true
      Task { @MainActor [weak self] in
        self?.recognized(text, ended: ended, id: id)
      }
    }
  }

  private func recognized(_ text: String?, ended: Bool, id: Int) {
    guard id == recognitionID, phase != .off else { return }
    if ended { recognitionEnded = true }
    if let text, !text.isEmpty { heard(text) }
  }

  private func heard(_ text: String) {
    let words = Self.words(text)
    let previous = lastWords
    lastWords = words

    switch phase {
    case .off:
      break
    case .waiting:
      if let after = afterWakeWord(text) {
        startQuestion()
        wakeEnd = words.count - Self.words(after).count
        update(after)
      }
    case .hearing:
      let after = afterWakeWord(text)
      // After a pause the iPhone can start its transcript over. Keep what was already said.
      if words.first != previous.first,
        words.count < previous.count || (!wholeTranscript && after == nil)
      {
        carried = question
        wholeTranscript = true
      }
      if let after {
        if waitingForFollowUp, after.isEmpty { heardAt = Date() }
        wakeEnd = words.count - Self.words(after).count
        update(after)
      } else if wholeTranscript {
        update(carried.isEmpty ? text : carried + " " + text)
      } else if words.count > wakeEnd {
        // The iPhone rewrote the wake word as something else. Keep what came after it.
        update(words.dropFirst(wakeEnd).joined(separator: " "))
      }
    case .thinking, .speaking:
      // The reply check stops it from reacting to its own voice.
      if let after = afterWakeWord(text), afterWakeWord(reply) == nil {
        startQuestion()
        wakeEnd = words.count - Self.words(after).count
        update(after)
      } else if words.contains("stop"), !Self.words(reply).contains("stop") {
        stopReply()
      }
    }
  }

  private static func words(_ text: String) -> [String] {
    text.lowercased()
      .replacingOccurrences(of: "'", with: "")
      .replacingOccurrences(of: "\u{2019}", with: "")
      .split { !$0.isLetter && !$0.isNumber }
      .map { String($0) }
  }

  // Other ways the phone may write down the same sounds.
  private static let soundsLike: [String: Set<String>] = [
    "lil": ["little", "lill", "lyl"],
    "boom": ["boon", "boone", "bloom", "boo"],
  ]

  // How many heard words the wake word takes up at this spot, or 0 if it is not there.
  private static func matchLength(_ heard: [String], at start: Int, wake: [String]) -> Int {
    if wake == ["lil", "boom"], ["lilboom", "liboom", "lilboo"].contains(heard[start]) { return 1 }
    guard start + wake.count <= heard.count else { return 0 }
    for (offset, word) in wake.enumerated() {
      let said = heard[start + offset]
      if said != word && soundsLike[word]?.contains(said) != true { return 0 }
    }
    return wake.count
  }

  // Everything said after the wake word, or nil if it was not said.
  private func afterWakeWord(_ text: String) -> String? {
    let heard = Self.words(text)
    var wake = Self.words(wakeWord)
    if wake.isEmpty { wake = ["lil", "boom"] }
    for start in stride(from: heard.count - 1, through: 0, by: -1) {
      let length = Self.matchLength(heard, at: start, wake: wake)
      if length > 0 {
        return heard[(start + length)...].joined(separator: " ")
      }
    }
    return nil
  }

  private func update(_ new: String) {
    guard new != question else { return }
    if waitingForFollowUp, !new.isEmpty {
      // They started a follow-up: new pictures for it.
      // Words that arrive the instant the mic reopens may be the end of its own answer.
      maybeEcho = Date().timeIntervalSince(heardAt) < 1.5
      waitingForFollowUp = false
      heardAt = Date()
      sentPhoto = nil
      startPictures()
    }
    question = new
    caption = new
    changedAt = Date()
  }

  // MARK: Question and answer

  // The Ask button: same as saying the wake word.
  func askNow() {
    guard phase == .waiting else { return }
    startQuestion()
    listenAgain()
  }

  // Called when the talking stops, or by the Send button.
  func finishQuestion() {
    guard phase == .hearing, !question.isEmpty else { return }
    let spoken = Self.words(question).joined(separator: " ")
    if Self.endings.contains(spoken) {
      cancelQuestion()
    } else if maybeEcho, spoken.split(separator: " ").count >= 2,
      Self.words(reply).joined(separator: " ").hasSuffix(spoken)
    {
      // That was its own voice coming back through the mic.
      question = ""
      caption = reply
      maybeEcho = false
      waitingForFollowUp = true
      heardAt = Date()
      listenAgain()
    } else {
      ask()
    }
  }

  func stopReply() {
    guard phase == .thinking || phase == .speaking else { return }
    interrupt()
    audio?.lowTone()
    waitForWakeWord()
  }

  // Back to sleep until the wake word.
  func cancelQuestion() {
    guard phase == .hearing else { return }
    if !followUp { caption = "" }
    audio?.lowTone()
    waitForWakeWord()
  }

  private func afterReply() {
    let keepTalking = UserDefaults.standard.object(forKey: "conversation") as? Bool ?? true
    if keepTalking { startFollowUp() } else { waitForWakeWord() }
  }

  // Keeps the conversation going without the wake word.
  private func startFollowUp() {
    phase = .hearing
    followUp = true
    waitingForFollowUp = true
    status = "Your turn. Say \"stop\" to end."
    question = ""
    heardAt = Date()
    changedAt = Date()
    playChime()
    listenAgain()
  }

  private func waitForWakeWord() {
    phase = .waiting
    followUp = false
    waitingForFollowUp = false
    status = "Say \"\(wakeWord)\""
    question = ""
    listenAgain()
  }

  private func startQuestion() {
    if phase == .thinking || phase == .speaking { interrupt() }
    phase = .hearing
    followUp = false
    maybeEcho = false
    waitingForFollowUp = false
    status = "Listening..."
    question = ""
    carried = ""
    caption = ""
    sentPhoto = nil
    heardAt = Date()
    changedAt = Date()
    playChime()
    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    startPictures()
    // Brings the camera back if it stopped, for example after the glasses were taken off.
    if camera?.hasStream == false { Task { await self.startCamera() } }
  }

  private func ask() {
    takePicture()
    let text = question
    followUp = false
    waitingForFollowUp = false
    phase = .thinking
    status = "Thinking..."
    reply = ""
    replyDone = false
    askedAt = Date()
    listenAgain()
    exchangeTask = Task { await self.answer(text) }
  }

  private func interrupt() {
    if !replyDone { cancelExchange() }
    replyDone = true
    audio?.clear()
    playbackEndsAt = Date()
  }

  private func cancelExchange() {
    exchangeTask?.cancel()
    exchangeTask = nil
    closeSocket()
  }

  private func closeSocket() {
    socket?.cancel(with: .normalClosure, reason: nil)
    socket = nil
  }

  private func answer(_ text: String) async {
    // The real photo takes about a second to arrive from the glasses.
    while !Task.isCancelled, photoPending, Date().timeIntervalSince(photoAskedAt) < 2.5 {
      try? await Task.sleep(for: .milliseconds(100))
    }
    if Task.isCancelled { return }
    let photo = hiResPhoto ?? bestFrame
    sentPhoto = photo
    if photo == nil { status = "Thinking... (no camera picture)" }
    let jpeg = photo.map { Self.jpeg($0) }

    var problem = "no reply"
    for _ in 0..<5 {
      if Task.isCancelled { return }
      // A connection left idle for a long time is usually dead, so start a new one.
      if socket != nil, Date().timeIntervalSince(lastExchangeAt) > 240 { closeSocket() }
      let reused = socket != nil
      usingOldSocket = reused
      reply = ""
      do {
        try await exchange(text, jpeg: jpeg)
        return
      } catch {
        if Task.isCancelled { return }
        let serverReason = socket?.closeReason.flatMap { String(data: $0, encoding: .utf8) } ?? ""
        problem = serverReason.isEmpty ? error.localizedDescription : serverReason
        closeSocket()
        if phase == .speaking {
          replyDone = true
          return
        }
        if !reused { configIndex = (configIndex + 1) % Self.configs.count }
      }
    }
    replyDone = true
    configIndex = 0
    waitForWakeWord()
    status = "No answer. Check your key and internet. (\(problem))"
  }

  private func exchange(_ text: String, jpeg: Data?) async throws {
    let ws = try await connected()
    if let jpeg {
      let picture = ["mimeType": "image/jpeg", "data": jpeg.base64EncodedString()]
      try await ws.send(.string(Self.json(["realtimeInput": ["video": picture]])))
      try await Task.sleep(for: .milliseconds(400))
    }
    try await ws.send(.string(Self.json(["realtimeInput": ["text": text]])))

    var gotSomething = false
    var serverIsClosing = false
    while true {
      let message = try await Self.receive(ws)
      try Task.checkCancellation()
      if message["goAway"] != nil { serverIsClosing = true }
      guard let content = message["serverContent"] as? [String: Any] else { continue }
      if let turn = content["modelTurn"] as? [String: Any],
        let parts = turn["parts"] as? [[String: Any]]
      {
        for part in parts {
          if let inline = part["inlineData"] as? [String: Any],
            let base64 = inline["data"] as? String,
            let pcm = Data(base64Encoded: base64)
          {
            play(pcm)
            gotSomething = true
          }
        }
      }
      if let spoken = content["outputTranscription"] as? [String: Any],
        let piece = spoken["text"] as? String
      {
        reply += piece
        caption = reply
        gotSomething = true
      }
      if content["turnComplete"] as? Bool == true && gotSomething { break }
    }
    replyDone = true
    lastExchangeAt = Date()
    if serverIsClosing { closeSocket() }
    if phase == .thinking {
      waitForWakeWord()
      status = "Got a text answer with no sound"
    }
  }

  private func connected() async throws -> URLSessionWebSocketTask {
    if let socket { return socket }
    guard let url = URL(string: Self.endpoint) else { throw URLError(.badURL) }
    // The key travels in a header, the way Google's own libraries send it, not in the address.
    var request = URLRequest(url: url)
    request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
    let config = Self.configs[configIndex]
    let ws = URLSession.shared.webSocketTask(with: request)
    ws.maximumMessageSize = 16 * 1024 * 1024
    socket = ws
    ws.resume()

    var output: [String: Any] = ["responseModalities": ["AUDIO"]]
    // Look at the photo in full detail, so small print can be read.
    if config.sharp { output["mediaResolution"] = "MEDIA_RESOLUTION_HIGH" }
    var settings: [String: Any] = [
      "model": config.model,
      "generationConfig": output,
      "systemInstruction": ["parts": [["text": instructions]]],
      "outputAudioTranscription": [String: Any](),
      "contextWindowCompression": ["slidingWindow": [String: Any]()],
    ]
    if config.search {
      settings["tools"] = [["googleSearch": [String: Any]()]]
    }
    try await ws.send(.string(Self.json(["setup": settings])))
    var ready = false
    while !ready {
      let message = try await Self.receive(ws)
      ready = message["setupComplete"] != nil
    }
    try Task.checkCancellation()
    return ws
  }

  private static func receive(_ ws: URLSessionWebSocketTask) async throws -> [String: Any] {
    let message = try await ws.receive()
    let data: Data
    switch message {
    case .string(let text): data = Data(text.utf8)
    case .data(let bytes): data = bytes
    @unknown default: data = Data()
    }
    return ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any]) ?? [:]
  }

  private static func json(_ object: [String: Any]) -> String {
    guard let data = try? JSONSerialization.data(withJSONObject: object) else { return "{}" }
    return String(decoding: data, as: UTF8.self)
  }

  private func play(_ pcm: Data) {
    guard let audio else { return }
    let seconds = audio.play(pcm)
    playbackEndsAt = max(playbackEndsAt, Date()).addingTimeInterval(seconds)
    if phase == .thinking {
      phase = .speaking
      status = "Speaking. Say \"stop\" to end."
    }
  }

  private func startAudio() throws {
    let pipe = VoiceAudio()
    try pipe.start(feeding: feed)
    audio = pipe
  }

  private nonisolated static func speechAllowed() async -> Bool {
    await withCheckedContinuation { continuation in
      SFSpeechRecognizer.requestAuthorization { @Sendable status in
        continuation.resume(returning: status == .authorized)
      }
    }
  }

  // MARK: Pictures

  // Every camera frame passes through here.
  func newFrame(_ image: UIImage) {
    latestFrame = image
    latestFrameAt = Date()
  }

  // For each new question: ask the glasses for a real photo, and watch the video as a backup.
  private func startPictures() {
    bestFrame = nil
    bestSharpness = -1
    hiResPhoto = nil
    photoAskedAt = Date()
    photoPending = camera?.photoForAssistant() ?? false
    takePicture()
  }

  // The real photo from the glasses has arrived.
  func gotPhoto(_ image: UIImage) {
    guard photoPending, Date().timeIntervalSince(photoAskedAt) < 8 else { return }
    photoPending = false
    hiResPhoto = image
  }

  // Turned upright, and no bigger than needed, before it is sent.
  private static func jpeg(_ image: UIImage) -> Data {
    let longest = max(image.size.width, image.size.height, 1)
    let scale = min(1, 1600 / longest)
    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.85) { _ in
      image.draw(in: CGRect(origin: .zero, size: size))
    }
  }

  // Looks at the newest frame and keeps it if it is the sharpest so far.
  private func takePicture() {
    guard let frame = latestFrame, Date().timeIntervalSince(latestFrameAt) < 2 else { return }
    let score = Self.sharpness(of: frame)
    if score > bestSharpness {
      bestSharpness = score
      bestFrame = frame
    }
  }

  private static func sharpness(of image: UIImage) -> Double {
    guard let picture = image.cgImage else { return 0 }
    let width = 120
    let height = 200
    var pixels = [UInt8](repeating: 0, count: width * height)
    let drawn = pixels.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) -> Bool in
      guard
        let context = CGContext(
          data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
          bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
          bitmapInfo: CGImageAlphaInfo.none.rawValue)
      else { return false }
      context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
      return true
    }
    guard drawn else { return 0 }
    var sum = 0.0
    var squares = 0.0
    for y in 1..<(height - 1) {
      for x in 1..<(width - 1) {
        let i = y * width + x
        let left = Int(pixels[i - 1])
        let right = Int(pixels[i + 1])
        let up = Int(pixels[i - width])
        let down = Int(pixels[i + width])
        let edge = Double(left + right + up + down - 4 * Int(pixels[i]))
        sum += edge
        squares += edge * edge
      }
    }
    let count = Double((width - 2) * (height - 2))
    let mean = sum / count
    return squares / count - mean * mean
  }
}

// MARK: - Sound

// Hands microphone audio to the speech recognizer from the audio thread.
final class SpeechFeed: @unchecked Sendable {
  private let lock = NSLock()
  private var request: SFSpeechAudioBufferRecognitionRequest?

  func replace(with new: SFSpeechAudioBufferRecognitionRequest?) {
    lock.lock()
    defer { lock.unlock() }
    request?.endAudio()
    request = new
  }

  func append(_ buffer: AVAudioPCMBuffer) {
    lock.lock()
    defer { lock.unlock() }
    request?.append(buffer)
  }
}

enum VoiceAudioError: LocalizedError {
  case noMicrophone
  var errorDescription: String? { "No microphone found" }
}

// Mic in and speaker out. Uses the glasses when they are connected.
final class VoiceAudio {
  private var engine: AVAudioEngine?
  private var player: AVAudioPlayerNode?
  private let playFormat = AVAudioFormat(standardFormatWithSampleRate: 24000, channels: 1)!

  var isRunning: Bool { engine?.isRunning ?? false }

  func start(feeding feed: SpeechFeed) throws {
    let session = AVAudioSession.sharedInstance()
    try session.setCategory(.playAndRecord, mode: .voiceChat, options: [.allowBluetoothHFP, .defaultToSpeaker])
    try session.setActive(true)
    // Lets the wake word buzz work while the mic is open.
    try? session.setAllowHapticsAndSystemSoundsDuringRecording(true)
    if let glasses = session.availableInputs?.first(where: { $0.portType == .bluetoothHFP }) {
      try? session.setPreferredInput(glasses)
    }

    let engine = AVAudioEngine()
    let player = AVAudioPlayerNode()
    engine.attach(player)
    engine.connect(player, to: engine.mainMixerNode, format: playFormat)

    let input = engine.inputNode
    let micFormat = input.inputFormat(forBus: 0)
    guard micFormat.channelCount > 0, micFormat.sampleRate > 0 else { throw VoiceAudioError.noMicrophone }
    input.installTap(onBus: 0, bufferSize: 1024, format: nil) { buffer, _ in
      feed.append(buffer)
    }
    engine.prepare()
    try engine.start()
    player.play()
    self.engine = engine
    self.player = player
  }

  // Plays 24 kHz 16-bit audio and returns how many seconds it lasts.
  func play(_ data: Data) -> Double {
    let frames = data.count / 2
    guard let player, engine?.isRunning == true, frames > 0,
      let buffer = AVAudioPCMBuffer(pcmFormat: playFormat, frameCapacity: AVAudioFrameCount(frames)),
      let channel = buffer.floatChannelData?[0]
    else { return 0 }
    buffer.frameLength = AVAudioFrameCount(frames)
    data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
      for i in 0..<frames {
        channel[i] = Float(raw.loadUnaligned(fromByteOffset: i * 2, as: Int16.self)) / 32768
      }
    }
    player.scheduleBuffer(buffer, completionHandler: nil)
    if !player.isPlaying { player.play() }
    return Double(frames) / 24000
  }

  // Two rising notes: it started listening.
  func chime() {
    note(660, seconds: 0.07)
    note(990, seconds: 0.09)
  }

  // A short, quiet blip: the mic is on.
  func beep(level: Float) {
    note(880, seconds: 0.06, level: level)
  }

  // One low note: stopped or cancelled.
  func lowTone() {
    note(330, seconds: 0.14)
  }

  private func note(_ pitch: Float, seconds: Double, level: Float = 0.2) {
    let frames = Int(seconds * 24000)
    guard let player, engine?.isRunning == true,
      let buffer = AVAudioPCMBuffer(pcmFormat: playFormat, frameCapacity: AVAudioFrameCount(frames)),
      let channel = buffer.floatChannelData?[0]
    else { return }
    buffer.frameLength = AVAudioFrameCount(frames)
    for i in 0..<frames {
      // Short fade in and out so it does not click.
      let fade: Float = min(1, Float(min(i, frames - i)) / 240)
      let angle: Float = Float(i) * 2 * Float.pi * pitch / 24000
      channel[i] = level * fade * sinf(angle)
    }
    player.scheduleBuffer(buffer, completionHandler: nil)
    if !player.isPlaying { player.play() }
  }

  // Drops anything still queued.
  func clear() {
    guard let player, engine?.isRunning == true else { return }
    player.stop()
    player.play()
  }

  func stop() {
    engine?.inputNode.removeTap(onBus: 0)
    player?.stop()
    engine?.stop()
    engine = nil
    player = nil
  }
}
