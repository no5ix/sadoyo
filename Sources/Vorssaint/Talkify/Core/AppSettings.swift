// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Ported from Talkify (https://github.com/tornikegomareli/Talkify),
// Copyright (c) 2026 Tornike Gomareli, MIT-licensed. Types are prefixed
// with "Talkify" and adapted to Sadoyo's lifecycle; see
// docs/talkify-attribution.md for the license text and the adaptations.
import AppKit
import Foundation
import Observation
import SwiftUI

/// The application settings: every user-facing preference in one observable,
/// UserDefaults-backed store. Settings binds to it, the HUD observes it, and
/// nothing else touches UserDefaults for these keys.
///
/// The key strings predate this module and must not change — they are what
/// existing users' picks are stored under (and, for sounds, the rawValue also
/// prefixes the bundled asset names).
@MainActor
@Observable
final class TalkifySettings {
  private enum Keys {
    static let soundSet = "dictationSoundSet"
    static let soundsEnabled = "dictationSoundsEnabled"
    static let duckOtherAudio = "duckOtherAudioWhileDictating"
    static let soundVolume = "dictationSoundVolume"
    static let voiceVisual = "hudVoiceVisual"
    static let waveformStyle = "hudWaveformStyle"
    static let revealStyle = "hudRevealStyle"
    static let longDraftStyle = "hudLongDraftStyle"
    static let glowPalette = "hudGlowPalette"
    static let glowCenter = "hudGlowCenter"
    static let flyingGhostShowsDraft = "hudFlyingGhostShowsDraft"
    static let hudScale = "hudScale"
    static let readAloudVoice = "readAloudVoice"
    static let readAloudTranslates = "readAloudTranslates"
    static let dictationTriggerBinding = "dictationTriggerBinding"
    static let readAloudBinding = "readAloudBinding"
    static let recognitionLocale = "recognitionLocale"
    static let secondaryRecognitionLocale = "recognitionLocaleSecondary"
    static let secondaryTriggerBinding = "dictationTriggerBindingSecondary"
    static let translateTriggerBinding = "dictationTriggerBindingTranslate"
    static let translationTarget = "translationTargetLanguage"
    static let transcriptDestination = "transcriptDestination"
    static let transcriptFolder = "transcriptFolder"
    static let insertionDestination = "dictationInsertionDestination"
    static let hudClearsMenuBar = "hudClearsMenuBar"
    static let historyEnabled = "dictationHistoryEnabled"
    static let historyFolder = "dictationHistoryFolder"
    static let promptShapingEnabled = "dictationPromptShapingEnabled"
    static let promptShapingPrompt = "dictationPromptShapingPrompt"
    static let shapingPrompts = "dictationShapingPrompts"
    /// Sparkle's own key, set once the app has launched before. It tells an
    /// update from a fresh install.
    static let hasLaunchedBefore = "SUHasLaunchedBefore"
  }

  @ObservationIgnored
  private let defaults: UserDefaults

  var soundSet: TalkifyDictationSoundSet {
    didSet { defaults.set(soundSet.rawValue, forKey: Keys.soundSet) }
  }

  /// Lowers the system output while a session listens. Off by default: it
  /// moves a system-wide control, which is not something to start doing to
  /// someone who did not ask for it.
  var duckOtherAudioWhileDictating: Bool {
    didSet { defaults.set(duckOtherAudioWhileDictating, forKey: Keys.duckOtherAudio) }
  }

  var dictationSoundsEnabled: Bool {
    didSet { defaults.set(dictationSoundsEnabled, forKey: Keys.soundsEnabled) }
  }

  private var storedDictationSoundVolume: Double

  var dictationSoundVolume: Double {
    get { storedDictationSoundVolume }
    set {
      storedDictationSoundVolume = TalkifyDictationSoundSettings.normalizedVolume(newValue)
      defaults.set(storedDictationSoundVolume, forKey: Keys.soundVolume)
    }
  }

