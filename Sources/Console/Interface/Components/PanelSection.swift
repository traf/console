import ConsoleKit
import SwiftUI

/// A utility's section on the home page: its label, then its readings as cards side by side, its lists as rows on
/// one card, its switches as cards in the two-column grid, and its notices.
struct PanelSection: View {
    let title: String
    let icon: Icon
    var meters: [Meter] = []
    let cards: [Card]
    var rankings: [Ranking] = []
    var notices: [Notice] = []

    var body: some View {
        // A label sits closer to its own cards (compact) than to the section above (Space.section).
        VStack(alignment: .leading, spacing: Theme.Space.compact) {
            SectionHeading(title: title, icon: icon)
            VStack(alignment: .leading, spacing: Theme.Space.gap) {
                if !meters.isEmpty {
                    CardGrid(columns: meters.count) { ForEach(meters) { MeterTile(meter: $0) } }
                }
                ForEach(rankings) { ranking in
                    RowCard { RankingRows(ranking: ranking) }
                }
                if !cards.isEmpty {
                    CardGrid { ForEach(cards) { CardTile(card: $0) } }
                }
                ForEach(notices) { NoticeRow(notice: $0) }
            }
        }
    }
}
