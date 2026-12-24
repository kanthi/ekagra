import Foundation

/// Pure-Foundation geometry types for floating timer placement math (no AppKit/CoreGraphics).
public struct PlacementPoint: Codable, Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public var isFinite: Bool {
        x.isFinite && y.isFinite
    }
}

public struct PlacementSize: Codable, Equatable, Sendable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }

    public var isFinite: Bool {
        width.isFinite && height.isFinite
    }
}

public struct PlacementRect: Codable, Equatable, Sendable {
    public var origin: PlacementPoint
    public var size: PlacementSize

    public init(origin: PlacementPoint, size: PlacementSize) {
        self.origin = origin
        self.size = size
    }

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.origin = PlacementPoint(x: x, y: y)
        self.size = PlacementSize(width: width, height: height)
    }

    public var width: Double { size.width }
    public var height: Double { size.height }
    public var minX: Double { origin.x }
    public var maxX: Double { origin.x + size.width }
    public var minY: Double { origin.y }
    public var maxY: Double { origin.y + size.height }
    public var midX: Double { origin.x + size.width * 0.5 }
    public var midY: Double { origin.y + size.height * 0.5 }
    public var center: PlacementPoint { PlacementPoint(x: midX, y: midY) }

    public var isFinite: Bool {
        origin.isFinite && size.isFinite
            && minX.isFinite && maxX.isFinite
            && minY.isFinite && maxY.isFinite
    }

    public func contains(_ point: PlacementPoint) -> Bool {
        guard isFinite, point.isFinite else { return false }
        return point.x >= minX && point.x <= maxX && point.y >= minY && point.y <= maxY
    }

    public func intersectionArea(with other: PlacementRect) -> Double {
        guard isFinite, other.isFinite else { return 0 }
        let xOverlap = min(maxX, other.maxX) - max(minX, other.minX)
        let yOverlap = min(maxY, other.maxY) - max(minY, other.minY)
        guard xOverlap > 0, yOverlap > 0 else { return 0 }
        return xOverlap * yOverlap
    }

    public func distanceSquared(to point: PlacementPoint) -> Double {
        guard isFinite, point.isFinite else { return .infinity }
        let dx: Double
        if point.x < minX {
            dx = minX - point.x
        } else if point.x > maxX {
            dx = point.x - maxX
        } else {
            dx = 0
        }
        let dy: Double
        if point.y < minY {
            dy = minY - point.y
        } else if point.y > maxY {
            dy = point.y - maxY
        } else {
            dy = 0
        }
        return dx * dx + dy * dy
    }

    /// Clamps `proposed` so an item of `itemSize` stays within this rect.
    /// When `itemSize` exceeds the rect along an axis, pins safely to `minX` / `minY`.
    public func clampedOrigin(for itemSize: PlacementSize, proposed: PlacementPoint) -> PlacementPoint {
        let px = proposed.x.isFinite ? proposed.x : minX
        let py = proposed.y.isFinite ? proposed.y : minY
        let maxOriginX = maxX - itemSize.width
        let x = maxOriginX <= minX ? minX : min(max(px, minX), maxOriginX)
        let maxOriginY = maxY - itemSize.height
        let y = maxOriginY <= minY ? minY : min(max(py, minY), maxOriginY)
        return PlacementPoint(x: x, y: y)
    }
}

/// Pure description of an active macOS display.
public struct ScreenDescriptor: Codable, Equatable, Sendable {
    public var id: String
    public var hardwareKey: String?
    public var modelKey: String?
    public var localizedName: String?
    public var frame: PlacementRect
    public var visibleFrame: PlacementRect
    public var topSafeInset: Double
    public var isMain: Bool
    public var isBuiltin: Bool

    public init(
        id: String,
        hardwareKey: String? = nil,
        modelKey: String? = nil,
        localizedName: String? = nil,
        frame: PlacementRect,
        visibleFrame: PlacementRect,
        topSafeInset: Double = 0,
        isMain: Bool = false,
        isBuiltin: Bool = false
    ) {
        self.id = id
        self.hardwareKey = hardwareKey?.isEmpty == false ? hardwareKey : nil
        self.modelKey = modelKey?.isEmpty == false ? modelKey : nil
        self.localizedName = localizedName?.isEmpty == false ? localizedName : nil
        self.frame = frame
        self.visibleFrame = visibleFrame
        self.topSafeInset = topSafeInset
        self.isMain = isMain
        self.isBuiltin = isBuiltin
    }