  /// Where a Drop Transcription writes its transcript. The chosen folder is
  /// kept even while the pick is `besideSource`, so switching back and forth
  /// does not lose it.
  var transcriptDestination: TalkifyTranscriptDestination.Preference {
    didSet { defaults.set(transcriptDestination.rawValue, forKey: Keys.transcriptDestination) }
  }

  var transcriptFolder: URL? {
    didSet { defaults.set(transcriptFolder?.path(percentEncoded: false), forKey: Keys.transcriptFolder) }
  }

  /// Where a finished Direct Dictation session's text goes: the paste that
  /// always happened, the clipboard alone, or both.
  var insertionDestination: TalkifyInsertionDestination {
    didSet { defaults.set(insertionDestination.rawValue, forKey: Keys.insertionDestination) }
  }

  /// Whether finished dictation text is saved to the history folder. Off by
  /// default: persisting no recognized text is the standing privacy stance,
  /// and only the user turns this on.
  var dictationHistoryEnabled: Bool {
    didSet { defaults.set(dictationHistoryEnabled, forKey: Keys.historyEnabled) }
  }

  /// The history folder, kept even while history is off so turning it back
  /// on returns to the same place. Nil means the default `~/Documents/Sadoyo/Dictation/`.
  var dictationHistoryFolder: URL? {
    didSet { defaults.set(dictationHistoryFolder?.path(percentEncoded: false), forKey: Keys.historyFolder) }
  }

  /// The folder history writes to right now: the user's pick, or the default.
  var resolvedHistoryFolder: URL {
    dictationHistoryFolder ?? TalkifyDictationHistoryStore.defaultFolderURL
  }

  /// Whether the beta prompt shaping pass runs on finished dictation text.
  /// Off by default: the default session inserts raw finalized text exactly
  /// as it always has.
  var promptShapingEnabled: Bool {
    didSet { defaults.set(promptShapingEnabled, forKey: Keys.promptShapingEnabled) }
  }

  /// The selected shaping prompt's id, kept even while shaping is off.
  var promptShapingPromptID: String {
    didSet { defaults.set(promptShapingPromptID, forKey: Keys.promptShapingPrompt) }
  }

  /// The user-editable shaping prompt library, stored whole as JSON. A
  /// missing or unreadable value reseeds from the built-in defaults rather
  /// than presenting an empty library.
  var shapingPrompts: [TalkifyShapingPrompt] {
    didSet {
      if let data = try? JSONEncoder().encode(shapingPrompts) {
        defaults.set(data, forKey: Keys.shapingPrompts)
      }
    }
  }

  /// Puts the seed prompts back. The selection is left alone on purpose: a
  /// selected id the seeds do not carry resolves to nil, which already
  /// inserts the raw words unchanged.
  func restoreDefaultShapingPrompts() {
    shapingPrompts = TalkifyShapingPrompt.defaults
  }

  /// A voice visual stored under a name it has since lost. Flying Ghost
  /// shipped in 0.9.0 as "Intelligence"; reading that back as anything else
  /// would silently drop the user's pick.
  static func renamedVoiceVisual(_ stored: String?) -> TalkifyHUDVoiceVisualStyle? {
    stored == "Intelligence" ? .flyingGhost : nil
  }

  var voiceVisual: TalkifyHUDVoiceVisualStyle {
    didSet { defaults.set(voiceVisual.rawValue, forKey: Keys.voiceVisual) }
  }

  var waveformStyle: TalkifyHUDWaveformStyle {
    didSet { defaults.set(waveformStyle.rawValue, forKey: Keys.waveformStyle) }
  }

  var revealStyle: TalkifyHUDRevealStyle {
    didSet { defaults.set(revealStyle.rawValue, forKey: Keys.revealStyle) }
  }

  var longDraftStyle: TalkifyHUDLongDraftStyle {
    didSet { defaults.set(longDraftStyle.rawValue, forKey: Keys.longDraftStyle) }
  }

