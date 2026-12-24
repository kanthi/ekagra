import XCTest
@testable import EkagraCore

final class FloatingTimerPlacementTests: XCTestCase {
    private let standardSize = PlacementSize(width: 168, height: 44)
    private let compactSize = PlacementSize(width: 124, height: 36)
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    // MARK: - Fixtures

    private func builtinScreen(
        id: String = "BUILTIN-UUID",
        width: Double = 1512,
        height: Double = 982,
        originX: Double = 0,
        originY: Double = 0,
        menuBarHeight: Double = 38,
        dockHeight: Double = 70,
        topSafeInset: Double = 38,
        isMain: Bool = true
    ) -> ScreenDescriptor {
        let frame = PlacementRect(x: originX, y: originY, width: width, height: height)
        let visible = PlacementRect(
            x: originX,
            y: originY + dockHeight,
            width: width,
            height: height - menuBarHeight - dockHeight
        )
        return ScreenDescriptor(
            id: id,
            hardwareKey: "builtin",
            modelKey: nil,
            localizedName: "Built-in Retina Display",
            frame: frame,
            visibleFrame: visible,
            topSafeInset: topSafeInset,
            isMain: isMain,
            isBuiltin: true
        )
    }

    private func externalScreen(
        id: String,
        hardwareKey: String? = "edid:4268:41234:987654",
        modelKey: String? = "model:4268:41234",
        localizedName: String? = "Studio Display",
        originX: Double = 1512,
        originY: Double = 0,
        width: Double = 2560,
        height: Double = 1440,
        menuBarHeight: Double = 25,
        dockHeight: Double = 0,
        topSafeInset: Double = 0,
        isMain: Bool = false
    ) -> ScreenDescriptor {
        let frame = PlacementRect(x: originX, y: originY, width: width, height: height)
        let visible = PlacementRect(
            x: originX,
            y: originY + dockHeight,
            width: width,
            height: height - menuBarHeight - dockHeight
        )
        return ScreenDescriptor(
            id: id,
            hardwareKey: hardwareKey,
            modelKey: modelKey,
            localizedName: localizedName,
            frame: frame,
            visibleFrame: visible,
            topSafeInset: topSafeInset,
            isMain: isMain,
            isBuiltin: false
        )
    }

    private func sidecarScreen(
        id: String,
        originX: Double = -1194,
        originY: Double = 0,
        width: Double = 1194,
        height: Double = 834,
        localizedName: String = "iPad"
    ) -> ScreenDescriptor {
        let frame = PlacementRect(x: originX, y: originY, width: width, height: height)
        let visible = PlacementRect(x: originX, y: originY, width: width, height: height - 25)
        return ScreenDescriptor(
            id: id,
            hardwareKey: nil,
            modelKey: nil,
            localizedName: localizedName,
            frame: frame,
            visibleFrame: visible,
            topSafeInset: 0,
            isMain: false,
            isBuiltin: false
        )
    }

    // MARK: - 1. Dual -> Single -> Dual Round-Trip

    func testDualToSingleToDualRoundTripWithoutClobbering() {
        var store = FloatingTimerPlacementStore()
        let laptop = builtinScreen()
        let extA = externalScreen(id: "EXT-A", originX: 1512, originY: 0)
        let dual = [laptop, extA]
        let single = [laptop]

        // User drags timer onto External A top-right (30pt from right, 20pt below menu bar).
        let dualTargetOrigin = PlacementPoint(
            x: extA.timerBounds.maxX - standardSize.width - 30,
            y: extA.timerBounds.maxY - standardSize.height - 20
        )
        let recDual = store.recordPlacement(
            frame: PlacementRect(origin: dualTargetOrigin, size: standardSize),
            in: dual,
            at: t0
        )
        XCTAssertEqual(recDual?.displayID, "EXT-A")
        XCTAssertEqual(recDual?.origin, dualTargetOrigin)

        // Unplug external -> Single (Built-in). Never had a Single placement, so falls back cleanly.
        let beforeSingleDrag = store.resolve(for: standardSize, in: single)
        XCTAssertEqual(beforeSingleDrag?.displayID, "BUILTIN-UUID")
        XCTAssertEqual(beforeSingleDrag?.source, .lastPlacement)
        // Top-right corner anchor preserved cleanly on laptop!
        XCTAssertEqual(beforeSingleDrag?.origin.x, laptop.timerBounds.maxX - standardSize.width - 30)
        XCTAssertEqual(beforeSingleDrag?.origin.y, laptop.timerBounds.maxY - standardSize.height - 20)

        // User rearranges on Single to bottom-left (20pt, 90pt).
        let singleTargetOrigin = PlacementPoint(x: 20, y: 90)
        _ = store.recordPlacement(
            frame: PlacementRect(origin: singleTargetOrigin, size: standardSize),
            in: single,
            at: t0.addingTimeInterval(60)
        )

        // Reconnect External A -> restores EXACT Dual position on External A.
        let backToDual = store.resolve(for: standardSize, in: dual, currentDisplayID: "BUILTIN-UUID")
        XCTAssertEqual(backToDual?.source, .topology)
        XCTAssertEqual(backToDual?.displayID, "EXT-A")
        XCTAssertEqual(backToDual?.origin, dualTargetOrigin)

        // Disconnect again -> restores EXACT Single position on Built-in.
        let backToSingle = store.resolve(for: standardSize, in: single, currentDisplayID: "EXT-A")
        XCTAssertEqual(backToSingle?.source, .topology)
        XCTAssertEqual(backToSingle?.displayID, "BUILTIN-UUID")
        XCTAssertEqual(backToSingle?.origin, singleTargetOrigin)
    }

    // MARK: - 2. Same Display, Different Topologies

    func testSameDisplayRemembersDifferentPositionsPerTopology() {
        var store = FloatingTimerPlacementStore()
        let laptop = builtinScreen()
        let extA = externalScreen(id: "EXT-A")
        let dual = [laptop, extA]
        let single = [laptop]

        // Built-in top-left in Dual.
        let dualBuiltinOrigin = PlacementPoint(
            x: 16,
            y: laptop.timerBounds.maxY - standardSize.height - 16
        )
        _ = store.recordPlacement(
            frame: PlacementRect(origin: dualBuiltinOrigin, size: standardSize),
            in: dual,
            at: t0
        )

        // Built-in bottom-right in Single.
        let singleBuiltinOrigin = PlacementPoint(
            x: laptop.timerBounds.maxX - standardSize.width - 24,
            y: 24
        )
        _ = store.recordPlacement(
            frame: PlacementRect(origin: singleBuiltinOrigin, size: standardSize),
            in: single,
            at: t0.addingTimeInterval(30)
        )

        // Toggling Dual <-> Single switches accurately between both positions on the same display.
        let resolvedDual = store.resolve(for: standardSize, in: dual)
        XCTAssertEqual(resolvedDual?.source, .topology)
        XCTAssertEqual(resolvedDual?.displayID, "BUILTIN-UUID")
        XCTAssertEqual(resolvedDual?.origin, dualBuiltinOrigin)

        let resolvedSingle = store.resolve(for: standardSize, in: single)
        XCTAssertEqual(resolvedSingle?.source, .topology)
        XCTAssertEqual(resolvedSingle?.displayID, "BUILTIN-UUID")
        XCTAssertEqual(resolvedSingle?.origin, singleBuiltinOrigin)
    }

    // MARK: - 3. Multiple Distinct Topologies

