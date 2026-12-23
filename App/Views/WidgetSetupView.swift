import SwiftUI
import WidgetKit

/// Settings > Widget: choose the widget's buttons, their colours, and how it looks.
struct WidgetSetupView: View {
    @State private var prefs = WidgetPrefs.load()
    @State private var albums: [AlbumInfo] = []
    @State private var showTips = false

    private let actions: [WidgetAction] = [.empty, .delete, .deleteNow, .favourite, .undo, .share,
                                           .openPhotos, .openApp, .sweep, .next, .back]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Show buttons on the photo", isOn: $prefs.showButtons)
                    Toggle("Photo fills the widget", isOn: $prefs.fillPhoto)
                    Toggle("Tap photo to open it in the app", isOn: $prefs.tapOpensApp)
                } header: {
                    Text("Look")
                } footer: {
                    Text("With buttons off you get just the photo and the back and next arrows.")
                }

                if prefs.showButtons {
                    Section {
                        ForEach(0..<6, id: \.self) { index in
                            VStack(alignment: .leading, spacing: 6) {
                                Picker("Button \(index + 1)", selection: $prefs.slots[index]) {
                                    ForEach(actions, id: \.self) { action in
                                        Text(action.title).tag("action:\(action.rawValue)")
                                    }
                                    if !albums.isEmpty {
                                        Divider()
                                        ForEach(albums) { album in
                                            Text("Album: \(album.title)").tag("album:\(album.id)")
                                        }
                                    }
                                }
                                if WidgetPrefs.action(of: prefs.slots[index]) != .empty {
                                    Picker("Colour", selection: $prefs.colors[index]) {
                                        ForEach(ButtonColor.allCases, id: \.self) { color in
                                            Text(color.name).tag(color)
                                        }
                                    }
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                }
                            }
                        }
                    } header: {
                        Text("Buttons")
                    } footer: {
                        Text("Small widgets show buttons 1 and 2, Medium 1 to 4, Large all 6. Pick “None” to leave a spot empty. Album buttons add or remove the photo from that album.")
                    }
                }

                Section {
                    Button("How to use the widget") { showTips = true }
                } footer: {
                    Text("Widgets follow these settings unless you turn off “Use the app's settings” in Edit Widget (press and hold the widget).")
                }
            }
            .navigationTitle("Widget")
            .settingsDoneButton()
            .onAppear { albums = PhotoLibrary.userAlbums() }
            .onChange(of: prefs) { _, new in
                new.save()
                WidgetCenter.shared.reloadAllTimelines()
            }
            .sheet(isPresented: $showTips) { TipsView() }
        }
    }
}
