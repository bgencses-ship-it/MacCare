import Foundation
import AppKit

enum SafeFileOps {
    static let homePath: String = NSHomeDirectory()

    static let allowedTrashRoots: [String] = [
        "\(homePath)/Library/Caches",
        "\(homePath)/Library/Logs",
        "\(homePath)/Library/Application Support",
        "\(homePath)/Library/Preferences",
        "\(homePath)/Library/Saved Application State",
        "\(homePath)/Library/HTTPStorages",
        "\(homePath)/Library/WebKit",
        "\(homePath)/Library/Containers",
        "\(homePath)/Library/Group Containers",
        "\(homePath)/Library/Developer/Xcode/DerivedData",
        "\(homePath)/Downloads",
        "\(homePath)/.npm",
        "\(homePath)/.cache",
        "\(homePath)/Applications",
        "/Applications"
    ]

    static let protectedHomeSubfolders: Set<String> = Set([
        "\(homePath)/Desktop",
        "\(homePath)/Documents",
        "\(homePath)/Downloads",
        "\(homePath)/Library",
        "\(homePath)/Applications",
        "\(homePath)/Movies",
        "\(homePath)/Music",
        "\(homePath)/Pictures",
        "\(homePath)/Public",
        "\(homePath)/.Trash",
        "\(homePath)/.ssh",
        "\(homePath)/.gnupg",
        "\(homePath)/Library/Mobile Documents",
        "\(homePath)/Library/Mobile Documents/com~apple~CloudDocs"
    ])

    static let forbiddenExact: Set<String> = Set([
        "/",
        homePath,
        "/Applications",
        "/Library",
        "/System",
        "/Users"
    ] + allowedTrashRoots + Array(protectedHomeSubfolders))

    static func validateTrashTarget(_ rawPath: String) -> (ok: Bool, resolved: String, reason: String?) {
        let resolved = URL(fileURLWithPath: rawPath).standardizedFileURL.path
        if forbiddenExact.contains(resolved) {
            return (false, resolved, "Protected root directory cannot be removed.")
        }
        if resolved.hasPrefix("/Applications/Utilities") {
            return (false, resolved, "macOS Utilities are protected.")
        }
        if resolved.hasPrefix("\(homePath)/.ssh/") || resolved.hasPrefix("\(homePath)/.gnupg/") {
            return (false, resolved, "Protected macOS folder cannot be removed from here.")
        }
        // Allow user-owned files/folders anywhere under $HOME (including items inside ~/.Trash, except protected exact roots) or /Applications/*.app
        let underHome = resolved.hasPrefix(homePath + "/")
        let underApps = resolved.hasPrefix("/Applications/")
        if !underHome && !underApps {
            return (false, resolved, "Path is outside safe user directories.")
        }
        return (true, resolved, nil)
    }