    func testMultipleDistinctTopologiesIndependent() {
        var store = FloatingTimerPlacementStore()
        let laptop = builtinScreen()
        let homeExt = externalScreen(id: "HOME-UUID", hardwareKey: "edid:1:1:1001", modelKey: "model:1:1", localizedName: "Home 4K")
        let officeExt = externalScreen(id: "OFFICE-UUID", hardwareKey: "edid:2:2:2002", modelKey: "model:2:2", localizedName: "Office 5K", width: 2880, height: 1620)
        let thirdExt = externalScreen(id: "THIRD-UUID", hardwareKey: "edid:3:3:3003", modelKey: "model:3:3", localizedName: "Vertical", originX: -1080, originY: 0, width: 1080, height: 1920)
        let ipad = sidecarScreen(id: "IPAD-UUID")
        let clamshellHome = externalScreen(id: "HOME-UUID", hardwareKey: "edid:1:1:1001", modelKey: "model:1:1", localizedName: "Home 4K", originX: 0, originY: 0, isMain: true)

        let topologies: [(screens: [ScreenDescriptor], target: PlacementPoint, expectedID: String)] = [
            ([laptop, homeExt], PlacementPoint(x: homeExt.frame.minX + 40, y: 120), "HOME-UUID"),
            ([laptop, officeExt], PlacementPoint(x: officeExt.frame.maxX - standardSize.width - 40, y: officeExt.timerBounds.maxY - standardSize.height - 20), "OFFICE-UUID"),
            ([laptop, officeExt, thirdExt], PlacementPoint(x: thirdExt.frame.minX + 50, y: 800), "THIRD-UUID"),
            ([laptop], PlacementPoint(x: 60, y: 60), "BUILTIN-UUID"),
            ([clamshellHome], PlacementPoint(x: 1200, y: 700), "HOME-UUID"),
            ([laptop, ipad], PlacementPoint(x: ipad.frame.minX + 20, y: 30), "IPAD-UUID"),
        ]

        for (index, item) in topologies.enumerated() {
            _ = store.recordPlacement(
                frame: PlacementRect(origin: item.target, size: standardSize),
                in: item.screens,
                at: t0.addingTimeInterval(Double(index) * 10)
            )
        }

        for item in topologies {
            let resolved = store.resolve(for: standardSize, in: item.screens)
            XCTAssertEqual(resolved?.source, .topology)
            XCTAssertEqual(resolved?.displayID, item.expectedID)
            XCTAssertEqual(resolved?.origin, item.target)
        }
    }

    // MARK: - 4. Hardware-Key, Model-Key, LocalizedName Resilience & Duplicate Displays

    func testHardwareKeyPortSwapRecovery() {
        var store = FloatingTimerPlacementStore()
        let laptop = builtinScreen()
        let extPort1 = externalScreen(id: "UUID-PORT-1", hardwareKey: "edid:10:20:55555", modelKey: "model:10:20")
        let target = PlacementPoint(x: extPort1.frame.minX + 32, y: 40)
        _ = store.recordPlacement(frame: PlacementRect(origin: target, size: standardSize), in: [laptop, extPort1], at: t0)

        // Monitor moved to a different USB-C port -> new UUID, same hardwareKey.
        let extPort2 = externalScreen(id: "UUID-PORT-2", hardwareKey: "edid:10:20:55555", modelKey: "model:10:20")
        let resolved = store.resolve(for: standardSize, in: [laptop, extPort2])
        XCTAssertEqual(resolved?.source, .topology)
        XCTAssertEqual(resolved?.displayID, "UUID-PORT-2")
        XCTAssertEqual(resolved?.origin, target)
    }

    func testBuiltinMatchesEvenIfUUIDChanges() {
        var store = FloatingTimerPlacementStore()
        let laptopOld = builtinScreen(id: "BUILTIN-OLD")
        let target = PlacementPoint(x: 50, y: 80)
        _ = store.recordPlacement(frame: PlacementRect(origin: target, size: standardSize), in: [laptopOld], at: t0)

        let laptopNew = builtinScreen(id: "BUILTIN-NEW")
        let resolved = store.resolve(for: standardSize, in: [laptopNew])
        XCTAssertEqual(resolved?.source, .topology)
        XCTAssertEqual(resolved?.displayID, "BUILTIN-NEW")
        XCTAssertEqual(resolved?.origin, target)
    }

    func testModelKeyPortSwapRecoveryWhenSerialIsZero() {
        var store = FloatingTimerPlacementStore()
        let extPort1 = externalScreen(
            id: "SERIAL0-PORT-1",
            hardwareKey: nil,
            modelKey: "model:7789:3001",
            localizedName: "LG UltraFine",
            originX: 0,
            originY: 0,
            isMain: true
        )
        let target = PlacementPoint(x: 44, y: 55)
        _ = store.recordPlacement(frame: PlacementRect(origin: target, size: standardSize), in: [extPort1], at: t0)

        // Plugged into another port -> UUID changed, hardwareKey is still nil, modelKey uniquely matches.
        let extPort2 = externalScreen(
            id: "SERIAL0-PORT-2",
            hardwareKey: nil,
            modelKey: "model:7789:3001",
            localizedName: "LG UltraFine",
            originX: 0,
            originY: 0,
            isMain: true
        )
        let resolved = store.resolve(for: standardSize, in: [extPort2])
        XCTAssertEqual(resolved?.source, .topology)
        XCTAssertEqual(resolved?.displayID, "SERIAL0-PORT-2")
        XCTAssertEqual(resolved?.origin, target)
    }

    func testLocalizedNameSidecarRecoveryAcrossUUIDRotation() {
        var store = FloatingTimerPlacementStore()
        let laptop = builtinScreen()
        let ipadSession1 = sidecarScreen(id: "IPAD-SESSION-1", localizedName: "King's iPad")

        // Place on Sidecar iPad in Dual.
        let ipadOrigin = PlacementPoint(x: ipadSession1.frame.minX + 28, y: 48)
        _ = store.recordPlacement(frame: PlacementRect(origin: ipadOrigin, size: standardSize), in: [laptop, ipadSession1], at: t0)

        // Disconnect to Single and drag on Built-in (newer timestamp, currentDisplayID becomes laptop.id).
        _ = store.recordPlacement(
            frame: PlacementRect(x: 30, y: 30, width: standardSize.width, height: standardSize.height),
            in: [laptop],
            at: t0.addingTimeInterval(60)
        )

        // Next session: Sidecar iPad gets a fresh UUID while currentDisplayID is still laptop.id.
        let ipadSession2 = sidecarScreen(id: "IPAD-SESSION-2", localizedName: "King's iPad")
        let resolved = store.resolve(for: standardSize, in: [laptop, ipadSession2], currentDisplayID: laptop.id)
        XCTAssertEqual(resolved?.source, .topology)
        XCTAssertEqual(resolved?.displayID, "IPAD-SESSION-2")
        XCTAssertEqual(resolved?.origin, ipadOrigin)
        // Re-recording on reconnect reuses the same topology key (no topology cap churn).
        _ = store.recordPlacement(frame: PlacementRect(origin: ipadOrigin, size: standardSize), in: [laptop, ipadSession2], at: t0.addingTimeInterval(120))
        XCTAssertEqual(store.byTopology.count, 2) // Single + Dual(laptop+iPad)
    }

