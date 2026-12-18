import NotchHubCore
import SwiftUI

/// Claude Code sessions: who needs you, who is working, who is done.
struct ClaudeSection: View {
    @EnvironmentObject var claude: ClaudeMonitor

    var body: some View {
        SectionCard(title: "Claude Code", symbol: "sparkle", accent: Theme.Accent.claude) {
            HStack(spacing: 6) {
                Text(summary).font(.system(size: 10))
                    .foregroundStyle(claude.waitingCount > 0 ? Theme.attention : Theme.secondary)
                if claude.hooksInstalled {
                    Menu {
                        Button("Remove Claude Code hooks") { claude.uninstallHooks() }
                    } label: {
                        Image(systemName: "ellipsis").font(.system(size: 10, weight: .semibold))
                    }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                }
            }
        } content: {
            VStack(alignment: .leading, spacing: 6) {
                if case .failed(let reason) = claude.serverState {
                    WarningNote(text: "Can't listen for Claude Code (\(reason)).")
                }
                if claude.hooksOutdated {
                    HStack(spacing: 6) {
                        Text("Update the hooks to Allow or Deny from here.")
                            .font(.system(size: 10)).foregroundStyle(Theme.secondary)
                        Spacer(minLength: 4)
                        CapsuleButton(title: "Update", tint: Theme.Accent.claude) { claude.installHooks() }
                    }
                }
                if !claude.hooksInstalled {
                    EmptyNote(text: "Get told when a session finishes, needs approval or asks you something. Adds a hook to ~/.claude/settings.json (other hooks kept, backup saved).")
                    CapsuleButton(title: "Set up", tint: Theme.Accent.claude) { claude.installHooks() }
                } else if claude.sessions.isEmpty {
                    EmptyNote(text: "No sessions yet. Send Claude a prompt and it shows up here.")
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        TimelineView(.periodic(from: .now, by: 30)) { _ in
                            VStack(spacing: 4) { ForEach(claude.sorted) { SessionRow(session: $0) } }
                        }
                    }
                }
                if let error = claude.setupError { WarningNote(text: error) }
            }
        }
    }

    private var summary: String {
        if claude.waitingCount > 0 { return "\(claude.waitingCount) waiting" }
        if claude.workingCount > 0 { return "\(claude.workingCount) working" }
        return ""
    }
}

private struct SessionRow: View {
    @EnvironmentObject var claude: ClaudeMonitor
    let session: ClaudeSession

    var body: some View {
        let needsYou = session.status.needsYou
        VStack(alignment: .trailing, spacing: 6) {
            HStack(spacing: 8) {
                StatusIcon(status: session.status)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(session.projectName).font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.text).lineLimit(1).fixedSize().layoutPriority(2)
                        // The project name wins; the status shortens first.
                        Text(statusText).font(.system(size: 10)).foregroundStyle(needsYou ? Theme.attention : Theme.tertiary)
                            .lineLimit(1)
                    }
                    Text(subtitle).font(.system(size: 10)).foregroundStyle(Theme.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                Text(session.updatedAt, format: .relative(presentation: .named, unitsStyle: .narrow))
                    .font(.system(size: 9)).foregroundStyle(Theme.tertiary).fixedSize()
                if !session.canApproveHere {
                    CapsuleButton(title: "Open", tint: needsYou ? Theme.attention.opacity(0.85) : nil) { claude.open(session) }
                        .disabled(session.terminalBundleID == nil)
                }
            }
            if session.canApproveHere {
                HStack(spacing: 6) {
                    CapsuleButton(title: "Open") { claude.open(session) }.disabled(session.terminalBundleID == nil)
                    CapsuleButton(title: "Deny") { claude.deny(session) }
                    CapsuleButton(title: "Allow", tint: Theme.attention.opacity(0.9)) { claude.approve(session) }
                }
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(needsYou ? Theme.attention.opacity(0.1) : Theme.fill, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .contextMenu { Button("Hide") { claude.dismiss(session) } }
    }

    private var statusText: String {
        switch session.status {
        case .working: return "working"
        case .needsPermission: return "needs approval"
        case .asking: return "has a question"
        case .done: return "done"
        }
    }

    private var subtitle: String {
        if case .needsPermission(let message) = session.status, !message.isEmpty { return message }
        return session.lastPrompt ?? session.cwd ?? ""
    }
}

private struct StatusIcon: View {
    let status: ClaudeStatus
    var body: some View {
        Group {
            switch status {
            case .working: ProgressView().controlSize(.small).scaleEffect(0.6)
            case .needsPermission: Image(systemName: "hand.raised.fill").foregroundStyle(Theme.attention)
            case .asking: Image(systemName: "questionmark.bubble.fill").foregroundStyle(Theme.attention)
            case .done: Image(systemName: "checkmark").foregroundStyle(Theme.Accent.disk)
            }
        }
        .font(.system(size: 12)).frame(width: 16, height: 16)
    }
}
