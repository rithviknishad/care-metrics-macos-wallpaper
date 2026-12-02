// Care Live Wallpaper — puts web/index.html behind the desktop icons on every display.
//
// Each screen gets a borderless window at the desktop window level (above the
// system wallpaper, below Finder's icons) hosting a WKWebView. A menu bar item
// controls when it animates, heart rate, effects, appearance and frame rate.

import AppKit
import IOKit.ps
import ServiceManagement
import WebKit

// MARK: - The Care mark (5 x 4 cells)

struct MarkCell { let x: Int; let y: Int; let dark: Bool }

let markCells: [MarkCell] = [
    MarkCell(x: 1, y: 0, dark: false), MarkCell(x: 3, y: 0, dark: false),
    MarkCell(x: 0, y: 1, dark: false), MarkCell(x: 4, y: 1, dark: false),
    MarkCell(x: 2, y: 1, dark: true),
    MarkCell(x: 1, y: 2, dark: true), MarkCell(x: 2, y: 2, dark: true), MarkCell(x: 3, y: 2, dark: true),
    MarkCell(x: 2, y: 3, dark: true),
]
let markCornerRadius: CGFloat = 11.43 / 80

func markHas(_ x: Int, _ y: Int) -> Bool { markCells.contains { $0.x == x && $0.y == y } }

/// Corner radii (TL, TR, BR, BL) in cell units: rounded unless another cell touches that corner.
func markRadii(_ c: MarkCell) -> [CGFloat] {
    func free(_ px: Int, _ py: Int) -> Bool {
        for (dx, dy) in [(-1, -1), (0, -1), (-1, 0), (0, 0)] {
            let cx = px + dx, cy = py + dy
            if (cx != c.x || cy != c.y) && markHas(cx, cy) { return false }
        }
        return true
    }
    return [free(c.x, c.y), free(c.x + 1, c.y), free(c.x + 1, c.y + 1), free(c.x, c.y + 1)]
        .map { $0 ? markCornerRadius : 0 }
}

/// Rounded rect with per-corner radii, in a y-down coordinate space.
func cornerPath(_ r: CGRect, _ rad: [CGFloat]) -> CGPath {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: r.minX + rad[0], y: r.minY))
    p.addLine(to: CGPoint(x: r.maxX - rad[1], y: r.minY))
    if rad[1] > 0 { p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.maxY), radius: rad[1]) }
    p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - rad[2]))
    if rad[2] > 0 { p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.maxY), radius: rad[2]) }
    p.addLine(to: CGPoint(x: r.minX + rad[3], y: r.maxY))
    if rad[3] > 0 { p.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.minY), radius: rad[3]) }
    p.addLine(to: CGPoint(x: r.minX, y: r.minY + rad[0]))
    if rad[0] > 0 { p.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.minY), radius: rad[0]) }
    p.closeSubpath()
    return p
}

/// Paths for the light squares (one each) and the dark plus (one fused path), y-down.
func markPaths(origin: CGPoint, cell s: CGFloat) -> (light: [CGPath], dark: CGPath) {
    var light: [CGPath] = []
    let dark = CGMutablePath()
    for c in markCells {
        let r = CGRect(x: origin.x + CGFloat(c.x) * s, y: origin.y + CGFloat(c.y) * s, width: s, height: s)
        let rad = markRadii(c).map { $0 * s }
        if !c.dark { light.append(cornerPath(r, rad)); continue }
        // Stretch into same-colour neighbours so the plus fills as one shape.
        let e = s * 0.5
        let h = CGRect(x: r.minX - (markHas(c.x - 1, c.y) ? e : 0), y: r.minY,
                       width: s + (markHas(c.x - 1, c.y) ? e : 0) + (markHas(c.x + 1, c.y) ? e : 0), height: s)
        let v = CGRect(x: r.minX, y: r.minY - (markHas(c.x, c.y - 1) ? e : 0),
                       width: s, height: s + (markHas(c.x, c.y - 1) ? e : 0) + (markHas(c.x, c.y + 1) ? e : 0))
        dark.addPath(cornerPath(h, rad))
        dark.addPath(cornerPath(v, rad))
    }
    return (light, dark)
}

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

