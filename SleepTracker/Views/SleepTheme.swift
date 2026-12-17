import SwiftUI

// MARK: - Sleep Quality

enum SleepQuality {
    case good, fair, poor

    static func from(score: Int) -> SleepQuality {
        if score >= 80 { return .good }
        if score >= 60 { return .fair }
        return .poor
    }

    var label: String {
        switch self {
        case .good: return "Good"
        case .fair: return "Fair"
        case .poor: return "Poor"
        }
    }

    var color: Color {
        switch self {
        case .good: return .green
        case .fair: return .orange
        case .poor: return .red
        }
    }

    var icon: String {
        switch self {
        case .good: return "checkmark.circle.fill"
        case .fair: return "minus.circle.fill"
        case .poor: return "exclamationmark.circle.fill"
        }
    }
}

// MARK: - Score Ring

struct ScoreRingView: View {
    let score: Int
    var size: CGFloat = 140

    private var quality: SleepQuality { .from(score: score) }
    private var progress: Double { Double(score) / 100.0 }

    var body: some View {
        ZStack {
            // Track
            Circle()
                .stroke(quality.color.opacity(0.15), lineWidth: lineWidth)

            // Fill
            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    quality.color,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.8), value: score)

            // Center content
            VStack(spacing: 2) {
                Text("\(score)")
                    .font(.system(size: size * 0.30, weight: .bold, design: .rounded))
                    .foregroundStyle(quality.color)
                Text(quality.label)
                    .font(.system(size: size * 0.13, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
    }

    private var lineWidth: CGFloat { size * 0.09 }
}

// MARK: - Score Breakdown Bar

struct ScoreBreakdownRow: View {
    let label: String
    let value: Int
    let maxValue: Int
    let color: Color

    private var fraction: Double { Double(value) / Double(maxValue) }

    var body: some View {
        HStack(spacing: 12) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(width: 80, alignment: .leading)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(color.opacity(0.15))
                    Capsule()
                        .fill(color)
                        .frame(width: geo.size.width * fraction)
                        .animation(.easeOut(duration: 0.6), value: value)
                }
            }
            .frame(height: 8)

            Text("\(value)")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.primary)
                .frame(width: 28, alignment: .trailing)
        }
    }
}

// MARK: - Metric Chip

struct MetricChip: View {
    let icon: String
    let title: String
    let value: String
    var color: Color = .primary

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(color)
            Text(value)
                .font(.system(.headline, design: .rounded))
                .foregroundStyle(.primary)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 12))
    }
}

// MARK: - Card Container

struct SleepCard<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .tracking(0.5)
            content()
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 16))
    }
}

// MARK: - Shimmer Effect

struct ShimmerModifier: ViewModifier {
    @State private var phase: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .overlay {
                GeometryReader { geo in
                    LinearGradient(
                        colors: [.clear, .white.opacity(0.3), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: geo.size.width * 0.6)
                    .offset(x: -geo.size.width * 0.3 + geo.size.width * 1.6 * phase)
                    .onAppear {
                        withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) {
                            phase = 1
                        }
                    }
                }
                .clipped()
            }
    }
}

extension View {
    func shimmering() -> some View {
        modifier(ShimmerModifier())
    }
}