    public var isValid: Bool {
        !id.isEmpty
            && frame.isFinite
            && visibleFrame.isFinite
            && frame.size.width > 0
            && frame.size.height > 0
            && topSafeInset.isFinite
    }

    /// Usable placement bounds for the floating timer: preserves full left/right/bottom
    /// of `frame` (so placement beside the Dock still works), while clearing both the
    /// menu bar and any physical notch (`topSafeInset`).
    public var timerBounds: PlacementRect {
        let menuBarClearance = max(0, frame.maxY - visibleFrame.maxY)
        let notchClearance = topSafeInset.isFinite ? max(0, topSafeInset) : 0
        let topClearance = max(menuBarClearance, notchClearance)
        let topEdge = frame.maxY - topClearance
        let effectiveHeight = topEdge > frame.minY ? (topEdge - frame.minY) : frame.size.height
        return PlacementRect(x: frame.minX, y: frame.minY, width: frame.size.width, height: effectiveHeight)
    }

    /// Stable token representing this display inside a topology fingerprint.
    /// Prefers hardware-stable identity tiers before falling back to volatile display UUID.
    public var topologyToken: String {
        let raw: String
        if let hw = hardwareKey, !hw.isEmpty {
            raw = hw
        } else if let mk = modelKey, !mk.isEmpty {
            raw = mk
        } else if let name = localizedName, !name.isEmpty {
            raw = "name:\(name)"
        } else {
            raw = id
        }
        return raw.replacingOccurrences(of: "|", with: "_")
    }

    /// Order-independent fingerprint of a set of active displays.
    public static func topologyKey(for screens: [ScreenDescriptor]) -> String {
        screens.map(\.topologyToken).sorted().joined(separator: "|")
    }
}

/// Resolution- and size-resilient coordinate along a single axis.
public enum AxisAnchor: Codable, Equatable, Sendable {
    case minEdge(Double)
    case maxEdge(Double)
    case proportional(Double)

    public static let edgeAnchorThreshold: Double = 120.0

    public var isValid: Bool {
        switch self {
        case .minEdge(let inset), .maxEdge(let inset):
            return inset.isFinite && inset >= 0
        case .proportional(let ratio):
            return ratio.isFinite && ratio >= 0 && ratio <= 1
        }
    }

    public static func capture(
        itemOrigin: Double,
        itemSpan: Double,
        boundsMin: Double,
        boundsMax: Double
    ) -> AxisAnchor {
        let boundsSpan = boundsMax - boundsMin
        guard boundsSpan > 0,
              itemOrigin.isFinite,
              itemSpan.isFinite,
              boundsMin.isFinite,
              boundsMax.isFinite else {
            return .minEdge(0)
        }
        let minInset = max(0, itemOrigin - boundsMin)
        let maxInset = max(0, boundsMax - (itemOrigin + itemSpan))
        let threshold = min(edgeAnchorThreshold, max(0, (boundsSpan - itemSpan) * 0.25))
        if minInset <= threshold && minInset <= maxInset {
            return .minEdge(minInset)
        } else if maxInset <= threshold {
            return .maxEdge(maxInset)
        } else {
            let itemMid = itemOrigin + itemSpan * 0.5
            let ratio = min(1, max(0, (itemMid - boundsMin) / boundsSpan))
            return .proportional(ratio)
        }
    }

