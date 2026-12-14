import Foundation

/// Watches folders for changes and calls back once per event, on its own queue.
///
/// It detects the atomic writes the core makes — a temporary file created beside the
/// target and renamed over it — because both steps change the containing folder. An
/// in-place write to a file inside the folder changes no directory entry and is not
/// reported; the core never writes that way.
public final class DataChangeWatcher: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.veiled.datachange", qos: .utility)
    private let paths: [URL]
    private let onChange: @Sendable () -> Void
    private var sources: [DispatchSourceFileSystemObject] = []

    /// - Parameters:
    ///   - paths: the folders to watch.
    ///   - onChange: called on the watcher's queue for each detected change.
    public init(paths: [URL], onChange: @escaping @Sendable () -> Void) {
        self.paths = paths
        self.onChange = onChange
    }

    /// Opens each path and starts reporting changes. Paths that cannot be opened are skipped.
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

    /// Stops reporting and releases the watched paths.
    public func stop() {
        for source in sources {
            source.cancel()
        }
        sources = []
    }
}
