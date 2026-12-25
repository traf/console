import ConsoleKit
import SwiftUI

/// What one row is made of, such as each project's build files, to go through one by one.
struct ItemsPage: View {
    let entry: Ranking.Entry
    let notices: [Notice]
    private static let empty = "Nothing to clear"

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.gap) {
            if let items = entry.items, !items.entries.isEmpty {
                RowCard { RankingRows(ranking: items) }.stillOutOfSight()
            } else {
                RowCard { Row(title: Self.empty) { EmptyView() } }
            }
            ForEach(notices) { NoticeRow(notice: $0) }
        }
    }
}
