// ContentView.swift

import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store  : PresetStore
    @EnvironmentObject private var characters: CharacterStore
    @State private var params             = JumpParams()
    @State private var selectedQRPreset:   Preset?
    @State private var selectedCodePreset: Preset?
    @State private var drawerOpen         = true
    @State private var showHelp           = false
    @State private var jumpTrigger        = 0
    @State private var showFloatingText   = true
    @State private var selectedSkin: CharacterSkin = .robot
    @State private var customSkins: [CharacterSkin] = []
    @State private var showingPhotoPicker = false
    @State private var showingImporter    = false
    @State private var sharedCharacter: SharedCharacter?
    @State private var deletingCharacter: ImportedCharacter?
    @State private var characterError: String?
    /// The settings used by every character without its own jump feel, kept while
    /// one that has its own is selected.
    @State private var commonParams: JumpParams?

    private let drawerWidth: CGFloat = 260

    var body: some View {
        // Deliberately not ignoring the safe area here, so its insets can be read.
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            let safeArea = geo.safeAreaInsets
            let drawerTotalWidth = drawerWidth + safeArea.trailing

            ZStack(alignment: .trailing) {

                // Full-screen preview — always fills the whole screen
                JumpPreviewView(params: $params, jumpTrigger: $jumpTrigger,
                                showParamText: $showFloatingText, selectedSkin: $selectedSkin,
                                isLandscape: isLandscape, safeArea: safeArea,
                                rightObstruction: drawerOpen ? drawerTotalWidth : safeArea.trailing)
                    .ignoresSafeArea()
                    .onTapGesture {
                        if !drawerOpen { jumpTrigger += 1 }
                    }

                // Tab to open/close the drawer, pinned to the right edge
                // when the drawer is closed, left edge of drawer when open
                VStack {
                    Spacer()
                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                            drawerOpen.toggle()
                        }
                    } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10)
                                .fill(.ultraThinMaterial)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(Color.white.opacity(0.25), lineWidth: 1)
                                )
                                .frame(width: 28, height: 56)
                            Image(systemName: drawerOpen ? "chevron.right" : "chevron.left")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.white.opacity(0.8))
                        }
                    }
                    .buttonStyle(.plain)
                    .offset(x: drawerOpen ? -drawerTotalWidth : -safeArea.trailing)
                    Spacer()
                }
                .zIndex(10)

                // Side drawer
                VStack(spacing: 0) {
                    // Header
                    HStack {
                        Text("Jump Tuner")
                            .font(.system(size: 16, weight: .bold))
                        Spacer()
                        Button {
                            params = JumpParams.randomized()
                        } label: {
                            Image(systemName: "dice")
                                .font(.system(size: 14, weight: .semibold))
                                .frame(width: 30, height: 30)
                                .background(Color(.tertiarySystemFill))
                                .clipShape(Circle())
                        }
                        Button {
                            params = JumpParams.defaults
                        } label: {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 14, weight: .semibold))
                                .frame(width: 30, height: 30)
                                .background(Color(.tertiarySystemFill))
                                .clipShape(Circle())
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, isLandscape ? safeArea.top + 12 : 56)   // below status bar
                    .padding(.bottom, 10)

                    Divider()

                    ScrollView {
                        VStack(spacing: 8) {
                            CharacterPickerView(
                                skins: CharacterSkin.builtIn + customSkins,
                                imported: characters.characters,
                                selectedSkin: $selectedSkin,
                                onAddPhoto: { showingPhotoPicker = true },
                                onImport: { showingImporter = true },
                                onShare: share,
                                onDelete: { deletingCharacter = $0 }
                            )
                            ParamsEditorView(params: $params, showFloatingText: $showFloatingText)
                            PresetsView(
                                store: store,
                                params: $params,
                                selectedQRPreset: $selectedQRPreset,
                                selectedCodePreset: $selectedCodePreset
                            )
                            Spacer(minLength: 20)
                        }
                        .padding(.horizontal, 10)
                        .padding(.top, 10)
                        .padding(.bottom, 40)
                    }
                }
                .padding(.trailing, safeArea.trailing)
                .frame(width: drawerTotalWidth)
                .adaptiveGlassBackground()
                .offset(x: drawerOpen ? 0 : drawerTotalWidth)
            }
            .ignoresSafeArea()
            .onChange(of: isLandscape) {
                // Landscape is for playing, so the sidebar gets out of the way.
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    drawerOpen = !isLandscape
                }
            }
        }
        .characterPhotoFlow(isPresented: $showingPhotoPicker) { newSkin in
            customSkins.append(newSkin)
            selectedSkin = newSkin
        }
        .modifier(CharacterFiles(
            importing: $showingImporter, shared: $sharedCharacter, deleting: $deletingCharacter,
            error: $characterError, onOpen: openCharacter, onDelete: delete
        ))
        .onChange(of: selectedSkin.id) { useFeelOfSelectedCharacter() }
        .onChange(of: params) { saveFeelOfSelectedCharacter() }
        .sheet(item: $selectedQRPreset) { preset in
            PresetQRView(preset: preset)
        }
        .sheet(item: $selectedCodePreset) { preset in
            CodeExportView(preset: preset)
        }
        .sheet(isPresented: $showHelp) {
            HelpView()
        }
        .onReceive(
            NotificationCenter.default.publisher(for: .watchActivatedPreset)
        ) { note in
            if let preset = note.object as? Preset {
                params = preset.params
            }
        }
    }

    private var selectedCharacter: ImportedCharacter? {
        characters.characters.first { $0.skin.id == selectedSkin.id }
    }

    /// Each imported character remembers its own jump feel. The rest share one.
    private func useFeelOfSelectedCharacter() {
        if let character = selectedCharacter {
            if commonParams == nil { commonParams = params }
            params = characters.feel(for: character.id) ?? commonParams ?? params
            saveFeelOfSelectedCharacter()
        } else if let common = commonParams {
            commonParams = nil
            params = common
        }
    }

    private func saveFeelOfSelectedCharacter() {
        guard let character = selectedCharacter else { return }
        do {
            try characters.saveFeel(params, for: character.id)
        } catch {
            characterError = error.localizedDescription
        }
    }

    private func share(_ character: ImportedCharacter) {
        do {
            sharedCharacter = SharedCharacter(url: try characters.fileToShare(character))
        } catch {
            characterError = error.localizedDescription
        }
    }

    private func delete(_ character: ImportedCharacter) {
        let wasSelected = character.skin.id == selectedSkin.id
        do {
            try characters.delete(character.id)
            if wasSelected { selectedSkin = .robot }
        } catch {
            characterError = error.localizedDescription
        }
    }

    /// Adds a shared character, or replaces an earlier copy of the same one.
    private func openCharacter(_ url: URL) {
        guard url.isFileURL else { return }
        // Files picked with the import button need permission to be read.
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
        // iOS gives the app its own copy in the Inbox, which isn't needed once it's loaded.
        defer {
            if url.deletingLastPathComponent().lastPathComponent == "Inbox" {
                try? FileManager.default.removeItem(at: url)
            }
        }
        do {
            selectedSkin = try characters.add(from: url).skin
        } catch {
            characterError = error.localizedDescription
        }
    }
}

