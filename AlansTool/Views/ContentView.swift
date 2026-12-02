import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model

    private var showsPreview: Bool { model.showsPreview }

    var body: some View {
        @Bindable var model = model
        VStack(spacing: Theme.gap) {
            // Boxes A (photos) and B (GPX), as in the sketch. They fill the window until something is added,
            // then shrink to make room for the preview.
            HStack(alignment: .top, spacing: Theme.gap) {
                PhotosPanel()
                TracksPanel()
            }
            .frame(height: showsPreview ? 158 : nil)
            .frame(maxHeight: showsPreview ? nil : .infinity)

            if showsPreview {
                // Settings that decide the match, and the action they lead to, on one floating row.
                if model.hasTracks {
                    HStack(spacing: Theme.gap) {
                        MatchingSettingsRow()
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .glassSurface(in: Capsule())
                        Spacer(minLength: 0)
                        PrimaryActionButton()
                            .controlSize(.large)
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
                PreviewSplit {
                    PhotoTableView().card()
                } trailing: {
                    PhotoMapView().clipShape(Theme.card)
                        .overlay { Theme.card.strokeBorder(.primary.opacity(0.08), lineWidth: 1) }
                        .shadow(color: .black.opacity(0.06), radius: 12, y: 4)
                }
                .frame(maxHeight: .infinity)
                HStack(spacing: Theme.gap) {
                    StatusBar()
                    Spacer(minLength: 0)
                    // Without a track, the only action is removing locations: it sits beside the counts it acts on.
                    if !model.hasTracks {
                        PrimaryActionButton()
                            .controlSize(.large)
                    }
                }
            }
        }
        .padding(Theme.gap + 6)
        .background { Backdrop() }
        .frame(minWidth: 980, minHeight: showsPreview ? 600 : 420)
        .ignoresSafeArea(.container, edges: .top)
        .background { ChromelessWindow() }
        .animation(.smooth, value: showsPreview)
        .animation(.smooth, value: model.hasTracks)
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
            Text("Photos without a location are tagged either way.")
        }
        .confirmationDialog(removalTitle, isPresented: $model.isConfirmingRemoval, titleVisibility: .visible) {
            Button("Remove Location Data", role: .destructive) { model.removeLocations() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The GPS information is deleted from the files themselves. This cannot be undone.")
        }
        .alert(model.alert?.title ?? "", isPresented: Binding(
            get: { model.alert != nil },
            set: { if !$0 { model.alert = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.alert?.message ?? "")
        }
    }

    private var overwriteTitle: String {
        let count = model.summary.willReplace
        return count == 1 ? "1 photo already has a location." : "\(count) photos already have a location."
    }

    private var removalTitle: String {
        let count = model.summary.withLocation
        return count == 1 ? "Remove location data from 1 photo?" : "Remove location data from \(count) photos?"
    }
}

/// Table and map side by side as floating cards, with a draggable gap between them
/// (an `HSplitView` would draw a divider line across the backdrop).
private struct PreviewSplit<Leading: View, Trailing: View>: View {
    @ViewBuilder let leading: () -> Leading
    @ViewBuilder let trailing: () -> Trailing

    /// Share of the width given to the leading card. Remembered between launches.
    @AppStorage("previewSplit") private var fraction = 0.58
    @State private var dragStart: Double?

    private let minLeading: CGFloat = 420
    private let minTrailing: CGFloat = 320

    var body: some View {
        GeometryReader { proxy in
            let available = proxy.size.width - Theme.gap
            let width = clamp(available * fraction, available)
            HStack(spacing: 0) {
                leading().frame(width: width)
                handle(available: available)
                trailing().frame(maxWidth: .infinity)
            }
        }
    }

    private func handle(available: CGFloat) -> some View {
        Capsule()
            .fill(.secondary.opacity(0.35))
            .frame(width: 4, height: 36)
            .frame(width: Theme.gap)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .onHover { inside in
                if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
            }
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { value in
                        let start = dragStart ?? fraction
                        if dragStart == nil { dragStart = start }
                        let width = clamp(available * start + value.translation.width, available)
                        fraction = width / available
                    }
                    .onEnded { _ in dragStart = nil }
            )
            .accessibilityHidden(true)
    }

    private func clamp(_ width: CGFloat, _ available: CGFloat) -> CGFloat {
        min(max(width, minLeading), max(minLeading, available - minTrailing))
    }
}
