import AppKit
import Darwin
import WebKit

/// Developer switch: `GIZMATE_PERF=/path/out.json` walks the real app through what a person does
/// (launch, the ring, each edge and its tabs, ring presses, the main window's pages, then nothing),
/// writes how long each took and quits. `Scripts/perf/` runs it on two builds in turn and compares.
///
/// - "frame": from the call to the end of the main run loop turn that commits its first frame.
/// - "seen": from the press to the first picture WebKit presents of the page in its panel; a tab switch fades it in from there.
/// - "settled": every change the action caused is drawn: the main thread has been free for two 60 Hz frames running.
/// - "paint": from the press to the page's own First Contentful Paint, both on the wall clock.
/// - "hitch": how long the main thread kept a 4 ms probe waiting past one 60 Hz frame, summed over the phase.
@MainActor
enum PerfRun {
    static let output = ProcessInfo.processInfo.environment["GIZMATE_PERF"]
    private static var samples: [String: [Double]] = [:]
    private static let probe = MainThreadProbe()
    /// Web views no gizmo owns (the one made ahead): their processes count too.
    static var spares: () -> [WKWebView] = { [] }

    /// First line of `applicationDidFinishLaunching`.
    static func begin() {
        guard output != nil else { return }
        add("launch.toDelegate", (Date().timeIntervalSince1970 - processStart) * 1000)
        probe.start()
    }

    /// Last line of `applicationDidFinishLaunching`.
    static func run(_ app: GizmateApp) {
        guard output != nil else { return }
        add("launch.delegateDone", (Date().timeIntervalSince1970 - processStart) * 1000)
        Task { @MainActor in
            await frame()
            add("launch.ready", (Date().timeIntervalSince1970 - processStart) * 1000)
            await launched()
            add("hitch.launch", probe.take())
            // GIZMATE_PERF_ONLY=ring,window: those phases alone, for a profiler.
            let only = ProcessInfo.processInfo.environment["GIZMATE_PERF_ONLY"]?.split(separator: ",").map(String.init)
            func on(_ phase: String) -> Bool { only?.contains(phase) ?? true }
            if on("ring") { await ring(app) }
            if on("edges") { await edges(app) }
            if on("press") { await presses() }
            if on("window") { await window(app) }
            if on("idle") { await idle() }
            finish()
        }
    }

    private static func launched() async {
        let web = WebGizmos.shared
        // The last moment a page was still coming: none has been for 400 ms.
        var busy = sinceStart, count = 0
        while sinceStart - busy < 0.4, sinceStart < 60 {
            let pages = web.allInstances
            if pages.isEmpty || pages.count != count || pages.contains(where: { $0.webView.isLoading || $0.webView.url == nil }) { busy = sinceStart }
            count = pages.count
            await pause(5)
        }
        add("launch.toolsLoaded", busy * 1000)
        add("launch.pages", Double(web.allInstances.count))
        await pause(max(0, 12_000 - sinceStart * 1000))
        cost("afterLaunch")
    }

    private static func ring(_ app: GizmateApp) async {
        let screen = NSScreen.screens[0].frame
        for round in 0..<12 {
            let start = CACurrentMediaTime()
            app.toggleQuickMenuRing(at: NSPoint(x: screen.midX, y: screen.midY))
            await frame()
            add(round == 0 ? "ring.first.frame" : "ring.open.frame", took(start))
            await pause(350)
            app.toggleQuickMenuRing(at: nil)
            await pause(350)
        }
        add("hitch.ring", probe.take())
    }

    private static func edges(_ app: GizmateApp) async {
        for dock in app.dockControllers {
            let ids = WebGizmos.shared.dockItems(on: dock.edge).map(\.id)
            guard let first = ids.first else { continue }
            // The pointer reaches the bezel, the buttons come, one is pressed; then the pointer (elsewhere) lets it go.
            let screen = NSScreen.screens[0].frame
            let bezel = NSPoint(x: dock.edge == .left ? screen.minX : screen.maxX - 1, y: screen.midY)
            for round in 0..<6 where dock.edge != .top {
                let hovered = CACurrentMediaTime()
                dock.pointerMoved(to: bezel)
                await frame()
                add(round == 0 ? "edge.first.hover" : "edge.hover.frame", took(hovered))
                await pause(450)
                let pressed = CACurrentMediaTime()
                _ = dock.reveal(itemID: first)
                let page = seen(first, pressed)
                await frame()
                add("edge.fromHover.frame", took(pressed))
                await pause(450)
                add("edge.fromHover.seen", page())
                _ = dock.dismiss(itemID: first)
                await pause(250)
            }
            for round in 0..<6 {
                let start = CACurrentMediaTime()
                _ = dock.reveal(itemID: first)
                let page = seen(first, start)
                await frame()
                add("edge.open.frame", took(start))
                await pause(450)
                add("edge.open.seen", page())
                if round < 5 { _ = dock.dismiss(itemID: first); await pause(150) }
            }
            for id in ids.dropFirst() + ids {
                let start = CACurrentMediaTime()
                _ = dock.reveal(itemID: id)
                let page = seen(id, start)
                await frame()
                add("edge.switch.frame", took(start))
                await pause(300)
                add("edge.switch.seen", page())
            }
            for id in ids { _ = dock.dismiss(itemID: id) }
            await pause(200)
        }
        add("hitch.edges", probe.take())
    }

