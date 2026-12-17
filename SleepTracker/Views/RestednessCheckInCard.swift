import SwiftUI
import SwiftData

struct RestednessCheckInCard: View {
    @Environment(\.modelContext) private var modelContext
    let record: SleepRecord

    private let labels = ["Not rested", "A little", "Okay", "Well rested", "Very rested"]

    var body: some View {
        SleepCard(title: "Morning Check-in") {
            Text("How rested did you feel after this night?")
                .font(.subheadline)

            HStack(spacing: 8) {
                ForEach(1...5, id: \.self) { rating in
                    Button {
                        record.restednessRating = rating
                        try? modelContext.save()
                    } label: {
                        Text("\(rating)")
                            .font(.headline.monospacedDigit())
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(
                                record.restednessRating == rating ? Color.indigo : Color(.tertiarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 12)
                            )
                            .foregroundStyle(record.restednessRating == rating ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(labels[rating - 1])
                    .accessibilityAddTraits(record.restednessRating == rating ? .isSelected : [])
                }
            }

            HStack {
                Text("Not rested")
                Spacer()
                Text("Very rested")
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            if record.restednessRating != nil {
                Label("Saved on this device", systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.green)
            }
        }
    }
}
