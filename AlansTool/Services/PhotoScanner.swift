import Foundation

/// Finds photo files in dropped items (files and folders).
enum PhotoScanner {
    /// Still-image formats ExifTool can write, including camera RAW formats. Videos are deliberately excluded.
    static let supportedExtensions: Set<String> = [
        // Common formats
        "jpg", "jpeg", "jpe", "heic", "heif", "hif", "png", "tif", "tiff", "webp", "avif", "jxl",
        // RAW formats
        "dng", "cr2", "cr3", "crw", "nef", "nrw", "arw", "srf", "sr2", "raf", "orf", "ori", "rw2", "rwl",
        "pef", "srw", "3fr", "fff", "iiq", "erf", "mef", "mos", "mrw", "x3f", "gpr", "raw", "arq",
    ]

    static func isSupported(_ url: URL) -> Bool {
        supportedExtensions.contains(url.pathExtension.lowercased())
    }

    static func isGPX(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == "gpx"
    }

    /// Returns the supported photos among `items`, looking inside folders (and their subfolders when
    /// `includeSubfolders` is true). The result is de-duplicated and sorted by path.
    static func photos(in items: [URL], includeSubfolders: Bool) -> [URL] {
        let fm = FileManager.default
        var found: [String: URL] = [:]

        for item in items {
            var isDirectory: ObjCBool = false
            guard fm.fileExists(atPath: item.path, isDirectory: &isDirectory) else { continue }
            if !isDirectory.boolValue {
                if isSupported(item) { found[item.standardizedFileURL.path] = item.standardizedFileURL }
                continue
            }
            var options: FileManager.DirectoryEnumerationOptions = [.skipsHiddenFiles, .skipsPackageDescendants]
            if !includeSubfolders { options.insert(.skipsSubdirectoryDescendants) }
            guard let enumerator = fm.enumerator(at: item, includingPropertiesForKeys: [.isRegularFileKey],
                                                 options: options) else { continue }
            for case let url as URL in enumerator where isSupported(url) {
                let isFile = (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) ?? false
                if isFile { found[url.standardizedFileURL.path] = url.standardizedFileURL }
            }
        }
        return found.values.sorted {
            $0.path.localizedStandardCompare($1.path) == .orderedAscending
        }
    }

    /// GPX files among `items`; folders are searched one level deep.
    static func gpxFiles(in items: [URL]) -> [URL] {
        let fm = FileManager.default
        var result: [URL] = []
        for item in items {
            var isDirectory: ObjCBool = false
            guard fm.fileExists(atPath: item.path, isDirectory: &isDirectory) else { continue }
            if isDirectory.boolValue {
                let children = (try? fm.contentsOfDirectory(at: item, includingPropertiesForKeys: nil,
                                                            options: [.skipsHiddenFiles])) ?? []
                result += children.filter(isGPX)
            } else if isGPX(item) {
                result.append(item)
            }
        }
        return result
    }
}
