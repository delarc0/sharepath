import AppKit
import SharePathCore
import SwiftUI

@main
struct SharePathMenu: App {
    @StateObject private var model = PanelModel(demo: CommandLine.arguments.contains("--demo"))

    var body: some Scene {
        MenuBarExtra("SharePath", systemImage: model.report?.needsAttention == true
                     ? "externaldrive.badge.exclamationmark" : "externaldrive.connected.to.line.below") {
            Panel(model: model)
        }
        .menuBarExtraStyle(.window)
    }
}

// MenuBarExtra keeps its SwiftUI view alive between clicks. Watch the actual panel
// so every presentation samples again and local paths stay private on the next open.
private struct PanelVisibility: NSViewRepresentable {
    let changed: (Bool) -> Void

    func makeNSView(context: Context) -> Observer { Observer() }
    func updateNSView(_ view: Observer, context: Context) { view.changed = changed }

    final class Observer: NSView {
        var changed: ((Bool) -> Void)?
        private var visible = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let center = NotificationCenter.default
            center.removeObserver(self, name: NSWindow.didChangeOcclusionStateNotification, object: nil)
            if let window {
                center.addObserver(self, selector: #selector(visibilityChanged(_:)),
                                   name: NSWindow.didChangeOcclusionStateNotification, object: window)
            }
            visibilityChanged()
        }

        @objc private func visibilityChanged(_ notification: Notification? = nil) {
            let next = window?.occlusionState.contains(.visible) == true
            guard next != visible else { return }
            visible = next
            // Let AppKit finish laying out the window before changing SwiftUI state.
            DispatchQueue.main.async { [weak self] in self?.changed?(next) }
        }
    }
}

@MainActor
final class PanelModel: ObservableObject {
    @Published var inspection: Inspection?
    @Published var checking = false
    @Published var message: String?
    var report: Report? { inspection?.report }
    let demo: Bool

    init(demo: Bool = false) {
        self.demo = demo
        if demo { inspection = .demo }
    }

    func check() {
        guard !checking, !demo else { return }
        checking = true
        message = nil
        Task {
            defer { checking = false }
            do {
                inspection = try await Task.detached(priority: .userInitiated) { try Inspection.inspect() }.value
            } catch {
                inspection = nil
                message = (error as? InspectionError)?.errorDescription ?? "Could not read the mount table."
            }
        }
    }

    func remember() {
        guard !demo, let inspection else { return }
        do {
            try inspection.remember()
            check()
        } catch {
            message = InspectionError.incomplete.errorDescription
        }
    }
}

