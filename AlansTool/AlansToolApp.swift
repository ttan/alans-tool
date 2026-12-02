import SwiftUI

@main
struct AlansToolApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()
    @AppStorage(AppearanceMode.storageKey) private var appearance: AppearanceMode = .system

    var body: some Scene {
        Window("Alan's Tool", id: "main") {
            ContentView()
                .environment(model)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1200, height: 800)
        .commands {
            CommandGroup(replacing: .appInfo) {
                AboutCommand()
            }
            CommandGroup(replacing: .newItem) {
                Button("Add Photos…") { model.choosePhotos() }
                    .keyboardShortcut("o")
                    .disabled(model.isBusy)
                Button("Add GPX Track…") { model.chooseTracks() }
                    .keyboardShortcut("o", modifiers: [.command, .shift])
                    .disabled(model.isBusy)
            }
            CommandGroup(after: .toolbar) {
                Picker("Appearance", selection: Binding(
                    get: { appearance },
                    set: { appearance = $0; $0.apply() }
                )) {
                    ForEach(AppearanceMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                Divider()
            }
            CommandMenu("Photos") {
                Button("Apply Locations") { model.requestApply() }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(!model.canApply)
                Button("Remove Location Data…") { model.requestRemoval() }
                    .disabled(!model.canRemove)
                Divider()
                Button("Skip Selected Photos") { model.setSkipped(model.selection, true) }
                    .disabled(model.selection.isEmpty || model.operation != nil)
                Button("Include Selected Photos") { model.setSkipped(model.selection, false) }
                    .disabled(!model.selection.contains(where: model.isSkipped) || model.operation != nil)
                Divider()
                Toggle("Include Subfolders", isOn: Binding(
                    get: { model.includeSubfolders },
                    set: { model.includeSubfolders = $0 }
                ))
                .disabled(model.operation != nil)
                Button("Auto-detect Time Zone") { model.autoDetectOffset() }
                    .disabled(!model.hasTracks || model.offsetSource != .manual || model.operation != nil)
                Divider()
                Button("Clear Photos") { model.clearPhotos() }
                    .disabled(model.photoSources.isEmpty || model.operation != nil)
                Button("Clear Tracks") { model.clearTracks() }
                    .disabled(!model.hasTracks || model.operation != nil)
            }
        }

        Window("About Alan's Tool", id: "about") {
            AboutView()
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultPosition(.center)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        AppearanceMode.stored.apply()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
