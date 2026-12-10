import Foundation

// Master audio chain (applies to the whole timeline's sound). Every effect starts neutral; you set the values.
// Order: Gate -> EQ -> Compressor -> Output gain -> Limiter.
public struct EQBand: Codable, Equatable {
    public var type: String = "bell"      // bell | lowshelf | highshelf | highpass | lowpass | notch
    public var freq: Double = 1000        // Hz, 20...20000
    public var gainDb: Double = 0         // -24...+24 (bell/shelves)
    public var q: Double = 0.707          // 0.1...18
    public var enabled: Bool = true
    public init() {}
}
public struct GateParams: Codable, Equatable {
    public var enabled = false
    public var thresholdDb: Double = -80   // below this the gate closes
    public var rangeDb: Double = 0         // how far it turns down when closed (0 = no effect)
    public var attackMs: Double = 1
    public var releaseMs: Double = 100
    public init() {}
}
public struct CompressorParams: Codable, Equatable {
    public var enabled = false
    public var thresholdDb: Double = 0
    public var ratio: Double = 1           // 1 = no compression
    public var attackMs: Double = 10
    public var releaseMs: Double = 100
    public var kneeDb: Double = 0
    public var makeupDb: Double = 0
    public init() {}
}
public struct LimiterParams: Codable, Equatable {
    public var enabled = false
    public var ceilingDb: Double = 0       // sample-peak ceiling (dBFS)
    public var releaseMs: Double = 50
    public var lookaheadMs: Double = 5
    public init() {}
}
public struct AudioChain: Codable, Equatable {
    public var eqEnabled = true
    // five bands at 0 dB (no effect) so there is always something to grab on the graph, like Premiere
    public var eq: [EQBand] = AudioChain.neutralBands
    public static var neutralBands: [EQBand] {
        [("lowshelf", 100.0), ("bell", 400), ("bell", 1000), ("bell", 3000), ("highshelf", 8000)].map { t, f in
            var b = EQBand(); b.type = t; b.freq = f; b.gainDb = 0; b.q = 0.707; return b }
    }
    public var gate = GateParams()
    public var compressor = CompressorParams()
    public var outputGainDb: Double = 0
    public var limiter = LimiterParams()
    public var targetLUFS: Double? = nil    // used by "match loudness"
    public init() {}
}

/// Ready-made sound presets. Each one does one job, so several can be stacked on one track (Audio panel > Presets > Add):
/// sound shaping (EQ) first, then level control (gate, compressor, limiter).
public enum AudioPresets {
    static func band(_ t: String, _ f: Double, _ g: Double = 0, q: Double = 0.707) -> EQBand { var b = EQBand(); b.type = t; b.freq = f; b.gainDb = g; b.q = q; return b }
    static func eq(_ bands: [EQBand]) -> AudioChain { var c = AudioChain(); c.eq = bands; return c }
    public static let shaping: [(String, AudioChain)] = [
        ("Voice clarity", eq([band("highpass", 80), band("bell", 250, -3, q: 1), band("bell", 3000, 3, q: 1), band("highshelf", 10000, 2)])),
        ("Warm voice", eq([band("highpass", 70), band("lowshelf", 150, 3), band("bell", 3500, -1.5, q: 1), band("highshelf", 9000, -1.5)])),
        ("Deep radio voice", eq([band("highpass", 60), band("bell", 120, 4, q: 0.9), band("bell", 400, -3, q: 1.2), band("bell", 4000, 2, q: 1)])),
        ("Bass boost", eq([band("lowshelf", 100, 6)])),
        ("Bright and airy", eq([band("highshelf", 8000, 4)])),
        ("Remove rumble", eq([band("highpass", 90)])),
        ("Less boxy", eq([band("bell", 400, -4, q: 1.4)])),
        ("Soften S sounds (de-ess)", eq([band("bell", 6500, -5, q: 2)])),
        ("Phone / radio effect", eq([band("highpass", 400), band("lowpass", 3200), band("bell", 1500, 4, q: 1)])),
        ("Muffled (behind a wall)", eq([band("lowpass", 900)])),
        ("Music under voice", { var c = eq([band("bell", 2500, -5, q: 0.8)]); c.outputGainDb = -12; return c }()),
    ]
    public static let levels: [(String, AudioChain)] = [
        ("Noise gate (room hiss)", { var c = AudioChain(); c.eq = []; c.gate.enabled = true; c.gate.thresholdDb = -50; c.gate.rangeDb = -20; c.gate.attackMs = 2; c.gate.releaseMs = 150; return c }()),
        ("Gentle levelling", { var c = AudioChain(); c.eq = []; c.compressor = comp(-18, 2, 15, 150, 2); return c }()),
        ("Podcast compression", { var c = AudioChain(); c.eq = []; c.compressor = comp(-20, 3, 10, 120, 4); return c }()),
        ("Punchy YouTube voice", { var c = AudioChain(); c.eq = []; c.compressor = comp(-24, 4, 5, 80, 6); c.limiter.enabled = true; c.limiter.ceilingDb = -1; return c }()),
        ("Loudness safe (limiter -1 dB)", { var c = AudioChain(); c.eq = []; c.limiter.enabled = true; c.limiter.ceilingDb = -1; return c }()),
    ]
    static func comp(_ t: Double, _ r: Double, _ a: Double, _ rel: Double, _ m: Double) -> CompressorParams {
        var p = CompressorParams(); p.enabled = true; p.thresholdDb = t; p.ratio = r; p.attackMs = a; p.releaseMs = rel; p.kneeDb = 6; p.makeupDb = m; return p
    }
    public static var names: [String] { (shaping + levels).map { $0.0 } }
    public static func named(_ n: String) -> AudioChain? { (shaping + levels).first { $0.0 == n }?.1 }
    /// puts preset p on top of what the track already has: its EQ bands take the place of flat (0 dB) bands or are added
    /// (10 at most); a gate / compressor / limiter it uses replaces the track's; output gain adds up
    public static func stack(_ base: AudioChain, _ p: AudioChain) -> AudioChain {
        var c = base
        var bands = c.eq.filter { $0.enabled && (abs($0.gainDb) > 0.01 || ["highpass", "lowpass", "notch"].contains($0.type)) }
        for b in p.eq where bands.count < 10 { bands.append(b) }
        c.eq = bands; c.eqEnabled = true
        if p.gate.enabled { c.gate = p.gate }
        if p.compressor.enabled { c.compressor = p.compressor }
        if p.limiter.enabled { c.limiter = p.limiter }
        c.outputGainDb += p.outputGainDb
        return c
    }
}