    func testDualSingleDualSerialZeroPortSwapWithBuiltInCurrentDisplayID() {
        var store = FloatingTimerPlacementStore()
        let laptop = builtinScreen()
        let extPort1 = externalScreen(
            id: "SERIAL0-PORT-1",
            hardwareKey: nil,
            modelKey: "model:7789:3001",
            localizedName: "LG UltraFine",
            originX: 1512,
            originY: 0,
            isMain: false
        )
        let dualOrigin = PlacementPoint(x: extPort1.frame.minX + 44, y: 55)
        _ = store.recordPlacement(frame: PlacementRect(origin: dualOrigin, size: standardSize), in: [laptop, extPort1], at: t0)

        // Unplug to Single and drag on Built-in (newer timestamp).
        let singleOrigin = PlacementPoint(x: 24, y: 80)
        _ = store.recordPlacement(frame: PlacementRect(origin: singleOrigin, size: standardSize), in: [laptop], at: t0.addingTimeInterval(60))

        // Plug serial==0 external into a different USB-C port (new UUID) while currentDisplayID == laptop.id.
        let extPort2 = externalScreen(
            id: "SERIAL0-PORT-2",
            hardwareKey: nil,
            modelKey: "model:7789:3001",
            localizedName: "LG UltraFine",
            originX: 1512,
            originY: 0,
            isMain: false
        )
        let resolved = store.resolve(for: standardSize, in: [laptop, extPort2], currentDisplayID: laptop.id)
        XCTAssertEqual(resolved?.source, .topology)
        XCTAssertEqual(resolved?.displayID, "SERIAL0-PORT-2")
        XCTAssertEqual(resolved?.origin, dualOrigin)
    }

    func testPortSwapBackToOriginalPortDoesNotRestoreStaleDisplayEntry() {
        var store = FloatingTimerPlacementStore()
        let extPort1 = externalScreen(id: "UUID-PORT-1", hardwareKey: "edid:10:20:55555", modelKey: "model:10:20", originX: 0, originY: 0, isMain: true)
        let posT0 = PlacementPoint(x: 40, y: 40)
        _ = store.recordPlacement(frame: PlacementRect(origin: posT0, size: standardSize), in: [extPort1], at: t0)

        // Move to Port 2 and drag to a new position at t1 > t0.
        let extPort2 = externalScreen(id: "UUID-PORT-2", hardwareKey: "edid:10:20:55555", modelKey: "model:10:20", originX: 0, originY: 0, isMain: true)
        let posT1 = PlacementPoint(x: extPort2.timerBounds.maxX - standardSize.width - 50, y: 300)
        _ = store.recordPlacement(frame: PlacementRect(origin: posT1, size: standardSize), in: [extPort2], at: t0.addingTimeInterval(60))

        // Stale UUID-PORT-1 entry was evicted from byDisplay.
        XCTAssertNil(store.byDisplay["UUID-PORT-1"])
        XCTAssertNotNil(store.byDisplay["UUID-PORT-2"])

        // Move back to Port 1 AND add an unseen monitor -> forces byTopology miss -> Priority 2 (byDisplay).
        let unseen = sidecarScreen(id: "UNSEEN-IPAD")
        let resolved = store.resolve(for: standardSize, in: [extPort1, unseen])
        XCTAssertEqual(resolved?.source, .display)
        XCTAssertEqual(resolved?.displayID, "UUID-PORT-1")
        XCTAssertEqual(resolved?.origin, posT1)

        // Also verify resolve Priority 2 prefers strictly newer hardwareKey entry even if a pre-existing
        // store has both stale UUID-PORT-1 (t0) and newer UUID-PORT-2 (t1).
        var legacyDualMapStore = store
        legacyDualMapStore.byDisplay["UUID-PORT-1"] = SavedPlacement(
            displayID: "UUID-PORT-1",
            hardwareKey: "edid:10:20:55555",
            modelKey: "model:10:20",
            horizontal: .minEdge(40),
            vertical: .minEdge(40),
            updatedAt: t0
        )
        let resolvedFromDirty = legacyDualMapStore.resolve(for: standardSize, in: [extPort1, unseen])
        XCTAssertEqual(resolvedFromDirty?.source, .display)
        XCTAssertEqual(resolvedFromDirty?.displayID, "UUID-PORT-1")
        XCTAssertEqual(resolvedFromDirty?.origin, posT1)
    }

    func testDuplicateSerialZeroOneMonitorPortSwapped() {
        let left = externalScreen(
            id: "DUAL-ZERO-LEFT",
            hardwareKey: nil,
            modelKey: "model:4268:9999",
            localizedName: "Dell U2723QE",
            originX: 0,
            originY: 0,
            isMain: true
        )
        let right = externalScreen(
            id: "DUAL-ZERO-RIGHT",
            hardwareKey: nil,
            modelKey: "model:4268:9999",
            localizedName: "Dell U2723QE",
            originX: 2560,
            originY: 0,
            isMain: false
        )
        let rightSwapped = externalScreen(
            id: "DUAL-ZERO-RIGHT-NEWPORT",
            hardwareKey: nil,
            modelKey: "model:4268:9999",
            localizedName: "Dell U2723QE",
            originX: 2560,
            originY: 0,
            isMain: false
        )

        // Case A: Timer was on the UNCHANGED monitor (left); right monitor moves to a new port.
        var storeA = FloatingTimerPlacementStore()
        let leftOrigin = PlacementPoint(x: 40, y: 60)
        _ = storeA.recordPlacement(frame: PlacementRect(origin: leftOrigin, size: standardSize), in: [left, right], at: t0)
        let resolvedA = storeA.resolve(for: standardSize, in: [left, rightSwapped])
        XCTAssertEqual(resolvedA?.source, .topology)
        XCTAssertEqual(resolvedA?.displayID, "DUAL-ZERO-LEFT")
        XCTAssertEqual(resolvedA?.origin, leftOrigin)

        // Case B: Timer was on the SWAPPED monitor (right); right monitor moves to a new port.
        // Ambiguous modelKey/localizedName (count == 2) must not falsely guess left; falls back cleanly.
        var storeB = FloatingTimerPlacementStore()
        let rightOrigin = PlacementPoint(x: right.frame.minX + 60, y: 80)
        _ = storeB.recordPlacement(frame: PlacementRect(origin: rightOrigin, size: standardSize), in: [left, right], at: t0)
        let resolvedB = storeB.resolve(for: standardSize, in: [left, rightSwapped])
        XCTAssertEqual(resolvedB?.source, .lastPlacement)
        XCTAssertEqual(resolvedB?.displayID, "DUAL-ZERO-LEFT")
    }

