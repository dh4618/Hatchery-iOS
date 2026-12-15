import SwiftUI
import HatcheryStore

/// What stars are for. The balance is shown large at the top: this is the page where the
/// number is the point, and the header's copy is a glance.
///
/// Furniture rows come from the catalogue in HatcheryCore, so a new item appears here,
/// priced and named, without this file changing.
struct StorePage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    @State private var eggFrame: CGRect = .zero
    @State private var justBought = false

    var body: some View {
        let balance = world.balance
        let spaces = world.game.eggsLeft
        // An egg is only sold while there is a new pet for it to hold.
        let block = world.game.eggBlock()
        TabScaffold {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        PixelView(sprite: Sprites.star, size: 18).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2 }
                        Text("\(balance)")
                            .font(palette.pixel(28, weight: .semibold))
                            .foregroundStyle(palette.accent)
                        Text(lang.t("game.starsLabel")).font(palette.ui(12)).foregroundStyle(palette.muted)
                    }

                    FieldLabel(text: lang.t("game.store")).padding(.top, 20).padding(.bottom, 6)
                    HStack(spacing: 14) {
                        PixelView(sprite: Sprites.mysteryEgg, size: 56)
                            .saturation(0.45)
                            .opacity(0.75)
                            .frame(width: 56, height: 56)
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { eggFrame = $0 }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(lang.t("game.mysteryEgg")).font(palette.pixel(17, weight: .semibold)).foregroundStyle(palette.ink)
                            // The cap, in the open: a limit you only meet when the button
                            // stops working feels like a fault.
                            Text(lang.t("game.eggSpaces", ["n": "\(spaces)", "max": "\(Game.maxEggs)"]))
                                .font(palette.ui(12))
                                .foregroundStyle(palette.muted)
                            // Where the egg went, for a few seconds after buying it.
                            if justBought {
                                Label(lang.t("game.eggAdded"), systemImage: "checkmark")
                                    .font(palette.ui(12, weight: .medium))
                                    .foregroundStyle(palette.accent)
                                    .transition(.opacity)
                            }
                        }
                        Spacer(minLength: 0)
                        Button { model.buyEgg(from: eggFrame) } label: { StarPrice(amount: Game.eggPrice, tint: palette.onAccentHex) }
                            .buttonStyle(FilledButtonStyle(size: 14, pixel: true))
                            .disabled(block != nil || spaces == 0 || balance < Game.eggPrice)
                    }
                    .pixelCard(padding: 14)
                    // Only just after buying: coming back to the store later doesn't say it again.
                    .task(id: model.eggsBought) {
                        let left = 3 - Date().timeIntervalSince(model.eggBoughtAt)
                        guard model.eggsBought > 0, left > 0 else { return }
                        withAnimation { justBought = true }
                        try? await Task.sleep(for: .seconds(left))
                        withAnimation { justBought = false }
                    }
                    // Two reasons the button can be off that need words: no new pet for an egg
                    // to hold, or a full shelf — in that order, since room doesn't help the
                    // first. Too few stars needs none: the greyed price says it.
                    if let block {
                        Hint(text: blockText(block)).padding(.top, 6)
                    } else if spaces == 0 {
                        Hint(text: lang.t("game.eggsFull", ["max": "\(Game.maxEggs)"])).padding(.top, 6)
                    }
                    Hint(text: lang.t("game.storeHint")).padding(.top, 14)

                    // Rooms: more places for pets to live, each with its own scene.
                    FieldLabel(text: lang.t("game.rooms")).padding(.top, 20).padding(.bottom, 6)
                    Hint(text: lang.t("game.roomsHint", ["n": "\(Scenes.capacity)"])).padding(.bottom, 10)
                    VStack(spacing: 12) {
                        ForEach(Scenes.all.filter { !$0.isLivingRoom }) { scene in SceneRow(scene: scene, balance: balance) }
                    }

                    // Decorations for the rooms you have, each for its own room.
                    let forSale = Catalogue.forSale.filter { world.game.ownsScene($0.scene) }
                    if !forSale.isEmpty {
                        FieldLabel(text: lang.t("game.furniture")).padding(.top, 20).padding(.bottom, 10)
                        VStack(spacing: 12) {
                            ForEach(forSale) { item in ItemRow(item: item, balance: balance) }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 2)
                .padding(.bottom, 30)
            }
        }
    }
}

