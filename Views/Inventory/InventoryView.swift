import SwiftUI
import SwiftData

enum StickerSort: String, CaseIterable, Identifiable {
    case name
    case lastUpdated
    case quantityDescending
    case quantityAscending
    case valueDescending
    case valueAscending

    var id: Self { self }

    var title: String {
        switch self {
        case .name: "Name (A–Z)"
        case .lastUpdated: "Last updated"
        case .quantityDescending: "Quantity (high→low)"
        case .quantityAscending: "Quantity (low→high)"
        case .valueDescending: "Total value (high→low)"
        case .valueAscending: "Total value (low→high)"
        }
    }

    /// Ties are broken by name so equal stickers keep a fixed order.
    func apply(_ stickers: [Sticker]) -> [Sticker] {
        func byName(_ a: Sticker, _ b: Sticker) -> Bool {
            a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
        func by<T: Comparable>(_ key: (Sticker) -> T, descending: Bool) -> [Sticker] {
            stickers.sorted { a, b in
                let ka = key(a), kb = key(b)
                if ka == kb { return byName(a, b) }
                return descending ? ka > kb : ka < kb
            }
        }

        switch self {
        case .name:
            return stickers.sorted(by: byName)
        case .lastUpdated:
            // Reads every sticker's log entries on each redraw. Fine for a personal inventory;
            // if it ever gets slow, store a lastUpdated date on Sticker (needs a model change).
            // Computed once per sticker here rather than inside the comparator.
            return stickers.map { ($0, $0.lastUpdated) }
                .sorted { $0.1 == $1.1 ? byName($0.0, $1.0) : $0.1 > $1.1 }
                .map(\.0)
        case .quantityDescending:
            return by(\.currentUnits, descending: true)
        case .quantityAscending:
            return by(\.currentUnits, descending: false)
        case .valueDescending:
            return by(\.totalValue, descending: true)
        case .valueAscending:
            return by(\.totalValue, descending: false)
        }
    }
}

struct InventoryView: View {
    @Query(sort: \Sticker.dateCreated) private var stickers: [Sticker]

    @State private var showingAddSticker = false
    @State private var searchText = ""
    @AppStorage("inventorySort") private var sort: StickerSort = .lastUpdated

    private let columns = [GridItem(.flexible()), GridItem(.flexible())]

    private var totalUnits: Int {
        stickers.reduce(0) { $0 + $1.currentUnits }
    }

    private var totalValue: Decimal {
        stickers.reduce(Decimal(0)) { $0 + $1.totalValue }
    }

    /// Search matches ignore case and accents. Header totals use all `stickers`, not this.
    private var displayedStickers: [Sticker] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        let matches = query.isEmpty ? stickers : stickers.filter { $0.name.localizedStandardContains(query) }
        return sort.apply(matches)
    }

    var body: some View {
        NavigationStack {
            Group {
                if stickers.isEmpty {
                    ContentUnavailableView(
                        "No Stickers Yet",
                        systemImage: "square.grid.2x2",
                        description: Text("Tap + to add your first sticker.")
                    )
                } else {
                    ScrollView {
                        StatsHeader(stats: [
                            ("Items", "\(stickers.count)"),
                            ("Total Units", "\(totalUnits)"),
                            ("Total Value", totalValue.formatted(.eur))
                        ])
                        .padding(.horizontal)
                        .padding(.top, 8)

                        let shown = displayedStickers
                        if shown.isEmpty {
                            ContentUnavailableView(
                                "No stickers match",
                                systemImage: "magnifyingglass",
                                description: Text("Try a different name.")
                            )
                            .padding(.top, 40)
                        } else {
                            LazyVGrid(columns: columns, spacing: 12) {
                                ForEach(shown) { sticker in
                                    NavigationLink(value: sticker) {
                                        StickerCardView(sticker: sticker)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal)
                            .padding(.top, 12)
                        }
                    }
                }
            }
            .navigationTitle("Inventory")
            .searchable(text: $searchText, prompt: "Search stickers")
            .navigationDestination(for: Sticker.self) { sticker in
                StickerDetailView(sticker: sticker)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker("Sort by", selection: $sort) {
                            ForEach(StickerSort.allCases) { option in
                                Text(option.title).tag(option)
                            }
                        }
                    } label: {
                        Label("Sort", systemImage: "arrow.up.arrow.down")
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingAddSticker = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingAddSticker) {
                AddStickerView()
            }
        }
    }
}
