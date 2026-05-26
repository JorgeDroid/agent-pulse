import SwiftUI

struct ActivityTimelineView: View {
    let agent: Agent
    @EnvironmentObject var logMonitor: ClaudeLogMonitor
    @State private var filterType: TimelineFilter = .all

    enum TimelineFilter: String, CaseIterable {
        case all = "All"
        case thinking = "Thinking"
        case actions = "Actions"
        case results = "Results"
    }

    var events: [TimelineEvent] {
        agent.timelineEvents
    }

    var filteredEvents: [TimelineEvent] {
        events.filter { event in
            switch filterType {
            case .all:
                return true
            case .thinking:
                return event.type == .thinking || event.type == .system
            case .actions:
                return event.type == .action || event.type == .approval
            case .results:
                return event.type == .result
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header / Filters
            HStack(spacing: PulseSpacing.s2) {
                Text("Activity Timeline")
                    .font(PulseFont.h2)
                    .foregroundStyle(PulseColor.text)

                Button(action: {
                    SessionExporter.exportSession(for: agent, logMonitor: logMonitor)
                }) {
                    Image(systemName: "square.and.arrow.up")
                        .foregroundStyle(PulseColor.streaming)
                        .font(.system(size: 13, weight: .medium))
                }
                .buttonStyle(.plain)
                .help("Export Agent Session")

                Spacer()

                // Filter pills
                HStack(spacing: 4) {
                    ForEach(TimelineFilter.allCases, id: \.self) { filter in
                        Button(action: {
                            withAnimation(PulseMotion.easeFast) {
                                filterType = filter
                            }
                        }) {
                            Text(filter.rawValue)
                                .font(PulseFont.meta)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(filterType == filter ? PulseColor.streaming : Color.clear)
                                .foregroundStyle(filterType == filter ? Color.black : PulseColor.text3)
                                .cornerRadius(PulseRadius.sm)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2)
                .background(PulseColor.glass3.opacity(0.3))
                .cornerRadius(PulseRadius.sm)
            }
            .padding(.horizontal, PulseSpacing.s4)
            .padding(.vertical, PulseSpacing.s3)
            .background(PulseColor.glass1)
            
            Divider().background(PulseColor.divider)

            if filteredEvents.isEmpty {
                VStack(spacing: PulseSpacing.s3) {
                    Spacer()
                    Image(systemName: "clock")
                        .font(.system(size: 24))
                        .foregroundStyle(PulseColor.text4)
                    Text("No Activity Logged")
                        .font(PulseFont.body)
                        .foregroundStyle(PulseColor.text3)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(filteredEvents.enumerated()), id: \.element.id) { index, event in
                            TimelineRow(
                                event: event,
                                isFirst: index == 0,
                                isLast: index == filteredEvents.count - 1
                            )
                        }
                    }
                    .padding(.vertical, PulseSpacing.s4)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PulseColor.glass2.opacity(0.3))
    }
}

struct TimelineRow: View {
    let event: TimelineEvent
    let isFirst: Bool
    let isLast: Bool
    @State private var isHovered = false
    @State private var isExpanded = false

    var body: some View {
        HStack(alignment: .top, spacing: PulseSpacing.s3) {
            // Timeline graphic (indicator, line connector)
            VStack(spacing: 0) {
                // Top line
                if !isFirst {
                    Rectangle()
                        .fill(PulseColor.hairline)
                        .frame(width: 2)
                        .frame(height: 12)
                } else {
                    Color.clear.frame(height: 12)
                }

                // Node Indicator
                Circle()
                    .fill(nodeColor.opacity(0.2))
                    .frame(width: 20, height: 20)
                    .overlay(
                        Image(systemName: iconName)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(nodeColor)
                    )

                // Bottom line
                if !isLast {
                    Rectangle()
                        .fill(PulseColor.hairline)
                        .frame(width: 2)
                } else {
                    Spacer()
                }
            }
            .frame(width: 24)

            // Content Panel
            VStack(alignment: .leading, spacing: PulseSpacing.s1) {
                // Header (Title, Timestamp)
                HStack(alignment: .firstTextBaseline, spacing: PulseSpacing.s2) {
                    Text(event.title)
                        .font(PulseFont.body)
                        .fontWeight(.semibold)
                        .foregroundStyle(PulseColor.text)

                    Spacer()

                    Text(timeFormatter.string(from: event.timestamp))
                        .font(PulseFont.meta)
                        .foregroundStyle(PulseColor.text3)
                }

                // Detail content block
                if let detail = event.detail, !detail.isEmpty {
                    VStack(alignment: .leading, spacing: PulseSpacing.s2) {
                        Text(detail)
                            .font(event.type == .thinking ? PulseFont.body : PulseFont.code)
                            .lineLimit(isExpanded ? nil : 3)
                            .foregroundStyle(event.type == .thinking ? PulseColor.text2 : PulseColor.text3)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(PulseSpacing.s2)
                            .background(PulseColor.glass3.opacity(0.4))
                            .cornerRadius(PulseRadius.sm)
                            .overlay(
                                RoundedRectangle(cornerRadius: PulseRadius.sm)
                                    .strokeBorder(PulseColor.hairline, lineWidth: 0.5)
                            )
                        
                        if detail.count > 150 {
                            Button(action: {
                                withAnimation(PulseMotion.ease) {
                                    isExpanded.toggle()
                                }
                            }) {
                                Text(isExpanded ? "Collapse" : "Read More")
                                    .font(PulseFont.small)
                                    .foregroundStyle(PulseColor.streaming)
                            }
                            .buttonStyle(.plain)
                            .padding(.leading, 2)
                        }
                    }
                }
            }
            .padding(.bottom, PulseSpacing.s4)
        }
        .padding(.horizontal, PulseSpacing.s4)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
    }

    private var nodeColor: Color {
        switch event.type {
        case .thinking: return PulseColor.quiet
        case .action:   return PulseColor.streaming
        case .result:   return PulseColor.idle
        case .approval: return PulseColor.approval
        case .system:   return PulseColor.text3
        }
    }

    private var iconName: String {
        switch event.type {
        case .thinking: return "brain.head.profile"
        case .action:   return "play.fill"
        case .result:   return "checkmark.circle.fill"
        case .approval: return "exclamationmark.shield.fill"
        case .system:   return "info.circle.fill"
        }
    }

    private var timeFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }
}