    static func measurePath(_ targetPath: String, maxEntries: Int = 8000, maxDepth: Int = 8) -> (bytes: UInt64, fileCount: Int, truncated: Bool) {
        let fm = FileManager.default
        let url = URL(fileURLWithPath: targetPath)
        guard let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey, .isRegularFileKey, .fileSizeKey]) else {
            return (0, 0, false)
        }
        if values.isSymbolicLink == true {
            return (0, 0, false)
        }
        if values.isRegularFile == true {
            return (UInt64(max(0, values.fileSize ?? 0)), 1, false)
        }
        guard values.isDirectory == true else {
            return (0, 0, false)
        }

        var totalBytes: UInt64 = 0
        var count = 0
        var truncated = false
        let baseDepth = url.pathComponents.count

        let keys: [URLResourceKey] = [.isSymbolicLinkKey, .isRegularFileKey, .isDirectoryKey, .fileSizeKey]
        guard let enumerator = fm.enumerator(at: url, includingPropertiesForKeys: keys, options: [.skipsPackageDescendants]) else {
            return (0, 0, false)
        }

        for case let itemURL as URL in enumerator {
            if count >= maxEntries {
                truncated = true
                break
            }
            if itemURL.pathComponents.count - baseDepth > maxDepth {
                enumerator.skipDescendants()
                truncated = true
                continue
            }
            guard let rv = try? itemURL.resourceValues(forKeys: Set(keys)) else { continue }
            if rv.isSymbolicLink == true {
                enumerator.skipDescendants()
                continue
            }
            if rv.isRegularFile == true {
                totalBytes &+= UInt64(max(0, rv.fileSize ?? 0))
                count += 1
            }
        }

        // For .app bundles (packages), walk inside without skipping package descendants
        if targetPath.hasSuffix(".app") {
            totalBytes = 0
            count = 0
            truncated = false
            if let pkgEnum = fm.enumerator(at: url, includingPropertiesForKeys: keys, options: []) {
                for case let itemURL as URL in pkgEnum {
                    if count >= maxEntries {
                        truncated = true
                        break
                    }
                    guard let rv = try? itemURL.resourceValues(forKeys: Set(keys)) else { continue }
                    if rv.isSymbolicLink == true { continue }
                    if rv.isRegularFile == true {
                        totalBytes &+= UInt64(max(0, rv.fileSize ?? 0))
                        count += 1
                    }
                }
            }
        }

        return (totalBytes, count, truncated)
    }

    /// Permanently deletes validated user paths using FileManager.removeItem (bypasses ~/.Trash).
    static func permanentlyDeleteItems(_ paths: [String], dryRun: Bool) -> TrashOperationReport {
        let fm = FileManager.default
        var succeeded = 0
        var failed = 0
        var freed: UInt64 = 0
        var messages: [String] = []

        for raw in paths {
            let check = validateTrashTarget(raw)
            guard check.ok else {
                failed += 1
                messages.append("Blocked \(raw): \(check.reason ?? "Unsafe path")")
                continue
            }
            let url = URL(fileURLWithPath: check.resolved)
            guard fm.fileExists(atPath: check.resolved) else {
                continue
            }
            let measured = measurePath(check.resolved, maxEntries: 6000, maxDepth: 6)
            if dryRun {
                succeeded += 1
                freed &+= measured.bytes
                continue
            }
            do {
                // Clear user immutable lock bit if set before removing (similar to CleanMyMac's removeFileAndHandleLock)
                try? fm.setAttributes([.immutable: false], ofItemAtPath: check.resolved)
                try fm.removeItem(at: url)
                succeeded += 1
                freed &+= measured.bytes
            } catch {
                failed += 1
                messages.append("\(url.lastPathComponent): \(error.localizedDescription)")
            }
        }

        return TrashOperationReport(
            dryRun: dryRun,
            succeeded: succeeded,
            failed: failed,
            freedBytes: freed,
            messages: messages
        )
    }

    /// Removes ONLY the local downloaded copy of iCloud Drive files (keeps the file safely in iCloud).
    static func evictCloudItems(_ paths: [String]) -> TrashOperationReport {
        let fm = FileManager.default
        var succeeded = 0
        var failed = 0
        var freed: UInt64 = 0
        var messages: [String] = []

        for raw in paths {
            let resolved = URL(fileURLWithPath: raw).standardizedFileURL.path
            guard resolved.hasPrefix("\(homePath)/Library/Mobile Documents/") else {
                failed += 1
                messages.append("Skipped non-iCloud path: \(raw)")
                continue
            }
            let url = URL(fileURLWithPath: resolved)
            let localSize = (try? url.resourceValues(forKeys: [.fileAllocatedSizeKey]).fileAllocatedSize) ?? 0
            do {
                try fm.evictUbiquitousItem(at: url)
                succeeded += 1
                freed &+= UInt64(max(0, localSize))
            } catch {
                failed += 1
                messages.append("\(url.lastPathComponent): \(error.localizedDescription)")
            }
        }

        return TrashOperationReport(
            dryRun: false,
            succeeded: succeeded,
            failed: failed,
            freedBytes: freed,
            messages: messages
        )
    }

    @MainActor
    static func revealInFinder(_ path: String) {
        let url = URL(fileURLWithPath: path)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    static func runCommand(_ executable: String, arguments: [String]) -> (exitCode: Int32, stdout: String, stderr: String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = arguments

        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        do {
            try proc.run()
            let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            proc.waitUntilExit()
            return (
                proc.terminationStatus,
                String(data: outData, encoding: .utf8) ?? "",
                String(data: errData, encoding: .utf8) ?? ""
            )
        } catch {
            return (-1, "", error.localizedDescription)
        }
    }
}