  var glowPalette: TalkifyHUDGlowPalette {
    didSet { defaults.set(glowPalette.rawValue, forKey: Keys.glowPalette) }
  }

  var glowCenter: TalkifyHUDGlowCenterStyle {
    didSet { defaults.set(glowCenter.rawValue, forKey: Keys.glowCenter) }
  }

  /// Whether Flying Ghost widens into the live draft once words arrive. Off,
  /// it stays at its listening width for the whole session.
  var flyingGhostShowsDraft: Bool {
    didSet { defaults.set(flyingGhostShowsDraft, forKey: Keys.flyingGhostShowsDraft) }
  }

  /// How large the HUD shape is, as a fraction of the standard size.
  /// `TalkifyHUDMetrics` clamps it to its supported range; a stored value outside
  /// that range comes back clamped rather than refused.
  var hudScale: Double {
    didSet { defaults.set(hudScale, forKey: Keys.hudScale) }
  }

  /// The Read Aloud voice's `AVSpeechSynthesisVoice` identifier; empty
  /// means the system default voice.
  /// Whether Read Aloud translates a selection into the voice's own language
  /// before speaking it. Off by default: Read Aloud has always read what was
  /// written, and translating without being asked would change what a shortcut
  /// someone already uses does.
  var readAloudTranslates: Bool {
    didSet { defaults.set(readAloudTranslates, forKey: Keys.readAloudTranslates) }
  }

  /// Whether the shape hangs below the menu bar on a display with no notch.
  ///
  /// Off, so it sits where the notch would be and looks like the housing it
  /// imitates. On for a crowded menu bar, where a centred 540-point shape can
  /// reach far enough right to cover a status item — including Talkify's own,
  /// which is how a session is stopped without the key (issue #83).
  var hudClearsMenuBar: Bool {
    didSet { defaults.set(hudClearsMenuBar, forKey: Keys.hudClearsMenuBar) }
  }

  var readAloudVoiceID: String {
    didSet { defaults.set(readAloudVoiceID, forKey: Keys.readAloudVoice) }
  }

  var dictationTriggerBinding: TalkifyKeyBinding {
    didSet { Self.store(dictationTriggerBinding, in: defaults, key: Keys.dictationTriggerBinding) }
  }

  /// Nil is a state the feature lives in: no Read Aloud key, so the key the
  /// system itself owns keeps working.
  var readAloudBinding: TalkifyKeyBinding? {
    didSet { Self.store(readAloudBinding, in: defaults, key: Keys.readAloudBinding) }
  }

  /// The dictation language, as a locale identifier; empty means follow the
  /// Mac's own language, which is what every session did before the Language
  /// section existed.
  var recognitionLocaleIdentifier: String {
    didSet {
      defaults.set(recognitionLocaleIdentifier, forKey: Keys.recognitionLocale)
      // Choosing the second language as the first leaves one language behind
      // two keys, so the second turns off rather than becoming a duplicate.
      if !recognitionLocaleIdentifier.isEmpty,
       recognitionLocaleIdentifier == secondaryRecognitionLocaleIdentifier {
        secondaryRecognitionLocaleIdentifier = ""
      }
    }
  }

  /// The second language, with its own trigger. Empty means off, which is the
  /// default: one trigger, one language, exactly as before.
  var secondaryRecognitionLocaleIdentifier: String {
    didSet {
      defaults.set(
        secondaryRecognitionLocaleIdentifier,
        forKey: Keys.secondaryRecognitionLocale
      )
    }
  }

  var secondaryTriggerBinding: TalkifyKeyBinding {
    didSet { Self.store(secondaryTriggerBinding, in: defaults, key: Keys.secondaryTriggerBinding) }
  }

  /// The trigger that dictates in the primary language and inserts a
  /// translation. Defaults to right command, which shares no key with fn:
  /// any fn combination would end a held plain session the moment its
  /// modifier arrived, because fn alone is already a trigger.
  var translateTriggerBinding: TalkifyKeyBinding {
    didSet { Self.store(translateTriggerBinding, in: defaults, key: Keys.translateTriggerBinding) }
  }

