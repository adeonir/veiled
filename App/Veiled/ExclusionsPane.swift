import AppKit
import SwiftUI
import VeiledCore

/// The exclusions pane: folders are added by the header's Add Folder, the table
/// footer's `+`, or by dragging from Finder, found by search, removed with `−` or
/// all at once. The pane footer carries the count and the last measurement with
/// an action to recalculate. The model is owned by the dashboard, whose header
/// adds folders.
struct ExclusionsPane: View {
    @Bindable var model: ExclusionsModel
    @State private var confirmingRemoveAll = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            searchField

            if model.failure != nil {
                StateCard(
                    eyebrow: "Exclusions",
                    headline: "Could not update \(model.failureFolder ?? "folder")",
                    detail: "The exclusion was not changed. Check that Veiled has Full Disk Access and try again.",
                    tone: .failure,
                    identifier: "exclusions.failure"
                ) {
                    HStack(spacing: 8) {
                        Button("Try Again") {
                            Task { await model.retryFailure() }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .controlSize(.small)
                        .accessibilityIdentifier("exclusions.retry")
                        Button("Cancel") {
                            model.dismissFailure()
                        }
                        .controlSize(.small)
                        .accessibilityIdentifier("exclusions.cancelFailure")
                    }
                }
            }

            if model.failure == nil || !model.entries.isEmpty {
                VStack(spacing: 0) {
                    content
                    Divider()
                    footer
                }
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                .overlay {
                    RoundedRectangle(cornerRadius: 8).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            dropArea
            actions
        }
        .task {
            await model.load()
        }
        .dropDestination(for: URL.self) { urls, _ in
            Task { await model.addDropped(urls.map(\.path)) }
            return true
        }
        .confirmationDialog("Remove all exclusions?", isPresented: $confirmingRemoveAll, titleVisibility: .visible) {
            Button("Remove All", role: .destructive) {
                Task { await model.removeAll() }
            }
            .accessibilityIdentifier("exclusions.confirmRemoveAll")
            Button("Cancel", role: .cancel) {}
                .accessibilityIdentifier("exclusions.cancelRemoveAll")
        } message: {
            let count = model.entries.count
            Text("The \(count) \(count == 1 ? "folder" : "folders") will be included in backups again.")
        }
        .alert("Veiled", isPresented: Binding(
            get: { model.alertText != nil },
            set: { if !$0 { model.dismissAlert() } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.alertText ?? "")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("exclusions.pane")
    }

    /// The search field: the magnifier and the query on the content background.
    private var searchField: some View {
        SearchField(placeholder: "Search by name or path", text: $model.query, identifier: "exclusions.search")
            // The view reaches past the 28 pt field by the width of the focus ring.
            .padding(-SearchFieldCell.ringWidth)
    }

    /// The table footer: the `+` and `−` controls.
    private var footer: some View {
        HStack(spacing: 8) {
            Button {
                FolderDialog.present { path in
                    Task { await model.add(path) }
                }
            } label: {
                Image(systemName: "plus")
            }
            .buttonStyle(.borderless)
            .help("Add a folder")
            .accessibilityLabel("Add")
            .accessibilityIdentifier("exclusions.plus")
            Button {
                Task { await model.removeSelected() }
            } label: {
                Image(systemName: "minus")
            }
            .buttonStyle(.borderless)
            .disabled(model.selection == nil)
            .help("Remove the selected exclusion")
            .accessibilityLabel("Remove")
            .accessibilityIdentifier("exclusions.minus")
            Spacer()
        }
        .padding(.horizontal, 12)
        .frame(height: 30)
    }

    /// The footer of the pane: the folder count, and the last measurement with
    /// its recalculation and Remove All.
    private var actions: some View {
        HStack(spacing: 12) {
            Text(model.countLabel)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("exclusions.count")
            Spacer()
            if let measuredAt = model.measuredAt {
                Text("Measured \(measuredAt.formatted(date: .abbreviated, time: .omitted)) at \(measuredAt.formatted(date: .omitted, time: .shortened))")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("exclusions.measured")
            } else {
                Text("Not measured")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("exclusions.unmeasured")
            }
            Button("Recalculate") {
                Task { await model.recalculate() }
            }
            .controlSize(.small)
            .disabled(model.entries.isEmpty)
            .accessibilityIdentifier("exclusions.recalculate")
            Button("Remove All") {
                confirmingRemoveAll = true
            }
            .controlSize(.small)
            .disabled(model.entries.isEmpty)
            .accessibilityIdentifier("exclusions.removeAll")
        }
    }

    /// The drop target for folders dragged from Finder.
    private var dropArea: some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.down.doc")
                .font(.system(size: 13))
                .foregroundStyle(Palette.accentSoft)
                .frame(width: 16, height: 16)
            Text("Drag a folder from Finder here")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 72)
        .background(Palette.groupFill, in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Palette.separatorStrong, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("exclusions.drop")
    }

    /// The table, or the state that explains why there is none: no folder
    /// excluded yet, or no folder matching the search.
    @ViewBuilder
    private var content: some View {
        if model.entries.isEmpty {
            stateText(
                headline: "No folders excluded",
                detail: "Add a folder with + or drag one from Finder.",
                identifier: "exclusions.empty"
            )
        } else if model.filtered.isEmpty {
            stateText(
                headline: "No Results for \(model.query.trimmingCharacters(in: .whitespaces))",
                detail: "Check the spelling or try a new search.",
                identifier: "exclusions.noMatch"
            )
        } else {
            table
        }
    }

    private func stateText(headline: String, detail: String, identifier: String) -> some View {
        VStack(spacing: 4) {
            Text(headline)
                .font(.system(size: 17, weight: .bold))
            Text(detail)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    private var table: some View {
        Table(model.filtered, selection: $model.selection) {
            TableColumn("Folder") { entry in
                HStack(spacing: 6) {
                    Image(systemName: "folder")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .frame(width: 14, height: 14)
                    Text(entry.name)
                        .font(.system(size: 13))
                        .lineLimit(1)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(entry.path)
            }
            TableColumn("Path") { entry in
                Text(entry.path)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            TableColumn("Space saved") { entry in
                Text(model.sizes[entry.path].map(DiskSize.format) ?? "")
                    .font(.system(size: 13).monospacedDigit())
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .accessibilityIdentifier("exclusions.size")
            }
            .width(min: 90, ideal: 104, max: 140)
            .alignment(.trailing)
        }
        .tableStyle(.inset(alternatesRowBackgrounds: true))
    }
}

/// The folder selection dialog shared by the content header's Add Folder and the
/// footer's `+`.
@MainActor
enum FolderDialog {
    static func present(onChoose: @escaping (String) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.message = "Choose a folder to keep out of backups"
        panel.directoryURL = URL(fileURLWithPath: dialogDirectory)
        guard let window = NSApp.keyWindow ?? NSApp.windows.first(where: \.isVisible) else { return }
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let url = panel.url else { return }
            onChoose(url.path)
        }
    }

    /// The folder the panel opens at: the home folder, or the folder
    /// `VEILED_OPEN_PANEL_DIR` pins for UI tests, which cannot navigate the panel.
    private static var dialogDirectory: String {
        ProcessInfo.processInfo.environment["VEILED_OPEN_PANEL_DIR"] ?? NSHomeDirectory()
    }
}

/// A search field drawn as the design draws it: the magnifier and the query on the
/// content background inside a hairline, with the violet ring outside it while
/// the field has focus.
private struct SearchField: NSViewRepresentable {
    let placeholder: String
    @Binding var text: String
    let identifier: String

    func makeNSView(context: Context) -> NSTextField {
        let field = FocusTrackingField()
        field.cell = SearchFieldCell(textCell: "")
        field.isEditable = true
        field.isSelectable = true
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 13)
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.cell?.usesSingleLineMode = true
        field.placeholderAttributedString = NSAttributedString(string: placeholder, attributes: [
            .font: NSFont.systemFont(ofSize: 13),
            .foregroundColor: NSColor.secondaryLabelColor,
        ])
        field.setAccessibilityIdentifier(identifier)
        field.delegate = context.coordinator
        field.stringValue = text
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        if field.stringValue != text {
            field.stringValue = text
        }
    }

    /// The field takes the width it is offered and the height of the field with its ring,
    /// not the text field's own height.
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSTextField, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 240, height: 28 + 2 * SearchFieldCell.ringWidth)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        let text: Binding<String>

        init(text: Binding<String>) {
            self.text = text
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            text.wrappedValue = field.stringValue
        }
    }
}

/// Redraws when editing starts and ends, so the cell shows the ring only while
/// the field has focus.
private final class FocusTrackingField: NSTextField {
    /// SwiftUI lays the field out by its alignment rect; the text field's default
    /// insets would widen it past the blocks around it.
    override var alignmentRectInsets: NSEdgeInsets { NSEdgeInsets() }

    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        needsDisplay = true
        return became
    }

    override func textDidEndEditing(_ notification: Notification) {
        super.textDidEndEditing(notification)
        needsDisplay = true
    }
}

/// Draws the search field inside the room its view leaves for the ring: the
/// background, the hairline or, with focus, the violet ring, and the magnifier,
/// and places the text after the magnifier.
private final class SearchFieldCell: NSTextFieldCell {
    /// The width of the focus ring, which the view adds around the field.
    static let ringWidth: CGFloat = 3
    private static let radius: CGFloat = 6
    /// 12 of padding, the 16 pt magnifier, and 8 of gap before the text.
    private static let textInset: CGFloat = 36
    private static let icon = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)?
        .withSymbolConfiguration(
            NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
                .applying(NSImage.SymbolConfiguration(paletteColors: [.secondaryLabelColor])))

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView) {
        let field = cellFrame.insetBy(dx: Self.ringWidth, dy: Self.ringWidth)
        let outline = NSBezierPath(roundedRect: field, xRadius: Self.radius, yRadius: Self.radius)
        Palette.contentColor.setFill()
        outline.fill()
        if (controlView as? NSTextField)?.currentEditor() != nil {
            let ring = NSBezierPath(
                roundedRect: field.insetBy(dx: -Self.ringWidth / 2, dy: -Self.ringWidth / 2),
                xRadius: Self.radius + Self.ringWidth / 2, yRadius: Self.radius + Self.ringWidth / 2)
            ring.lineWidth = Self.ringWidth
            Palette.focusRingColor.setStroke()
            ring.stroke()
        } else {
            let hairline = NSBezierPath(
                roundedRect: field.insetBy(dx: 0.5, dy: 0.5), xRadius: Self.radius, yRadius: Self.radius)
            hairline.lineWidth = 1
            Palette.borderColor.setStroke()
            hairline.stroke()
        }
        if let icon = Self.icon {
            let origin = NSPoint(
                x: field.minX + 12 + (16 - icon.size.width) / 2,
                y: field.midY - icon.size.height / 2)
            icon.draw(
                in: NSRect(origin: origin, size: icon.size), from: .zero, operation: .sourceOver,
                fraction: 1, respectFlipped: true, hints: nil)
        }
        drawInterior(withFrame: cellFrame, in: controlView)
    }

    /// The editor that macOS lays over the field while it has focus paints no
    /// background, so the magnifier the cell draws stays visible.
    override func setUpFieldEditorAttributes(_ textObj: NSText) -> NSText {
        let editor = super.setUpFieldEditorAttributes(textObj)
        editor.drawsBackground = false
        (editor as? NSTextView)?.backgroundColor = .clear
        return editor
    }

    override func edit(
        withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, event: NSEvent?
    ) {
        super.edit(withFrame: drawingRect(forBounds: rect), in: controlView, editor: textObj, delegate: delegate, event: event)
    }

    override func select(
        withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, start selStart: Int,
        length selLength: Int
    ) {
        super.select(
            withFrame: drawingRect(forBounds: rect), in: controlView, editor: textObj, delegate: delegate,
            start: selStart, length: selLength)
    }

    override func drawingRect(forBounds rect: NSRect) -> NSRect {
        let field = rect.insetBy(dx: Self.ringWidth, dy: Self.ringWidth)
        let height = (font ?? .systemFont(ofSize: 13)).boundingRectForFont.height.rounded(.up)
        return NSRect(
            x: field.minX + Self.textInset,
            y: field.midY - height / 2,
            width: max(0, field.width - Self.textInset - 12),
            height: height)
    }
}
