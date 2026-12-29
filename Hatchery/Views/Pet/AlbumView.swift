import SwiftUI
import HatcheryStore

/// The album, a page of its own over whichever tab is open: a row for every pet met, with its
/// picture at each stage. One of them can be the app's face, at the top left of every tab.
/// Opened from the Collection's heading and from the face itself.
struct AlbumView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        let game = world.game
        let album = game.album
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if album.isEmpty {
                        EmptyNote(text: lang.t("game.albumEmpty"), padding: 40)
                    } else {
                        // The face as it is now, so a tap below shows what it did; and which of
                        // its two modes it is in, so "nothing is ringed" reads as "the plain egg".
                        HStack(spacing: 14) {
                            PixelView(sprite: world.faceSprite, size: 56).frame(width: 60, height: 60).accessibilityHidden(true)
                            Text(lang.t(game.icon != nil ? "game.pinHint" : "game.following"))
                                .font(palette.ui(13))
                                .foregroundStyle(palette.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.bottom, 10)
                        ForEach(album, id: \.species) { row in AlbumPet(row: row) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
            .background(palette.surface)
            .navigationTitle(lang.t("game.album"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(lang.t("common.done")) { model.showAlbum = false }.fontWeight(.semibold)
                }
            }
        }
        .tint(palette.accent)
        .presentationBackground(palette.surface)
    }
}

/// One pet's row: the stages it has reached, then the ones to come.
private struct AlbumPet: View {
    let row: AlbumRow
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    private let size: CGFloat = 56

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(world.creatureName(row.species, lang)).font(palette.pixel(13, weight: .semibold)).foregroundStyle(palette.muted)
                TierBadge(tier: row.tier, size: 14)
            }
            // Four squares, sharing the width.
            HStack(spacing: 10) {
                ForEach(Stage.allCases, id: \.self) { stage in
                    if row.stages.contains(stage) { picture(stage) } else { toCome(stage) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 12)
        .hairline()
    }

    /// Tapping the one that is the face clears it, or the plain egg would be unreachable once
    /// anything was chosen.
    private func picture(_ stage: Stage) -> some View {
        let pinned = world.game.isPinned(row.species, stage)
        return Button {
            if pinned { model.unpin() } else { model.pin(row.species, stage) }
        } label: {
            square(PixelView(sprite: Sprites.sprite(row.species, stage), size: size, fit: .canvas))
                .pixelCard(on: pinned)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(world.creatureName(row.species, lang)) · \(lang.t("stage.\(stage.rawValue)"))")
        .accessibilityAddTraits(pinned ? .isSelected : [])
    }

    /// A stage not reached yet: its shape, greyed out. Not for an egg, whose pet is a secret
    /// until it hatches.
    private func toCome(_ stage: Stage) -> some View {
        square(Group {
            if row.stages.count > 1 {
                PixelView(sprite: Sprites.sprite(row.species, stage).silhouette, size: size, fit: .canvas, tint: palette.mutedHex)
            } else {
                Text("?").font(palette.pixel(22, weight: .semibold)).foregroundStyle(palette.muted)
            }
        }
        .opacity(0.45))
        .pixelCard()
        .accessibilityHidden(true)
    }

    private func square(_ picture: some View) -> some View {
        picture
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .aspectRatio(1, contentMode: .fit)
    }
}