  /// The language Dictate and Translate translates into, as a language code.
  /// Empty means off, which is the default: the trigger is not installed at
  /// all until a target is chosen, so an unconfigured key swallows nothing.
  var translationTargetIdentifier: String {
    didSet { defaults.set(translationTargetIdentifier, forKey: Keys.translationTarget) }
  }

  var isTranslationEnabled: Bool {
    !translationTargetIdentifier.isEmpty
  }

  /// The pair a session would translate, or nil when translation is off or
  /// would translate a language into itself.
  func translationPair(from source: Locale) -> TalkifyTranslationPair? {
    guard isTranslationEnabled else { return nil }
    let target = Locale.Language(identifier: translationTargetIdentifier)
    guard let sourceCode = source.language.languageCode?.identifier,
       let targetCode = target.languageCode?.identifier,
       sourceCode != targetCode
    else {
      return nil
    }
    return TalkifyTranslationPair(source: source.language, target: target)
  }

  /// True once a second language is chosen. The second trigger is ignored
  /// while this is false, so an unused binding cannot start a session.
  /// The labels a split Drop Target shows, or empty when one language is
  /// configured and the target stays whole.
  var languageTagsForDrop: [String] {
    guard isSecondLanguageEnabled else { return [] }
    let primary = recognitionLocaleIdentifier.isEmpty
      ? Locale.current.identifier
      : recognitionLocaleIdentifier
    return [primary, secondaryRecognitionLocaleIdentifier]
      .map { TalkifySpeechLanguageCatalog.tag(for: Locale(identifier: $0)) }
  }

  /// Which language a drop chose. Index 1 is the second language and only
  /// exists while the target is split; anything else is the primary.
  func localeIdentifierForDrop(languageIndex: Int) -> String {
    guard languageIndex == 1, isSecondLanguageEnabled else {
      return recognitionLocaleIdentifier
    }
    return secondaryRecognitionLocaleIdentifier
  }

  var isSecondLanguageEnabled: Bool {
    !secondaryRecognitionLocaleIdentifier.isEmpty
  }