    private static func presses() async {
        await presses(rounds: 10, rest: 500, key: "press")
        // One straight after another: nothing made ahead has had time to be made again.
        await presses(rounds: 8, rest: 60, key: "press.rapid")
        add("hitch.press", probe.take())
    }

    private static func presses(rounds: Int, rest: Double, key: String) async {
        let web = WebGizmos.shared
        for round in 0..<rounds {
            for id in ["explain", "reply"] {
                guard let gizmo = web.gizmos[id] else { continue }
                let before = Set(web.allInstances.map(ObjectIdentifier.init))
                let pressed = Date().timeIntervalSince1970 * 1000, start = CACurrentMediaTime()
                web.press(gizmo, armedText: "Lunch with Sam on Friday at 12:30 costs $42.")
                await frame()
                add("\(key).frame", took(start))
                var instance: WebGizmoInstance?
                while instance == nil, ms(start) < 3000 {
                    instance = web.allInstances.first { !before.contains(ObjectIdentifier($0)) }
                    if instance == nil { await pause(1) }
                }
                guard let instance else { add("\(key).missed", 1); continue }
                var painted = 0.0
                while painted == 0, ms(start) < 5000 {
                    let js = "const p = performance.getEntriesByName('first-contentful-paint')[0]; return location.pathname !== '/' && p ? performance.timeOrigin + p.startTime : 0"
                    painted = (try? await instance.webView.callAsyncJavaScript(js, contentWorld: .page) as? Double) ?? 0
                    if painted == 0 { await pause(4) }
                }
                if painted > 0, let at = try? await instance.webView.callAsyncJavaScript(
                    "const n = performance.getEntriesByType('navigation')[0]; return ['fetchStart', 'responseEnd', 'domInteractive', 'loadEventEnd'].map((k) => performance.timeOrigin + n[k])",
                    contentWorld: .page) as? [Double], at.count == 4 {
                    for (name, time) in zip(["fetch", "response", "interactive", "loaded"], at) { add("\(key).\(name)", time - pressed) }
                }
                if painted > 0 { add(round == 0 && id == "explain" ? "\(key).first.paint" : "\(key).paint", painted - pressed) } else { add("\(key).missed", 1) }
                await pause(rest)
                instance.close()
                await pause(rest)
            }
        }
    }

    private static func window(_ app: GizmateApp) async {
        for round in 0..<4 {
            let start = CACurrentMediaTime()
            app.presentMainWindow(section: .home)
            await frame()
            add(round == 0 ? "window.first.frame" : "window.open.frame", took(start))
            add("window.open.settled", await settled(start))
            await pause(700)
            // GIZMATE_PERF_PAGES=general,style: only between those, for a profiler.
            let pages = ProcessInfo.processInfo.environment["GIZMATE_PERF_PAGES"].map { Array(repeating: $0.split(separator: ",").map(String.init), count: 12).flatMap { $0 } }
            for section in pages?.compactMap(MainWindowSection.init(rawValue:)) ?? MainWindowSection.allCases.filter({ $0 != .home }) {
                // As a press on the sidebar does.
                let start = CACurrentMediaTime()
                app.mainWindowController?.bridge.section = section
                await frame()
                add("window.page.frame", took(start))
                add("window.page.settled", await settled(start))
                add("window.page.\(section.rawValue)", took(start))
                await pause(350)
            }
            app.mainWindowController?.window?.close()
            await pause(400)
        }
        add("hitch.window", probe.take())
    }

    private static func idle() async {
        await pause(8000)
        probe.stop()
        let before = usage()
        await pause(30_000)
        let after = usage()
        add("idle.cpuPercent", (after.app.cpu - before.app.cpu) / 30 * 100)
        add("idle.wakeupsPerSecond", (after.app.wakeups - before.app.wakeups) / 30)
        // The processes there at both ends; one that came or went is counted, not mixed in.
        let both = after.each.keys.filter { before.each[$0] != nil }
        add("idle.pagesCpuPercent", both.reduce(0) { $0 + after.each[$1]!.cpu - before.each[$1]!.cpu } / 30 * 100)
        add("idle.pagesWakeupsPerSecond", both.reduce(0) { $0 + after.each[$1]!.wakeups - before.each[$1]!.wakeups } / 30)
        add("idle.pageProcessesChanged", Double(Set(after.each.keys).symmetricDifference(before.each.keys).count))
        cost("end")
    }

    private static func finish() {
        guard let output else { return }
        let data = try? JSONSerialization.data(withJSONObject: samples, options: [.prettyPrinted, .sortedKeys])
        try? data?.write(to: URL(fileURLWithPath: output))
        exit(0)
    }

    // MARK: - Clocks and counters

