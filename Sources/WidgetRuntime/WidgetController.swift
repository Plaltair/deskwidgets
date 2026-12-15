import AppKit
import Foundation
import IOKit.ps
import WidgetCore

/// Runtime options shared by all widgets.
public struct RuntimeSettings: Equatable, Sendable {
    /// Allow `source.script` paths outside the widget's folder. Off by default for safety.
    public var allowScriptsOutsideWidgetFolder: Bool
    /// On battery power, run a script only every Nth tick. `1` disables the reduction.
    public var batteryIntervalMultiplier: Int
    public var maxOutputBytes: Int
    /// No script runs more often than this.
    public var refreshFloor: TimeInterval
    /// At most this many scripts read data at the same moment (`0` = no limit).
    public var maxConcurrentScripts: Int
    /// Starts each widget's timer at a random point of its interval, so the widgets do not all run together.
    public var stagger: Bool
    /// Events run a script at most this often; those in between count as one.
    public var eventSpacing: TimeInterval

    public init(allowScriptsOutsideWidgetFolder: Bool = false, batteryIntervalMultiplier: Int = 1,
                maxOutputBytes: Int = 1_048_576, refreshFloor: TimeInterval = SourceSpec.minimumInterval,
                maxConcurrentScripts: Int = 0, stagger: Bool = false, eventSpacing: TimeInterval = 1) {
        self.eventSpacing = max(0, eventSpacing)
        self.maxConcurrentScripts = max(0, maxConcurrentScripts)
        self.stagger = stagger
        self.allowScriptsOutsideWidgetFolder = allowScriptsOutsideWidgetFolder
        self.batteryIntervalMultiplier = max(1, batteryIntervalMultiplier)
        self.maxOutputBytes = maxOutputBytes
        self.refreshFloor = refreshFloor
    }

    /// Settings derived from the user's `config.yaml`.
    public init(_ config: GlobalConfig) {
        self.init(allowScriptsOutsideWidgetFolder: config.allowScriptsOutsideWidgetFolder,
                  batteryIntervalMultiplier: config.batteryIntervalMultiplier,
                  refreshFloor: config.refreshFloor,
                  maxConcurrentScripts: config.maxConcurrentScripts, stagger: true,
                  eventSpacing: max(1, config.refreshFloor))
    }
}

/// Runs one widget's script on a timer and publishes the result to its ``WidgetStateStore``.
///
/// - A tick is skipped when the previous run is still going, so runs never overlap.
/// - Nothing runs while stopped, while the Mac or its display is asleep, or (optionally) on most
///   ticks when on battery. There is no polling loop: only a coalescing timer.
@MainActor
public final class WidgetController {
    public let definition: WidgetDefinition
    public let store: WidgetStateStore
    /// Called when a new error message appears (repeats of the same message are not reported).
    public var onError: ((String) -> Void)?

    private let widgetFile: URL
    private let configDirectory: URL
    private let settings: RuntimeSettings
    private var timer: DispatchSourceTimer?
    private var runTask: Task<Void, Never>?
    private var actionTask: Task<Void, Never>?
    private var events: EventWatcher?
    private var eventTask: Task<Void, Never>?
    private var lastEventRun = Date.distantPast
    private var isRunning = false
    private var refreshQueued = false
    private var tickCount = 0
    private var asleep = false
    private var lastReportedError: String?
    /// What the data script has cost so far.
    public private(set) var stats = WidgetStats()
    /// When the timer started, for working out the share of time the script runs.
    public private(set) var startedAt: Date?
    private var observers: [NSObjectProtocol] = []

    public init(definition: WidgetDefinition, widgetFile: URL, configDirectory: URL,
                settings: RuntimeSettings = RuntimeSettings(), store: WidgetStateStore? = nil) {
        self.definition = definition
        self.widgetFile = widgetFile
        self.configDirectory = configDirectory
        self.settings = settings
        self.store = store ?? WidgetStateStore()
        self.store.trackSeries(definition.layout.sparklineSeries)
    }

    public private(set) var isStarted = false

    /// Starts refreshing. Widgets without a `source` need no controller activity.
    public func start() {
        subscribeToMacVariables()
        guard !isStarted, let source = definition.source else { return }
        isStarted = true
        observeSleep()
        startedAt = Date()
        refresh()
        if source.interval != SourceSpec.never { startTimer(every: max(source.interval, settings.refreshFloor)) }
        if !source.on.isEmpty {
            events = EventWatcher(events: source.on, folder: widgetFile.deletingLastPathComponent()) { [weak self] in
                self?.eventOccurred()
            }
        }
    }

