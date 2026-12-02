import AppKit
import SwiftUI

/// App › About Alan's Tool: what the app is, who made it, and the notices for what it ships with.
struct AboutView: View {
    @State private var shownLicense: License?

    var body: some View {
        VStack(spacing: 18) {
            header
            acknowledgements
            disclaimer
        }
        .padding(.horizontal, 28)
        .padding(.top, 34)
        .padding(.bottom, 24)
        .frame(width: 460)
        .background { Backdrop() }
        .sheet(item: $shownLicense) { license in
            LicenseSheet(license: license)
        }
    }

    private var header: some View {
        VStack(spacing: 6) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)
            Text("Alan's Tool")
                .font(.title.weight(.semibold))
            Text("Version \(Self.version)")
                .font(.callout)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
            Text("Geotag your photos with a GPX track.")
                .padding(.top, 6)
            Text("Created by Tommaso Tani")
                .foregroundStyle(.secondary)
            Link("tommasotani.it", destination: URL(string: "https://tommasotani.it")!)
                .font(.callout)
            Text(Self.copyright)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
    }

    private var acknowledgements: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Acknowledgements")
                .font(.headline)

            VStack(alignment: .leading, spacing: 4) {
                Text("ExifTool \(Self.exifToolVersion)")
                    .fontWeight(.medium)
                Text("Photo metadata is read and written with ExifTool by Phil Harvey. Copyright © 2003–2026 Phil Harvey. ExifTool is free software, distributed under the same terms as Perl: the Perl Artistic License or the GNU General Public License. It is included unchanged, except that its documentation and geolocation database were left out.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Button("Artistic License") { shownLicense = .artistic }
                    Button("GNU GPL") { shownLicense = .gpl }
                    Spacer()
                    Link("exiftool.org", destination: URL(string: "https://exiftool.org")!)
                }
                .glassButtonStyle()
                .controlSize(.small)
                .padding(.top, 4)
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Text("Maps")
                    .fontWeight(.medium)
                Text("Maps are provided by Apple. Map data comes from Apple and its data providers; the Legal link in the corner of the map lists them.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(.callout)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var disclaimer: some View {
        Text("Alan's Tool is provided as is, without warranty of any kind. It changes your photo files in place: keep a backup of photos you can't replace.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Bundle information

    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    static var copyright: String {
        Bundle.main.infoDictionary?["NSHumanReadableCopyright"] as? String ?? "© 2026 Tommaso Tani. All rights reserved."
    }

    /// Read from the bundled script (`my $version = '13.64';`) so it stays right when ExifTool is updated.
    static let exifToolVersion: String = {
        guard let url = Bundle.main.url(forResource: "exiftool", withExtension: nil, subdirectory: "exiftool"),
              let script = try? String(contentsOf: url, encoding: .utf8),
              let match = script.firstMatch(of: /my \$version = '([0-9.]+)';/)
        else { return "" }
        return String(match.1)
    }()
}

enum License: String, Identifiable {
    case artistic = "LICENSE-Artistic"
    case gpl = "LICENSE-GPL"

    var id: Self { self }

    var title: String {
        switch self {
        case .artistic: return "Perl Artistic License"
        case .gpl: return "GNU General Public License"
        }
    }

    /// The license texts ship inside the app, next to ExifTool.
    var text: String {
        guard let url = Bundle.main.url(forResource: rawValue, withExtension: "txt", subdirectory: "exiftool"),
              let text = try? String(contentsOf: url, encoding: .utf8)
        else { return "The license text is missing from this copy of the app. It is available at https://dev.perl.org/licenses/." }
        return text
    }
}

private struct LicenseSheet: View {
    let license: License
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(license.title)
                .font(.headline)
            ScrollView {
                Text(license.text)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 560, height: 520)
    }
}

/// Replaces the standard About item so it opens the window above.
struct AboutCommand: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("About Alan's Tool") { openWindow(id: "about") }
    }
}
