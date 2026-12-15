import Foundation
import AVFoundation
import CoreImage
import Accelerate

/// Virtual stabilisation (Final Cut's Stabilization): the camera's shake is measured once per file, the camera path is
/// smoothed, and each frame is moved / turned by the difference and zoomed in a little so the moving edges stay hidden.
/// The measurement is kept in ~/Library/Application Support/Cutgenie/stabilize/ so it is only done once per file.
public struct StabPath: Codable, Sendable {
    public var fps: Double
    public var x: [Float]      // camera position per frame, as a fraction of the picture width (cumulative)
    public var y: [Float]      // same, fraction of the height
    public var r: [Float]      // camera turn per frame, radians (cumulative)
}

/// the corrections for one clip at one strength, ready for drawing
public final class StabCurve: @unchecked Sendable {
    let fps: Double, sourceIn: Double, speed: Double
    let dx: [Float], dy: [Float], dr: [Float]
    public let zoom: Double

    init(_ p: StabPath, amount: Double, sourceIn: Double, speed: Double) {
        fps = p.fps; self.sourceIn = sourceIn; self.speed = speed
        // smoothing window: up to about 1.5 s each side at full strength
        let rad = max(1, Int((amount * 1.5 * p.fps).rounded()))
        func smooth(_ a: [Float]) -> [Float] {
            guard a.count > 2 else { return a }
            // Gaussian-weighted average; the ends are mirrored so the first and last frames don't jump
            let sigma = Float(rad) / 2.5
            let w = (0...rad).map { exp(-Float($0 * $0) / (2 * sigma * sigma)) }
            var out = [Float](repeating: 0, count: a.count)
            for i in a.indices {
                var s: Float = 0, n: Float = 0
                for k in -rad...rad {
                    var j = i + k
                    if j < 0 { j = -j }; if j >= a.count { j = 2 * (a.count - 1) - j }
                    j = min(max(j, 0), a.count - 1)
                    s += a[j] * w[abs(k)]; n += w[abs(k)]
                }
                out[i] = s / n
            }
            return out
        }
        let sx = smooth(p.x), sy = smooth(p.y), sr = smooth(p.r)
        dx = zip(sx, p.x).map { $0 - $1 }; dy = zip(sy, p.y).map { $0 - $1 }; dr = zip(sr, p.r).map { $0 - $1 }
        // enough zoom to hide the largest shift (and the corners a turn uncovers), never more than 20 %
        let mx = Double(dx.map { abs($0) }.max() ?? 0), my = Double(dy.map { abs($0) }.max() ?? 0), mr = Double(dr.map { abs($0) }.max() ?? 0)
        zoom = min(1.2, 1 + 2 * max(mx, my) + 1.2 * mr)
    }

    /// the steadied picture at `local` seconds from the clip's start
    public func apply(_ img: CIImage, local: Double) -> CIImage {
        guard !dx.isEmpty else { return img }
        let src = sourceIn + local * speed
        let i = min(max(Int((src * fps).rounded()), 0), dx.count - 1)
        let e = img.extent
        let tx = CGFloat(dx[i]) * e.width, ty = CGFloat(dy[i]) * e.height, rot = CGFloat(dr[i]), k = CGFloat(zoom)
        let t = CGAffineTransform(translationX: -e.midX, y: -e.midY)
            .concatenating(CGAffineTransform(rotationAngle: rot))
            .concatenating(CGAffineTransform(translationX: tx, y: ty))
            .concatenating(CGAffineTransform(scaleX: k, y: k))
            .concatenating(CGAffineTransform(translationX: e.midX, y: e.midY))
        return img.clampedToExtent().transformed(by: t).cropped(to: e)
    }
}

public final class Stabilizer: @unchecked Sendable {
    public static let shared = Stabilizer()
    private let lock = NSLock()
    private var paths: [String: StabPath] = [:]
    @MainActor private var running: [String: Task<StabPath?, Never>] = [:]
    /// files being measured right now (the panel shows "Analysing…")
    @MainActor public private(set) var busy: Set<String> = []

