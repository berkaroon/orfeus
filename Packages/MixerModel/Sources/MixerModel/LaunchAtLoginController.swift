import Foundation
import Observation
import OSLog
import ServiceManagement

enum LoginItemStatus: Equatable, Sendable {
    case notRegistered
    case enabled
    case requiresApproval
    case notFound
}

protocol LoginItemManaging: Sendable {
    var status: LoginItemStatus { get }
    var isRunningFromAppBundle: Bool { get }
    func register() throws
    func unregister() throws
    @MainActor func openSystemSettings()
}

struct SystemLoginItemManager: LoginItemManaging {
    var status: LoginItemStatus {
        switch SMAppService.mainApp.status {
        case .notRegistered: return .notRegistered
        case .enabled: return .enabled
        case .requiresApproval: return .requiresApproval
        case .notFound: return .notFound
        @unknown default: return .notFound
        }
    }

    var isRunningFromAppBundle: Bool {
        Bundle.main.bundleURL.pathExtension.lowercased() == "app"
    }

    func register() throws {
        try SMAppService.mainApp.register()
    }

    func unregister() throws {
        try SMAppService.mainApp.unregister()
    }

    @MainActor
    func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}

/// Manages macOS Launch at Login via `SMAppService.mainApp` without any helper bundle or extra entitlements.
@MainActor
@Observable
public final class LaunchAtLoginController {
    private static let logger = Logger(subsystem: "com.orfeus.macos", category: "LoginItem")
    private static let configuredKey = "launchAtLoginConfigured"

    /// Whether Orfeus is registered and enabled to launch automatically at login.
    public private(set) var isEnabled = false
    /// Whether macOS requires user approval in System Settings -> Login Items.
    public private(set) var requiresApproval = false

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let service: any LoginItemManaging

    public convenience init(defaults: UserDefaults = .standard) {
        self.init(defaults: defaults, service: SystemLoginItemManager())
    }

    init(defaults: UserDefaults, service: any LoginItemManaging) {
        self.defaults = defaults
        self.service = service
        refresh()
    }

    /// Registers Orfeus to start in the background at login on first launch unless the user opted out.
    public func configureOnLaunch() {
        refresh()
        guard !defaults.bool(forKey: Self.configuredKey) else { return }
        guard service.isRunningFromAppBundle else { return }
        defaults.set(true, forKey: Self.configuredKey)
        if service.status == .notRegistered {
            do {
                try service.register()
            } catch {
                Self.logger.error("Failed to enable Launch at Login on first launch: \(error.localizedDescription, privacy: .public)")
            }
            refresh()
        }
    }

    /// Enables or disables Launch at Login and persists the user's explicit preference.
    public func setEnabled(_ enabled: Bool) {
        defaults.set(true, forKey: Self.configuredKey)
        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch {
            Self.logger.error("Failed to update Launch at Login (\(enabled, privacy: .public)): \(error.localizedDescription, privacy: .public)")
        }
        refresh()
    }

    /// Synchronizes state with the current macOS Login Items status.
    public func refresh() {
        let current = service.status
        isEnabled = (current == .enabled)
        requiresApproval = (current == .requiresApproval)
    }

    /// Opens System Settings directly to the Login Items pane.
    public func openLoginItemsSettings() {
        service.openSystemSettings()
    }
}
