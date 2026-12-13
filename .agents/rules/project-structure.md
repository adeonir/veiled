## Repository Layout

**Impact: MEDIUM**

Keep the Swift package at the repository root: `Package.swift`, each target's sources in `Sources/<Target>/`, and each test target in `Tests/<Target>Tests/`. Put the SwiftUI app's Xcode project in `App/`. Never create a `Packages/` folder or a second `Package.swift`; a new executable or library is one more target in the root manifest.

### Principles

- Swift code outside the app interface belongs to a target of the root package, never to the Xcode project.
- The app consumes the root package as a local package dependency.
- Run `swift` commands from the repository root.

**Incorrect:**

```text
Packages/VeiledCLI/Package.swift
Packages/VeiledCLI/Sources/VeiledCLI/main.swift
```

**Correct:**

```text
Package.swift
Sources/VeiledCLI/main.swift
```

## Swift Target Naming

**Impact: MEDIUM**

Prefix every Swift target with `Veiled`: `VeiledCore` for the shared library, `VeiledCLI` for the command line tool, and `VeiledAgent` for the scheduled agent. Name each test target after the target it covers with a `Tests` suffix, such as `VeiledCoreTests`. Set the CLI's executable product name to `veiled`, so the command in PATH stays `veiled` while the target keeps the prefix.

**Incorrect:**

```swift
.executableTarget(name: "veiled", dependencies: ["Core"])
```

**Correct:**

```swift
.executableTarget(name: "VeiledCLI", dependencies: ["VeiledCore"])
```

Reference: [Swift Package Manager: PackageDescription](https://docs.swift.org/package-manager/PackageDescription/PackageDescription.html)
