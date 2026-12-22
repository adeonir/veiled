import Darwin
import Foundation

/// Colors for the headings, commands, and arguments that the CLI prints to a terminal. Output that goes to
/// a pipe or a file stays plain, so scripts read the same text as before.
struct TerminalStyle {
    static let standardOutput = TerminalStyle(
        isTerminal: isatty(STDOUT_FILENO) == 1,
        environment: ProcessInfo.processInfo.environment
    )

    static let plain = TerminalStyle(isTerminal: false, environment: [:])

    private let isEnabled: Bool

    init(isTerminal: Bool, environment: [String: String]) {
        let noColor = environment["NO_COLOR"].map { !$0.isEmpty } ?? false
        isEnabled = isTerminal && !noColor && environment["TERM"] != "dumb"
    }

    func heading(_ text: String) -> String {
        paint(text, code: "1;33")
    }

    func command(_ text: String) -> String {
        paint(text, code: "34")
    }

    func argument(_ text: String) -> String {
        paint(text, code: "90")
    }

    private func paint(_ text: String, code: String) -> String {
        isEnabled && !text.isEmpty ? "\u{1B}[\(code)m\(text)\u{1B}[0m" : text
    }
}