/// The Audio panel's plain-word sliders. Each one drives real settings in the chain, so Advanced always shows what it did.
public extension AudioChain {
    private mutating func band(_ type: String, _ lo: Double, _ hi: Double, put f: Double, q: Double) -> Int? {
        if let i = eq.firstIndex(where: { $0.type == type && $0.freq >= lo && $0.freq <= hi }) { return i }
        guard eq.count < 10 else { return nil }
        var b = EQBand(); b.type = type; b.freq = f; b.q = q; b.gainDb = 0; eq.append(b); return eq.count - 1
    }
    private func gain(_ type: String, _ lo: Double, _ hi: Double) -> Double {
        eq.first { $0.type == type && $0.freq >= lo && $0.freq <= hi && $0.enabled }?.gainDb ?? 0
    }
    /// dB, low shelf around 100 Hz
    var bass: Double {
        get { gain("lowshelf", 20, 300) }
        set { if let i = band("lowshelf", 20, 300, put: 100, q: 0.707) { eq[i].gainDb = newValue; eq[i].enabled = true; eqEnabled = true } }
    }
    /// dB, bell around 250 Hz (body of a voice)
    var warmth: Double {
        get { gain("bell", 150, 600) }
        set { if let i = band("bell", 150, 600, put: 250, q: 0.9) { eq[i].gainDb = newValue; eq[i].enabled = true; eqEnabled = true } }
    }
    /// dB, bell around 3 kHz (words easier to understand)
    var clarity: Double {
        get { gain("bell", 2000, 5000) }
        set { if let i = band("bell", 2000, 5000, put: 3000, q: 1) { eq[i].gainDb = newValue; eq[i].enabled = true; eqEnabled = true } }
    }
    /// 0...100: compressor from off to strong (threshold, ratio and make-up together)
    var evenLevel: Double {
        get { compressor.enabled ? min(100, max(0, (compressor.ratio - 1) / 0.05)) : 0 }
        set {
            let v = min(100, max(0, newValue))
            if v < 0.5 { compressor.enabled = false; compressor.ratio = 1; compressor.makeupDb = 0; return }
            compressor.enabled = true; compressor.ratio = 1 + v * 0.05; compressor.thresholdDb = -12 - v * 0.14
            compressor.kneeDb = 6; compressor.attackMs = 10; compressor.releaseMs = 120; compressor.makeupDb = (v * 0.07 * 10).rounded() / 10
        }
    }
    /// 0...100: noise gate from off to strong (how far the quiet parts between words are turned down)
    var lessNoise: Double {
        get { gate.enabled ? min(100, max(0, -gate.rangeDb / 0.4)) : 0 }
        set {
            let v = min(100, max(0, newValue))
            if v < 0.5 { gate.enabled = false; gate.rangeDb = 0; return }
            gate.enabled = true; gate.rangeDb = -v * 0.4; gate.thresholdDb = -50; gate.attackMs = 2; gate.releaseMs = 150
        }
    }
}

public extension AudioPresets {
    /// is preset p on this track (all its EQ bands there, its gate / compressor / limiter in place)?
    static func isOn(_ c: AudioChain, _ p: AudioChain) -> Bool {
        let bandsOn = p.eq.allSatisfy { b in c.eq.contains { $0.type == b.type && abs($0.freq - b.freq) < 0.5 && abs($0.gainDb - b.gainDb) < 0.05 && $0.enabled } }
        return bandsOn && (!p.gate.enabled || c.gate == p.gate) && (!p.compressor.enabled || c.compressor == p.compressor)
            && (!p.limiter.enabled || c.limiter == p.limiter)
    }
    /// takes preset p back off the track
    static func remove(_ base: AudioChain, _ p: AudioChain) -> AudioChain {
        var c = base
        for b in p.eq { if let i = c.eq.firstIndex(where: { $0.type == b.type && abs($0.freq - b.freq) < 0.5 && abs($0.gainDb - b.gainDb) < 0.05 }) { c.eq.remove(at: i) } }
        if p.gate.enabled && c.gate == p.gate { c.gate = GateParams() }
        if p.compressor.enabled && c.compressor == p.compressor { c.compressor = CompressorParams() }
        if p.limiter.enabled && c.limiter == p.limiter { c.limiter = LimiterParams() }
        c.outputGainDb -= p.outputGainDb
        if c.eq.isEmpty { c.eq = AudioChain.neutralBands }
        return c
    }
}
