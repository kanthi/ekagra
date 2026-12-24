import AppKit
import EkagraCore
import SwiftUI

extension DockIcon {
    var title: String {
        switch self {
        case .relay: "Relay Original"
        case .crystal: "Crystal"
        case .studio: "Studio"
        case .porcelain: "Porcelain"
        case .carbon: "Carbon"
        case .signal: "Signal"
        case .ghost: "Ghost"
        case .walnut: "Hi-Fi"
        }
    }

    @MainActor static let images: [DockIcon: NSImage] = {
        // bundle.sh installs the same resources directly in Contents/Resources.
        let bundle = Bundle.main.bundleURL.pathExtension == "app" ? Bundle.main : Bundle.module
        guard let directory = bundle.resourceURL?.appendingPathComponent("DockIcons") else { return [:] }
        return Dictionary(uniqueKeysWithValues: allCases.compactMap { icon in
            let url = directory.appendingPathComponent(icon.rawValue + ".png")
            guard let image = NSImage(contentsOf: url), image.isValid else { return nil }
            return (icon, image)
        })
    }()

    @MainActor func apply() {
        // nil restores the bundle icon, including macOS clear and tinted variants.
        NSApp.applicationIconImage = self == .relay ? nil : Self.images[self]
    }
}

struct DockIconPicker: View {
    @Binding var selection: DockIcon
    @Environment(\.theme) private var t

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Dock icon")
                Spacer()
                Text(selection.title).foregroundStyle(t.muted)
            }
            HStack(spacing: 4) {
                ForEach(DockIcon.allCases, id: \.self) { icon in
                    if let image = DockIcon.images[icon] {
                        Button { selection = icon } label: {
                            Image(nsImage: image)
                                .resizable().interpolation(.high)
                                .frame(width: 32, height: 32)
                                .padding(3)
                                .overlay {
                                    if selection == icon {
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .strokeBorder(t.focus, lineWidth: 2)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(icon.title)
                        .accessibilityLabel(icon.title)
                        .accessibilityAddTraits(selection == icon ? .isSelected : [])
                    }
                }
            }
            Text("Shown while Settings or History is open. Finder uses Relay Original.")
                .font(.system(size: 11.5))
                .foregroundStyle(t.muted)
        }
    }
}
