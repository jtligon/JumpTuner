// CharacterPickerView.swift
// Sidebar section for choosing a character, or adding one from a photo or a file.

import SwiftUI

struct CharacterPickerView: View {
    let skins: [CharacterSkin]
    let imported: [ImportedCharacter]
    @Binding var selectedSkin: CharacterSkin
    let onAddPhoto: () -> Void
    let onImport: () -> Void
    let onShare: (ImportedCharacter) -> Void
    let onDelete: (ImportedCharacter) -> Void

    var body: some View {
        CollapsibleSection(title: "Characters", icon: "person.2.fill",
                           accentColor: SectionTheme.characters, startExpanded: true) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 48), spacing: 8)], spacing: 8) {
                ForEach(skins) { skin in
                    CharacterButton(skin: skin, isSelected: skin.id == selectedSkin.id) {
                        selectedSkin = skin
                    }
                }

                ForEach(imported) { character in
                    CharacterButton(skin: character.skin, isSelected: character.skin.id == selectedSkin.id) {
                        selectedSkin = character.skin
                    }
                    .contextMenu {
                        Button("Share with Jump Feel", systemImage: "square.and.arrow.up") { onShare(character) }
                        Button("Delete", systemImage: "trash", role: .destructive) { onDelete(character) }
                    }
                }

                AddButton(icon: "camera.fill", label: "Add character from photo", action: onAddPhoto)
                AddButton(icon: "folder.fill", label: "Import character file", action: onImport)
            }
            .padding(.horizontal, 12)
            .padding(.top, 2)
            .padding(.bottom, 12)
        }
    }
}

private struct AddButton: View {
    let icon: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            CharacterTile(isSelected: false) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.secondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

private struct CharacterTile<Icon: View>: View {
    let isSelected: Bool
    @ViewBuilder let icon: () -> Icon

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12)
                .fill(isSelected ? SectionTheme.characters.opacity(0.25) : Color(.tertiarySystemFill))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(isSelected ? SectionTheme.characters : Color.clear, lineWidth: 1.5)
                )
            icon()
        }
        .frame(width: 48, height: 48)
    }
}

private struct CharacterButton: View {
    let skin: CharacterSkin
    let isSelected: Bool
    let action: () -> Void

    @State private var thumbnail: UIImage?

    var body: some View {
        Button(action: action) {
            CharacterTile(isSelected: isSelected) {
                if let thumbnail {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFit()
                        .padding(5)
                } else {
                    Text(String(skin.name.prefix(1)).uppercased())
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.primary)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(skin.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .task(id: skin.id) { thumbnail = skin.makeThumbnail() }
    }
}