struct Panel: View {
    @ObservedObject var model: PanelModel
    @State private var showPaths = false
    @State private var copied = false
    @State private var confirming = false
    @State private var showingReport = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("SharePath", systemImage: "externaldrive.connected.to.line.below")
                    .font(.headline)
                Spacer()
                if model.demo { Text("Demo").foregroundStyle(.secondary) }
                else if model.checking {
                    ProgressView().controlSize(.small).accessibilityLabel("Checking shares")
                } else {
                    Button(action: model.check) { Image(systemName: "arrow.clockwise") }
                        .buttonStyle(.borderless).help("Check again").accessibilityLabel("Check again")
                }
            }
            if let message = model.message {
                Text(message).font(.callout).fixedSize(horizontal: false, vertical: true)
            }
            if let report = model.report {
                Label(report.summary, systemImage: report.needsAttention ? "exclamationmark.triangle.fill"
                      : (report.shares.isEmpty ? "externaldrive" : "checkmark.circle.fill"))
                    .foregroundStyle(report.needsAttention ? Color.orange : Color.primary)
                    .font(.system(size: 16, weight: .semibold))
                ViewThatFits(in: .vertical) {
                    readings(report).fixedSize(horizontal: false, vertical: true)
                    ScrollView { readings(report) }
                }
                .frame(maxHeight: 306)
                .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button {
                        NSPasteboard.general.clearContents()
                        copied = NSPasteboard.general.setString(report.text, forType: .string)
                    } label: {
                        Label(copied ? "Copied" : "Copy redacted report", systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                    .task(id: copied) {
                        if copied {
                            try? await Task.sleep(for: .seconds(2))
                            if !Task.isCancelled { copied = false }
                        }
                    }
                    Spacer()
                    Button(showingReport ? "Back" : "Preview") { showingReport.toggle() }
                }.disabled(model.checking)
            } else if model.checking {
                Text("Checking SMB shares and sampling traffic…").foregroundStyle(.secondary)
            }
            Divider()
            HStack {
                Menu("Paths") {
                    Toggle("Show local paths", isOn: $showPaths)
                    Button("Remember current paths…") { confirming = true }
                        .disabled(model.demo || model.report?.shares.isEmpty != false)
                    Button("Forget remembered paths") {
                        Inspection.forget()
                        model.check()
                    }.disabled(model.demo || model.report?.baseline.isEmpty != false)
                }
                .fixedSize().disabled(model.checking || model.report == nil)
                Spacer()
                Text("Read-only").foregroundStyle(.secondary).font(.caption)
                Button("Quit") { NSApplication.shared.terminate(nil) }.buttonStyle(.borderless)
            }
        }
        .frame(width: 336).padding(16)
        .background {
            PanelVisibility { visible in
                if visible {
                    model.check()
                } else {
                    showPaths = false
                    showingReport = false
                    copied = false
                }
            }
            .allowsHitTesting(false)
        }
        .confirmationDialog("Remember these paths?", isPresented: $confirming) {
            Button("Remember") { model.remember() }
        } message: {
            Text("Replace the previous comparison on this Mac with the current paths and identities. No files are written to your NAS.")
        }
    }

    private func readings(_ report: Report) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            if showingReport {
                Text(report.text).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
            } else {
                details(report)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func details(_ report: Report) -> some View {
        if report.shares.isEmpty {
            Text("Mount a server in Finder, then check again. SharePath only inspects existing connections.")
                .fixedSize(horizontal: false, vertical: true).foregroundStyle(.secondary)
        }
        ForEach(report.traffic, id: \.server) { traffic in
            VStack(alignment: .leading, spacing: 4) {
                Text("Server \(traffic.server) · one-second sample").font(.caption).foregroundStyle(.secondary)
                if let observed = traffic.observed {
                    if observed.isEmpty { Text("No traffic observed") }
                    ForEach(observed, id: \.link) { item in
                        HStack {
                            Text(item.link.rawValue).fontWeight(.semibold)
                            Spacer()
                            Text(item.amount.rawValue).font(.callout)
                        }
                    }
                } else {
                    Text("Traffic unknown")
                    if let hint = traffic.hint {
                        Text(hint).font(.callout).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(10).background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 9))
        }
        if !report.sessions.isEmpty {
            ForEach(report.sessions.indices, id: \.self) { i in
                let channels = report.sessions[i]
                HStack {
                    Text("Session \(i + 1) · SMB channels")
                    Spacer()
                    if let rate = channels.first(where: { $0.active && $0.link == .ethernet })?.gigabits {
                        Text("\(rate.formatted()) Gb/s link")
                    }
                }.font(.caption).foregroundStyle(.secondary)
                ForEach(Link.allCases, id: \.self) { link in
                    let matching = channels.filter { $0.link == link }
                    if !matching.isEmpty {
                        let active = matching.filter(\.active).count
                        HStack {
                            Label(link.rawValue, systemImage: link == .wifi ? "wifi" : "cable.connector.horizontal")
                            if matching.contains(where: \.main) {
                                Text("Main").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("\(active) active · \(matching.count - active) inactive")
                        }
                    }
                }
            }
        }
        if !report.baseline.isEmpty {
            ForEach(report.baseline.indices, id: \.self) { i in
                Text("Remembered path \(i + 1) · \(report.baseline[i].explanation)").font(.callout)
            }
        }
        if report.shares.contains(where: { $0.session == nil }) {
            Text("Channel details unavailable for some shares.").font(.caption).foregroundStyle(.secondary)
        }
        ForEach(report.shares, id: \.number) { share in
            HStack {
                Image(systemName: share.responding && share.duplicateOf == nil ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(share.responding && share.duplicateOf == nil ? Color.green : .orange)
                if showPaths, let paths = model.inspection?.localPaths, paths.indices.contains(share.number - 1) {
                    Text(paths[share.number - 1]).lineLimit(1).truncationMode(.middle)
                } else {
                    Text("Share \(share.number)")
                }
                Spacer()
                if let number = share.duplicateOf { Text("Copy of \(number)") }
                else if !share.responding { Text("No response") }
                else { Text("Server \(share.server)").foregroundStyle(.secondary) }
            }
        }
    }
}
