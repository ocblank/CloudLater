import Cocoa
import ApplicationServices

// English AuthKit dialog. Keep all matching local to one system window.
func clean(_ s: String) -> String {
    s.replacingOccurrences(of: "’", with: "'")
        .split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
}
func target(_ labels: [String], _ buttons: [String]) -> Bool {
    let text = labels.map(clean)
    let names = buttons.map(clean)
    return text.contains { $0.hasPrefix("This Mac can't connect to iCloud because of a problem with ") }
        && text.contains { $0.contains("Open Apple Account settings to fix this problem.") }
        && names.filter { $0 == "Later" }.count == 1
        && names.contains { ["Apple Account Settings…", "Apple Account Settings...", "Apple Account Settings"].contains($0) }
}
if CommandLine.arguments.contains("--test") {
    let title = "This Mac can’t connect to iCloud because of a problem with “test@example.invalid”."
    let body = "Open Apple Account settings to fix this problem."
    let buttons = ["Later", "Apple Account Settings…"]
    precondition(target([title, body], buttons))
    precondition(target([clean(title) + " " + clean(body)], buttons.reversed()))
    for service in ["iMessage", "FaceTime", "your Apple Account", "Game Center", "Apple Media Services"] {
        precondition(!target([title.replacingOccurrences(of: "iCloud", with: service), body], buttons))
    }
    precondition(!target([title], buttons))
    precondition(!target([body], buttons))
    precondition(!target([title, body], ["Later", "Continue"]))
    precondition(!target([title, body], ["OK", buttons[1]]))
    precondition(!target([title, body], buttons + ["Later"]))
    print("12 matching tests passed")
    exit(0)
}

func attr<T>(_ e: AXUIElement, _ key: String) -> T? {
    var result: CFTypeRef?
    guard AXUIElementCopyAttributeValue(e, key as CFString, &result) == .success else { return nil }
    return result as? T
}

func dismiss(_ win: AXUIElement) -> AXError? {
    var labels = [String](), names = [String](), later: AXUIElement?
    var remaining = 120
    func visit(_ e: AXUIElement, _ depth: Int) {
        guard remaining > 0, depth < 10 else { return }
        remaining -= 1
        let role: String = attr(e, kAXRoleAttribute) ?? ""
        if role == "AXButton" {
            let name: String = attr(e, kAXTitleAttribute) ?? attr(e, kAXDescriptionAttribute) ?? ""
            names.append(name)
            if clean(name) == "Later" { later = e }
            return
        }
        if role == "AXStaticText" || role == "AXHeading" || depth == 0 || role == "AXGroup" {
            for key in [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute] {
                if let s: String = attr(e, key) { labels.append(s) }
            }
        }
        if ["AXTextField", "AXTextArea", "AXWebArea", "AXStaticText"].contains(role) { return }
        let children: [AXUIElement] = attr(e, kAXChildrenAttribute) ?? []
        for child in children.prefix(120) { visit(child, depth + 1) }
    }
    visit(win, 0)
    guard let b = later, target(labels, names) else { return nil }
    return AXUIElementPerformAction(b, kAXPressAction as CFString)
}

final class Watcher: NSObject, NSApplicationDelegate {
    private let hosts: Set<String> = ["UserNotificationCenter", "AuthKitUIMacService",
        "akd", "com.apple.iCloudHelper", "iCloudUserNotificationsd", "iCloudNotificationAgent",
        "accountsd", "appleaccountd", "CoreServicesUIAgent"]
    private var item: NSStatusItem!
    private let status = NSMenuItem()
    private let count = NSMenuItem()
    private var paused = false
    private var hits = 0
    private var observers: [pid_t: AXObserver] = [:]
    private var pending = false
    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "cloud.slash", accessibilityDescription: "CloudLater")
        if item.button?.image == nil { item.button?.title = "CL" }
        item.button?.toolTip = "CloudLater"
        let menu = NSMenu()
        menu.addItem(status)
        count.title = "Dismissed this session: 0"
        menu.addItem(count)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Pause", action: #selector(toggle(_:)), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Accessibility Settings…", action: #selector(settings), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Quit CloudLater", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(launched(_:)),
            name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        scan()
        let timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in self?.scan() }
        timer.tolerance = 0.15
    }
    @objc func settings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
    @objc func toggle(_ sender: NSMenuItem) {
        paused.toggle()
        sender.title = paused ? "Resume" : "Pause"
        scan()
    }
    @objc func launched(_ note: Notification) {
        if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
           allowed(app) { soon() }
    }
    func allowed(_ app: NSRunningApplication) -> Bool {
        guard let url = app.executableURL, url.path.hasPrefix("/System/Library/") else { return false }
        return hosts.contains(url.lastPathComponent)
    }
    func soon() {
        guard !pending else { return }
        pending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            self?.pending = false
            self?.scan()
        }
    }
    func observe(_ pid: pid_t, _ app: AXUIElement) {
        guard observers[pid] == nil else { return }
        var observer: AXObserver?
        let result = AXObserverCreate(pid, { _, _, _, context in
            if let context = context { Unmanaged<Watcher>.fromOpaque(context).takeUnretainedValue().soon() }
        }, &observer)
        guard result == .success, let obs = observer else { return }
        observers[pid] = obs
        if AXObserverAddNotification(obs, app, kAXWindowCreatedNotification as CFString,
            Unmanaged.passUnretained(self).toOpaque()) == .success {
            CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(obs), .commonModes)
        }
    }
    func scan() {
        guard !paused, AXIsProcessTrusted() else {
            status.title = paused ? "Paused" : "Needs Accessibility permission"
            item.button?.appearsDisabled = true
            return
        }
        item.button?.appearsDisabled = false
        status.title = "Watching for the iCloud alert"
        let apps = NSWorkspace.shared.runningApplications.filter(allowed)
        let live = Set(apps.map { $0.processIdentifier })
        for pid in Array(observers.keys) where !live.contains(pid) {
            if let obs = observers.removeValue(forKey: pid) {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(obs), .commonModes)
            }
        }
        for app in apps {
            let pid = app.processIdentifier
            let root = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(root, 0.2)
            observe(pid, root)
            let windows: [AXUIElement] = attr(root, kAXWindowsAttribute) ?? []
            for win in windows {
                guard let outcome = dismiss(win) else { continue }
                if outcome == .success {
                    hits += 1
                    count.title = "Dismissed this session: \(hits)"
                } else {
                    count.title = "Couldn’t press Later (\(outcome.rawValue))"
                }
            }
        }
    }
}
let app = NSApplication.shared
let watcher = Watcher()
app.setActivationPolicy(.accessory)
app.delegate = watcher
app.run()
