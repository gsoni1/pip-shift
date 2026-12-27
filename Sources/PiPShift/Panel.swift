import SwiftUI

struct Panel: View {
    let controller: Controller
    var close: () -> Void
    private let tint = Color(red: 0.025, green: 0.47, blue: 0.53)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable().frame(width: 42, height: 42)
                Text("PiP Shift").font(.system(size: 23, weight: .bold, design: .rounded))
                Spacer()
                Toggle("Auto-adjust", isOn: Binding(get: { controller.automatic },
                                                    set: controller.setAutomatic))
                    .toggleStyle(.switch)
                    .font(.system(size: 12, weight: .medium))
                    .help("Automatically move Chrome’s floating video away from text")
            }
            .padding(.bottom, 16)
            MovePreview(instantSnap: controller.instantSnap)
                .id(controller.instantSnap)
            VStack(alignment: .leading, spacing: 7) {
                if controller.ready {
                    HStack(spacing: 8) {
                        Circle().fill(statusColor).frame(width: 9, height: 9)
                        Text(controller.activity.title)
                            .font(.system(size: 17, weight: .semibold))
                            .help(controller.playerInfo.isEmpty ? controller.activity.detail :
                          "Player size and position in points: \(controller.playerInfo). \(controller.lastMove)")
                    }
                    Text(controller.activity.detail)
                } else {
                    Text("Keep your reading space clear")
                        .font(.system(size: 18, weight: .semibold)).foregroundStyle(.primary)
                    Text("Allow both permissions, then press ⌥P on a YouTube video in Chrome. PiP Shift finds room for the player as you work.")
                }
            }
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(height: 77, alignment: .leading)
            .padding(.vertical, 6)
            settings
            HStack(spacing: 6) {
                Image(systemName: "lock.fill")
                Text("Screen checks stay on this Mac. No images are saved.")
            }
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.top, 15)
            Divider().padding(.vertical, 12)
            HStack {
                Image(systemName: "menubar.rectangle")
                    .font(.system(size: 16))
                Text("Runs in the menu bar when closed.")
                    .font(.system(size: 12))
                Spacer()
                Button(controller.ready ? "Done" : "Close", action: close)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
            }
            .foregroundStyle(.secondary)
        }
        .frame(width: 400)
        .padding(.horizontal, 26)
        .padding(.top, 36)
        .padding(.bottom, 20)
        .background(Color(nsColor: .windowBackgroundColor))
        .tint(tint)
    }

    private var statusColor: Color {
        if controller.activity.warning { return .orange }
        return controller.automatic ? .green : .secondary
    }

    private var settings: some View {
        VStack(spacing: 0) {
            if controller.ready { controls } else { permissions }
            Divider().padding(.leading, 50)
            row("Real-time mode", "Faster checks use more CPU and battery.", icon: "bolt.fill") {
                Toggle("Real-time mode", isOn: Binding(get: { controller.realTime }, set: controller.setRealTime))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .disabled(controller.choosing)
                    .help("Check more often while Auto-adjust is on")
            }
            Divider().padding(.leading, 50)
            row("Instant snap", "Ask Chrome to skip the slide animation.", icon: "arrow.right.to.line") {
                Toggle("Instant snap", isOn: Binding(get: { controller.instantSnap }, set: controller.setInstantSnap))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .disabled(controller.choosing)
                    .help("Move directly to the new spot when Chrome allows it")
            }
        }
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.85), in: RoundedRectangle(cornerRadius: 13))
        .overlay { RoundedRectangle(cornerRadius: 13).strokeBorder(.primary.opacity(0.09)) }
    }

    @ViewBuilder private var permissions: some View {
        permission(accessibilityTitle, "Move the floating player.", icon: "accessibility",
                   allowed: controller.accessibility, allow: controller.allowAccessibility)
        Divider().padding(.leading, 50)
        permission("Screen Recording", "Find text behind the video.", icon: "rectangle.inset.filled.on.rectangle",
                   allowed: controller.recording, allow: controller.allowRecording)
    }

    private var accessibilityTitle: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        if version.majorVersion == 27 && version.minorVersion < 3 { return "Device Control and Data Access" }
        return "Accessibility"
    }

    @ViewBuilder private var controls: some View {
        row("Find open space", "Check the current layout once.", icon: "viewfinder") {
            Button("Check Now") { controller.start(checkNow: true) }.disabled(controller.choosing)
        }
        Divider().padding(.leading, 50)
        row("Choose Player", "Point at a floating Chrome player.", icon: "cursorarrow.rays") {
            Button(controller.choosing ? "Cancel" : "Choose…") {
                controller.start(choose: !controller.choosing)
            }
        }
    }

    private func permission(_ title: String, _ reason: String, icon: String, allowed: Bool,
                            allow: @escaping () -> Void) -> some View {
        row(title, reason, icon: icon) {
            if allowed {
                Label("Allowed", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(.green)
            } else {
                Button("Allow…", action: allow).accessibilityLabel("Allow \(title)")
            }
        }
    }

    private func row(_ title: String, _ reason: String, icon: String,
                     @ViewBuilder trailing: () -> some View) -> some View {
        HStack(spacing: 11) {
            Image(systemName: icon)
                .font(.system(size: 19, weight: .medium))
                .frame(width: 27).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(reason).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            trailing().controlSize(.regular)
        }
        .padding(.horizontal, 14)
        .frame(height: 54)
    }
}
