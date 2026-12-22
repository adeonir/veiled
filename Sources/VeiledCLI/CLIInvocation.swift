struct CLIInvocation {
    let command: CLICommand
    let verbose: Bool
}

enum CLIRequest {
    case output(String)
    case execute(CLIInvocation)

    static func parse(_ arguments: [String]) throws -> Self {
        var name: CommandName?
        var verbose = false
        var scopedVerbose = false
        var optionEnabled = false
        var path: String?
        var positionalOnly = false

        var remaining = arguments[...]
        while let argument = remaining.popFirst() {
            if !positionalOnly {
                switch argument {
                case "--":
                    positionalOnly = true
                    continue
                case "--verbose":
                    guard !scopedVerbose else {
                        throw CLIUsageError(message: "the argument '--verbose' cannot be used multiple times")
                    }
                    scopedVerbose = true
                    verbose = true
                    continue
                case "-h", "--help":
                    return .output(name?.help(style: .standardOutput) ?? CommandName.rootHelp(style: .standardOutput))
                case "--version" where name == nil, "-V" where name == nil:
                    return .output("veiled \(veiledVersion)")
                default:
                    if let option = name?.option, argument == option.flag, !optionEnabled {
                        optionEnabled = true
                        continue
                    }
                }
            }

            if name == nil {
                guard !positionalOnly else {
                    throw CLIUsageError(message: "unexpected argument '\(argument)'")
                }
                if argument == "help" {
                    return try helpRequest(remaining)
                }
                guard let command = CommandName(rawValue: argument) else {
                    throw CLIUsageError(message: "unrecognized command '\(argument)'")
                }
                name = command
                scopedVerbose = false
            } else if name?.takesPath == true, path == nil, positionalOnly || !argument.hasPrefix("-") || argument == "-" {
                path = argument
            } else {
                throw CLIUsageError(message: "unexpected argument '\(argument)'")
            }
        }

        guard let name else {
            throw CLIUsageError(message: "a command is required\n\n\(CommandName.rootHelp(style: .plain))")
        }

        let command = try name.command(optionEnabled: optionEnabled, path: path)
        return .execute(CLIInvocation(command: command, verbose: verbose))
    }

    private static func helpRequest(_ arguments: ArraySlice<String>) throws -> Self {
        guard let argument = arguments.first else {
            return .output(CommandName.rootHelp(style: .standardOutput))
        }
        guard let name = CommandName(rawValue: argument) else {
            throw CLIUsageError(message: "unrecognized help topic '\(argument)'")
        }
        guard arguments.count == 1 else {
            let extra = arguments[arguments.index(after: arguments.startIndex)]
            throw CLIUsageError(message: "unexpected argument '\(extra)'")
        }
        return .output(name.help(style: .standardOutput))
    }
}

struct CLIUsageError: Error {
    let message: String
}

enum CommandName: String, CaseIterable {
    case start, stop, run, list, reset, add, remove, status, update

    var summary: String {
        switch self {
        case .start: "Install binary and activate daemon"
        case .stop: "Deactivate daemon and remove plist"
        case .run: "Run a scan manually"
        case .list: "List all paths excluded by veiled"
        case .reset: "Remove all exclusions managed by veiled"
        case .add: "Add a directory to the custom exclusion list"
        case .remove: "Remove a directory from the exclusion list"
        case .status: "Show daemon state and exclusion stats"
        case .update: "Update veiled to the latest version"
        }
    }

    var takesPath: Bool {
        self == .add || self == .remove
    }

    var option: (flag: String, summary: String)? {
        switch self {
        case .run: ("--dry-run", "Show what would change without changing anything")
        case .reset: ("--yes", "Skip confirmation prompt")
        case .status: ("--refresh", "Recalculate saved space")
        default: nil
        }
    }

    private var parameter: String? {
        if let option { return "[\(option.flag)]" }
        return takesPath ? "<path>" : nil
    }

    private func synopsis(style: TerminalStyle, width: Int = 0) -> String {
        let plain = [rawValue, parameter].compactMap { $0 }.joined(separator: " ")
        let styled = [style.command(rawValue), parameter.map(style.argument)].compactMap { $0 }.joined(separator: " ")
        return styled + String(repeating: " ", count: max(0, width - plain.count))
    }

    private static func optionLine(_ flags: String, _ summary: String, style: TerminalStyle) -> String {
        "  \(style.argument(flags))\(String(repeating: " ", count: max(0, 16 - flags.count)))\(summary)"
    }

    private static func commonOptions(style: TerminalStyle) -> [String] {
        [
            optionLine("--verbose", "Show diagnostic output", style: style),
            optionLine("-h, --help", "Print help", style: style),
        ]
    }

    static func rootHelp(style: TerminalStyle) -> String {
        var lines = [
            "Veiled CLI -- A macOS CLI to automatically exclude development artifacts from Time Machine backups",
            "",
            "Usage: veiled \(style.argument("[--verbose]")) \(style.command("<command>"))",
            "",
            "Commands:",
        ]
        lines += allCases.map { "  \($0.synopsis(style: style, width: 20))\($0.summary)" }
        lines += ["", "Options:"]
        lines += commonOptions(style: style)
        lines.append(optionLine("-V, --version", "Print version", style: style))
        return lines.joined(separator: "\n")
    }

    func help(style: TerminalStyle) -> String {
        var lines = [
            summary,
            "",
            "Usage: veiled \(synopsis(style: style)) \(style.argument("[--verbose]"))",
            "",
            "Options:",
        ]
        lines += Self.commonOptions(style: style)
        if let option {
            lines.append(Self.optionLine(option.flag, option.summary, style: style))
        }
        return lines.joined(separator: "\n")
    }

    func command(optionEnabled: Bool, path: String?) throws -> CLICommand {
        switch self {
        case .start: return .start
        case .stop: return .stop
        case .run: return .run(dryRun: optionEnabled)
        case .list: return .list
        case .reset: return .reset(yes: optionEnabled)
        case .add, .remove:
            guard let path else {
                throw CLIUsageError(message: "\(rawValue) requires <path>")
            }
            return self == .add ? .add(path: path) : .remove(path: path)
        case .status: return .status(refresh: optionEnabled)
        case .update: return .update
        }
    }
}
