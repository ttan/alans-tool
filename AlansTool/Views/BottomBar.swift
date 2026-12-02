import SwiftUI

/// Time-matching settings, the preview summary and the main action.
struct BottomBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            if model.hasTracks {
                TimeSettingsRow()
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                Divider()
            }
            HStack(spacing: 16) {
                SummaryText()
                Spacer(minLength: 12)
                actions
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(.bar)
    }

    @ViewBuilder
    private var actions: some View {
        let summary = model.summary
        if model.hasTracks {
            Button {
                model.requestApply()
            } label: {
                Label(summary.matched == 1 ? "Apply to 1 Photo" : "Apply to \(summary.matched) Photos",
                      systemImage: "mappin.and.ellipse")
                    .padding(.horizontal, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .disabled(summary.matched == 0 || model.isBusy)
        } else if model.hasPhotos {
            Button(role: .destructive) {
                model.requestRemoval()
            } label: {
                Label("Remove Location Data…", systemImage: "location.slash")
                    .padding(.horizontal, 6)
            }
            .controlSize(.large)
            .disabled(summary.withLocation == 0 || model.isBusy)
            .help("Delete GPS information from every photo that has it.")
        }
    }
}

private struct TimeSettingsRow: View {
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

            Spacer()
        }
    }

    private var offsets: [Int] {
        var all = Set(Geotagger.commonOffsets)
        all.insert(model.timeSettings.cameraOffset)
        return all.sorted()
    }

    private let gapChoices = [1, 2, 5, 10, 15, 30, 60, 120]
}

private struct SummaryText: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let summary = model.summary
        HStack(spacing: 14) {
            if !model.hasPhotos {
                Text(model.hasTracks ? "Add photos to preview where they will be placed." : "")
                    .foregroundStyle(.secondary)
            } else if model.hasTracks {
                item("\(summary.total) photos", color: nil)
                item("\(summary.willTag) will be tagged", color: .green)
                if summary.willReplace > 0 {
                    item("\(summary.willReplace) already have a location", color: .orange)
                }
                if summary.tooFar > 0 {
                    item("\(summary.tooFar) off track", color: .gray)
                }
                if summary.noTimestamp > 0 {
                    item("\(summary.noTimestamp) without date", color: .red)
                }
            } else {
                item("\(summary.total) photos", color: nil)
                item("\(summary.withLocation) with location data", color: .blue)
                item("\(summary.total - summary.withLocation) without", color: .gray)
            }
        }
        .font(.callout)
        .lineLimit(1)
    }

    private func item(_ text: String, color: Color?) -> some View {
        HStack(spacing: 5) {
            if let color {
                Circle().fill(color).frame(width: 8, height: 8)
            }
            Text(text)
        }
    }
}
