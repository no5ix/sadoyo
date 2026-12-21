// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// The dependency setup window shown while ffmpeg or yt-dlp are missing,
/// ported from the standalone MediaDownloader app's DependencySetupView:
/// copy the install prompt, run it, verify.
struct MediaDownloaderSetupView: View {
    private let actionButtonWidth: CGFloat = 126
    private let actionButtonHeight: CGFloat = 24

    let status: MediaDownloaderDependencyStatus
    let onCopyPrompt: () -> Void
    let onCheckAgain: () -> Void

    @ObservedObject private var l10n = L10n.shared

    private var text: MediaDownloaderFeatureStrings {
        FeatureStrings.mediaDownloader(l10n.language)
    }

    var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(text.setupTitle)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.primary)

                    Text(text.setupIntro)
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 0) {
                    MediaDownloaderSetupStepRow(number: 1, isLast: false) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(text.setupStep1)
                                .font(.system(size: 16, weight: .regular))

                            Button(action: onCopyPrompt) {
                                Label(text.setupCopy, systemImage: "doc.on.doc")
                                    .font(.system(size: 14, weight: .regular))
                                    .frame(width: actionButtonWidth, height: actionButtonHeight)
                            }
                            .buttonStyle(.bordered)
                        }
                    }

                    MediaDownloaderSetupStepRow(number: 2, isLast: false) {
                        Text(text.setupStep2)
                            .font(.system(size: 16, weight: .regular))
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    MediaDownloaderSetupStepRow(number: 3, isLast: true) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(text.setupStep3)
                                .font(.system(size: 16, weight: .regular))

                            Button(action: onCheckAgain) {
                                Text(status.isSatisfied ? text.setupOpenApp : text.setupCheckAgain)
                                    .font(.system(size: 14, weight: .regular))
                                    .frame(width: actionButtonWidth, height: actionButtonHeight)
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                }
            }
            .padding(26)
            .frame(width: 420)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(.white.opacity(0.16), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.24), radius: 28, x: 0, y: 18)
        }
        .frame(width: 520, height: 360)
    }
}

private struct MediaDownloaderSetupStepRow<Content: View>: View {
    let number: Int
    let isLast: Bool
    @ViewBuilder let content: Content

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 0) {
                Text("\(number)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.92))
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(.white.opacity(0.16)))

                if !isLast {
                    Rectangle()
                        .fill(.white.opacity(0.18))
                        .frame(width: 1)
                        .frame(maxHeight: .infinity)
                        .padding(.vertical, 4)
                }
            }
            .frame(width: 22)

            content
                .foregroundStyle(.primary)
                .padding(.top, 1)
                .padding(.bottom, isLast ? 0 : 16)

            Spacer(minLength: 0)
        }
    }
}
