// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Ported from Talkify (https://github.com/tornikegomareli/Talkify),
// Copyright (c) 2026 Tornike Gomareli, MIT-licensed. Types are prefixed
// with "Talkify" and adapted to Sadoyo's lifecycle; see
// docs/talkify-attribution.md for the license text and the adaptations.
import Charts
import SwiftUI

/// The live waveform strip: levels reduced on the audio side (vDSP in
/// TalkifyMicrophoneInput) drive whichever style is selected. Newest level on the
/// right. Replaces the draft text while listening.
@available(macOS 26.0, *)
struct TalkifyHUDWaveformView: View {
  static let barCount = 56

  let settings: TalkifyDictationSessionSettings
  let content: TalkifyDictationHUDContent

  @State private var start = Date()

  /// Chart Line carries its own treatment (layered glow and gradient) — the
  /// sheen shader and the bar styles' side margins would only muddy it.
  private var carriesOwnTreatment: Bool {
    settings.waveformStyle == .chartLine
  }

  var body: some View {
    Group {
      if carriesOwnTreatment {
        styledWave
      } else {
        TimelineView(.animation) { context in
          styledWave
            // WWDC26-style finish over the drawn pixels:
            // chromatic edge fringing, a metallic specular sweep,
            // and soft bloom (WaveformSheen.metal).
            .layerEffect(
              ShaderLibrary.waveformSheen(
                .float2(waveSize),
                .float(Float(context.date.timeIntervalSince(start))),
                .float(Float(content.audioLevel))
              ),
              maxSampleOffset: CGSize(width: 8, height: 8)
            )
        }
      }
    }
    .onGeometryChange(for: CGSize.self, of: \.size) { waveSize = $0 }
    .animation(.linear(duration: 0.05), value: content.levelHistory)
    // Full-width styles run edge to edge; the bar styles keep margins.
    .padding(.horizontal, carriesOwnTreatment ? 0 : 28)
    .padding(.vertical, 6)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }

  @State private var waveSize = CGSize(width: 1, height: 1)

  @ViewBuilder
  private var styledWave: some View {
    Group {
      switch settings.waveformStyle {
      case .article:
        TalkifyAudioWaveShape(samples: content.levelHistory, spacing: 2, rounded: false, perceptual: false)
          .fill(silver)
      case .silver:
        TalkifyAudioWaveShape(samples: content.levelHistory, spacing: 3, rounded: true, perceptual: true)
          .fill(silver)
      case .capsules:
        capsules
      case .chartLine:
        TalkifyChartLineWaveView(content: content)
      case .chartArea:
        areaChart
      case .dots:
        TalkifyDotWaveShape(samples: content.levelHistory, dotRadius: 1.6)
          .fill(silver)
      case .curve:
        TalkifyCurveWaveShape(samples: content.levelHistory)
          .fill(silver)
      case .filled:
        TalkifyFilledWaveShape(samples: content.levelHistory)
          .fill(silver)
      }
    }
  }

  /// One color language for every style: the edge glow's white/silver —
  /// a hot white body cooling at the extremes, faint blue-violet fringe.
  /// Amber when the microphone dies (CONTEXT.md).
  private var silver: AnyShapeStyle {
    content.isAudioAlive
      ? AnyShapeStyle(LinearGradient(
        colors: [
          Color(red: 0.62, green: 0.72, blue: 1.0).opacity(0.75),
          .white,
          Color(red: 0.62, green: 0.72, blue: 1.0).opacity(0.75),
        ],
        startPoint: .top,
        endPoint: .bottom
      ))
      : AnyShapeStyle(Color.orange.opacity(0.55))
  }

  /// AudioWaveform's capsule mode: dampened heights, width-derived bars.
  private var capsules: some View {
    GeometryReader { proxy in
      let values = content.levelHistory
      let step = proxy.size.width / CGFloat(values.count)
      let barWidth = max(step * 0.55, 1)
      HStack(alignment: .center, spacing: step - barWidth) {
        ForEach(Array(values.enumerated()), id: \.offset) { _, value in
          Capsule()
            .fill(silver)
            .frame(
              width: barWidth,
              height: max(barWidth, CGFloat(value) * 0.75 * proxy.size.height)
            )
            .frame(maxHeight: .infinity, alignment: .center)
        }
      }
    }
  }

  /// AudioWaveform's area mode, straight from Swift Charts.
  private var areaChart: some View {
    Chart(Array(content.levelHistory.enumerated()), id: \.offset) { index, value in
      AreaMark(x: .value("t", index), y: .value("level", value))
        .interpolationMethod(.catmullRom)
        .foregroundStyle(silver)
    }
    .chartXAxis(.hidden)
    .chartYAxis(.hidden)
    .chartYScale(domain: 0...1)
  }
}
