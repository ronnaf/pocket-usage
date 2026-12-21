import Combine
import AppKit
import SwiftUI

struct WindowLimit: Decodable {
    let label: String
    let left: Double
    let reset: TimeInterval
    var percent: String { left.formatted(.number.precision(.fractionLength(0...1))) + "%" }
}

struct Account: Decodable {
    let rows: [WindowLimit]
    let plan: String?
    let stamp, periodEnd, estimate: TimeInterval?
    let offline: Bool?

    var active: [WindowLimit] {
        rows.filter { $0.reset == 0 || $0.reset > Date().timeIntervalSince1970 }
    }
}

func logo(_ index: Int) -> NSImage? {
    guard let url = Bundle.main.url(forResource: index == 0 ? "codex" : "claude", withExtension: "svg"),
          let image = NSImage(contentsOf: url) else { return nil }
    image.size = NSSize(width: 13, height: 13)
    image.isTemplate = true
    return image
}

enum Reader {
    static func load(force: Bool) throws -> [Account] {
        let task = Process(), pipe = Pipe()
        let python = ["/opt/homebrew/bin/python3", "/usr/local/bin/python3", "/usr/bin/python3"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
        guard let python, let script = Bundle.main.path(forResource: "usage", ofType: "py") else {
            throw CocoaError(.fileNoSuchFile)
        }
        task.executableURL = URL(fileURLWithPath: python)
        task.arguments = ["-I", script, force ? "refresh" : "read"]
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        try task.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        let result = try JSONDecoder().decode([Account].self, from: data)
        guard task.terminationStatus == 0, result.count == 2 else { throw CocoaError(.fileReadCorruptFile) }
        return result
    }
}

final class Monitor: ObservableObject {
    @Published var accounts: [Account] = []
    @Published var checking = false
    @Published var message = "Checking usage…"
    private var timer: Timer?

    init() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func refresh(_ force: Bool = false) {
        guard !checking else { return }
        checking = true
        DispatchQueue.global(qos: .utility).async {
            let result = try? Reader.load(force: force)
            DispatchQueue.main.async {
                self.checking = false
                guard let result else {
                    self.message = "Check Python 3 installation"
                    return
                }
                self.accounts = result
                self.message = result[0].offline == true ? "Codex unavailable" :
                    "Checked " + Date().formatted(date: .omitted, time: .shortened)
            }
        }
    }
}

let ink = Color(red: 0.78, green: 0.83, blue: 0.8)
let graphite = Color(red: 0.145, green: 0.153, blue: 0.161)

struct Dither: View {
    var bar = false
    var body: some View {
        Canvas { context, size in
            let grid = [0,8,2,10,12,4,14,6,3,11,1,9,15,7,13,5]
            let step = bar ? 1 : 2
            var dots = Path()
            for y in stride(from: 0, to: Int(size.height), by: step) {
                for x in stride(from: 0, to: Int(size.width), by: step) {
                    let u = Double(x) / size.width, v = Double(y) / size.height
                    let arc = hypot((u-0.94)*1.55, (v-0.24)*1.8)
                    let star = max(0, 1-sqrt(abs(u-0.83)/0.103)-sqrt(abs(v-0.056)/0.052))
                    let tone = bar ? 0.34+u*1.25 : 5*star+0.9*exp(-pow((arc-0.408)/0.08,2))
                    if tone > (Double(grid[(y/step%4)*4+x/step%4])+0.5)/16 {
                        dots.addRect(CGRect(x:x, y:y, width:step, height:step))
                    }
                }
            }
            context.fill(dots, with: .color(ink))
        }.allowsHitTesting(false)
    }
}

struct ProviderCard: View {
    let index: Int
    let account: Account
    var billing: String {
        guard let date = account.periodEnd ?? account.estimate else { return "View subscription details" }
        let prefix = account.periodEnd == nil ? "Estimated renewal " : "Period ends "
        return prefix + Date(timeIntervalSince1970: date).formatted(date: .abbreviated, time: .omitted)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                if let image = logo(index) {
                    Image(nsImage: image).resizable().frame(width: 16, height: 16)
                }
                Text(index == 0 ? "Codex" : "Claude Code").font(.system(size: 14, weight: .semibold))
                Text(account.plan ?? "").foregroundStyle(.secondary)
                Spacer()
                if let stamp = account.stamp, Date().timeIntervalSince1970 - stamp > 360 {
                    Text(Date(timeIntervalSince1970: stamp), style: .relative).font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.top, 16)
            .padding(.horizontal, 16)
            if account.active.isEmpty {
                Text(index == 0 ? "Check your Codex sign-in" : "Waiting for Claude Code usage")
                    .foregroundStyle(.secondary).padding(.horizontal, 16)
            }
            ForEach(Array(account.active.enumerated()), id: \.offset) { _, limit in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(limit.label + " allowance")
                        Spacer()
                        Text(limit.percent + " left").fontWeight(.semibold)
                    }
                    GeometryReader { geo in
                        Dither(bar: true).frame(width: geo.size.width * limit.left / 100)
                            .clipShape(Capsule())
                    }.frame(height: 8).background(Color.white.opacity(0.14)).clipShape(Capsule())
                    if limit.reset > 0 {
                        Text("Refreshes " + Date(timeIntervalSince1970: limit.reset).formatted(.dateTime.weekday(.wide).hour().minute()))
                            .foregroundStyle(.secondary)
                    }
                }.padding(.horizontal, 16)
            }
            HStack {
                Text(billing)
                Spacer()
                Link("Billing", destination: URL(string: index == 0 ? "https://chatgpt.com/#settings/Subscription" : "https://claude.ai/settings/billing")!)
                    .underline().tint(.white)
            }.padding(.horizontal, 16).frame(height: 36).background(graphite)
        }
        .background(Color(red: 0.11, green: 0.118, blue: 0.125))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.15)))
    }
}