    func testDuplicateIdenticalMonitorsWithZeroSerialStayDistinctViaUUID() {
        var store = FloatingTimerPlacementStore()
        let leftMonitor = externalScreen(
            id: "DUAL-ZERO-LEFT",
            hardwareKey: nil,
            modelKey: "model:4268:9999",
            localizedName: "Dell U2723QE",
            originX: 0,
            originY: 0,
            isMain: true
        )
        let rightMonitor = externalScreen(
            id: "DUAL-ZERO-RIGHT",
            hardwareKey: nil,
            modelKey: "model:4268:9999",
            localizedName: "Dell U2723QE",
            originX: 2560,
            originY: 0,
            isMain: false
        )
        let screens = [leftMonitor, rightMonitor]

        // Place on right monitor.
        let rightOrigin = PlacementPoint(x: rightMonitor.frame.minX + 60, y: 80)
        _ = store.recordPlacement(frame: PlacementRect(origin: rightOrigin, size: standardSize), in: screens, at: t0)

        // Exact topology & UUID resolves unambiguously to right monitor.
        let resolved = store.resolve(for: standardSize, in: screens)
        XCTAssertEqual(resolved?.source, .topology)
        XCTAssertEqual(resolved?.displayID, "DUAL-ZERO-RIGHT")
        XCTAssertEqual(resolved?.origin, rightOrigin)

        // If BOTH UUIDs are replaced by two unseen UUIDs with identical modelKey/localizedName,
        // ambiguous modelKey/localizedName must NOT match either display in byDisplay.
        let unknownLeft = externalScreen(
            id: "UNKNOWN-LEFT",
            hardwareKey: nil,
            modelKey: "model:4268:9999",
            localizedName: "Dell U2723QE",
            originX: 0,
            originY: 0,
            isMain: true
        )
        let unknownRight = externalScreen(
            id: "UNKNOWN-RIGHT",
            hardwareKey: nil,
            modelKey: "model:4268:9999",
            localizedName: "Dell U2723QE",
            originX: 2560,
            originY: 0,
            isMain: false
        )
        XCTAssertNil(FloatingTimerPlacementStore.matchScreen(for: store.lastPlacement!, in: [unknownLeft, unknownRight]))
        let fallback = store.resolve(for: standardSize, in: [unknownLeft, unknownRight])
        XCTAssertEqual(fallback?.source, .lastPlacement)
        XCTAssertEqual(fallback?.displayID, "UNKNOWN-LEFT")
    }

    func testDifferentHardwareSerialsDoNotFalselyMatchViaModelKey() {
        var store = FloatingTimerPlacementStore()
        let monitor1 = externalScreen(
            id: "M1-UUID",
            hardwareKey: "edid:10:20:111111",
            modelKey: "model:10:20",
            localizedName: "Studio Display",
            originX: 0,
            originY: 0,
            isMain: true
        )
        _ = store.recordPlacement(
            frame: PlacementRect(x: 40, y: 40, width: standardSize.width, height: standardSize.height),
            in: [monitor1],
            at: t0
        )

        // Different physical monitor of the exact same model (different serial).
        let monitor2 = externalScreen(
            id: "M2-UUID",
            hardwareKey: "edid:10:20:222222",
            modelKey: "model:10:20",
            localizedName: "Studio Display",
            originX: 0,
            originY: 0,
            isMain: true
        )
        XCTAssertNil(FloatingTimerPlacementStore.matchScreen(for: store.lastPlacement!, in: [monitor2]))
        let resolved = store.resolve(for: standardSize, in: [monitor2])
        XCTAssertEqual(resolved?.source, .lastPlacement)
    }

    // MARK: - 5. Resolution / HiDPI / Rotation / Notch / Menu-Bar Changes

    func testCornerPinnedPreservesEdgeInsetsAcrossResolutionAndRotation() {
        let baseScreen = builtinScreen(width: 1512, height: 982, menuBarHeight: 38, topSafeInset: 38)
        let scaledScreen = builtinScreen(width: 1728, height: 1117, menuBarHeight: 38, topSafeInset: 38)
        let rotatedScreen = builtinScreen(width: 982, height: 1512, menuBarHeight: 24, topSafeInset: 0)

        let corners: [(name: String, origin: PlacementPoint, check: (PlacementPoint, ScreenDescriptor) -> Void)] = [
            (
                "bottom-left",
                PlacementPoint(x: 18, y: 22),
                { p, s in
                    XCTAssertEqual(p.x, s.timerBounds.minX + 18)
                    XCTAssertEqual(p.y, s.timerBounds.minY + 22)
                }
            ),
            (
                "bottom-right",
                PlacementPoint(x: baseScreen.timerBounds.maxX - standardSize.width - 24, y: 20),
                { p, s in
                    XCTAssertEqual(p.x, s.timerBounds.maxX - self.standardSize.width - 24)
                    XCTAssertEqual(p.y, s.timerBounds.minY + 20)
                }
            ),
            (
                "top-left",
                PlacementPoint(x: 15, y: baseScreen.timerBounds.maxY - standardSize.height - 12),
                { p, s in
                    XCTAssertEqual(p.x, s.timerBounds.minX + 15)
                    XCTAssertEqual(p.y, s.timerBounds.maxY - self.standardSize.height - 12)
                }
            ),
            (
                "top-right",
                PlacementPoint(
                    x: baseScreen.timerBounds.maxX - standardSize.width - 20,
                    y: baseScreen.timerBounds.maxY - standardSize.height - 10
                ),
                { p, s in
                    XCTAssertEqual(p.x, s.timerBounds.maxX - self.standardSize.width - 20)
                    XCTAssertEqual(p.y, s.timerBounds.maxY - self.standardSize.height - 10)
                }
            ),
        ]

        for corner in corners {
            var store = FloatingTimerPlacementStore()
            _ = store.recordPlacement(
                frame: PlacementRect(origin: corner.origin, size: standardSize),
                in: [baseScreen],
                at: t0
            )
            let onScaled = store.resolve(for: standardSize, in: [scaledScreen])!
            corner.check(onScaled.origin, scaledScreen)
            let onRotated = store.resolve(for: standardSize, in: [rotatedScreen])!
            corner.check(onRotated.origin, rotatedScreen)
        }
    }

    func testTopCenterUnderMenuBarAdaptsToMenuBarHeightChange() {
        var store = FloatingTimerPlacementStore()
        let noNotch = builtinScreen(width: 1440, height: 900, menuBarHeight: 24, topSafeInset: 0)
        let origin = PlacementPoint(
            x: (noNotch.timerBounds.width - standardSize.width) / 2,
            y: noNotch.timerBounds.maxY - standardSize.height - 8
        )
        _ = store.recordPlacement(frame: PlacementRect(origin: origin, size: standardSize), in: [noNotch], at: t0)

        let notched = builtinScreen(width: 1512, height: 982, menuBarHeight: 38, topSafeInset: 38)
        let resolved = store.resolve(for: standardSize, in: [notched])!
        // Centered horizontally and 8pt below the 38pt menu bar.
        XCTAssertEqual(resolved.origin.x, ((notched.timerBounds.width - standardSize.width) / 2).rounded())
        XCTAssertEqual(resolved.origin.y, notched.timerBounds.maxY - standardSize.height - 8)
    }

    func testNotchTopSafeInsetClearsNotchWhenMenuBarAutoHides() {
        // Menu bar set to "Always hide": visibleFrame.maxY == frame.maxY, but topSafeInset == 38.
        let autoHideNotch = builtinScreen(
            width: 1512,
            height: 982,
            menuBarHeight: 0,
            dockHeight: 0,
            topSafeInset: 38
        )
        XCTAssertEqual(autoHideNotch.visibleFrame.maxY, autoHideNotch.frame.maxY)
        XCTAssertEqual(autoHideNotch.timerBounds.maxY, 982 - 38)

        var store = FloatingTimerPlacementStore()
        // Attempting to drag into the notch area gets clamped below topSafeInset.
        let intoNotch = PlacementRect(x: 700, y: 960, width: standardSize.width, height: standardSize.height)
        let recorded = store.recordPlacement(frame: intoNotch, in: [autoHideNotch], at: t0)!
        XCTAssertEqual(recorded.origin.y, 982 - 38 - standardSize.height)
    }

