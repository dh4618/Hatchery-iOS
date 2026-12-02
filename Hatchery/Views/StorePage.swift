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
                    Hint(text: lang.t("game.starsHint")).padding(.top, 4)

                    FieldLabel(text: lang.t("game.store")).padding(.top, 20).padding(.bottom, 6)
                    HStack(spacing: 14) {
                        PixelView(sprite: Sprites.mysteryEgg, size: 56)
                            .saturation(0.45)
                            .opacity(0.75)
                            .frame(width: 56, height: 56)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(lang.t("game.mysteryEgg")).font(palette.pixel(17, weight: .semibold)).foregroundStyle(palette.ink)
                            // The cap, in the open: a limit you only meet when the button
                            // stops working feels like a fault.
                            Text(lang.t("game.eggSpaces", ["n": "\(spaces)", "max": "\(Game.maxEggs)"]))
                                .font(palette.ui(12))
                                .foregroundStyle(palette.muted)
                        }
                        Spacer(minLength: 0)
                        Button { model.buyEgg() } label: { StarPrice(amount: Game.eggPrice, tint: palette.onAccentHex) }
                            .buttonStyle(FilledButtonStyle(size: 14, pixel: true))
                            .disabled(block != nil || spaces == 0 || balance < Game.eggPrice)
                    }
                    .pixelCard(padding: 14)
                    // Three reasons the button can be off, and they want different words: no new
                    // pet for an egg to hold, a full shelf, or too few stars — in that order,
                    // since neither room nor stars help the first. It says how to find more.
                    if let block {
                        Hint(text: blockText(block)).padding(.top, 6)
                    } else if spaces == 0 {
                        Hint(text: lang.t("game.eggsFull", ["max": "\(Game.maxEggs)"])).padding(.top, 6)
                    } else if balance < Game.eggPrice {
                        Hint(text: lang.t("game.needMore", n: Game.eggPrice - balance)).padding(.top, 6)
                    }
                    Hint(text: lang.t("game.storeHint")).padding(.top, 14)

                    if !Catalogue.forSale.isEmpty {
                        FieldLabel(text: lang.t("game.furniture")).padding(.top, 20).padding(.bottom, 6)
                        Hint(text: lang.t("game.furnitureHint")).padding(.bottom, 10)
                        VStack(spacing: 12) {
                            ForEach(Catalogue.forSale) { item in ItemRow(item: item, balance: balance) }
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
                Text(lang.t("slot.\(item.slot)")).font(palette.ui(12)).foregroundStyle(palette.muted)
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
