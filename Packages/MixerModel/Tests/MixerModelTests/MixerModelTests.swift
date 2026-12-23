import AudioCore
import Foundation
import os
import Testing
@testable import MixerModel

@Test func groupsActiveHelpersAndFiltersBackgroundServices() {
    let apps = [
        OpenApplication(pid: 20, bundleID: "app.test.Browser", name: "Browser"),
        OpenApplication(pid: 30, bundleID: "app.test.Player", name: "Player"),
        OpenApplication(pid: 40, bundleID: "app.test.Quiet", name: "Quiet")
    ]
    let processes = [
        AudioProcess(id: 4, pid: 21, bundleID: "unrelated.id", outputDevices: [3]),
        AudioProcess(id: 3, pid: 30, bundleID: "app.test.Player", outputDevices: [3]),
        AudioProcess(id: 2, pid: 22, bundleID: "app.test.Browser.helper", outputDevices: [3]),
        AudioProcess(id: 5, pid: 23, bundleID: "background.unrelated", outputDevices: [3])
    ]
    let sources = activeSources(
        processes: processes,
        applications: apps,
        responsiblePID: { _ in nil },
        processPath: { _ in nil },
        parentPID: { $0 == 21 ? 20 : nil }
    )
    #expect(sources.map(\.name) == ["Browser", "Player"])
    #expect(sources.first?.processes.map(\.id) == [2, 4])
}

@Test func excludesIdleAppsRegardlessOfDocumentTypesOrBrowserBundleID() {
    let apps = [
        OpenApplication(pid: 10, bundleID: "com.kadmos.macos", name: "Kadmos",
                        bundleURL: URL(fileURLWithPath: "/Applications/Kadmos.app")),
        OpenApplication(pid: 20, bundleID: "com.apple.Safari", name: "Safari",
                        bundleURL: URL(fileURLWithPath: "/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app")),
        OpenApplication(pid: 30, bundleID: "com.spotify.client", name: "Spotify",
                        bundleURL: URL(fileURLWithPath: "/Applications/Spotify.app"))
    ]
    let sources = activeSources(
        processes: [],
        applications: apps,
        responsiblePID: { _ in nil },
        processPath: { _ in nil },
        parentPID: { _ in nil }
    )
    #expect(sources.isEmpty)
}

@Test func rejectsXPCHelpersAppExtensionsNestedHelpersAndSystemAccessoryAgents() {
    let rejectedSnapshots = [
        RunningApplicationSnapshot(
            pid: 101,
            bundleID: "com.apple.WebKit.GPU",
            localizedName: "Safari Graphics and Media",
            bundleURL: URL(fileURLWithPath: "/System/Volumes/Preboot/Cryptexes/OS/System/Library/Frameworks/WebKit.framework/Versions/A/XPCServices/com.apple.WebKit.GPU.xpc"),
            activationKind: .accessory
        ),
        RunningApplicationSnapshot(
            pid: 102,
            bundleID: "com.apple.WebKit.WebThumbnailExtension",
            localizedName: "WebThumbnailExtension",
            bundleURL: URL(fileURLWithPath: "/System/Library/Frameworks/QuickLookUI.framework/PlugIns/WebThumbnailExtension.appex"),
            activationKind: .accessory
        ),
        RunningApplicationSnapshot(
            pid: 103,
            bundleID: "com.google.GeminiMacOS.Launcher",
            localizedName: "GeminiAppLauncher",
            bundleURL: URL(fileURLWithPath: "/Applications/Gemini.app/Contents/Helpers/GeminiAppLauncher.app"),
            activationKind: .regular
        ),
        RunningApplicationSnapshot(
            pid: 104,
            bundleID: "com.google.antigravity.helper",
            localizedName: "Antigravity Helper",
            bundleURL: URL(fileURLWithPath: "/Applications/Antigravity.app/Contents/Frameworks/Antigravity Helper.app"),
            activationKind: .accessory
        ),
        RunningApplicationSnapshot(
            pid: 105,
            bundleID: "com.apple.controlcenter",
            localizedName: "Control Center",
            bundleURL: URL(fileURLWithPath: "/System/Library/CoreServices/ControlCenter.app"),
            activationKind: .accessory
        ),
        RunningApplicationSnapshot(
            pid: 106,
            bundleID: "com.apple.mediaremoteuiservice",
            localizedName: "\u{200E}",
            bundleURL: URL(fileURLWithPath: "/System/Library/CoreServices/MediaRemoteUIService.app"),
            activationKind: .regular
        ),
        RunningApplicationSnapshot(
            pid: 107,
            bundleID: "com.thirdparty.Agent",
            localizedName: "Delegated Helper",
            bundleURL: URL(fileURLWithPath: "/Applications/DelegatedHelper.app"),
            activationKind: .accessory
        )
    ]

    for snapshot in rejectedSnapshots {
        let host = hostApplication(from: snapshot, currentPID: 999) { pid in
            pid == 107 ? 500 : pid
        }
        #expect(host == nil, "Expected \(snapshot.localizedName ?? snapshot.bundleID ?? "unknown") to be rejected")
    }

    let safari = hostApplication(
        from: RunningApplicationSnapshot(
            pid: 201,
            bundleID: "com.apple.Safari",
            localizedName: "Safari",
            bundleURL: URL(fileURLWithPath: "/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app"),
            activationKind: .regular
        ),
        currentPID: 999,
        responsiblePID: { $0 }
    )
    #expect(safari?.id == "com.apple.Safari")

    let darkNoise = hostApplication(
        from: RunningApplicationSnapshot(
            pid: 202,
            bundleID: "com.darknoise.macos",
            localizedName: "Dark Noise",
            bundleURL: URL(fileURLWithPath: "/Applications/DarkNoise.app"),
            activationKind: .accessory
        ),
        currentPID: 999,
        responsiblePID: { $0 }
    )
    #expect(darkNoise?.id == "com.darknoise.macos")
}