// MARK: - App icon (rendered at build time: `CareLiveWallpaper --render-icon out.png 1024`)

func renderIcon(to path: String, pixels: Int) -> Bool {
    let S = CGFloat(pixels)
    guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
          let cg = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                             space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return false }
    cg.translateBy(x: 0, y: S)
    cg.scaleBy(x: 1, y: -1)

    let inset = S * 100 / 1024
    let body = CGRect(x: inset, y: inset, width: S - 2 * inset, height: S - 2 * inset)
    let bodyPath = CGPath(roundedRect: body, cornerWidth: body.width * 0.225, cornerHeight: body.width * 0.225, transform: nil)

    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -S * 0.008), blur: S * 0.025, color: rgb(0x000000, 0.45))
    cg.addPath(bodyPath); cg.setFillColor(rgb(0x06120b)); cg.fillPath()
    cg.restoreGState()

    cg.saveGState()
    cg.addPath(bodyPath); cg.clip()
    let bg = CGGradient(colorsSpace: cs, colors: [rgb(0x0f2c1a), rgb(0x030906)] as CFArray, locations: [0, 1])!
    cg.drawLinearGradient(bg, start: CGPoint(x: S / 2, y: body.minY), end: CGPoint(x: S / 2, y: body.maxY), options: [])
    let glow = CGGradient(colorsSpace: cs, colors: [rgb(0x2a8a4c, 0.55), rgb(0x2a8a4c, 0)] as CFArray, locations: [0, 1])!
    cg.drawRadialGradient(glow, startCenter: CGPoint(x: S / 2, y: S / 2), startRadius: 0,
                          endCenter: CGPoint(x: S / 2, y: S / 2), endRadius: body.width * 0.48, options: [])
    // pixel grid, aligned to the mark (1 mark cell = 3 grid cells)
    let cell = body.width * 0.135
    let g = cell / 3
    let origin = CGPoint(x: S / 2 - 2.5 * cell, y: S / 2 - 2 * cell)
    if pixels >= 64 {
        let pad = g * 0.09
        var gy = origin.y - ceil((origin.y - body.minY) / g) * g
        let gx0 = origin.x - ceil((origin.x - body.minX) / g) * g
        while gy < body.maxY {
            var gx = gx0
            while gx < body.maxX {
                cg.addPath(CGPath(roundedRect: CGRect(x: gx + pad, y: gy + pad, width: g - 2 * pad, height: g - 2 * pad),
                                  cornerWidth: g * 0.16, cornerHeight: g * 0.16, transform: nil))
                gx += g
            }
            gy += g
        }
        cg.setFillColor(rgb(0xffffff, 0.045)); cg.fillPath()
        // a strip of ECG pixels through the cross-bar
        let row = origin.y + 2 * cell + g
        let ecg: [(Int, Int)] = [(-10, 0), (-9, 1), (-8, 0), (-7, 0), (-6, 0), (6, 0), (7, 0), (8, 1), (9, 1), (10, 0)]
        for (i, dy) in ecg {
            let x = S / 2 - g / 2 + CGFloat(i) * g
            guard x > body.minX, x + g < body.maxX else { continue }
            cg.addPath(CGPath(roundedRect: CGRect(x: x + pad, y: row - CGFloat(dy) * g + pad, width: g - 2 * pad, height: g - 2 * pad),
                              cornerWidth: g * 0.16, cornerHeight: g * 0.16, transform: nil))
        }
        cg.setFillColor(rgb(0x6dbf86, 0.55)); cg.fillPath()
    }
    cg.restoreGState()

    let paths = markPaths(origin: origin, cell: cell)
    let lightG = CGGradient(colorsSpace: cs, colors: [rgb(0x7fd096), rgb(0x499d65)] as CFArray, locations: [0, 1])!
    for (i, p) in paths.light.enumerated() {
        let c = markCells.filter { !$0.dark }[i]
        let r = CGRect(x: origin.x + CGFloat(c.x) * cell, y: origin.y + CGFloat(c.y) * cell, width: cell, height: cell)
        cg.saveGState(); cg.addPath(p); cg.clip()
        cg.drawLinearGradient(lightG, start: CGPoint(x: r.minX, y: r.minY), end: CGPoint(x: r.maxX, y: r.maxY), options: [])
        cg.restoreGState()
    }
    let darkG = CGGradient(colorsSpace: cs, colors: [rgb(0x56a067), rgb(0x165c27)] as CFArray, locations: [0, 1])!
    cg.saveGState(); cg.addPath(paths.dark); cg.clip()
    cg.drawLinearGradient(darkG, start: CGPoint(x: origin.x + 2.14 * cell, y: origin.y + 1.125 * cell),
                          end: CGPoint(x: origin.x + 2.91 * cell, y: origin.y + 3.96 * cell),
                          options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    cg.restoreGState()

    guard let image = cg.makeImage() else { return false }
    let rep = NSBitmapImageRep(cgImage: image)
    guard let data = rep.representation(using: .png, properties: [:]) else { return false }
    return (try? data.write(to: URL(fileURLWithPath: path))) != nil
}