    /// The time variables the layout reads are kept fresh by the shared clock while the widget runs.
    private func subscribeToMacVariables() {
        let variables = definition.layout.macVariables
        if !variables.isEmpty {
            MacClock.shared.subscribe(store, to: variables)
            MacSystem.shared.subscribe(store, to: variables)
        }
    }

    private func startTimer(every interval: TimeInterval) {
        let timer = DispatchSource.makeTimerSource(queue: .main)
        let leeway = DispatchTimeInterval.milliseconds(Int(max(50, interval * 100)))
        // The first read is at once; the ones after it keep a different rhythm for each widget.
        let phase = settings.stagger ? Double.random(in: 0..<min(interval, 5)) : 0
        timer.schedule(deadline: .now() + interval + phase, repeating: interval, leeway: leeway)
        timer.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.resume()
        self.timer = timer
    }

    /// Stops the timer and cancels a run in progress (its processes are killed).
    public func stop() {
        MacClock.shared.unsubscribe(store)
        MacSystem.shared.unsubscribe(store)
        isStarted = false
        timer?.cancel()
        timer = nil
        runTask?.cancel()
        runTask = nil
        refreshQueued = false
        actionTask?.cancel()
        actionTask = nil
        events = nil
        eventTask?.cancel()
        eventTask = nil
        isRunning = false
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        observers = []
    }

    /// Runs the script now, unless a run is already in progress.
    ///
    /// - Parameter queueIfBusy: When a run is in progress, run once more as soon as it ends. Used after a
    ///   click, because the run in progress may have read the data *before* the click changed it.
    public func refresh(queueIfBusy: Bool = false) {
        guard definition.source != nil else { return }
        guard !isRunning else {
            if queueIfBusy { refreshQueued = true }
            return
        }
        isRunning = true
        runTask = Task { [weak self] in
            await self?.execute()
            guard let self, !Task.isCancelled else { return }
            if self.refreshQueued {
                self.refreshQueued = false
                self.refresh()
            }
        }
    }

    // MARK: Button actions

    /// Carries out a button's action. Failures are reported like script errors (menu bar *Errors* list).
    ///
    /// Templates in `open_url` must already be filled in. Anything that is not allowed (a URL scheme
    /// outside ``ActionPolicy``, a script outside the widget's folder) is refused and reported.
    public func perform(_ action: ButtonAction) {
        perform(ButtonInvocation(action: action))
    }

    /// Carries out a click: shows its optimistic data changes at once, then does the action.
    public func perform(_ invocation: ButtonInvocation) {
        let action = invocation.action
        // A click while the button's script is still running is ignored entirely, so a toggle such as
        // `{{ !playing }}` is not applied twice.
        if case .runScript = action, actionTask != nil { return }
        store.applyOptimistic(invocation.optimistic)
        switch action {
        case .openURL(let text):
            guard let url = ActionPolicy.url(text) else {
                report("button: refused to open '\(text)' (allowed schemes: \(ActionPolicy.allowedURLSchemes.sorted().joined(separator: ", ")))")
                return
            }
            NSWorkspace.shared.open(url)
        case .openApp(let name):
            guard let url = ApplicationLocator.find(name) else {
                report("button: app '\(name)' not found")
                return
            }
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        case .openPath(let path):
            let expanded = ActionPolicy.expandHome(path)
            guard FileManager.default.fileExists(atPath: expanded) else {
                report("button: '\(path)' does not exist")
                return
            }
            NSWorkspace.shared.open(URL(fileURLWithPath: expanded))
        case .runScript(let path, let args, let timeout):
            runActionScript(path: path, args: args, timeout: timeout)
        case .refresh:
            refresh(queueIfBusy: true)
        }
    }

    /// One button script at a time: a second click while it runs is ignored.
    private func runActionScript(path: String, args: [String], timeout: TimeInterval) {
        guard actionTask == nil else { return }
        guard let script = ScriptPath.resolve(path, widgetFile: widgetFile,
                                              allowOutside: settings.allowScriptsOutsideWidgetFolder) else {
            report("button: script '\(path)' is outside the widget's folder; scripts must live next to the widget file")
            store.revertOptimistic()
            return
        }
        let request = ScriptRequest(
            executable: script, arguments: args,
            workingDirectory: widgetFile.deletingLastPathComponent(),
            environment: ScriptEnvironment.make(widgetName: definition.name, configDirectory: configDirectory),
            timeout: timeout, maxOutputBytes: settings.maxOutputBytes)
        actionTask = Task { [weak self] in
            do {
                _ = try await ScriptRunner.run(request)
                await MainActor.run { self?.refresh(queueIfBusy: true) }
            } catch ScriptError.cancelled {
            } catch is CancellationError {
            } catch {
                await MainActor.run {
                    self?.store.revertOptimistic()
                    self?.report("button: \(error.localizedDescription)")
                }
            }
            await MainActor.run { self?.actionTask = nil }
        }
    }

