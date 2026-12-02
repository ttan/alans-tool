import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model

    private var showsPreview: Bool { model.hasPhotos || model.hasTracks || model.isLoadingPhotos }

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            // Boxes A (photos) and B (GPX), as in the sketch. They fill the window until something is added.
            HStack(alignment: .top, spacing: 20) {
                PhotosPanel()
                TracksPanel()
            }
            .padding(20)
            .frame(height: showsPreview ? 230 : nil)
            .frame(maxHeight: showsPreview ? nil : .infinity)

            if showsPreview {
                Divider()
                HSplitView {
                    PhotoTableView()
                        .frame(minWidth: 420, idealWidth: 640)
                    PhotoMapView()
                        .frame(minWidth: 320, idealWidth: 480)
                }
                .frame(maxHeight: .infinity)
                Divider()
                BottomBar()
            }
        }
        .frame(minWidth: 980, minHeight: showsPreview ? 700 : 420)
        .animation(.default, value: showsPreview)
        // One sheet shows the progress and then, in place, the result, to avoid chaining two sheets.
        .sheet(isPresented: Binding(
            get: { model.operation != nil || model.report != nil },
            set: { if !$0 { model.report = nil } }
        )) {
            Group {
                if let report = model.report, model.operation == nil {
                    ReportSheet(report: report)
                } else {
                    ProgressSheet()
                }
            }
            .environment(model)
        }
        .confirmationDialog(overwriteTitle, isPresented: $model.isConfirmingOverwrite, titleVisibility: .visible) {
            Button("Replace Their Location") { model.apply(replaceExisting: true) }
            Button("Keep Their Location") { model.apply(replaceExisting: false) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Replace the location stored in them with the one from the GPX track, or leave those photos untouched? Photos without a location are tagged either way.")
        }
        .confirmationDialog(removalTitle, isPresented: $model.isConfirmingRemoval, titleVisibility: .visible) {
            Button("Remove Location Data", role: .destructive) { model.removeLocations() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The GPS information is deleted from the files themselves. This cannot be undone.")
        }
        .alert("Something Went Wrong", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    private var overwriteTitle: String {
        let count = model.summary.willReplace
        return count == 1 ? "1 photo already has a location" : "\(count) photos already have a location"
    }

    private var removalTitle: String {
        let count = model.summary.withLocation
        return count == 1 ? "Remove location data from 1 photo?" : "Remove location data from \(count) photos?"
    }
}