func menuBarImage() -> NSImage {
    let img = NSImage(size: NSSize(width: 20, height: 18), flipped: true) { _ in
        guard let cg = NSGraphicsContext.current?.cgContext else { return false }
        let s: CGFloat = 3.6
        let paths = markPaths(origin: CGPoint(x: (20 - 5 * s) / 2, y: (18 - 4 * s) / 2), cell: s)
        cg.setFillColor(rgb(0x000000, 0.5))
        for p in paths.light { cg.addPath(p) }
        cg.fillPath()
        cg.setFillColor(rgb(0x000000, 1))
        cg.addPath(paths.dark)
        cg.fillPath()
        return true
    }
    img.isTemplate = true
    return img
}

// MARK: - Care deployment metrics (metrics.ohc.network)

/// What the page needs to run the live count: index.json as published, plus each live deployment's
/// history.json trimmed to the last couple of weeks (enough for the 7-day pace behind the dashboard's
/// running count). The page (web/pace.js) works the numbers out the same way the dashboard does.
struct CareMetrics: Sendable {
    let json: String  // { "index": …, "histories": [ … ] }
    let date: String? // latest day the data covers, for the menu
}

enum MetricsFeed {
    static let base = URL(string: "https://metrics.ohc.network/data/")!
    static let dashboard = URL(string: "https://metrics.ohc.network")!

    /// 7 pace days, the day before them, and up to 4 missed crawls bridged in front (pace.js keeps the same).
    static let keepDays = 16
    private static let keep: Set<String> = ["care_encounters", "care_encounters_by_type", "care_patients_registered", "care_facilities", "care_users"]