    static var folder: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Cutgenie/stabilize")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    static func cacheFile(_ path: String) -> URL {
        let a = try? FileManager.default.attributesOfItem(atPath: path)
        let stamp = "v3|\(path)|\((a?[.size] as? Int) ?? 0)|\(((a?[.modificationDate] as? Date)?.timeIntervalSince1970) ?? 0)"
        var h: UInt64 = 1469598103934665603
        for b in stamp.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return folder.appendingPathComponent(String(h, radix: 16) + ".json")
    }

    /// the measured camera path, if it is ready (from memory or the cache folder)
    public func ready(_ path: String) -> StabPath? {
        lock.lock(); let m = paths[path]; lock.unlock()
        if let m { return m }
        if let d = try? Data(contentsOf: Self.cacheFile(path)), let p = try? JSONDecoder().decode(StabPath.self, from: d) {
            lock.lock(); paths[path] = p; lock.unlock(); return p
        }
        return nil
    }

    /// measure a file (once; later calls wait for the same work)
    @MainActor public func analyse(_ path: String) async -> StabPath? {
        if let p = ready(path) { return p }
        if let t = running[path] { return await t.value }
        busy.insert(path)
        let t = Task.detached(priority: .userInitiated) { Self.measure(path) }
        running[path] = t
        let p = await t.value
        running[path] = nil; busy.remove(path)
        if let p {
            lock.lock(); paths[path] = p; lock.unlock()
            if let d = try? JSONEncoder().encode(p) { try? d.write(to: Self.cacheFile(path)) }
        }
        return p
    }

    /// one 256×128 block of the picture, ready for comparing with the same block of the next frame (its spectrum)
    final class Block {
        static let W = 256, H = 128, lw: vDSP_Length = 8, lh: vDSP_Length = 7
        static let setup = vDSP_create_fftsetup(9, FFTRadix(kFFTRadix2))!
        static let hann: [Float] = {
            var w = [Float](repeating: 0, count: W * H)
            for y in 0..<H { for x in 0..<W {
                w[y * W + x] = (0.5 - 0.5 * cos(2 * .pi * Float(x) / Float(W - 1))) * (0.5 - 0.5 * cos(2 * .pi * Float(y) / Float(H - 1)))
            } }
            return w
        }()
        var re: [Float], im: [Float]
        /// x0, y0: top-left corner in the grey picture (rows go down)
        init(_ g: UnsafePointer<UInt8>, row: Int, x0: Int, y0: Int) {
            let n = Self.W * Self.H
            re = [Float](repeating: 0, count: n); im = [Float](repeating: 0, count: n)
            var mean: Float = 0
            for y in 0..<Self.H { for x in 0..<Self.W { let v = Float(g[(y0 + y) * row + x0 + x]); re[y * Self.W + x] = v; mean += v } }
            mean /= Float(n)
            for i in 0..<n { re[i] = (re[i] - mean) * Self.hann[i] }
            re.withUnsafeMutableBufferPointer { r in im.withUnsafeMutableBufferPointer { m in
                var z = DSPSplitComplex(realp: r.baseAddress!, imagp: m.baseAddress!)
                vDSP_fft2d_zip(Self.setup, &z, 1, 0, Self.lw, Self.lh, FFTDirection(kFFTDirection_Forward))
            } }
        }
        /// how far the picture inside moved from `a` to `b`, in pixels (x right, y up), and how sure (peak height)
        static func shift(_ a: Block, _ b: Block) -> (x: Float, y: Float, q: Float) {
            let n = W * H
            var re = [Float](repeating: 0, count: n), im = [Float](repeating: 0, count: n)
            for i in 0..<n {
                // b · conj(a), normalised: its inverse peaks at the movement from a to b
                let r = b.re[i] * a.re[i] + b.im[i] * a.im[i], m = b.im[i] * a.re[i] - b.re[i] * a.im[i]
                let mag = sqrt(r * r + m * m) + 1e-6
                re[i] = r / mag; im[i] = m / mag
            }
            re.withUnsafeMutableBufferPointer { r in im.withUnsafeMutableBufferPointer { m in
                var z = DSPSplitComplex(realp: r.baseAddress!, imagp: m.baseAddress!)
                vDSP_fft2d_zip(setup, &z, 1, 0, lw, lh, FFTDirection(kFFTDirection_Inverse))
            } }
            var best = 0
            for i in 0..<n where re[i] > re[best] { best = i }
            let bx = best % W, by = best / W
            func at(_ x: Int, _ y: Int) -> Float { re[((y + H) % H) * W + (x + W) % W] }
            // sub-pixel: a parabola through the peak and its neighbours
            // (Foroosh's estimate for phase correlation: exact for a pure shift, where the peak is a sampled sinc)
            func sub(_ l: Float, _ c: Float, _ r: Float) -> Float {
                if r >= l { let d = r / (r + c), e = r / (r - c); return max(0, min(0.5, abs(d) <= 1 && d >= 0 ? d : e)) }
                let d = l / (l + c), e = l / (l - c); return -max(0, min(0.5, abs(d) <= 1 && d >= 0 ? d : e))
            }
            var fx = Float(bx) + sub(at(bx - 1, by), at(bx, by), at(bx + 1, by))
            var fy = Float(by) + sub(at(bx, by - 1), at(bx, by), at(bx, by + 1))
            if fx > Float(W / 2) { fx -= Float(W) }
            if fy > Float(H / 2) { fy -= Float(H) }
            return (fx, -fy, re[best] / Float(n))
        }
    }

    /// the blocks one frame is compared by: left, right (for the shift and the turn) and top, bottom (for the turn)
    nonisolated static func blocks(_ pb: CVPixelBuffer) -> [Block]? {
        CVPixelBufferLockBaseAddress(pb, .readOnly); defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        let planar = CVPixelBufferIsPlanar(pb)
        guard let base = planar ? CVPixelBufferGetBaseAddressOfPlane(pb, 0) : CVPixelBufferGetBaseAddress(pb) else { return nil }
        let w = planar ? CVPixelBufferGetWidthOfPlane(pb, 0) : CVPixelBufferGetWidth(pb)
        let h = planar ? CVPixelBufferGetHeightOfPlane(pb, 0) : CVPixelBufferGetHeight(pb)
        let row = planar ? CVPixelBufferGetBytesPerRowOfPlane(pb, 0) : CVPixelBufferGetBytesPerRow(pb)
        guard w >= 512, h >= 288 else { return nil }
        let g = UnsafePointer(base.assumingMemoryBound(to: UInt8.self))
        let cx = w / 2, cy = h / 2
        return [Block(g, row: row, x0: cx - 256, y0: cy - 64), Block(g, row: row, x0: cx, y0: cy - 64),
                Block(g, row: row, x0: cx - 128, y0: cy - 136), Block(g, row: row, x0: cx - 128, y0: cy + 8)]
    }

    /// how the picture moved from one frame to the next, as fractions of the picture size, and the turn in radians
    nonisolated static func motion(_ a: [Block], _ b: [Block], w: Float, h: Float) -> (x: Float, y: Float, r: Float) {
        let l = Block.shift(a[0], b[0]), rt = Block.shift(a[1], b[1]), t = Block.shift(a[2], b[2]), bt = Block.shift(a[3], b[3])
        // a block with little detail in one direction (sky, a wall, stripes) can read that direction wrongly, so each
        // direction goes by the blocks that agree with the others (the median), and a turn is only read from a pair that agrees
        let bs = [l, rt, t, bt]
        func median(_ v: [Float]) -> Float { let s = v.sorted(); return (s[1] + s[2]) / 2 }
        let mx = median(bs.map { $0.x }), my = median(bs.map { $0.y })
        let okx = bs.map { abs($0.x - mx) < 0.6 && $0.q > 0.02 }, oky = bs.map { abs($0.y - my) < 0.6 && $0.q > 0.02 }
        // block centres are 256 px apart side to side and 144 px top to bottom
        var turns: [Float] = []
        if oky[0] && oky[1] { turns.append((rt.y - l.y) / 256) }
        if okx[2] && okx[3] { turns.append(-(t.x - bt.x) / 144) }
        var r: Float = turns.isEmpty ? 0 : turns.reduce(0, +) / Float(turns.count)
        if turns.count == 2 && abs(turns[0] - turns[1]) > 0.002 { r = 0 }     // they disagree: don't guess a turn
        if turns.count == 1 { r *= 0.5 }                                          // one witness only: be careful
        func mean(_ v: [Float], _ ok: [Bool]) -> Float {
            let k = zip(v, ok).filter { $0.1 }.map { $0.0 }; return k.isEmpty ? 0 : k.reduce(0, +) / Float(k.count)
        }
        // the shift at the picture's centre: left/right and top/bottom pairs are centred, so their average is
        var x = mean(bs.map { $0.x }, okx), y = mean(bs.map { $0.y }, oky)
        if bs.allSatisfy({ $0.q < 0.01 }) { return (0, 0, 0) }            // nothing to go by (black, a flash)
        x /= w; y /= h
        if abs(x) > 0.2 || abs(y) > 0.2 || abs(r) > 0.1 { return (0, 0, 0) }   // a cut, not shake
        return (x, y, r)
    }

    /// reads every frame at a small size and measures how far each one moved / turned from the one before
    nonisolated static func measure(_ path: String) -> StabPath? {
        let asset = AVURLAsset(url: URL(fileURLWithPath: path))
        let sem = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var track: AVAssetTrack?
        nonisolated(unsafe) var fps: Float = 30
        nonisolated(unsafe) var turn = CGAffineTransform.identity   // phones store portrait video lying down, with a turn to show it upright
        Task.detached {
            track = try? await asset.loadTracks(withMediaType: .video).first
            if let tr = track {
                fps = (try? await tr.load(.nominalFrameRate)) ?? 30
                turn = (try? await tr.load(.preferredTransform)) ?? .identity
            }
            sem.signal()
        }
        sem.wait()
        guard let tr = track, let reader = try? AVAssetReader(asset: asset) else { return nil }
        let out = AVAssetReaderTrackOutput(track: tr, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
            kCVPixelBufferWidthKey as String: 640, kCVPixelBufferHeightKey as String: 360])
        out.alwaysCopiesSampleData = true      // the previous frame is kept, so it must not be reused by the reader
        reader.add(out)
        guard reader.startReading() else { return nil }
        var xs: [Float] = [0], ys: [Float] = [0], rs: [Float] = [0]
        var prev: [Block]?
        while let sb = out.copyNextSampleBuffer() {
            guard let pb = CMSampleBufferGetImageBuffer(sb) else { continue }
            let w = Float(CVPixelBufferGetWidthOfPlane(pb, 0)), h = Float(CVPixelBufferGetHeightOfPlane(pb, 0))
            guard let cur = blocks(pb) else { continue }
            if let p = prev {
                let m = motion(p, cur, w: w, h: h)
                xs.append(xs.last! + m.x); ys.append(ys.last! + m.y); rs.append(rs.last! + m.r)
            }
            prev = cur
        }
        guard reader.status == .completed || xs.count > 1 else { return nil }
        // measured on the picture as stored; the clip is drawn turned upright, so turn the shake the same way
        // (fractions → pixels of the stored picture, through the turn, → fractions of the upright picture)
        let t = turn
        if abs(t.b) > 0.5 || abs(t.a + 1) < 0.01 || abs(t.d + 1) < 0.01 {
            let sw = Float(640), sh = Float(360)
            let up = CGRect(x: 0, y: 0, width: CGFloat(sw), height: CGFloat(sh)).applying(t)
            let uw = Float(abs(up.width)), uh = Float(abs(up.height))
            let mirror = t.a * t.d - t.b * t.c < 0
            for i in xs.indices {
                // y is up in the path, down in the transform's pixels
                let px = CGFloat(xs[i] * sw), py = CGFloat(-ys[i] * sh)
                let qx = t.a * px + t.c * py, qy = t.b * px + t.d * py
                xs[i] = Float(qx) / uw; ys[i] = -Float(qy) / uh
                if mirror { rs[i] = -rs[i] }
            }
        }
        return StabPath(fps: Double(fps), x: xs, y: ys, r: rs)
    }
}