    public func resolve(itemSpan: Double, boundsMin: Double, boundsMax: Double) -> Double {
        let boundsSpan = boundsMax - boundsMin
        let maxOrigin = boundsMax - itemSpan
        guard maxOrigin > boundsMin else {
            return boundsMin
        }
        let raw: Double
        switch self {
        case .minEdge(let inset):
            raw = boundsMin + max(0, inset)
        case .maxEdge(let inset):
            raw = boundsMax - itemSpan - max(0, inset)
        case .proportional(let ratio):
            let clampedRatio = min(1, max(0, ratio))
            raw = boundsMin + clampedRatio * boundsSpan - itemSpan * 0.5
        }
        let clamped = min(max(raw, boundsMin), maxOrigin)
        let rounded = clamped.rounded()
        return min(max(rounded, boundsMin), maxOrigin)
    }
}

public struct SavedPlacement: Codable, Equatable, Sendable {
    public var displayID: String
    public var hardwareKey: String?
    public var modelKey: String?
    public var localizedName: String?
    public var horizontal: AxisAnchor
    public var vertical: AxisAnchor
    public var updatedAt: Date

    public init(
        displayID: String,
        hardwareKey: String? = nil,
        modelKey: String? = nil,
        localizedName: String? = nil,
        horizontal: AxisAnchor,
        vertical: AxisAnchor,
        updatedAt: Date
    ) {
        self.displayID = displayID
        self.hardwareKey = hardwareKey?.isEmpty == false ? hardwareKey : nil
        self.modelKey = modelKey?.isEmpty == false ? modelKey : nil
        self.localizedName = localizedName?.isEmpty == false ? localizedName : nil
        self.horizontal = horizontal
        self.vertical = vertical
        self.updatedAt = updatedAt
    }

    public var isValid: Bool {
        !displayID.isEmpty
            && horizontal.isValid
            && vertical.isValid
            && updatedAt.timeIntervalSinceReferenceDate.isFinite
    }

    fileprivate var sanitized: SavedPlacement? {
        guard isValid else { return nil }
        return SavedPlacement(
            displayID: displayID,
            hardwareKey: hardwareKey,
            modelKey: modelKey,
            localizedName: localizedName,
            horizontal: horizontal,
            vertical: vertical,
            updatedAt: updatedAt
        )
    }
}

public enum ResolutionSource: String, Codable, Equatable, Sendable {
    case topology
    case display
    case lastPlacement
    case `default`
}

public struct ResolvedPlacement: Equatable, Sendable {
    public var origin: PlacementPoint
    public var displayID: String
    public var source: ResolutionSource

    public init(origin: PlacementPoint, displayID: String, source: ResolutionSource) {
        self.origin = origin
        self.displayID = displayID
        self.source = source
    }
}

public struct LegacyPlacementV1: Equatable, Sendable {
    public var display: String
    public var x: Double
    public var y: Double

    public init(display: String, x: Double, y: Double) {
        self.display = display
        self.x = x
        self.y = y
    }
}

public struct LegacyPlacementV0: Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// Multi-monitor placement store remembering per-topology and per-display positions.
public struct FloatingTimerPlacementStore: Codable, Equatable, Sendable {
    public static let currentVersion = 2
    public static let maxTopologies = 32
    public static let maxDisplays = 32
    public static let defaultInset: Double = 24.0

    public var version: Int
    public var byTopology: [String: SavedPlacement]
    public var byDisplay: [String: SavedPlacement]
    public var lastPlacement: SavedPlacement?

    public init(
        version: Int = FloatingTimerPlacementStore.currentVersion,
        byTopology: [String: SavedPlacement] = [:],
        byDisplay: [String: SavedPlacement] = [:],
        lastPlacement: SavedPlacement? = nil
    ) {
        self.version = version
        self.byTopology = byTopology
        self.byDisplay = byDisplay
        self.lastPlacement = lastPlacement
    }

    // MARK: - Screen matching & targeting

