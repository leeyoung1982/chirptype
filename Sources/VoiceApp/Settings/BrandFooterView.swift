import AppKit
import SwiftUI

struct BrandFooterView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHoveringRepo = false

    private static let repoURL = URL(string: "https://github.com/leeyoung1982/chirptype")!

    private var versionString: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0"
        return "v\(version)"
    }

    private var oopsAvatar: NSImage? {
        guard let url = Bundle.main.url(forResource: "oops-avatar", withExtension: "png") else {
            return nil
        }
        return NSImage(contentsOf: url)
    }

    private var backgroundColor: Color {
        colorScheme == .dark
            ? Color(red: 0.106, green: 0.118, blue: 0.125)
            : Color(red: 0.980, green: 0.973, blue: 0.961)
    }

    private var primaryInk: Color {
        colorScheme == .dark
            ? Color(red: 0.953, green: 0.941, blue: 0.918)
            : Color(red: 0.125, green: 0.141, blue: 0.149)
    }

    private var secondaryInk: Color {
        colorScheme == .dark
            ? Color(red: 0.557, green: 0.580, blue: 0.604)
            : Color(red: 0.431, green: 0.416, blue: 0.388)
    }

    private var warmPaperBadge: Color {
        Color(red: 0.953, green: 0.941, blue: 0.918)
    }

    private var badgeBorder: Color {
        colorScheme == .dark
            ? .clear
            : Color(red: 0.886, green: 0.867, blue: 0.827)
    }

    var body: some View {
        HStack(spacing: 10) {
            // Warm Paper Container Rule: keep charcoal oOps on #F3F0EA circular badge in both themes.
            ZStack {
                Circle()
                    .fill(warmPaperBadge)
                    .overlay(Circle().strokeBorder(badgeBorder, lineWidth: 1))
                if let oopsAvatar {
                    Image(nsImage: oopsAvatar)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .padding(3)
                }
            }
            .frame(width: 30, height: 30)

            HStack(spacing: 5) {
                Text("Crafted by Butea")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(primaryInk)
                Text("· Butea Studio™ 出品")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(secondaryInk)
            }

            Spacer()

            HStack(spacing: 14) {
                Link(destination: Self.repoURL) {
                    HStack(spacing: 3) {
                        Text("GitHub")
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isHoveringRepo ? primaryInk : secondaryInk)
                }
                .onHover { hovering in
                    isHoveringRepo = hovering
                }

                Text(versionString)
                    .font(.system(size: 12, weight: .regular, design: .monospaced))
                    .foregroundStyle(secondaryInk)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(backgroundColor)
    }
}
