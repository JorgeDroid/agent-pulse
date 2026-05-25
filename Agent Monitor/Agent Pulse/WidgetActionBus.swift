import Combine
import Foundation

/// User actions taken in the floating widget that anomaly rules want to correlate
/// with downstream effects. See .knowledge/modules/anomaly-detection.md.
enum WidgetAction {
    /// User clicked an agent in the widget to open its terminal.
    /// `expectedResume == false` means the click path did NOT route through the
    /// `claude --resume <sessionId>` branch — the `idle_click_skipped_resume` rule
    /// fires whenever the user clicks an idle agent and this is false.
    case openIdleAgent(agentId: String, expectedResume: Bool, reason: String)

    /// User clicked a specific approval option in the widget. Watched by
    /// `widget_click_not_reflected_in_terminal` rule.
    case approvalOption(agentId: String, label: String, payload: String)
}

/// Tiny Combine subject shared across the app. Widget click handlers `publish(...)`;
/// `AnomalyDetector` Category B rules subscribe.
///
/// Singleton because the publishers are scattered across SwiftUI views that don't
/// share a natural environment object root. Keeping it process-local is fine —
/// there's exactly one app instance.
final class WidgetActionBus {
    static let shared = WidgetActionBus()
    let publisher = PassthroughSubject<WidgetAction, Never>()
    private init() {}
    func publish(_ action: WidgetAction) {
        publisher.send(action)
    }
}