    /// Unified screen picker used by both drag recording and non-drag clamping:
    /// 1. First valid screen whose `frame` contains `frame.center`
    /// 2. Valid screen with largest positive `intersectionArea` (tie-break: `isMain`, then `id`)
    /// 3. Nearest valid screen by squared distance to `frame.center` (tie-break: `isMain`, then `id`)
    public static func targetScreen(
        for frame: PlacementRect,
        in screens: [ScreenDescriptor]
    ) -> ScreenDescriptor? {
        let valid = screens.filter(\.isValid)
        guard !valid.isEmpty, frame.isFinite else { return nil }
        let center = frame.center

        if let containing = valid.first(where: { $0.frame.contains(center) }) {
            return containing
        }

        let intersecting = valid.compactMap { screen -> (screen: ScreenDescriptor, area: Double)? in
            let area = screen.frame.intersectionArea(with: frame)
            return area > 0 ? (screen, area) : nil
        }
        if let best = intersecting.max(by: { lhs, rhs in
            if lhs.area != rhs.area { return lhs.area < rhs.area }
            return isLowerPriority(lhs.screen, rhs.screen)
        }) {
            return best.screen
        }

        return valid.min(by: { lhs, rhs in
            let dl = lhs.frame.distanceSquared(to: center)
            let dr = rhs.frame.distanceSquared(to: center)
            if dl != dr { return dl < dr }
            return isHigherPriority(lhs, rhs)
        })
    }

    /// Tiered screen matching for a saved placement:
    /// 1. Exact `screen.id == placement.displayID`
    /// 2. Unique `hardwareKey` match (`count == 1`)
    /// 3. Unique `modelKey` match (`count == 1`, excluding proven-different hardware identities)
    /// 4. Unique non-empty `localizedName` match (`count == 1`, excluding proven-different hardware identities)
    public static func matchScreen(
        for placement: SavedPlacement,
        in screens: [ScreenDescriptor]
    ) -> ScreenDescriptor? {
        matchScreenWithTier(for: placement, in: screens)?.screen
    }

    private static func matchScreenWithTier(
        for placement: SavedPlacement,
        in screens: [ScreenDescriptor]
    ) -> (screen: ScreenDescriptor, tier: Int)? {
        if let exact = screens.first(where: { $0.id == placement.displayID }) {
            return (exact, 1)
        }
        if let hw = placement.hardwareKey, !hw.isEmpty {
            let matches = screens.filter { $0.hardwareKey == hw }
            if matches.count == 1 {
                return (matches[0], 2)
            }
        }
        if let mk = placement.modelKey, !mk.isEmpty {
            let matches = screens.filter {
                $0.modelKey == mk && !hasConflictingHardwareIdentity(placement, $0)
            }
            if matches.count == 1 {
                return (matches[0], 3)
            }
        }
        if let name = placement.localizedName, !name.isEmpty {
            let matches = screens.filter {
                $0.localizedName == name && !hasConflictingHardwareIdentity(placement, $0)
            }
            if matches.count == 1 {
                return (matches[0], 4)
            }
        }
        return nil
    }

    private static func hasConflictingHardwareIdentity(
        _ placement: SavedPlacement,
        _ screen: ScreenDescriptor
    ) -> Bool {
        if let phw = placement.hardwareKey, !phw.isEmpty,
           let shw = screen.hardwareKey, !shw.isEmpty,
           phw != shw {
            return true
        }
        if placement.hardwareKey == "builtin" && !screen.isBuiltin {
            return true
        }
        if let phw = placement.hardwareKey, !phw.isEmpty, phw != "builtin", screen.isBuiltin {
            return true
        }
        return false
    }

    // MARK: - Resolution

