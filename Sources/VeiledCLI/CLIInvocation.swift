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
                    return .output(name?.help ?? CommandName.rootHelp)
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
            throw CLIUsageError(message: "a command is required\n\n\(CommandName.rootHelp)")
        }

        let command = try name.command(optionEnabled: optionEnabled, path: path)
        return .execute(CLIInvocation(command: command, verbose: verbose))
    }

    private static func helpRequest(_ arguments: ArraySlice<String>) throws -> Self {
        guard let argument = arguments.first else {
            return .output(CommandName.rootHelp)
        }
        guard let name = CommandName(rawValue: argument) else {
            throw CLIUsageError(message: "unrecognized help topic '\(argument)'")
        }
        guard arguments.count == 1 else {
            let extra = arguments[arguments.index(after: arguments.startIndex)]
            throw CLIUsageError(message: "unexpected argument '\(extra)'")
        }
        return .output(name.help)
    }
}

struct CLIUsageError: Error {
    let message: String
}

private enum CommandName: String, CaseIterable {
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

    var synopsis: String {
        if let option {
            return "\(rawValue) [\(option.flag)]"
        }
        return takesPath ? "\(rawValue) <path>" : rawValue
    }

    private static let commonOptions = """
      --verbose       Show diagnostic output
      -h, --help      Print help
    """

    static var rootHelp: String {
        let commands = allCases.map { "  \($0.synopsis.padding(toLength: 20, withPad: " ", startingAt: 0))\($0.summary)" }
        return """
            Veiled CLI -- A macOS CLI to automatically exclude development artifacts from Time Machine backups

            Usage: veiled [--verbose] <command>

            Commands:
            \(commands.joined(separator: "\n"))

            Options:
            \(commonOptions)
              -V, --version   Print version
            """
    }

    var help: String {
        var lines = [
            summary,
            "",
            "Usage: veiled \(synopsis) [--verbose]",
            "",
            "Options:",
            Self.commonOptions,
        ]
        if let option {
            lines.append("  \(option.flag.padding(toLength: 16, withPad: " ", startingAt: 0))\(option.summary)")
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