    func testInteriorPlacementScalesProportionally() {
        var store = FloatingTimerPlacementStore()
        let screenA = builtinScreen(width: 1000, height: 800, menuBarHeight: 0, dockHeight: 0, topSafeInset: 0)
        // Center of timer at (500, 400) -> 50% / 50%.
        let originA = PlacementPoint(x: 500 - standardSize.width / 2, y: 400 - standardSize.height / 2)
        _ = store.recordPlacement(frame: PlacementRect(origin: originA, size: standardSize), in: [screenA], at: t0)

        let screenB = builtinScreen(width: 2000, height: 1200, menuBarHeight: 0, dockHeight: 0, topSafeInset: 0)
        let resolvedB = store.resolve(for: standardSize, in: [screenB])!
        XCTAssertEqual(resolvedB.origin.x, (1000 - standardSize.width / 2).rounded())
        XCTAssertEqual(resolvedB.origin.y, (600 - standardSize.height / 2).rounded())
    }

    // MARK: - 6. Standard (168x44) <-> Compact (124x36) Size Toggle

    func testStandardToCompactPreservesAllPinsAndCenter() {
        let screen = builtinScreen(width: 1512, height: 982, menuBarHeight: 38, topSafeInset: 38)
        let bounds = screen.timerBounds

        // Right + Top pinned.
        do {
            var store = FloatingTimerPlacementStore()
            let origin = PlacementPoint(x: bounds.maxX - standardSize.width - 20, y: bounds.maxY - standardSize.height - 14)
            _ = store.recordPlacement(frame: PlacementRect(origin: origin, size: standardSize), in: [screen], at: t0)

            let compact = store.resolve(for: compactSize, in: [screen])!
            XCTAssertEqual(compact.origin.x, bounds.maxX - compactSize.width - 20)
            XCTAssertEqual(compact.origin.y, bounds.maxY - compactSize.height - 14)

            let back = store.resolve(for: standardSize, in: [screen])!
            XCTAssertEqual(back.origin, origin)
        }

        // Left + Bottom pinned.
        do {
            var store = FloatingTimerPlacementStore()
            let origin = PlacementPoint(x: bounds.minX + 16, y: bounds.minY + 12)
            _ = store.recordPlacement(frame: PlacementRect(origin: origin, size: standardSize), in: [screen], at: t0)

            let compact = store.resolve(for: compactSize, in: [screen])!
            XCTAssertEqual(compact.origin.x, bounds.minX + 16)
            XCTAssertEqual(compact.origin.y, bounds.minY + 12)
        }

        // Interior center preserved.
        do {
            var store = FloatingTimerPlacementStore()
            let centerX = 756.0
            let centerY = 472.0
            let origin = PlacementPoint(x: centerX - standardSize.width / 2, y: centerY - standardSize.height / 2)
            _ = store.recordPlacement(frame: PlacementRect(origin: origin, size: standardSize), in: [screen], at: t0)

            let compact = store.resolve(for: compactSize, in: [screen])!
            let compactCenterX = compact.origin.x + compactSize.width / 2
            let compactCenterY = compact.origin.y + compactSize.height / 2
            XCTAssertEqual(compactCenterX, centerX, accuracy: 1.0)
            XCTAssertEqual(compactCenterY, centerY, accuracy: 1.0)
        }
    }

    // MARK: - 7. Dragging Edge Cases

    func testDraggingEdgeCases() {
        var store = FloatingTimerPlacementStore()
        let laptop = builtinScreen(width: 1512, height: 982, originX: 0, originY: 0, dockHeight: 70)
        let leftExt = externalScreen(id: "LEFT-EXT", originX: -1920, originY: 0, width: 1920, height: 1080)
        let screens = [laptop, leftExt]

        // 1) Drag across negative-coordinate boundary onto left monitor.
        let crossFrame = PlacementRect(x: -500, y: 300, width: standardSize.width, height: standardSize.height)
        let crossRes = store.recordPlacement(frame: crossFrame, in: screens, at: t0)!
        XCTAssertEqual(crossRes.displayID, "LEFT-EXT")
        XCTAssertEqual(crossRes.origin, PlacementPoint(x: -500, y: 300))

        // 2) Drag partway off-screen (center outside left edge of LEFT-EXT, but right edge intersects LEFT-EXT).
        let partialOff = PlacementRect(x: -1920 - 120, y: 300, width: standardSize.width, height: standardSize.height)
        XCTAssertFalse(leftExt.frame.contains(partialOff.center))
        XCTAssertGreaterThan(leftExt.frame.intersectionArea(with: partialOff), 0)
        let partialRes = store.recordPlacement(frame: partialOff, in: screens, at: t0.addingTimeInterval(10))!
        XCTAssertEqual(partialRes.displayID, "LEFT-EXT")
        XCTAssertEqual(partialRes.origin, PlacementPoint(x: -1920, y: 300))

        // 3) Drag completely off-screen into dead zone above laptop -> nearest screen (laptop), clamped below menu bar.
        let completelyOff = PlacementRect(x: 800, y: 1500, width: standardSize.width, height: standardSize.height)
        let offRes = store.recordPlacement(frame: completelyOff, in: screens, at: t0.addingTimeInterval(20))!
        XCTAssertEqual(offRes.displayID, "BUILTIN-UUID")
        XCTAssertEqual(offRes.origin.x, 800)
        XCTAssertEqual(offRes.origin.y, laptop.timerBounds.maxY - standardSize.height)

        // 4) Dock-adjacent bottom placement (y < visibleFrame.minY) preserved inside timerBounds!
        let besideDock = PlacementRect(x: 40, y: 12, width: standardSize.width, height: standardSize.height)
        XCTAssertLessThan(besideDock.minY, laptop.visibleFrame.minY)
        let dockRes = store.recordPlacement(frame: besideDock, in: [laptop], at: t0.addingTimeInterval(30))!
        XCTAssertEqual(dockRes.origin, PlacementPoint(x: 40, y: 12))
    }

    // MARK: - 8. Fallback Without Clobbering

    func testUnseenMonitorUsesLastPlacementWithoutMutatingStore() {
        var store = FloatingTimerPlacementStore()
        let bigExt = externalScreen(id: "BIG-EXT", hardwareKey: "edid:1:1:1", originX: 0, originY: 0, width: 3840, height: 2160, isMain: true)
        let bigOrigin = PlacementPoint(
            x: bigExt.timerBounds.maxX - standardSize.width - 32,
            y: bigExt.timerBounds.maxY - standardSize.height - 20
        )
        _ = store.recordPlacement(frame: PlacementRect(origin: bigOrigin, size: standardSize), in: [bigExt], at: t0)
        let snapshotBeforeFallback = store

        // Connect an unseen smaller display (non-primary first in array, primary second to verify isMain wins).
        let unseenSecondary = externalScreen(id: "UNSEEN-SEC", hardwareKey: "edid:9:9:2", originX: 1440, originY: 0, width: 1280, height: 800, isMain: false)
        let unseenPrimary = externalScreen(id: "UNSEEN-PRI", hardwareKey: "edid:9:9:1", originX: 0, originY: 0, width: 1440, height: 900, isMain: true)

        let fallback = store.resolve(for: standardSize, in: [unseenSecondary, unseenPrimary])!
        XCTAssertEqual(fallback.source, .lastPlacement)
        XCTAssertEqual(fallback.displayID, "UNSEEN-PRI")
        // Maps cleanly to top-right with 32pt / 20pt inset instead of raw-offset slamming.
        XCTAssertEqual(fallback.origin.x, unseenPrimary.timerBounds.maxX - standardSize.width - 32)
        XCTAssertEqual(fallback.origin.y, unseenPrimary.timerBounds.maxY - standardSize.height - 20)
        // Store must NOT be mutated by fallback.
        XCTAssertEqual(store, snapshotBeforeFallback)

        // Returning to BIG-EXT restores exact original position.
        let restored = store.resolve(for: standardSize, in: [bigExt])!
        XCTAssertEqual(restored.source, .topology)
        XCTAssertEqual(restored.origin, bigOrigin)
    }