    /// Resolves the best origin for a timer of `size` across `screens`.
    /// Never mutates the store. Returns `nil` if no valid screens are present.
    public func resolve(
        for size: PlacementSize,
        in screens: [ScreenDescriptor],
        currentDisplayID: String? = nil
    ) -> ResolvedPlacement? {
        let valid = screens.filter(\.isValid)
        guard !valid.isEmpty, size.isFinite, size.width > 0, size.height > 0 else { return nil }

        // Priority 1: Exact active topology match.
        let topoKey = ScreenDescriptor.topologyKey(for: valid)
        if let saved = byTopology[topoKey],
           let target = Self.matchScreen(for: saved, in: valid) {
            return ResolvedPlacement(
                origin: resolveOrigin(for: saved, itemSize: size, on: target),
                displayID: target.id,
                source: .topology
            )
        }

        // Priority 2: Best per-display match among active screens.
        var candidates: [(screen: ScreenDescriptor, saved: SavedPlacement)] = []
        for screen in valid {
            if var exact = byDisplay[screen.id] {
                // Even if an old entry exists under screen.id, prefer a strictly newer
                // uniquely hardware-matched entry (e.g., after port swaps).
                if let hw = screen.hardwareKey, !hw.isEmpty,
                   valid.filter({ $0.hardwareKey == hw }).count == 1 {
                    for saved in byDisplay.values where saved.hardwareKey == hw {
                        if saved.updatedAt > exact.updatedAt
                            || (saved.updatedAt == exact.updatedAt && saved.displayID < exact.displayID) {
                            exact = saved
                        }
                    }
                }
                candidates.append((screen, exact))
                continue
            }
            // Fallback tiered match among stored display entries for this active screen.
            var bestFallback: (saved: SavedPlacement, tier: Int)?
            for saved in byDisplay.values {
                guard let matched = Self.matchScreenWithTier(for: saved, in: valid),
                      matched.screen.id == screen.id else { continue }
                if let current = bestFallback {
                    let isBetter: Bool
                    if matched.tier != current.tier {
                        isBetter = matched.tier < current.tier
                    } else if saved.updatedAt != current.saved.updatedAt {
                        isBetter = saved.updatedAt > current.saved.updatedAt
                    } else {
                        isBetter = saved.displayID < current.saved.displayID
                    }
                    if isBetter {
                        bestFallback = (saved, matched.tier)
                    }
                } else {
                    bestFallback = (saved, matched.tier)
                }
            }
            if let fallback = bestFallback {
                candidates.append((screen, fallback.saved))
            }
        }

        if let chosen = candidates.max(by: { lhs, rhs in
            let lhsCurrent = currentDisplayID != nil && lhs.screen.id == currentDisplayID
            let rhsCurrent = currentDisplayID != nil && rhs.screen.id == currentDisplayID
            if lhsCurrent != rhsCurrent { return !lhsCurrent && rhsCurrent }
            if lhs.saved.updatedAt != rhs.saved.updatedAt {
                return lhs.saved.updatedAt < rhs.saved.updatedAt
            }
            return Self.isLowerPriority(lhs.screen, rhs.screen)
        }) {
            return ResolvedPlacement(
                origin: resolveOrigin(for: chosen.saved, itemSize: size, on: chosen.screen),
                displayID: chosen.screen.id,
                source: .display
            )
        }

        // Priority 3: Last user placement template mapped onto deterministic primary screen.
        let primary = valid.first(where: \.isMain) ?? valid[0]
        if let last = lastPlacement {
            return ResolvedPlacement(
                origin: resolveOrigin(for: last, itemSize: size, on: primary),
                displayID: primary.id,
                source: .lastPlacement
            )
        }

        // Priority 4: Factory default on deterministic primary screen (bottom-right of visibleFrame).
        return ResolvedPlacement(
            origin: factoryDefaultOrigin(for: size, on: primary),
            displayID: primary.id,
            source: .default
        )
    }

    // MARK: - Recording

    /// Records an explicit user drag commit for `frame` in `screens`.
    @discardableResult
    public mutating func recordPlacement(
        frame: PlacementRect,
        in screens: [ScreenDescriptor],
        at now: Date = Date()
    ) -> ResolvedPlacement? {
        let valid = screens.filter(\.isValid)
        guard !valid.isEmpty,
              frame.isFinite,
              frame.size.width > 0,
              frame.size.height > 0,
              let screen = Self.targetScreen(for: frame, in: valid) else {
            return nil
        }

        return record(frame: frame, on: screen, validScreens: valid, at: now)
    }

