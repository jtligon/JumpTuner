// ContentView.swift

import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store  : PresetStore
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
    @State private var openError: String?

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
                            CharacterPickerView(skins: CharacterSkin.builtIn + customSkins,
                                                selectedSkin: $selectedSkin) {
                                showingPhotoPicker = true
                            }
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
        .onOpenURL(perform: openCharacter)
        .alert("Couldn't open the character", isPresented: .init(
            get: { openError != nil }, set: { if !$0 { openError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(openError ?? "")
        }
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

    /// Adds a shared character, or replaces an earlier copy of the same one.
    private func openCharacter(_ url: URL) {
        guard url.isFileURL else { return }
        // iOS gives the app its own copy in the Inbox, which isn't needed once it's loaded.
        defer {
            if url.deletingLastPathComponent().lastPathComponent == "Inbox" {
                try? FileManager.default.removeItem(at: url)
            }
        }
        do {
            let skin = CharacterSkin.sprites(try LoadedSet.read(from: url))
            customSkins.removeAll { $0.id == skin.id }
            customSkins.append(skin)
            selectedSkin = skin
        } catch {
            openError = error.localizedDescription
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(PresetStore())
        .ignoresSafeArea()
}
