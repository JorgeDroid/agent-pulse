import Foundation
import os

// MARK: - PulseLogger

struct PulseLogger {
    static let subsystem = "com.agent.pulse"

    enum Category: String {
        case monitoring = "Monitoring"
        case parse = "Parse"
        case state = "State"
        case terminal = "Terminal"
        case ui = "UI"
        case error = "Error"
        case antigravity = "Antigravity"
        case opencode = "OpenCode"
        case terminalProbe = "TerminalProbe"
    }

    private static func logger(for category: Category) -> os.Logger {
        os.Logger(subsystem: subsystem, category: category.rawValue)
    }

    static func debug(_ message: String, category: Category = .ui) {
        #if DEBUG
        logger(for: category).debug("\(message)")
        #endif
    }

    static func info(_ message: String, category: Category = .ui) {
        logger(for: category).info("\(message)")
    }

    static func warning(_ message: String, category: Category = .ui) {
        logger(for: category).warning("⚠️  \(message)")
    }

    static func error(_ message: String, category: Category = .error, error: Error? = nil) {
        let msg = error != nil ? "\(message): \(error!)" : message
        logger(for: category).error("❌ \(msg)")
    }
}

// MARK: - PulseMetrics

struct PulseMetrics {
    private static var counters: [String: Int] = [:]
    private static var timers: [String: [Double]] = [:]
    private static var gauges: [String: Double] = [:]
    private static let lock = NSLock()

    // Counters
    static func increment(_ key: String, by: Int = 1) {
        lock.lock()
        defer { lock.unlock() }
        counters[key, default: 0] += by
        PulseLogger.debug("Counter \(key) = \(counters[key] ?? 0)", category: .monitoring)
    }

    // Timers
    static func recordTimer(_ key: String, duration: TimeInterval) {
        lock.lock()
        defer { lock.unlock() }
        timers[key, default: []].append(duration)
        let avg = (timers[key] ?? []).reduce(0, +) / Double((timers[key] ?? []).count)
        PulseLogger.debug("Timer \(key) = \(String(format: "%.2f", duration))ms (avg: \(String(format: "%.2f", avg * 1000))ms)", category: .monitoring)
    }

    // Gauges
    static func setGauge(_ key: String, value: Double) {
        lock.lock()
        defer { lock.unlock() }
        gauges[key] = value
        PulseLogger.debug("Gauge \(key) = \(value)", category: .monitoring)
    }

    // Snapshots
    static func snapshot() -> [String: Any] {
        lock.lock()
        defer { lock.unlock() }
        return [
            "counters": counters,
            "gauges": gauges,
            "timers": timers.mapValues { $0.reduce(0, +) / Double($0.count) }
        ]
    }
}

// MARK: - PulseTrace

struct PulseTrace {
    private static var spans: [String: Date] = [:]
    private static let lock = NSLock()

    static func start(_ spanName: String) {
        lock.lock()
        defer { lock.unlock() }
        spans[spanName] = Date()
        PulseLogger.debug("Trace START: \(spanName)", category: .monitoring)
    }

    static func end(_ spanName: String) {
        lock.lock()
        defer { lock.unlock() }
        guard let startTime = spans.removeValue(forKey: spanName) else {
            PulseLogger.warning("Trace END without START: \(spanName)", category: .monitoring)
            return
        }
        let duration = Date().timeIntervalSince(startTime) * 1000 // ms
        PulseLogger.info("Trace END: \(spanName) (\(String(format: "%.2f", duration))ms)", category: .monitoring)
        PulseMetrics.recordTimer(spanName, duration: duration / 1000)
    }
}
