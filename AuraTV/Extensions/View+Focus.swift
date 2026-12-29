import SwiftUI
import UIKit
import Observation

extension Notification.Name {
    static let auraLibraryStateDidChange = Notification.Name("auraLibraryStateDidChange")
}

// MARK: - Smart Navigation, Focus & Scroll Memory (Zero Re-render During Scrolling)

struct AuraContextNavigationTarget: Identifiable, Hashable {
    let id = UUID()
    let tmdbId: Int
    let mediaType: String // "movie" or "series"
    let autoPlay: Bool
    var forcePicker: Bool = false
    var title: String? = nil
    var posterPath: String? = nil
    var backdropPath: String? = nil
    var seasonNumber: Int? = nil
    var episodeNumber: Int? = nil
    var episodeTitle: String? = nil
    var episodeStillPath: String? = nil
    var resumeTime: Double = 0
}

struct AuraDirectPlaybackRequest: Identifiable, Hashable, Sendable {
    let id = UUID()
    let tmdbId: Int
    let mediaType: String // "movie" or "series"
    let title: String
    var overview: String = ""
    var posterPath: String? = nil
    var backdropPath: String? = nil
    var logoPath: String? = nil
    var seasonNumber: Int? = nil
    var episodeNumber: Int? = nil
    var episodeTitle: String? = nil
    var episodeStillPath: String? = nil
    var resumeTime: Double = 0
}

@Observable
@MainActor
final class AuraNavigationMemory {
    static let shared = AuraNavigationMemory()

    /// Incremented ONLY when a tab should restore focus/scroll (e.g., closing sidebar or returning from detail).
    var restoreTickByTab: [String: Int] = [:]

    /// Incremented when Menu is pressed while scrolled down on a root tab (`Home`, `Movies`, `Series`, `Collections`)
    /// so the tab smoothly scrolls back to row 1 / Hero and focuses the first item before a second Menu opens Sidebar.
    var scrollToTopTickByTab: [String: Int] = [:]

    /// Incremented when a leading-edge UIKit focus control receives an unhandled `.leftArrow` press at root level.
    var sidebarOpenRequestCount: Int = 0

    /// Direct Play/Pause shortcut request launched immediately into `PlayerView` without entering Detail first.
    var pendingDirectPlayback: AuraDirectPlaybackRequest?

    /// Root-level destination pushed from Hold-OK quick action menus anywhere in the app.
    var pendingContextNavigation: AuraContextNavigationTarget?
    var pendingContextTabKey: String?

    /// Root-level destination pushed from Addon catalog quick action menus when TMDB resolution falls back.
    var pendingAddonNavigation: StremioMetaPreview?
    var pendingAddonTabKey: String?

    /// Reactive indicator used by the floating sidebar overlay so pushed detail views hide the root pill.
    var hasActiveDetail: Bool = false

    /// Reactive indicator set by SettingsView whenever a nested settings form is pushed onto its stack.
    var hasActiveNestedSettings: Bool = false

    /// Incremented when returning inside a detail view or switching back cleanly.
    @ObservationIgnored var activeTabKey: String = "Home"
    @ObservationIgnored private var lastFocusedItemByTab: [String: String] = [:]
    @ObservationIgnored private var lastScrollItemByTab: [String: String] = [:]
    @ObservationIgnored private var detailDismissStack: [(id: UUID, dismiss: () -> Void)] = []
    @ObservationIgnored private var pendingRestoreTask: Task<Void, Never>?
    @ObservationIgnored private(set) var lastFocusMoveTime: CFAbsoluteTime = 0
    @ObservationIgnored private(set) var focusMoveGeneration: UInt64 = 0
    @ObservationIgnored private var focusObserverToken: NSObjectProtocol?

