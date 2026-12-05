import Foundation

/// Work that blocks a thread (AVAssetReader.copyNextSampleBuffer loops) must not run on Swift's shared task threads:
/// there are only a few of them, and when a big project starts a waveform read for every sound file they all get stuck
/// waiting, so export, render_frame and analyze_audio (which need those threads to carry on) hang for ever.
/// These run the blocking part on plain dispatch threads and hand the result back.
public enum Blocking {
    private static let queue = DispatchQueue(label: "cutgenie.blocking", qos: .userInitiated, attributes: .concurrent)
    /// waveforms are many and not urgent: at most two at a time, so they never crowd out export or playback
    static let background: OperationQueue = {
        let q = OperationQueue(); q.name = "cutgenie.waveforms"; q.maxConcurrentOperationCount = 2; q.qualityOfService = .utility
        return q
    }()

    public static func run<T>(_ body: @escaping () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { (k: CheckedContinuation<T, Error>) in
            queue.async { k.resume(with: Result { try body() }) }
        }
    }

    static func runBackground<T>(_ body: @escaping () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { (k: CheckedContinuation<T, Error>) in
            background.addOperation { k.resume(with: Result { try body() }) }
        }
    }
}
