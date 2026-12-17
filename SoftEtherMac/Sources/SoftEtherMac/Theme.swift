import AppKit
import SoftEtherCore
import SwiftUI

func t(_ chinese: String, _ english: String) -> String {
    L10n.s(chinese, english)
}

enum Theme {
    // Palette sampled from the logo: deep navy base, teal/cyan ring and violet ring.
    static let accent = Color(red: 0.06, green: 0.66, blue: 0.64)
    static let accentBright = Color(red: 0.16, green: 0.88, blue: 0.80)
    static let accentDark = Color(red: 0.05, green: 0.17, blue: 0.34)
    static let indigo = Color(red: 0.50, green: 0.38, blue: 0.98)
    static let navy = Color(red: 0.055, green: 0.08, blue: 0.16)
    static let navyMid = Color(red: 0.10, green: 0.13, blue: 0.25)
    static let connected = Color(red: 0.08, green: 0.76, blue: 0.65)
    static let warning = Color(red: 0.95, green: 0.62, blue: 0.20)
    static let danger = Color(red: 0.90, green: 0.30, blue: 0.38)

    static let cardCornerRadius: CGFloat = 16

    static func gradient(for state: VPNConnectionState) -> LinearGradient {
        switch state {
        case .connected:
            return LinearGradient(
                colors: [
                    Color(red: 0.03, green: 0.42, blue: 0.46),
                    Color(red: 0.06, green: 0.17, blue: 0.32),
                    Color(red: 0.15, green: 0.12, blue: 0.34),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .connecting, .preparing, .disconnecting:
            return LinearGradient(
                colors: [Color(red: 0.13, green: 0.21, blue: 0.55), Color(red: 0.33, green: 0.22, blue: 0.66)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .failed:
            return LinearGradient(
                colors: [Color(red: 0.62, green: 0.22, blue: 0.32), Color(red: 0.30, green: 0.12, blue: 0.30)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .disconnected:
            return LinearGradient(
                colors: [Color(red: 0.16, green: 0.22, blue: 0.34), Color(red: 0.07, green: 0.10, blue: 0.20)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    static func stateColor(_ state: VPNConnectionState) -> Color {
        switch state {
        case .connected: return connected
        case .connecting, .preparing, .disconnecting: return warning
        case .failed: return danger
        case .disconnected: return Color.secondary.opacity(0.55)
        }
    }

    static func stateTitle(_ state: VPNConnectionState) -> String {
        switch state {
        case .connected: return t("已连接", "Connected")
        case .connecting: return t("正在连接", "Connecting")
        case .preparing: return t("准备中", "Preparing")
        case .disconnecting: return t("正在断开", "Disconnecting")
        case .failed: return t("连接失败", "Failed")
        case .disconnected: return t("未连接", "Disconnected")
        }
    }
}

struct CardBackground: ViewModifier {
    var padding: CGFloat = 18

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous)
                    .strokeBorder(Theme.accent.opacity(0.12), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.04), radius: 12, x: 0, y: 4)
    }
}

extension View {
    func card(padding: CGFloat = 18) -> some View {
        modifier(CardBackground(padding: padding))
    }
}

struct StatusDot: View {
    let state: VPNConnectionState
    var size: CGFloat = 9

    @State private var pulse = false

    var body: some View {
        ZStack {
            if state.isBusy {
                Circle()
                    .fill(Theme.stateColor(state).opacity(0.25))
                    .frame(width: size * 2.1, height: size * 2.1)
                    .scaleEffect(pulse ? 1.0 : 0.55)
                    .opacity(pulse ? 0 : 1)
            }
            Circle()
                .fill(Theme.stateColor(state))
                .frame(width: size, height: size)
                .overlay(Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5))
        }
        .frame(width: size * 2.2, height: size * 2.2)
        .onAppear {
            guard state.isBusy else { return }
            withAnimation(.easeOut(duration: 1.2).repeatForever(autoreverses: false)) {
                pulse = true
            }
        }
    }
}

struct StatusPill: View {
    let state: VPNConnectionState

    var body: some View {
        HStack(spacing: 6) {
            StatusDot(state: state, size: 7)
            Text(Theme.stateTitle(state))
                .font(.system(size: 11, weight: .semibold))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(Theme.stateColor(state).opacity(state == .disconnected ? 0.10 : 0.15))
        )
        .foregroundStyle(state == .disconnected ? Color.secondary : Theme.stateColor(state))
    }
}

struct AvatarView: View {
    let profile: VPNProfile
    var size: CGFloat = 38

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Theme.accent, Theme.indigo],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Text(profile.initials)
                .font(.system(size: size * 0.36, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .overlay(
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5)
        )
        .shadow(color: Theme.accent.opacity(0.18), radius: 6, x: 0, y: 3)
    }
}

struct HoverButtonStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, prominent ? 16 : 12)
            .padding(.vertical, prominent ? 9 : 7)
            .foregroundStyle(prominent ? Color.white : Color.primary)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(prominent ? Theme.accent : Color.primary.opacity(configuration.isPressed ? 0.12 : 0.07))
            )
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
    }
}

struct IconActionButton: View {
    let systemImage: String
    let help: String
    var tint: Color = .secondary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

struct ToastView: View {
    let toast: ToastMessage

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
            Text(toast.text)
                .font(.system(size: 13, weight: .medium))
                .lineLimit(2)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(
            Capsule()
                .fill(background)
                .shadow(color: Color.black.opacity(0.18), radius: 12, x: 0, y: 6)
        )
    }

    private var icon: String {
        switch toast.kind {
        case .success: return "checkmark.circle.fill"
        case .info: return "info.circle.fill"
        case .error: return "exclamationmark.triangle.fill"
        }
    }

    private var background: Color {
        switch toast.kind {
        case .success: return Theme.connected
        case .info: return Theme.indigo
        case .error: return Theme.danger
        }
    }
}

struct SectionHeader: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .tracking(0.4)
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
        }
    }
}

struct InfoRow: View {
    let icon: String
    let label: String
    let value: String
    var monospaced = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.accent)
                .frame(width: 20)
            Text(label)
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(value)
                .font(.system(size: 12.5, weight: .medium, design: monospaced ? .monospaced : .default))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
        }
    }
}

struct SoftEtherMark: View {
    var size: CGFloat = 30

    var body: some View {
        Image(
            nsImage: NSImage(named: NSImage.applicationIconName)
                ?? NSApp.applicationIconImage
                ?? NSImage()
        )
        .resizable()
        .interpolation(.high)
        .aspectRatio(contentMode: .fit)
        .frame(width: size, height: size)
    }
}

extension Date {
    var shortTimeString: String {
        formatted(date: .omitted, time: .shortened)
    }

    var logTimestamp: String {
        formatted(.dateTime.hour().minute().second())
    }
}

extension UInt64 {
    var byteString: String {
        ByteCountFormatter.string(fromByteCount: Int64(self), countStyle: .binary)
    }
}

extension Double {
    /// Formats a bytes-per-second value for the live rate indicator.
    var byteRateString: String {
        let value = max(0, self)
        if value < 1 { return "0 KB/s" }
        if value < 1024 { return String(format: "%.0f B/s", value) }
        let kb = value / 1024
        if kb < 1024 {
            return kb >= 10 ? String(format: "%.0f KB/s", kb) : String(format: "%.1f KB/s", kb)
        }
        let mb = kb / 1024
        if mb < 1024 {
            return mb >= 100 ? String(format: "%.0f MB/s", mb) : String(format: "%.2f MB/s", mb)
        }
        return String(format: "%.2f GB/s", mb / 1024)
    }
}
