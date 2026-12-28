// Components.swift
// Shared UI primitives: sliders, toggles, collapsible section header,
// and the controller-style play button.

import SwiftUI

// MARK: - Labeled slider

struct LabeledSlider: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let decimals: Int
    var color: Color = .accentColor

    @State private var isScrubbing = false
    @State private var scrubBaseValue: Double = 0

    private var totalSteps: Double { (range.upperBound - range.lowerBound) / step }
    private var bigStep: Double { totalSteps > 50 ? step * 10 : step * 5 }
    private var showBigSteppers: Bool { totalSteps > 10 }

    private func nudge(by delta: Double) {
        let raw = value + delta
        let snapped = range.lowerBound + round((raw - range.lowerBound) / step) * step
        value = min(range.upperBound, max(range.lowerBound, snapped))
    }

    private func scrubTo(translation: CGFloat) {
        let rangeLength = range.upperBound - range.lowerBound
        let sensitivity = rangeLength / 200.0
        let raw = scrubBaseValue + Double(translation) * sensitivity
        let snapped = range.lowerBound + round((raw - range.lowerBound) / step) * step
        value = min(range.upperBound, max(range.lowerBound, snapped))
    }

    private var formattedValue: String {
        decimals == 0 ? "\(Int(value))" : String(format: "%.\(decimals)f", value)
    }

    private var spokenLabel: String { label.replacingOccurrences(of: "(pt)", with: "in points") }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 10) {
                Text(label)
                    .font(.system(size: 18))
                    .foregroundColor(.secondary)
                    .frame(width: 160, alignment: .leading)
                    .accessibilityHidden(true)   // The slider says it.
                Slider(value: $value, in: range, step: step)
                    .tint(color)
                    // A plain slider moves a tenth of its range per VoiceOver swipe.
                    .accessibilityElement()
                    .accessibilityLabel(spokenLabel)
                    .accessibilityValue(formattedValue)
                    .accessibilityAdjustableAction { direction in
                        nudge(by: direction == .increment ? step : -step)
                    }
            }

            HStack(spacing: 4) {
                Spacer()
                if showBigSteppers {
                    NudgeButton("--", spoken: "Decrease \(spokenLabel) a lot", color: color) { nudge(by: -bigStep) }
                }
                NudgeButton("-", spoken: "Decrease \(spokenLabel)", color: color) { nudge(by: -step) }
                Text(formattedValue)
                    .font(.system(size: 18, weight: .medium))
                    .monospacedDigit()
                    .foregroundColor(isScrubbing ? .primary : color)
                    .frame(minWidth: 38, alignment: .center)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 5)
                            .fill(isScrubbing ? color.opacity(0.18) : Color.clear)
                            .overlay(
                                RoundedRectangle(cornerRadius: 5)
                                    .stroke(isScrubbing ? color.opacity(0.5) : color.opacity(0.25),
                                            lineWidth: 1)
                            )
                    )
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 4)
                            .onChanged { drag in
                                if !isScrubbing {
                                    isScrubbing = true
                                    scrubBaseValue = value
                                }
                                scrubTo(translation: drag.translation.width)
                            }
                            .onEnded { _ in
                                isScrubbing = false
                            }
                    )
                    .accessibilityHidden(true)   // The slider says and changes it.
                NudgeButton("+", spoken: "Increase \(spokenLabel)", color: color) { nudge(by: step) }
                if showBigSteppers {
                    NudgeButton("++", spoken: "Increase \(spokenLabel) a lot", color: color) { nudge(by: bigStep) }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
    }
}

private struct NudgeButton: View {
    let label: String
    let spoken: String
    let color: Color
    let action: () -> Void

    init(_ label: String, spoken: String, color: Color, action: @escaping () -> Void) {
        self.label = label
        self.spoken = spoken
        self.color = color
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(color)
                .frame(width: 30, height: 24)
                .background(color.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spoken)
    }
}

// MARK: - Labeled toggle

struct LabeledToggle: View {
    let label: String
    @Binding var value: Bool
    var color: Color = .accentColor

    var body: some View {
        Toggle(label, isOn: $value)
            .font(.system(size: 18))
            .foregroundColor(.secondary)
            .tint(color)
            .padding(.horizontal, 16)
            .padding(.vertical, 5)
    }
}

// MARK: - Collapsible section

struct CollapsibleSection<Content: View>: View {
    let title: String
    let icon: String
    let accentColor: Color
    @State private var expanded: Bool
    @ViewBuilder let content: () -> Content

    init(title: String, icon: String, accentColor: Color,
         startExpanded: Bool = false,
         @ViewBuilder content: @escaping () -> Content) {
        self.title       = title
        self.icon        = icon
        self.accentColor = accentColor
        self._expanded   = State(initialValue: startExpanded)
        self.content     = content
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header button
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
            } label: {
                HStack {
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(accentColor)
                        .frame(width: 22)
                    Text(title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.primary)
                    Spacer()
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityValue(expanded ? "Open" : "Closed")
            .accessibilityAddTraits(.isHeader)

            // Expandable content
            if expanded {
                VStack(spacing: 0) { content() }
                    .background(Color.clear)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(accentColor.opacity(0.3), lineWidth: 1)
        )
    }
}

// MARK: - Controller-style play button

struct ControllerButton: View {
    let isPlaying: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            ZStack {
                RoundedRectangle(cornerRadius: 14)
                    .fill(Color.white.opacity(0.18))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(Color.white.opacity(0.45), lineWidth: 1.5)
                    )
                    .frame(width: 44, height: 44)
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.black.opacity(0.3))
                    .frame(width: 34, height: 34)
                Image(systemName: isPlaying ? "stop.fill" : "play.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(
                        isPlaying ? Color(red: 1, green: 0.4, blue: 0.4) : .white
                    )
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isPlaying ? "Stop" : "Play jump")
    }
}

// MARK: - Previews

#Preview("Slider") {
    VStack {
        LabeledSlider(label: "Height (pt)", value: .constant(120),
                      range: 10...500, step: 1, decimals: 0,
                      color: SectionTheme.height)
        LabeledSlider(label: "Ascent frames", value: .constant(11),
                      range: 4...30, step: 1, decimals: 0,
                      color: SectionTheme.timing)
        LabeledSlider(label: "Squat compress", value: .constant(0.7),
                      range: 0.5...1.0, step: 0.05, decimals: 2,
                      color: SectionTheme.squash)
    }
    .padding()
}

#Preview("Toggle") {
    LabeledToggle(label: "Coyote time", value: .constant(true),
                  color: SectionTheme.feel)
        .padding()
}

#Preview("Collapsible section") {
    CollapsibleSection(title: "Timing", icon: "timer",
                       accentColor: SectionTheme.timing,
                       startExpanded: true) {
        LabeledSlider(label: "Squat frames", value: .constant(3),
                      range: 0...10, step: 1, decimals: 0,
                      color: SectionTheme.timing)
        LabeledSlider(label: "Ascent frames", value: .constant(11),
                      range: 4...30, step: 1, decimals: 0,
                      color: SectionTheme.timing)
    }
    .padding()
}

#Preview("Controller button") {
    HStack(spacing: 20) {
        ControllerButton(isPlaying: false, onTap: {})
        ControllerButton(isPlaying: true, onTap: {})
    }
    .padding()
    .background(Color.skyBottom)
}
