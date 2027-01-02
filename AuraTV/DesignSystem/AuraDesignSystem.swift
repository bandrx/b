import SwiftUI
import UIKit
import TVUIKit
import Observation

// MARK: - Global Monochrome Color System

/// Canonical monochrome color tokens for AuraTV on tvOS 27.2.
///
/// Legacy `AppPalette` and `Color.aura*` tokens in `Color+Theme.swift` remain intact during Phase 04
/// so existing screens compile unchanged prior to Phases 05-08 migration.
enum AuraColorSystem {
    /// Primary 10-foot cinema canvas (`#000000`).
    static let canvas = Color.black

    /// Unified Midnight Dark Charcoal canvas (`#0C0E12`, RGB 12/14/18) across Home, SideBar, Search, Series, Movies, Collections, Settings, and Detail.
    static let charcoalCanvas = Color(red: 12.0 / 255.0, green: 14.0 / 255.0, blue: 18.0 / 255.0)

    /// UIKit midnight dark charcoal color (`#0C0E12`) for `UIWindow`, `UICollectionView`, `UINavigationController`, and `UIView` backdrops.
    static let charcoalCanvasUIColor = UIColor(red: 12.0 / 255.0, green: 14.0 / 255.0, blue: 18.0 / 255.0, alpha: 1.0)

    /// Elevated midnight charcoal panel container surface (`#12141A`, RGB 18/20/26) for Settings right pane & modal containers.
    static let charcoalCanvasElevated = Color(red: 18.0 / 255.0, green: 20.0 / 255.0, blue: 26.0 / 255.0)

    /// Unfocused grouped row, summary card, and placeholder surface (`#1B1E26`, RGB 27/30/38).
    static let charcoalCardSurface = Color(red: 27.0 / 255.0, green: 30.0 / 255.0, blue: 38.0 / 255.0)

    /// Selected-unfocused sidebar pill and dark badge surface (`#262A34`, RGB 38/42/52).
    static let charcoalControlPill = Color(red: 38.0 / 255.0, green: 42.0 / 255.0, blue: 52.0 / 255.0)

    /// Compact light-gray keyboard action pill (`123`, `SPACE`) with dark ink.
    static let charcoalKeyPill = Color(red: 160.0 / 255.0, green: 160.0 / 255.0, blue: 166.0 / 255.0)

    /// Thin hairline separator on charcoal surfaces (`white @ 8%`).
    static let charcoalDivider = Color.white.opacity(0.08)

    /// Midnight dark charcoal sidebar panel base (`#0C0E12`, RGB 12/14/18).
    static let sidebarBase = Color(red: 12.0 / 255.0, green: 14.0 / 255.0, blue: 18.0 / 255.0)

    /// Crisp dark ink used on pure-white focused rows, capsules, keys, and pills (`#111318`).
    static let focusedDarkInk = Color(red: 17.0 / 255.0, green: 19.0 / 255.0, blue: 24.0 / 255.0)

    /// Elevated neutral charcoal container surface (`#141416`, zero chromatic tint).
    static let elevatedSurface = Color(red: 20.0 / 255.0, green: 20.0 / 255.0, blue: 22.0 / 255.0)

    /// Standard card backing surface (`#1A1A1D`).
    static let cardSurface = Color(red: 26.0 / 255.0, green: 26.0 / 255.0, blue: 29.0 / 255.0)

    /// Sheet and menu backing surface (`#1C1C1F`).
    static let popoverSurface = Color(red: 28.0 / 255.0, green: 28.0 / 255.0, blue: 31.0 / 255.0)

    /// Minimal playback chrome surface (`#0E0E10`).
    static let playerSurface = Color(red: 14.0 / 255.0, green: 14.0 / 255.0, blue: 16.0 / 255.0)

    /// Subtle hairline border for dark glass containers and cards.
    static let hairlineStroke = Color.white.opacity(0.18)

    /// Hairline stroke for technical metadata badges (`5.1`, `CC`, `SDH`, `AR`).
    static let badgeStroke = Color.white.opacity(0.56)

    /// High-contrast platinum monochrome accent backed by `Assets.xcassets/AccentColor.colorset`.
    static let monochromeAccent = Color.accentColor

    /// Adaptive primary label color that flips automatically inside native focused/prominent glass controls.
    static let adaptivePrimaryInk = Color.primary

    /// Adaptive secondary label color inside native controls and headers.
    static let adaptiveSecondaryInk = Color.secondary

    /// Fixed muted secondary text for dark canvas metadata captions.
    static let metadataGray = Color(white: 0.64)

    /// High-contrast surface fill used only when `accessibilityReduceTransparency` is enabled.
    static let reducedTransparencySurface = Color(white: 0.14)
}

/// Reusable cinematic gradient scrims for keeping left-aligned white typography legible over artwork.
enum AuraCinematicScrim {
    /// Left-to-right readability gradient over full-bleed detail backdrops.
    static var detailLeftScrim: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: Color.black.opacity(0.92), location: 0.0),
                .init(color: Color.black.opacity(0.76), location: 0.34),
                .init(color: Color.black.opacity(0.28), location: 0.62),
                .init(color: .clear, location: 1.0)
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    /// Top-to-bottom readability scrim for bottom card wordmarks and progress bars.
    static var bottomCardScrim: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0.32),
                .init(color: Color.black.opacity(0.62), location: 0.72),
                .init(color: Color.black.opacity(0.88), location: 1.0)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

// MARK: - Semantic Typography System

/// Global semantic typography tokens for tvOS 27.2.
///
/// Artwork wordmarks (`TitleLogoView`), technical logos (`DolbyVisionBadgeView`), and user-configurable
/// ASS/SRT Arabic subtitle fonts (`SubtitleStyleSheet`) intentionally preserve independent typography.
enum AuraTypography {
    /// Allowed Dynamic Type clamp applied once at the app root while legacy fixed-width shelves still use
    /// fixed container frames prior to Phase 07-08 responsive shelf migration.
    static let legacyRootDynamicTypeRange: ClosedRange<DynamicTypeSize> = .small ... .large

    /// Section title (`Continue Watching`, `Trending`, `Cast`).
    static let sectionTitle = Font.title3.weight(.bold)

    /// Primary card and row title.
    static let cardTitle = Font.callout.weight(.semibold)

    /// Secondary card caption (year, rating, genre, remaining time).
    static let cardSubtitle = Font.caption.weight(.medium)

    /// Hero fallback title when no ClearLogo artwork exists.
    static let heroFallbackTitle = Font.largeTitle.weight(.bold)

    /// Detail metadata line (`2012 · PG-13 · 2h 23m · Action, Adventure`).
    static let detailMetadata = Font.callout.weight(.medium)

    /// Detail plot synopsis (left-aligned, compact multi-line block).
    static let synopsis = Font.callout

    /// Native capsule and pill control label inside action bars (`25pt` compact tvOS scale).
    static let actionLabel = Font.caption.weight(.semibold)

    /// Tabular numeric readout for ratings, remaining time, and frame diagnostics.
    static let tabularMetric = Font.caption.weight(.semibold).monospacedDigit()

    /// Compact technical badge label (`4K`, `5.1`, `CC`, `SDH`, `AR`).
    static let badge = Font.caption2.weight(.bold)
}

// MARK: - Spacing, Layout & Control Geometry Tokens

/// Canonical layout metrics anchored to Apple tvOS 27.2 10-foot viewing ergonomics and reference proportions.
enum AuraDesignMetrics {
    /// Horizontal outer safe-area margin shared across shelves and headers.
    static let screenHorizontalInset: CGFloat = 80

    /// Vertical separation between shelves on Home and Detail screens.
    static let sectionVerticalSpacing: CGFloat = 44

    /// Gap between a shelf header and its horizontally scrolling cards.
    static let shelfHeaderSpacing: CGFloat = 14

    /// Horizontal gap between adjacent shelf cards.
    static let shelfCardSpacing: CGFloat = 32

    /// Verified intrinsic unfocused height of compact native `.glass` circle controls at `.controlSize(.small)` (HIG 56pt min).
    static let detailActionIntrinsicHeight: CGFloat = 56

    /// Verified focus-lifted height of compact native `.glass` circle controls on tvOS 27.2.
    static let detailActionFocusedHeight: CGFloat = 64

    /// Vertical headroom reserved around grouped action bars so `52 -> 60pt` native focus lift never clips.
    static let detailActionFocusClearancePadding: CGFloat = 10

    /// Gap between adjacent buttons inside a `GlassEffectContainer` detail action bar.
    static let detailActionSpacing: CGFloat = 16

    /// Inline progress indicator dimensions inside the primary resume capsule (`1h 43m`).
    static let detailProgressTrackWidth: CGFloat = 44
    static let detailProgressTrackHeight: CGFloat = 5

    /// Logo artwork bounds on Hero & Detail screens.
    static let heroLogoMaxWidth: CGFloat = 500
    static let heroLogoMaxHeight: CGFloat = 120

    /// Standard 2:3 portrait poster card geometry (6 across 1920pt: 80*2 + 5*40 + 6*260 = 1920pt).
    static let posterCardSize = CGSize(width: 260, height: 390)

    /// Standard 16:9 Home Continue Watching and shelf card geometry (~5 cards across 1920pt).
    static let homeShelfCardSize = CGSize(width: 336, height: 189)

    /// Horizontal gap between adjacent Home shelf cards so ~5 cards fit across 1920pt.
    static let homeShelfCardSpacing: CGFloat = 28

    /// Standard 16:9 landscape card geometry.
    static let landscapeCardSize = CGSize(width: 400, height: 225)

    /// Shared Detail screen episode & recommendation 16:9 card geometry (5 cards visible across 1920pt).
    static let detailShelfCardSize = CGSize(width: 336, height: 189)
    static let detailShelfCardSpacing: CGFloat = 28

    /// Shared Detail screen vertical top content offset & section rhythm aligning Movie and Series heroes.
    static let detailHeroTopInset: CGFloat = 112
    static let detailSectionSpacing: CGFloat = 28
    /// Approved A4-2-52 icon-only Play label minimum width (renders compact ~112×52pt unfocused capsule).
    static let detailPlayIconCapsuleMinWidth: CGFloat = 52
    /// Approved A1-6 nominal label geometry for minimal `.plain` circular controls (prepared for Stage D HUD).
    static let minimalCircleLabelSize: CGFloat = 32
    /// Approved A5-3 nominal inter-capsule spacing token (~22pt).
    static let detailSeasonSpacing: CGFloat = 22
    /// Text-to-text spacing between bare `.plain` capsule season tabs accounting for tvOS 27.2's
    /// outward `.plain` focus capsule projection so adjacent focus frames never overlap.
    static let detailSeasonTextSpacing: CGFloat = 62
    static let detailCastAvatarSize: CGFloat = 240

    /// Continue Watching uses 16:9 landscape geometry matching Home TV Shows & Movies rows (`336x189`).
    static let continueWatchingCardSize = homeShelfCardSize

    /// Shared 4-column 16:9 catalog grid layout constants (Movies, Series, Collections: 80*2 + 4*410 + 3*40 = 1920pt).
    static let catalogGridColumns: Int = 4
    static let catalogGridSpacing: CGFloat = 40
    static let catalogRowVerticalSpacing: CGFloat = 52
    static let catalogGridFixedCardSize = CGSize(width: 410, height: 231)
    /// Shared 5-column 1:1 square catalog grid layout constants (Movies, Series, Collections: 80*2 + 4*40 + 5*320 = 1920pt).
    static let catalogSquareColumns: Int = 5
    static let catalogSquareSpacing: CGFloat = 40
    static let catalogSquareRowVerticalSpacing: CGFloat = 44
    static let catalogSquareCardSize = CGSize(width: 320, height: 320)
    /// Shared 6-column 2:3 vertical portrait catalog grid layout constants (Movies, Series, Collections).
    static let catalogPosterColumns: Int = 6
    static let catalogPosterSpacing: CGFloat = 36
    static let catalogPosterRowVerticalSpacing: CGFloat = 44
    static let catalogPosterCornerRadius: CGFloat = 16
    static let catalogHeroHeaderHeight: CGFloat = 780
    static let catalogGridTopOffset: CGFloat = 532

    /// Computes exact 1:1 pixel-aligned square card size for a fixed column count (320x320 at 1920pt for 5 columns).
    static func catalogSquareGridCardSize(
        forAvailableWidth availableWidth: CGFloat,
        spacing: CGFloat = catalogSquareSpacing,
        columns: Int = catalogSquareColumns
    ) -> CGSize {
        let safeColumns = max(columns, 1)
        let totalSpacing = spacing * CGFloat(max(safeColumns - 1, 0))
        let rawSide = max(200, floor((availableWidth - totalSpacing) / CGFloat(safeColumns)))
        let snappedSide = max(200, floor(rawSide / 2.0) * 2.0)
        return CGSize(width: snappedSide, height: snappedSide)
    }

    /// Computes exact 2:3 pixel-aligned vertical poster card size for a fixed column count (260x390 at 1920pt).
    static func catalogPosterGridCardSize(
        forAvailableWidth availableWidth: CGFloat,
        spacing: CGFloat = catalogPosterSpacing,
        columns: Int = catalogPosterColumns
    ) -> CGSize {
        let safeColumns = max(columns, 1)
        let totalSpacing = spacing * CGFloat(max(safeColumns - 1, 0))
        let rawWidth = max(180, floor((availableWidth - totalSpacing) / CGFloat(safeColumns)))
        let snappedWidth = (safeColumns == 6 && rawWidth >= 260) ? 260 : max(180, floor(rawWidth / 2.0) * 2.0)
        let exactHeight = snappedWidth * 3.0 / 2.0
        return CGSize(width: snappedWidth, height: exactHeight)
    }

    /// Computes exact 16:9 pixel-aligned card size for a fixed column count inside available content width.
    /// At standard 1920pt tvOS width with 80pt margins and 40pt spacing across 4 columns: exact `410x231 pt`.
    static func catalogGridCardSize(
        forAvailableWidth availableWidth: CGFloat,
        spacing: CGFloat = catalogGridSpacing,
        columns: Int = catalogGridColumns
    ) -> CGSize {
        let safeColumns = max(columns, 1)
        let totalSpacing = spacing * CGFloat(max(safeColumns - 1, 0))
        let rawWidth = max(256, floor((availableWidth - totalSpacing) / CGFloat(safeColumns)))
        if safeColumns == 4 && abs(rawWidth - 410) <= 2 {
            return catalogGridFixedCardSize
        }
        let snappedWidth = max(256, floor(rawWidth / 2.0) * 2.0)
        let exactHeight = (snappedWidth * 9.0 / 16.0).rounded()
        return CGSize(width: snappedWidth, height: exactHeight)
    }

    /// Corner radii across cards and floating containers (`18pt` unified Home/Catalog/Detail card radius).
    static let cardCornerRadius: CGFloat = 18
    static let wideCardCornerRadius: CGFloat = 18
    static let sidebarCornerRadius: CGFloat = 36

    /// Top padding inside native safe-area-aware catalog headers (`Home` Spotlight, `Movies`, `Series`, `Collections`)
    /// so controls clear the collapsed tvOS `.sidebarAdaptable` pill (~82pt from screen top) atop the native 60pt top safe area.
    static let catalogHeaderTopPadding: CGFloat = 28

    /// Consistent vertical spacing between Home hero, Continue Watching, and media shelves.
    static let homeSectionSpacing: CGFloat = 26

    /// Bottom scroll breathing room below the final Home shelf.
    static let homeBottomMargin: CGFloat = 72

    /// Legacy top offset inherited from the historical top navigation pill.
    /// Removed from Home, Movies, Series, and Collections in Phase 07; retained on `PersonDetailView` until Phase 08.
    static let legacyFloatingHeaderTopOffset: CGFloat = 114

    /// Compact legacy offset used when `PersonDetailView` is presented over player chrome.
    static let legacyCompactHeaderTopOffset: CGFloat = 64
}

// MARK: - Standardized SF Symbols Catalog

/// Verified monochrome SF Symbol identifiers used by the global design system.
enum AuraSymbols {
    static let play = "play.fill"
    static let pause = "pause.fill"
    static let rewatch = "arrow.counterclockwise"
    static let checkmark = "checkmark"
    static let watchedFill = "checkmark.circle.fill"
    static let add = "plus"
    static let artwork = "paintpalette"
    static let more = "ellipsis"
    static let trailer = "film"
    static let search = "magnifyingglass"
    static let home = "house.fill"
    static let series = "tv"
    static let movies = "film.stack"
    static let collections = "rectangle.stack.fill"
    static let settings = "gearshape.fill"
    static let subtitles = "captions.bubble"
    static let audio = "speaker.wave.2.fill"
    static let rating = "star.fill"
    static let info = "info.circle"
    static let skipBackward = "gobackward.15"
    static let skipForward = "goforward.15"
    static let chevronRight = "chevron.right"
    static let dismiss = "xmark"
}

// MARK: - Accessibility Policy Helpers

/// Runtime accessibility adaptations synchronized with tvOS Accessibility preferences.
enum AuraAccessibility {
    /// Returns `nil` when Reduce Motion is active so transitions degrade gracefully to cross-dissolves or immediate states.
    static func effectiveAnimation(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }

    /// Returns a crisp hairline opacity that increases legibility when Increase Contrast is active.
    static func hairlineOpacity(increasedContrast: Bool) -> Double {
        increasedContrast ? 0.42 : 0.18
    }
}

// MARK: - Native tvOS 27.2 Control Primitives (Gallery & Phase 05 Ready)

/// Groups horizontally adjacent native Liquid Glass controls so focused/unfocused materials morph cohesively.
struct AuraNativeGlassActionGroup<Content: View>: View {
    var spacing: CGFloat = AuraDesignMetrics.detailActionSpacing
    @ViewBuilder var content: () -> Content

    var body: some View {
        GlassEffectContainer(spacing: spacing) {
            HStack(spacing: spacing) {
                content()
            }
        }
        .controlSize(.small)
        .padding(.vertical, AuraDesignMetrics.detailActionFocusClearancePadding)
        .scrollClipDisabled()
    }
}

/// Genuine native capsule button delegating focus, lift, shape, and Liquid Glass material to tvOS 27.2 SwiftUI.
struct AuraNativeCapsuleButton: View {
    let title: String
    var systemImage: String? = nil
    var prominent: Bool = false
    var isSelected: Bool = false
    let action: () -> Void

    var body: some View {
        Group {
            if prominent {
                Button(action: action) {
                    labelView
                }
                .buttonStyle(.glassProminent)
            } else {
                Button(action: action) {
                    labelView
                }
                .buttonStyle(.glass)
            }
        }
        .buttonBorderShape(.capsule)
        .accessibilityLabel(title)
        .accessibilityValue(isSelected ? "Selected" : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var labelView: some View {
        HStack(spacing: 10) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(AuraTypography.actionLabel)
            }
            Text(title)
                .font(AuraTypography.actionLabel)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 36)
    }
}

