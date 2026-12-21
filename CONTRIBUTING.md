# Contributing

## Prerequisites

- macOS (Time Machine features are macOS-only)
- Xcode with a Swift 6 toolchain
- [lefthook](https://github.com/evilmartians/lefthook) for pre-commit hooks

## Setup

```bash
git clone https://github.com/adeonir/veiled.git
cd veiled
lefthook install
swift build
```

## Contributing

1. Fork the repository
2. Create a feature branch (`git checkout -b feat/my-feature`)
3. Make your changes and ensure all quality gates pass
4. Commit using [conventional commits](https://www.conventionalcommits.org/) (e.g. `feat:`, `fix:`, `refactor:`)
5. Push to your fork and open a pull request against `main`

## Running

The Swift package is at the repository root; run the `swift` commands below from there.

```bash
swift run veiled -- <command>       # Run in debug mode
swift build -c release --product veiled   # Release build of the CLI
```

## Tests

```bash
swift test                        # All package tests
swift test --filter <SuiteName>   # One test suite by name
xcodebuild test -project App/Veiled.xcodeproj -scheme VeiledApp -destination 'platform=macOS' -only-testing:VeiledTests   # App unit tests
```

## Quality Gates

These run automatically on every commit via lefthook:

```bash
swift build                 # Build the package
swift test                  # Package tests
xcodebuild build -project App/Veiled.xcodeproj -scheme VeiledApp -destination 'platform=macOS,arch=arm64' -quiet   # Build the app
```

## Code Style

- Swift 6 (`swift-tools-version: 6.0` in `Package.swift`)
- 4 spaces for Swift and files under `scripts/`, 2 spaces for everything else (see `.editorconfig`)
- Tests use a temporary folder in place of `~/.config/veiled`: CLI tests set `VEILED_CONFIG_DIR`, and core tests pass the folder to `CoreStore`
- Command functions throw. `main.swift` writes the error to stderr with an `error:` prefix
- Warnings go to stderr with a `warning:` prefix, and `--verbose` diagnostics with a `verbose:` prefix
