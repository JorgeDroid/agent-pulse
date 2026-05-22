import Foundation
import SwiftUI

struct Constants {
    // MARK: - Timers
    struct Timers {
        static let permissionDelay: TimeInterval = 5.0 // Seconds before marking "Needs Approval"
        static let textIdleDelay: TimeInterval = 5.0 // Seconds before marking "Idle"
        static let pollInterval: TimeInterval = 1.0 // Directory scan frequency
        static let hookCleanupInterval: TimeInterval = 300.0 // Auto-cleanup every 5 minutes
        static let hookTimeoutThreshold: TimeInterval = 60.0 // Remove flag files older than 1 minute
    }

    // MARK: - File I/O
    struct FileIO {
        static let tailReadSize = 8192 // Bytes (~8KB warm-start read)
        static let staleThreshold: TimeInterval = 300.0 // Files older than 5 min are stale
        static let monitoredRootPath = "~/.claude/projects"
        static let flagFilePath = "/tmp/claude-agent-monitor/approve.flag"
        static let tempDirPrefix = "/tmp/ClaudeSimulator-"
    }

    // MARK: - UI Dimensions
    struct UI {
        // Status Indicator
        static let statusDotSize: CGFloat = 12.0
        static let statusDotHaloSize: CGFloat = 24.0

        // Animations
        static let animationDurationActive: Double = 1.0
        static let animationDurationUrgent: Double = 0.6

        // Floating Panel
        static let floatingPanelWidth: CGFloat = 280.0
        static let floatingPanelBaseHeight: CGFloat = 240.0

        // Main Window (ContentView)
        static let mainWindowWidth: CGFloat = 300.0
        static let mainWindowHeightCollapsed: CGFloat = 400.0
        static let mainWindowHeightExpanded: CGFloat = 600.0

        // Terminal Panel
        static let terminalPanelHeight: CGFloat = 200.0

        // Command Preview
        static let commandPreviewHeightCollapsed: CGFloat = 120.0
        static let commandPreviewHeightExpanded: CGFloat = 300.0

        // Terminal Window (TerminalWindowView)
        static let terminalWindowMinWidth: CGFloat = 600.0
        static let terminalWindowMinHeight: CGFloat = 400.0

        // Corners
        static let roundedCornerRadius: CGFloat = 12.0
    }

    // MARK: - Paths
    struct Paths {
        static let expandedHomePath: String = {
            NSHomeDirectory()
        }()

        static let claudeMonitoredRoot: String = {
            expandedHomePath.appending("/.claude/projects")
        }()

        static let flagFileDirectory: String = {
            "/tmp/claude-agent-monitor"
        }()

        static let flagFilePath: String = {
            flagFileDirectory.appending("/approve.flag")
        }()
    }

    // MARK: - JSONL Parsing
    struct Parsing {
        static let maxRecordSize = 1_000_000 // 1MB max single JSONL record
        static let unknownToolPlaceholder = "Unknown Tool"
    }

    // MARK: - Simulator
    struct Simulator {
        static let baseDelaySeconds: TimeInterval = 0.5 // Playback base delay
        static let playbackSpeeds: [Double] = [0.5, 1.0, 2.0, 4.0]
        static let defaultPlaybackSpeed: Double = 1.0
    }

    // MARK: - Logging
    struct Logging {
        static let subsystem = "com.agent.pulse"
        static let enableDebugLogging = true
        #if DEBUG
        static let logLevel = "debug"
        #else
        static let logLevel = "info"
        #endif
    }
}
