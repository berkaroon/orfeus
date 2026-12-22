import CoreAudio
import Testing
@testable import AudioCore

@Test func gainClampsAndInvalidValuesFailOpen() {
    #expect(Gain(-1).value == 0)
    #expect(Gain(2) == .unity)
    #expect(Gain(.nan) == .unity)
    #expect(Gain(.infinity) == .unity)
    #expect(Gain(0.5).value == 0.5)
}

@Test func gainRampsBothDirectionsOverFrames() {
    let mute = GainRamp(from: 1, to: 0, frames: 4)
    let unmute = GainRamp(from: 0, to: 1, frames: 4)
    #expect(mute.value(after: 1) == 0.75)
    #expect(mute.value(after: 4) == 0)
    #expect(unmute.value(after: 1) == 0.25)
    #expect(unmute.value(after: 4) == 1)
    #expect(GainRamp(from: 0.5, to: 1, frames: 0).value(after: 0) == 0.5)
}

@Test func refusesToRerouteAppsWithDifferentOrUnknownDevices() {
    #expect(commonOutputDevice(in: [[9], [9]]) == 9)
    #expect(commonOutputDevice(in: [[9], [10]]) == nil)
    #expect(commonOutputDevice(in: [[9, 10]]) == nil)
    #expect(commonOutputDevice(in: [[9], []]) == nil)
    #expect(commonOutputDevice(in: [[0]]) == nil)
    #expect(commonOutputDevice(in: []) == nil)
}

@Test func acceptsBoundedNativeFloatAudioOnly() {
    var format = AudioStreamBasicDescription(
        mSampleRate: 48_000, mFormatID: kAudioFormatLinearPCM,
        mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
        mBytesPerPacket: 8, mFramesPerPacket: 1, mBytesPerFrame: 8,
        mChannelsPerFrame: 2, mBitsPerChannel: 32, mReserved: 0
    )
    #expect(PCMLayout(format)?.bufferChannels == [2])
    format.mFormatFlags |= kAudioFormatFlagIsNonInterleaved
    format.mBytesPerFrame = 4
    #expect(PCMLayout(format)?.bufferChannels == [1, 1])
    format.mBytesPerFrame = 8
    #expect(PCMLayout(format) == nil)
    format.mBytesPerFrame = 4
    format.mFormatFlags |= kAudioFormatFlagIsBigEndian
    #expect(PCMLayout(format) == nil)
}

@Test func filtersDormantAndInputOnlyHALProcesses() {
    let snapshots = [
        ProcessSnapshot(id: 10, pid: 100, bundleID: "com.test.Dormant",
                        isRunning: false, isRunningOutput: true, outputDevices: [5]),
        ProcessSnapshot(id: 11, pid: 101, bundleID: "com.test.MicOnly",
                        isRunning: true, isRunningOutput: false, outputDevices: [5]),
        ProcessSnapshot(id: 12, pid: 102, bundleID: "com.test.Idle",
                        isRunning: false, isRunningOutput: false, outputDevices: [5]),
        ProcessSnapshot(id: 13, pid: 103, bundleID: "com.test.Playing",
                        isRunning: true, isRunningOutput: true, outputDevices: [5])
    ]
    let filtered = HAL.filterOutputProcesses(snapshots, currentPID: 999) { $0 == 5 }
    #expect(filtered == [
        AudioProcess(id: 13, pid: 103, bundleID: "com.test.Playing", outputDevices: [5])
    ])
}

@Test func excludesSelfInvalidPIDsAndZeroObjectIDs() {
    let snapshots = [
        ProcessSnapshot(id: 0, pid: 100, bundleID: "com.test.ZeroObj",
                        isRunning: true, isRunningOutput: true, outputDevices: [5]),
        ProcessSnapshot(id: 10, pid: 0, bundleID: "com.test.ZeroPID",
                        isRunning: true, isRunningOutput: true, outputDevices: [5]),
        ProcessSnapshot(id: 11, pid: -4, bundleID: "com.test.NegPID",
                        isRunning: true, isRunningOutput: true, outputDevices: [5]),
        ProcessSnapshot(id: 12, pid: 999, bundleID: "com.orfeus.macos",
                        isRunning: true, isRunningOutput: true, outputDevices: [5]),
        ProcessSnapshot(id: 13, pid: 200, bundleID: "com.test.Valid",
                        isRunning: true, isRunningOutput: true, outputDevices: [5])
    ]
    let filtered = HAL.filterOutputProcesses(snapshots, currentPID: 999) { $0 == 5 }
    #expect(filtered == [
        AudioProcess(id: 13, pid: 200, bundleID: "com.test.Valid", outputDevices: [5])
    ])
}

@Test func rejectsProcessesWithoutValidRunningOutputDevices() {
    let validDevices: Set<AudioObjectID> = [5, 7]
    let snapshots = [
        ProcessSnapshot(id: 10, pid: 100, bundleID: "com.test.NoDevices",
                        isRunning: true, isRunningOutput: true, outputDevices: []),
        ProcessSnapshot(id: 11, pid: 101, bundleID: "com.test.InvalidDevicesOnly",
                        isRunning: true, isRunningOutput: true, outputDevices: [0, 8, 9]),
        ProcessSnapshot(id: 12, pid: 102, bundleID: "",
                        isRunning: true, isRunningOutput: true, outputDevices: [7, 0, 5, 7, 8]),
        ProcessSnapshot(id: 13, pid: 103, bundleID: "  \n ",
                        isRunning: true, isRunningOutput: true, outputDevices: [5])
    ]
    let filtered = HAL.filterOutputProcesses(snapshots, currentPID: 999) { validDevices.contains($0) }
    #expect(filtered == [
        AudioProcess(id: 12, pid: 102, bundleID: nil, outputDevices: [7, 5]),
        AudioProcess(id: 13, pid: 103, bundleID: nil, outputDevices: [5])
    ])
}
