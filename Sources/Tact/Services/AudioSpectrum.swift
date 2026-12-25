import AppKit
import CoreAudio
import AudioToolbox
import Accelerate

/// Listens to what your Mac plays (Core Audio process tap, macOS 14.2+) and turns it
/// into frequency bands for the equalizer. macOS asks once for "System Audio Recording".
/// Nothing is recorded or stored: each block of sound becomes 24 numbers and is dropped.
@MainActor
final class SpectrumService: ObservableObject {
    static let shared = SpectrumService()

    nonisolated static let bandCount = 24

    /// What was heard last. Not published: the equalizer reads it on each frame,
    /// so the levels don't cause extra redraws on top of the animation.
    private struct Heard {
        var levels = [Double](repeating: 0, count: bandCount)
        var stereo = (left: 0.0, right: 0.0)
        var fine = [Double](repeating: 0, count: fineCount)
        var wave = [Double](repeating: 0, count: 256)
    }
    private var heard = Heard()

    /// 0…1 per band, low to high.
    var levels: [Double] { watched(); return heard.levels }
    /// Loudness of the left and right channel, 0…1 (on a 42 dB scale).
    var stereo: (left: Double, right: Double) { watched(); return heard.stereo }
    /// A finer spectrum for the visualizers: 96 bands from 40 Hz to 15 kHz, 0…1 on a 70 dB scale.
    nonisolated static let fineCount = 96
    var fine: [Double] { watched(); return heard.fine }
    /// The sound itself, 256 points from -1 to 1.
    var wave: [Double] { watched(); return heard.wave }
    /// True while real audio arrives. False: no permission, nothing playing, or older macOS.
    @Published private(set) var isLive = false

    private var engine: AnyObject?
    private var timer: Timer?
    private var active = false
    private var lastSound = Date.distantPast
    /// When somebody last drew with the sound. Behind other windows nobody does.
    private var lastWatched = Date.distantPast
    private var resting = false

    private init() {}

    private func watched() {
        lastWatched = Date()
        guard resting else { return }
        // Seen again: listens on where it stopped, before the next frame.
        lastSound = lastWatched
        rest(false)
    }

    /// The tap stays where it is (starting one takes a moment), but nothing is worked out.
    private func rest(_ value: Bool) {
        guard #available(macOS 14.2, *), let tap = engine as? ProcessTapEngine else { return }
        resting = value
        if !value { lastWatched = Date() }
        tap.rest(value)
        timer?.invalidate()
        timer = value ? nil : Timer.scheduledTimer(withTimeInterval: 1 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pull() }
        }
    }

    func setActive(_ value: Bool) {
        guard value != active else { return }
        active = value
        if value { start() } else { stop() }
    }

    private func start() {
        guard #available(macOS 14.2, *) else { return }
        let tap = ProcessTapEngine()
        guard tap.start() else {
            windowLog.notice("audio tap could not start")
            return
        }
        engine = tap
        rest(false)
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        if #available(macOS 14.2, *) { (engine as? ProcessTapEngine)?.stop() }
        engine = nil
        resting = false
        isLive = false
        heard.levels = Array(repeating: 0, count: Self.bandCount)
        heard.stereo = (0, 0)
    }

    private func pull() {
        guard #available(macOS 14.2, *), let tap = engine as? ProcessTapEngine else { return }
        let bands = tap.currentBands()
        if bands.contains(where: { $0 > 0.02 }) { lastSound = Date() }
        // Without permission macOS delivers silence; then the simulated beat takes over.
        let live = Date().timeIntervalSince(lastSound) < 2.5
        if live != isLive { isLive = live }
        if live {
            heard.levels = bands
            heard.stereo = tap.currentStereo()
            (heard.fine, heard.wave) = tap.currentDetail()
            if Date().timeIntervalSince(lastWatched) > 2 { rest(true) }
        } else {
            heard.stereo = (0, 0)
            heard.fine = Array(repeating: 0, count: Self.fineCount)
            heard.wave = Array(repeating: 0, count: 256)
        }
    }

    /// Bands resampled to the number of columns a view wants.
    func levels(count: Int) -> [Double] {
        guard count > 0 else { return [] }
        let levels = levels
        return (0..<count).map { i in
            let start = i * Self.bandCount / count
            let end = max(start + 1, (i + 1) * Self.bandCount / count)
            let slice = levels[start..<min(end, Self.bandCount)]
            return slice.max() ?? 0
        }
    }
}

