import Foundation
import XCTest
import EkagraCore
@testable import Ekagra

final class FolderIOSecurityTests: XCTestCase {
    private var tmpDir: URL!

    override func setUpWithError() throws {
        tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("ekagra-folderio-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tmpDir { try? FileManager.default.removeItem(at: tmpDir) }
    }

    func testFileNameSanitizesDeviceNameAndID() {
        let dev = EkagraArchive.Device(id: "../bad/id-1234", name: "../../Studio Mac!")
        let name = FolderIO.fileName(for: dev)
        XCTAssertFalse(name.contains("/"))
        XCTAssertFalse(name.contains(".."))
        XCTAssertTrue(name.hasSuffix(SyncController.fileSuffix))
    }

    func testReadFileSafelyRejectsSymlinksAndOversizedFiles() throws {
        let regular = tmpDir.appendingPathComponent("ok.ekagra.json")
        try Data("hello".utf8).write(to: regular)

        let link = tmpDir.appendingPathComponent("link.ekagra.json")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: regular)

        XCTAssertEqual(try FolderIO.readFileSafely(at: regular, maxBytes: 100), Data("hello".utf8))
        XCTAssertEqual(try FolderIO.readFileSafely(at: link, maxBytes: 100, allowSymlink: true), Data("hello".utf8))
        XCTAssertThrowsError(try FolderIO.readFileSafely(at: link, maxBytes: 100, allowSymlink: false))
        XCTAssertThrowsError(try FolderIO.readFileSafely(at: regular, maxBytes: 3, allowSymlink: false))
    }

    func testReadOthersSkipsOwnFileSymlinksAndCachesPeers() throws {
        let syncDir = tmpDir.appendingPathComponent(SyncController.folderName, isDirectory: true)
        try FileManager.default.createDirectory(at: syncDir, withIntermediateDirectories: true)

        let me = EkagraArchive.Device(id: "11111111-self", name: "MyMac")
        let peer = EkagraArchive.Device(id: "22222222-peer", name: "OtherMac")
        let t0 = Date(timeIntervalSince1970: 1_790_000_000)

        let myArchive = EkagraArchive(savedAt: t0, device: me, settings: nil, settingsChangedAt: nil, history: [])
        let peerArchive = EkagraArchive(savedAt: t0, device: peer, settings: nil, settingsChangedAt: nil,
                                        history: [HistoryRecord(start: t0, end: t0.addingTimeInterval(1500), seconds: 1500, label: "Peer", countsAsInterval: true)])

        try FolderIO.write(try myArchive.encoded(), in: tmpDir, device: me)
        try FolderIO.write(try peerArchive.encoded(), in: tmpDir, device: peer)

        // Add a symlinked .ekagra.json file pointing to peer's file — must be skipped.
        let peerFile = syncDir.appendingPathComponent(FolderIO.fileName(for: peer))
        let evilLink = syncDir.appendingPathComponent("evil.ekagra.json")
        try FileManager.default.createSymbolicLink(at: evilLink, withDestinationURL: peerFile)

        let (first, cache1) = try FolderIO.readOthers(in: tmpDir, except: me, cache: [:])
        XCTAssertEqual(first.count, 1)
        XCTAssertEqual(first[0].device.id, peer.id)
        XCTAssertEqual(cache1.count, 1)

        // Second pass hits cache without re-reading unchanged peer.
        let (second, cache2) = try FolderIO.readOthers(in: tmpDir, except: me, cache: cache1)
        XCTAssertEqual(second.count, 1)
        XCTAssertEqual(cache2.count, 1)
    }

    func testWithAccessRejectsSymlinkedSyncDirectory() throws {
        let realTarget = tmpDir.appendingPathComponent("elsewhere", isDirectory: true)
        try FileManager.default.createDirectory(at: realTarget, withIntermediateDirectories: true)
        let symlinkSync = tmpDir.appendingPathComponent(SyncController.folderName)
        try FileManager.default.createSymbolicLink(at: symlinkSync, withDestinationURL: realTarget)

        let me = EkagraArchive.Device(id: "11111111-self", name: "MyMac")
        XCTAssertThrowsError(try FolderIO.readOthers(in: tmpDir, except: me))
    }

    @MainActor
    func testGlyphTemplateAndColoredStates() {
        XCTAssertTrue(Glyph.image(.idle).isTemplate)
        XCTAssertTrue(Glyph.image(.paused).isTemplate)
        XCTAssertFalse(Glyph.image(.focus(fraction: 1.0)).isTemplate)
        XCTAssertFalse(Glyph.image(.focus(fraction: 0.5)).isTemplate)
        XCTAssertFalse(Glyph.image(.rest(fraction: 1.0)).isTemplate)
        XCTAssertFalse(Glyph.image(.rest(fraction: 0.25)).isTemplate)
        XCTAssertFalse(Glyph.image(.overtime).isTemplate)
        XCTAssertTrue(Glyph.image(.focus(fraction: 0.75)) === Glyph.image(.focus(fraction: 0.75)))
        XCTAssertFalse(Glyph.image(.focus(fraction: 1.0)) === Glyph.image(.focus(fraction: 0.5)))
        XCTAssertFalse(Glyph.image(.focus(fraction: 1.0)) === Glyph.image(.rest(fraction: 1.0)))
        XCTAssertFalse(Glyph.image(.focus(fraction: 1.0)) === Glyph.image(.overtime))
        // Non-zero running timer always keeps at least step 1 lit and quantizes up to arcSteps.
        XCTAssertEqual(Glyph.State.focus(fraction: 0.0), .focus(step: 1))
        XCTAssertEqual(Glyph.State.focus(fraction: 1.0), .focus(step: Glyph.arcSteps))
    }

    func testReadFileSafelyRejectsDirectory() {
        XCTAssertThrowsError(try FolderIO.readFileSafely(at: tmpDir, maxBytes: 1024, allowSymlink: false))
    }

    func testSafeDisplayNameStripsControlNewlinesAndBidiOverrides() {
        let spoofed = "Mac\u{202E}evil\nline2\r\t\u{0007}  "
        let clean = SyncController.safeDisplayName(spoofed)
        XCTAssertEqual(clean, "Macevilline2")
        XCTAssertEqual(SyncController.safeDisplayName("   \n\u{202E}  "), "another device")
        XCTAssertEqual(SyncController.safeDisplayName(String(repeating: "A", count: 120)).count, 64)
    }

    @MainActor
    func testOfflineSynthesizedChimesProduceValidWAV() {
        for name in SoundPlayer.auraChimes {
            let wav = SoundPlayer.synthesizedWAV(for: name)
            XCTAssertGreaterThan(wav.count, 44, name)
            XCTAssertEqual(String(data: wav.prefix(4), encoding: .ascii), "RIFF", name)
            XCTAssertEqual(String(data: wav.subdata(in: 8..<12), encoding: .ascii), "WAVE", name)
            XCTAssertNotNil(NSSound(data: wav), "NSSound failed to load \(name)")
        }
    }
}