struct Dashboard: View {
    @ObservedObject var monitor: Monitor
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Usage remaining").font(.system(size: 16, weight: .semibold)).padding(.leading, 16)
            ForEach(monitor.accounts.indices, id: \.self) { i in
                ProviderCard(index: i, account: monitor.accounts[i])
            }
            HStack {
                Text(monitor.checking ? "Checking usage…" : monitor.message)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Refresh") { monitor.refresh(true) }.disabled(monitor.checking)
                Button("Quit") { NSApp.terminate(nil) }.keyboardShortcut("q")
            }.buttonStyle(.plain).padding(.horizontal, 16)
        }
        .font(.system(size: 12))
        .padding(12).padding(.top, 4).frame(width: 344)
        .background(Dither().background(graphite))
        .preferredColorScheme(.dark)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let monitor = Monitor()
    let popover = NSPopover()
    var item: NSStatusItem!
    var observer: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = self
        item.button?.action = #selector(toggle)
        popover.behavior = .transient
        let host = NSHostingController(rootView: Dashboard(monitor: monitor))
        host.sizingOptions = [.preferredContentSize, .intrinsicContentSize]
        popover.contentViewController = host
        observer = monitor.$accounts.receive(on: RunLoop.main).sink { [weak self] accounts in
            self?.draw(accounts)
        }
    }

    func draw(_ accounts: [Account]) {
        let title = NSMutableAttributedString(string: "")
        var details: [String] = []
        for (i, account) in accounts.enumerated() {
            guard let limit = account.active.first else { continue }
            if title.length > 0 { title.append(NSAttributedString(string: "   ")) }
            let name = i == 0 ? "Codex" : "Claude"
            if let image = logo(i) {
                let icon = NSTextAttachment()
                icon.image = image
                icon.bounds = CGRect(x: 0, y: -2, width: 13, height: 13)
                title.append(NSAttributedString(attachment: icon))
            } else {
                title.append(NSAttributedString(string: name))
            }
            title.append(NSAttributedString(string: " " + limit.percent, attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
                .foregroundColor: NSColor.labelColor
            ]))
            details.append(name + " · " + limit.label + " · " + limit.percent + " left")
        }
        if title.length == 0 { title.append(NSAttributedString(string: "Pocket Usage")) }
        item.button?.attributedTitle = title
        item.button?.toolTip = details.joined(separator: "\n")
        if popover.isShown { resize() }
    }

    func resize() {
        guard let view = popover.contentViewController?.view else { return }
        view.layoutSubtreeIfNeeded()
        popover.contentSize = view.fittingSize
    }

    @objc func toggle() {
        guard let button = item.button else { return }
        if popover.isShown { popover.performClose(nil); return }
        monitor.refresh()
        resize()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate(ignoringOtherApps: true)
    }
}

if CommandLine.arguments.contains("--check") {
    guard logo(0) != nil, logo(1) != nil else { fatalError("Missing logo") }
    let accounts = try Reader.load(force: false)
    precondition(accounts.count == 2)
    exit(0)
}
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