    private init() {
        focusObserverToken = NotificationCenter.default.addObserver(
            forName: UIFocusSystem.didUpdateNotification,
            object: nil,
            queue: .main
        ) { notification in
            let context = notification.userInfo?[UIFocusSystem.focusUpdateContextUserInfoKey] as? UIFocusUpdateContext
            let prev = context?.previouslyFocusedItem as AnyObject?
            let next = context?.nextFocusedItem as AnyObject?
            guard prev !== next else { return }
            MainActor.assumeIsolated {
                AuraNavigationMemory.shared.noteRealFocusMovement()
            }
        }
    }

    func noteRealFocusMovement() {
        lastFocusMoveTime = CFAbsoluteTimeGetCurrent()
        focusMoveGeneration &+= 1
    }

    @ObservationIgnored private var isScrolledDownByTab: [String: Bool] = [:]
    @ObservationIgnored private var pendingInitialTargetByTab: [String: (itemId: String, expiresAt: CFAbsoluteTime)] = [:]

    func restoreTick(for tabKey: String) -> Int {
        restoreTickByTab[tabKey] ?? 0
    }

    func scrollToTopTick(for tabKey: String) -> Int {
        scrollToTopTickByTab[tabKey] ?? 0
    }

    func setTabScrolledDown(_ scrolledDown: Bool, for tabKey: String) {
        isScrolledDownByTab[tabKey] = scrolledDown
    }

    /// Apple TV HIG Menu-to-Top handler: if the active root tab is scrolled below row 1 / Hero,
    /// triggers a smooth scroll-to-top + first-item focus and returns `true` (consuming Menu).
    /// Returns `false` when already at the top so the caller opens the SideBar.
    func handleRootMenuPress(for tabKey: String) -> Bool {
        guard isScrolledDownByTab[tabKey] == true else { return false }
        isScrolledDownByTab[tabKey] = false
        scrollToTopTickByTab[tabKey, default: 0] += 1
        return true
    }

    /// Sets a timestamp-bounded focus target and triggers restore so transient default focus yields cleanly (zero `Task.sleep`).
    func requestProgrammaticFocus(tab tabKey: String, itemId: String, scrollId: String? = nil) {
        pendingInitialTargetByTab[tabKey] = (itemId: itemId, expiresAt: CFAbsoluteTimeGetCurrent() + 1.5)
        recordFocus(tab: tabKey, itemId: itemId, scrollId: scrollId, force: true)
        requestRestoreFocus(for: tabKey)
    }

    /// Arms the tab-return focus guard synchronously BEFORE re-enabling/showing a tab
    /// so default-focusable views (like HeroSlideButton) yield on frame 0 without firing restoreTick prematurely.
    func armTabReturnFocusGuard(tab tabKey: String) {
        guard let remembered = lastFocusedItemByTab[tabKey],
              !(tabKey == "Home" && remembered == "home_hero") else {
            return
        }
        pendingInitialTargetByTab[tabKey] = (itemId: remembered, expiresAt: CFAbsoluteTimeGetCurrent() + 1.5)
    }

    /// Guards transient default focus when returning to a tab without `Task.sleep` timers.
    func prepareTabReturnFocusGuard(tab tabKey: String) {
        guard let remembered = lastFocusedItemByTab[tabKey],
              !(tabKey == "Home" && remembered == "home_hero") else {
            return
        }
        pendingInitialTargetByTab[tabKey] = (itemId: remembered, expiresAt: CFAbsoluteTimeGetCurrent() + 1.5)
        requestRestoreFocus(for: tabKey)
    }

    func pendingFocusTarget(for tabKey: String) -> String? {
        guard let entry = pendingInitialTargetByTab[tabKey] else { return nil }
        if CFAbsoluteTimeGetCurrent() > entry.expiresAt {
            pendingInitialTargetByTab.removeValue(forKey: tabKey)
            return nil
        }
        return entry.itemId
    }

    func shouldYieldInitialFocus(tab tabKey: String, currentItemId: String) -> Bool {
        guard let pending = pendingFocusTarget(for: tabKey) else { return false }
        return pending != currentItemId
    }