/// Reusable platter-free `ButtonStyle` that eliminates tvOS default milky focus plates and adds immediate tactile press feedback.
struct AuraTactilePlatterFreeButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1.0)
            .animation(reduceMotion ? nil : AuraMotion.snappyFocusSpring, value: configuration.isPressed)
    }
}

/// Platter-free tvOS button that reads `@Environment(\.isFocused)` *inside* the `Button`'s label hierarchy.
/// Reading `@Environment(\.isFocused)` outside a `Button` stays permanently `false` on tvOS; this wrapper
/// guarantees reliable live focus state for custom rows, pills, keys, and poster cards.
struct AuraFocusableButton<Label: View>: View {
    let action: () -> Void
    @ViewBuilder let label: (Bool) -> Label

    var body: some View {
        Button(action: action) {
            AuraButtonFocusReader(content: label)
        }
        .buttonStyle(AuraTactilePlatterFreeButtonStyle())
        .focusEffectDisabled()
    }
}

private struct AuraButtonFocusReader<Content: View>: View {
    @Environment(\.isFocused) private var isFocused
    @ViewBuilder let content: (Bool) -> Content

    var body: some View {
        content(isFocused)
    }
}

/// Shared sleek rounded dark glass popover container unifying Player HUD menus (`Aa`, `i`, Subtitle Search)
/// with tvOS 27.2's native `Menu` visual language (large 34pt corner radius, zero heavy inner divider boxes).
struct AuraPlayerMenuContainer<Content: View>: View {
    let width: CGFloat
    var cornerRadius: CGFloat = 34
    @ViewBuilder var content: () -> Content

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        VStack(alignment: .leading, spacing: 10) {
            content()
        }
        .padding(22)
        .frame(width: width)
        .background {
            if reduceTransparency {
                shape.fill(AuraColorSystem.reducedTransparencySurface)
            } else {
                ZStack {
                    shape
                        .fill(.regularMaterial)
                        .environment(\.colorScheme, .dark)
                    shape.fill(Color.black.opacity(0.42))
                }
            }
        }
        .overlay(shape.strokeBorder(Color.white.opacity(0.11), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.60), radius: 34, y: 14)
    }
}

/// Shared borderless Player HUD menu row guaranteeing razor-sharp dark ink (`#111318`) on solid white focus pills
/// and completely flat transparent styling when unfocused (zero competing tvOS highlight plates or white-on-white text).
struct AuraPlayerMenuRow: View {
    var leadingIcon: String? = nil
    var isSelectedCheckmark: Bool = false
    var reserveLeadingSlot: Bool = false
    let title: String
    var trailingValue: String? = nil
    var swatchColor: Color? = nil
    var showChevron: Bool = false
    var centered: Bool = false
    let isFocused: Bool
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let focusedInk = Color(red: 17.0 / 255.0, green: 19.0 / 255.0, blue: 24.0 / 255.0)

    var body: some View {
        let rowShape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let primaryInk: Color = isFocused ? Self.focusedInk : .white
        let secondaryInk: Color = isFocused ? Self.focusedInk.opacity(0.80) : Color.white.opacity(0.66)

        Button(action: action) {
            Group {
                if centered {
                    Text(title)
                        .font(.system(size: 20, weight: isFocused ? .semibold : .medium))
                        .foregroundStyle(primaryInk)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .center)
                } else {
                    HStack(spacing: 12) {
                        if let leadingIcon {
                            Image(systemName: leadingIcon)
                                .font(.system(size: 19, weight: .medium))
                                .foregroundStyle(primaryInk)
                                .frame(width: 24)
                        } else if isSelectedCheckmark {
                            Image(systemName: "checkmark")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(primaryInk)
                                .frame(width: 24)
                        } else if reserveLeadingSlot {
                            Spacer().frame(width: 24)
                        }

                        Text(title)
                            .font(.system(size: 21, weight: isFocused ? .semibold : .medium))
                            .foregroundStyle(primaryInk)
                            .lineLimit(1)
                            .truncationMode(.tail)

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

                            if let trailingValue, !trailingValue.isEmpty {
                                Text(trailingValue)
                                    .font(.system(size: 19, weight: .medium).monospacedDigit())
                                    .foregroundStyle(secondaryInk)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                            }

                            if showChevron {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(secondaryInk)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                }
            }
            .background(
                rowShape.fill(isFocused ? Color.white : Color.white.opacity(0.001))
            )
            .contentShape(rowShape)
            .scaleEffect(isFocused && !reduceMotion ? 1.02 : 1.0)
            .animation(reduceMotion ? nil : AuraMotion.snappyFocusSpring, value: isFocused)
        }
        .buttonStyle(AuraTactilePlatterFreeButtonStyle())
        .focusEffectDisabled()
    }
}

/// Top-left dark navigation back pill (`< [icon] Title`, matching `< Q Search` and `< ⚙ Settings`), synced with tvOS `Menu`.
struct AuraNavigationBackPill: View {
    let title: String
    let systemImage: String
    var accessibilityId: String? = nil
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        AuraFocusableButton(action: action) { isFocused in
            HStack(spacing: 10) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(isFocused ? AuraColorSystem.focusedDarkInk.opacity(0.76) : Color.white.opacity(0.72))

                ZStack {
                    Circle()
                        .fill(isFocused ? Color.black.opacity(0.10) : Color.white.opacity(0.12))
                        .frame(width: 34, height: 34)
                    Image(systemName: systemImage)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(isFocused ? AuraColorSystem.focusedDarkInk : .white)
                }

                Text(title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(isFocused ? AuraColorSystem.focusedDarkInk : .white)
                    .lineLimit(1)
            }
            .padding(.leading, 12)
            .padding(.trailing, 18)
            .frame(height: 48)
            .background(
                Capsule(style: .continuous)
                    .fill(isFocused ? Color.white : AuraColorSystem.charcoalCardSurface.opacity(0.92))
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(isFocused ? Color.clear : Color.white.opacity(0.06), lineWidth: 1)
            )
            .scaleEffect(isFocused && !reduceMotion ? 1.04 : 1.0)
            .shadow(
                color: isFocused ? Color.black.opacity(0.50) : .clear,
                radius: isFocused ? 14 : 0,
                x: 0,
                y: isFocused ? 6 : 0
            )
            .animation(reduceMotion ? nil : AuraMotion.snappyFocusSpring, value: isFocused)
        }
        .accessibilityLabel("Back to \(title)")
        .accessibilityIdentifier(accessibilityId ?? "nav-back-pill-\(title.lowercased())")
    }
}

/// Minimal platter-free `ButtonStyle` that prevents tvOS from drawing default milky/white focus plates and provides tactile press scale.
private struct AuraOpaqueDarkHeroButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1.0)
            .animation(reduceMotion ? nil : AuraMotion.snappyFocusSpring, value: configuration.isPressed)
    }
}

/// Resolves a guaranteed deep, rich, opaque dark charcoal fill and subtly elevated dark focused fill from a bottom-poster sampled color.
enum AuraOpaqueDarkHeroTone {
    static func resolve(from source: Color?) -> (unfocused: Color, focused: Color) {
        let fallbackUnfocused = Color(red: 17.0 / 255.0, green: 20.0 / 255.0, blue: 28.0 / 255.0)
        let fallbackFocused = Color(red: 28.0 / 255.0, green: 33.0 / 255.0, blue: 46.0 / 255.0)

        guard let source, source != .clear else {
            return (fallbackUnfocused, fallbackFocused)
        }
        var h: CGFloat = 0
        var s: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        let uiColor = UIColor(source)
        guard uiColor.getHue(&h, saturation: &s, brightness: &b, alpha: &a), a > 0.05 else {
            return (fallbackUnfocused, fallbackFocused)
        }

        let isNearNeutral = s < 0.08
        let resolvedHue = isNearNeutral ? 0.61 : Double(h)
        // Tight dark charcoal clamping so vibrant/purple/bright posters NEVER produce washed-out or pastel/lavender fills.
        let unfocusedSat = isNearNeutral ? 0.12 : min(max(Double(s) * 0.45, 0.12), 0.24)
        let focusedSat = isNearNeutral ? 0.15 : min(max(unfocusedSat + 0.06, 0.18), 0.30)
        let unfocusedBri = min(max(Double(b) * 0.42, 0.09), 0.12)
        let focusedBri = min(max(unfocusedBri + 0.055, 0.145), 0.185)

        return (
            Color(hue: resolvedHue, saturation: unfocusedSat, brightness: unfocusedBri),
            Color(hue: resolvedHue, saturation: focusedSat, brightness: focusedBri)
        )
    }
}

/// Opaque dark bottom-poster tinted hero button surface: ZERO borders/strokes in both states; stays dark on focus with smooth scale, deep black shadow, and subtle rich dark elevation.
private struct AuraOpaqueDarkHeroSurface<S: InsettableShape, Content: View>: View {
    let shape: S
    let sourceColor: Color
    let isFocused: Bool
    let reduceMotion: Bool
    @ViewBuilder var content: () -> Content

    var body: some View {
        let tone = AuraOpaqueDarkHeroTone.resolve(from: sourceColor)

        content()
            .background(
                shape.fill(isFocused ? tone.focused : tone.unfocused)
            )
            .scaleEffect(isFocused && !reduceMotion ? 1.07 : 1.0)
            .shadow(
                color: isFocused ? Color.black.opacity(0.74) : .clear,
                radius: isFocused ? 24 : 0,
                x: 0,
                y: isFocused ? 12 : 0
            )
            .shadow(
                color: isFocused ? Color.black.opacity(0.45) : .clear,
                radius: isFocused ? 8 : 0,
                x: 0,
                y: isFocused ? 4 : 0
            )
            .animation(
                reduceMotion ? nil : AuraMotion.snappyFocusSpring,
                value: isFocused
            )
    }
}

/// Primary Play/Resume capsule button supporting opaque dark bottom-poster hero styling (never flips white on focus)
/// and legacy native `.glass` styling for non-hero surfaces.
struct AuraNativePlayCapsuleButton: View {
    let title: String
    var progress: Double? = nil
    var iconOnly: Bool = false
    var prominentHeroSize: Bool = false
    var glassTint: Color? = nil
    var opaqueDarkTint: Color? = nil
    var isFocusedExternally: Bool? = nil
    var onLongPress: (() -> Void)? = nil
    let action: () -> Void

    @Environment(\.isFocused) private var envIsFocused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var suppressTapUntil: CFAbsoluteTime = 0

    private var effectiveFocused: Bool {
        isFocusedExternally ?? envIsFocused
    }

    var body: some View {
        Group {
            if let opaqueDarkTint {
                Button {
                    guard CFAbsoluteTimeGetCurrent() >= suppressTapUntil else { return }
                    action()
                } label: {
                    AuraOpaqueDarkHeroSurface(
                        shape: Capsule(style: .continuous),
                        sourceColor: opaqueDarkTint,
                        isFocused: effectiveFocused,
                        reduceMotion: reduceMotion
                    ) {
                        opaqueLabelContent
                            .foregroundStyle(effectiveFocused ? Color.white : Color.white.opacity(0.92))
                    }
                    .background {
                        if let onLongPress {
                            TvOSPlayLongPressBridge(isEnabled: effectiveFocused) {
                                suppressTapUntil = CFAbsoluteTimeGetCurrent() + 1.1
                                onLongPress()
                            }
                        }
                    }
                }
                .buttonStyle(AuraOpaqueDarkHeroButtonStyle())
                .focusEffectDisabled()
            } else if let glassTint {
                playButton
                    .buttonStyle(.glassProminent)
                    .tint(glassTint)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
            } else {
                playButton
                    .buttonStyle(.glass)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
            }
        }
        .accessibilityLabel(title)
        .accessibilityHint("Starts playback. Press and hold to choose another stream.")
        .onPlayPauseCommand {
            action()
        }
    }

    private var playButton: some View {
        Button {
            guard CFAbsoluteTimeGetCurrent() >= suppressTapUntil else { return }
            action()
        } label: {
            labelContent
                .foregroundStyle(effectiveFocused ? Color.black : Color.white.opacity(0.95))
                .background {
                    if let onLongPress {
                        TvOSPlayLongPressBridge(isEnabled: effectiveFocused) {
                            suppressTapUntil = CFAbsoluteTimeGetCurrent() + 1.1
                            onLongPress()
                        }
                    }
                }
        }
    }

    @ViewBuilder
    private var opaqueLabelContent: some View {
        let minHeight: CGFloat = prominentHeroSize ? 62 : 48
        if let progress, progress > 0 && progress < 0.90 {
            AuraNativePlayProgressLabel(remainingTimeText: title, progress: progress)
                .padding(.horizontal, prominentHeroSize ? 28 : 20)
                .frame(minHeight: minHeight)
        } else if iconOnly {
            Image(systemName: AuraSymbols.play)
                .font(prominentHeroSize ? .caption.weight(.bold) : AuraTypography.actionLabel)
                .frame(
                    minWidth: prominentHeroSize ? 152 : 88,
                    minHeight: minHeight
                )
        } else {
            HStack(spacing: 10) {
                Image(systemName: AuraSymbols.play)
                    .font(prominentHeroSize ? .caption.weight(.bold) : AuraTypography.actionLabel)
                Text(title)
                    .font(AuraTypography.actionLabel)
                    .lineLimit(1)
            }
            .padding(.horizontal, prominentHeroSize ? 28 : 20)
            .frame(minHeight: minHeight)
        }
    }

    @ViewBuilder
    private var labelContent: some View {
        let minHeight: CGFloat = prominentHeroSize ? 46 : 32
        if let progress, progress > 0 && progress < 0.90 {
            AuraNativePlayProgressLabel(remainingTimeText: title, progress: progress)
                .padding(.horizontal, prominentHeroSize ? 20 : 14)
                .frame(minHeight: minHeight)
        } else if iconOnly {
            Image(systemName: AuraSymbols.play)
                .font(prominentHeroSize ? .caption.weight(.bold) : AuraTypography.actionLabel)
                .frame(
                    minWidth: prominentHeroSize ? 104 : AuraDesignMetrics.detailPlayIconCapsuleMinWidth,
                    minHeight: minHeight
                )
        } else {
            HStack(spacing: 10) {
                Image(systemName: AuraSymbols.play)
                    .font(prominentHeroSize ? .caption.weight(.bold) : AuraTypography.actionLabel)
                Text(title)
                    .font(AuraTypography.actionLabel)
                    .lineLimit(1)
            }
            .padding(.horizontal, prominentHeroSize ? 20 : 14)
            .frame(minHeight: minHeight)
        }
    }
}

/// Circular icon-only action button supporting opaque dark bottom-poster hero styling (never flips white on focus)
/// and native `.glass` styling for non-hero surfaces.
struct AuraNativeCircleButton: View {
    let systemImage: String
    let accessibilityTitle: String
    var accessibilityHintText: String? = nil
    var isSelected: Bool = false
    var prominent: Bool = false
    var prominentHeroSize: Bool = false
    var glassTint: Color? = nil
    var opaqueDarkTint: Color? = nil
    var isFocusedExternally: Bool? = nil
    let action: () -> Void

    @Environment(\.isFocused) private var envIsFocused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var effectiveFocused: Bool {
        isFocusedExternally ?? envIsFocused
    }

    var body: some View {
        Group {
            if let opaqueDarkTint {
                Button(action: action) {
                    let diameter: CGFloat = prominentHeroSize ? 62 : 48
                    AuraOpaqueDarkHeroSurface(
                        shape: Circle(),
                        sourceColor: opaqueDarkTint,
                        isFocused: effectiveFocused,
                        reduceMotion: reduceMotion
                    ) {
                        Image(systemName: systemImage)
                            .font(prominentHeroSize ? .caption2.weight(.semibold) : AuraTypography.actionLabel)
                            .foregroundStyle(effectiveFocused ? Color.white : Color.white.opacity(0.92))
                            .frame(width: diameter, height: diameter)
                    }
                }
                .buttonStyle(AuraOpaqueDarkHeroButtonStyle())
                .focusEffectDisabled()
            } else if let glassTint {
                Button(action: action) {
                    iconLabel
                }
                .buttonStyle(.glassProminent)
                .tint(glassTint)
                .buttonBorderShape(.circle)
                .controlSize(.small)
            } else if prominent {
                Button(action: action) {
                    iconLabel
                }
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.circle)
                .controlSize(.small)
            } else {
                Button(action: action) {
                    iconLabel
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.small)
            }
        }
        .accessibilityLabel(accessibilityTitle)
        .accessibilityHint(accessibilityHintText ?? "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var iconLabel: some View {
        let diameter: CGFloat = prominentHeroSize ? 46 : 36
        return Image(systemName: systemImage)
            .font(prominentHeroSize ? .caption2.weight(.semibold) : AuraTypography.actionLabel)
            .foregroundStyle(effectiveFocused ? Color.black : Color.white.opacity(0.95))
            .frame(width: diameter, height: diameter)
    }
}

/// Default SF Symbol content for `AuraNativeMinimalCircleButton` matching approved Lab A1-6 glyph sizing.
struct AuraNativeMinimalSymbolIcon: View {
    let systemImage: String
    var font: Font = .caption2.weight(.semibold)

    var body: some View {
        Image(systemName: systemImage)
            .font(font)
    }
}

/// Approved A1-6 minimal circular tvOS 27.2 control primitive (`.plain` + `.circle` + `.small`, nominal 32×32 label).
/// Renders a bare unfocused glyph and genuine native white circular focus treatment; prepared for Stage D HUD controls
/// without altering Liquid Glass circular buttons (`AuraNativeCircleButton`) used in detail action bars.
struct AuraNativeMinimalCircleButton<LabelContent: View>: View {
    let accessibilityTitle: String
    var accessibilityHintText: String? = nil
    var isSelected: Bool = false
    let action: () -> Void
    @ViewBuilder var label: () -> LabelContent

    init(
        accessibilityTitle: String,
        accessibilityHintText: String? = nil,
        isSelected: Bool = false,
        action: @escaping () -> Void,
        @ViewBuilder label: @escaping () -> LabelContent
    ) {
        self.accessibilityTitle = accessibilityTitle
        self.accessibilityHintText = accessibilityHintText
        self.isSelected = isSelected
        self.action = action
        self.label = label
    }