    func testFactoryDefaultPicksDeterministicPrimaryAndDoesNotMutateStore() {
        let store = FloatingTimerPlacementStore()
        let secondary = externalScreen(id: "SEC", originX: 1512, originY: 0, isMain: false)
        let primary = builtinScreen(isMain: true)

        let resolved = store.resolve(for: standardSize, in: [secondary, primary])!
        XCTAssertEqual(resolved.source, .default)
        XCTAssertEqual(resolved.displayID, primary.id)
        XCTAssertEqual(resolved.origin.x, primary.visibleFrame.maxX - standardSize.width - 24)
        XCTAssertEqual(resolved.origin.y, primary.visibleFrame.minY + 24)
        XCTAssertTrue(store.byTopology.isEmpty)
        XCTAssertTrue(store.byDisplay.isEmpty)
        XCTAssertNil(store.lastPlacement)
    }

    // MARK: - 9. Continuity When Adding a Monitor

    func testAddingMonitorPreservesCurrentDisplayContinuity() {
        var store = FloatingTimerPlacementStore()
        let laptop = builtinScreen()
        let extA = externalScreen(id: "EXT-A")
        let ipad = sidecarScreen(id: "NEW-IPAD")

        // User placed on External A in Dual at t0.
        let extOrigin = PlacementPoint(x: extA.frame.minX + 100, y: 200)
        _ = store.recordPlacement(frame: PlacementRect(origin: extOrigin, size: standardSize), in: [laptop, extA], at: t0)

        // User later used Laptop Single at t0 + 100 (so Built-in has a NEWER updatedAt in byDisplay).
        _ = store.recordPlacement(frame: PlacementRect(x: 30, y: 30, width: standardSize.width, height: standardSize.height), in: [laptop], at: t0.addingTimeInterval(100))

        // Back in Dual (currently active on External A), user adds unseen Sidecar iPad -> unseen Triple topology.
        // currentDisplayID == "EXT-A" keeps the timer on External A instead of yanking to Built-in!
        let resolved = store.resolve(for: standardSize, in: [laptop, extA, ipad], currentDisplayID: "EXT-A")!
        XCTAssertEqual(resolved.source, .display)
        XCTAssertEqual(resolved.displayID, "EXT-A")
        XCTAssertEqual(resolved.origin, extOrigin)
    }

    // MARK: - 10. Degenerate & Transient States

    func testDegenerateAndTransientStates() {
        var store = FloatingTimerPlacementStore()

        // Empty screen list returns nil on resolve & record.
        XCTAssertNil(store.resolve(for: standardSize, in: []))
        XCTAssertNil(store.recordPlacement(frame: PlacementRect(x: 10, y: 10, width: 168, height: 44), in: [], at: t0))

        // Zero-size and NaN screens are filtered out.
        let zeroScreen = ScreenDescriptor(
            id: "ZERO",
            frame: PlacementRect(x: 0, y: 0, width: 0, height: 0),
            visibleFrame: PlacementRect(x: 0, y: 0, width: 0, height: 0),
            isMain: true
        )
        let nanScreen = ScreenDescriptor(
            id: "NAN",
            frame: PlacementRect(x: .nan, y: 0, width: 1000, height: 800),
            visibleFrame: PlacementRect(x: 0, y: 0, width: 1000, height: 800),
            isMain: false
        )
        XCTAssertNil(store.resolve(for: standardSize, in: [zeroScreen, nanScreen]))

        // Timer larger than tiny display clamps cleanly to bounds.minX / minY without crash.
        let tinyScreen = ScreenDescriptor(
            id: "TINY",
            frame: PlacementRect(x: 50, y: 20, width: 100, height: 30),
            visibleFrame: PlacementRect(x: 50, y: 20, width: 100, height: 30),
            isMain: true
        )
        let defaultTiny = store.resolve(for: standardSize, in: [zeroScreen, tinyScreen])!
        XCTAssertEqual(defaultTiny.origin, PlacementPoint(x: 50, y: 20))
        let recTiny = store.recordPlacement(
            frame: PlacementRect(x: 999, y: 999, width: standardSize.width, height: standardSize.height),
            in: [tinyScreen],
            at: t0
        )!
        XCTAssertEqual(recTiny.origin, PlacementPoint(x: 50, y: 20))
        let resolvedTiny = store.resolve(for: standardSize, in: [tinyScreen])!
        XCTAssertEqual(resolvedTiny.origin, PlacementPoint(x: 50, y: 20))

        // Pipe character in display ID is sanitized in topologyToken.
        let piped = ScreenDescriptor(
            id: "weird|id|here",
            frame: PlacementRect(x: 0, y: 0, width: 1000, height: 800),
            visibleFrame: PlacementRect(x: 0, y: 0, width: 1000, height: 800),
            isMain: true
        )
        XCTAssertEqual(piped.topologyToken, "weird_id_here")
    }

    // MARK: - 11. Migration

    func testMigrationFromV1OnConnectedDisplay() {
        var store = FloatingTimerPlacementStore()
        let laptop = builtinScreen()
        let ext = externalScreen(id: "EXT-V1", originX: 1512, originY: 0)
        // Saved near top-right of EXT-V1 in v1 offsets.
        let v1X = ext.timerBounds.width - standardSize.width - 25
        let v1Y = ext.timerBounds.height - standardSize.height - 15
        let migrated = store.migrate(
            v1: LegacyPlacementV1(display: "EXT-V1", x: v1X, y: v1Y),
            v0: nil,
            itemSize: standardSize,
            in: [laptop, ext],
            at: t0
        )
        XCTAssertTrue(migrated)
        XCTAssertNotNil(store.lastPlacement)
        XCTAssertEqual(store.byTopology.count, 1)
        XCTAssertEqual(store.byDisplay.count, 1)

        // Anchors were captured (right/top pinned), so Compact toggle preserves right/top insets!
        let compact = store.resolve(for: compactSize, in: [laptop, ext])!
        XCTAssertEqual(compact.displayID, "EXT-V1")
        XCTAssertEqual(compact.origin.x, ext.timerBounds.maxX - compactSize.width - 25)
        XCTAssertEqual(compact.origin.y, ext.timerBounds.maxY - compactSize.height - 15)
    }