/// The Core Audio side: a private, unmuted tap on all system output, an aggregate
/// device that delivers it, and an FFT on each block.
@available(macOS 14.2, *)
final class ProcessTapEngine: @unchecked Sendable {
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private let queue = DispatchQueue(label: "app.tact.spectrum", qos: .userInteractive)

    private let fftSize = 1024
    private let log2n: vDSP_Length = 10
    private var fftSetup: FFTSetup?
    private var window: [Float]
    private var samples: [Float] = []
    private var sampleRate: Double = 48_000

    private let lock = NSLock()
    private var bands = [Double](repeating: 0, count: SpectrumService.bandCount)
    private var peaks = [Double](repeating: 1e-6, count: SpectrumService.bandCount)

    init() {
        window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: 1024, isHalfWindow: false)
        fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))
    }

    deinit {
        if let fftSetup { vDSP_destroy_fftsetup(fftSetup) }
    }

    func currentBands() -> [Double] {
        lock.lock()
        defer { lock.unlock() }
        return bands
    }

    func currentDetail() -> (fine: [Double], wave: [Double]) {
        lock.lock()
        defer { lock.unlock() }
        return (fine, wave)
    }

    private var fine = [Double](repeating: 0, count: SpectrumService.fineCount)
    private var wave = [Double](repeating: 0, count: 256)
    /// The loudest recent bin, for the fine spectrum's scale.
    private var reference: Float = 1e-6

    func currentStereo() -> (left: Double, right: Double) {
        lock.lock()
        defer { lock.unlock() }
        return stereo
    }

    private var stereo: (left: Double, right: Double) = (0, 0)
    private var resting = false

    /// While it rests, blocks of sound are dropped unheard.
    func rest(_ value: Bool) {
        lock.lock()
        resting = value
        lock.unlock()
    }

    /// Root mean square as 0…1 on a 42 dB scale, like a hardware meter.
    private static func meter(_ sumOfSquares: Float, _ count: Int) -> Double {
        guard count > 0 else { return 0 }
        let rms = sqrt(Double(sumOfSquares) / Double(count))
        guard rms > 0 else { return 0 }
        return min(1, max(0, (20 * log10(rms) + 42) / 42))
    }

    func start() -> Bool {
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        description.uuid = UUID()
        description.isPrivate = true
        description.muteBehavior = .unmuted
        description.name = "Tact Equalizer"
        guard AudioHardwareCreateProcessTap(description, &tapID) == noErr else { return false }

        guard let outputUID = Self.defaultOutputUID() else { stop(); return false }
        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Tact Equalizer",
            kAudioAggregateDeviceUIDKey: "app.tact.equalizer.\(UUID().uuidString)",
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapDriftCompensationKey: true,
                kAudioSubTapUIDKey: description.uuid.uuidString
            ]]
        ]
        guard AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &aggregateID) == noErr else { stop(); return false }

        if let format = Self.tapFormat(tapID), format.mSampleRate > 0 { sampleRate = format.mSampleRate }

        let status = AudioDeviceCreateIOProcIDWithBlock(&procID, aggregateID, queue) { [weak self] _, input, _, _, _ in
            self?.consume(input)
        }
        guard status == noErr, let procID, AudioDeviceStart(aggregateID, procID) == noErr else { stop(); return false }
        return true
    }

    func stop() {
        if let procID {
            AudioDeviceStop(aggregateID, procID)
            AudioDeviceDestroyIOProcID(aggregateID, procID)
        }
        procID = nil
        if aggregateID != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(aggregateID) }
        aggregateID = AudioObjectID(kAudioObjectUnknown)
        if tapID != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tapID) }
        tapID = AudioObjectID(kAudioObjectUnknown)
    }

    // MARK: Audio thread

    private func consume(_ input: UnsafePointer<AudioBufferList>) {
        lock.lock()
        let skip = resting
        lock.unlock()
        guard !skip else {
            if !samples.isEmpty { samples.removeAll(keepingCapacity: true) }
            return
        }
        let list = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        guard let first = list.first, let data = first.mData else { return }
        let channels = max(Int(first.mNumberChannels), 1)
        let count = Int(first.mDataByteSize) / MemoryLayout<Float>.size
        let floats = data.assumingMemoryBound(to: Float.self)
        // Mix interleaved channels down to mono, and measure left and right on the way.
        var index = 0
        var left: Float = 0, right: Float = 0, frames = 0
        while index + channels <= count {
            var sum: Float = 0
            for c in 0..<channels { sum += floats[index + c] }
            samples.append(sum / Float(channels))
            let l = floats[index], r = channels > 1 ? floats[index + 1] : floats[index]
            left += l * l
            right += r * r
            frames += 1
            index += channels
        }
        if frames > 0 {
            let measured = (Self.meter(left, frames), Self.meter(right, frames))
            lock.lock()
            stereo = measured
            lock.unlock()
        }
        while samples.count >= fftSize {
            analyze(Array(samples.prefix(fftSize)))
            samples.removeFirst(fftSize / 2)
        }
    }

    private func analyze(_ block: [Float]) {
        guard let fftSetup else { return }
        let half = fftSize / 2
        var windowed = [Float](repeating: 0, count: fftSize)
        vDSP_vmul(block, 1, window, 1, &windowed, 1, vDSP_Length(fftSize))
        var real = [Float](repeating: 0, count: half)
        var imag = [Float](repeating: 0, count: half)
        var magnitudes = [Float](repeating: 0, count: half)
        real.withUnsafeMutableBufferPointer { rp in
            imag.withUnsafeMutableBufferPointer { ip in
                var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                windowed.withUnsafeBufferPointer { wp in
                    wp.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: half) {
                        vDSP_ctoz($0, 2, &split, 1, vDSP_Length(half))
                    }
                }
                vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvmags(&split, 1, &magnitudes, 1, vDSP_Length(half))
            }
        }

        // 24 bands from 40 Hz to 16 kHz, spaced like hearing (logarithmic).
        let binHz = sampleRate / Double(fftSize)
        let bandCount = SpectrumService.bandCount
        var next = [Double](repeating: 0, count: bandCount)
        for b in 0..<bandCount {
            let low = 40 * pow(400, Double(b) / Double(bandCount))
            let high = 40 * pow(400, Double(b + 1) / Double(bandCount))
            let from = max(1, Int(low / binHz))
            let to = min(half - 1, max(from, Int(high / binHz)))
            var energy: Float = 0
            for i in from...to { energy = max(energy, magnitudes[i]) }
            next[b] = Double(energy)
        }

        // The fine spectrum: the loudest bin in each of 96 bands, on one scale for all.
        var loudest: Float = 0
        for i in 1..<half { loudest = max(loudest, magnitudes[i]) }
        let fineCount = SpectrumService.fineCount
        var fineNext = [Double](repeating: 0, count: fineCount)
        let reference = max(loudest, self.reference * 0.997, 1e-7)
        for b in 0..<fineCount {
            let low = 40 * pow(375, Double(b) / Double(fineCount))
            let high = 40 * pow(375, Double(b + 1) / Double(fineCount))
            let from = max(1, Int(low / binHz))
            let to = min(half - 1, max(from, Int(high / binHz)))
            var energy: Float = 0
            for i in from...to { energy = max(energy, magnitudes[i]) }
            let db = 10 * log10(Double(energy / reference) + 1e-12)
            fineNext[b] = min(1, max(0, (db + 70) / 70))
        }
        var waveNext = [Double](repeating: 0, count: 256)
        for i in 0..<256 { waveNext[i] = Double(max(-1, min(1, block[i * fftSize / 256] * 1.6))) }

        lock.lock()
        self.reference = reference
        fine = fineNext
        wave = waveNext
        for b in 0..<bandCount {
            // Automatic gain per band: the loudest recent value is the top.
            peaks[b] = max(next[b], peaks[b] * 0.995, 1e-6)
            let db = 10 * log10(next[b] / peaks[b] + 1e-9)          // 0 at the peak, negative below
            let target = min(1, max(0, (db + 42) / 42))
            let old = bands[b]
            bands[b] = target > old ? old * 0.35 + target * 0.65 : old * 0.82 + target * 0.18
        }
        lock.unlock()
    }

    // MARK: Helpers

    private static func defaultOutputUID() -> String? {
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultSystemOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr else { return nil }
        var uid: CFString = "" as CFString
        size = UInt32(MemoryLayout<CFString>.size)
        address.mSelector = kAudioDevicePropertyDeviceUID
        let status = withUnsafeMutablePointer(to: &uid) {
            AudioObjectGetPropertyData(device, &address, 0, nil, &size, $0)
        }
        return status == noErr ? uid as String : nil
    }

    private static func tapFormat(_ tap: AudioObjectID) -> AudioStreamBasicDescription? {
        var format = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioTapPropertyFormat,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        return AudioObjectGetPropertyData(tap, &address, 0, nil, &size, &format) == noErr ? format : nil
    }
}