  /// Transient, never persisted: true while a Shortcuts input recorder is
  /// armed, so global trigger handling pauses and the rebind input cannot
  /// start a session.
  var isRecordingKeybind = false

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    soundSet = Self.stored(in: defaults, key: Keys.soundSet) ?? .synth8
    dictationSoundsEnabled = defaults.object(forKey: Keys.soundsEnabled) as? Bool ?? true
    duckOtherAudioWhileDictating = defaults.object(forKey: Keys.duckOtherAudio) as? Bool ?? false
    let storedSoundVolume = defaults.object(forKey: Keys.soundVolume) as? Double ?? 0.5
    storedDictationSoundVolume = TalkifyDictationSoundSettings.normalizedVolume(storedSoundVolume)
    transcriptDestination = Self.stored(in: defaults, key: Keys.transcriptDestination) ?? .besideSource
    transcriptFolder = (defaults.string(forKey: Keys.transcriptFolder)).map { URL(filePath: $0) }
    insertionDestination = Self.stored(in: defaults, key: Keys.insertionDestination) ?? .insert
    dictationHistoryEnabled = defaults.object(forKey: Keys.historyEnabled) as? Bool ?? false
    dictationHistoryFolder = (defaults.string(forKey: Keys.historyFolder)).map { URL(filePath: $0) }
    promptShapingEnabled = defaults.object(forKey: Keys.promptShapingEnabled) as? Bool ?? false
    promptShapingPromptID = defaults.string(forKey: Keys.promptShapingPrompt)
      ?? TalkifyShapingPrompt.defaults[0].id
    shapingPrompts = Self.storedShapingPrompts(in: defaults) ?? TalkifyShapingPrompt.defaults
    // A fresh install opens on Flying Ghost in Intelligence. An install from
    // before 1.0.0 keeps the look it had, Waveform in Spectrum. Settings load
    // before Sparkle starts, so its launch mark is still unset on a first
    // launch. The pick is stored at once, so later launches read it back.
    let isUpdate = defaults.bool(forKey: Keys.hasLaunchedBefore)
    voiceVisual = Self.stored(in: defaults, key: Keys.voiceVisual)
      ?? Self.renamedVoiceVisual(defaults.string(forKey: Keys.voiceVisual))
      ?? (isUpdate ? .waveform : .flyingGhost)
    waveformStyle = Self.stored(in: defaults, key: Keys.waveformStyle) ?? .chartLine
    revealStyle = Self.stored(in: defaults, key: Keys.revealStyle) ?? .slide
    longDraftStyle = Self.stored(in: defaults, key: Keys.longDraftStyle) ?? .growDown
    glowPalette = Self.stored(in: defaults, key: Keys.glowPalette)
      ?? (isUpdate ? .spectrum : .intelligence)
    glowCenter = Self.stored(in: defaults, key: Keys.glowCenter) ?? .particles
    // `bool(forKey:)` reads a missing key as false, which would hide the draft
    // from everyone who never touched the toggle, so absence is checked directly.
    flyingGhostShowsDraft = defaults.object(forKey: Keys.flyingGhostShowsDraft) as? Bool ?? true
    // `double(forKey:)` reads a missing key as zero, which would start every
    // existing user at the smallest HUD, so absence is checked directly.
    hudScale = defaults.object(forKey: Keys.hudScale) as? Double
      ?? Double(TalkifyHUDMetrics.maximumScale)
    hudClearsMenuBar = defaults.bool(forKey: Keys.hudClearsMenuBar)
    readAloudVoiceID = defaults.string(forKey: Keys.readAloudVoice) ?? ""
    readAloudTranslates = defaults.bool(forKey: Keys.readAloudTranslates)
    dictationTriggerBinding = Self.storedBinding(
      in: defaults,
      key: Keys.dictationTriggerBinding,
      allowsMouseButton: true
    ) ?? .rightCommandTrigger
    // Read Aloud has no key until the person records one: the ported default
    // was option-escape, the macOS Spoken Content combo, and a system combo
    // the feature swallows is a worse answer than no answer.
    readAloudBinding = Self.storedBinding(
      in: defaults,
      key: Keys.readAloudBinding,
      allowsMouseButton: false
    )
    recognitionLocaleIdentifier = defaults.string(forKey: Keys.recognitionLocale) ?? ""
    secondaryRecognitionLocaleIdentifier =
      defaults.string(forKey: Keys.secondaryRecognitionLocale) ?? ""
    secondaryTriggerBinding = Self.storedBinding(
      in: defaults,
      key: Keys.secondaryTriggerBinding,
      allowsMouseButton: true
    ) ?? .rightOptionTrigger
    translateTriggerBinding = Self.storedBinding(
      in: defaults,
      key: Keys.translateTriggerBinding,
      allowsMouseButton: true
    ) ?? .rightCommandTrigger
    translationTargetIdentifier = defaults.string(forKey: Keys.translationTarget) ?? ""
    // Stores the look picked above for a new install or an update.
    if defaults.object(forKey: Keys.voiceVisual) == nil {
      defaults.set(voiceVisual.rawValue, forKey: Keys.voiceVisual)
    }
    if defaults.object(forKey: Keys.glowPalette) == nil {
      defaults.set(glowPalette.rawValue, forKey: Keys.glowPalette)
    }
  }

  private static func stored<Value: RawRepresentable<String>>(
    in defaults: UserDefaults,
    key: String
  ) -> Value? {
    defaults.string(forKey: key).flatMap { Value(rawValue: $0) }
  }

  /// `allowsMouseButton` is false for Read Aloud, which fires from keyDown
  /// and so has no mouse path at all: a stored mouse binding there could only
  /// ever be dead.
  private static func storedBinding(
    in defaults: UserDefaults,
    key: String,
    allowsMouseButton: Bool
  ) -> TalkifyKeyBinding? {
    guard let data = defaults.data(forKey: key),
       let binding = try? JSONDecoder().decode(TalkifyKeyBinding.self, from: data),
       allowsMouseButton || !binding.isMouseButton
    else { return nil }
    return binding
  }

  private static func storedShapingPrompts(in defaults: UserDefaults) -> [TalkifyShapingPrompt]? {
    guard let data = defaults.data(forKey: Keys.shapingPrompts),
       let prompts = try? JSONDecoder().decode([TalkifyShapingPrompt].self, from: data)
    else { return nil }
    return prompts
  }

  private static func store(_ binding: TalkifyKeyBinding?, in defaults: UserDefaults, key: String) {
    guard let binding else {
      defaults.removeObject(forKey: key)
      return
    }
    if let data = try? JSONEncoder().encode(binding) {
      defaults.set(data, forKey: key)
    }
  }

  /// Read Aloud's binding is the one that may be absent: nil means no key.
  func binding(for role: TalkifyBindingRole) -> TalkifyKeyBinding? {
    switch role {
    case .dictation: dictationTriggerBinding
    case .secondLanguage: secondaryTriggerBinding
    case .translate: translateTriggerBinding
    case .readAloud: readAloudBinding
    }
  }

  func setBinding(_ binding: TalkifyKeyBinding?, for role: TalkifyBindingRole) {
    guard let binding else {
      // Only Read Aloud ships without a key; the trigger roles always hold one.
      if role == .readAloud { readAloudBinding = nil }
      return
    }
    switch role {
    case .dictation: dictationTriggerBinding = binding
    case .secondLanguage: secondaryTriggerBinding = binding
    case .translate: translateTriggerBinding = binding
    case .readAloud: readAloudBinding = binding
    }
  }

  /// The role already using this exact input and modifiers, if any.
  ///
  /// One rule in one place: the recorders, the Language section and
  /// `setBindings` would otherwise each decide for themselves what clashes.
  /// A second language that is off holds no binding, so it clashes with
  /// nothing. Only the input matters — the same binding recorded and clicked
  /// carries a different label, and comparing whole values would miss it.
  func roleUsing(_ candidate: TalkifyKeyBinding, excluding role: TalkifyBindingRole) -> TalkifyBindingRole? {
    TalkifyBindingRole.allCases.first { other in
      guard other != role else { return false }
      guard other != .secondLanguage || isSecondLanguageEnabled else { return false }
      // A translate trigger that has no target holds no binding, so an
      // unconfigured one must not report a clash with a real binding.
      guard other != .translate || isTranslationEnabled else { return false }
      guard let held = binding(for: other) else { return false }
      return held.hasSameInputAndModifiers(as: candidate)
    }
  }
}

