import AppKit
import SoftEtherCore
import SwiftUI

struct LogView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Theme.accent.opacity(0.12))
                        .frame(width: 38, height: 38)
                    Image(systemName: "text.alignleft")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("操作日志", "Operation Log"))
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                    Text(t("不包含密码等敏感信息", "No passwords or secrets are logged"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    let text = model.logs.map { "[\($0.date.logTimestamp)] \($0.message)" }.joined(separator: "\n")
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
                } label: {
                    Label(
                        copied ? t("已复制", "Copied") : t("复制", "Copy"), systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(HoverButtonStyle())

                Button {
                    model.clearLogs()
                } label: {
                    Label(t("清空", "Clear"), systemImage: "trash")
                }
                .buttonStyle(HoverButtonStyle())
                .disabled(model.logs.isEmpty)
            }
            .padding(18)

            Divider().opacity(0.6)

            if model.logs.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "text.alignleft")
                        .font(.system(size: 26))
                        .foregroundStyle(.tertiary)
                    Text(t("暂无日志", "No log entries"))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(model.logs) { entry in
                                HStack(alignment: .top, spacing: 10) {
                                    Circle()
                                        .fill(color(for: entry.level))
                                        .frame(width: 6, height: 6)
                                        .padding(.top, 6)
                                    Text(entry.date.logTimestamp)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.tertiary)
                                        .frame(width: 58, alignment: .leading)
                                    Text(entry.message)
                                        .font(.system(size: 11.5, design: .monospaced))
                                        .foregroundStyle(entry.level == .error ? Theme.danger : .primary)
                                        .textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 5)
                                .id(entry.id)
                            }
                        }
                        .padding(.vertical, 8)
                    }
                    .onAppear {
                        if let last = model.logs.last {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
            }

            Divider().opacity(0.6)
            HStack {
                Text("\(model.logs.count) " + t("条记录", "entries"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
                Spacer()
                Button(t("关闭", "Close")) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                .buttonStyle(HoverButtonStyle())
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
        .frame(width: 720, height: 520)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func color(for level: LogEntry.Level) -> Color {
        switch level {
        case .info: return Theme.accent
        case .success: return Theme.connected
        case .warning: return Theme.warning
        case .error: return Theme.danger
        }
    }
}