extension StorePage {
    func blockText(_ block: EggBlock) -> String {
        switch block {
        case .held: lang.t("game.eggHeld")
        case .rare(let need): need == 1 ? lang.t("game.eggRareOne") : lang.t("game.eggRare", n: need)
        case .legendary: lang.t("game.eggLegendary")
        case .all: lang.t("game.eggAll")
        }
    }
}

/// A room for sale: a look at its scene, its name, and its price or that it is yours.
private struct SceneRow: View {
    let scene: RoomScene
    let balance: Int
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        HStack(spacing: 14) {
            // The scene itself, small: its wall over its floor.
            VStack(spacing: 0) {
                if let wall = scene.wallArt(night: palette.isDark) { ArtView(name: wall, w: Room.baseWidth, h: Scenes.wallHeight, scale: 0.5) }
                if let floor = scene.floorArt(night: palette.isDark) { ArtView(name: floor, w: Room.baseWidth, h: Scenes.floorHeight, scale: 0.5) }
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 2) {
                Text(lang.t("scene.\(scene.id)")).font(palette.pixel(17, weight: .semibold)).foregroundStyle(palette.ink)
                Text(lang.t("game.roomSpace", ["n": "\(Scenes.capacity)"])).font(palette.ui(12)).foregroundStyle(palette.muted)
            }
            Spacer(minLength: 0)
            if world.game.ownsScene(scene.id) {
                Text(lang.t("game.owned")).font(palette.pixel(12, weight: .semibold)).foregroundStyle(palette.muted)
            } else {
                Button { model.buyScene(scene.id) } label: { StarPrice(amount: scene.price, tint: palette.onAccentHex) }
                    .buttonStyle(FilledButtonStyle(size: 14, pixel: true))
                    .disabled(balance < scene.price)
            }
        }
        .pixelCard(padding: 14)
    }
}

private struct ItemRow: View {
    let item: Item
    let balance: Int
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        HStack(spacing: 14) {
            thumb.frame(width: 56, height: 56).clipped()
            VStack(alignment: .leading, spacing: 2) {
                Text(lang.t("item.\(item.id)")).font(palette.pixel(17, weight: .semibold)).foregroundStyle(palette.ink)
                // Which room it goes in, once there is more than one; until then, what kind of
                // thing.
                Text(world.game.scenes.count > 1 ? lang.t("scene.\(item.scene)") : lang.t("slot.\(item.slot)"))
                    .font(palette.ui(12)).foregroundStyle(palette.muted)
            }
            Spacer(minLength: 0)
            // Bought once, and no selling it back, so an owned row is a label rather than
            // a dead button.
            if world.game.isOwned(item.id) {
                Text(lang.t("game.owned")).font(palette.pixel(12, weight: .semibold)).foregroundStyle(palette.muted)
            } else {
                Button { model.buyItem(item.id) } label: { StarPrice(amount: item.price, tint: palette.onAccentHex) }
                    .buttonStyle(FilledButtonStyle(size: 14, pixel: true))
                    .disabled(balance < item.price)
            }
        }
        .pixelCard(padding: 14)
    }

    /// The art at the largest whole scale that fits the box. A wallpaper is its tile; any
    /// other item is its first piece.
    @ViewBuilder
    private var thumb: some View {
        if item.slot == "wallpaper" {
            let scale = max(1, (56 / CGFloat(Room.baseHeight)).rounded(.down))
            ArtView(name: model.theme.roomTile, w: Room.tileWidth, h: Room.baseHeight, scale: scale)
        } else if let piece = item.pieces.first {
            let scale = max(1, (56 / CGFloat(max(piece.w, piece.h))).rounded(.down))
            ArtView(name: piece.art, w: piece.w, h: piece.h, scale: scale)
        }
    }
}