/// Which recorded binding is being talked about. Shared so the Shortcuts
/// section, the Language section and the event tap all name the same three
/// roles.
enum TalkifyBindingRole: Hashable, CaseIterable {
  case dictation
  case secondLanguage
  case translate
  case readAloud

  var title: String {
    switch self {
    case .dictation: "Direct Dictation"
    case .secondLanguage: "Second Language"
    case .translate: "Translate"
    case .readAloud: "Read Aloud"
    }
  }
}

/// The accent the ported surfaces fall back to when the user's Glow palette
/// is not in play: the Drop Transcription target, card and notice, and the
/// status-ghost hue they share.
///
/// Talkify took it from its own Settings theme ("Talkify blue", a fixed
/// accent that no Glow palette recolors). Sadoyo owns its chrome and its
/// theme, so the value is injected here rather than imported: Layer A never
/// names a Sadoyo type. Set it once at launch from Sadoyo's theme; until then
/// it is Talkify's own blue, which is what the port shipped with.
enum TalkifyTheme {
  /// The blue for anything drawn into an `NSImage` or an `NSColor` — the HUD's
  /// drop accent, and Sadoyo's status item icons in Talkify.
  ///
  /// Written once, on the main actor, before the first session starts, and
  /// read from the main actor afterwards: `NSColor` is an immutable value, so
  /// the sharing is safe and only the one write needs the rule stated.
  nonisolated(unsafe) static var accentColor = NSColor(red: 0.36, green: 0.58, blue: 1.0, alpha: 1)

