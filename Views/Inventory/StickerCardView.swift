import SwiftUI

struct StickerCardView: View {
    let sticker: Sticker

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            StickerPhotoView(data: sticker.photoData, cornerRadius: 10, placeholderFont: .largeTitle)
                .aspectRatio(1, contentMode: .fit)

            Text(sticker.isDraft ? "Missing details" : sticker.name)
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundStyle(sticker.isDraft ? Color.red : Color.primary)
                .lineLimit(1)

            Text(sticker.isDraft ? "–" : "\(sticker.currentUnits) units")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(sticker.isDraft ? "–" : sticker.totalValue.formatted(.eur))
                .font(.caption)
                .foregroundStyle(.primary)
        }
        .padding(10)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}
