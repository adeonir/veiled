import SwiftUI
import VeiledCore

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
                            RoundedRectangle(cornerRadius: 2)
                                .fill(ImpactBar.color(at: index, for: segment))
                                .frame(width: 8, height: 8)
                            Text(segment.name)
                                .font(.system(size: 11))
                        }
                        Spacer()
                        Text(DiskSize.format(segment.bytes))
                        .font(.system(size: 11, weight: .semibold))
                    }
                }
            }
        }
        .accessibilityIdentifier("impact.section")
    }
}

struct ImpactBar: View {
    let segments: [ImpactSegment]
    let identifier: String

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