    private mutating func record(
        frame: PlacementRect,
        on screen: ScreenDescriptor,
        validScreens: [ScreenDescriptor],
        at now: Date
    ) -> ResolvedPlacement {
        let bounds = screen.timerBounds
        let clampedOrigin = clampAndRoundOrigin(proposed: frame.origin, itemSize: frame.size, in: bounds)
        let horizontal = AxisAnchor.capture(
            itemOrigin: clampedOrigin.x,
            itemSpan: frame.size.width,
            boundsMin: bounds.minX,
            boundsMax: bounds.maxX
        )
        let vertical = AxisAnchor.capture(
            itemOrigin: clampedOrigin.y,
            itemSpan: frame.size.height,
            boundsMin: bounds.minY,
            boundsMax: bounds.maxY
        )
        let saved = SavedPlacement(
            displayID: screen.id,
            hardwareKey: screen.hardwareKey,
            modelKey: screen.modelKey,
            localizedName: screen.localizedName,
            horizontal: horizontal,
            vertical: vertical,
            updatedAt: now
        )
        let topoKey = ScreenDescriptor.topologyKey(for: validScreens)
        byTopology[topoKey] = saved
        if let hw = screen.hardwareKey, !hw.isEmpty {
            let activeIDs = Set(validScreens.map(\.id))
            let staleKeys = byDisplay.compactMap { key, entry in
                (key != screen.id && !activeIDs.contains(key) && entry.hardwareKey == hw) ? key : nil
            }
            for key in staleKeys {
                byDisplay.removeValue(forKey: key)
            }
        }
        byDisplay[screen.id] = saved
        lastPlacement = saved
        prune()
        return ResolvedPlacement(origin: clampedOrigin, displayID: screen.id, source: .topology)
    }

    // MARK: - Migration

    /// Migrates legacy v1 (`{display, x, y}`) or v0 (`originX`/`originY`) placements once.
    /// Returns `true` if any placement data was imported.
    @discardableResult
    public mutating func migrate(
        v1: LegacyPlacementV1?,
        v0: LegacyPlacementV0?,
        itemSize: PlacementSize,
        in screens: [ScreenDescriptor],
        at now: Date = Date()
    ) -> Bool {
        let valid = screens.filter(\.isValid)
        guard !valid.isEmpty, itemSize.isFinite, itemSize.width > 0, itemSize.height > 0 else {
            return false
        }

        if let v1, !v1.display.isEmpty, v1.x.isFinite, v1.y.isFinite {
            let matchedScreen: ScreenDescriptor?
            if let exact = valid.first(where: { $0.id == v1.display }) {
                matchedScreen = exact
            } else {
                let nameMatches = valid.filter { $0.localizedName == v1.display }
                matchedScreen = nameMatches.count == 1 ? nameMatches[0] : nil
            }

            if let screen = matchedScreen {
                let rect = PlacementRect(
                    x: screen.frame.minX + v1.x,
                    y: screen.frame.minY + v1.y,
                    width: itemSize.width,
                    height: itemSize.height
                )
                _ = record(frame: rect, on: screen, validScreens: valid, at: now)
                return true
            } else {
                // Absent display: keep in byDisplay only so the current screen still gets a clean
                // default while the old display restores its saved spot when reconnected.
                // Also record v1.display as localizedName so legacy nil-UUID name-based entries
                // can match v2's `name:<localizedName>` displays via Tier 4 on reconnect.
                let saved = SavedPlacement(
                    displayID: v1.display,
                    hardwareKey: nil,
                    modelKey: nil,
                    localizedName: v1.display,
                    horizontal: .minEdge(max(0, v1.x)),
                    vertical: .minEdge(max(0, v1.y)),
                    updatedAt: now
                )
                byDisplay[v1.display] = saved
                prune()
                return true
            }
        }

        if let v0, v0.x.isFinite, v0.y.isFinite {
            let candidate = PlacementRect(x: v0.x, y: v0.y, width: itemSize.width, height: itemSize.height)
            let onScreen = valid.contains(where: {
                $0.frame.contains(candidate.center) || $0.frame.intersectionArea(with: candidate) > 0
            })
            if onScreen {
                return recordPlacement(frame: candidate, in: valid, at: now) != nil
            }
        }

        return false
    }

    // MARK: - Pruning & Serialization

    public mutating func prune() {
        Self.pruneMap(&byTopology, limit: Self.maxTopologies)
        Self.pruneMap(&byDisplay, limit: Self.maxDisplays)
    }

