import CoreServices
import Foundation
import UniformTypeIdentifiers

/// A big file the user owns: a video, disk image, archive or download.
public struct LargeFile: Identifiable, Hashable, Sendable {
    public var id: String { url.path }
    public let url: URL
    public let size: Int64
    public let modified: Date?
    /// From Spotlight (kMDItemLastUsedDate). Nil when the file was never opened or isn't indexed.
    public let lastOpened: Date?
    public let kind: String
    /// Stored in iCloud Drive: deleting removes it from every device.
    public let isInICloud: Bool

    public var name: String { url.lastPathComponent }
    public var lastUsedSortKey: Date { lastOpened ?? modified ?? .distantPast }

    public init(url: URL, size: Int64, modified: Date?, lastOpened: Date?, kind: String, isInICloud: Bool) {
        self.url = url
        self.size = size
        self.modified = modified
        self.lastOpened = lastOpened
        self.kind = kind
        self.isInICloud = isInICloud
    }
}

/// Large files are the one place Headroom looks inside your own folders, so they get their
/// own rules: a regular file inside your home folder, never in ~/Library, never in a hidden
/// folder, and never inside a package (an app, a Photos library, a Final Cut library…).
public struct LargeFileGuard: Sendable {
    public enum Violation: Error, Equatable, Sendable, CustomStringConvertible {
        case outsideHome, protectedLocation, hiddenFolder, insidePackage, notAFile

        public var description: String {
            switch self {
            case .outsideHome: "outside your home folder"
            case .protectedLocation: "protected location"
            case .hiddenFolder: "inside a hidden folder"
            case .insidePackage: "part of an app or library"
            case .notAFile: "not a regular file"
            }
        }
    }

    public let home: String
    private let systemGuard: PathGuard

    public init(home: String = NSHomeDirectory()) {
        self.home = PathGuard.canonical(home)
        self.systemGuard = PathGuard(
            denyPathPrefixes: ["/System", "/usr", "/bin", "/sbin", "/Library", "/Applications",
                               "~/Library", "~/Applications"],
            home: home)
    }

    public func validate(_ url: URL, mustExist: Bool = true) -> Violation? {
        let parent = PathGuard.canonical(url.deletingLastPathComponent().path)
        let path = parent + "/" + url.lastPathComponent
        guard path.lowercased().hasPrefix(home.lowercased() + "/") else { return .outsideHome }
        if systemGuard.isDenied(path) { return .protectedLocation }

        let relative = path.dropFirst(home.count + 1)
        if relative.split(separator: "/").contains(where: { $0.hasPrefix(".") }) { return .hiddenFolder }

        var directory = URL(fileURLWithPath: parent)
        while directory.path.count > home.count {
            if (try? directory.resourceValues(forKeys: [.isPackageKey]))?.isPackage == true { return .insidePackage }
            directory.deleteLastPathComponent()
        }

        if mustExist {
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
                  attributes[.type] as? FileAttributeType == .typeRegular else { return .notAFile }
        }
        return nil
    }
}

public struct LargeFileScanResult: Sendable {
    public let files: [LargeFile]
    /// Folders macOS didn't let us read (privacy prompts declined).
    public let deniedFolders: [String]
    public let duration: TimeInterval
}

public final class LargeFileScanner: @unchecked Sendable {
    public let home: URL
    public let minimumSize: Int64
    private let fileGuard: LargeFileGuard

    public init(minimumSize: Int64 = 100_000_000, home: URL = URL(fileURLWithPath: NSHomeDirectory())) {
        self.home = home
        self.minimumSize = minimumSize
        self.fileGuard = LargeFileGuard(home: home.path)
    }

    private final class DeniedBox: @unchecked Sendable { var paths: [String] = [] }

    /// Synchronous; call it off the main thread.
    public func scan() -> LargeFileScanResult {
        let start = Date()
        let keys: [URLResourceKey] = [
            .isDirectoryKey, .isRegularFileKey, .isPackageKey, .isSymbolicLinkKey,
            .totalFileAllocatedSizeKey, .fileAllocatedSizeKey,
            .contentModificationDateKey, .localizedTypeDescriptionKey, .isUbiquitousItemKey,
        ]
        let keySet = Set(keys)
        let denied = DeniedBox()
        let library = home.appendingPathComponent("Library").standardizedFileURL.path

        guard let enumerator = FileManager.default.enumerator(
            at: home, includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants],
            errorHandler: { url, error in
                let code = (error as NSError).code
                if code == NSFileReadNoPermissionError || code == Int(EPERM) || code == Int(EACCES) {
                    denied.paths.append(url.path)
                }
                return true
            }
        ) else {
            return LargeFileScanResult(files: [], deniedFolders: [], duration: 0)
        }

        var files: [LargeFile] = []
        for case let url as URL in enumerator {
            guard let values = try? url.resourceValues(forKeys: keySet) else { continue }
            if values.isDirectory == true {
                // App data, dependency folders and packages are never offered.
                if url.standardizedFileURL.path == library || url.lastPathComponent == "node_modules" || values.isPackage == true {
                    enumerator.skipDescendants()
                }
                continue
            }
            guard values.isRegularFile == true, values.isSymbolicLink != true else { continue }
            let size = Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
            guard size >= minimumSize, fileGuard.validate(url, mustExist: false) == nil else { continue }

            files.append(LargeFile(
                url: url, size: size,
                modified: values.contentModificationDate,
                lastOpened: Self.lastOpened(url),
                kind: values.localizedTypeDescription ?? UTType(filenameExtension: url.pathExtension)?.localizedDescription ?? "Document",
                isInICloud: values.isUbiquitousItem == true))
        }

        return LargeFileScanResult(
            files: files.sorted { $0.size > $1.size },
            deniedFolders: denied.paths,
            duration: Date().timeIntervalSince(start))
    }

    static func lastOpened(_ url: URL) -> Date? {
        guard let item = MDItemCreateWithURL(kCFAllocatorDefault, url as CFURL) else { return nil }
        return MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
    }
}
