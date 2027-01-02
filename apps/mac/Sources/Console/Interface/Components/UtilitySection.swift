import ConsoleKit
import SwiftUI

/// A utility on the home page: its readings as cards side by side, its lists as rows on a card each, its switches as cards
/// in the two-column grid, and its notices.
struct UtilitySection: View {
    let utility: any Utility
    let sections: Sections
    /// For the one a phone can control.
    let phone: Phone?

    var body: some View {
        PanelSection(title: utility.name, icon: utility.icon, sections: sections, phone: phone) {
            if !utility.meters.isEmpty {
                CardGrid { ForEach(utility.meters) { MeterTile(meter: $0) } }.stillOutOfSight()
            }
            ForEach(utility.rankings) { ranking in
                RowCard { RankingRows(ranking: ranking) }.stillOutOfSight()
            }
            if !utility.cards.isEmpty {
                CardGrid { ForEach(utility.cards) { CardTile(card: $0) } }.stillOutOfSight()
            }
            ForEach(utility.notices) { NoticeRow(notice: $0) }
        }
    }
}