    private static func pruneMap(_ map: inout [String: SavedPlacement], limit: Int) {
        guard map.count > limit else { return }
        let ordered = map.sorted { lhs, rhs in
            if lhs.value.updatedAt != rhs.value.updatedAt {
                return lhs.value.updatedAt < rhs.value.updatedAt
            }
            return lhs.key < rhs.key
        }
        let excess = map.count - limit
        for entry in ordered.prefix(excess) {
            map.removeValue(forKey: entry.key)
        }
    }

    public func encoded() -> Data? {
        try? JSONEncoder().encode(self)
    }

    /// Lenient, sanitizing decoder that rejects unsupported versions and strips corrupt entries.
    public static func decode(_ data: Data) -> FloatingTimerPlacementStore? {
        struct RawStore: Decodable {
            var version: Int
            var byTopology: [String: SavedPlacement]?
            var byDisplay: [String: SavedPlacement]?
            var lastPlacement: SavedPlacement?
        }

        guard let raw = try? JSONDecoder().decode(RawStore.self, from: data),
              raw.version == Self.currentVersion else {
            return nil
        }

        var topologies: [String: SavedPlacement] = [:]
        if let rawTopos = raw.byTopology {
            for (key, value) in rawTopos where !key.isEmpty {
                if let clean = value.sanitized {
                    topologies[key] = clean
                }
            }
        }

        var displays: [String: SavedPlacement] = [:]
        if let rawDisplays = raw.byDisplay {
            for (key, value) in rawDisplays where !key.isEmpty {
                if let clean = value.sanitized {
                    displays[key] = clean
                }
            }
        }

        var store = FloatingTimerPlacementStore(
            version: Self.currentVersion,
            byTopology: topologies,
            byDisplay: displays,
            lastPlacement: raw.lastPlacement?.sanitized
        )
        store.prune()
        return store
    }

    // MARK: - Private helpers

    private func resolveOrigin(
        for placement: SavedPlacement,
        itemSize: PlacementSize,
        on screen: ScreenDescriptor
    ) -> PlacementPoint {
        let bounds = screen.timerBounds
        let x = placement.horizontal.resolve(
            itemSpan: itemSize.width,
            boundsMin: bounds.minX,
            boundsMax: bounds.maxX
        )
        let y = placement.vertical.resolve(
            itemSpan: itemSize.height,
            boundsMin: bounds.minY,
            boundsMax: bounds.maxY
        )
        return PlacementPoint(x: x, y: y)
    }

    private func factoryDefaultOrigin(
        for itemSize: PlacementSize,
        on screen: ScreenDescriptor
    ) -> PlacementPoint {
        let vf = screen.visibleFrame
        let proposed = PlacementPoint(
            x: vf.maxX - itemSize.width - Self.defaultInset,
            y: vf.minY + Self.defaultInset
        )
        return clampAndRoundOrigin(proposed: proposed, itemSize: itemSize, in: screen.timerBounds)
    }

    private func clampAndRoundOrigin(
        proposed: PlacementPoint,
        itemSize: PlacementSize,
        in bounds: PlacementRect
    ) -> PlacementPoint {
        let clamped = bounds.clampedOrigin(for: itemSize, proposed: proposed)
        let rounded = PlacementPoint(x: clamped.x.rounded(), y: clamped.y.rounded())
        return bounds.clampedOrigin(for: itemSize, proposed: rounded)
    }

    /// Returns true if `lhs` has strictly lower deterministic tie-break priority than `rhs`
    /// (for use with `max(by:)` where primary screen and smaller `id` win).
    private static func isLowerPriority(_ lhs: ScreenDescriptor, _ rhs: ScreenDescriptor) -> Bool {
        if lhs.isMain != rhs.isMain { return !lhs.isMain && rhs.isMain }
        return lhs.id > rhs.id
    }

    /// Returns true if `lhs` has strictly higher deterministic tie-break priority than `rhs`
    /// (for use with `min(by:)` where primary screen and smaller `id` win).
    private static func isHigherPriority(_ lhs: ScreenDescriptor, _ rhs: ScreenDescriptor) -> Bool {
        if lhs.isMain != rhs.isMain { return lhs.isMain && !rhs.isMain }
        return lhs.id < rhs.id
    }
}