    var body: some View {
        Button(action: action) {
            label()
                .frame(
                    width: AuraDesignMetrics.minimalCircleLabelSize,
                    height: AuraDesignMetrics.minimalCircleLabelSize
                )
        }
        .buttonStyle(.plain)
        .buttonBorderShape(.circle)
        .controlSize(.small)
        .accessibilityLabel(accessibilityTitle)
        .accessibilityHint(accessibilityHintText ?? "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

extension AuraNativeMinimalCircleButton where LabelContent == AuraNativeMinimalSymbolIcon {
    init(
        systemImage: String,
        accessibilityTitle: String,
        accessibilityHintText: String? = nil,
        isSelected: Bool = false,
        iconFont: Font = .caption2.weight(.semibold),
        action: @escaping () -> Void
    ) {
        self.accessibilityTitle = accessibilityTitle
        self.accessibilityHintText = accessibilityHintText
        self.isSelected = isSelected
        self.action = action
        self.label = {
            AuraNativeMinimalSymbolIcon(systemImage: systemImage, font: iconFont)
        }
    }
}

/// Circular `Menu` control (`•••` More Options) supporting opaque dark bottom-poster hero styling
/// (stays dark on focus with zero white plate) and native `.glass` styling for non-hero surfaces.
struct AuraNativeMoreMenu<MenuContent: View>: View {
    var accessibilityTitle: String = "More Options"
    var prominentHeroSize: Bool = false
    var glassTint: Color? = nil
    var opaqueDarkTint: Color? = nil
    var isFocusedExternally: Bool? = nil
    @ViewBuilder var menuContent: () -> MenuContent

    @Environment(\.isFocused) private var envIsFocused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var effectiveFocused: Bool {
        isFocusedExternally ?? envIsFocused
    }

    var body: some View {
        Group {
            if let opaqueDarkTint {
                let diameter: CGFloat = prominentHeroSize ? 62 : 48
                Menu {
                    menuContent()
                } label: {
                    AuraOpaqueDarkHeroSurface(
                        shape: Circle(),
                        sourceColor: opaqueDarkTint,
                        isFocused: effectiveFocused,
                        reduceMotion: reduceMotion
                    ) {
                        Image(systemName: AuraSymbols.more)
                            .font(prominentHeroSize ? .caption2.weight(.semibold) : AuraTypography.actionLabel)
                            .foregroundStyle(effectiveFocused ? Color.white : Color.white.opacity(0.92))
                            .frame(width: diameter, height: diameter)
                    }
                }
                .menuStyle(.button)
                .buttonStyle(AuraOpaqueDarkHeroButtonStyle())
                .focusEffectDisabled()
            } else if let glassTint {
                menuControl
                    .buttonStyle(.glassProminent)
                    .tint(glassTint)
                    .buttonBorderShape(.circle)
                    .controlSize(.small)
            } else {
                menuControl
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .controlSize(.small)
            }
        }
        .accessibilityLabel(accessibilityTitle)
    }

    private var menuControl: some View {
        let diameter: CGFloat = prominentHeroSize ? 46 : 36
        return Menu {
            menuContent()
        } label: {
            Image(systemName: AuraSymbols.more)
                .font(prominentHeroSize ? .caption2.weight(.semibold) : AuraTypography.actionLabel)
                .foregroundStyle(effectiveFocused ? Color.black : Color.white.opacity(0.95))
                .frame(width: diameter, height: diameter)
        }
        .menuStyle(.button)
    }
}

/// Inline resume progress track + remaining duration (`[▶ ──●─ 1h 43m]`) without custom colors overriding focus ink.
struct AuraNativePlayProgressLabel: View {
    let remainingTimeText: String
    let progress: Double

    private var clampedProgress: Double {
        min(max(progress, 0), 1)
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: AuraSymbols.play)
                .font(AuraTypography.actionLabel)

            Capsule(style: .continuous)
                .fill(.secondary.opacity(0.45))
                .frame(width: AuraDesignMetrics.detailProgressTrackWidth, height: AuraDesignMetrics.detailProgressTrackHeight)
                .overlay(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(.primary)
                        .frame(
                            width: max(AuraDesignMetrics.detailProgressTrackWidth * clampedProgress, 6),
                            height: AuraDesignMetrics.detailProgressTrackHeight
                        )
                }

            Text(remainingTimeText)
                .font(AuraTypography.tabularMetric)
                .lineLimit(1)
        }
    }
}

// MARK: - Native Floating Container Surfaces (A3-3b Material & Legacy Stage D Retention)

/// Approved A3-3b custom content container surface using native `.regularMaterial` with accessibility fallbacks
/// for Reduce Transparency and Increased Contrast.
private struct AuraNativeMaterialContainerSurfaceModifier: ViewModifier {
    let cornerRadius: CGFloat

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    @ViewBuilder
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if reduceTransparency || contrast == .increased {
            content
                .background(AuraColorSystem.reducedTransparencySurface, in: shape)
                .overlay(
                    shape.stroke(
                        Color.white.opacity(AuraAccessibility.hairlineOpacity(increasedContrast: contrast == .increased)),
                        lineWidth: 1
                    )
                )
        } else {
            content
                .background(.regularMaterial, in: shape)
        }
    }
}

/// Legacy heavily tinted glass container retained exclusively for protected Stage D player surfaces
/// and Control Laboratory A3-4 baseline comparison until Stage D migration.
private struct AuraNativeGlassContainerSurfaceModifier: ViewModifier {
    let cornerRadius: CGFloat

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    @ViewBuilder
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if reduceTransparency || contrast == .increased {
            content
                .background(AuraColorSystem.reducedTransparencySurface, in: shape)
                .overlay(
                    shape.stroke(
                        Color.white.opacity(AuraAccessibility.hairlineOpacity(increasedContrast: contrast == .increased)),
                        lineWidth: 1
                    )
                )
        } else {
            content
                .glassEffect(.regular.tint(AuraColorSystem.elevatedSurface.opacity(0.76)), in: shape)
        }
    }
}

extension View {
    /// Applies the approved A3-3b native `.regularMaterial` custom content container surface with accessibility fallbacks.
    func auraNativeMaterialContainerSurface(cornerRadius: CGFloat = 16) -> some View {
        modifier(AuraNativeMaterialContainerSurfaceModifier(cornerRadius: cornerRadius))
    }

    /// Legacy tinted Liquid Glass container surface retained for protected Stage D player surfaces and Lab baseline.
    func auraNativeGlassContainerSurface(cornerRadius: CGFloat = 16) -> some View {
        modifier(AuraNativeGlassContainerSurfaceModifier(cornerRadius: cornerRadius))
    }

    /// Applies genuine native Apple TV `.borderless` artwork button styling (zero gray `.card` chrome bezel)
    /// paired with rounded border shape so `.auraNativeArtworkFocusShape` delivers crisp 3D lift, specular
    /// sheen, and elevation drop shadow strictly on the artwork surface.
    func auraNativeParallaxCardStyle(cornerRadius: CGFloat = AuraDesignMetrics.cardCornerRadius) -> some View {
        self
            .buttonStyle(.borderless)
            .buttonBorderShape(.roundedRectangle(radius: cornerRadius))
    }

    /// Targets native tvOS `.borderless` depth, specular highlight, and elevation shadow strictly at a
    /// clipped rounded artwork surface while leaving external captions un-plattered.
    func auraNativeArtworkFocusShape(cornerRadius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return self
            .clipShape(shape)
            .contentShape(shape)
            .contentShape(.hoverEffect, shape)
            .hoverEffect(.highlight)
    }

    /// Targets native tvOS `.borderless` depth, specular highlight, and lift strictly at a circular portrait
    /// while leaving actor and character text underneath un-plattered.
    func auraNativeCircularArtworkFocusShape() -> some View {
        let shape = Circle()
        return self
            .clipShape(shape)
            .contentShape(shape)
            .contentShape(.hoverEffect, shape)
            .hoverEffect(.highlight)
    }
}

// MARK: - Shared Monochrome Metadata Line (Neutral Gray SF Symbol Star + Year/Genre)

/// Renders compact single-line metadata with a neutral gray SF Symbol star (`star.fill`),
/// matching both the Home lower-left hero metadata (`Year · Genres · ★ Rating`)
/// and catalog below-card metadata (`Year · ★ Rating · Genre`).
/// Concise single-genre hero metadata formatter (`Year · SinglePrimaryGenre · ★ Rating`).
enum AuraHeroMetadataFormatter {
    /// Extracts strictly ONE clean concise primary genre word from TMDB/addon genres.
    /// Simplifies compound genres (e.g., `"Sci-Fi & Fantasy"` -> `"Fantasy"`, `"Action & Adventure"` -> `"Action"`).
    static func singlePrimaryGenre(from rawGenres: [String]) -> String? {
        for raw in rawGenres {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            return simplifyGenre(trimmed)
        }
        return nil
    }

    static func simplifyGenre(_ genre: String) -> String {
        let normalized = genre.trimmingCharacters(in: .whitespacesAndNewlines)
        switch normalized.lowercased() {
        case "sci-fi & fantasy", "science fiction & fantasy":
            return "Fantasy"
        case "action & adventure":
            return "Action"
        case "war & politics":
            return "War"
        case "science fiction":
            return "Sci-Fi"
        case "tv movie":
            return "Movie"
        default:
            if let ampRange = normalized.range(of: "&") {
                let firstPart = normalized[..<ampRange.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
                if !firstPart.isEmpty {
                    return firstPart
                }
            }
            if let slashRange = normalized.range(of: "/") {
                let firstPart = normalized[..<slashRange.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
                if !firstPart.isEmpty {
                    return firstPart
                }
            }
            return normalized
        }
    }

    /// Returns ordered non-empty hero metadata tokens strictly as `[Year, SinglePrimaryGenre]`
    /// (zero season count, zero multi-genre lists, zero orphaned separators).
    static func heroMetadataItems(year: String?, rawGenres: [String]) -> [String] {
        var items: [String] = []
        if let year {
            let cleanYear = year.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanYear.isEmpty {
                items.append(cleanYear)
            }
        }
        if let genre = singlePrimaryGenre(from: rawGenres), !genre.isEmpty {
            items.append(genre)
        }
        return items
    }
}

struct AuraMediaMetadataLineView: View {
    enum RatingPlacement {
        case trailing
        case afterYear
    }

    let year: String?
    let rating: Double?
    var ratingScale: AuraRatingScale = .ten
    let genre: String?
    var fallbackText: String? = nil
    var placement: RatingPlacement = .afterYear
    var font: Font? = nil
    var fontSize: CGFloat = 23
    var starSize: CGFloat? = nil
    var foregroundColor: Color = AuraColorSystem.metadataGray
    var starColor: Color = AuraColorSystem.metadataGray
    var ratingColor: Color? = nil

    @ScaledMetric(relativeTo: .caption) private var scaledTextOffset: CGFloat = 0

    static func accessibleText(
        year: String?,
        rating: Double?,
        ratingScale: AuraRatingScale = .ten,
        genre: String?,
        fallbackText: String? = nil,
        placement: RatingPlacement = .afterYear
    ) -> String {
        let cleanYear = year?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanGenre = genre?.trimmingCharacters(in: .whitespacesAndNewlines)
        let ratingString = rating.flatMap { score -> String? in
            guard score > 0 else { return nil }
            return AuraResolvedRating(value: score, scale: ratingScale).formattedScore
        }

        var parts: [String] = []
        if let cleanYear, !cleanYear.isEmpty {
            parts.append(cleanYear)
        }
        switch placement {
        case .afterYear:
            if let ratingString { parts.append("★ \(ratingString)") }
            if let cleanGenre, !cleanGenre.isEmpty { parts.append(cleanGenre) }
        case .trailing:
            if let cleanGenre, !cleanGenre.isEmpty { parts.append(cleanGenre) }
            if let ratingString { parts.append("★ \(ratingString)") }
        }
        if parts.isEmpty, let fallbackText, !fallbackText.isEmpty {
            return fallbackText
        }
        return parts.joined(separator: " · ")
    }

    private var cleanYear: String? {
        guard let trimmed = year?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    private var cleanGenre: String? {
        guard let trimmed = genre?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    private var formattedRating: String? {
        guard let rating, rating > 0 else { return nil }
        return AuraResolvedRating(value: rating, scale: ratingScale).formattedScore
    }

    private var effectiveFontSize: CGFloat {
        fontSize + scaledTextOffset * 0.25
    }

    private var resolvedStarSize: CGFloat {
        starSize ?? max(11, effectiveFontSize - 2)
    }

    private var resolvedTextFont: Font {
        font.map { $0.weight(.medium) } ?? .system(size: effectiveFontSize, weight: .medium)
    }

    private var resolvedRatingFont: Font {
        (font.map { $0.weight(.semibold) } ?? .system(size: effectiveFontSize, weight: .semibold)).monospacedDigit()
    }

    private var resolvedStarFont: Font {
        if let starSize {
            return .system(size: starSize, weight: .semibold)
        }
        return font.map { $0.weight(.semibold) } ?? .system(size: resolvedStarSize, weight: .semibold)
    }

    var body: some View {
        let hasPrimaryTokens = cleanYear != nil || cleanGenre != nil || formattedRating != nil
        if !hasPrimaryTokens {
            if let fallbackText, !fallbackText.isEmpty {
                Text(fallbackText)
                    .font(resolvedTextFont)
                    .foregroundStyle(foregroundColor)
                    .lineLimit(1)
            }
        } else {
            HStack(spacing: 6) {
                if let cleanYear {
                    Text(cleanYear)
                }

                if placement == .afterYear, let formattedRating {
                    if cleanYear != nil {
                        Text("·")
                    }
                    ratingCluster(formattedRating)
                }

                if let cleanGenre {
                    if cleanYear != nil || (placement == .afterYear && formattedRating != nil) {
                        Text("·")
                    }
                    Text(cleanGenre)
                }

                if placement == .trailing, let formattedRating {
                    if cleanYear != nil || cleanGenre != nil {
                        Text("·")
                    }
                    ratingCluster(formattedRating)
                }
            }
            .font(resolvedTextFont)
            .foregroundStyle(foregroundColor)
            .lineLimit(1)
        }
    }

    private func ratingCluster(_ score: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: AuraSymbols.rating)
                .font(resolvedStarFont)
                .foregroundStyle(starColor)
            Text(score)
                .font(resolvedRatingFont)
                .foregroundStyle(ratingColor ?? foregroundColor)
        }
    }
}

// MARK: - Collections Sort Order & Catalog Filter Preferences

enum CollectionsSortOrder: String, CaseIterable, Identifiable {
    case recentlyAdded = "Recently Added"
    case titleAZ = "Title (A–Z)"
    case highestRated = "Highest Rated"

    var id: String { rawValue }
}

@Observable
@MainActor
final class AuraCatalogPreferences {
    static let shared = AuraCatalogPreferences()

    var moviesCategory: MovieCategory = .popular
    var seriesCategory: SeriesCategory = .popular
    var collectionsSortOrder: CollectionsSortOrder = .recentlyAdded

    private init() {}
}

// MARK: - Native Library Refresh Coordinator (Preserves Sidebar Refresh Without Extra Tab Row)

@Observable
@MainActor
final class AuraLibraryRefreshCoordinator {
    static let shared = AuraLibraryRefreshCoordinator()

    var isRefreshing: Bool = false
    var statusMessage: String?
    private(set) var refreshRequestCount: Int = 0

    private init() {}

    func requestRefresh() {
        refreshRequestCount += 1
    }
}

// MARK: - Native Apple TV 3D Parallax Artwork Bridge (UIImageView.adjustsImageWhenAncestorFocused)

enum AuraParallaxCropAlignment: String, Sendable {
    case top
    case center
}

/// Thread-safe bounded cache producing exact-aspect rounded `UIImage` bitmaps for `UIImageView`
/// with `adjustsImageWhenAncestorFocused = true` and `clipsToBounds = false` so tvOS renders
/// unclipped 3D Siri Remote tilt parallax, specular highlight sweep, luminous rim, and deep shadow.
final class AuraParallaxCardImageCache: @unchecked Sendable {
    static let shared = AuraParallaxCardImageCache()

    private let renderedCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 72
        cache.totalCostLimit = 48 * 1024 * 1024
        return cache
    }()

    private let placeholderCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 24
        return cache
    }()

    private init() {}

    nonisolated func cacheKey(
        sourceIdentity: String,
        size: CGSize,
        cornerRadius: CGFloat,
        alignment: AuraParallaxCropAlignment,
        displayScale: CGFloat
    ) -> NSString {
        let w = Int(size.width.rounded())
        let h = Int(size.height.rounded())
        let r = Int(cornerRadius.rounded())
        let s = Int(max(displayScale, 1.0).rounded())
        return "\(sourceIdentity)|\(w)x\(h)|r\(r)|\(alignment.rawValue)|@\(s)" as NSString
    }

    nonisolated func cachedImage(for key: NSString) -> UIImage? {
        renderedCache.object(forKey: key)
    }

    nonisolated func renderAndCache(
        source: UIImage,
        cacheKey key: NSString,
        size: CGSize,
        cornerRadius: CGFloat,
        alignment: AuraParallaxCropAlignment,
        displayScale: CGFloat
    ) -> UIImage {
        if let hit = renderedCache.object(forKey: key) {
            return hit
        }

        let scale = max(displayScale, 1.0)
        let pixelW = max(Int((size.width * scale).rounded()), 2)
        let pixelH = max(Int((size.height * scale).rounded()), 2)
        let radiusPx = min(cornerRadius * scale, min(CGFloat(pixelW), CGFloat(pixelH)) * 0.5)

        guard let cgSource = source.cgImage,
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                data: nil,
                width: pixelW,
                height: pixelH,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
              ) else {
            return source
        }

        ctx.interpolationQuality = .high
        let bounds = CGRect(x: 0, y: 0, width: CGFloat(pixelW), height: CGFloat(pixelH))
        ctx.clear(bounds)
        let clipPath = CGPath(roundedRect: bounds, cornerWidth: radiusPx, cornerHeight: radiusPx, transform: nil)
        ctx.addPath(clipPath)
        ctx.clip()

        let srcW = CGFloat(cgSource.width)
        let srcH = CGFloat(cgSource.height)
        let fillScale = max(CGFloat(pixelW) / max(srcW, 1), CGFloat(pixelH) / max(srcH, 1))
        let drawW = srcW * fillScale
        let drawH = srcH * fillScale
        let drawX = (CGFloat(pixelW) - drawW) * 0.5
        // Core Graphics origin is bottom-left: y = pixelH - drawH anchors top of artwork to top edge.
        let drawY: CGFloat = (alignment == .top)
            ? (CGFloat(pixelH) - drawH)
            : ((CGFloat(pixelH) - drawH) * 0.5)

        ctx.draw(cgSource, in: CGRect(x: drawX, y: drawY, width: drawW, height: drawH))