@Test func attributesSharedWebKitGPUProcessesToExactResponsibleHostApps() {
    let applications = [
        OpenApplication(pid: 100, bundleID: "com.google.GeminiMacOS", name: "Gemini",
                        bundleURL: URL(fileURLWithPath: "/Applications/Gemini.app")),
        OpenApplication(pid: 200, bundleID: "com.apple.Safari", name: "Safari",
                        bundleURL: URL(fileURLWithPath: "/Applications/Safari.app"))
    ]
    let processes = [
        AudioProcess(id: 21, pid: 201, bundleID: "com.apple.WebKit.GPU", outputDevices: [5]),
        AudioProcess(id: 31, pid: 301, bundleID: "com.apple.WebKit.GPU", outputDevices: [5])
    ]
    let responsibleMap: [Int32: Int32] = [
        101: 100,
        201: 200,
        301: 300
    ]

    let sources = activeSources(
        processes: processes,
        applications: applications,
        responsiblePID: { responsibleMap[$0] },
        processPath: { _ in nil },
        parentPID: { _ in 1 }
    )

    #expect(sources.count == 1)
    #expect(sources.first?.id == "com.apple.Safari")
    #expect(sources.first?.isActiveAudio == true)
    #expect(sources.first?.applicationPID == 200)
    #expect(sources.first?.persistenceKey == "com.apple.Safari")
    #expect(sources.first?.processes.map(\.pid) == [201])
}

@Test func attributesDetachedBundleHelpersViaExecutablePathContainment() {
    let applications = [
        OpenApplication(pid: 400, bundleID: "com.example.Player", name: "Player",
                        bundleURL: URL(fileURLWithPath: "/Applications/Player.app"))
    ]
    let processes = [
        AudioProcess(id: 41, pid: 405, bundleID: nil, outputDevices: [5])
    ]

    let sources = activeSources(
        processes: processes,
        applications: applications,
        responsiblePID: { $0 },
        processPath: { pid in
            pid == 405 ? "/Applications/Player.app/Contents/Helpers/AudioWorker" : nil
        },
        parentPID: { _ in 1 }
    )

    #expect(sources.count == 1)
    #expect(sources.first?.id == "com.example.Player")
    #expect(sources.first?.processes.map(\.pid) == [405])
}

@MainActor
@Test func graceWindowPreventsTrackSkipFlickerThenClearsUnadjustedSilentApp() async {
    let suite = "grace-tests-" + UUID().uuidString
    guard let defaults = UserDefaults(suiteName: suite) else {
        Issue.record("Unable to create local defaults suite")
        return
    }
    defer { defaults.removePersistentDomain(forName: suite) }

    let clock = TestClock()
    let audio = MutableMockAudio()
    let app = OpenApplication(pid: 50, bundleID: "app.test.Music", name: "Music",
                              bundleURL: URL(fileURLWithPath: "/Applications/Music.app"))
    let process = AudioProcess(id: 51, pid: 50, bundleID: "app.test.Music", outputDevices: [3])
    await audio.setProcesses([process])

    let model = MixerModel(
        defaults: defaults,
        audio: audio,
        graceDuration: .seconds(2),
        now: { clock.now }
    ) { [app] }

    await model.refresh()
    #expect(model.sources.count == 1)
    #expect(model.sources.first?.isActiveAudio == true)

    await audio.setProcesses([])
    clock.advance(by: .seconds(1.0))
    await model.refresh()
    #expect(model.sources.count == 1)
    #expect(model.sources.first?.isActiveAudio == false)

    clock.advance(by: .seconds(1.1))
    await model.refresh()
    #expect(model.sources.isEmpty)

    await model.shutDown()
}