  /// The same accent for SwiftUI, defined once so the two can never drift to
  /// slightly different blues.
  static var accent: Color {
    Color(nsColor: accentColor)
  }
}

/// The preferences captured when Direct Dictation starts. A session keeps
/// this value until its end and paste sounds have played.
struct TalkifyDictationSessionSettings: Equatable {
  let sounds: TalkifyDictationSoundSettings
  let insertionDestination: TalkifyInsertionDestination
  /// The translation this session performs, or nil when it inserts the words
  /// as spoken. Captured with everything else: changing the target
  /// mid-session must not redirect the session already under way (ADR-0004).
  let translation: TalkifyTranslationPair?
  let historyEnabled: Bool
  let historyFolder: URL
  /// Captured with everything else: a session that started while ducking was
  /// on has to restore the volume even if the toggle flips mid-session.
  let ducksOtherAudio: Bool
  /// The shaping prompt this session applies, or nil while shaping is off
  /// or the stored id names nothing in the user's prompt list.
  let shapingPrompt: TalkifyShapingPrompt?
  /// The whole prompt library while shaping is on, empty while it is off, so
  /// the arrow keys can cycle the session's pick without reading a library
  /// that may change mid-session.
  let shapingLibrary: [TalkifyShapingPrompt]
  let voiceVisual: TalkifyHUDVoiceVisualStyle
  let waveformStyle: TalkifyHUDWaveformStyle
  let revealStyle: TalkifyHUDRevealStyle
  let longDraftStyle: TalkifyHUDLongDraftStyle
  let glowPalette: TalkifyHUDGlowPalette
  let glowCenter: TalkifyHUDGlowCenterStyle
  let flyingGhostShowsDraft: Bool
  let hudMetrics: TalkifyHUDMetrics

  /// The colour a Drop Transcription wears — on the HUD's target and card, and
  /// on the status ghost while a file job fills it. Edge Glow and Edge Glow +
  /// Draft lend the palette's own hue; every other visual keeps Talkify blue.
  /// One definition, so the shape and the menu bar can never drift apart
  /// (CONTEXT.md).
  var dropAccent: NSColor {
    voiceVisual.usesEdgeGlow ? glowPalette.statusAccent : TalkifyTheme.accentColor
  }

  @MainActor
  init(settings: TalkifySettings, translation: TalkifyTranslationPair? = nil) {
    self.translation = translation
    sounds = TalkifyDictationSoundSettings(
      set: settings.soundSet,
      isEnabled: settings.dictationSoundsEnabled,
      volume: settings.dictationSoundVolume
    )
    insertionDestination = settings.insertionDestination
    historyEnabled = settings.dictationHistoryEnabled
    historyFolder = settings.resolvedHistoryFolder
    ducksOtherAudio = settings.duckOtherAudioWhileDictating
    shapingPrompt = settings.promptShapingEnabled
      ? settings.shapingPrompts.prompt(for: settings.promptShapingPromptID)
      : nil
    shapingLibrary = settings.promptShapingEnabled ? settings.shapingPrompts : []
    voiceVisual = settings.voiceVisual
    waveformStyle = settings.waveformStyle
    revealStyle = settings.revealStyle
    longDraftStyle = settings.longDraftStyle
    glowPalette = settings.glowPalette
    glowCenter = settings.glowCenter
    flyingGhostShowsDraft = settings.flyingGhostShowsDraft
    hudMetrics = TalkifyHUDMetrics(scale: CGFloat(settings.hudScale))
  }
}

extension TalkifySettings {
  var sessionSettings: TalkifyDictationSessionSettings {
    TalkifyDictationSessionSettings(settings: self)
  }
}