        guard let outCG = ctx.makeImage() else {
            return source
        }
        let result = UIImage(cgImage: outCG, scale: scale, orientation: .up)
        let cost = pixelW * pixelH * 4
        renderedCache.setObject(result, forKey: key, cost: cost)
        return result
    }

    @MainActor
    func placeholderImage(
        size: CGSize,
        cornerRadius: CGFloat,
        iconName: String,
        displayScale: CGFloat
    ) -> UIImage {
        let scale = max(displayScale, 1.0)
        let key = "ph|\(Int(size.width.rounded()))x\(Int(size.height.rounded()))|r\(Int(cornerRadius.rounded()))|\(iconName)|@\(Int(scale.rounded()))" as NSString
        if let hit = placeholderCache.object(forKey: key) {
            return hit
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { ctx in
            let rect = CGRect(origin: .zero, size: size)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: cornerRadius)
            path.addClip()

            UIColor(red: 26.0 / 255.0, green: 26.0 / 255.0, blue: 29.0 / 255.0, alpha: 1.0).setFill()
            ctx.fill(rect)

            let symbolConfig = UIImage.SymbolConfiguration(pointSize: 34, weight: .regular)
            if let symbol = UIImage(systemName: iconName, withConfiguration: symbolConfig)?
                .withTintColor(UIColor.white.withAlphaComponent(0.22), renderingMode: .alwaysOriginal) {
                let symSize = symbol.size
                let origin = CGPoint(
                    x: (size.width - symSize.width) * 0.5,
                    y: (size.height - symSize.height) * 0.5
                )
                symbol.draw(at: origin)
            }
        }
        placeholderCache.setObject(image, forKey: key)
        return image
    }
}

// MARK: - Native UIKit Focusable 3D Parallax Card & UICollectionView Compositional Core

struct AuraParallaxCardOverlaySpec: Equatable, Sendable {
    var insetBottomScrimTitle: String? = nil
    var progress: Double? = nil
    var topLeadingBadge: String? = nil
    var isWatched: Bool = false
    var showPlayIconOnFocus: Bool = false
    var spoilerBlurActive: Bool = false
}

struct AuraParallaxCardItem: Identifiable, Equatable, Sendable {
    let id: String
    let accessibilityId: String
    let accessibilityLabel: String
    var accessibilityValue: String? = nil
    var accessibilityHint: String? = nil
    let candidateURLs: [URL]
    let role: AuraArtworkRole
    var cropAlignment: AuraParallaxCropAlignment = .top
    var placeholderIcon: String = "film"
    var title: String? = nil
    var subtitle: String? = nil
    var logoPath: String? = nil
    var logoMediaType: String? = nil
    var logoTmdbId: Int? = nil
    var showCaptionOnlyWhenFocused: Bool = false
    var overlaySpec: AuraParallaxCardOverlaySpec = AuraParallaxCardOverlaySpec()
}

@MainActor
struct AuraCardMenuAction {
    let title: String
    let systemImage: String
    let isDestructive: Bool
    let isSelected: Bool
    let children: [AuraCardMenuAction]?
    let handler: @MainActor () -> Void

    init(
        title: String,
        systemImage: String,
        isDestructive: Bool = false,
        isSelected: Bool = false,
        children: [AuraCardMenuAction]? = nil,
        handler: @escaping @MainActor () -> Void = {}
    ) {
        self.title = title
        self.systemImage = systemImage
        self.isDestructive = isDestructive
        self.isSelected = isSelected
        self.children = children
        self.handler = handler
    }
}

enum AuraMetadataAttributedStringBuilder {
    @MainActor
    static func make(
        text: String,
        fontSize: CGFloat = 18,
        textColor: UIColor = UIColor(white: 0.64, alpha: 1.0)
    ) -> NSAttributedString {
        let font = UIFontMetrics(forTextStyle: .caption2).scaledFont(
            for: UIFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .medium)
        )
        let baseAttributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor
        ]
        guard text.contains("★") else {
            return NSAttributedString(string: text, attributes: baseAttributes)
        }

        let result = NSMutableAttributedString()
        let parts = text.components(separatedBy: "★")
        let symbolConfig = UIImage.SymbolConfiguration(pointSize: max(fontSize - 1, 16), weight: .semibold)
        let starImage = UIImage(systemName: AuraSymbols.rating, withConfiguration: symbolConfig)?
            .withTintColor(textColor, renderingMode: .alwaysOriginal)

        for (index, part) in parts.enumerated() {
            if !part.isEmpty {
                result.append(NSAttributedString(string: part, attributes: baseAttributes))
            }
            if index < parts.count - 1, let starImage {
                let attachment = NSTextAttachment()
                attachment.image = starImage
                let yOffset = (font.capHeight - starImage.size.height) * 0.5
                attachment.bounds = CGRect(x: 0, y: yOffset, width: starImage.size.width, height: starImage.size.height)
                result.append(NSAttributedString(attachment: attachment))
            }
        }
        return result
    }
}

/// Genuine UIKit focusable `UIButton` owning `UIImageView(adjustsImageWhenAncestorFocused = true)`
/// directly as a child subview so tvOS UIFocusSystem activates real `_UIStackedImageContainerLayer`
/// 3D parallax tilt, specular highlight sweep, luminous rim, elevation shadow, and `focusedFrameGuide`.
@MainActor
final class AuraParallaxCardControl: UIButton {
    let posterImageView = UIImageView()

    private let overlayClipContainer = UIView()
    private let shimmerLayer = CAGradientLayer()
    private var isShimmerActive: Bool = false
    private let bottomScrimLayer = CAGradientLayer()
    private let insetStackView = UIStackView()
    private let insetTitleLabel = UILabel()
    private let progressTrackView = UIView()
    private let progressFillView = UIView()
    private var progressFillWidthConstraint: NSLayoutConstraint?

    private let topLeadingBadgeContainer = UIView()
    private let topLeadingBadgeLabel = UILabel()

    private let watchedBadgeContainer = UIView()
    private let watchedIconView = UIImageView()

    private let focusPlayContainer = UIView()
    private let focusPlayIconView = UIImageView()

    private let spoilerBlurView = UIVisualEffectView(effect: UIBlurEffect(style: .dark))
    private let spoilerPillView = UIView()
    private let spoilerIconView = UIImageView()
    private let spoilerLabel = UILabel()

    private let logoImageView = UIImageView()
    private var logoMaxWidthConstraint: NSLayoutConstraint?
    private var logoMaxHeightConstraint: NSLayoutConstraint?

    private var contextMenuInteractionRef: UIContextMenuInteraction?
    nonisolated(unsafe) private var imageLoadTask: Task<Void, Never>?
    nonisolated(unsafe) private var logoLoadTask: Task<Void, Never>?
    private var currentRequestKey: String = ""
    private var currentLogoRequestKey: String = ""
    private var currentOverlaySpec = AuraParallaxCardOverlaySpec()
    private var currentCornerRadius: CGFloat = AuraDesignMetrics.cardCornerRadius
    private var currentCardSize: CGSize = AuraDesignMetrics.homeShelfCardSize
    private var currentResolvedArtworkState: AuraArtworkResolvedState?
    private var lastShadowPathBounds: CGRect = .zero
    private var lastShadowPathRadius: CGFloat = -1

    var onSelect: (() -> Void)?
    var onPlayPause: (() -> Void)?
    var onFocusChanged: ((Bool) -> Void)?
    var onResolvedArtworkState: ((AuraArtworkResolvedState) -> Void)?
    var onContextMenuActions: (() -> [AuraCardMenuAction])? {
        didSet {
            updateContextMenuInteraction()
        }
    }