    func testMigrationFromV1OnAbsentDisplayDoesNotCorruptCurrentScreen() {
        var store = FloatingTimerPlacementStore()
        let laptop = builtinScreen()
        let migrated = store.migrate(
            v1: LegacyPlacementV1(display: "ABSENT-EXT", x: 1800, y: 900),
            v0: nil,
            itemSize: standardSize,
            in: [laptop],
            at: t0
        )
        XCTAssertTrue(migrated)
        XCTAssertTrue(store.byTopology.isEmpty)
        XCTAssertNil(store.lastPlacement)
        XCTAssertNotNil(store.byDisplay["ABSENT-EXT"])

        // Current laptop gets clean factory default (NOT raw-offset clamped from absent monitor).
        let onLaptop = store.resolve(for: standardSize, in: [laptop])!
        XCTAssertEqual(onLaptop.source, .default)
        XCTAssertEqual(onLaptop.displayID, laptop.id)

        // When ABSENT-EXT reconnects later, it restores its saved spot!
        let reconnected = externalScreen(id: "ABSENT-EXT", originX: 1512, originY: 0, width: 2560, height: 1440)
        let onDual = store.resolve(for: standardSize, in: [laptop, reconnected])!
        XCTAssertEqual(onDual.source, .display)
        XCTAssertEqual(onDual.displayID, "ABSENT-EXT")
        XCTAssertEqual(onDual.origin, PlacementPoint(x: 1512 + 1800, y: 900))

        // Legacy nil-UUID v1 entry stored raw localizedName; reconnects as v2 `name:<localizedName>`.
        var nameStore = FloatingTimerPlacementStore()
        XCTAssertTrue(nameStore.migrate(
            v1: LegacyPlacementV1(display: "Sidecar Display", x: 100, y: 200),
            v0: nil,
            itemSize: standardSize,
            in: [laptop],
            at: t0
        ))
        let reconnectedByName = sidecarScreen(id: "name:Sidecar Display", originX: -1194, originY: 0, localizedName: "Sidecar Display")
        let resolvedByName = nameStore.resolve(for: standardSize, in: [laptop, reconnectedByName])!
        XCTAssertEqual(resolvedByName.source, .display)
        XCTAssertEqual(resolvedByName.displayID, "name:Sidecar Display")
        XCTAssertEqual(resolvedByName.origin, PlacementPoint(x: -1194 + 100, y: 200))
    }

    func testMigrationFromV0InsideAndOffScreenAndCorrupt() {
        let laptop = builtinScreen()

        // v0 inside screen imports cleanly.
        var store1 = FloatingTimerPlacementStore()
        let ok = store1.migrate(
            v1: nil,
            v0: LegacyPlacementV0(x: 40, y: 120),
            itemSize: standardSize,
            in: [laptop],
            at: t0
        )
        XCTAssertTrue(ok)
        XCTAssertEqual(store1.resolve(for: standardSize, in: [laptop])?.origin, PlacementPoint(x: 40, y: 120))

        // v0 completely off-screen is ignored -> leaves empty store.
        var store2 = FloatingTimerPlacementStore()
        let off = store2.migrate(
            v1: nil,
            v0: LegacyPlacementV0(x: 9000, y: 9000),
            itemSize: standardSize,
            in: [laptop],
            at: t0
        )
        XCTAssertFalse(off)
        XCTAssertTrue(store2.byTopology.isEmpty)
        XCTAssertNil(store2.lastPlacement)

        // Corrupt / NaN / empty legacy inputs ignored safely.
        var store3 = FloatingTimerPlacementStore()
        let bad = store3.migrate(
            v1: LegacyPlacementV1(display: "", x: .nan, y: .infinity),
            v0: LegacyPlacementV0(x: .nan, y: 50),
            itemSize: standardSize,
            in: [laptop],
            at: t0
        )
        XCTAssertFalse(bad)
        XCTAssertTrue(store3.byTopology.isEmpty)
    }

    // MARK: - 12. Storage Bounding & Codable Round-Trip

    func testPruningCapsTopologiesAndDisplaysDeterministically() {
        var store = FloatingTimerPlacementStore()
        for i in 0..<40 {
            let screen = externalScreen(
                id: String(format: "DISP-%02d", i),
                hardwareKey: String(format: "edid:1:1:%04d", i),
                originX: 0,
                originY: 0,
                isMain: true
            )
            _ = store.recordPlacement(
                frame: PlacementRect(x: 30, y: 30, width: standardSize.width, height: standardSize.height),
                in: [screen],
                at: t0.addingTimeInterval(Double(i))
            )
        }

        XCTAssertEqual(store.byTopology.count, FloatingTimerPlacementStore.maxTopologies)
        XCTAssertEqual(store.byDisplay.count, FloatingTimerPlacementStore.maxDisplays)
        // Oldest 8 (00..07) evicted, newest 32 (08..39) retained.
        XCTAssertNil(store.byDisplay["DISP-00"])
        XCTAssertNil(store.byDisplay["DISP-07"])
        XCTAssertNotNil(store.byDisplay["DISP-08"])
        XCTAssertNotNil(store.byDisplay["DISP-39"])
    }

    func testPruningEqualTimestampDeterministicKeyTieBreak() {
        var store = FloatingTimerPlacementStore()
        for i in 0..<35 {
            let key = String(format: "KEY-%02d", i)
            let saved = SavedPlacement(
                displayID: key,
                horizontal: .minEdge(10),
                vertical: .minEdge(10),
                updatedAt: t0 // identical timestamp
            )
            store.byTopology[key] = saved
            store.byDisplay[key] = saved
        }
        store.prune()
        XCTAssertEqual(store.byTopology.count, FloatingTimerPlacementStore.maxTopologies)
        XCTAssertEqual(store.byDisplay.count, FloatingTimerPlacementStore.maxDisplays)
        // Lexicographically smallest 3 keys evicted deterministically.
        XCTAssertNil(store.byTopology["KEY-00"])
        XCTAssertNil(store.byTopology["KEY-01"])
        XCTAssertNil(store.byTopology["KEY-02"])
        XCTAssertNotNil(store.byTopology["KEY-03"])
        XCTAssertNotNil(store.byTopology["KEY-34"])
    }

    func testNegativeYMonitorAndClamshellPrimaryCoordinateSwap() {
        var store = FloatingTimerPlacementStore()
        let primaryTop = builtinScreen(width: 1512, height: 982, originX: 0, originY: 0, isMain: true)
        let lowerExt = externalScreen(
            id: "BELOW-EXT",
            hardwareKey: "edid:5:5:5000",
            originX: 0,
            originY: -1440,
            width: 2560,
            height: 1440,
            isMain: false
        )

        // Place near bottom-right of lower monitor (negative Y coordinates).
        let belowOrigin = PlacementPoint(
            x: lowerExt.timerBounds.maxX - standardSize.width - 30,
            y: lowerExt.timerBounds.minY + 40
        )
        let recorded = store.recordPlacement(
            frame: PlacementRect(origin: belowOrigin, size: standardSize),
            in: [primaryTop, lowerExt],
            at: t0
        )!
        XCTAssertEqual(recorded.displayID, "BELOW-EXT")
        XCTAssertEqual(recorded.origin, belowOrigin)

        // Close lid -> clamshell mode: external monitor becomes primary at (0, 0).
        let clamshellExt = externalScreen(
            id: "BELOW-EXT",
            hardwareKey: "edid:5:5:5000",
            originX: 0,
            originY: 0,
            width: 2560,
            height: 1440,
            isMain: true
        )
        let inClamshell = store.resolve(for: standardSize, in: [clamshellExt], currentDisplayID: "BELOW-EXT")!
        XCTAssertEqual(inClamshell.source, .display)
        XCTAssertEqual(inClamshell.displayID, "BELOW-EXT")
        XCTAssertEqual(inClamshell.origin.x, clamshellExt.timerBounds.maxX - standardSize.width - 30)
        XCTAssertEqual(inClamshell.origin.y, clamshellExt.timerBounds.minY + 40)

        // Reopen lid -> lower monitor returns to negative Y coordinates and exact Dual placement restores.
        let backToDual = store.resolve(for: standardSize, in: [primaryTop, lowerExt], currentDisplayID: "BELOW-EXT")!
        XCTAssertEqual(backToDual.source, .topology)
        XCTAssertEqual(backToDual.displayID, "BELOW-EXT")
        XCTAssertEqual(backToDual.origin, belowOrigin)
    }

