import Testing
@testable import VeiledCLI

struct TerminalStyleTests {
    @Test
    func terminalOutputColorsTheHeading() {
        let style = TerminalStyle(isTerminal: true, environment: ["TERM": "xterm-256color"])

        #expect(style.heading("Would exclude:") == "\u{1B}[1;33mWould exclude:\u{1B}[0m")
    }

    @Test(arguments: [
        (false, [:]),
        (true, ["NO_COLOR": "1"]),
        (true, ["TERM": "dumb"]),
    ] as [(Bool, [String: String])])
    func outputStaysPlainOutsideAColorTerminal(isTerminal: Bool, environment: [String: String]) {
        let style = TerminalStyle(isTerminal: isTerminal, environment: environment)

        #expect(style.heading("Would exclude:") == "Would exclude:")
    }

    @Test
    func helpColorsCommandsBlueAndArgumentsGray() {
        let style = TerminalStyle(isTerminal: true, environment: [:])
        let root = CommandName.rootHelp(style: style)

        #expect(root.contains("  \u{1B}[34mrun\u{1B}[0m \u{1B}[90m[--dry-run]\u{1B}[0m     Run a scan manually"))
        #expect(root.contains("  \u{1B}[34mlist\u{1B}[0m                List all paths"))
        #expect(CommandName.run.help(style: style).contains("  \u{1B}[90m--dry-run\u{1B}[0m       Show what would change"))
        #expect(!CommandName.rootHelp(style: .plain).contains("\u{1B}"))
    }

    @Test
    func anEmptyNoColorKeepsTheColors() {
        let style = TerminalStyle(isTerminal: true, environment: ["NO_COLOR": ""])

        #expect(style.command("list") == "\u{1B}[34mlist\u{1B}[0m")
    }
}