@MainActor
@Test func retainsPausedAppWhileAttenuatedOrMutedAndClearsAfterResetToUnity() async {
    let suite = "retention-tests-" + UUID().uuidString
    guard let defaults = UserDefaults(suiteName: suite) else {
        Issue.record("Unable to create local defaults suite")
        return
    }
    defer { defaults.removePersistentDomain(forName: suite) }

    let clock = TestClock()
    let audio = MutableMockAudio()
    let app = OpenApplication(pid: 60, bundleID: "app.test.Podcast", name: "Podcast",
                              bundleURL: URL(fileURLWithPath: "/Applications/Podcast.app"))
    let process = AudioProcess(id: 61, pid: 60, bundleID: "app.test.Podcast", outputDevices: [3])
    await audio.setProcesses([process])

    let model = MixerModel(
        defaults: defaults,
        audio: audio,
        graceDuration: .seconds(2),
        now: { clock.now }
    ) { [app] }

    await model.refresh()
    guard let source = model.sources.first else {
        Issue.record("Expected active Podcast source")
        return
    }

    model.setVolume(0.4, for: source)
    let deadline = ContinuousClock.now + .seconds(2)
    while await audio.gains != [Gain(0.4)], ContinuousClock.now < deadline {
        try? await Task.sleep(for: .milliseconds(10))
    }
    #expect(await audio.gains == [Gain(0.4)])

    await audio.setProcesses([])
    clock.advance(by: .seconds(2.5))
    await model.refresh()

    #expect(model.sources.count == 1)
    if let retained = model.sources.first {
        #expect(retained.isActiveAudio == false)
        #expect(abs(model.volume(for: retained) - 0.4) < 0.001)
    }

    model.resetAll()
    await model.refresh()
    #expect(model.sources.isEmpty)

    await model.shutDown()
}

@MainActor
@Test func preferencesClampValuesAndAreIsolatedByApplication() {
    let suite = "volume-preferences-tests-" + UUID().uuidString
    guard let defaults = UserDefaults(suiteName: suite) else {
        Issue.record("Unable to create local defaults suite")
        return
    }
    defer { defaults.removePersistentDomain(forName: suite) }
    let preferences = VolumePreferences(defaults: defaults)
    defaults.set(["app.test.One": -1, "app.test.Two": true, "app.test.Three": "0.4"],
                 forKey: "applicationGains")
    #expect(preferences.gain(for: "app.test.One").value == 0)
    #expect(preferences.gain(for: "app.test.Two") == .unity)
    #expect(preferences.gain(for: "app.test.Three") == .unity)
    preferences.save(Gain(0.45), for: "app.test.Two")
    #expect(preferences.gain(for: "app.test.Two") == Gain(0.45))
    #expect(preferences.gain(for: "app.test.One") == Gain(0))
    preferences.save(.unity, for: "app.test.Two")
    #expect(preferences.gain(for: "app.test.Two") == .unity)
    #expect(preferences.gain(for: "/path/to/app") == .unity)
}

@MainActor
@Test func savedVolumesDoNotCauseCaptureBeforeAnAdjustment() async {
    let suite = "activation-tests-" + UUID().uuidString
    guard let defaults = UserDefaults(suiteName: suite) else {
        Issue.record("Unable to create local defaults suite")
        return
    }
    defer { defaults.removePersistentDomain(forName: suite) }
    let preferences = VolumePreferences(defaults: defaults)
    preferences.save(Gain(0.35), for: "app.test.One")
    let process = AudioProcess(id: 1, pid: 10, bundleID: "app.test.One", outputDevices: [3])
    let audio = MockAudio(processes: [process])
    let model = MixerModel(defaults: defaults, audio: audio) {
        [OpenApplication(pid: 10, bundleID: "app.test.One", name: "One")]
    }
    await model.refresh()
    #expect(await audio.gains.isEmpty)
    guard let source = model.sources.first else {
        Issue.record("No source discovered")
        return
    }
    #expect(model.volume(for: source) == 1)
    model.setVolume(0.5, for: source)
    let deadline = ContinuousClock.now + .seconds(2)
    while preferences.gain(for: "app.test.One") != Gain(0.5), ContinuousClock.now < deadline {
        try? await Task.sleep(for: .milliseconds(10))
    }
    #expect(await audio.gains == [Gain(0.5)])
    #expect(preferences.gain(for: "app.test.One") == Gain(0.5))
    #expect(source.isActiveAudio)
    model.resetAll()
    let resetDeadline = ContinuousClock.now + .seconds(2)
    while preferences.gain(for: "app.test.One") != .unity, ContinuousClock.now < resetDeadline {
        try? await Task.sleep(for: .milliseconds(10))
    }
    #expect(model.volume(for: source) == 1)
    #expect(preferences.gain(for: "app.test.One") == .unity)
    await model.shutDown()
}

