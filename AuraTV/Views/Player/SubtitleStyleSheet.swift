import SwiftUI

// MARK: - Native Compact Subtitle Style Popover (A2-3 Flat Rows + A3-3b .regularMaterial + A8 Zero-Overlap Placement)

struct SubtitleStyleSheet: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Binding var style: SubtitleStyle
    var currentOffsetText: String = "+0.00 s"
    var isASSTrackActive: Bool = false
    var onOpenSync: (() -> Void)? = nil
    let onDismiss: () -> Void

    private enum StyleFocusTarget: Hashable {
        case size
        case color
        case font
        case background
        case textOpacity
        case edgeStyle
        case weight
        case position
        case adjustTiming
        case done
    }

    @FocusState private var focusedRow: StyleFocusTarget?

    var body: some View {
        let containerShape = RoundedRectangle(cornerRadius: 22, style: .continuous)

        VStack(alignment: .trailing) {
            Spacer()

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Text("Subtitles & Captions")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    Spacer()

                    Text("Aa")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.72))
                }
                .padding(.horizontal, 12)
                .padding(.top, 2)

                Divider()
                    .background(Color.white.opacity(0.14))

                if isASSTrackActive {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.78))
                        Text("Original ASS/SSA formatting is preserved for this track.")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.white.opacity(0.74))
                            .lineLimit(2)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("subtitle-style-ass-notice")
                }

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("SUBTITLE STYLE")
                            .font(.system(size: 16, weight: .semibold))
                            .tracking(1.0)
                            .foregroundStyle(.white.opacity(0.64))
                            .padding(.horizontal, 14)
                            .padding(.bottom, 2)

                        styleRow(
                            icon: "textformat.size",
                            title: "Size",
                            value: style.sizeDisplayLabel,
                            target: .size,
                            id: "subtitle-style-size"
                        ) {
                            style.fontSize = nextValue(after: style.fontSize, in: SubtitleStyle.sizeOptions)
                        }

                        styleRow(
                            icon: "paintpalette",
                            title: "Color",
                            value: style.textColor,
                            swatchColor: style.baseColor,
                            target: .color,
                            id: "subtitle-style-color"
                        ) {
                            style.textColor = nextValue(after: style.textColor, in: SubtitleStyle.allColorNames)
                        }

                        styleRow(
                            icon: "textformat",
                            title: "Font",
                            value: style.fontDisplayName,
                            target: .font,
                            id: "subtitle-style-font"
                        ) {
                            style.fontName = nextValue(after: style.fontName, in: SubtitleProcessor.availableFonts)
                        }

                        styleRow(
                            icon: "captions.bubble",
                            title: "Background",
                            value: style.backgroundDisplayLabel,
                            target: .background,
                            id: "subtitle-style-background"
                        ) {
                            style.backgroundOpacity = nextValue(after: style.backgroundOpacity, in: SubtitleStyle.backgroundOpacityOptions)
                        }

                        styleRow(
                            icon: "circle.lefthalf.filled",
                            title: "Text Opacity",
                            value: "\(Int((style.textOpacity * 100).rounded()))%",
                            target: .textOpacity,
                            id: "subtitle-style-opacity"
                        ) {
                            let currentIdx = SubtitleStyle.textOpacityOptions.enumerated().min(by: {
                                abs($0.element - style.textOpacity) < abs($1.element - style.textOpacity)
                            })?.offset ?? 3
                            style.textOpacity = SubtitleStyle.textOpacityOptions[(currentIdx + 1) % SubtitleStyle.textOpacityOptions.count]
                        }

                        styleRow(
                            icon: "square.on.square",
                            title: "Edge Style",
                            value: style.edgeStyle.rawValue,
                            target: .edgeStyle,
                            id: "subtitle-style-edge"
                        ) {
                            style.edgeStyle = nextValue(after: style.edgeStyle, in: SubtitleEdgeStyle.allCases)
                        }

                        styleRow(
                            icon: "bold",
                            title: "Weight",
                            value: style.fontWeight,
                            target: .weight,
                            id: "subtitle-style-weight"
                        ) {
                            style.fontWeight = nextValue(after: style.fontWeight, in: SubtitleStyle.weightOptions)
                        }

                        styleRow(
                            icon: "arrow.up.and.down",
                            title: "Position",
                            value: "\(Int(style.bottomOffset)) pt",
                            target: .position,
                            id: "subtitle-style-position"
                        ) {
                            style.bottomOffset = nextValue(after: style.bottomOffset, in: SubtitleStyle.bottomOffsetOptions)
                        }

                        if let onOpenSync {
                            Divider()
                                .background(Color.white.opacity(0.14))
                                .padding(.vertical, 6)

                            Text("SUBTITLE SYNC")
                                .font(.system(size: 16, weight: .semibold))
                                .tracking(1.0)
                                .foregroundStyle(.white.opacity(0.64))
                                .padding(.horizontal, 14)
                                .padding(.bottom, 2)

                            styleRow(
                                icon: "clock",
                                title: "Adjust Timing",
                                value: currentOffsetText,
                                target: .adjustTiming,
                                id: "subtitle-style-adjust-timing",
                                action: onOpenSync
                            )
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxHeight: 460)

                Divider()
                    .background(Color.white.opacity(0.14))

                let doneFocused = focusedRow == .done
                let doneShape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                Button(action: onDismiss) {
                    Text("Done")
                        .font(.system(size: 20, weight: doneFocused ? .semibold : .medium))
                        .foregroundStyle(doneFocused ? AuraColorSystem.focusedDarkInk : .white)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .center)
                        .background(doneFocused ? Color.white : Color.clear, in: doneShape)
                        .contentShape(.hoverEffect, doneShape)
                        .hoverEffect(.highlight)
                }
                .buttonStyle(.borderless)
                .buttonBorderShape(.roundedRectangle(radius: 12))
                .focused($focusedRow, equals: .done)
                .accessibilityIdentifier("subtitle-style-done")
            }
            .padding(18)
            .frame(width: 530)
            .background {
                if reduceTransparency {
                    containerShape.fill(AuraColorSystem.reducedTransparencySurface)
                } else {
                    ZStack {
                        containerShape
                            .fill(.regularMaterial)
                            .environment(\.colorScheme, .dark)
                        containerShape.fill(Color.black.opacity(0.32))
                    }
                }
            }
            .overlay(containerShape.strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.55), radius: 28, y: 12)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("subtitle-style-popover")
            .padding(.trailing, 80)
            .padding(.bottom, 224)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        .defaultFocus($focusedRow, .size)
        .onAppear {
            focusedRow = .size
            DispatchQueue.main.async {
                if focusedRow == nil {
                    focusedRow = .size
                }
            }
        }
        .onExitCommand {
            onDismiss()
        }
    }

    private func styleRow(
        icon: String,
        title: String,
        value: String,
        swatchColor: Color? = nil,
        target: StyleFocusTarget,
        id: String,
        action: @escaping () -> Void
    ) -> some View {
        let isFocused = focusedRow == target
        let rowShape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let primaryInk: Color = isFocused ? AuraColorSystem.focusedDarkInk : .white
        let secondaryInk: Color = isFocused ? AuraColorSystem.focusedDarkInk.opacity(0.78) : Color.white.opacity(0.68)

        return Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(primaryInk)
                    .frame(width: 24)

                Text(title)
                    .font(.system(size: 20, weight: isFocused ? .semibold : .medium))
                    .foregroundStyle(primaryInk)
                    .lineLimit(1)

                Spacer(minLength: 10)

                HStack(spacing: 8) {
                    if let swatchColor {
                        Circle()
                            .fill(swatchColor)
                            .frame(width: 18, height: 18)
                            .overlay(
                                Circle().stroke(
                                    isFocused ? Color.black.opacity(0.35) : Color.white.opacity(0.35),
                                    lineWidth: 1
                                )
                            )
                    }

                    Text(value)
                        .font(.system(size: 19, weight: .medium).monospacedDigit())
                        .foregroundStyle(secondaryInk)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(secondaryInk)
                }
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
            .background(isFocused ? Color.white : Color.clear, in: rowShape)
            .contentShape(.hoverEffect, rowShape)
            .hoverEffect(.highlight)
        }
        .buttonStyle(.borderless)
        .buttonBorderShape(.roundedRectangle(radius: 12))
        .focused($focusedRow, equals: target)
        .accessibilityIdentifier(id)
        .accessibilityValue(value)
    }

    private func nextValue<T: Equatable>(after current: T, in list: [T]) -> T {
        guard let idx = list.firstIndex(of: current) else { return list.first ?? current }
        return list[(idx + 1) % list.count]
    }
}
