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
  @AppStorage("phoneCamera") private var phoneCamera = false
  @AppStorage("phoneMic") private var phoneMic = false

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
                ai.cameraLive ? (phoneCamera ? "iPhone camera" : "Glasses camera") : "No camera",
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
      if phoneCamera, ai.phase != .off {
        PhonePreview()
          .frame(height: 150)
          .clipShape(RoundedRectangle(cornerRadius: 14))
      }
      HStack(spacing: 8) {
        chip("iPhone cam", icon: "iphone", on: phoneCamera) {
          phoneCamera.toggle()
          ai.cameraSourceChanged()
        }
        chip("TikTok", icon: "music.note", on: phoneMic) {
          phoneMic.toggle()
          ai.audioModeChanged()
        }
        chip("Charts", icon: "chart.line.uptrend.xyaxis", on: ai.chartMode) {
          ai.toggleChartMode()
        }
        Spacer(minLength: 0)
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
      if ai.waitingText != nil, ai.phase == .waiting {
        Button {
          ai.sendWaitingText()
        } label: {
          Label("Send that text", systemImage: "message.fill").frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(Color.green)
      }
      if ai.snapURL != nil, ai.phase == .waiting {
        Button {
          ai.sendSnapTapped()
        } label: {
          Label("Send last snap", systemImage: "paperplane.fill").frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .tint(Color.yellow)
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
        if ai.asking {
          action("Yes", icon: "checkmark", color: .green) { ai.tap("yes") }
          action("No", icon: "xmark", color: .red) { ai.tap("no") }
        }
        if ai.phase == .recording {
          action("Done", icon: "checkmark", color: .green) { ai.finishSnap(cut: nil) }
          action("Scrap", icon: "trash", color: .red) { ai.cancelSnap() }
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
    .onOpenURL { ai.opened($0) }
  }

  private func chip(
    _ title: String, icon: String, on: Bool, flip: @escaping @MainActor () -> Void
  ) -> some View {
    Button(action: flip) {
      Label(title, systemImage: on ? "checkmark.circle.fill" : icon)
        .font(.caption.weight(.semibold))
        .lineLimit(1)
    }
    .buttonStyle(.bordered)
    .buttonBorderShape(.capsule)
    .tint(on ? Color.cyan : Color.gray)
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
    case .confirming: [.orange, .yellow]
    case .recording: [.red, .orange]
    }
  }

  private var icon: String {
    switch phase {
    case .off: "power"
    case .waiting: "waveform"
    case .hearing: "mic.fill"
    case .thinking: "sparkles"
    case .speaking: "speaker.wave.2.fill"
    case .confirming: "paperplane.fill"
    case .recording: "video.fill"
    }
  }

  private var speed: Double {
    switch phase {
    case .off: 0
    case .waiting: 1.6
    case .hearing: 6
    case .thinking: 3
    case .speaking: 8
    case .confirming: 3
    case .recording: 5
    }
  }

  private var spin: Double {
    switch phase {
    case .off: 0
    case .waiting: 30
    case .hearing: 90
    case .thinking: 360
    case .speaking: 120
    case .confirming: 60
    case .recording: 60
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
  @AppStorage("greetBack") private var greetBack = true
  @AppStorage("autoSend") private var autoSend = false
  @AppStorage("duckOthers") private var duckOthers = true
  @AppStorage("callOuts") private var callOuts = false
  @AppStorage("chartStyle") private var chartStyle = ""
  @AppStorage("myVoice") private var myVoice = false
  @State private var voiceNote = ""
  @Environment(\.dismiss) private var dismiss

  // Asks iPhone for their Personal Voice and says what happened.
  private func checkVoice() async {
    guard myVoice else { return }
    if await SpokenVoice.allow() == false {
      voiceNote = "iPhone said no. Make your Personal Voice first, turn on \"Allow Apps to Request to Use\", then close and reopen Lil Boom."
    } else if let mine = SpokenVoice.mine {
      voiceNote = "Using \(mine.name)."
    } else {
      voiceNote = "No Personal Voice yet. iPhone Settings, Accessibility, Personal Voice. Then close and reopen Lil Boom."
    }
  }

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
        Section("Voice") {
          Toggle("Talk in my own voice", isOn: $myVoice)
          if myVoice {
            Text(voiceNote)
            Button("Hear it") { VisionAI.shared.testVoice() }
          }
        }
        Section("Conversation") {
          Toggle("Keep listening after answers", isOn: $conversation)
          Toggle("Say hi back", isOn: $greetBack)
        }
        Section("Other apps") {
          Toggle("Turn other sound down while I talk", isOn: $duckOthers)
          Text("Turn on the TikTok switch on the main screen so videos and music sound normal. It listens with the iPhone mic.")
        }
        Section("Trading") {
          Toggle("Market time call-outs", isOn: $callOuts)
          Text("Weekdays, New York time: 8:25, 9:25, 9:30, 10:00 and 11:00. Lil Boom has to be on. It does not know market holidays.")
          TextField("How to read my charts (optional)", text: $chartStyle, axis: .vertical)
          if TradeLog.exists {
            ShareLink("Share my trade log", item: TradeLog.file)
          }
        }
        Section("Texting") {
          Toggle("Send by itself (needs shortcut)", isOn: $autoSend)
          Text(autoSend
            ? "Uses your shortcut named \"Lil Boom Text\". Keep the phone unlocked with Lil Boom open."
            : "The text opens filled in and you tap send.")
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
          Text("\"Text Tony get on the game\": it reads it back and waits 5 seconds. Say \"no\" or a correction to hold it.")
          Text("\"Snap this\": it records until you say \"done\". You tap the last step in Snapchat.")
          Text("Charts: screenshot TradingView, then say \"check my chart\". With the Charts switch on, every new screenshot is read by itself, and every one is sent to Google.")
          Text("It reads the picture, not a live feed, and can misread prices. Check levels yourself.")
          Text("\"Log long 2 MNQ\" saves a note. \"Read my log\" reads today's. \"Delete last log\" removes one.")
          Text("iPhone camera: uses the back camera instead of the glasses, only while Lil Boom is on screen.")
          Text("Each question sends your words and one photo to Google. While it waits for a follow-up, anything it hears can be sent.")
        }
      }
      .navigationTitle("Settings")
      .task(id: myVoice) { await checkVoice() }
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

  enum Phase { case off, waiting, hearing, thinking, speaking, confirming, recording }

  private(set) var phase = Phase.off
  private(set) var status = "Tap Start to wake it up"
  private(set) var caption = ""
  private(set) var sentPhoto: UIImage?
  private(set) var cameraLive = false
  private(set) var waitingForFollowUp = false
  private(set) var asking = false
  private(set) var snapURL: URL?
  private(set) var waitingText: (person: Person, message: String)?
  private(set) var chartMode = false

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

  // Texting, recording and saying hi.
  @ObservationIgnored private let announcer = SpokenVoice()
  @ObservationIgnored private let messageSheet = MessageSheet()
  @ObservationIgnored private var actionTask: Task<Void, Never>?
  @ObservationIgnored private var answerOpen = false
  @ObservationIgnored private var answerWords = ""
  @ObservationIgnored private var tapped: String?
  @ObservationIgnored private var shortcutResult: Bool?
  @ObservationIgnored private var acted = false
  @ObservationIgnored private var sentThisTurn: Set<String> = []
  @ObservationIgnored private var mayGreet = false
  @ObservationIgnored private var greeting = false
  @ObservationIgnored private var recordingStartedAt = Date()
  @ObservationIgnored private var doneHeardAt: Date?
  @ObservationIgnored private var ducking = false
  @ObservationIgnored private var waitingSince = Date.distantPast

  // Charts and call-outs.
  @ObservationIgnored private var aboutChart = false
  @ObservationIgnored private var chartSince = Date()
  @ObservationIgnored private var chartCheckedAt = Date.distantPast
  @ObservationIgnored private var lastShotID = ""
  @ObservationIgnored private var calledOut: Set<String> = []

  // Speaking a reply in their own voice.
  @ObservationIgnored private var ownVoice = false
  @ObservationIgnored private var spokenCount = 0
  @ObservationIgnored private var heldAudio: [Data] = []
  @ObservationIgnored private var voiceAskedAt: Date?

  private var usesPhoneCamera: Bool { UserDefaults.standard.bool(forKey: "phoneCamera") }
  private var usesPhoneMic: Bool { UserDefaults.standard.bool(forKey: "phoneMic") }

  private var wantsDucking: Bool {
    let allowed = UserDefaults.standard.object(forKey: "duckOthers") as? Bool ?? true
    return allowed && phase != .off && phase != .waiting
  }

  // Tried in order, so one retired model or setting does not break the app.
  private static let configs: [(model: String, search: Bool, sharp: Bool, actions: Bool)] = [
    ("models/gemini-3.8-live", true, true, true),
    ("models/gemini-3.8-live", true, false, true),
    ("models/gemini-2.5-flash-native-audio-preview-12-2025", true, false, true),
    ("models/gemini-3.8-live", false, false, true),
    ("models/gemini-3.8-live", false, false, false),
  ]

  private static let textTool: [String: Any] = [
    "name": "send_text",
    "behavior": "BLOCKING",
    "description": "Send a text message from their iPhone. The app reads it back and waits 5 seconds by itself, so call this right away without asking them to confirm.",
    "parameters": [
      "type": "OBJECT",
      "properties": [
        "contact": ["type": "STRING", "description": "The person's name as saved in their contacts, for example Tony, or a phone number."],
        "message": ["type": "STRING", "description": "The exact words to send, in their own slang. Do not fix or reword them."],
      ],
      "required": ["contact", "message"],
    ],
  ]

  private static let yeses: Set<String> = [
    "yes", "yeah", "yea", "yep", "yup", "yessir", "yes sir", "send", "send it", "yes send it",
    "yeah send it", "do it", "yes do it", "go ahead", "sure", "ok", "okay", "bet", "for sure",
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
    text += "If you cannot tell from the picture, say so. "
    text += "If they only greet you or say your name, greet them back in a few casual words, like 'Wassup king' or 'Yo, what's going on'. "
    text += "A price you got from search may be delayed, so never call it live. "
    text += "When they ask you to text someone, call send_text right away with their exact words. Never say a text was sent unless the tool says it was."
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
    chartSince = Date()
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
    // Ask up front, so no pop-up appears in the middle of a text or a recording.
    _ = await PhoneBook.allowed()
    _ = await CameraRoll.allowed()
    guard mine == generation else { return }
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
    actionTask?.cancel()
    actionTask = nil
    announcer.hush()
    SnapRecorder.shared.cancel()
    PhoneCamera.shared.stop()
    ducking = false
    asking = false
    answerOpen = false
    // Screenshots are only sent while they can see the switch is on.
    chartMode = false
    aboutChart = false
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

  // The iPhone camera switch was flipped.
  func cameraSourceChanged() {
    if phase == .recording { cancelSnap() }
    latestFrame = nil
    latestFrameAt = .distantPast
    bestFrame = nil
    hiResPhoto = nil
    photoPending = false
    if usesPhoneCamera {
      if startedCamera { camera?.endSession() }
      startedCamera = false
    } else {
      PhoneCamera.shared.stop()
    }
    if isOn { Task { await self.startCamera() } }
  }

  private func startCamera() async {
    if usesPhoneCamera {
      if await PhoneCamera.allowed(), isOn, usesPhoneCamera { PhoneCamera.shared.start() }
      return
    }
    PhoneCamera.shared.stop()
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
    updateDucking()
    micBeep()

    switch phase {
    case .off:
      break
    case .waiting:
      // The iPhone stops listening after about a minute, so start fresh before that.
      if Date().timeIntervalSince(recognitionStarted) > 55 { listenAgain() }
      if !watchForChart() { callTheClock() }
    case .hearing:
      if waitingForFollowUp, question.isEmpty, watchForChart() { break }
      takePicture()
      let silent = Date().timeIntervalSince(changedAt)
      let total = Date().timeIntervalSince(heardAt)
      if question.isEmpty {
        let sayHi = UserDefaults.standard.object(forKey: "greetBack") as? Bool ?? true
        if mayGreet, sayHi, total > 1.6 {
          greet()
        } else if total > (followUp ? 10 : 7) {
          cancelQuestion()
        }
      } else if silent > 1.6 || total > 20 {
        finishQuestion()
      }
    case .thinking:
      if Date().timeIntervalSince(askedAt) > 30 {
        if !usingOldSocket { configIndex = (configIndex + 1) % Self.configs.count }
        giveUp("No answer. Check your internet and try again.")
      }
    case .speaking:
      let notStarted = voiceAskedAt != nil && !announcer.started
      if notStarted, let asked = voiceAskedAt, Date().timeIntervalSince(asked) > 2.5 {
        useAIVoice()
      } else if replyDone {
        if !notStarted, !announcer.isSpeaking, Date() > playbackEndsAt.addingTimeInterval(0.5) { afterReply() }
      } else if !announcer.isSpeaking, Date() > playbackEndsAt.addingTimeInterval(12) {
        giveUp("Lost the connection. Try again.")
      }
    case .confirming:
      break
    case .recording:
      let elapsed = Date().timeIntervalSince(recordingStartedAt)
      if let done = doneHeardAt, Date().timeIntervalSince(done) > 0.8 {
        // Cut from just before the word "done".
        finishSnap(cut: done.addingTimeInterval(-0.9))
      } else if elapsed > 60 || SnapRecorder.shared.quietFor > 4 {
        finishSnap(cut: nil)
      }
    }
  }

  private func playChime() {
    audio?.chime()
    beepedAt = Date()
  }

  // A quiet reminder that the mic is on.
  private func micBeep() {
    if phase == .speaking || phase == .confirming || phase == .recording {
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
    announcer.hush()
    resetVoice()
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
    request.contextualStrings = [wakeWord, "stop", "done", "snap this"]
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
        mayGreet = true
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
    case .thinking where greeting && reply.isEmpty && words.count >= 2 && !words.contains("stop") && afterWakeWord(text) == nil:
      // They went straight into the question: skip the hello.
      interrupt()
      phase = .hearing
      greeting = false
      status = "Listening..."
      question = ""
      carried = ""
      wholeTranscript = true
      heardAt = Date()
      startPictures()
      update(text)
    case .thinking, .speaking:
      // The reply check stops it from reacting to its own voice.
      if let after = afterWakeWord(text), afterWakeWord(reply) == nil {
        startQuestion()
        wakeEnd = words.count - Self.words(after).count
        update(after)
      } else if words.contains("stop"), !Self.words(reply).contains("stop") {
        stopReply()
      }
    case .confirming:
      guard answerOpen else { return }
      let said = words.joined(separator: " ")
      if said != answerWords {
        answerWords = said
        changedAt = Date()
      }
    case .recording:
      // "done" ends it, if nothing else is said right after.
      if words.last != "done" {
        doneHeardAt = nil
      } else if doneHeardAt == nil || words.count > previous.count {
        doneHeardAt = Date()
      }
    }
  }

  private static func words(_ text: String) -> [String] {
    text.lowercased()
      .replacingOccurrences(of: "'", with: "")
      .replacingOccurrences(of: "\u{2019}", with: "")
      // Keeps prices whole: 21,500.25 stays one number.
      .replacingOccurrences(of: #"(?<=\d),(?=\d{3})"#, with: "", options: .regularExpression)
      .split { !$0.isLetter && !$0.isNumber && $0 != "." }
      .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".")) }
      .filter { !$0.isEmpty }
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
      let words = Self.words(question)
      let isText = words.contains("text") || words.contains("message")
      if !isText, Self.wantsSnap(words) {
        startSnap()
      } else if !isText, let command = Self.logCommand(words) {
        runLog(command)
      } else if !isText, Self.wantsChart(words) {
        startChart(question)
      } else {
        ask()
      }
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
    if keepTalking || greeting { startFollowUp() } else { waitForWakeWord() }
  }

  // Keeps the conversation going without the wake word.
  private func startFollowUp() {
    mayGreet = false
    greeting = false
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
    waitingSince = Date()
    asking = false
    answerOpen = false
    mayGreet = false
    greeting = false
    followUp = false
    waitingForFollowUp = false
    aboutChart = false
    status = "Say \"\(wakeWord)\""
    question = ""
    listenAgain()
  }

  private func startQuestion() {
    if phase == .thinking || phase == .speaking { interrupt() }
    phase = .hearing
    followUp = false
    maybeEcho = false
    mayGreet = false
    greeting = false
    waitingForFollowUp = false
    status = "Listening..."
    question = ""
    carried = ""
    caption = ""
    sentPhoto = nil
    aboutChart = false
    heardAt = Date()
    changedAt = Date()
    announcer.hush()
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
    audio?.gotIt()
    beepedAt = Date()
    listenAgain()
    var asked = text
    if aboutChart {
      asked += "\n\n(If this is about the chart, answer from the screenshot sent before, not this camera picture.)"
    }
    exchangeTask = Task { await self.answer(asked) }
  }

  // Only the wake word was said: say hi back, then listen.
  private func greet() {
    mayGreet = false
    greeting = true
    phase = .thinking
    status = "Saying hi..."
    reply = ""
    replyDone = false
    askedAt = Date()
    listenAgain()
    let hello = "Yo \(wakeWord)!"
    exchangeTask = Task { await self.answer(hello, pictures: false) }
  }

  private func interrupt() {
    if !replyDone { cancelExchange() }
    replyDone = true
    announcer.hush()
    resetVoice()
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

  private func answer(_ text: String, pictures: Bool = true, shot: UIImage? = nil) async {
    // The real photo takes about a second to arrive from the glasses.
    while !Task.isCancelled, pictures, shot == nil, photoPending,
      Date().timeIntervalSince(photoAskedAt) < (bestFrame == nil ? 4.5 : 2.5)
    {
      try? await Task.sleep(for: .milliseconds(100))
    }
    if Task.isCancelled { return }
    let photo = shot ?? (pictures ? hiResPhoto ?? bestFrame : nil)
    sentPhoto = photo
    if pictures, photo == nil { status = "Thinking... (no camera picture)" }
    // A screenshot keeps more detail, so the price labels stay readable.
    let jpeg = photo.map { Self.jpeg($0, limit: shot == nil ? 1600 : 2400) }

    acted = false
    sentThisTurn = []
    var problem = "no reply"
    for _ in 0..<Self.configs.count {
      if Task.isCancelled { return }
      // A connection left idle for a long time is usually dead, so start a new one.
      if socket != nil, Date().timeIntervalSince(lastExchangeAt) > 240 {
        closeSocket()
        configIndex = 0
      }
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
        // Never ask again once a text was handled, or it could be sent twice.
        if acted {
          replyDone = true
          waitForWakeWord()
          return
        }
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
    resetVoice()
    ownVoice = SpokenVoice.mine != nil
    announcer.started = false

    var gotSomething = false
    var spokeAfterTool = true
    var serverIsClosing = false
    while true {
      let message = try await Self.receive(ws)
      try Task.checkCancellation()
      if message["goAway"] != nil { serverIsClosing = true }
      if let call = message["toolCall"] as? [String: Any],
        let requests = call["functionCalls"] as? [[String: Any]]
      {
        speakReply(all: true)
        var answers: [[String: Any]] = []
        for request in requests {
          let name = request["name"] as? String ?? ""
          var result = "That is not available."
          if name == "send_text" {
            acted = true
            result = await sendText(request["args"] as? [String: Any] ?? [:])
          }
          try Task.checkCancellation()
          answers.append(["id": request["id"] as? String ?? "", "name": name, "response": ["result": result]])
        }
        asking = false
        phase = .thinking
        status = "Thinking..."
        reply = ""
        spokenCount = 0
        heldAudio = []
        voiceAskedAt = nil
        announcer.started = false
        askedAt = Date()
        try await ws.send(.string(Self.json(["toolResponse": ["functionResponses": answers]])))
        // What it says after an action can be tiny or nothing at all.
        gotSomething = true
        spokeAfterTool = false
        continue
      }
      guard let content = message["serverContent"] as? [String: Any] else { continue }
      if let turn = content["modelTurn"] as? [String: Any],
        let parts = turn["parts"] as? [[String: Any]]
      {
        for part in parts {
          if let inline = part["inlineData"] as? [String: Any],
            let base64 = inline["data"] as? String,
            let pcm = Data(base64Encoded: base64)
          {
            if ownVoice {
              // Kept in case their voice will not play.
              heldAudio.append(pcm)
              playbackEndsAt = max(playbackEndsAt, Date())
            } else {
              play(pcm)
            }
            gotSomething = true
            spokeAfterTool = true
          }
        }
      }
      if let spoken = content["outputTranscription"] as? [String: Any],
        let piece = spoken["text"] as? String
      {
        reply += piece
        caption = reply
        speakReply(all: false)
        gotSomething = true
      }
      if content["turnComplete"] as? Bool == true && gotSomething { break }
    }
    speakReply(all: true)
    // Sound with no words to read: play it as it came.
    if ownVoice, voiceAskedAt == nil, !heldAudio.isEmpty { useAIVoice() }
    replyDone = true
    lastExchangeAt = Date()
    // With no closing words there may be leftovers, so do not reuse the connection.
    if serverIsClosing || !spokeAfterTool { closeSocket() }
    if phase == .thinking {
      if acted {
        afterReply()
      } else {
        waitForWakeWord()
        status = "Got a text answer with no sound"
      }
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
    var tools: [[String: Any]] = []
    if config.search { tools.append(["googleSearch": [String: Any]()]) }
    if config.actions { tools.append(["functionDeclarations": [Self.textTool]]) }
    if !tools.isEmpty { settings["tools"] = tools }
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
    let duck = wantsDucking
    try pipe.start(feeding: feed, phoneMic: usesPhoneMic, duck: duck)
    ducking = duck
    audio = pipe
  }

  private func restartAudio() {
    audio?.stop()
    audio = nil
    do {
      try startAudio()
      listenAgain()
    } catch {
      // The clock tries again.
    }
  }

  // TikTok mode was flipped.
  func audioModeChanged() {
    if isOn { restartAudio() }
  }

  // Lowers other apps while you talk to it, and lets them back up after.
  private func updateDucking() {
    let wanted = wantsDucking
    guard wanted != ducking, audio?.isRunning == true else { return }
    if !wanted, Date().timeIntervalSince(waitingSince) < 0.5 { return }
    ducking = wanted
    let session = AVAudioSession.sharedInstance()
    try? VoiceAudio.configure(phoneMic: usesPhoneMic, duck: wanted)
    try? session.setActive(true)
    // Ending the session is the sure way to give back their volume, but iPhone may not
    // let the mic start again from the background, so only do it with the app on screen.
    if !wanted, UIApplication.shared.applicationState == .active, session.isOtherAudioPlaying {
      audio?.stop()
      audio = nil
      try? session.setActive(false, options: .notifyOthersOnDeactivation)
      restartAudio()
    }
  }

  private nonisolated static func speechAllowed() async -> Bool {
    await withCheckedContinuation { continuation in
      SFSpeechRecognizer.requestAuthorization { @Sendable status in
        continuation.resume(returning: status == .authorized)
      }
    }
  }

  // MARK: Asking yes or no

  // The Yes and No buttons.
  func tap(_ word: String) {
    tapped = word
  }

  // Says something, then waits for a spoken or tapped reply. Nil means they stayed quiet.
  private func askUser(_ prompt: String, wait: Double, countdown: Bool) async -> String? {
    phase = .confirming
    asking = true
    answerOpen = false
    tapped = nil
    status = prompt
    await announcer.say(prompt)
    if Task.isCancelled { return "no" }
    defer {
      answerOpen = false
      asking = false
    }
    if let tapped { return tapped }
    playChime()
    answerWords = ""
    answerOpen = true
    changedAt = Date()
    listenAgain()
    let began = Date()
    while !Task.isCancelled {
      if let tapped { return tapped }
      if answerWords.isEmpty {
        let left = wait - Date().timeIntervalSince(began)
        if left <= 0 { return nil }
        status = countdown ? "Sending in \(Int(left.rounded(.up)))... say \"no\" to hold it" : prompt
      } else if Date().timeIntervalSince(changedAt) > (Self.isGo(answerWords) ? 0.7 : 1.4) {
        return answerWords
      }
      try? await Task.sleep(for: .milliseconds(100))
    }
    return "no"
  }

  private static func isGo(_ said: String) -> Bool {
    if yeses.contains(said) { return true }
    let words = said.split(separator: " ").map { String($0) }
    let holds: Set<String> = ["no", "not", "nah", "dont", "wait", "but", "change", "stop", "cancel", "wrong", "hold"]
    let starts: Set<String> = ["yes", "yeah", "yea", "yep", "yup", "yessir", "send", "bet"]
    guard words.count <= 4, let first = words.first, starts.contains(first) else { return false }
    return !words.contains { holds.contains($0) }
  }

  // MARK: Texting

  // Returns what to tell the AI happened.
  private func sendText(_ arguments: [String: Any]) async -> String {
    let who = (arguments["contact"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let message = (arguments["message"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    // Let anything it is already saying finish first.
    let waitedFrom = Date()
    while Date() < playbackEndsAt || (announcer.isSpeaking && Date().timeIntervalSince(waitedFrom) < 15),
      !Task.isCancelled
    {
      try? await Task.sleep(for: .milliseconds(100))
    }
    if Task.isCancelled { return "Not sent: cancelled." }
    phase = .confirming
    status = "Getting that text ready"
    waitingText = nil
    guard !who.isEmpty, !message.isEmpty else { return "Not sent. Ask who it is for and what to say." }
    guard await PhoneBook.allowed() else {
      return "Not sent: Lil Boom cannot see their contacts. Tell them to allow it in iPhone Settings."
    }
    let people = PhoneBook.find(who)
    guard let person = people.first else {
      return "Not sent: no contact called \(who). Ask for the name as it is saved."
    }
    if people.count > 1 {
      let names = people.prefix(4).map(\.name).joined(separator: ", ")
      return "Not sent: several contacts match \(who): \(names). Ask which one, then call send_text with the full name."
    }

    let key = person.number + "\n" + message
    if sentThisTurn.contains(key) { return "That was already sent. Do not send it again." }
    sentPhoto = nil
    caption = "To \(person.name): \(message)"
    let answer = await askUser("Sure, texting \(person.name): \(message)", wait: 5, countdown: true)
    if Task.isCancelled { return "Not sent: cancelled." }
    // Silence or a clear yes sends it. Anything else holds it.
    if let answer, !Self.isGo(answer) {
      audio?.lowTone()
      caption = "Not sent"
      return "Not sent. They said: \"\(answer)\". If that corrects the message or the person, call send_text again with the fix. Otherwise just say okay."
    }

    // iPhone only lets an app send from the screen.
    guard UIApplication.shared.applicationState == .active else {
      waitingText = (person, message)
      caption = "Waiting to send to \(person.name): \(message)"
      return "Not sent yet: Lil Boom is not on screen. Tell them to open Lil Boom and tap Send that text."
    }

    switch await deliver(to: person, message) {
    case true?:
      sentThisTurn.insert(key)
      playChime()
      caption = "Sent to \(person.name): \(message)"
      return "Sent. Reply with only the word: Sent."
    case false?:
      caption = "Not sent"
      return "Not sent: they closed it or the shortcut failed. Tell them in a few words."
    default:
      sentThisTurn.insert(key)
      caption = "Check Messages to see if it sent"
      return "Unknown whether it sent. Tell them to check Messages."
    }
  }

  // The button for a text that was confirmed while another app was up.
  func sendWaitingText() {
    guard phase == .waiting, let draft = waitingText else { return }
    waitingText = nil
    phase = .confirming
    actionTask = Task {
      let sent = await self.deliver(to: draft.person, draft.message)
      if Task.isCancelled { return }
      if sent == true {
        self.playChime()
        self.caption = "Sent to \(draft.person.name): \(draft.message)"
      } else {
        self.caption = "Check Messages, it may not have sent"
      }
      self.waitForWakeWord()
    }
  }

  // True if it sent, false if not, nil if there is no way to tell.
  private func deliver(to person: Person, _ message: String) async -> Bool? {
    guard UIApplication.shared.applicationState == .active else { return false }
    guard UserDefaults.standard.bool(forKey: "autoSend") else {
      status = "Tap the send arrow"
      return await messageSheet.send(to: person.number, message: message)
    }
    guard let url = TextShortcut.url(to: person.number, message: message) else { return false }
    status = "Sending..."
    shortcutResult = nil
    guard await UIApplication.shared.open(url, options: [:]) else { return false }
    let began = Date()
    while shortcutResult == nil, Date().timeIntervalSince(began) < 15, !Task.isCancelled {
      try? await Task.sleep(for: .milliseconds(100))
    }
    return shortcutResult
  }

  // The shortcut reports back through our app link.
  func opened(_ url: URL) {
    guard url.scheme == "cameraaccess", url.host == "lilboom" else { return }
    shortcutResult = url.query?.contains("sent=1") == true
  }

  // MARK: Their own voice

  func testVoice() {
    Task { await self.announcer.say("Yo, it's \(self.wakeWord), talking in your voice.") }
  }

  private func resetVoice() {
    ownVoice = false
    spokenCount = 0
    heldAudio = []
    voiceAskedAt = nil
  }

  // Reads the reply in their voice, a sentence at a time as it arrives.
  private func speakReply(all: Bool) {
    guard ownVoice else { return }
    let rest = String(reply.dropFirst(spokenCount))
    var part = rest
    if !all {
      // Only cut after a finished sentence, so a price like 21500.25 stays whole.
      var cut: String.Index?
      var index = rest.startIndex
      while index < rest.endIndex {
        let next = rest.index(after: index)
        if ".!?".contains(rest[index]), next < rest.endIndex, rest[next].isWhitespace { cut = next }
        index = next
      }
      guard let cut else { return }
      part = String(rest[..<cut])
    }
    guard part.contains(where: { $0.isLetter || $0.isNumber }) else { return }
    spokenCount += part.count
    if voiceAskedAt == nil { voiceAskedAt = Date() }
    announcer.queue(part)
    if phase == .thinking {
      phase = .speaking
      status = "Speaking. Say \"stop\" to end."
    }
  }

  // If their voice will not play (iPhone may block it off screen), use the AI's.
  private func useAIVoice() {
    announcer.hush()
    let held = heldAudio
    resetVoice()
    held.forEach { play($0) }
  }

  // MARK: Charts

  // The Charts switch: every new screenshot gets read out loud.
  func toggleChartMode() {
    if chartMode {
      chartMode = false
      return
    }
    Task {
      guard await Screenshots.allow(), !Screenshots.limited else {
        status = "In iPhone Settings, give Lil Boom Full Access to Photos first"
        return
      }
      chartSince = Date()
      chartMode = true
      if phase == .off { status = "Charts on. Now tap Start" }
    }
  }

  private static func wantsChart(_ words: [String]) -> Bool {
    let said = " " + words.joined(separator: " ") + " "
    return [
      " my chart ", " check the chart ", " check this chart ", " read the chart ", " read this chart ",
      " analyze the chart ", " analyze this chart ", " chart check ", " check chart ", " tradingview ",
      " trading view ", " market analysis ", " analyze the market ", " my screenshot ",
      " check the screenshot ", " read the screenshot ",
    ].contains { said.contains($0) }
  }

  // Starts reading a new screenshot if there is one. True if it did.
  private func watchForChart() -> Bool {
    guard chartMode, Date().timeIntervalSince(chartCheckedAt) > 1, Screenshots.canRead else { return false }
    chartCheckedAt = Date()
    guard let shot = Screenshots.newest(after: chartSince), shot.localIdentifier != lastShotID else { return false }
    lastShotID = shot.localIdentifier
    chartSince = shot.creationDate ?? Date()
    announcer.hush()
    startChart("Read this chart.")
    return true
  }

  private func startChart(_ asked: String) {
    followUp = false
    waitingForFollowUp = false
    maybeEcho = false
    mayGreet = false
    greeting = false
    aboutChart = true
    phase = .thinking
    status = "Looking at your chart..."
    caption = asked
    sentPhoto = nil
    reply = ""
    replyDone = false
    askedAt = Date()
    audio?.gotIt()
    beepedAt = Date()
    listenAgain()
    exchangeTask = Task { await self.answerChart(asked) }
  }

  private func answerChart(_ asked: String) async {
    if !Screenshots.decided, UIApplication.shared.applicationState == .active {
      _ = await Screenshots.allow()
      askedAt = Date()
    }
    // A screenshot from the last few minutes beats any photo of a screen.
    var shot: UIImage?
    if Screenshots.canRead, let found = Screenshots.newest(after: Date().addingTimeInterval(-180)) {
      lastShotID = found.localIdentifier
      shot = await Screenshots.picture(found)
    }
    if Task.isCancelled { return }

    var prompt = asked + "\n\n"
    if shot != nil {
      prompt += "This picture is a screenshot from their phone. Start with the words From your screenshot. "
    } else {
      prompt += "This picture is from their camera, maybe aimed at a chart on a screen. Start with the words From the camera. "
      prompt += "If you cannot clearly read a chart, tell them to take a screenshot. "
    }
    prompt += "For this one you may use up to six short sentences, under 90 words. Give the symbol and timeframe if you can see them, "
    prompt += "the bias, the nearest liquidity above and below, any fair value gap or order block that matters, "
    prompt += "and what would have to happen before a long or a short makes sense. "
    prompt += "Only say prices you can clearly read in the picture, and say when you cannot. "
    prompt += "If the setup is weak or unclear, say it is a wait. Do not tell them to buy or sell. "
    prompt += "If the picture is not a price chart, ignore all of this and just answer what they asked."
    let own = (UserDefaults.standard.string(forKey: "chartStyle") ?? "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    if !own.isEmpty { prompt += " Their own directions for charts: \(own)" }
    await answer(prompt, shot: shot)
  }

  // MARK: Trade log

  private enum LogCommand { case add(String), read, undo }

  private static func logCommand(_ words: [String]) -> LogCommand? {
    var rest = words[...]
    while let first = rest.first, ["yo", "hey", "ayy", "aye", "can", "could", "you", "ya", "please"].contains(first) {
      rest = rest.dropFirst()
    }
    let said = rest.joined(separator: " ")
    let reads = ["read my log", "read the log", "read my trade log", "read my journal", "read back my log", "read my trades"]
    if reads.contains(where: { said.hasPrefix($0) }) { return .read }
    let undos = [
      "delete last log", "delete the last log", "delete my last log", "delete that log", "scratch that log",
      "delete last entry", "delete the last entry",
    ]
    if undos.contains(where: { said.hasPrefix($0) }) { return .undo }
    guard let first = rest.first, first == "log" || first == "journal" else { return nil }
    var note = rest.dropFirst()
    // "Log in to..." is not a note.
    if let next = note.first, ["in", "into", "out", "on", "off"].contains(next) { return nil }
    if let next = note.first, next == "this" || next == "that" { note = note.dropFirst() }
    return note.isEmpty ? nil : .add(note.joined(separator: " "))
  }

  private func runLog(_ command: LogCommand) {
    followUp = false
    waitingForFollowUp = false
    phase = .confirming
    sentPhoto = nil
    audio?.gotIt()
    beepedAt = Date()

    let words: String
    switch command {
    case .add(let note):
      words = TradeLog.add(note) ? "Logged: \(note)" : "I couldn't save that."
    case .undo:
      if let gone = TradeLog.removeLast() {
        words = "Removed: \(gone)"
      } else {
        words = "Your log is empty."
      }
    case .read:
      let today = TradeLog.today()
      if today.isEmpty {
        words = "Nothing logged today."
      } else {
        let count = today.count == 1 ? "1 note" : "\(today.count) notes"
        words = "\(count) today. " + today.suffix(5).joined(separator: ". ")
      }
    }
    status = "Trade log"
    caption = words
    actionTask = Task {
      await self.announcer.say(words)
      if !Task.isCancelled { self.waitForWakeWord() }
    }
  }

  // MARK: Call-outs

  private func callTheClock() {
    guard UserDefaults.standard.bool(forKey: "callOuts"), audio?.isRunning == true,
      let call = MarketClock.due(at: Date(), said: calledOut)
    else { return }
    calledOut.insert(call.key)
    caption = call.words
    Task { await self.announcer.say(call.words) }
  }

  // MARK: Snaps

  private static func wantsSnap(_ words: [String]) -> Bool {
    guard words.count <= 8 else { return false }
    let said = " " + words.joined(separator: " ") + " "
    return [
      " snap this ", " snap dis ", " snap that ", " snap these ", " snap it ", " send a snap ",
      " take a snap ", " snapchat this ", " record this ", " record that ", " take a video ",
      " start recording ",
    ].contains { said.contains($0) }
  }

  private func startSnap() {
    followUp = false
    waitingForFollowUp = false
    phase = .confirming
    status = "Getting ready to record"
    sentPhoto = nil
    audio?.gotIt()
    beepedAt = Date()
    actionTask = Task { await self.record() }
  }

  private func record() async {
    if usesPhoneCamera {
      await startCamera()
      let began = Date()
      while Date().timeIntervalSince(latestFrameAt) > 1, Date().timeIntervalSince(began) < 3, !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(100))
      }
    } else if camera?.hasStream == false {
      await startCamera()
      let began = Date()
      while camera?.hasStream == false, Date().timeIntervalSince(began) < 5, !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(100))
      }
    }
    if Task.isCancelled { return }
    let canSee = usesPhoneCamera ? Date().timeIntervalSince(latestFrameAt) < 2 : camera?.hasStream == true
    guard canSee else {
      await announcer.say(usesPhoneCamera
        ? "Open Lil Boom to use the iPhone camera."
        : "I can't see through your glasses right now.")
      if !Task.isCancelled { waitForWakeWord() }
      return
    }
    await announcer.say("Sure, I'm recording. Say done when you're finished.")
    if Task.isCancelled { return }
    SnapRecorder.shared.start(phone: usesPhoneCamera)
    let asked = Date()
    while !SnapRecorder.shared.isRunning, Date().timeIntervalSince(asked) < 10, !Task.isCancelled {
      try? await Task.sleep(for: .milliseconds(50))
    }
    if Task.isCancelled { return }
    guard SnapRecorder.shared.isRunning else {
      SnapRecorder.shared.cancel()
      await announcer.say("The camera didn't start recording. Try again.")
      if !Task.isCancelled { waitForWakeWord() }
      return
    }
    // The chime means it really is recording now.
    playChime()
    recordingStartedAt = Date()
    doneHeardAt = nil
    phase = .recording
    status = "Recording. Say \"done\" to stop."
    caption = ""
    listenAgain()
  }

  func finishSnap(cut: Date?) {
    guard phase == .recording else { return }
    phase = .confirming
    status = "Saving..."
    doneHeardAt = nil
    playChime()
    actionTask = Task { await self.saveSnap(cut: cut) }
  }

  func cancelSnap() {
    guard phase == .recording else { return }
    SnapRecorder.shared.cancel()
    audio?.lowTone()
    waitForWakeWord()
  }

  private func saveSnap(cut: Date?) async {
    let url = await SnapRecorder.shared.finish(cut: cut)
    if Task.isCancelled { return }
    guard let url else {
      await announcer.say("That didn't record. Try again.")
      if !Task.isCancelled { waitForWakeWord() }
      return
    }
    let saved = await CameraRoll.save(url)
    if Task.isCancelled { return }
    snapURL = url
    caption = saved ? "Snap saved to your Photos" : "Snap recorded, but Photos is not allowed"
    let answer = await askUser("Got it. Send it to your streaks?", wait: 8, countdown: false)
    if Task.isCancelled { return }
    // A looser yes is fine here, because nothing sends without their taps.
    let words = Self.words(answer ?? "")
    if let first = words.first, ["yes", "yeah", "yea", "yep", "yup", "yessir", "send", "sure", "bet", "ok", "okay", "do"].contains(first),
      !words.contains(where: { ["no", "not", "nah", "dont"].contains($0) })
    {
      await shareSnap()
    } else {
      audio?.lowTone()
      await announcer.say(saved ? "Okay. It's in your Photos." : "Okay.")
    }
    if !Task.isCancelled { waitForWakeWord() }
  }

  // Snapchat does not let other apps pick friends or press send, so they finish it there.
  private func shareSnap() async {
    guard let url = snapURL else { return }
    guard UIApplication.shared.applicationState == .active else {
      await announcer.say("Open Lil Boom on your phone and tap Send last snap.")
      return
    }
    status = "Pick Snapchat, then your streaks"
    await announcer.say("Tap Snapchat, then your streak shortcut.")
    if Task.isCancelled { return }
    if await CameraRoll.share(url) {
      playChime()
      snapURL = nil
    }
  }

  func sendSnapTapped() {
    guard phase == .waiting, snapURL != nil else { return }
    phase = .confirming
    actionTask = Task {
      await self.shareSnap()
      if !Task.isCancelled { self.waitForWakeWord() }
    }
  }

  // MARK: Pictures

  // Every camera frame passes through here.
  func newFrame(_ image: UIImage) {
    guard !usesPhoneCamera else { return }
    latestFrame = image
    latestFrameAt = Date()
  }

  // The same, from the iPhone camera.
  func newPhoneFrame(_ image: UIImage) {
    guard usesPhoneCamera else { return }
    latestFrame = image
    latestFrameAt = Date()
  }

  // For each new question: ask the glasses for a real photo, and watch the video as a backup.
  private func startPictures() {
    bestFrame = nil
    bestSharpness = -1
    hiResPhoto = nil
    photoAskedAt = Date()
    photoPending = usesPhoneCamera ? false : camera?.photoForAssistant() ?? false
    takePicture()
  }

  // The real photo from the glasses has arrived.
  func gotPhoto(_ image: UIImage) {
    guard photoPending, Date().timeIntervalSince(photoAskedAt) < 8 else { return }
    photoPending = false
    hiResPhoto = image
  }

  // Turned upright, and no bigger than needed, before it is sent.
  private static func jpeg(_ image: UIImage, limit: CGFloat) -> Data {
    let longest = max(image.size.width, image.size.height, 1)
    let scale = min(1, limit / longest)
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
    SnapRecorder.shared.appendSound(buffer)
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

  // Other apps keep playing. With the glasses mic their sound drops to call quality;
  // with the iPhone mic (TikTok mode) it stays normal.
  static func configure(phoneMic: Bool, duck: Bool) throws {
    var options: AVAudioSession.CategoryOptions = [.mixWithOthers, .defaultToSpeaker]
    options.insert(phoneMic ? .allowBluetoothA2DP : .allowBluetoothHFP)
    if duck { options.insert(.duckOthers) }
    try AVAudioSession.sharedInstance().setCategory(
      .playAndRecord, mode: phoneMic ? .default : .voiceChat, options: options)
  }

  func start(feeding feed: SpeechFeed, phoneMic: Bool, duck: Bool) throws {
    let session = AVAudioSession.sharedInstance()
    try Self.configure(phoneMic: phoneMic, duck: duck)
    try session.setActive(true)
    // Lets the wake word buzz work while the mic is open.
    try? session.setAllowHapticsAndSystemSoundsDuringRecording(true)
    let mic: AVAudioSession.Port = phoneMic ? .builtInMic : .bluetoothHFP
    if let input = session.availableInputs?.first(where: { $0.portType == mic }) {
      try? session.setPreferredInput(input)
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

  // One note: it took what you said.
  func gotIt() {
    note(1175, seconds: 0.08)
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
