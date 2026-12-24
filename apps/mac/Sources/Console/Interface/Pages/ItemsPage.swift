import ConsoleKit
import SwiftUI

/// What one row is made of, such as each project's build files, to go through one by one.
struct ItemsPage: View {
    let entry: Ranking.Entry
    let notices: [Notice]

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.gap) {
            if let items = entry.items, !items.entries.isEmpty {
                RowCard { RankingRows(ranking: items) }
            } else {
                RowCard { Row(title: entry.items?.empty ?? "") { EmptyView() } }
            }
            ForEach(notices) { NoticeRow(notice: $0) }
        }
        .animation(Theme.Motion.page, value: entry.items?.entries.map(\.id))
    }
}