    private static func data(_ url: URL) async throws -> Data {
        // Revalidates with the server's ETag, so an unchanged file costs a 304.
        var request = URLRequest(url: url, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 20)
        request.setValue("CareLiveWallpaper/1.0", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }

    /// The recent tail of a history.json, with only the series the page uses.
    static func trimmed(_ raw: Data) -> (json: Data, last: String)? {
        guard let h = try? JSONSerialization.jsonObject(with: raw) as? [String: Any],
              let dates = h["dates"] as? [String], let last = dates.last,
              let lastDay = dayFormat.date(from: last) else { return nil }
        let cutoff = dayFormat.string(from: lastDay.addingTimeInterval(-Double(keepDays) * 86_400))
        let start = dates.firstIndex { $0 >= cutoff } ?? dates.count
        func tail(_ v: Any?) -> [Any] { Array(((v as? [Any]) ?? []).dropFirst(start)) }
        var series: [String: Any] = [:]
        for (key, values) in h["series"] as? [String: Any] ?? [:] {
            let name = String(key.prefix { $0 != "{" })
            if keep.contains(name) { series[key] = tail(values) }
        }
        let out: [String: Any] = [
            "id": h["id"] ?? NSNull(), "dates": Array(dates.dropFirst(start)),
            "status": tail(h["status"]), "fetched_at": tail(h["fetched_at"]), "series": series,
        ]
        guard let json = try? JSONSerialization.data(withJSONObject: out) else { return nil }
        return (json, last)
    }

    static func fetch() async throws -> CareMetrics {
        let raw = try await data(base.appendingPathComponent("index.json"))
        guard let index = try JSONSerialization.jsonObject(with: raw) as? [String: Any],
              let instances = index["instances"] as? [[String: Any]], !instances.isEmpty
        else { throw URLError(.cannotParseResponse) }
        // Retired deployments have final totals in the index and no history.
        let ids = instances.filter { ($0["historic"] as? Bool) != true }.compactMap { $0["id"] as? String }
        let histories = await withTaskGroup(of: (Data, String)?.self) { group -> [(Data, String)] in
            for id in ids {
                group.addTask {
                    let url = base.appendingPathComponent(id).appendingPathComponent("history.json")
                    guard let raw = try? await data(url), let t = trimmed(raw) else { return nil }
                    return (t.json, t.last)
                }
            }
            var out: [(Data, String)] = []
            for await h in group { if let h { out.append(h) } }
            return out
        }
        // Re-serialised, so what reaches the page is always plain JSON.
        let indexJSON = String(decoding: try JSONSerialization.data(withJSONObject: index), as: UTF8.self)
        let parts = histories.map { String(decoding: $0.0, as: UTF8.self) }
        return CareMetrics(json: "{\"index\":\(indexJSON),\"histories\":[\(parts.joined(separator: ","))]}",
                           date: histories.map(\.1).max())
    }

    static let dayFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func displayDate(_ day: String) -> String {
        guard let date = dayFormat.date(from: day) else { return day }
        let f = DateFormatter()
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "d MMM yyyy"
        return f.string(from: date)
    }
}

// MARK: - Preferences

/// When the scene animates, like Low Power Mode's choices in System Settings › Battery.
enum AnimationMode: String, CaseIterable {
    case always, powerAdapter, never

    var title: String {
        switch self {
        case .always: "Always"
        case .powerAdapter: "Only on Power Adapter"
        case .never: "Never"
        }
    }
}

final class Prefs {
    private let d = UserDefaults.standard
    init() {
        // Earlier versions had a plain Pause / Resume toggle: Pause becomes Never.
        if d.object(forKey: "paused") != nil {
            if d.bool(forKey: "paused") { d.set(AnimationMode.never.rawValue, forKey: "animation") }
            d.removeObject(forKey: "paused")
        }
        d.register(defaults: [
            "bpm": 46, "ecg": true, "ripple": true, "ambient": true, "cursor": true,
            "theme": "system", "fps": 0, "animation": AnimationMode.always.rawValue, // fps 0 = auto
            "density": 5, "size": 1.0, "metrics": true,
        ])
    }
    var bpm: Int { get { d.integer(forKey: "bpm") } set { d.set(newValue, forKey: "bpm") } }
    var animation: AnimationMode {
        get { d.string(forKey: "animation").flatMap(AnimationMode.init(rawValue:)) ?? .always }
        set { d.set(newValue.rawValue, forKey: "animation") }
    }
    var fps: Int { get { d.integer(forKey: "fps") } set { d.set(newValue, forKey: "fps") } }
    var theme: String { get { d.string(forKey: "theme") ?? "system" } set { d.set(newValue, forKey: "theme") } }
    var density: Int { get { d.integer(forKey: "density") } set { d.set(newValue, forKey: "density") } }
    var size: Double { get { d.double(forKey: "size") } set { d.set(newValue, forKey: "size") } }
    /// Last good data, so the count shows straight away at login, even offline.
    var cachedMetrics: CareMetrics? {
        get { d.string(forKey: "metricsPayload").map { CareMetrics(json: $0, date: d.string(forKey: "metricsDate")) } }
        set {
            d.set(newValue?.json, forKey: "metricsPayload")
            d.set(newValue?.date, forKey: "metricsDate")
            d.removeObject(forKey: "metricsCache") // the old totals-only format
        }
    }
    subscript(flag: String) -> Bool { get { d.bool(forKey: flag) } set { d.set(newValue, forKey: flag) } }