    func clearPendingFocusTarget(for tabKey: String, expectedItemId: String? = nil) {
        guard let current = pendingInitialTargetByTab[tabKey]?.itemId else { return }
        if expectedItemId == nil || expectedItemId == current {
            pendingInitialTargetByTab.removeValue(forKey: tabKey)
        }
    }

    /// Writes focused item IDs into non-reactive storage so leaf card focus moves NEVER re-evaluate parent grids.
    func recordFocus(tab tabKey: String, itemId: String, scrollId: String? = nil, force: Bool = false) {
        if !force, let pending = pendingFocusTarget(for: tabKey), pending != itemId {
            return
        }
        if !force, pendingFocusTarget(for: tabKey) == itemId {
            pendingInitialTargetByTab.removeValue(forKey: tabKey)
        }
        if lastFocusedItemByTab[tabKey] != itemId {
            noteRealFocusMovement()
        }
        lastFocusedItemByTab[tabKey] = itemId
        if let scrollId {
            lastScrollItemByTab[tabKey] = scrollId
        } else {
            lastScrollItemByTab[tabKey] = itemId
        }
    }

    func lastFocusedId(for tabKey: String) -> String? {
        lastFocusedItemByTab[tabKey]
    }

    func lastScrollId(for tabKey: String) -> String? {
        lastScrollItemByTab[tabKey] ?? lastFocusedItemByTab[tabKey]
    }

    func requestRestoreFocus(for tabKey: String) {
        restoreTickByTab[tabKey, default: 0] += 1
    }

    func requestOpenSidebar() {
        guard !hasActiveDetail && !hasActiveNestedSettings else { return }
        sidebarOpenRequestCount &+= 1
    }

    /// Prevents orphaned focus targets when a focused Watchlist or Continue Watching item is removed.
    @discardableResult
    func reconcileFocusedItem(tab tabKey: String, prefix: String, validIds: [String]) -> Bool {
        guard let current = lastFocusedItemByTab[tabKey], current.hasPrefix(prefix), !validIds.contains(current) else {
            return false
        }
        if let fallback = validIds.first {
            recordFocus(tab: tabKey, itemId: fallback)
            return true
        }
        lastFocusedItemByTab.removeValue(forKey: tabKey)
        if let scroll = lastScrollItemByTab[tabKey], scroll.hasPrefix(prefix) {
            lastScrollItemByTab.removeValue(forKey: tabKey)
        }
        return false
    }

    func pushDetail(id: UUID, dismiss: @escaping () -> Void) {
        detailDismissStack.removeAll { $0.id == id }
        detailDismissStack.append((id: id, dismiss: dismiss))
        if !hasActiveDetail {
            hasActiveDetail = true
        }
    }

    func popDetail(id: UUID) {
        let wasActive = !detailDismissStack.isEmpty
        detailDismissStack.removeAll { $0.id == id }
        if detailDismissStack.isEmpty && hasActiveDetail {
            hasActiveDetail = false
        }
        if wasActive && detailDismissStack.isEmpty {
            let tab = activeTabKey
            let expectedTarget = lastFocusedItemByTab[tab]
            if let expectedTarget {
                pendingInitialTargetByTab[tab] = (itemId: expectedTarget, expiresAt: CFAbsoluteTimeGetCurrent() + 1.5)
            }
            pendingRestoreTask?.cancel()
            pendingRestoreTask = Task { @MainActor in
                await Task.yield()
                guard !Task.isCancelled, AuraNavigationMemory.shared.detailDismissStack.isEmpty else { return }
                AuraNavigationMemory.shared.requestRestoreFocus(for: tab)
                await Task.yield()
                if !Task.isCancelled, let expectedTarget {
                    AuraNavigationMemory.shared.clearPendingFocusTarget(for: tab, expectedItemId: expectedTarget)
                }
            }
        }
    }
}
