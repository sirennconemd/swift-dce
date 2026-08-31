import Foundation
import IndexStoreDB

struct IndexData {
    let occurrencesByPath: [String: [SymbolOccurrence]]
}

struct IndexReader {
    func read(store: URL, package: LoadedPackage) throws -> IndexData {
        let library = try IndexStoreLibrary(dylibPath: libraryPath())
        let database = package.root.appendingPathComponent(".build/swift-dce-db")
        try? FileManager.default.removeItem(at: database)
        let index = try IndexStoreDB(
            storePath: store.path,
            databasePath: database.path,
            library: library,
            waitUntilDoneInitializing: true,
            enableOutOfDateFileWatching: false,
            listenToUnitEvents: true
        )
        var result: [String: [SymbolOccurrence]] = [:]
        for (file, _) in package.sourceFiles {
            result[file.path] = index.symbolOccurrences(inFilePath: file.path)
        }
        return IndexData(occurrencesByPath: result)
    }

    private func libraryPath() throws -> String {
        if let configured = ProcessInfo.processInfo.environment["INDEXSTORE_LIBRARY_PATH"],
           FileManager.default.fileExists(atPath: configured) {
            return configured
        }

        #if os(macOS)
        let which = try run("/usr/bin/xcrun", ["--find", "swift"])
        #else
        let which = try run("/usr/bin/env", ["which", "swift"])
        #endif
        guard which.status == 0 else { throw ScanError.message("could not locate the Swift toolchain") }
        let executable = URL(fileURLWithPath: String(decoding: which.output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
            .resolvingSymlinksInPath()
        let usr = executable.deletingLastPathComponent().deletingLastPathComponent()
        #if os(macOS)
        let candidates = [usr.appendingPathComponent("lib/libIndexStore.dylib")]
        #else
        let candidates = [
            usr.appendingPathComponent("lib/swift/host/libIndexStore.so"),
            usr.appendingPathComponent("lib/libIndexStore.so"),
            URL(fileURLWithPath: "/usr/lib/swift/host/libIndexStore.so"),
        ]
        #endif
        guard let path = candidates.first(where: { FileManager.default.fileExists(atPath: $0.path) }) else {
            throw ScanError.message("could not locate libIndexStore; set INDEXSTORE_LIBRARY_PATH")
        }
        return path.path
    }
}