    /// True unless the Mac is running on its battery (or a UPS). Macs without a battery are always on power.
    static var onPowerAdapter: Bool {
        let source = IOPSGetProvidingPowerSourceType(nil)?.takeUnretainedValue() as String?
        return source != "Battery Power" && source != "UPS Power"
    }

    /// Whether the scene holds a still frame right now, given the Animation setting and the power source.
    var paused: Bool {
        switch animation {
        case .always: false
        case .powerAdapter: !Prefs.onPowerAdapter
        case .never: true
        }
    }

    /// Frame rate actually used: Auto drops to 30 fps on battery or in Low Power Mode.
    var effectiveFPS: Int {
        if fps > 0 { return fps }
        return !Prefs.onPowerAdapter || ProcessInfo.processInfo.isLowPowerModeEnabled ? 30 : 60
    }

    var json: String {
        let o: [String: Any] = [
            "bpm": bpm, "fps": effectiveFPS, "theme": theme, "paused": paused, "density": density, "size": size, "metrics": self["metrics"],
            "ecg": self["ecg"], "ripple": self["ripple"], "ambient": self["ambient"], "cursor": self["cursor"],
        ]
        let data = (try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys])) ?? Data("{}".utf8)
        return String(decoding: data, as: UTF8.self)
    }
}

// MARK: - Desktop windows

final class WallpaperWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

struct Host {
    let window: WallpaperWindow
    let webView: WKWebView
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, WKNavigationDelegate {
    let prefs = Prefs()
    let webDir: URL
    var hosts: [CGDirectDisplayID: Host] = [:]
    var statusItem: NSStatusItem!
    var mouseMonitor: Any?
    var mouseScreen: CGDirectDisplayID?
    var asleep = false
    /// The settings the pages were last given, so power notifications only push real changes.
    var pushedJSON: String?
    lazy var metrics: CareMetrics? = prefs.cachedMetrics
    var metricsTask: Task<Void, Never>?
    var snapshotRequest: (delay: Double, path: String)?

    init(webDir: URL) {
        self.webDir = webDir
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = menuBarImage()
        statusItem.button?.toolTip = "Care Live Wallpaper"
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        pushedJSON = prefs.json // what new pages are injected with
        syncScreens()

        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(self, selector: #selector(goDormant), name: NSWorkspace.screensDidSleepNotification, object: nil)
        ws.addObserver(self, selector: #selector(goDormant), name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        ws.addObserver(self, selector: #selector(wakeUp), name: NSWorkspace.screensDidWakeNotification, object: nil)
        ws.addObserver(self, selector: #selector(wakeUp), name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(occlusionChanged(_:)),
                                               name: NSWindow.didChangeOcclusionStateNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(powerChanged),
                                               name: Notification.Name.NSProcessInfoPowerStateDidChange, object: nil)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            let me = Unmanaged<AppDelegate>.fromOpaque(ctx).takeUnretainedValue()
            MainActor.assumeIsolated { me.powerChanged() }
        }, ctx)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
        }
        updateMouseMonitor()
        startMetrics()

        if let snap = snapshotRequest {
            DispatchQueue.main.asyncAfter(deadline: .now() + snap.delay) { [weak self] in
                MainActor.assumeIsolated { self?.saveSnapshot(to: snap.path) }
            }
        }
    }