private final class TestClock: Sendable {
    private let current = OSAllocatedUnfairLock(initialState: ContinuousClock.now)

    var now: ContinuousClock.Instant {
        current.withLock { $0 }
    }

    func advance(by duration: Duration) {
        current.withLock { $0 += duration }
    }
}

private actor MutableMockAudio: AudioControlling {
    private var processes: [AudioProcess] = []
    private(set) var gains: [Gain] = []

    func setProcesses(_ processes: [AudioProcess]) {
        self.processes = processes
    }

    func activeProcesses() async -> [AudioProcess] { processes }

    func setGain(_ gain: Gain, appID: String, processes: [AudioProcess]) async throws {
        gains.append(gain)
    }

    func reconcile(_ sources: [String: [AudioProcess]]) async -> [String: MixerAudioError] { [:] }
    func releaseAtUnity(appID: String) async {}
    func shutdown() async {}
}

private actor MockAudio: AudioControlling {
    let processes: [AudioProcess]
    private(set) var gains: [Gain] = []

    init(processes: [AudioProcess]) { self.processes = processes }

    func activeProcesses() async -> [AudioProcess] { processes }

    func setGain(_ gain: Gain, appID: String, processes: [AudioProcess]) async throws {
        gains.append(gain)
    }

    func reconcile(_ sources: [String: [AudioProcess]]) async -> [String: MixerAudioError] { [:] }
    func releaseAtUnity(appID: String) async {}
    func shutdown() async {}
}

@MainActor
@Test func launchAtLoginAutoRegistersOnFirstLaunchAndRespectsManualDisable() {
    let suite = "login-item-tests-" + UUID().uuidString
    guard let defaults = UserDefaults(suiteName: suite) else {
        Issue.record("Unable to create local defaults suite")
        return
    }
    defer { defaults.removePersistentDomain(forName: suite) }

    let service = MockLoginItemManager(initialStatus: .notRegistered, isRunningFromAppBundle: true)
    let controller = LaunchAtLoginController(defaults: defaults, service: service)
    #expect(controller.isEnabled == false)

    controller.configureOnLaunch()
    #expect(controller.isEnabled == true)
    #expect(service.registerCount == 1)

    controller.setEnabled(false)
    #expect(controller.isEnabled == false)
    #expect(service.unregisterCount == 1)

    // Subsequent launch must respect the user's manual opt-out.
    let relaunched = LaunchAtLoginController(defaults: defaults, service: service)
    relaunched.configureOnLaunch()
    #expect(relaunched.isEnabled == false)
    #expect(service.registerCount == 1)
}

@MainActor
@Test func launchAtLoginReflectsRequiresApprovalStatus() {
    let suite = "login-approval-tests-" + UUID().uuidString
    guard let defaults = UserDefaults(suiteName: suite) else {
        Issue.record("Unable to create local defaults suite")
        return
    }
    defer { defaults.removePersistentDomain(forName: suite) }

    let service = MockLoginItemManager(initialStatus: .requiresApproval, isRunningFromAppBundle: true)
    let controller = LaunchAtLoginController(defaults: defaults, service: service)
    #expect(controller.isEnabled == false)
    #expect(controller.requiresApproval == true)

    controller.openLoginItemsSettings()
    #expect(service.openedSettingsCount == 1)
}

private final class MockLoginItemManager: LoginItemManaging {
    private struct State: Sendable {
        var status: LoginItemStatus
        var registerCount = 0
        var unregisterCount = 0
        var openedSettingsCount = 0
    }

    let isRunningFromAppBundle: Bool
    private let state: OSAllocatedUnfairLock<State>

    init(initialStatus: LoginItemStatus, isRunningFromAppBundle: Bool) {
        self.isRunningFromAppBundle = isRunningFromAppBundle
        self.state = OSAllocatedUnfairLock(initialState: State(status: initialStatus))
    }

    var status: LoginItemStatus { state.withLock(\.status) }
    var registerCount: Int { state.withLock(\.registerCount) }
    var unregisterCount: Int { state.withLock(\.unregisterCount) }
    var openedSettingsCount: Int { state.withLock(\.openedSettingsCount) }

    func register() throws {
        state.withLock {
            $0.registerCount += 1
            $0.status = .enabled
        }
    }

    func unregister() throws {
        state.withLock {
            $0.unregisterCount += 1
            $0.status = .notRegistered
        }
    }

    @MainActor
    func openSystemSettings() {
        state.withLock { $0.openedSettingsCount += 1 }
    }
}
