import Foundation

public enum Permissions {
    /// Full Disk Access can't be queried directly. Opening a TCC-protected file is the
    /// standard check: it fails with EPERM unless the app has been granted access.
    public static var hasFullDiskAccess: Bool {
        let candidates = [
            NSHomeDirectory() + "/Library/Application Support/com.apple.TCC/TCC.db",
            "/Library/Application Support/com.apple.TCC/TCC.db",
        ]
        for path in candidates {
            if let handle = FileHandle(forReadingAtPath: path) {
                try? handle.close()
                return true
            }
        }
        return false
    }

    public static let fullDiskAccessSettingsURL = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
    )!
}