    /// Writes the main display's current frame to a PNG (e.g. for a matching lock-screen picture), then quits.
    func saveSnapshot(to path: String) {
        let main = NSScreen.main?.displayID
        guard let host = hosts.first(where: { $0.key == main })?.value ?? hosts.values.first else { return }
        host.webView.takeSnapshot(with: nil) { image, error in
            guard let image, let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
                  let png = rep.representation(using: .png, properties: [:]),
                  (try? png.write(to: URL(fileURLWithPath: path))) != nil
            else {
                FileHandle.standardError.write(Data("snapshot failed: \(String(describing: error))\n".utf8))
                exit(1)
            }
            NSApp.terminate(nil)
        }
    }

    // MARK: Screens

    @objc func screensChanged() {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(syncScreens), object: nil)
        perform(#selector(syncScreens), with: nil, afterDelay: 0.4)
    }

    @objc func syncScreens() {
        var seen = Set<CGDirectDisplayID>()
        for screen in NSScreen.screens {
            guard let id = screen.displayID else { continue }
            seen.insert(id)
            if let host = hosts[id] {
                host.window.setFrame(screen.frame, display: true)
            } else {
                hosts[id] = makeHost(for: screen)
            }
        }
        for id in Array(hosts.keys) where !seen.contains(id) {
            hosts[id]?.window.orderOut(nil)
            hosts[id] = nil
        }
    }

    func makeHost(for screen: NSScreen) -> Host {
        let window = WallpaperWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.setFrame(screen.frame, display: false)
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.ignoresMouseEvents = true
        window.isOpaque = true
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.backgroundColor = NSColor(srgbRed: 0.016, green: 0.04, blue: 0.024, alpha: 1)

        let config = WKWebViewConfiguration()
        config.suppressesIncrementalRendering = true
        let webView = WKWebView(frame: NSRect(origin: .zero, size: screen.frame.size), configuration: config)
        webView.autoresizingMask = [.width, .height]
        webView.setValue(false, forKey: "drawsBackground")
        webView.navigationDelegate = self
        window.contentView = webView
        injectConfig(into: webView)
        webView.loadFileURL(webDir.appendingPathComponent("index.html"), allowingReadAccessTo: webDir)
        window.orderFront(nil)
        return Host(window: window, webView: webView)
    }

    /// The page reads `window.__careConfig` before it starts, so reloads keep the user's settings.
    func injectConfig(into webView: WKWebView) {
        let ucc = webView.configuration.userContentController
        ucc.removeAllUserScripts()
        ucc.addUserScript(WKUserScript(source: "window.__careConfig = \(prefs.json); window.__careMetrics = \(metrics?.json ?? "null");",
                                       injectionTime: .atDocumentStart, forMainFrameOnly: true))
    }

    func run(_ js: String, on hosts: some Sequence<Host>) {
        for h in hosts { h.webView.evaluateJavaScript("window.careWallpaper && careWallpaper.\(js)", completionHandler: nil) }
    }

    func push() {
        let json = prefs.json
        pushedJSON = json
        for h in hosts.values { injectConfig(into: h.webView) }
        run("set(\(json))", on: hosts.values)
        updateMouseMonitor()
    }

    // MARK: Metrics

