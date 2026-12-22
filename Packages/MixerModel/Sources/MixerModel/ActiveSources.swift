import AudioCore
import AppKit
import Darwin

/// An open application displayed as one mixer row, regardless of helper count.
public struct ActiveSource: Identifiable, Equatable, Sendable {
    /// The application identity used for routing and user preferences.
    public let id: String
    /// The localized application name reported by macOS.
    public let name: String
    /// The process identifier of the application that owns the mixer row.
    public let applicationPID: Int32
    let persistenceKey: String?
    let processes: [AudioProcess]

    /// Whether this application currently has an active Core Audio output process.
    public var isActiveAudio: Bool { !processes.isEmpty }
}

enum AppActivationKind: Equatable, Sendable {
    case regular
    case accessory
    case prohibited
}

struct RunningApplicationSnapshot: Equatable, Sendable {
    let pid: Int32
    let bundleID: String?
    let localizedName: String?
    let bundleURL: URL?
    let executableURL: URL?
    let activationKind: AppActivationKind
    let isTerminated: Bool

    init(
        pid: Int32,
        bundleID: String?,
        localizedName: String?,
        bundleURL: URL?,
        executableURL: URL? = nil,
        activationKind: AppActivationKind,
        isTerminated: Bool = false
    ) {
        self.pid = pid
        self.bundleID = bundleID
        self.localizedName = localizedName
        self.bundleURL = bundleURL
        self.executableURL = executableURL
        self.activationKind = activationKind
        self.isTerminated = isTerminated
    }
}

struct OpenApplication: Equatable, Sendable {
    let pid: Int32
    let bundleID: String?
    let name: String
    let bundleURL: URL?

    init(pid: Int32, bundleID: String?, name: String, bundleURL: URL? = nil) {
        self.pid = pid
        self.bundleID = bundleID
        self.name = name
        self.bundleURL = bundleURL?.standardizedFileURL
    }

    var persistenceKey: String? { validBundleID(bundleID) }
    var id: String { persistenceKey ?? "pid:\(pid)" }
}

private let invisibleCharacters = CharacterSet.whitespacesAndNewlines
    .union(.controlCharacters)
    .union(CharacterSet(charactersIn: "\u{200B}\u{200C}\u{200D}\u{200E}\u{200F}\u{FEFF}"))

private let nestedContainerExtensions: Set<String> = [
    "app", "framework", "xpc", "appex", "bundle", "pluginkit", "plugin", "prefpane", "qlgenerator"
]

private let nestedContainerFolders: Set<String> = [
    "XPCServices", "Helpers", "PlugIns", "Extensions"
]

private let systemAccessoryPrefixes: [String] = [
    "/System/Library/",
    "/System/Volumes/Preboot/Cryptexes/OS/System/Library/",
    "/System/Volumes/Preboot/Cryptexes/Incoming/OS/System/Library/",
    "/usr/",
    "/Library/PrivilegedHelperTools/"
]

@MainActor
func openApplications() -> [OpenApplication] {
    NSWorkspace.shared.runningApplications.compactMap { app in
        let kind: AppActivationKind = switch app.activationPolicy {
        case .regular: .regular
        case .accessory: .accessory
        case .prohibited: .prohibited
        @unknown default: .prohibited
        }
        return hostApplication(from: RunningApplicationSnapshot(
            pid: app.processIdentifier,
            bundleID: app.bundleIdentifier,
            localizedName: app.localizedName,
            bundleURL: app.bundleURL,
            executableURL: app.executableURL,
            activationKind: kind,
            isTerminated: app.isTerminated
        ))
    }
}