    private static func add(_ key: String, _ value: Double) { samples[key, default: []].append((value * 100).rounded() / 100) }
    /// When `id`'s page is first presented where it now is; asked for later, once it has been.
    private static func seen(_ id: String, _ start: CFTimeInterval) -> () -> Double {
        var at = 0.0
        let hook = NSSelectorFromString("_doAfterNextPresentationUpdate:")
        guard let page = WebGizmos.shared.mainPage(String(id.dropFirst("web.".count)))?.webView, page.responds(to: hook) else { return { -1 } }
        let done: @convention(block) () -> Void = { at = CACurrentMediaTime() }
        page.perform(hook, with: done)
        return { at > 0 ? (at - start) * 1000 : -1 }
    }

    private static func settled(_ start: CFTimeInterval) async -> Double {
        var free = 0, last = CACurrentMediaTime(), end = last
        while free < 2, ms(start) < 2000 {
            try? await Task.sleep(nanoseconds: 16_000_000)
            await frame()
            let now = CACurrentMediaTime()
            // A turn that took longer than its sleep and a little more was busy drawing.
            if now - last > 0.024 { free = 0; end = now } else { free += 1 }
            last = now
        }
        return (end - start) * 1000
    }

    private static var committed: CFTimeInterval = 0
    /// From `start` to the commit `frame()` waited for.
    private static func took(_ start: CFTimeInterval) -> Double { (committed - start) * 1000 }
    private static func ms(_ start: CFTimeInterval) -> Double { (CACurrentMediaTime() - start) * 1000 }
    private static func pause(_ milliseconds: Double) async { try? await Task.sleep(nanoseconds: UInt64(max(0, milliseconds) * 1_000_000)) }
    private static var sinceStart: Double { Date().timeIntervalSince1970 - processStart }

    /// The end of this run loop turn, after Core Animation's commit (its observer runs at order 2,000,000).
    private static func frame() async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, false, CFIndex.max) { _, _ in
                MainActor.assumeIsolated { committed = CACurrentMediaTime() }
                done.resume()
            }
            CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
            CFRunLoopWakeUp(CFRunLoopGetMain())
        }
    }

    private static var processStart: Double {
        var info = kinfo_proc(), size = MemoryLayout<kinfo_proc>.stride
        var mib = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        sysctl(&mib, 4, &info, &size, nil, 0)
        let start = info.kp_proc.p_starttime
        return Double(start.tv_sec) + Double(start.tv_usec) / 1_000_000
    }

    private struct Usage { var cpu = 0.0, wakeups = 0.0, footprint = 0.0 }

    /// Gizmate itself, and the WebContent processes of every page it has open.
    private static func usage() -> (app: Usage, pages: Usage, each: [pid_t: Usage], count: Int) {
        let selector = NSSelectorFromString("_webProcessIdentifier")
        var pids = Set<pid_t>()
        for view in WebGizmos.shared.allInstances.map({ $0.webView as WKWebView }) + spares() where view.responds(to: selector) {
            if let pid = (view.value(forKey: "_webProcessIdentifier") as? NSNumber)?.int32Value, pid > 0 { pids.insert(pid) }
        }
        var pages = Usage(), each: [pid_t: Usage] = [:]
        for pid in pids {
            let one = read(pid)
            each[pid] = one
            pages.cpu += one.cpu; pages.wakeups += one.wakeups; pages.footprint += one.footprint
        }
        return (read(getpid()), pages, each, pids.count)
    }

    private static func read(_ pid: pid_t) -> Usage {
        var info = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        }
        guard result == 0 else { return Usage() }
        var base = mach_timebase_info_data_t()
        mach_timebase_info(&base)
        let seconds = Double(info.ri_user_time + info.ri_system_time) * Double(base.numer) / Double(base.denom) / 1_000_000_000
        return Usage(cpu: seconds, wakeups: Double(info.ri_interrupt_wkups + info.ri_pkg_idle_wkups), footprint: Double(info.ri_phys_footprint) / 1_048_576)
    }

    private static func cost(_ when: String) {
        let now = usage()
        add("memory.\(when).appMB", now.app.footprint)
        add("memory.\(when).pagesMB", now.pages.footprint)
        add("memory.\(when).pageProcesses", Double(now.count))
        add("cpu.\(when).appSeconds", now.app.cpu)
        add("cpu.\(when).pagesSeconds", now.pages.cpu)
    }
}

/// Asks the main thread for an answer every 4 ms from a thread of its own: what it waits past one frame is a hitch.
private final class MainThreadProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var late = 0.0
    private var running = true

    func start() {
        let thread = Thread { [self] in
            while lock.withLock({ running }) {
                let asked = CACurrentMediaTime(), answer = DispatchSemaphore(value: 0)
                DispatchQueue.main.async { answer.signal() }
                answer.wait()
                let waited = (CACurrentMediaTime() - asked) * 1000
                lock.withLock { late += max(0, waited - 1000.0 / 60) }
                usleep(4000)
            }
        }
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    func stop() { lock.withLock { running = false } }
    func take() -> Double { lock.withLock { defer { late = 0 }; return late } }
}
