import Foundation
import Testing
@testable import VeiledCore

@Suite struct PathLinkTests {
    private func makeDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// A link that the app did not create: same path, destination somewhere else.
    private func makeForeignLink(in directory: URL) throws {
        try FileManager.default.createSymbolicLink(
            atPath: directory.appendingPathComponent("veiled").path,
            withDestinationPath: "/somewhere/else"
        )
    }

    /// A login shell whose profile prints a greeting and sets `path` as its PATH,
    /// then runs the command it receives as its last argument.
    private func makeShell(in directory: URL, path: String) throws -> URL {
        let shell = directory.appending(path: "shell")
        let script = """
            #!/bin/sh
            echo "welcome"
            PATH='\(path)'
            export PATH
            for command; do :; done
            eval "$command"
            """
        try Data(script.utf8).write(to: shell)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: shell.path)
        return shell
    }

    /// The link's destination, nil when the link is absent; a dangling link still has one.
    private func destination(of link: PathLink) -> String? {
        try? FileManager.default.destinationOfSymbolicLink(atPath: link.linkURL.path)
    }

    @Test func activationCreatesTheLinkToTheProgram() throws {
        let directory = try makeDirectory()
        let program = directory.appendingPathComponent("bundle/Contents/MacOS/veiled")
        let link = PathLink(directory: directory, programURL: program, homebrewPrefixes: [])

        try link.activate()

        #expect(destination(of: link) == program.path)
    }

    @Test func activationWhenTheLinkIsAlreadyActiveLeavesItInPlace() throws {
        let directory = try makeDirectory()
        let program = directory.appendingPathComponent("bundle/Contents/MacOS/veiled")
        let link = PathLink(directory: directory, programURL: program, homebrewPrefixes: [])
        try link.activate()

        try link.activate()

        #expect(destination(of: link) == program.path)
    }

    @Test func activationWhenAnotherLinkOccupiesThePathFails() throws {
        let directory = try makeDirectory()
        try makeForeignLink(in: directory)
        let link = PathLink(directory: directory, programURL: directory.appendingPathComponent("bundle/Contents/MacOS/veiled"), homebrewPrefixes: [])

        #expect(throws: (any Error).self) { try link.activate() }
    }

    @Test func activationWhenTheCaskExposesTheCommandDoesNotDuplicateIt() throws {
        let directory = try makeDirectory()
        let prefix = directory.appendingPathComponent("homebrew")
        let cask = prefix.appendingPathComponent("Caskroom/veiled")
        try FileManager.default.createDirectory(at: cask, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(
            at: prefix.appendingPathComponent("bin"), withIntermediateDirectories: true)
        let program = directory.appendingPathComponent("bundle/Contents/MacOS/veiled")
        try FileManager.default.createSymbolicLink(
            at: prefix.appendingPathComponent("bin/veiled"), withDestinationURL: program)
        let link = PathLink(
            directory: directory,
            programURL: program,
            homebrewPrefixes: [prefix]
        )

        try link.activate()

        #expect(destination(of: link) == nil)
    }

    @Test func deactivationRemovesTheLink() throws {
        let directory = try makeDirectory()
        let link = PathLink(directory: directory, programURL: directory.appendingPathComponent("bundle/Contents/MacOS/veiled"))
        try link.activate()

        try link.deactivate()

        #expect(destination(of: link) == nil)
    }

    @Test func deactivationWithoutTheLinkChangesNothing() throws {
        let directory = try makeDirectory()
        let link = PathLink(directory: directory, programURL: directory.appendingPathComponent("bundle/Contents/MacOS/veiled"))

        try link.deactivate()

        #expect(destination(of: link) == nil)
    }

    @Test func deactivationKeepsALinkTheAppDidNotCreate() throws {
        let directory = try makeDirectory()
        try makeForeignLink(in: directory)
        let link = PathLink(directory: directory, programURL: directory.appendingPathComponent("bundle/Contents/MacOS/veiled"))

        try link.deactivate()

        #expect(destination(of: link) == "/somewhere/else")
    }

    @Test func deactivationKeepsTheLinkManagedByTheCask() throws {
        let directory = try makeDirectory()
        let prefix = directory.appendingPathComponent("homebrew")
        let linkDirectory = prefix.appendingPathComponent("bin")
        let cask = prefix.appendingPathComponent("Caskroom/veiled")
        try FileManager.default.createDirectory(at: cask, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: linkDirectory, withIntermediateDirectories: true)
        let program = directory.appendingPathComponent("bundle/Contents/MacOS/veiled")
        try FileManager.default.createSymbolicLink(
            at: linkDirectory.appendingPathComponent("veiled"), withDestinationURL: program)
        let link = PathLink(
            directory: linkDirectory,
            programURL: program,
            homebrewPrefixes: [prefix]
        )

        try link.deactivate()

        #expect(destination(of: link) == program.path)
    }

    @Test func reportsTheLinkActiveWhileItExists() throws {
        let directory = try makeDirectory()
        let link = PathLink(directory: directory, programURL: directory.appendingPathComponent("bundle/Contents/MacOS/veiled"), homebrewPrefixes: [])
        #expect(!link.isActive)

        try link.activate()
        #expect(link.isActive)

        try link.deactivate()
        #expect(!link.isActive)
    }

    @Test func reportsAnotherLinkAsInactive() throws {
        let directory = try makeDirectory()
        try makeForeignLink(in: directory)
        let link = PathLink(directory: directory, programURL: directory.appendingPathComponent("bundle/Contents/MacOS/veiled"))

        #expect(!link.isActive)
    }

    @Test func defaultDirectorySkipsAnUnwritableUsrLocalDirectory() throws {
        let root = try makeDirectory()
        let usrLocal = root.appending(path: "usr-local")
        let homebrew = root.appending(path: "homebrew")
        let home = root.appending(path: "home")
        let local = home.appending(path: ".local/bin")
        for directory in [usrLocal, homebrew, local] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: usrLocal.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: usrLocal.path) }

        let chosen = PathLink.resolveDefaultDirectory(
            environment: ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin"],
            loginShell: try makeShell(in: root, path: "\(homebrew.path):\(local.path)"),
            homeDirectory: home,
            programURL: root.appending(path: "bundle/Contents/MacOS/veiled"),
            systemDirectories: [usrLocal, homebrew]
        )

        #expect(chosen == homebrew)
    }

    @Test func defaultDirectorySkipsADirectoryHoldingAnotherCommand() throws {
        let root = try makeDirectory()
        let usrLocal = root.appending(path: "usr-local")
        let homebrew = root.appending(path: "homebrew")
        let home = root.appending(path: "home")
        let local = home.appending(path: ".local/bin")
        for directory in [usrLocal, homebrew, local] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: usrLocal.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: usrLocal.path) }
        try FileManager.default.createSymbolicLink(
            atPath: homebrew.appending(path: "veiled").path,
            withDestinationPath: "/somewhere/else"
        )

        let chosen = PathLink.resolveDefaultDirectory(
            environment: ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin"],
            loginShell: try makeShell(in: root, path: "\(homebrew.path):\(local.path)"),
            homeDirectory: home,
            programURL: root.appending(path: "bundle/Contents/MacOS/veiled"),
            systemDirectories: [usrLocal, homebrew]
        )

        #expect(chosen == local)
    }

    @Test func defaultDirectoryFollowsTheShellWhenTheProcessPathHoldsOnlySystemDirectories() throws {
        let root = try makeDirectory()
        let usrLocal = root.appending(path: "usr-local")
        let homebrew = root.appending(path: "homebrew")
        for directory in [usrLocal, homebrew] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: usrLocal.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: usrLocal.path) }

        let chosen = PathLink.resolveDefaultDirectory(
            environment: ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin"],
            loginShell: try makeShell(in: root, path: "\(homebrew.path):/usr/bin:/bin"),
            homeDirectory: root.appending(path: "home"),
            programURL: root.appending(path: "bundle/Contents/MacOS/veiled"),
            systemDirectories: [usrLocal, homebrew]
        )

        #expect(chosen == homebrew)
    }

    @Test(arguments: ["/bin/tcsh", "/bin/csh"])
    func theSearchPathOfACShellComesFromItsStartupFile(shell: String) throws {
        let home = try makeDirectory()
        try Data("setenv PATH /veiled-test/bin:/usr/bin:/bin\n".utf8).write(to: home.appending(path: ".tcshrc"))

        let searchPath = LoginShell.searchPath(
            shell: URL(fileURLWithPath: shell), environment: ["HOME": home.path, "PATH": "/usr/bin:/bin"])

        #expect(searchPath == "/veiled-test/bin:/usr/bin:/bin")
    }

    @Test func aShellThatDoesNotFinishReportsNoSearchPath() throws {
        let shell = try makeDirectory().appending(path: "shell")
        try Data("#!/bin/sh\nexec sleep 30\n".utf8).write(to: shell)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: shell.path)

        #expect(LoginShell.searchPath(shell: shell, environment: [:], timeout: 0.2) == nil)
    }
}