func hostApplication(
    from snapshot: RunningApplicationSnapshot,
    currentPID: Int32 = getpid(),
    responsiblePID: (Int32) -> Int32? = systemResponsiblePID
) -> OpenApplication? {
    // 1. Lifecycle & self gate.
    guard snapshot.pid > 0,
          snapshot.pid != currentPID,
          !snapshot.isTerminated,
          snapshot.activationKind != .prohibited,
          snapshot.bundleID?.lowercased() != "com.orfeus.macos" else { return nil }

    // 2. Visible name gate (rejects control-character-only UI services such as "\u{200E}").
    guard let visibleName = snapshot.localizedName?.trimmingCharacters(in: invisibleCharacters),
          !visibleName.isEmpty else { return nil }

    // 3. Top-level .app bundle gate (rejects .xpc, .appex, nested Helper.app, and raw daemons).
    guard let bundleURL = snapshot.bundleURL?.standardizedFileURL,
          bundleURL.pathExtension.lowercased() == "app",
          !hasNestedBundleAncestor(above: bundleURL) else { return nil }

    // 4. Activation policy gate.
    switch snapshot.activationKind {
    case .regular:
        break
    case .accessory:
        if let rpid = responsiblePID(snapshot.pid), rpid != snapshot.pid {
            return nil
        }
        if snapshot.bundleID?.lowercased().hasPrefix("com.apple.") == true {
            return nil
        }
        let path = bundleURL.path
        if systemAccessoryPrefixes.contains(where: { path.hasPrefix($0) }) {
            return nil
        }
    case .prohibited:
        return nil
    }

    return OpenApplication(
        pid: snapshot.pid,
        bundleID: snapshot.bundleID,
        name: visibleName,
        bundleURL: bundleURL
    )
}

private func hasNestedBundleAncestor(above bundleURL: URL) -> Bool {
    var directory = bundleURL.deletingLastPathComponent()
    while directory.path != "/" {
        if nestedContainerExtensions.contains(directory.pathExtension.lowercased()) ||
            nestedContainerFolders.contains(directory.lastPathComponent) {
            return true
        }
        let parent = directory.deletingLastPathComponent()
        if parent.path == directory.path { break }
        directory = parent
    }
    return false
}

func activeSources(
    processes: [AudioProcess],
    applications: [OpenApplication],
    retainedIDs: Set<String> = [],
    responsiblePID: (Int32) -> Int32? = systemResponsiblePID,
    processPath: (Int32) -> String? = systemProcessPath,
    parentPID: (Int32) -> Int32? = openParentPID
) -> [ActiveSource] {
    let byPID = Dictionary(applications.map { ($0.pid, $0) }, uniquingKeysWith: { first, _ in first })
    var grouped: [String: [AudioProcess]] = [:]
    var activeHostPIDs = Set<Int32>()

    for process in processes {
        guard let app = owner(
            of: process,
            applications: applications,
            byPID: byPID,
            responsiblePID: responsiblePID,
            processPath: processPath,
            parentPID: parentPID
        ) else { continue }
        grouped[app.id, default: []].append(process)
        activeHostPIDs.insert(app.pid)
    }

    var selectedByID: [String: OpenApplication] = [:]
    for app in applications {
        let members = grouped[app.id] ?? []
        guard !members.isEmpty || retainedIDs.contains(app.id) else { continue }
        if let existing = selectedByID[app.id] {
            if !activeHostPIDs.contains(existing.pid) && activeHostPIDs.contains(app.pid) {
                selectedByID[app.id] = app
            }
        } else {
            selectedByID[app.id] = app
        }
    }

    return selectedByID.values.map { app in
        let members = grouped[app.id] ?? []
        return ActiveSource(
            id: app.id,
            name: app.name,
            applicationPID: app.pid,
            persistenceKey: app.persistenceKey,
            processes: members.sorted { $0.id < $1.id }
        )
    }.sorted {
        let order = $0.name.localizedStandardCompare($1.name)
        return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
    }
}

