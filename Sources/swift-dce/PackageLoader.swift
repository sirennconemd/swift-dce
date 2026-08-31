import Foundation

struct CommandResult {
    let output: Data
    let status: Int32
}

@discardableResult
func run(_ executable: String, _ arguments: [String], directory: URL? = nil) throws -> CommandResult {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: executable)
    process.arguments = arguments
    process.currentDirectoryURL = directory

    let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    FileManager.default.createFile(atPath: temporary.path, contents: nil)
    let handle = try FileHandle(forWritingTo: temporary)
    process.standardOutput = handle
    process.standardError = handle
    defer {
        try? handle.close()
        try? FileManager.default.removeItem(at: temporary)
    }

    try process.run()
    process.waitUntilExit()
    try handle.synchronize()
    return CommandResult(output: try Data(contentsOf: temporary), status: process.terminationStatus)
}

struct LoadedPackage {
    let root: URL
    let targets: [PackageTarget]

    var sourceFiles: [(url: URL, target: PackageTarget)] {
        targets.flatMap { target in
            target.sources.compactMap {
                guard $0.hasSuffix(".swift") else { return nil }
                return (root.appendingPathComponent(target.path).appendingPathComponent($0).standardizedFileURL, target)
            }
        }
    }
}

struct PackageLoader {
    func load(at path: String) throws -> LoadedPackage {
        let root = URL(fileURLWithPath: path).standardizedFileURL
        guard FileManager.default.fileExists(atPath: root.appendingPathComponent("Package.swift").path) else {
            throw ScanError.message("no Package.swift found at \(root.path)")
        }
        let result = try run("/usr/bin/env", ["swift", "package", "--package-path", root.path, "describe", "--type", "json"])
        guard result.status == 0 else {
            throw ScanError.message(String(decoding: result.output, as: UTF8.self))
        }
        do {
            return LoadedPackage(root: root, targets: try JSONDecoder().decode(PackageDescription.self, from: result.output).targets)
        } catch {
            throw ScanError.message("could not read SwiftPM package description: \(error)")
        }
    }
}

struct BuildIndexer {
    func build(_ package: LoadedPackage) throws -> URL {
        let scratch = package.root.appendingPathComponent(".build/swift-dce-index")
        let result = try run("/usr/bin/env", [
            "swift", "build", "--package-path", package.root.path,
            "--scratch-path", scratch.path, "--enable-index-store", "--build-tests",
        ])
        guard result.status == 0 else {
            throw ScanError.message("swift build failed:\n" + String(decoding: result.output, as: UTF8.self))
        }
        guard let store = findStore(under: scratch) else {
            throw ScanError.message("swift build produced no index store under \(scratch.path)")
        }
        return store
    }

    private func findStore(under root: URL) -> URL? {
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return nil }

        var stores: [(URL, Date)] = []
        for case let url as URL in enumerator where url.lastPathComponent == "store" && url.deletingLastPathComponent().lastPathComponent == "index" {
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .isDirectoryKey])
            if values?.isDirectory == true { stores.append((url, values?.contentModificationDate ?? .distantPast)) }
        }
        return stores.max { $0.1 < $1.1 }?.0
    }
}
