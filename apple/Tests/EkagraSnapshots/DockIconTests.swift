import AppKit
import EkagraCore
import SwiftUI
import XCTest
@testable import Ekagra

final class DockIconTests: XCTestCase {
    func testChoicesPersistAndStayLocal() throws {
        for icon in DockIcon.allCases {
            var settings = EkagraSettings()
            settings.dockIcon = icon
            let data = try JSONEncoder().encode(settings)
            let restored = try JSONDecoder().decode(EkagraSettings.self, from: data)
            XCTAssertEqual(restored.dockIcon, icon)
            XCTAssertEqual(restored.adopting(EkagraSettings()).dockIcon, icon)
        }
    }

    func testMissingRetiredAndUnknownIconsUseRelay() throws {
        for json in [
            #"{"focusMinutes":45}"#,
            #"{"focusMinutes":45,"dockIcon":"dial"}"#,
            #"{"focusMinutes":45,"dockIcon":"future"}"#
        ] {
            let settings = try JSONDecoder().decode(EkagraSettings.self, from: Data(json.utf8))
            XCTAssertEqual(settings.dockIcon, .relay)
            XCTAssertEqual(settings.focusMinutes, 45)
        }
    }

    @MainActor func testAllDockImagesLoad() throws {
        for icon in DockIcon.allCases {
            let image = try XCTUnwrap(DockIcon.images[icon], icon.title)
            XCTAssertEqual(image.size, NSSize(width: 256, height: 256))
        }
    }

    @MainActor func testPickerFitsMinimumSettingsWidth() throws {
        let theme = Theme.make(dark: false)
        let picker = DockIconPicker(selection: .constant(.relay))
            .font(.system(size: 13))
            .foregroundStyle(theme.fg)
            .environment(\.theme, theme)
            .padding(14)
            .background(theme.shellBottom)
        let renderer = ImageRenderer(content: picker)
        // 460 pt window, minus 18 pt on each side of the settings well.
        renderer.proposedSize = ProposedViewSize(width: 424, height: nil)
        renderer.scale = 2
        let image = try XCTUnwrap(renderer.nsImage)
        XCTAssertLessThanOrEqual(image.size.width, 424)
        if let dir = ProcessInfo.processInfo.environment["EKAGRA_SNAPSHOT_DIR"] {
            let output = URL(fileURLWithPath: dir, isDirectory: true)
            try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
            let rep = try XCTUnwrap(NSBitmapImageRep(data: try XCTUnwrap(image.tiffRepresentation)))
            try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                .write(to: output.appendingPathComponent("dock-picker.png"))
        }
    }
}
