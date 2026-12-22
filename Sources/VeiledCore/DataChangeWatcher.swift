import Foundation

/// Watches folders for changes and calls back once per event, on its own queue. An
/// in-place write to a file inside the folder changes no directory entry and is not
/// reported; the core never writes that way.
public final class DataChangeWatcher {
    private let queue = DispatchQueue(label: "com.veiled.datachange", qos: .utility)
    private let paths: [URL]
    private let onChange: @Sendable () -> Void
    private var sources: [DispatchSourceFileSystemObject] = []

    public init(paths: [URL], onChange: @escaping @Sendable () -> Void) {
        self.paths = paths
        self.onChange = onChange
    }

    /// Paths that cannot be opened are skipped.
    public func start() {
        for path in paths {
            let descriptor = open(path.path, O_EVTONLY)
            guard descriptor >= 0 else { continue }
            let source = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: descriptor,
                eventMask: [.write, .delete, .rename, .extend, .revoke],
                queue: queue
            )
            source.setEventHandler(handler: onChange)
            source.setCancelHandler { close(descriptor) }
            source.resume()
            sources.append(source)
        }
    }

    public func stop() {
        for source in sources {
            source.cancel()
        }
        sources = []
    }
}