    override var isHighlighted: Bool {
        didSet {
            guard oldValue != isHighlighted else { return }
            let targetTransform = isHighlighted
                ? CGAffineTransform(scaleX: 0.97, y: 0.97)
                : .identity
            if UIAccessibility.isReduceMotionEnabled {
                transform = targetTransform
            } else {
                UIView.animate(
                    withDuration: 0.14,
                    delay: 0,
                    options: [.beginFromCurrentState, .curveEaseOut, .allowUserInteraction]
                ) {
                    self.transform = targetTransform
                }
            }
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupHierarchy()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        imageLoadTask?.cancel()
        logoLoadTask?.cancel()
    }

    private func setupHierarchy() {
        backgroundColor = .clear
        clipsToBounds = false
        isUserInteractionEnabled = true
        isAccessibilityElement = true
        accessibilityTraits = .button

        addTarget(self, action: #selector(handlePrimaryAction), for: .primaryActionTriggered)

        posterImageView.translatesAutoresizingMaskIntoConstraints = false
        posterImageView.backgroundColor = .clear
        posterImageView.contentMode = .scaleToFill
        posterImageView.clipsToBounds = false
        posterImageView.layer.cornerCurve = .continuous
        posterImageView.adjustsImageWhenAncestorFocused = true
        posterImageView.masksFocusEffectToContents = true
        posterImageView.isUserInteractionEnabled = false
        addSubview(posterImageView)

        NSLayoutConstraint.activate([
            posterImageView.leadingAnchor.constraint(equalTo: leadingAnchor),
            posterImageView.trailingAnchor.constraint(equalTo: trailingAnchor),
            posterImageView.topAnchor.constraint(equalTo: topAnchor),
            posterImageView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])

        let hostOverlay = posterImageView.overlayContentView
        hostOverlay.clipsToBounds = false
        hostOverlay.isUserInteractionEnabled = false

        overlayClipContainer.translatesAutoresizingMaskIntoConstraints = false
        overlayClipContainer.backgroundColor = .clear
        overlayClipContainer.clipsToBounds = true
        overlayClipContainer.layer.cornerCurve = .continuous
        overlayClipContainer.isUserInteractionEnabled = false
        hostOverlay.addSubview(overlayClipContainer)

        NSLayoutConstraint.activate([
            overlayClipContainer.leadingAnchor.constraint(equalTo: hostOverlay.leadingAnchor),
            overlayClipContainer.trailingAnchor.constraint(equalTo: hostOverlay.trailingAnchor),
            overlayClipContainer.topAnchor.constraint(equalTo: hostOverlay.topAnchor),
            overlayClipContainer.bottomAnchor.constraint(equalTo: hostOverlay.bottomAnchor)
        ])

        // Hardware-accelerated deep-charcoal skeleton shimmer (#12151C <-> #191D26) while uncached artwork loads
        shimmerLayer.colors = [
            UIColor(red: 18.0 / 255.0, green: 21.0 / 255.0, blue: 28.0 / 255.0, alpha: 1.0).cgColor,
            UIColor(red: 25.0 / 255.0, green: 29.0 / 255.0, blue: 38.0 / 255.0, alpha: 1.0).cgColor,
            UIColor(red: 18.0 / 255.0, green: 21.0 / 255.0, blue: 28.0 / 255.0, alpha: 1.0).cgColor
        ]
        shimmerLayer.locations = [-0.5, 0.0, 0.5]
        shimmerLayer.startPoint = CGPoint(x: 0.0, y: 0.35)
        shimmerLayer.endPoint = CGPoint(x: 1.0, y: 0.65)
        shimmerLayer.isHidden = true
        overlayClipContainer.layer.addSublayer(shimmerLayer)

        // Bottom dark scrim gradient for inset Continue Watching title / Episode progress
        bottomScrimLayer.colors = [
            UIColor.clear.cgColor,
            UIColor.black.withAlphaComponent(0.45).cgColor,
            UIColor.black.withAlphaComponent(0.84).cgColor
        ]
        bottomScrimLayer.locations = [0.42, 0.72, 1.0]
        bottomScrimLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        bottomScrimLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        bottomScrimLayer.isHidden = true
        overlayClipContainer.layer.addSublayer(bottomScrimLayer)

        // Genuine UIVisualEffectView(.dark) Spoiler Shield overlay
        spoilerBlurView.translatesAutoresizingMaskIntoConstraints = false
        spoilerBlurView.isHidden = true
        spoilerBlurView.isUserInteractionEnabled = false
        overlayClipContainer.addSubview(spoilerBlurView)
        NSLayoutConstraint.activate([
            spoilerBlurView.leadingAnchor.constraint(equalTo: overlayClipContainer.leadingAnchor),
            spoilerBlurView.trailingAnchor.constraint(equalTo: overlayClipContainer.trailingAnchor),
            spoilerBlurView.topAnchor.constraint(equalTo: overlayClipContainer.topAnchor),
            spoilerBlurView.bottomAnchor.constraint(equalTo: overlayClipContainer.bottomAnchor)
        ])

        spoilerPillView.translatesAutoresizingMaskIntoConstraints = false
        spoilerPillView.backgroundColor = UIColor.white.withAlphaComponent(0.14)
        spoilerPillView.layer.cornerRadius = 18
        spoilerPillView.layer.cornerCurve = .continuous
        spoilerBlurView.contentView.addSubview(spoilerPillView)

        let spoilerStack = UIStackView()
        spoilerStack.translatesAutoresizingMaskIntoConstraints = false
        spoilerStack.axis = .horizontal
        spoilerStack.alignment = .center
        spoilerStack.spacing = 8

        let eyeConfig = UIImage.SymbolConfiguration(pointSize: 18, weight: .semibold)
        spoilerIconView.image = UIImage(systemName: "eye.slash.fill", withConfiguration: eyeConfig)?
            .withTintColor(UIColor.white.withAlphaComponent(0.92), renderingMode: .alwaysOriginal)
        spoilerLabel.text = "Spoiler Shield"
        spoilerLabel.font = UIFontMetrics(forTextStyle: .caption2).scaledFont(
            for: UIFont.systemFont(ofSize: 18, weight: .semibold)
        )
        spoilerLabel.adjustsFontForContentSizeCategory = true
        spoilerLabel.textColor = UIColor.white.withAlphaComponent(0.92)
        spoilerStack.addArrangedSubview(spoilerIconView)
        spoilerStack.addArrangedSubview(spoilerLabel)
        spoilerPillView.addSubview(spoilerStack)

        NSLayoutConstraint.activate([
            spoilerPillView.centerXAnchor.constraint(equalTo: spoilerBlurView.contentView.centerXAnchor),
            spoilerPillView.centerYAnchor.constraint(equalTo: spoilerBlurView.contentView.centerYAnchor),
            spoilerStack.leadingAnchor.constraint(equalTo: spoilerPillView.leadingAnchor, constant: 14),
            spoilerStack.trailingAnchor.constraint(equalTo: spoilerPillView.trailingAnchor, constant: -14),
            spoilerStack.topAnchor.constraint(equalTo: spoilerPillView.topAnchor, constant: 8),
            spoilerStack.bottomAnchor.constraint(equalTo: spoilerPillView.bottomAnchor, constant: -8)
        ])

        // Inset title & progress bar stack
        insetStackView.translatesAutoresizingMaskIntoConstraints = false
        insetStackView.axis = .vertical
        insetStackView.alignment = .fill
        insetStackView.spacing = 8
        insetStackView.isHidden = true
        overlayClipContainer.addSubview(insetStackView)

        insetTitleLabel.font = UIFontMetrics(forTextStyle: .caption2).scaledFont(
            for: UIFont.systemFont(ofSize: 18, weight: .semibold)
        )
        insetTitleLabel.adjustsFontForContentSizeCategory = true
        insetTitleLabel.textColor = .white
        insetTitleLabel.numberOfLines = 1
        insetTitleLabel.lineBreakMode = .byTruncatingTail
        insetTitleLabel.layer.shadowColor = UIColor.black.cgColor
        insetTitleLabel.layer.shadowOpacity = 0.55
        insetTitleLabel.layer.shadowRadius = 2
        insetTitleLabel.layer.shadowOffset = CGSize(width: 0, height: 1)

        progressTrackView.translatesAutoresizingMaskIntoConstraints = false
        progressTrackView.backgroundColor = UIColor.white.withAlphaComponent(0.28)
        progressTrackView.layer.cornerRadius = 2.5
        progressTrackView.clipsToBounds = true
        progressTrackView.heightAnchor.constraint(equalToConstant: 5).isActive = true

        progressFillView.translatesAutoresizingMaskIntoConstraints = false
        progressFillView.backgroundColor = UIColor.white.withAlphaComponent(0.96)
        progressFillView.layer.cornerRadius = 2.5
        progressTrackView.addSubview(progressFillView)

        let fillWidth = progressFillView.widthAnchor.constraint(equalToConstant: 8)
        progressFillWidthConstraint = fillWidth
        NSLayoutConstraint.activate([
            progressFillView.leadingAnchor.constraint(equalTo: progressTrackView.leadingAnchor),
            progressFillView.topAnchor.constraint(equalTo: progressTrackView.topAnchor),
            progressFillView.bottomAnchor.constraint(equalTo: progressTrackView.bottomAnchor),
            fillWidth
        ])

        insetStackView.addArrangedSubview(insetTitleLabel)
        insetStackView.addArrangedSubview(progressTrackView)

        NSLayoutConstraint.activate([
            insetStackView.leadingAnchor.constraint(equalTo: overlayClipContainer.leadingAnchor, constant: 16),
            insetStackView.trailingAnchor.constraint(equalTo: overlayClipContainer.trailingAnchor, constant: -16),
            insetStackView.bottomAnchor.constraint(equalTo: overlayClipContainer.bottomAnchor, constant: -14)
        ])

        // Top-leading pill badge ("New Episode", "This Film")
        topLeadingBadgeContainer.translatesAutoresizingMaskIntoConstraints = false
        topLeadingBadgeContainer.backgroundColor = UIColor.white.withAlphaComponent(0.94)
        topLeadingBadgeContainer.layer.cornerRadius = 15
        topLeadingBadgeContainer.layer.cornerCurve = .continuous
        topLeadingBadgeContainer.isHidden = true
        overlayClipContainer.addSubview(topLeadingBadgeContainer)

        topLeadingBadgeLabel.translatesAutoresizingMaskIntoConstraints = false
        topLeadingBadgeLabel.font = UIFontMetrics(forTextStyle: .caption2).scaledFont(
            for: UIFont.systemFont(ofSize: 18, weight: .bold)
        )
        topLeadingBadgeLabel.adjustsFontForContentSizeCategory = true
        topLeadingBadgeLabel.textColor = .black
        topLeadingBadgeContainer.addSubview(topLeadingBadgeLabel)

        NSLayoutConstraint.activate([
            topLeadingBadgeContainer.leadingAnchor.constraint(equalTo: overlayClipContainer.leadingAnchor, constant: 10),
            topLeadingBadgeContainer.topAnchor.constraint(equalTo: overlayClipContainer.topAnchor, constant: 10),
            topLeadingBadgeLabel.leadingAnchor.constraint(equalTo: topLeadingBadgeContainer.leadingAnchor, constant: 12),
            topLeadingBadgeLabel.trailingAnchor.constraint(equalTo: topLeadingBadgeContainer.trailingAnchor, constant: -12),
            topLeadingBadgeLabel.topAnchor.constraint(equalTo: topLeadingBadgeContainer.topAnchor, constant: 4),
            topLeadingBadgeLabel.bottomAnchor.constraint(equalTo: topLeadingBadgeContainer.bottomAnchor, constant: -4)
        ])

        // Top-trailing watched checkmark circle
        watchedBadgeContainer.translatesAutoresizingMaskIntoConstraints = false
        watchedBadgeContainer.backgroundColor = UIColor.black.withAlphaComponent(0.65)
        watchedBadgeContainer.layer.cornerRadius = 16
        watchedBadgeContainer.isHidden = true
        overlayClipContainer.addSubview(watchedBadgeContainer)

        let checkConfig = UIImage.SymbolConfiguration(pointSize: 18, weight: .bold)
        watchedIconView.translatesAutoresizingMaskIntoConstraints = false
        watchedIconView.image = UIImage(systemName: AuraSymbols.watchedFill, withConfiguration: checkConfig)?
            .withTintColor(.white, renderingMode: .alwaysOriginal)
        watchedBadgeContainer.addSubview(watchedIconView)

        NSLayoutConstraint.activate([
            watchedBadgeContainer.trailingAnchor.constraint(equalTo: overlayClipContainer.trailingAnchor, constant: -10),
            watchedBadgeContainer.topAnchor.constraint(equalTo: overlayClipContainer.topAnchor, constant: 10),
            watchedBadgeContainer.widthAnchor.constraint(equalToConstant: 32),
            watchedBadgeContainer.heightAnchor.constraint(equalToConstant: 32),
            watchedIconView.centerXAnchor.constraint(equalTo: watchedBadgeContainer.centerXAnchor),
            watchedIconView.centerYAnchor.constraint(equalTo: watchedBadgeContainer.centerYAnchor)
        ])

        // Centered play icon circle shown when episode card is focused
        focusPlayContainer.translatesAutoresizingMaskIntoConstraints = false
        focusPlayContainer.backgroundColor = UIColor.black.withAlphaComponent(0.56)
        focusPlayContainer.layer.cornerRadius = 24
        focusPlayContainer.alpha = 0
        focusPlayContainer.isHidden = true
        overlayClipContainer.addSubview(focusPlayContainer)

        let playConfig = UIImage.SymbolConfiguration(pointSize: 18, weight: .bold)
        focusPlayIconView.translatesAutoresizingMaskIntoConstraints = false
        focusPlayIconView.image = UIImage(systemName: AuraSymbols.play, withConfiguration: playConfig)?
            .withTintColor(.white, renderingMode: .alwaysOriginal)
        focusPlayContainer.addSubview(focusPlayIconView)

        NSLayoutConstraint.activate([
            focusPlayContainer.centerXAnchor.constraint(equalTo: overlayClipContainer.centerXAnchor),
            focusPlayContainer.centerYAnchor.constraint(equalTo: overlayClipContainer.centerYAnchor),
            focusPlayContainer.widthAnchor.constraint(equalToConstant: 48),
            focusPlayContainer.heightAnchor.constraint(equalToConstant: 48),
            focusPlayIconView.centerXAnchor.constraint(equalTo: focusPlayContainer.centerXAnchor, constant: 1),
            focusPlayIconView.centerYAnchor.constraint(equalTo: focusPlayContainer.centerYAnchor)
        ])

        // Crisp bottom-leading official ClearLogo overlay for 16:9 landscape artwork cards
        logoImageView.translatesAutoresizingMaskIntoConstraints = false
        logoImageView.contentMode = .scaleAspectFit
        logoImageView.clipsToBounds = true
        logoImageView.isHidden = true
        logoImageView.isUserInteractionEnabled = false
        logoImageView.layer.shadowColor = UIColor.black.cgColor
        logoImageView.layer.shadowOpacity = 0.65
        logoImageView.layer.shadowRadius = 6
        logoImageView.layer.shadowOffset = CGSize(width: 0, height: 2)
        overlayClipContainer.addSubview(logoImageView)

        let maxW = logoImageView.widthAnchor.constraint(lessThanOrEqualToConstant: 180)
        let maxH = logoImageView.heightAnchor.constraint(lessThanOrEqualToConstant: 60)
        logoMaxWidthConstraint = maxW
        logoMaxHeightConstraint = maxH
        NSLayoutConstraint.activate([
            logoImageView.leadingAnchor.constraint(equalTo: overlayClipContainer.leadingAnchor, constant: 14),
            logoImageView.bottomAnchor.constraint(equalTo: overlayClipContainer.bottomAnchor, constant: -12),
            maxW,
            maxH
        ])
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shimmerLayer.frame = overlayClipContainer.bounds
        bottomScrimLayer.frame = overlayClipContainer.bounds
        if bounds != lastShadowPathBounds || currentCornerRadius != lastShadowPathRadius {
            lastShadowPathBounds = bounds
            lastShadowPathRadius = currentCornerRadius
            if bounds.width > 0 && bounds.height > 0 {
                layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: currentCornerRadius).cgPath
            }
        }
        CATransaction.commit()
        updateProgressFillWidth()
    }

    private func setSkeletonShimmerActive(_ active: Bool) {
        guard active != isShimmerActive else { return }
        isShimmerActive = active
        if active {
            shimmerLayer.isHidden = false
            shimmerLayer.removeAnimation(forKey: "auraSkeletonShimmer")
            if !UIAccessibility.isReduceMotionEnabled {
                let anim = CABasicAnimation(keyPath: "locations")
                anim.fromValue = [-0.6, -0.1, 0.4]
                anim.toValue = [0.6, 1.1, 1.6]
                anim.duration = 1.35
                anim.repeatCount = .infinity
                anim.isRemovedOnCompletion = false
                shimmerLayer.add(anim, forKey: "auraSkeletonShimmer")
            }
        } else {
            shimmerLayer.removeAnimation(forKey: "auraSkeletonShimmer")
            shimmerLayer.isHidden = true
        }
    }

    @objc private func handlePrimaryAction() {
        onSelect?()
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if isFocused, presses.contains(where: { $0.type == .playPause }), let onPlayPause {
            onPlayPause()
            return
        }
        let pressedLeft = isFocused && presses.contains(where: { $0.type == .leftArrow })
        let startGeneration = pressedLeft ? AuraNavigationMemory.shared.focusMoveGeneration : 0
        super.pressesBegan(presses, with: event)
        if pressedLeft {
            DispatchQueue.main.async { [weak self] in
                guard let self,
                      self.isFocused,
                      self.window != nil,
                      AuraNavigationMemory.shared.focusMoveGeneration == startGeneration else {
                    return
                }
                AuraNavigationMemory.shared.requestOpenSidebar()
            }
        }
    }

    private func updateContextMenuInteraction() {
        if onContextMenuActions != nil {
            if contextMenuInteractionRef == nil {
                let interaction = UIContextMenuInteraction(delegate: self)
                addInteraction(interaction)
                contextMenuInteractionRef = interaction
            }
        } else if let existing = contextMenuInteractionRef {
            removeInteraction(existing)
            contextMenuInteractionRef = nil
        }
    }

    override func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        configurationForMenuAtLocation location: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard let actions = onContextMenuActions?(), !actions.isEmpty else { return nil }
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in
            func makeElement(from action: AuraCardMenuAction) -> UIMenuElement {
                let icon = action.systemImage.isEmpty ? nil : UIImage(systemName: action.systemImage)
                if let children = action.children, !children.isEmpty {
                    return UIMenu(
                        title: action.title,
                        image: icon,
                        children: children.map { child in makeElement(from: child) }
                    )
                }
                return UIAction(
                    title: action.title,
                    image: icon,
                    attributes: action.isDestructive ? .destructive : [],
                    state: action.isSelected ? .on : .off
                ) { _ in
                    action.handler()
                }
            }
            return UIMenu(title: "", children: actions.map { action in makeElement(from: action) })
        }
    }

    override func didUpdateFocus(
        in context: UIFocusUpdateContext,
        with coordinator: UIFocusAnimationCoordinator
    ) {
        super.didUpdateFocus(in: context, with: coordinator)
        let focusedNow = isFocused
        onFocusChanged?(focusedNow)

        let showPlay = focusedNow && currentOverlaySpec.showPlayIconOnFocus && !currentOverlaySpec.spoilerBlurActive
        let showSpoiler = currentOverlaySpec.spoilerBlurActive && !focusedNow

        coordinator.addCoordinatedAnimations {
            self.overlayClipContainer.layer.borderWidth = 0.0
            self.overlayClipContainer.layer.borderColor = UIColor.clear.cgColor
            self.layer.masksToBounds = false
            self.layer.shadowColor = UIColor.black.cgColor
            self.layer.shadowOpacity = focusedNow ? 0.55 : 0.0
            self.layer.shadowRadius = focusedNow ? 24 : 0
            self.layer.shadowOffset = CGSize(width: 0, height: 14)
            self.focusPlayContainer.isHidden = !showPlay && self.focusPlayContainer.alpha < 0.01
            self.focusPlayContainer.alpha = showPlay ? 1.0 : 0.0
            self.spoilerBlurView.isHidden = false
            self.spoilerBlurView.alpha = showSpoiler ? 1.0 : 0.0
            self.superview?.layoutIfNeeded()
        } completion: {
            self.focusPlayContainer.isHidden = !showPlay
            self.spoilerBlurView.isHidden = !showSpoiler
        }
    }

    func prepareForReuse() {
        imageLoadTask?.cancel()
        imageLoadTask = nil
        logoLoadTask?.cancel()
        logoLoadTask = nil
        currentRequestKey = ""
        currentLogoRequestKey = ""
        currentResolvedArtworkState = nil
        logoImageView.image = nil
        logoImageView.isHidden = true
        setSkeletonShimmerActive(false)
        transform = .identity
        onSelect = nil
        onPlayPause = nil
        onFocusChanged = nil
        onResolvedArtworkState = nil
        onContextMenuActions = nil
    }

    func configure(
        item: AuraParallaxCardItem,
        cardSize: CGSize,
        cornerRadius: CGFloat,
        displayScale: CGFloat
    ) {
        currentCardSize = cardSize
        currentCornerRadius = cornerRadius
        currentOverlaySpec = item.overlaySpec

        accessibilityIdentifier = item.accessibilityId
        accessibilityLabel = item.accessibilityLabel
        accessibilityValue = item.accessibilityValue
        accessibilityHint = item.accessibilityHint

        posterImageView.layer.cornerRadius = cornerRadius
        overlayClipContainer.layer.cornerRadius = cornerRadius

        // Configure overlays
        let spec = item.overlaySpec
        let hasInsetTitle = (spec.insetBottomScrimTitle?.isEmpty == false)
        let hasProgress = (spec.progress ?? 0) > 0 && (spec.progress ?? 0) < 0.90
        let hasLogoOverlay = !hasInsetTitle && !hasProgress && ((item.logoPath?.isEmpty == false) || (item.logoMediaType != nil && (item.logoTmdbId ?? 0) > 0))
        bottomScrimLayer.isHidden = !(hasInsetTitle || hasProgress || (hasLogoOverlay && logoImageView.image != nil))
        insetStackView.isHidden = !(hasInsetTitle || hasProgress)
        insetTitleLabel.isHidden = !hasInsetTitle
        insetTitleLabel.text = spec.insetBottomScrimTitle
        progressTrackView.isHidden = !hasProgress
        updateProgressFillWidth()
        configureLogoOverlay(for: item, cardSize: cardSize, displayScale: displayScale, enabled: hasLogoOverlay)

        if let badge = spec.topLeadingBadge, !badge.isEmpty {
            topLeadingBadgeLabel.text = badge
            topLeadingBadgeContainer.isHidden = false
        } else {
            topLeadingBadgeContainer.isHidden = true
        }

        watchedBadgeContainer.isHidden = !spec.isWatched

        let showPlay = isFocused && spec.showPlayIconOnFocus && !spec.spoilerBlurActive
        focusPlayContainer.isHidden = !showPlay
        focusPlayContainer.alpha = showPlay ? 1.0 : 0.0

        let showSpoiler = spec.spoilerBlurActive && !isFocused
        spoilerBlurView.isHidden = !showSpoiler
        spoilerBlurView.alpha = showSpoiler ? 1.0 : 0.0

        // Resolve artwork synchronously from cache if warm, else load asynchronously
        let revisionStore = AuraArtworkRevisionStore.shared
        let requests: [AuraArtworkRequest] = item.candidateURLs.map { url in
            let rev = revisionStore.effectiveRevisionToken(for: url.absoluteString, explicit: nil)
            return AuraArtworkRequest.make(
                url: url,
                role: item.role,
                logicalSize: cardSize,
                displayScale: displayScale,
                cropMode: .none,
                revisionToken: rev
            )
        }

        let newKey: String = {
            if requests.isEmpty {
                return "empty|\(Int(cardSize.width))x\(Int(cardSize.height))|\(item.placeholderIcon)"
            }
            let part = requests.map(\.memoryCacheKey).joined(separator: ",")
            return "\(part)|\(Int(cardSize.width.rounded()))x\(Int(cardSize.height.rounded()))|r\(Int(cornerRadius.rounded()))|\(item.cropAlignment.rawValue)|@\(Int(max(displayScale, 1.0).rounded()))"
        }()

        guard newKey != currentRequestKey else {
            if let existing = currentResolvedArtworkState {
                onResolvedArtworkState?(existing)
            }
            return
        }
        currentRequestKey = newKey
        currentResolvedArtworkState = nil
        imageLoadTask?.cancel()
        imageLoadTask = nil

        for (candidateIndex, req) in requests.enumerated() {
            let renderKey = AuraParallaxCardImageCache.shared.cacheKey(
                sourceIdentity: req.memoryCacheKey,
                size: cardSize,
                cornerRadius: cornerRadius,
                alignment: item.cropAlignment,
                displayScale: displayScale
            )
            if let hit = AuraParallaxCardImageCache.shared.cachedImage(for: renderKey) {
                setSkeletonShimmerActive(false)
                posterImageView.image = hit
                let resolvedState = AuraArtworkResolvedState(
                    presentationIdentity: item.id,
                    resolvedURL: req.url,
                    candidateIndex: candidateIndex,
                    isProvisional: false,
                    isFinal: true,
                    isExhausted: false
                )
                currentResolvedArtworkState = resolvedState
                onResolvedArtworkState?(resolvedState)
                return
            }
        }

        posterImageView.image = AuraParallaxCardImageCache.shared.placeholderImage(
            size: cardSize,
            cornerRadius: cornerRadius,
            iconName: item.placeholderIcon,
            displayScale: displayScale
        )
        setSkeletonShimmerActive(!item.candidateURLs.isEmpty)

        guard !item.candidateURLs.isEmpty else { return }
        let expectedKey = newKey
        let itemId = item.id
        let targetSize = cardSize
        let targetRadius = cornerRadius
        let targetAlignment = item.cropAlignment
        let candidates = item.candidateURLs
        let role = item.role

        imageLoadTask = Task { @MainActor [weak self] in
            AuraImageCache.shared.updateDisplayScale(displayScale)
            let resolved = await AuraImageLoadResolver.resolveOrderedWithProvisional(
                candidates: candidates,
                warmLookup: { candidate in
                    let rev = AuraArtworkRevisionStore.shared.effectiveRevisionToken(for: candidate.absoluteString, explicit: nil)
                    let req = AuraArtworkRequest.make(
                        url: candidate,
                        role: role,
                        logicalSize: targetSize,
                        displayScale: displayScale,
                        cropMode: .none,
                        revisionToken: rev
                    )
                    return AuraImageCache.shared.cachedUIImage(for: req, markPresentationAccess: true)
                },
                asyncLoader: { candidate in
                    let rev = AuraArtworkRevisionStore.shared.effectiveRevisionToken(for: candidate.absoluteString, explicit: nil)
                    let req = AuraArtworkRequest.make(
                        url: candidate,
                        role: role,
                        logicalSize: targetSize,
                        displayScale: displayScale,
                        cropMode: .none,
                        revisionToken: rev
                    )
                    return await AuraImageCache.shared.loadUIImage(for: req, isPrefetch: false)
                },
                onProvisional: { [weak self] provisionalURL, _, provisionalImage in
                    guard let self, self.currentRequestKey == expectedKey else { return }
                    let rev = AuraArtworkRevisionStore.shared.effectiveRevisionToken(for: provisionalURL.absoluteString, explicit: nil)
                    let req = AuraArtworkRequest.make(
                        url: provisionalURL,
                        role: role,
                        logicalSize: targetSize,
                        displayScale: displayScale,
                        cropMode: .none,
                        revisionToken: rev
                    )
                    let renderKey = AuraParallaxCardImageCache.shared.cacheKey(
                        sourceIdentity: req.memoryCacheKey,
                        size: targetSize,
                        cornerRadius: targetRadius,
                        alignment: targetAlignment,
                        displayScale: displayScale
                    )
                    let rounded = AuraParallaxCardImageCache.shared.cachedImage(for: renderKey)
                        ?? AuraParallaxCardImageCache.shared.renderAndCache(
                            source: provisionalImage,
                            cacheKey: renderKey,
                            size: targetSize,
                            cornerRadius: targetRadius,
                            alignment: targetAlignment,
                            displayScale: displayScale
                        )
                    self.posterImageView.image = rounded
                }
            )

            guard !Task.isCancelled, let self, self.currentRequestKey == expectedKey, let resolved else { return }
            let rev = AuraArtworkRevisionStore.shared.effectiveRevisionToken(for: resolved.url.absoluteString, explicit: nil)
            let req = AuraArtworkRequest.make(
                url: resolved.url,
                role: role,
                logicalSize: targetSize,
                displayScale: displayScale,
                cropMode: .none,
                revisionToken: rev
            )
            let renderKey = AuraParallaxCardImageCache.shared.cacheKey(
                sourceIdentity: req.memoryCacheKey,
                size: targetSize,
                cornerRadius: targetRadius,
                alignment: targetAlignment,
                displayScale: displayScale
            )
            let rounded: UIImage
            if let hit = AuraParallaxCardImageCache.shared.cachedImage(for: renderKey) {
                rounded = hit
            } else {
                rounded = await Task.detached(priority: .userInitiated) {
                    AuraParallaxCardImageCache.shared.renderAndCache(
                        source: resolved.image,
                        cacheKey: renderKey,
                        size: targetSize,
                        cornerRadius: targetRadius,
                        alignment: targetAlignment,
                        displayScale: displayScale
                    )
                }.value
            }
            guard !Task.isCancelled, self.currentRequestKey == expectedKey else { return }
            let resolvedState = AuraArtworkResolvedState(
                presentationIdentity: itemId,
                resolvedURL: resolved.url,
                candidateIndex: resolved.index,
                isProvisional: false,
                isFinal: true,
                isExhausted: false
            )
            self.currentResolvedArtworkState = resolvedState
            self.onResolvedArtworkState?(resolvedState)
            self.setSkeletonShimmerActive(false)
            if resolved.fromMemory || UIAccessibility.isReduceMotionEnabled {
                self.posterImageView.image = rounded
            } else {
                UIView.transition(
                    with: self.posterImageView,
                    duration: 0.15,
                    options: [.transitionCrossDissolve, .allowUserInteraction, .beginFromCurrentState]
                ) {
                    self.posterImageView.image = rounded
                }
            }
        }
    }

    private func configureLogoOverlay(
        for item: AuraParallaxCardItem,
        cardSize: CGSize,
        displayScale: CGFloat,
        enabled: Bool
    ) {
        let maxW = min(cardSize.width * 0.56, 220)
        let maxH = min(cardSize.height * 0.34, 72)
        if logoMaxWidthConstraint?.constant != maxW {
            logoMaxWidthConstraint?.constant = maxW
        }
        if logoMaxHeightConstraint?.constant != maxH {
            logoMaxHeightConstraint?.constant = maxH
        }

        guard enabled else {
            logoLoadTask?.cancel()
            logoLoadTask = nil
            currentLogoRequestKey = ""
            logoImageView.image = nil
            logoImageView.isHidden = true
            return
        }

        let explicitPath = item.logoPath?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let logoKey = "\(explicitPath)|\(item.logoMediaType ?? ""):\(item.logoTmdbId ?? 0)|\(Int(maxW))x\(Int(maxH))"
        guard logoKey != currentLogoRequestKey else { return }
        currentLogoRequestKey = logoKey
        logoLoadTask?.cancel()
        logoLoadTask = nil
        logoImageView.image = nil
        logoImageView.isHidden = true

        let targetSize = CGSize(width: maxW, height: maxH)
        let expectedKey = logoKey

        if !explicitPath.isEmpty,
           let directURL = AuraArtworkURLBuilder.primaryURL(path: explicitPath, role: .compactTitleLogo) {
            let rev = AuraArtworkRevisionStore.shared.effectiveRevisionToken(for: directURL.absoluteString, explicit: nil)
            let req = AuraArtworkRequest.make(
                url: directURL,
                role: .compactTitleLogo,
                logicalSize: targetSize,
                displayScale: displayScale,
                cropMode: .none,
                revisionToken: rev
            )
            if let warm = AuraImageCache.shared.cachedUIImage(for: req, markPresentationAccess: true) {
                logoImageView.image = warm
                logoImageView.isHidden = false
                bottomScrimLayer.isHidden = false
                return
            }
        }

        let mediaType = item.logoMediaType
        let tmdbId = item.logoTmdbId
        logoLoadTask = Task { @MainActor [weak self] in
            var resolvedPath = explicitPath.isEmpty ? nil : explicitPath
            if resolvedPath == nil, let mediaType, let tmdbId, tmdbId > 0 {
                resolvedPath = await TMDBService.shared.fetchBestLogoPath(mediaType: mediaType, id: tmdbId)
            }
            guard !Task.isCancelled,
                  let self,
                  self.currentLogoRequestKey == expectedKey,
                  let path = resolvedPath, !path.isEmpty,
                  let url = AuraArtworkURLBuilder.primaryURL(path: path, role: .compactTitleLogo) else {
                return
            }
            let rev = AuraArtworkRevisionStore.shared.effectiveRevisionToken(for: url.absoluteString, explicit: nil)
            let req = AuraArtworkRequest.make(
                url: url,
                role: .compactTitleLogo,
                logicalSize: targetSize,
                displayScale: displayScale,
                cropMode: .none,
                revisionToken: rev
            )
            let loaded: UIImage?
            if let warm = AuraImageCache.shared.cachedUIImage(for: req, markPresentationAccess: true) {
                loaded = warm
            } else {
                loaded = await AuraImageCache.shared.loadUIImage(for: req, isPrefetch: false)
            }
            guard !Task.isCancelled,
                  self.currentLogoRequestKey == expectedKey,
                  let loaded else {
                return
            }
            self.logoImageView.image = loaded
            self.logoImageView.isHidden = false
            self.bottomScrimLayer.isHidden = false
        }
    }

    private func updateProgressFillWidth() {
        guard let progress = currentOverlaySpec.progress, progress > 0 else { return }
        let trackWidth = max(currentCardSize.width - 32, 16)
        progressFillWidthConstraint?.constant = max(trackWidth * min(progress, 1.0), 8)
    }
}

