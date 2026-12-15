import SwiftUI
import VeiledCore

/// The backup impact: the cached saved space, the count of folders out of backup,
/// and the six-segment bar that splits the space across the five largest folders and the rest.
struct ImpactView: View {
    @Environment(AppState.self) private var state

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
                ImpactBar(segments: segments, identifier: "impact.bar")
                ForEach(Array(segments.enumerated()), id: \.element.id) { index, segment in
                    HStack {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(ImpactBar.color(at: index, for: segment))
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
}

/// The segmented bar of the backup impact: one rounded segment per folder group,
/// sized by its bytes, in the meter palette. The popover and the Overview draw
/// the same data through it.
struct ImpactBar: View {
    let segments: [ImpactSegment]
    let identifier: String

    /// The meter color of a segment: the palette in order, gray for the grouped
    /// folders.
    static func color(at index: Int, for segment: ImpactSegment) -> Color {
        segment.isOther ? Palette.meterOther : Palette.meter[min(index, Palette.meter.count - 1)]
    }

    var body: some View {
        let total = segments.reduce(0) {
            $0.addingReportingOverflow($1.bytes).overflow ? UInt64.max : $0 + $1.bytes
        }
        return GeometryReader { geometry in
            HStack(spacing: 2) {
                ForEach(Array(segments.enumerated()), id: \.element.id) { index, segment in
                    let fraction = total == 0 ? 0 : Double(segment.bytes) / Double(total)
                    Rectangle()
                        .fill(Self.color(at: index, for: segment))
                        .frame(width: max(geometry.size.width * fraction - 2, 4))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .frame(height: 8)
        .accessibilityIdentifier(identifier)
    }
}
