import SwiftUI

/// The main action, at the trailing end of the settings row. Its menu-bar twin is Photos › Apply Locations (⌘↩).
struct PrimaryActionButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let summary = model.summary
        if model.hasTracks {
            Button {
                model.requestApply()
            } label: {
                Label(summary.matched == 1 ? "Apply to 1 Photo" : "Apply to \(summary.matched) Photos",
                      systemImage: "mappin.and.ellipse")
                    .labelStyle(.titleAndIcon)
            }
            .glassProminentButtonStyle()
            .disabled(!model.canApply)
            .help("Write the GPX positions into the photo files (⌘↩).")
        } else if model.hasPhotos {
            Button(role: .destructive) {
                model.requestRemoval()
            } label: {
                Label("Remove Location Data…", systemImage: "location.slash")
                    .labelStyle(.titleAndIcon)
            }
            .disabled(!model.canRemove)
            .help("Delete GPS information from every photo that has it.")
        }
    }
}

/// Time-matching settings, shown under the source boxes while a GPX track is loaded.
struct MatchingSettingsRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 18) {
            HStack(spacing: 6) {
                Picker("Camera time zone", selection: Binding(
                    get: { model.timeSettings.cameraOffset },
                    set: { model.setCameraOffset($0) }
                )) {
                    ForEach(offsets, id: \.self) { offset in
                        Text(Format.utcOffset(offset)).tag(offset)
                    }
                }
                .fixedSize()
                .help("The time zone the camera clock was set to. Photos are matched to the GPX track (which is in UTC) using this offset.")

                switch model.offsetSource {
                case .autoDetected:
                    Text("Auto-detected")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.15), in: Capsule())
                        .foregroundStyle(Color.accentColor)
                        .help("Chosen automatically: with this time zone the most photos fall on the GPX track.")
                case .manual:
                    Button("Auto-detect", action: model.autoDetectOffset)
                        .controlSize(.small)
                case .system:
                    EmptyView()
                }
            }

            Toggle("Use time zone saved in photos", isOn: Binding(
                get: { model.timeSettings.preferEmbeddedOffset },
                set: { model.setPreferEmbeddedOffset($0) }
            ))
            .toggleStyle(.checkbox)
            .help("Many phones and recent cameras record their UTC offset. When enabled, that offset is used instead of the time zone above.")

            Picker("Max gap", selection: $model.maxGap) {
                ForEach(gapChoices, id: \.self) { minutes in
                    Text("\(minutes) min").tag(TimeInterval(minutes * 60))
                }
            }
            .fixedSize()
            .help("A photo is tagged with the nearest track point only if that point is at most this far away in time.")

        }
        .disabled(model.operation != nil)
    }

    private var offsets: [Int] {
        var all = Set(Geotagger.commonOffsets)
        all.insert(model.timeSettings.cameraOffset)
        return all.sorted()
    }

    private let gapChoices = [1, 2, 5, 10, 15, 30, 60, 120]
}

/// Status pill: counts only, like the Finder's status bar. Nothing here is needed to finish the task.
struct StatusBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let summary = model.summary
        HStack(spacing: 14) {
            if !model.hasPhotos {
                Text(model.hasTracks ? "Add photos to preview where they will be placed." : "")
                    .foregroundStyle(.secondary)
            } else if model.hasTracks {
                item("\(summary.total) photos", symbol: nil, color: nil)
                item("\(summary.matched) will be tagged", symbol: "checkmark.circle.fill", color: .green)
                if summary.willReplace > 0 {
                    item(summary.willReplace == 1 ? "1 of them already has a location" : "\(summary.willReplace) of them already have a location",
                         symbol: "exclamationmark.triangle.fill", color: .orange)
                }
                if summary.skipped > 0 {
                    item("\(summary.skipped) skipped", symbol: "minus.circle", color: .secondary)
                }
                if summary.tooFar > 0 {
                    item("\(summary.tooFar) off track", symbol: "clock.badge.xmark", color: .secondary)
                }
                if summary.noTimestamp > 0 {
                    item("\(summary.noTimestamp) without date", symbol: "calendar.badge.exclamationmark", color: .red)
                }
            } else {
                item("\(summary.total) photos", symbol: nil, color: nil)
                item("\(summary.withLocation) with location data", symbol: "location.fill", color: .blue)
                item("\(summary.total - summary.withLocation) without", symbol: "location.slash", color: .secondary)
            }
        }
        .font(.callout)
        .lineLimit(1)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .fixedSize(horizontal: true, vertical: false)
        .glassSurface(in: Capsule())
    }

    private func item(_ text: String, symbol: String?, color: Color?) -> some View {
        HStack(spacing: 5) {
            if let symbol, let color {
                Image(systemName: symbol)
                    .foregroundStyle(color)
                    .accessibilityHidden(true)
            }
            Text(text)
        }
    }
}