    /// Something in `source.on` happened. A button script reads the data when it ends, so it needs nothing.
    private func eventOccurred() {
        guard !asleep, actionTask == nil, eventTask == nil else { return }
        let wait = settings.eventSpacing - Date().timeIntervalSince(lastEventRun)
        guard wait > 0 else { return runForEvent() }
        eventTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard let self, !Task.isCancelled else { return }
            self.eventTask = nil
            self.runForEvent()
        }
    }

    private func runForEvent() {
        lastEventRun = Date()
        stats.eventRuns += 1
        // A run in progress may have read the data before it changed.
        refresh(queueIfBusy: true)
    }

    private func tick() {
        // While a button script runs, a read could still see the old state and undo what the click showed.
        guard !asleep, actionTask == nil else { return }
        tickCount += 1
        if isRunning { stats.skipped += 1 }
        if settings.batteryIntervalMultiplier > 1, PowerSource.isOnBattery,
           tickCount % settings.batteryIntervalMultiplier != 0 { return }
        refresh()
    }

    private func execute() async {
        defer { isRunning = false }
        guard let source = definition.source else { return }
        let epoch = store.optimisticEpoch
        guard let script = ScriptPath.resolve(source.script, widgetFile: widgetFile,
                                              allowOutside: settings.allowScriptsOutsideWidgetFolder) else {
            report("script '\(source.script)' is outside the widget's folder; scripts must live next to the widget file")
            return
        }
        let request = ScriptRequest(
            executable: script,
            workingDirectory: widgetFile.deletingLastPathComponent(),
            environment: ScriptEnvironment.make(widgetName: definition.name, configDirectory: configDirectory),
            timeout: source.timeout,
            maxOutputBytes: settings.maxOutputBytes
        )
        // Waits for a place when many scripts are already running.
        let queued = Date()
        do { try await ScriptGate.shared.acquire(limit: settings.maxConcurrentScripts) } catch { return }
        let started = Date()
        let wait = started.timeIntervalSince(queued)
        let outcome: Result<TemplateValue, Error>
        do {
            let result = try await ScriptRunner.run(request)
            outcome = Result { try OutputParser.parse(result.stdout, format: source.format) }
        } catch {
            outcome = .failure(error)
        }
        await ScriptGate.shared.release()
        switch outcome {
        case .success(let value):
            stats.record(runTime: Date().timeIntervalSince(started), wait: wait, failed: false)
            // A click changed the data while this run was reading it: the result is out of date.
            // The refresh queued by the click follows.
            guard store.optimisticEpoch == epoch else { return }
            lastReportedError = nil
            store.update(value)
        case .failure(ScriptError.cancelled), .failure(is CancellationError):
            return
        case .failure(let error):
            stats.record(runTime: Date().timeIntervalSince(started), wait: wait, failed: true)
            report(error.localizedDescription)
        }
    }

    fileprivate func report(_ message: String) {
        store.fail(message)
        if message != lastReportedError {
            lastReportedError = message
            onError?(message)
        }
    }

    private func observeSleep() {
        let center = NSWorkspace.shared.notificationCenter
        func watch(_ name: Notification.Name, _ body: @escaping @MainActor (WidgetController) -> Void) {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { if let self { body(self) } }
            })
        }
        watch(NSWorkspace.willSleepNotification) { $0.asleep = true }
        watch(NSWorkspace.screensDidSleepNotification) { $0.asleep = true }
        watch(NSWorkspace.didWakeNotification) { $0.asleep = false; $0.refresh() }
        watch(NSWorkspace.screensDidWakeNotification) { $0.asleep = false; $0.refresh() }
    }
}

enum PowerSource {
    static var isOnBattery: Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(info)?.takeRetainedValue() as String? else { return false }
        return type == kIOPSBatteryPowerValue
    }
}

/// Finds an app by name or bundle identifier.
enum ApplicationLocator {
    @MainActor static func find(_ name: String) -> URL? {
        if ActionPolicy.isBundleIdentifier(name) {
            return NSWorkspace.shared.urlForApplication(withBundleIdentifier: name)
        }
        return ActionPolicy.applicationCandidates(name)
            .first { FileManager.default.fileExists(atPath: $0) }
            .map { URL(fileURLWithPath: $0) }
    }
}