struct SharedCharacter: Identifiable {
    let url: URL
    var id: URL { url }
}

/// The dialogs for opening, sharing and deleting imported characters.
private struct CharacterFiles: ViewModifier {
    @Binding var importing: Bool
    @Binding var shared: SharedCharacter?
    @Binding var deleting: ImportedCharacter?
    @Binding var error: String?
    let onOpen: (URL) -> Void
    let onDelete: (ImportedCharacter) -> Void

    func body(content: Content) -> some View {
        content
            .onOpenURL(perform: onOpen)
            .fileImporter(isPresented: $importing, allowedContentTypes: [.gameCharacter]) { result in
                switch result {
                case .success(let url): onOpen(url)
                case .failure(let failure): error = failure.localizedDescription
                }
            }
            .sheet(item: $shared) { FileShareSheet(url: $0.url) }
            .alert("Delete \(deleting?.loaded.set.name ?? "character")?", isPresented: isPresent($deleting),
                   presenting: deleting) { character in
                Button("Delete", role: .destructive) { onDelete(character) }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("This also deletes the jump feel you tuned for it. The original in CharacterTuner isn't affected.")
            }
            .alert("Something went wrong with the character", isPresented: isPresent($error)) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(error ?? "")
            }
    }

    private func isPresent<Value>(_ value: Binding<Value?>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }
}

#Preview {
    ContentView()
        .environmentObject(PresetStore())
        .environmentObject(CharacterStore())
        .ignoresSafeArea()
}
