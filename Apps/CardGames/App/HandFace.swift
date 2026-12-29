import CardKit
import SwiftUI

/// A double deck keeps distinct IDs for interaction, even for identical faces.
struct HandFace: View {
    let id: Int
    let width: CGFloat
    let exposed: CGFloat
    let selected: Bool
    var armed = false
    var rejected = false

    private var face: Int { id % 54 }
    private var card: PlayingCard? {
        PlayingCard.standardDeck.indices.contains(face) ? PlayingCard.standardDeck[face] : nil
    }
    private var symbol: String {
        switch card?.suit {
        case .diamonds: "suit.diamond.fill"
        case .hearts: "suit.heart.fill"
        case .clubs: "suit.club.fill"
        case .spades: "suit.spade.fill"
        case nil: face == 53 ? "crown.fill" : "star.fill"
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: width * 0.085)
        let column = min(width * 0.54, exposed)
        let size = min(width * 0.5, column * 1.06)
        let gold = Color(red: 1, green: 0.81, blue: 0.36)
        let accent = rejected ? Color.red : gold
        let paper = selected ? Color(red: 1, green: 0.95, blue: 0.78) : Color(red: 0.97, green: 0.96, blue: 0.93)
        ZStack(alignment: .topLeading) {
            shape.fill(LinearGradient(colors: [Color(red: 1, green: 0.998, blue: 0.98), paper], startPoint: .top, endPoint: .bottom))
            VStack(spacing: 0) {
                if let card {
                    Text(verbatim: card.rank.label)
                        .font(.system(size: size, weight: .bold, design: .default).width(.condensed))
                        .lineLimit(1).minimumScaleFactor(0.72)
                        .frame(width: column * 0.94, height: size * 1.06)
                }
                Image(systemName: symbol).resizable().scaledToFit()
                    .frame(width: size * 0.56, height: size * 0.56)
                if card == nil {
                    Text(verbatim: "J\nO\nK\nE\nR")
                        .font(.system(size: width * 0.146, weight: .heavy))
                        .multilineTextAlignment(.center).fixedSize()
                }
            }
            .frame(width: column)
            .padding(.top, width * (card == nil ? 0.09 : 0.04))
            if exposed >= width {
                Image(systemName: symbol).resizable().scaledToFit()
                    .frame(width: width * 0.46, height: width * 0.46)
                    .padding(width * 0.07)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
            shape.strokeBorder(rejected || selected ? accent : .black.opacity(0.24),
                               lineWidth: rejected || armed ? 3 : selected ? 1.6 : 0.7)
        }
        .foregroundStyle((card?.suit.isRed ?? (face == 53))
            ? Color(red: 0.73, green: 0.08, blue: 0.16)
            : Color(red: 0.07, green: 0.13, blue: 0.20))
        .frame(width: width, height: width * 1.4)
        .compositingGroup()
        .shadow(color: armed || rejected ? accent : .black.opacity(0.26),
                radius: armed || rejected ? 5 : 1.6, x: -1, y: 1.5)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}
