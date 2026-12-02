# Alan's Tool

Geotag your photos with a GPX track: a macOS app that writes GPS coordinates into the EXIF metadata of many photos at once, using the position recorded in a GPX file at the moment each photo was taken.

## Using it

1. **Photos (box A)**: drop photos or folders, or click **Choose…**. Turn on **Include subfolders** to scan nested folders. Supported: JPEG, HEIC/HEIF, PNG, TIFF, WebP, AVIF, JPEG XL and RAW files (DNG, CR2, CR3, NEF, ARW, RAF, ORF, RW2, PEF, SRW, …). Videos are ignored.
2. **GPX track (box B)**: drop one or more `.gpx` files, or click **Choose…**. Several files, tracks and segments can be combined.
3. **Preview**: the table lists every photo with its capture time, what will happen to it and the position it will get. The map shows the track (blue), new positions (green) and positions already stored in photos (orange). Select a row to zoom to it on the map.
4. **Apply** writes the positions into the files, in place. If some photos already have a location, the app asks whether to replace it or keep it.

With photos but **no GPX file**, the app shows which photos contain location data and offers **Remove Location Data…** to delete it.

### How photos are matched

- Each photo snaps to the **nearest track point in time**.
- A photo is tagged only if that point is within the **Max gap** (10 minutes by default). Otherwise it is listed as *Off track*.
- Cameras record local time without a time zone, while GPX times are UTC. The **camera time zone** is detected automatically: the app picks the UTC offset under which the most photos fall on the track. You can change it by hand, and **Auto-detect** brings back the automatic choice.
- Photos that record their own UTC offset (`OffsetTimeOriginal`, written by phones and many recent cameras) use it, unless **Use time zone saved in photos** is turned off.
- Altitude is written when the GPX file has elevation (`<ele>`). The GPS date and time stamp and the WGS-84 datum are written too.

### What is written

The standard EXIF GPS tags (`GPSLatitude`/`Ref`, `GPSLongitude`/`Ref`, `GPSAltitude`/`Ref`, `GPSDateStamp`, `GPSTimeStamp`, `GPSMapDatum`), directly in the file, RAW files included. Apple Photos, Lightroom, Capture One, Finder and online services all read this location. XMP GPS tags already in a file are updated with the same values. The file's modification date is kept.

> Lightroom Classic: if a RAW file already has an `.xmp` sidecar, Lightroom keeps using its own catalog/sidecar data. Use *Metadata → Read Metadata from File* after tagging.

## Project layout

| Path | Contents |
| --- | --- |
| `AlansTool.xcodeproj` | Xcode project (Xcode 16+, macOS 14+ deployment target) |
| `AlansTool/Core` | Platform-independent logic: GPX parsing, time matching, ExifTool arguments/output |
| `AlansTool/Services` | ExifTool process management, folder scanning |
| `AlansTool/Model` | App state (`AppModel`) |
| `AlansTool/Views` | SwiftUI interface |
| `Vendor/exiftool` | Bundled [ExifTool](https://exiftool.org) 13.64 by Phil Harvey (Perl), copied into the app's Resources |
| `Tests` | Unit tests for `AlansTool/Core` |

Metadata is read and written with ExifTool, the de-facto standard for safely editing RAW files. It runs with the Perl interpreter included with macOS (`/usr/bin/perl`) in `-stay_open` mode, on up to four processes in parallel. ExifTool is distributed under the same terms as Perl (Artistic License / GPL). This copy comes from the `exiftool-vendored.pl` package; the PDF/HTML docs and the geolocation database were removed because the app doesn't use them. The license texts (`LICENSE-Artistic.txt`, `LICENSE-GPL.txt`, taken from the documentation that ships with Perl) are bundled next to it and shown in *Alan's Tool › About Alan's Tool*.

## Building

Requirements: macOS 14 or later, Xcode 16 or later.

1. Open `AlansTool.xcodeproj`.
2. Select the **AlansTool** target → *Signing & Capabilities* → choose your team.
3. Run (⌘R).

Run the unit tests for the matching logic from the repository root:

```bash
swift test
```

## Distributing (Developer ID, outside the App Store)

The app isn't sandboxed: it needs to change files the user drops and to run the bundled ExifTool. That is fine for Developer ID distribution. Hardened Runtime is enabled, as notarization requires.

1. In Xcode: *Product → Archive*.
2. In the Organizer: *Distribute App → Direct Distribution*. Xcode signs the app with your Developer ID certificate, uploads it for notarization and staples the ticket.
3. Ship the exported `Alan's Tool.app`, zipped or in a DMG.

Command-line alternative, after exporting a signed app:

```bash
ditto -c -k --keepParent "Alan's Tool.app" AlansTool.zip
```

```bash
xcrun notarytool submit AlansTool.zip --keychain-profile <profile> --wait
```

```bash
xcrun stapler staple "Alan's Tool.app"
```