private func owner(
    of process: AudioProcess,
    applications: [OpenApplication],
    byPID: [Int32: OpenApplication],
    responsiblePID: (Int32) -> Int32?,
    processPath: (Int32) -> String?,
    parentPID: (Int32) -> Int32?
) -> OpenApplication? {
    // 1. Direct host PID.
    if let direct = byPID[process.pid] { return direct }

    // 2. Kernel responsible PID + ancestor walk (resolves launchd-spawned XPCs like WebKit.GPU).
    let rpid = responsiblePID(process.pid)
    if let rpid, rpid > 1, rpid != process.pid {
        if let app = byPID[rpid] { return app }
        if let ancestor = ancestorApp(startingFrom: rpid, maxHops: 8, byPID: byPID, parentPID: parentPID) {
            return ancestor
        }
    }

    // 3. Parent PID chain walk (covers forked browser/Electron helpers).
    if let ancestor = ancestorApp(startingFrom: process.pid, maxHops: 12, byPID: byPID, parentPID: parentPID) {
        return ancestor
    }

    // 4. Enclosing .app bundle path containment.
    let candidatePIDs = [process.pid, rpid].compactMap { pid -> Int32? in
        guard let pid, pid > 0 else { return nil }
        return pid
    }
    var bestPathMatch: (app: OpenApplication, length: Int)?
    for candidatePID in candidatePIDs {
        guard let rawPath = processPath(candidatePID), !rawPath.isEmpty else { continue }
        let normalizedPath = URL(fileURLWithPath: rawPath).standardizedFileURL.path
        for app in applications {
            guard let bundlePath = app.bundleURL?.standardizedFileURL.path else { continue }
            let prefix = bundlePath.hasSuffix("/") ? bundlePath : bundlePath + "/"
            if normalizedPath == bundlePath || normalizedPath.hasPrefix(prefix),
               (bestPathMatch?.length ?? -1) < bundlePath.count {
                bestPathMatch = (app, bundlePath.count)
            }
        }
    }
    if let bestPathMatch { return bestPathMatch.app }

    // 5. Qualified bundle-ID prefix (guarded against misattributing delegated non-host XPCs).
    if let rpid, rpid > 1, rpid != process.pid {
        return nil
    }
    if let processBundleID = validBundleID(process.bundleID)?.lowercased() {
        return applications.compactMap { app -> (app: OpenApplication, length: Int)? in
            guard let hostID = validBundleID(app.bundleID)?.lowercased(),
                  processBundleID == hostID || processBundleID.hasPrefix(hostID + ".") else { return nil }
            return (app, hostID.count)
        }.max { $0.length < $1.length }?.app
    }

    return nil
}

private func ancestorApp(
    startingFrom startPID: Int32,
    maxHops: Int,
    byPID: [Int32: OpenApplication],
    parentPID: (Int32) -> Int32?
) -> OpenApplication? {
    var current = startPID
    var visited: Set<Int32> = [startPID]
    for _ in 0..<maxHops {
        guard let parent = parentPID(current), parent > 1, visited.insert(parent).inserted else { break }
        if let app = byPID[parent] { return app }
        current = parent
    }
    return nil
}

@_silgen_name("responsibility_get_pid_responsible_for_pid")
private func sys_responsibility_get_pid_responsible_for_pid(_ pid: pid_t) -> pid_t

func systemResponsiblePID(_ pid: Int32) -> Int32? {
    guard pid > 0 else { return nil }
    let resolved = sys_responsibility_get_pid_responsible_for_pid(pid)
    return resolved > 0 ? resolved : nil
}

func systemProcessPath(_ pid: Int32) -> String? {
    guard pid > 0 else { return nil }
    var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
    let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
    guard length > 0 else { return nil }
    let bytes = buffer.prefix(Int(length)).map { UInt8(bitPattern: $0) }
    return String(decoding: bytes, as: UTF8.self)
}

private func openParentPID(_ pid: Int32) -> Int32? {
    var info = proc_bsdinfo()
    let expected = Int32(MemoryLayout<proc_bsdinfo>.size)
    guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, expected) == expected,
          let parent = Int32(exactly: info.pbi_ppid) else { return nil }
    return parent
}

func validBundleID(_ id: String?) -> String? {
    guard let id, !id.isEmpty, id.utf8.count <= 255,
          id.utf8.allSatisfy({
              (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0) ||
              $0 == 45 || $0 == 46
          }) else { return nil }
    return id
}