    /// Refreshes the deployment numbers now and then hourly (the dashboard updates once a day).
    func startMetrics() {
        metricsTask?.cancel()
        metricsTask = nil
        guard prefs["metrics"] else { return }
        metricsTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refreshMetrics()
                try? await Task.sleep(for: .seconds(3600))
            }
        }
    }

    func refreshMetrics() async {
        do {
            let fresh = try await MetricsFeed.fetch()
            metrics = fresh
            prefs.cachedMetrics = fresh
            for h in hosts.values { injectConfig(into: h.webView) }
            run("metrics(\(fresh.json))", on: hosts.values)
        } catch {
            FileHandle.standardError.write(Data("metrics refresh failed: \(error.localizedDescription)\n".utf8))
        }
    }

    @objc func openDashboard() { NSWorkspace.shared.open(MetricsFeed.dashboard) }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if let host = hosts.values.first(where: { $0.webView === webView }) { updateVisibility(of: host) }
    }

    // MARK: Power

    /// Stop rendering on a display whose desktop is completely covered (full-screen apps, maximised windows).
    @objc func occlusionChanged(_ note: Notification) {
        guard let window = note.object as? WallpaperWindow,
              let host = hosts.values.first(where: { $0.window === window }) else { return }
        updateVisibility(of: host)
    }

    func updateVisibility(of host: Host) {
        let visible = !asleep && host.window.occlusionState.contains(.visible)
        run("visible(\(visible))", on: [host])
    }

    /// Plugging in, unplugging or Low Power Mode can change the frame rate and, with Animation set to
    /// Only on Power Adapter, whether the scene runs. Battery-level updates change neither, so they cost nothing.
    @objc func powerChanged() {
        if prefs.json != pushedJSON { push() }
    }

    @objc func goDormant() {
        asleep = true
        for h in hosts.values { updateVisibility(of: h) }
        updateMouseMonitor()
    }

    @objc func wakeUp() {
        asleep = false
        for h in hosts.values { updateVisibility(of: h) }
        push()
    }

    // MARK: Cursor glow

    func updateMouseMonitor() {
        let want = prefs["cursor"] && !prefs.paused && !asleep
        if want, mouseMonitor == nil {
            mouseMonitor = NSEvent.addGlobalMonitorForEvents(
                matching: [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.mouseMoved() }
            }
        } else if !want, let monitor = mouseMonitor {
            NSEvent.removeMonitor(monitor)
            mouseMonitor = nil
        }
    }

    func mouseMoved() {
        let p = NSEvent.mouseLocation
        var target: CGDirectDisplayID?
        for (id, h) in hosts where NSMouseInRect(p, h.window.frame, false) {
            target = id
            let f = h.window.frame
            run("mouse(\(p.x - f.minX), \(f.maxY - p.y))", on: [h])
        }
        if let old = mouseScreen, old != target, let h = hosts[old] { run("mouse(-1e4, -1e4)", on: [h]) }
        mouseScreen = target
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let title = NSMenuItem(title: "Care Live Wallpaper", action: nil, keyEquivalent: "")
        title.isEnabled = false
        menu.addItem(title)

        let anim = NSMenu()
        for mode in AnimationMode.allCases {
            anim.addItem(item(mode.title, #selector(setAnimation), mode.rawValue, on: prefs.animation == mode))
        }
        if prefs.animation == .powerAdapter, !Prefs.onPowerAdapter {
            anim.addItem(.separator())
            let note = NSMenuItem(title: "Paused while on battery", action: nil, keyEquivalent: "")
            note.isEnabled = false
            anim.addItem(note)
        }
        menu.addItem(submenu("Animation", anim))
        menu.addItem(.separator())

        let rate = NSMenu()
        for (bpm, name) in [(40, "Sleeping"), (46, "Calm"), (56, "Resting"), (72, "Active")] {
            rate.addItem(item("\(name) · \(bpm) bpm", #selector(setBPM), bpm, on: prefs.bpm == bpm))
        }
        menu.addItem(submenu("Heart Rate", rate))

        let fx = NSMenu()
        for (key, name) in [("ecg", "ECG Trace"), ("ripple", "Heartbeat Ripples"), ("ambient", "Ambient Pixels"), ("cursor", "Cursor Glow"), ("metrics", "Care Metrics")] {
            fx.addItem(item(name, #selector(toggleEffect), key, on: prefs[key]))
        }
        menu.addItem(submenu("Effects", fx))

        let look = NSMenu()
        for (key, name) in [("system", "Match System"), ("dark", "Dark"), ("light", "Light")] {
            look.addItem(item(name, #selector(setTheme), key, on: prefs.theme == key))
        }
        menu.addItem(submenu("Appearance", look))

        let size = NSMenu()
        for (value, name) in [(0.75, "Small"), (1.0, "Medium"), (1.45, "Large")] {
            size.addItem(item(name, #selector(setSize), value, on: abs(prefs.size - value) < 0.01))
        }
        menu.addItem(submenu("Mark Size", size))

        let grid = NSMenu()
        grid.addItem(item("Fine", #selector(setDensity), 5, on: prefs.density == 5))
        grid.addItem(item("Classic", #selector(setDensity), 3, on: prefs.density == 3))
        menu.addItem(submenu("Pixel Grid", grid))

        let fps = NSMenu()
        fps.addItem(item("Auto · 30 fps on Battery", #selector(setFPS), 0, on: prefs.fps == 0))
        fps.addItem(item("60 fps", #selector(setFPS), 60, on: prefs.fps == 60))
        fps.addItem(item("30 fps", #selector(setFPS), 30, on: prefs.fps == 30))
        menu.addItem(submenu("Frame Rate", fps))

        menu.addItem(.separator())
        menu.addItem(item("Open at Login", #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled))
        menu.addItem(item("Replay Intro", #selector(replay)))
        menu.addItem(item("Open Care Metrics Dashboard", #selector(openDashboard)))
        if prefs["metrics"], let day = metrics?.date {
            let note = NSMenuItem(title: "Metrics as of \(MetricsFeed.displayDate(day))", action: nil, keyEquivalent: "")
            note.isEnabled = false
            menu.addItem(note)
        }
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Care Live Wallpaper", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
    }

    func item(_ title: String, _ action: Selector, _ value: Any? = nil, on: Bool = false) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: "")
        i.target = self
        i.representedObject = value
        i.state = on ? .on : .off
        return i
    }

    func submenu(_ title: String, _ menu: NSMenu) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        i.submenu = menu
        return i
    }

    @objc func setAnimation(_ sender: NSMenuItem) {
        prefs.animation = (sender.representedObject as? String).flatMap(AnimationMode.init(rawValue:)) ?? .always
        push()
    }
    @objc func setBPM(_ sender: NSMenuItem) { prefs.bpm = sender.representedObject as? Int ?? 46; push() }
    @objc func setSize(_ sender: NSMenuItem) { prefs.size = sender.representedObject as? Double ?? 1; push() }
    @objc func setFPS(_ sender: NSMenuItem) { prefs.fps = sender.representedObject as? Int ?? 0; push() }
    @objc func setDensity(_ sender: NSMenuItem) { prefs.density = sender.representedObject as? Int ?? 5; push() }
    @objc func setTheme(_ sender: NSMenuItem) { prefs.theme = sender.representedObject as? String ?? "system"; push() }
    @objc func toggleEffect(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        prefs[key].toggle()
        push()
        if key == "metrics" { startMetrics() }
    }

    @objc func replay() {
        for h in hosts.values { injectConfig(into: h.webView); h.webView.reload() }
    }

    @objc func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn’t change Open at Login"
            alert.informativeText = "\(error.localizedDescription)\n\nMove Care Live Wallpaper to your Applications folder and try again, or add it in System Settings › General › Login Items."
            NSApp.activate()
            alert.runModal()
        }
    }
}

// MARK: - Entry point

let args = CommandLine.arguments
if let i = args.firstIndex(of: "--render-icon"), args.count > i + 2, let px = Int(args[i + 2]) {
    exit(renderIcon(to: args[i + 1], pixels: px) ? 0 : 1)
}

// `--web <dir>` serves the scene from a working copy (handy while tweaking index.html).
var webDir = Bundle.main.resourceURL!.appendingPathComponent("web")
if let i = args.firstIndex(of: "--web"), args.count > i + 1 {
    webDir = URL(fileURLWithPath: args[i + 1], isDirectory: true)
}

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate(webDir: webDir) }
// `--snapshot <seconds> <out.png>` saves a frame of the main display after a delay, then quits.
if let i = args.firstIndex(of: "--snapshot"), args.count > i + 2, let delay = Double(args[i + 1]) {
    let path = args[i + 2]
    MainActor.assumeIsolated { delegate.snapshotRequest = (delay, path) }
}
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