/// Hosts `AuraParallaxCardControl` alongside optional external caption labels anchored directly
/// to `cardControl.posterImageView.focusedFrameGuide.bottomAnchor` so captions move in hardware
/// lockstep with tvOS 3D parallax elevation (zero fake `.offset(y:)` shifts).
@MainActor
final class AuraParallaxCaptionHostView: UIView {
    let cardControl = AuraParallaxCardControl(type: .custom)
    private let captionStackView = UIStackView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()

    private var cardWidthConstraint: NSLayoutConstraint?
    private var cardHeightConstraint: NSLayoutConstraint?
    private var lastTitle: String?
    private var lastSubtitle: String?
    private var showCaptionOnlyWhenFocused: Bool = false

    var onFocusChanged: ((Bool) -> Void)?

    override var preferredFocusEnvironments: [UIFocusEnvironment] {
        [cardControl]
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        clipsToBounds = false
        isUserInteractionEnabled = true

        cardControl.translatesAutoresizingMaskIntoConstraints = false
        addSubview(cardControl)

        let w = cardControl.widthAnchor.constraint(equalToConstant: AuraDesignMetrics.homeShelfCardSize.width)
        let h = cardControl.heightAnchor.constraint(equalToConstant: AuraDesignMetrics.homeShelfCardSize.height)
        cardWidthConstraint = w
        cardHeightConstraint = h

        captionStackView.translatesAutoresizingMaskIntoConstraints = false
        captionStackView.axis = .vertical
        captionStackView.alignment = .leading
        captionStackView.spacing = 4
        captionStackView.isUserInteractionEnabled = false
        addSubview(captionStackView)

        titleLabel.font = UIFontMetrics(forTextStyle: .caption2).scaledFont(
            for: UIFont.systemFont(ofSize: 21, weight: .semibold)
        )
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = UIColor.white.withAlphaComponent(0.92)
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail

        subtitleLabel.font = UIFontMetrics(forTextStyle: .caption2).scaledFont(
            for: UIFont.monospacedDigitSystemFont(ofSize: 18, weight: .medium)
        )
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = UIColor(white: 0.64, alpha: 1.0)
        subtitleLabel.numberOfLines = 1
        subtitleLabel.lineBreakMode = .byTruncatingTail

        captionStackView.addArrangedSubview(titleLabel)
        captionStackView.addArrangedSubview(subtitleLabel)

        NSLayoutConstraint.activate([
            cardControl.topAnchor.constraint(equalTo: topAnchor),
            cardControl.leadingAnchor.constraint(equalTo: leadingAnchor),
            w,
            h,
            // Hardware-synchronized caption anchor pinned directly to UIImageView.focusedFrameGuide!
            captionStackView.topAnchor.constraint(
                equalTo: cardControl.posterImageView.focusedFrameGuide.bottomAnchor,
                constant: 12
            ),
            captionStackView.leadingAnchor.constraint(equalTo: cardControl.leadingAnchor),
            captionStackView.trailingAnchor.constraint(equalTo: cardControl.trailingAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func prepareForReuse() {
        cardControl.prepareForReuse()
        onFocusChanged = nil
    }

    func configure(
        item: AuraParallaxCardItem,
        cardSize: CGSize,
        cornerRadius: CGFloat,
        displayScale: CGFloat,
        onSelect: @escaping () -> Void,
        onPlayPause: (() -> Void)? = nil,
        onFocusChanged: ((Bool) -> Void)?,
        onContextMenuActions: (() -> [AuraCardMenuAction])?,
        onResolvedArtworkState: ((AuraArtworkResolvedState) -> Void)? = nil
    ) {
        if cardWidthConstraint?.constant != cardSize.width {
            cardWidthConstraint?.constant = cardSize.width
        }
        if cardHeightConstraint?.constant != cardSize.height {
            cardHeightConstraint?.constant = cardSize.height
        }

        self.showCaptionOnlyWhenFocused = item.showCaptionOnlyWhenFocused
        self.onFocusChanged = onFocusChanged
        cardControl.onSelect = onSelect
        cardControl.onPlayPause = onPlayPause
        cardControl.onResolvedArtworkState = onResolvedArtworkState
        cardControl.onContextMenuActions = onContextMenuActions
        cardControl.onFocusChanged = { [weak self] focused in
            guard let self else { return }
            self.titleLabel.textColor = focused ? .white : UIColor.white.withAlphaComponent(0.92)
            if self.showCaptionOnlyWhenFocused {
                let targetAlpha: CGFloat = focused ? 1.0 : 0.0
                if UIAccessibility.isReduceMotionEnabled {
                    self.captionStackView.alpha = targetAlpha
                } else {
                    UIView.animate(withDuration: 0.16, delay: 0, options: [.beginFromCurrentState, .curveEaseOut]) {
                        self.captionStackView.alpha = targetAlpha
                    }
                }
            }
            self.onFocusChanged?(focused)
        }
        cardControl.configure(
            item: item,
            cardSize: cardSize,
            cornerRadius: cornerRadius,
            displayScale: displayScale
        )

        let hasTitle = (item.title?.isEmpty == false)
        let hasSubtitle = (item.subtitle?.isEmpty == false)
        captionStackView.isHidden = !(hasTitle || hasSubtitle)
        captionStackView.alpha = (item.showCaptionOnlyWhenFocused && !cardControl.isFocused) ? 0.0 : 1.0

        if lastTitle != item.title {
            lastTitle = item.title
            titleLabel.isHidden = !hasTitle
            titleLabel.text = item.title
        }
        titleLabel.textColor = cardControl.isFocused ? .white : UIColor.white.withAlphaComponent(0.92)

        if lastSubtitle != item.subtitle {
            lastSubtitle = item.subtitle
            subtitleLabel.isHidden = !hasSubtitle
            if let subtitle = item.subtitle, !subtitle.isEmpty {
                subtitleLabel.attributedText = AuraMetadataAttributedStringBuilder.make(
                    text: subtitle,
                    fontSize: 18
                )
            } else {
                subtitleLabel.attributedText = nil
            }
        }
    }
}

/// Single Source of Truth for media cards across Home rows, Continue Watching, Movies, Series,
/// Collections, and More Like This (`UIButton` + `UIImageView.adjustsImageWhenAncestorFocused` +
/// `focusedFrameGuide` captions + deep black focus shadow + zero white outline + `0.97` pressed feedback).
typealias AuraUnifiedMediaCardView = AuraFocusableParallaxCardView

/// Standalone SwiftUI bridge for a genuinely focusable UIKit 3D parallax card (`UIButton` + `UIImageView.adjustsImageWhenAncestorFocused`
/// + `focusedFrameGuide` external captions). Use via `AuraUnifiedMediaCardView` across all media card surfaces.
struct AuraFocusableParallaxCardView: UIViewRepresentable {
    let item: AuraParallaxCardItem
    let cardSize: CGSize
    var cornerRadius: CGFloat = AuraDesignMetrics.cardCornerRadius
    var allowsFocus: Bool = true
    var requestFocusTick: Int = 0
    var shouldFocus: Bool = false
    let onSelect: () -> Void
    var onPlayPause: (() -> Void)? = nil
    var onFocusChanged: ((Bool) -> Void)? = nil
    var onContextMenuActions: (() -> [AuraCardMenuAction])? = nil
    var onResolvedArtworkState: ((AuraArtworkResolvedState) -> Void)? = nil

    @Environment(\.displayScale) private var displayScale

    static func totalHeight(for cardSize: CGSize, hasCaption: Bool) -> CGFloat {
        hasCaption ? (cardSize.height + 88) : cardSize.height
    }

    final class Coordinator {
        var lastFocusTick: Int = -1
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> AuraParallaxCaptionHostView {
        let host = AuraParallaxCaptionHostView(frame: CGRect(origin: .zero, size: cardSize))
        return host
    }

    func updateUIView(_ host: AuraParallaxCaptionHostView, context: Context) {
        host.cardControl.isEnabled = context.environment.isEnabled && allowsFocus
        host.configure(
            item: item,
            cardSize: cardSize,
            cornerRadius: cornerRadius,
            displayScale: displayScale,
            onSelect: onSelect,
            onPlayPause: onPlayPause,
            onFocusChanged: onFocusChanged,
            onContextMenuActions: onContextMenuActions,
            onResolvedArtworkState: onResolvedArtworkState
        )
        if shouldFocus,
           context.environment.isEnabled,
           allowsFocus,
           requestFocusTick != context.coordinator.lastFocusTick {
            context.coordinator.lastFocusTick = requestFocusTick
            DispatchQueue.main.async {
                AuraUIKitFocusScrollHelper.scrollAndFocus(host)
            }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: AuraParallaxCaptionHostView, context: Context) -> CGSize? {
        let hasCaption = (item.title?.isEmpty == false) || (item.subtitle?.isEmpty == false)
        return CGSize(width: cardSize.width, height: Self.totalHeight(for: cardSize, hasCaption: hasCaption))
    }
}

// MARK: - Native UICollectionView Compositional Shelf & Grid (remembersLastFocusedIndexPath + Prefetching)

@MainActor
final class AuraCompositionalCardCell: UICollectionViewCell {
    static let reuseIdentifier = "AuraCompositionalCardCell"
    let hostView = AuraParallaxCaptionHostView()

    override var preferredFocusEnvironments: [UIFocusEnvironment] {
        [hostView.cardControl]
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        clipsToBounds = false
        contentView.backgroundColor = .clear
        contentView.clipsToBounds = false
        isAccessibilityElement = false

        hostView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(hostView)
        NSLayoutConstraint.activate([
            hostView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            hostView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            hostView.topAnchor.constraint(equalTo: contentView.topAnchor),
            hostView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        hostView.prepareForReuse()
    }
}

@MainActor
private enum AuraUIKitFocusScrollHelper {
    @discardableResult
    static func scrollEnclosingVerticalScrollView(toShow view: UIView) -> Bool {
        var current = view.superview
        while let candidate = current {
            if let scrollView = candidate as? UIScrollView,
               !(scrollView is UICollectionView),
               scrollView.contentSize.height > scrollView.bounds.height + 10 {
                let targetRect = scrollView.convert(view.bounds, from: view)
                let visibleHeight = scrollView.bounds.height
                let visibleMinY = scrollView.contentOffset.y
                let visibleMaxY = visibleMinY + visibleHeight
                if targetRect.minY >= visibleMinY && targetRect.maxY <= visibleMaxY {
                    return true
                }
                let maxOffsetY = max(0, scrollView.contentSize.height - visibleHeight)
                let desiredY = min(maxOffsetY, max(0, targetRect.midY - (visibleHeight * 0.55)))
                scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: desiredY), animated: false)
                scrollView.layoutIfNeeded()
                return true
            }
            current = candidate.superview
        }
        return false
    }

    static func triggerWindowFocusUpdate(from view: UIView) {
        guard let window = view.window else { return }
        window.setNeedsFocusUpdate()
        window.updateFocusIfNeeded()
    }

    static func scrollAndFocus(_ view: UIView, attempt: Int = 0) {
        let scrolled = scrollEnclosingVerticalScrollView(toShow: view)
        view.layoutIfNeeded()
        view.setNeedsFocusUpdate()
        view.updateFocusIfNeeded()
        triggerWindowFocusUpdate(from: view)
        if (!scrolled || view.window == nil) && attempt < 4 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                scrollAndFocus(view, attempt: attempt + 1)
            }
        }
    }
}

@MainActor
final class AuraFocusCollectionView: UICollectionView {
    weak var explicitPreferredFocusView: UIView?
    var pendingPreferredFocusIndexPath: IndexPath?
    private var hasHadFocus: Bool = false

    override var preferredFocusEnvironments: [UIFocusEnvironment] {
        if let explicit = explicitPreferredFocusView,
           explicit.isDescendant(of: self),
           explicit.canBecomeFocused {
            return [explicit]
        }
        if let pendingIP = pendingPreferredFocusIndexPath,
           let cell = cellForItem(at: pendingIP) as? AuraCompositionalCardCell,
           cell.hostView.cardControl.canBecomeFocused {
            return [cell.hostView.cardControl]
        }
        if !hasHadFocus,
           pendingPreferredFocusIndexPath == nil,
           let firstVisible = visibleCells
            .compactMap({ $0 as? AuraCompositionalCardCell })
            .min(by: { $0.frame.minX < $1.frame.minX }),
           firstVisible.hostView.cardControl.canBecomeFocused {
            return [firstVisible.hostView.cardControl]
        }
        return super.preferredFocusEnvironments
    }

    override func didUpdateFocus(
        in context: UIFocusUpdateContext,
        with coordinator: UIFocusAnimationCoordinator
    ) {
        super.didUpdateFocus(in: context, with: coordinator)
        if let next = context.nextFocusedView, next.isDescendant(of: self) {
            hasHadFocus = true
            explicitPreferredFocusView = nil
            pendingPreferredFocusIndexPath = nil
        }
    }
}

/// Genuine UIKit `UICollectionView` horizontal shelf with `UICollectionViewCompositionalLayout`,
/// `remembersLastFocusedIndexPath = true`, `UICollectionViewDataSourcePrefetching`, real cell recycling,
/// and hardware 3D parallax cells (`UIButton` + `UIImageView.adjustsImageWhenAncestorFocused` + `focusedFrameGuide`).
struct AuraCompositionalShelfView: UIViewRepresentable {
    let items: [AuraParallaxCardItem]
    let cardSize: CGSize
    var cornerRadius: CGFloat = AuraDesignMetrics.cardCornerRadius
    var spacing: CGFloat = AuraDesignMetrics.homeShelfCardSpacing
    var horizontalInset: CGFloat = AuraDesignMetrics.screenHorizontalInset
    var topInset: CGFloat = 18
    var bottomInset: CGFloat = 24
    var hasExternalCaption: Bool = true
    var preferredFocusItemId: String? = nil
    var focusRequestTick: Int = 0
    let onSelect: (AuraParallaxCardItem) -> Void
    var onPlayPause: ((AuraParallaxCardItem) -> Void)? = nil
    var onFocusItem: ((AuraParallaxCardItem) -> Void)? = nil
    var onBlurItem: ((AuraParallaxCardItem) -> Void)? = nil
    var onContextMenu: ((AuraParallaxCardItem) -> [AuraCardMenuAction])? = nil

    @Environment(\.displayScale) private var displayScale

    var totalHeight: CGFloat {
        let cellH = AuraFocusableParallaxCardView.totalHeight(for: cardSize, hasCaption: hasExternalCaption)
        return cellH + topInset + bottomInset
    }

    @MainActor
    final class Coordinator: NSObject, UICollectionViewDelegate, UICollectionViewDataSourcePrefetching {
        var items: [AuraParallaxCardItem] = []
        var itemsById: [String: AuraParallaxCardItem] = [:]
        var cardSize: CGSize = AuraDesignMetrics.homeShelfCardSize
        var cornerRadius: CGFloat = AuraDesignMetrics.cardCornerRadius
        var displayScale: CGFloat = 2.0
        var onSelect: (AuraParallaxCardItem) -> Void = { _ in }
        var onPlayPause: ((AuraParallaxCardItem) -> Void)?
        var onFocusItem: ((AuraParallaxCardItem) -> Void)?
        var onBlurItem: ((AuraParallaxCardItem) -> Void)?
        var onContextMenu: ((AuraParallaxCardItem) -> [AuraCardMenuAction])?
        var dataSource: UICollectionViewDiffableDataSource<Int, String>?
        var requestedFocusIndexPath: IndexPath?
        var lastFocusTick: Int = -1
        var lastSnapshotIds: [String] = []

        func makeDataSource(for collectionView: UICollectionView) -> UICollectionViewDiffableDataSource<Int, String> {
            let ds = UICollectionViewDiffableDataSource<Int, String>(collectionView: collectionView) { [weak self] cv, indexPath, itemId in
                guard let cell = cv.dequeueReusableCell(
                    withReuseIdentifier: AuraCompositionalCardCell.reuseIdentifier,
                    for: indexPath
                ) as? AuraCompositionalCardCell,
                      let self,
                      let item = self.itemsById[itemId] else {
                    return UICollectionViewCell()
                }
                self.configure(cell: cell, with: item)
                return cell
            }
            self.dataSource = ds
            return ds
        }

        func configure(cell: AuraCompositionalCardCell, with item: AuraParallaxCardItem) {
            cell.hostView.configure(
                item: item,
                cardSize: cardSize,
                cornerRadius: cornerRadius,
                displayScale: displayScale,
                onSelect: { [weak self] in
                    self?.onSelect(item)
                },
                onPlayPause: onPlayPause.map { handler in
                    { handler(item) }
                },
                onFocusChanged: { [weak self] focused in
                    guard let self else { return }
                    if focused {
                        self.onFocusItem?(item)
                    } else {
                        self.onBlurItem?(item)
                    }
                },
                onContextMenuActions: onContextMenu.map { provider in
                    { provider(item) }
                }
            )
        }

        func collectionView(_ collectionView: UICollectionView, canFocusItemAt indexPath: IndexPath) -> Bool {
            // Forward focus directly to `cell.hostView.cardControl` (UIButton) so XCUITest sees `.button`
            // and UIKit still tracks the cell's IndexPath for `remembersLastFocusedIndexPath`.
            false
        }

        func indexPathForPreferredFocusedView(in collectionView: UICollectionView) -> IndexPath? {
            if let requested = requestedFocusIndexPath,
               requested.section == 0,
               requested.item < items.count {
                requestedFocusIndexPath = nil
                return requested
            }
            return nil
        }

        func collectionView(_ collectionView: UICollectionView, prefetchItemsAt indexPaths: [IndexPath]) {
            guard !indexPaths.isEmpty else { return }
            var urlsByRole: [AuraArtworkRole: [URL]] = [:]
            for ip in indexPaths where ip.item < items.count {
                let item = items[ip.item]
                if let url = item.candidateURLs.first {
                    urlsByRole[item.role, default: []].append(url)
                }
            }
            for (role, urls) in urlsByRole {
                AuraImageCache.shared.prefetch(urls: urls, role: role, logicalSize: cardSize, limit: urls.count)
            }
        }

        func collectionView(_ collectionView: UICollectionView, cancelPrefetchingForItemsAt indexPaths: [IndexPath]) {
            guard !indexPaths.isEmpty else { return }
            var urlsByRole: [AuraArtworkRole: [URL]] = [:]
            for ip in indexPaths where ip.item < items.count {
                let item = items[ip.item]
                if let url = item.candidateURLs.first {
                    urlsByRole[item.role, default: []].append(url)
                }
            }
            for (role, urls) in urlsByRole {
                AuraImageCache.shared.cancelPrefetch(urls: urls, role: role, logicalSize: cardSize)
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    private func makeLayout() -> UICollectionViewCompositionalLayout {
        let cellHeight = AuraFocusableParallaxCardView.totalHeight(for: cardSize, hasCaption: hasExternalCaption)
        let itemSize = NSCollectionLayoutSize(
            widthDimension: .absolute(cardSize.width),
            heightDimension: .absolute(cellHeight)
        )
        let item = NSCollectionLayoutItem(layoutSize: itemSize)
        let group = NSCollectionLayoutGroup.horizontal(layoutSize: itemSize, subitems: [item])
        let section = NSCollectionLayoutSection(group: group)
        section.contentInsetsReference = .none
        section.supplementaryContentInsetsReference = .none
        section.interGroupSpacing = spacing
        section.contentInsets = NSDirectionalEdgeInsets(
            top: topInset,
            leading: horizontalInset,
            bottom: bottomInset,
            trailing: horizontalInset
        )
        let config = UICollectionViewCompositionalLayoutConfiguration()
        config.scrollDirection = .horizontal
        return UICollectionViewCompositionalLayout(section: section, configuration: config)
    }

    func makeUIView(context: Context) -> AuraFocusCollectionView {
        let collectionView = AuraFocusCollectionView(
            frame: CGRect(x: 0, y: 0, width: 1920, height: totalHeight),
            collectionViewLayout: makeLayout()
        )
        collectionView.backgroundColor = .clear
        collectionView.clipsToBounds = false
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.showsVerticalScrollIndicator = false
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.insetsLayoutMarginsFromSafeArea = false
        collectionView.layoutMargins = .zero
        collectionView.remembersLastFocusedIndexPath = true
        collectionView.isPrefetchingEnabled = true
        collectionView.register(
            AuraCompositionalCardCell.self,
            forCellWithReuseIdentifier: AuraCompositionalCardCell.reuseIdentifier
        )
        collectionView.delegate = context.coordinator
        collectionView.prefetchDataSource = context.coordinator
        _ = context.coordinator.makeDataSource(for: collectionView)
        return collectionView
    }

    func updateUIView(_ collectionView: AuraFocusCollectionView, context: Context) {
        let coord = context.coordinator
        let previousById = coord.itemsById
        var seenIds = Set<String>()
        let uniqueItems = items.filter { seenIds.insert($0.id).inserted }
        coord.items = uniqueItems
        coord.itemsById = Dictionary(uniqueKeysWithValues: uniqueItems.map { ($0.id, $0) })
        coord.cardSize = cardSize
        coord.cornerRadius = cornerRadius
        coord.displayScale = displayScale
        coord.onSelect = onSelect
        coord.onPlayPause = onPlayPause
        coord.onFocusItem = onFocusItem
        coord.onBlurItem = onBlurItem
        coord.onContextMenu = onContextMenu
        let shelfEnabled = context.environment.isEnabled
        collectionView.isUserInteractionEnabled = shelfEnabled
        for visibleCell in collectionView.visibleCells {
            if let cardCell = visibleCell as? AuraCompositionalCardCell {
                cardCell.hostView.cardControl.isEnabled = shelfEnabled
            }
        }

        let newIds = uniqueItems.map(\.id)
        if let ds = coord.dataSource {
            if newIds != coord.lastSnapshotIds {
                let wasEmpty = coord.lastSnapshotIds.isEmpty
                coord.lastSnapshotIds = newIds
                var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
                snapshot.appendSections([0])
                snapshot.appendItems(newIds, toSection: 0)
                ds.apply(snapshot, animatingDifferences: false)
                // Materialize initial cells immediately so off-screen shelves below the 1080pt Hero
                // expose real focusable UIButton targets to UIFocusSystem's downward spatial ray.
                collectionView.layoutIfNeeded()
                if wasEmpty && collectionView.contentOffset.x != 0 {
                    collectionView.setContentOffset(.zero, animated: false)
                }
                for visibleCell in collectionView.visibleCells {
                    if let cardCell = visibleCell as? AuraCompositionalCardCell {
                        cardCell.hostView.cardControl.isEnabled = shelfEnabled
                    }
                }
            } else {
                // Reconfigure only changed visible cells in-place without ever dropping focus!
                for visibleCell in collectionView.visibleCells {
                    guard let cardCell = visibleCell as? AuraCompositionalCardCell,
                          let ip = collectionView.indexPath(for: cardCell),
                          ip.item < uniqueItems.count else { continue }
                    let current = uniqueItems[ip.item]
                    if previousById[current.id] != current {
                        coord.configure(cell: cardCell, with: current)
                    }
                }
            }
        }

        if let targetId = preferredFocusItemId,
           context.environment.isEnabled,
           focusRequestTick != coord.lastFocusTick,
           let idx = uniqueItems.firstIndex(where: { $0.id == targetId }) {
            coord.lastFocusTick = focusRequestTick
            let ip = IndexPath(item: idx, section: 0)
            if let existingCell = collectionView.cellForItem(at: ip) as? AuraCompositionalCardCell,
               existingCell.hostView.cardControl.isFocused {
                return
            }
            coord.requestedFocusIndexPath = ip
            collectionView.pendingPreferredFocusIndexPath = ip
            collectionView.layoutIfNeeded()
            if !collectionView.indexPathsForVisibleItems.contains(ip) {
                collectionView.scrollToItem(at: ip, at: .centeredHorizontally, animated: false)
                collectionView.layoutIfNeeded()
            }
            if let cell = collectionView.cellForItem(at: ip) as? AuraCompositionalCardCell {
                collectionView.explicitPreferredFocusView = cell.hostView.cardControl
            }
            DispatchQueue.main.async {
                if let cell = collectionView.cellForItem(at: ip) as? AuraCompositionalCardCell {
                    collectionView.explicitPreferredFocusView = cell.hostView.cardControl
                }
                AuraUIKitFocusScrollHelper.scrollAndFocus(collectionView)
            }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: AuraFocusCollectionView, context: Context) -> CGSize? {
        let w = proposal.width ?? 1920
        return CGSize(width: w, height: totalHeight)
    }
}

/// Orthogonal horizontal shelf section hosted natively inside `AuraCompositionalGridView`
/// below the primary 4-column catalog grid (preserves 60fps prefetching, focus memory, and Menu-to-Top).
struct AuraCatalogExtraShelfSection: Identifiable, Equatable {
    let id: String
    let title: String
    let items: [AuraParallaxCardItem]
}

@MainActor
private final class AuraCatalogShelfHeaderView: UICollectionReusableView {
    static let reuseIdentifier = "AuraCatalogShelfHeaderView"
    static let elementKind = UICollectionView.elementKindSectionHeader

    private let titleLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        clipsToBounds = false
        isUserInteractionEnabled = false

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = UIFontMetrics(forTextStyle: .caption1).scaledFont(
            for: UIFont.systemFont(ofSize: 25, weight: .bold)
        )
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = .white
        titleLabel.numberOfLines = 1
        addSubview(titleLabel)

        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: AuraDesignMetrics.screenHorizontalInset),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -AuraDesignMetrics.screenHorizontalInset),
            titleLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(title: String) {
        if titleLabel.text != title {
            titleLabel.text = title
        }
    }
}

/// Genuine UIKit 4-column `UICollectionView` (`UICollectionViewCompositionalLayout`) grid with
/// optional unified orthogonal horizontal extra shelves (Addon catalogs),
/// `remembersLastFocusedIndexPath = true`, `UICollectionViewDataSourcePrefetching`, pagination,
/// and throttled scroll-offset reporting (zero SwiftUI `GeometryReader` / O(N) focus storms).
struct AuraCompositionalGridView: UIViewRepresentable {
    let items: [AuraParallaxCardItem]
    let columns: Int
    let cardSize: CGSize
    var cornerRadius: CGFloat = AuraDesignMetrics.cardCornerRadius
    var horizontalSpacing: CGFloat = AuraDesignMetrics.catalogGridSpacing
    var verticalSpacing: CGFloat = AuraDesignMetrics.catalogRowVerticalSpacing
    var horizontalInset: CGFloat = AuraDesignMetrics.screenHorizontalInset
    var topInset: CGFloat = 32
    var bottomInset: CGFloat = 96
    var isScrollEnabled: Bool = true
    var accessibilityId: String? = nil
    var preferredFocusItemId: String? = nil
    var focusRequestTick: Int = 0
    var scrollToTopTick: Int = 0
    var extraShelfSections: [AuraCatalogExtraShelfSection] = []
    var extraShelfCardSize: CGSize = AuraDesignMetrics.landscapeCardSize
    let onSelect: (AuraParallaxCardItem) -> Void
    var onPlayPause: ((AuraParallaxCardItem) -> Void)? = nil
    var onFocusItem: ((AuraParallaxCardItem) -> Void)? = nil
    var onContextMenu: ((AuraParallaxCardItem) -> [AuraCardMenuAction])? = nil
    var onResolvedArtworkState: ((AuraParallaxCardItem, AuraArtworkResolvedState) -> Void)? = nil
    var onLoadMore: (() -> Void)? = nil
    var onScrollOffsetChanged: ((CGFloat) -> Void)? = nil

    @Environment(\.displayScale) private var displayScale

    private static let gridSectionID = "catalog_primary_grid"

    var intrinsicGridHeight: CGFloat {
        let safeCols = max(columns, 1)
        let rowCount = max(Int(ceil(Double(items.count) / Double(safeCols))), 1)
        let cellH = AuraFocusableParallaxCardView.totalHeight(for: cardSize, hasCaption: true)
        return topInset + bottomInset + CGFloat(rowCount) * cellH + CGFloat(max(rowCount - 1, 0)) * verticalSpacing
    }

    @MainActor
    final class Coordinator: NSObject, UICollectionViewDelegate, UICollectionViewDataSourcePrefetching {
        var items: [AuraParallaxCardItem] = []
        var extraShelves: [AuraCatalogExtraShelfSection] = []
        var extraShelvesById: [String: AuraCatalogExtraShelfSection] = [:]
        var orderedSectionIds: [String] = []
        var itemsById: [String: AuraParallaxCardItem] = [:]
        var columns: Int = 4
        var cardSize: CGSize = AuraDesignMetrics.homeShelfCardSize
        var extraShelfCardSize: CGSize = AuraDesignMetrics.landscapeCardSize
        var cornerRadius: CGFloat = AuraDesignMetrics.cardCornerRadius
        var horizontalSpacing: CGFloat = AuraDesignMetrics.catalogGridSpacing
        var verticalSpacing: CGFloat = AuraDesignMetrics.catalogRowVerticalSpacing
        var horizontalInset: CGFloat = AuraDesignMetrics.screenHorizontalInset
        var topInset: CGFloat = 32
        var bottomInset: CGFloat = 96
        var displayScale: CGFloat = 2.0
        var onSelect: (AuraParallaxCardItem) -> Void = { _ in }
        var onPlayPause: ((AuraParallaxCardItem) -> Void)?
        var onFocusItem: ((AuraParallaxCardItem) -> Void)?
        var onContextMenu: ((AuraParallaxCardItem) -> [AuraCardMenuAction])?
        var onResolvedArtworkState: ((AuraParallaxCardItem, AuraArtworkResolvedState) -> Void)?
        var onLoadMore: (() -> Void)?
        var onScrollOffsetChanged: ((CGFloat) -> Void)?
        var dataSource: UICollectionViewDiffableDataSource<String, String>?
        var requestedFocusIndexPath: IndexPath?
        var lastFocusTick: Int = -1
        var lastScrollToTopTick: Int = 0
        var lastSnapshotSignature: String = ""
        var lastLayoutSignature: String = ""
        var lastPublishedScrollStep: Int = -1

        func makeDataSource(for collectionView: UICollectionView) -> UICollectionViewDiffableDataSource<String, String> {
            let ds = UICollectionViewDiffableDataSource<String, String>(collectionView: collectionView) { [weak self] cv, indexPath, itemId in
                guard let cell = cv.dequeueReusableCell(
                    withReuseIdentifier: AuraCompositionalCardCell.reuseIdentifier,
                    for: indexPath
                ) as? AuraCompositionalCardCell,
                      let self,
                      let item = self.itemsById[itemId] else {
                    return UICollectionViewCell()
                }
                let size = indexPath.section == 0 ? self.cardSize : self.extraShelfCardSize
                self.configure(cell: cell, with: item, targetCardSize: size)
                return cell
            }

            ds.supplementaryViewProvider = { [weak self] cv, kind, indexPath in
                guard kind == AuraCatalogShelfHeaderView.elementKind,
                      let header = cv.dequeueReusableSupplementaryView(
                        ofKind: kind,
                        withReuseIdentifier: AuraCatalogShelfHeaderView.reuseIdentifier,
                        for: indexPath
                      ) as? AuraCatalogShelfHeaderView,
                      let self,
                      self.orderedSectionIds.indices.contains(indexPath.section) else {
                    return UICollectionReusableView()
                }
                let secId = self.orderedSectionIds[indexPath.section]
                let title = self.extraShelvesById[secId]?.title ?? ""
                header.configure(title: title)
                return header
            }

            self.dataSource = ds
            return ds
        }

        func configure(cell: AuraCompositionalCardCell, with item: AuraParallaxCardItem, targetCardSize: CGSize) {
            cell.hostView.configure(
                item: item,
                cardSize: targetCardSize,
                cornerRadius: cornerRadius,
                displayScale: displayScale,
                onSelect: { [weak self] in
                    self?.onSelect(item)
                },
                onPlayPause: onPlayPause.map { handler in
                    { handler(item) }
                },
                onFocusChanged: { [weak self] focused in
                    if focused {
                        self?.onFocusItem?(item)
                    }
                },
                onContextMenuActions: onContextMenu.map { provider in
                    { provider(item) }
                },
                onResolvedArtworkState: { [weak self] state in
                    self?.onResolvedArtworkState?(item, state)
                }
            )
        }

        func item(at indexPath: IndexPath) -> (item: AuraParallaxCardItem, size: CGSize)? {
            if indexPath.section == 0 {
                guard items.indices.contains(indexPath.item) else { return nil }
                return (items[indexPath.item], cardSize)
            }
            let shelfIdx = indexPath.section - 1
            guard extraShelves.indices.contains(shelfIdx),
                  extraShelves[shelfIdx].items.indices.contains(indexPath.item) else {
                return nil
            }
            return (extraShelves[shelfIdx].items[indexPath.item], extraShelfCardSize)
        }

        func indexPath(forItemId targetId: String) -> IndexPath? {
            if let idx = items.firstIndex(where: { $0.id == targetId }) {
                return IndexPath(item: idx, section: 0)
            }
            for (sIdx, shelf) in extraShelves.enumerated() {
                if let itemIdx = shelf.items.firstIndex(where: { $0.id == targetId }) {
                    return IndexPath(item: itemIdx, section: sIdx + 1)
                }
            }
            return nil
        }

        func collectionView(_ collectionView: UICollectionView, canFocusItemAt indexPath: IndexPath) -> Bool {
            false
        }

        func indexPathForPreferredFocusedView(in collectionView: UICollectionView) -> IndexPath? {
            if let requested = requestedFocusIndexPath,
               requested.section < orderedSectionIds.count,
               item(at: requested) != nil {
                requestedFocusIndexPath = nil
                return requested
            }
            return nil
        }

        func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
            if indexPath.section == 0 && indexPath.item >= max(0, items.count - 8) {
                onLoadMore?()
            }
        }

        func collectionView(_ collectionView: UICollectionView, prefetchItemsAt indexPaths: [IndexPath]) {
            guard !indexPaths.isEmpty else { return }
            var gridURLsByRole: [AuraArtworkRole: [URL]] = [:]
            var shelfURLsByRole: [AuraArtworkRole: [URL]] = [:]
            for ip in indexPaths {
                guard let resolved = item(at: ip), let url = resolved.item.candidateURLs.first else { continue }
                if ip.section == 0 {
                    gridURLsByRole[resolved.item.role, default: []].append(url)
                } else {
                    shelfURLsByRole[resolved.item.role, default: []].append(url)
                }
            }
            for (role, urls) in gridURLsByRole {
                AuraImageCache.shared.prefetch(urls: urls, role: role, logicalSize: cardSize, limit: urls.count)
            }
            for (role, urls) in shelfURLsByRole {
                AuraImageCache.shared.prefetch(urls: urls, role: role, logicalSize: extraShelfCardSize, limit: urls.count)
            }
        }

        func collectionView(_ collectionView: UICollectionView, cancelPrefetchingForItemsAt indexPaths: [IndexPath]) {
            guard !indexPaths.isEmpty else { return }
            var gridURLsByRole: [AuraArtworkRole: [URL]] = [:]
            var shelfURLsByRole: [AuraArtworkRole: [URL]] = [:]
            for ip in indexPaths {
                guard let resolved = item(at: ip), let url = resolved.item.candidateURLs.first else { continue }
                if ip.section == 0 {
                    gridURLsByRole[resolved.item.role, default: []].append(url)
                } else {
                    shelfURLsByRole[resolved.item.role, default: []].append(url)
                }
            }
            for (role, urls) in gridURLsByRole {
                AuraImageCache.shared.cancelPrefetch(urls: urls, role: role, logicalSize: cardSize)
            }
            for (role, urls) in shelfURLsByRole {
                AuraImageCache.shared.cancelPrefetch(urls: urls, role: role, logicalSize: extraShelfCardSize)
            }
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            guard let onScrollOffsetChanged else { return }
            let offset = max(0, scrollView.contentOffset.y + scrollView.adjustedContentInset.top)
            let step = Int((offset / 8.0).rounded())
            guard step != lastPublishedScrollStep else { return }
            lastPublishedScrollStep = step
            onScrollOffsetChanged(offset)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    private func makeLayout(coordinator: Coordinator) -> UICollectionViewCompositionalLayout {
        let config = UICollectionViewCompositionalLayoutConfiguration()
        config.interSectionSpacing = 0

        return UICollectionViewCompositionalLayout(sectionProvider: { [weak coordinator] sectionIndex, _ in
            guard let coordinator else { return nil }
            if sectionIndex == 0 {
                let safeCols = max(coordinator.columns, 1)
                let cellHeight = AuraFocusableParallaxCardView.totalHeight(for: coordinator.cardSize, hasCaption: true)
                let itemSize = NSCollectionLayoutSize(
                    widthDimension: .absolute(coordinator.cardSize.width),
                    heightDimension: .absolute(cellHeight)
                )
                let item = NSCollectionLayoutItem(layoutSize: itemSize)
                let groupWidth = CGFloat(safeCols) * coordinator.cardSize.width + CGFloat(max(safeCols - 1, 0)) * coordinator.horizontalSpacing
                let groupSize = NSCollectionLayoutSize(
                    widthDimension: .absolute(groupWidth),
                    heightDimension: .absolute(cellHeight)
                )
                let group = NSCollectionLayoutGroup.horizontal(layoutSize: groupSize, repeatingSubitem: item, count: safeCols)
                group.interItemSpacing = .fixed(coordinator.horizontalSpacing)
                let section = NSCollectionLayoutSection(group: group)
                section.contentInsetsReference = .none
                section.supplementaryContentInsetsReference = .none
                section.interGroupSpacing = coordinator.verticalSpacing
                section.contentInsets = NSDirectionalEdgeInsets(
                    top: coordinator.topInset,
                    leading: coordinator.horizontalInset,
                    bottom: coordinator.extraShelves.isEmpty ? coordinator.bottomInset : 36,
                    trailing: coordinator.horizontalInset
                )
                return section
            }

            let shelfCardSize = coordinator.extraShelfCardSize
            let cellHeight = AuraFocusableParallaxCardView.totalHeight(for: shelfCardSize, hasCaption: true)
            let itemSize = NSCollectionLayoutSize(
                widthDimension: .absolute(shelfCardSize.width),
                heightDimension: .absolute(cellHeight)
            )
            let item = NSCollectionLayoutItem(layoutSize: itemSize)
            let group = NSCollectionLayoutGroup.horizontal(layoutSize: itemSize, subitems: [item])
            let section = NSCollectionLayoutSection(group: group)
            section.contentInsetsReference = .none
            section.supplementaryContentInsetsReference = .none
            section.orthogonalScrollingBehavior = .continuous
            section.interGroupSpacing = AuraDesignMetrics.homeShelfCardSpacing
            let isLastSection = sectionIndex == max(coordinator.orderedSectionIds.count - 1, 0)
            section.contentInsets = NSDirectionalEdgeInsets(
                top: 14,
                leading: coordinator.horizontalInset,
                bottom: isLastSection ? coordinator.bottomInset : 28,
                trailing: coordinator.horizontalInset
            )

            let headerSize = NSCollectionLayoutSize(
                widthDimension: .fractionalWidth(1.0),
                heightDimension: .absolute(42)
            )
            let header = NSCollectionLayoutBoundarySupplementaryItem(
                layoutSize: headerSize,
                elementKind: AuraCatalogShelfHeaderView.elementKind,
                alignment: .top
            )
            section.boundarySupplementaryItems = [header]
            return section
        }, configuration: config)
    }

    func makeUIView(context: Context) -> AuraFocusCollectionView {
        let coord = context.coordinator
        coord.columns = columns
        coord.cardSize = cardSize
        coord.extraShelfCardSize = extraShelfCardSize
        coord.horizontalSpacing = horizontalSpacing
        coord.verticalSpacing = verticalSpacing
        coord.horizontalInset = horizontalInset
        coord.topInset = topInset
        coord.bottomInset = bottomInset

        let collectionView = AuraFocusCollectionView(frame: .zero, collectionViewLayout: makeLayout(coordinator: coord))
        collectionView.backgroundColor = .clear
        collectionView.clipsToBounds = false
        collectionView.showsVerticalScrollIndicator = false
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.isScrollEnabled = isScrollEnabled
        collectionView.remembersLastFocusedIndexPath = true
        collectionView.isPrefetchingEnabled = true
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.insetsLayoutMarginsFromSafeArea = false
        collectionView.layoutMargins = .zero
        collectionView.accessibilityIdentifier = accessibilityId
        collectionView.register(
            AuraCompositionalCardCell.self,
            forCellWithReuseIdentifier: AuraCompositionalCardCell.reuseIdentifier
        )
        collectionView.register(
            AuraCatalogShelfHeaderView.self,
            forSupplementaryViewOfKind: AuraCatalogShelfHeaderView.elementKind,
            withReuseIdentifier: AuraCatalogShelfHeaderView.reuseIdentifier
        )
        collectionView.delegate = coord
        collectionView.prefetchDataSource = coord
        _ = coord.makeDataSource(for: collectionView)
        coord.lastLayoutSignature = layoutSignature
        return collectionView
    }

    private var layoutSignature: String {
        "\(columns)|\(Int(cardSize.width))x\(Int(cardSize.height))|\(Int(extraShelfCardSize.width))x\(Int(extraShelfCardSize.height))|\(Int(horizontalSpacing))|\(Int(verticalSpacing))|\(Int(topInset))|\(Int(horizontalInset))|\(extraShelfSections.count)"
    }

    func updateUIView(_ collectionView: AuraFocusCollectionView, context: Context) {
        let coord = context.coordinator
        let previousById = coord.itemsById

        var seenIds = Set<String>()
        let uniqueItems = items.filter { seenIds.insert($0.id).inserted }

        var cleanShelves: [AuraCatalogExtraShelfSection] = []
        var shelvesById: [String: AuraCatalogExtraShelfSection] = [:]
        var allItemsById: [String: AuraParallaxCardItem] = Dictionary(uniqueKeysWithValues: uniqueItems.map { ($0.id, $0) })

        for shelf in extraShelfSections {
            let uniqueShelfItems = shelf.items.filter { seenIds.insert($0.id).inserted }
            guard !uniqueShelfItems.isEmpty else { continue }
            let clean = AuraCatalogExtraShelfSection(id: shelf.id, title: shelf.title, items: uniqueShelfItems)
            cleanShelves.append(clean)
            shelvesById[clean.id] = clean
            for item in uniqueShelfItems {
                allItemsById[item.id] = item
            }
        }

        let orderedSectionIds = [Self.gridSectionID] + cleanShelves.map(\.id)

        coord.items = uniqueItems
        coord.extraShelves = cleanShelves
        coord.extraShelvesById = shelvesById
        coord.orderedSectionIds = orderedSectionIds
        coord.itemsById = allItemsById
        coord.columns = columns
        coord.cardSize = cardSize
        coord.extraShelfCardSize = extraShelfCardSize
        coord.cornerRadius = cornerRadius
        coord.horizontalSpacing = horizontalSpacing
        coord.verticalSpacing = verticalSpacing
        coord.horizontalInset = horizontalInset
        coord.topInset = topInset
        coord.bottomInset = bottomInset
        coord.displayScale = displayScale
        coord.onSelect = onSelect
        coord.onPlayPause = onPlayPause
        coord.onFocusItem = onFocusItem
        coord.onContextMenu = onContextMenu
        coord.onResolvedArtworkState = onResolvedArtworkState
        collectionView.accessibilityIdentifier = accessibilityId
        let shelfEnabled = context.environment.isEnabled
        for visibleCell in collectionView.visibleCells {
            if let cardCell = visibleCell as? AuraCompositionalCardCell {
                cardCell.hostView.cardControl.isEnabled = shelfEnabled
            }
        }
        coord.onLoadMore = onLoadMore
        coord.onScrollOffsetChanged = onScrollOffsetChanged

        if collectionView.isScrollEnabled != isScrollEnabled {
            collectionView.isScrollEnabled = isScrollEnabled
        }

        let sig = layoutSignature
        if coord.lastLayoutSignature != sig {
            coord.lastLayoutSignature = sig
            collectionView.collectionViewLayout.invalidateLayout()
        }

        let snapshotSignature = orderedSectionIds.map { secId in
            if secId == Self.gridSectionID {
                return "\(secId):\(uniqueItems.map(\.id).joined(separator: ","))"
            }
            let ids = shelvesById[secId]?.items.map(\.id).joined(separator: ",") ?? ""
            return "\(secId):\(ids)"
        }.joined(separator: "|")

        if let ds = coord.dataSource {
            if snapshotSignature != coord.lastSnapshotSignature {
                coord.lastSnapshotSignature = snapshotSignature
                var snapshot = NSDiffableDataSourceSnapshot<String, String>()
                snapshot.appendSections(orderedSectionIds)
                snapshot.appendItems(uniqueItems.map(\.id), toSection: Self.gridSectionID)
                for shelf in cleanShelves {
                    snapshot.appendItems(shelf.items.map(\.id), toSection: shelf.id)
                }
                ds.apply(snapshot, animatingDifferences: false)
            } else {
                for visibleCell in collectionView.visibleCells {
                    guard let cardCell = visibleCell as? AuraCompositionalCardCell,
                          let ip = collectionView.indexPath(for: cardCell),
                          let resolved = coord.item(at: ip) else { continue }
                    if previousById[resolved.item.id] != resolved.item {
                        coord.configure(cell: cardCell, with: resolved.item, targetCardSize: resolved.size)
                    }
                }
            }
        }

        if let targetId = preferredFocusItemId,
           context.environment.isEnabled,
           focusRequestTick != coord.lastFocusTick,
           let ip = coord.indexPath(forItemId: targetId) {
            coord.lastFocusTick = focusRequestTick
            coord.requestedFocusIndexPath = ip
            collectionView.pendingPreferredFocusIndexPath = ip
            collectionView.layoutIfNeeded()
            if isScrollEnabled && !collectionView.indexPathsForVisibleItems.contains(ip) {
                collectionView.scrollToItem(at: ip, at: .centeredVertically, animated: false)
                collectionView.layoutIfNeeded()
            }
            if let cell = collectionView.cellForItem(at: ip) as? AuraCompositionalCardCell {
                collectionView.explicitPreferredFocusView = cell.hostView.cardControl
            }
            DispatchQueue.main.async {
                if let cell = collectionView.cellForItem(at: ip) as? AuraCompositionalCardCell {
                    collectionView.explicitPreferredFocusView = cell.hostView.cardControl
                }
                collectionView.setNeedsFocusUpdate()
                collectionView.updateFocusIfNeeded()
            }
        }

        if scrollToTopTick != coord.lastScrollToTopTick, !uniqueItems.isEmpty {
            coord.lastScrollToTopTick = scrollToTopTick
            let topIP = IndexPath(item: 0, section: 0)
            coord.requestedFocusIndexPath = topIP
            collectionView.pendingPreferredFocusIndexPath = topIP
            let animate = !UIAccessibility.isReduceMotionEnabled
            if isScrollEnabled {
                collectionView.setContentOffset(.zero, animated: animate)
            }
            DispatchQueue.main.async {
                if let cell = collectionView.cellForItem(at: topIP) as? AuraCompositionalCardCell {
                    collectionView.explicitPreferredFocusView = cell.hostView.cardControl
                }
                collectionView.setNeedsFocusUpdate()
                collectionView.updateFocusIfNeeded()
            }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: AuraFocusCollectionView, context: Context) -> CGSize? {
        if isScrollEnabled {
            return nil
        }
        let w = proposal.width ?? 1920
        return CGSize(width: w, height: intrinsicGridHeight)
    }
}

// MARK: - Native SwiftUI 6-Column Circular Cast Card (Replaces Deprecated TVMonogramView)

struct AuraNativeMonogramCardView: View {
    let personId: Int
    let name: String
    let character: String?
    let profilePath: String?
    var imageSize: CGFloat = AuraDesignMetrics.detailCastAvatarSize
    var allowsFocus: Bool = true
    var focusedCastId: FocusState<Int?>.Binding
    let onSelect: () -> Void
    var onFocusChanged: ((Bool) -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isFocused: Bool {
        focusedCastId.wrappedValue == personId
    }

    private var initials: String {
        let parts = name.split(separator: " ", omittingEmptySubsequences: true)
        if parts.count >= 2, let f = parts.first?.first, let l = parts.last?.first {
            return "\(f)\(l)".uppercased()
        }
        if let f = parts.first?.first {
            return String(f).uppercased()
        }
        return "?"
    }

    private var accessibilityText: String {
        if let character, !character.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "\(name) as \(character)"
        }
        return name
    }

    var body: some View {
        let diameter = min(imageSize, AuraDesignMetrics.detailCastAvatarSize)
        let avatarURLs = AuraArtworkURLBuilder.candidateURLs(
            paths: [profilePath],
            role: .castAvatar
        )

        Button(action: onSelect) {
            VStack(spacing: 16) {
                ZStack {
                    if let url = avatarURLs.first {
                        AuraCachedImage(
                            url: url,
                            role: .castAvatar,
                            targetSize: CGSize(width: max(diameter, 240), height: max(diameter, 240)),
                            fallbackURLs: Array(avatarURLs.dropFirst())
                        ) { image in
                            image
                                .resizable()
                                .scaledToFill()
                                .frame(width: diameter, height: diameter, alignment: .top)
                                .clipShape(Circle())
                        } placeholder: {
                            darkMonogramCircle(diameter: diameter)
                        }
                    } else {
                        darkMonogramCircle(diameter: diameter)
                    }
                }
                .frame(width: diameter, height: diameter)
                .clipShape(Circle())
                .overlay(
                    Circle()
                        .strokeBorder(
                            Color.white.opacity(isFocused ? 0.58 : 0.14),
                            lineWidth: isFocused ? 3 : 1.5
                        )
                )
                .scaleEffect(isFocused && !reduceMotion ? 1.07 : 1.0)
                .shadow(
                    color: Color.black.opacity(isFocused ? 0.65 : 0.25),
                    radius: isFocused ? 24 : 8,
                    y: isFocused ? 14 : 4
                )
                .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: isFocused)
                .contentShape(Circle())
                .contentShape(.hoverEffect, Circle())
                .hoverEffect(.highlight)

                VStack(spacing: 4) {
                    Text(name)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(isFocused ? .white : Color.white.opacity(0.92))
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)

                    if let character, !character.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(character)
                            .font(.caption2)
                            .foregroundStyle(Color.white.opacity(isFocused ? 0.86 : 0.68))
                            .lineLimit(2)
                            .minimumScaleFactor(0.85)
                    }
                }
                .multilineTextAlignment(.center)
                .offset(y: isFocused ? 14 : 0)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: isFocused)
            }
            .padding(.top, 10)
            .padding(.bottom, 16)
        }
        .buttonStyle(.borderless)
        .buttonBorderShape(.circle)
        .disabled(!allowsFocus)
        .focused(focusedCastId, equals: personId)
        .accessibilityIdentifier("card-cast-\(personId)")
        .accessibilityLabel(accessibilityText)
        .onChange(of: isFocused) { _, focused in
            onFocusChanged?(focused)
        }
    }

    private func darkMonogramCircle(diameter: CGFloat) -> some View {
        Circle()
            .fill(Color(white: 0.16))
            .frame(width: diameter, height: diameter)
            .overlay {
                Text(initials)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Color.white.opacity(0.84))
            }
    }
}

// MARK: - Native UIKit UIVisualEffectView System Blur Bridge (60fps tvOS Backdrop Blur)

/// Reusable `UIViewRepresentable` wrapping tvOS `UIVisualEffectView` for hardware-accelerated
/// 60fps system blur in popovers, overlays, and modal sheets with automatic
/// `accessibilityReduceTransparency` fallback and zero redundant `UIBlurEffect` reallocations.
struct AuraNativeBlurView: View {
    var style: UIBlurEffect.Style = .dark
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        if reduceTransparency {
            AuraColorSystem.reducedTransparencySurface
        } else {
            AuraNativeVisualEffectRepresentable(style: style)
        }
    }
}

private struct AuraNativeVisualEffectRepresentable: UIViewRepresentable {
    let style: UIBlurEffect.Style

    final class Coordinator {
        var appliedStyle: UIBlurEffect.Style?
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> UIVisualEffectView {
        context.coordinator.appliedStyle = style
        let view = UIVisualEffectView(effect: UIBlurEffect(style: style))
        view.isUserInteractionEnabled = false
        view.clipsToBounds = true
        return view
    }

    func updateUIView(_ uiView: UIVisualEffectView, context: Context) {
        guard context.coordinator.appliedStyle != style else { return }
        context.coordinator.appliedStyle = style
        uiView.effect = UIBlurEffect(style: style)
    }
}
