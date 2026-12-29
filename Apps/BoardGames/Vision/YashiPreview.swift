import SwiftUI

/// A sheet can be shallower than a floating miniature. Keep the same
/// emblems as the Home rail, with the label and hit area in one plane.
struct YashiShelfButton: View {
    let game: BoardTitle
    let selected: Bool
    let height: CGFloat
    let choose: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        Button(action: choose) {
            VStack(spacing: 6) {
                YashiTokenIcon(game: game)
                    .frame(width: height * 0.82, height: height * 0.46)
                    .shadow(color: .black.opacity(0.4), radius: 3, y: 2)
                Text(game.name)
                    .font(.system(.headline, design: .serif))
                    .lineLimit(2).minimumScaleFactor(0.72)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(selected ? Color.mint.opacity(0.25) : .white.opacity(0.08), in: shape)
            .overlay {
                shape.strokeBorder(selected ? Color.mint : .white.opacity(0.14), lineWidth: selected ? 2 : 1)
            }
            .overlay(alignment: .topTrailing) {
                if selected {
                    Image(systemName: "checkmark.circle.fill").font(.body)
                        .foregroundStyle(.mint).padding(9)
                }
            }
            .contentShape(.interaction, shape)
            .contentShape(.hoverEffect, shape)
            .hoverEffect()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(game.name))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