    func testDockPositionsLeftRightBottomPreserveTimerBounds() {
        // Dock on Left (64pt wide): visibleFrame.minX == 64, timerBounds.minX == 0.
        let dockLeft = ScreenDescriptor(
            id: "DOCK-L",
            hardwareKey: "builtin",
            frame: PlacementRect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: PlacementRect(x: 64, y: 0, width: 1448, height: 944),
            topSafeInset: 38,
            isMain: true,
            isBuiltin: true
        )
        XCTAssertEqual(dockLeft.timerBounds, PlacementRect(x: 0, y: 0, width: 1512, height: 944))

        // Dock on Right (64pt wide): visibleFrame.maxX == 1448, timerBounds.maxX == 1512.
        let dockRight = ScreenDescriptor(
            id: "DOCK-R",
            hardwareKey: "builtin",
            frame: PlacementRect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: PlacementRect(x: 0, y: 0, width: 1448, height: 944),
            topSafeInset: 38,
            isMain: true,
            isBuiltin: true
        )
        XCTAssertEqual(dockRight.timerBounds, PlacementRect(x: 0, y: 0, width: 1512, height: 944))

        // Factory default respects visibleFrame (avoids spawning over right Dock).
        let emptyStore = FloatingTimerPlacementStore()
        let defRight = emptyStore.resolve(for: standardSize, in: [dockRight])!
        XCTAssertEqual(defRight.origin.x, 1448 - standardSize.width - 24)

        // Explicit user placement beside left/right Dock is preserved within timerBounds.
        var store = FloatingTimerPlacementStore()
        let besideLeftDock = PlacementRect(x: 8, y: 16, width: standardSize.width, height: standardSize.height)
        XCTAssertEqual(store.recordPlacement(frame: besideLeftDock, in: [dockLeft], at: t0)?.origin, PlacementPoint(x: 8, y: 16))
        let besideRightDock = PlacementRect(x: 1512 - standardSize.width - 8, y: 16, width: standardSize.width, height: standardSize.height)
        XCTAssertEqual(store.recordPlacement(frame: besideRightDock, in: [dockRight], at: t0.addingTimeInterval(10))?.origin, PlacementPoint(x: 1512 - standardSize.width - 8, y: 16))
    }

    func testAxisAnchorBoundaries() {
        // Bounds [0, 1000], itemSpan 168 -> (1000 - 168) * 0.25 = 208 -> threshold = 120.
        XCTAssertEqual(AxisAnchor.capture(itemOrigin: 0, itemSpan: 168, boundsMin: 0, boundsMax: 1000), .minEdge(0))
        XCTAssertEqual(AxisAnchor.capture(itemOrigin: 120, itemSpan: 168, boundsMin: 0, boundsMax: 1000), .minEdge(120))
        if case .proportional(let ratio) = AxisAnchor.capture(itemOrigin: 120.01, itemSpan: 168, boundsMin: 0, boundsMax: 1000) {
            XCTAssertEqual(ratio, (120.01 + 84) / 1000, accuracy: 1e-9)
        } else {
            XCTFail("Expected .proportional just past edgeAnchorThreshold (120.01)")
        }

        // Right edge boundary: maxInset == 120 -> .maxEdge(120); maxInset == 120.01 -> .proportional.
        XCTAssertEqual(AxisAnchor.capture(itemOrigin: 1000 - 168 - 120, itemSpan: 168, boundsMin: 0, boundsMax: 1000), .maxEdge(120))
        if case .proportional = AxisAnchor.capture(itemOrigin: 1000 - 168 - 120.01, itemSpan: 168, boundsMin: 0, boundsMax: 1000) {
            // ok
        } else {
            XCTFail("Expected .proportional just past right edgeAnchorThreshold")
        }

        // boundsSpan < itemSpan: safely returns .minEdge(0) and resolves to boundsMin.
        let tinyAnchor = AxisAnchor.capture(itemOrigin: 50, itemSpan: 168, boundsMin: 50, boundsMax: 120)
        XCTAssertEqual(tinyAnchor, .minEdge(0))
        XCTAssertEqual(tinyAnchor.resolve(itemSpan: 168, boundsMin: 50, boundsMax: 120), 50)
    }

    func testCodableRoundTripAndSanitization() throws {
        var store = FloatingTimerPlacementStore()
        let laptop = builtinScreen()
        let ext = externalScreen(id: "EXT-CODABLE")
        _ = store.recordPlacement(
            frame: PlacementRect(x: ext.frame.minX + 50, y: 120, width: standardSize.width, height: standardSize.height),
            in: [laptop, ext],
            at: t0
        )

        let data = try XCTUnwrap(store.encoded())
        let decoded = try XCTUnwrap(FloatingTimerPlacementStore.decode(data))
        XCTAssertEqual(decoded, store)

        // Malformed JSON -> nil without crash.
        XCTAssertNil(FloatingTimerPlacementStore.decode(Data("not json".utf8)))

        // Future / wrong version -> nil without crash.
        XCTAssertNil(FloatingTimerPlacementStore.decode(Data(#"{"version":99}"#.utf8)))

        // NaN literal in JSON -> nil without crash.
        XCTAssertNil(FloatingTimerPlacementStore.decode(Data(#"{"version":2,"byTopology":{"a":{"displayID":"a","horizontal":{"minEdge":{"_0":NaN}},"vertical":{"minEdge":{"_0":0}},"updatedAt":0}}}"#.utf8)))

        // Payload with mixed valid + invalid entries (negative inset, out-of-range proportional, empty key, empty displayID)
        // sanitizes cleanly, keeping only valid entries.
        let validSaved = SavedPlacement(
            displayID: "GOOD",
            hardwareKey: "builtin",
            horizontal: .minEdge(20),
            vertical: .maxEdge(15),
            updatedAt: t0
        )
        let negInset = SavedPlacement(
            displayID: "BAD-NEG",
            horizontal: .minEdge(-5),
            vertical: .minEdge(10),
            updatedAt: t0
        )
        let badRatio = SavedPlacement(
            displayID: "BAD-RATIO",
            horizontal: .proportional(1.5),
            vertical: .minEdge(10),
            updatedAt: t0
        )
        let emptyDisplay = SavedPlacement(
            displayID: "",
            horizontal: .minEdge(10),
            vertical: .minEdge(10),
            updatedAt: t0
        )
        let dirtyStore = FloatingTimerPlacementStore(
            version: 2,
            byTopology: [
                "good-topo": validSaved,
                "": validSaved,
                "neg-topo": negInset,
                "ratio-topo": badRatio,
                "empty-disp": emptyDisplay,
            ],
            byDisplay: [
                "GOOD": validSaved,
                "BAD-NEG": negInset,
            ],
            lastPlacement: negInset
        )
        let dirtyData = try XCTUnwrap(JSONEncoder().encode(dirtyStore))
        let cleaned = try XCTUnwrap(FloatingTimerPlacementStore.decode(dirtyData))
        XCTAssertEqual(cleaned.byTopology, ["good-topo": validSaved])
        XCTAssertEqual(cleaned.byDisplay, ["GOOD": validSaved])
        XCTAssertNil(cleaned.lastPlacement)
    }
}
