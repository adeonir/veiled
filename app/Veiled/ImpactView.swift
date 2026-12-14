import SwiftUI
import VeiledCore

/// The backup impact: the cached saved space, the count of folders out of backup,
/// and the three-color bar that splits the space across the largest folders.
struct ImpactView: View {
    @Environment(AppState.self) private var state

    /// The three greens of the distribution bar, from the largest share to the
    /// smallest.
    private static let colors: [Color] = [
        Color(red: 0x5F / 255, green: 0xD4 / 255, blue: 0x9A / 255),
        Color(red: 0x3F / 255, green: 0xA3 / 255, blue: 0x74 / 255),
        Color(red: 0x2E / 255, green: 0x7A / 255, blue: 0x57 / 255),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Space saved")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                if let savedBytes = state.impact.savedBytes {
                    Text(DiskSize.format(savedBytes))
                        .font(.system(size: 17, weight: .bold))
                }
            }

            Text("\(state.impact.folderCount) folders out of backup")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            if let segments = state.impact.segments, !segments.isEmpty {
                bar(segments)
                ForEach(Array(segments.enumerated()), id: \.element.id) { index, segment in
                    HStack {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(Self.colors[index % Self.colors.count])
                                .frame(width: 8, height: 8)
                            Text(segment.name)
                                .font(.system(size: 11, weight: .medium))
                        }
                        Spacer()
                        Text(DiskSize.format(segment.bytes))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .accessibilityIdentifier("impact.section")
    }

    private func bar(_ segments: [ImpactSegment]) -> some View {
        let total = segments.reduce(0) {
            $0.addingReportingOverflow($1.bytes).overflow ? UInt64.max : $0 + $1.bytes
        }
        return GeometryReader { geometry in
            HStack(spacing: 2) {
                ForEach(Array(segments.enumerated()), id: \.element.id) { index, segment in
                    let fraction = total == 0 ? 0 : Double(segment.bytes) / Double(total)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Self.colors[index % Self.colors.count])
                        .frame(width: max(geometry.size.width * fraction - 2, 4))
                }
            }
        }
        .frame(height: 8)
        .accessibilityIdentifier("impact.bar")
    }
}
