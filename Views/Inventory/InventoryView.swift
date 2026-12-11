import SwiftUI
import SwiftData
import PhotosUI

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
    @Environment(\.modelContext) private var modelContext

    @State private var showingAddSticker = false
    @State private var showingPhotoImport = false
    @State private var importItems: [PhotosPickerItem] = []
    @State private var isImporting = false
    @State private var draftToComplete: Sticker?
    @State private var searchText = ""
    @AppStorage("inventorySort") private var sort: StickerSort = .lastUpdated

    private let columns = [GridItem(.flexible()), GridItem(.flexible())]

    private var drafts: [Sticker] {
        stickers.filter(\.isDraft)
    }

    /// Everything except drafts. Header totals, search and sorting use only these.
    private var completed: [Sticker] {
        stickers.filter { !$0.isDraft }
    }

    private var totalUnits: Int {
        completed.reduce(0) { $0 + $1.currentUnits }
    }

    private var totalValue: Decimal {
        completed.reduce(Decimal(0)) { $0 + $1.totalValue }
    }

    /// Drafts first (import order), then the sorted stickers. A search ignores case and accents
    /// and never returns drafts.
    private var displayedStickers: [Sticker] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        if query.isEmpty {
            return drafts + sort.apply(completed)
        }
        return sort.apply(completed.filter { $0.name.localizedStandardContains(query) })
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
                            ("Items", "\(completed.count)"),
                            ("Total Units", "\(totalUnits)"),
                            ("Total Value", totalValue.formatted(.eur))
                        ])
                        .padding(.horizontal)
                        .padding(.top, 8)

                        let draftCount = drafts.count
                        if draftCount > 0 {
                            Label(
                                draftCount == 1 ? "1 sticker needs details" : "\(draftCount) stickers need details",
                                systemImage: "exclamationmark.circle"
                            )
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(Color.red, in: RoundedRectangle(cornerRadius: 10))
                            .padding(.horizontal)
                            .padding(.top, 8)
                        }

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
                                    if sticker.isDraft {
                                        // A draft opens the Complete Sticker form, never StickerDetailView,
                                        // so Add/Remove Units can't run on an incomplete sticker.
                                        Button {
                                            draftToComplete = sticker
                                        } label: {
                                            StickerCardView(sticker: sticker)
                                        }
                                        .buttonStyle(.plain)
                                    } else {
                                        NavigationLink(value: sticker) {
                                            StickerCardView(sticker: sticker)
                                        }
                                        .buttonStyle(.plain)
                                    }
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
                    if isImporting {
                        ProgressView()
                    } else {
                        Menu {
                            Button("New Sticker", systemImage: "square.and.pencil") {
                                showingAddSticker = true
                            }
                            Button("Import Photos", systemImage: "photo.on.rectangle.angled") {
                                showingPhotoImport = true
                            }
                        } label: {
                            Label("Add", systemImage: "plus")
                        }
                    }
                }
            }
            .sheet(isPresented: $showingAddSticker) {
                AddStickerView()
            }
            .sheet(item: $draftToComplete) { draft in
                AddStickerView(draft: draft)
            }
            .photosPicker(isPresented: $showingPhotoImport, selection: $importItems, matching: .images)
            .onChange(of: importItems) { _, items in
                guard !items.isEmpty else { return }
                importDrafts(from: items)
            }
        }
    }

    /// Creates one draft per picked photo. Photos that fail to load or decode are skipped.
    private func importDrafts(from items: [PhotosPickerItem]) {
        isImporting = true
        // A plain Task (not .task) so switching tabs doesn't cancel an import halfway.
        Task {
            // Load and downscale off the main thread; only the JPEG data comes back.
            let photos = await Task.detached(priority: .userInitiated) {
                var jpegs: [Data] = []
                for item in items {
                    guard let data = try? await item.loadTransferable(type: Data.self),
                          let jpeg = AddStickerView.downscaledJPEG(data)
                    else { continue }
                    jpegs.append(jpeg)
                }
                return jpegs
            }.value

            // Back on the main actor: insert the drafts, then save once.
            // Dates 1 ms apart keep the drafts in pick order in the dateCreated-sorted @Query.
            let now = Date()
            for (index, jpeg) in photos.enumerated() {
                let draft = Sticker(
                    name: "",
                    photoData: jpeg,
                    unitPrice: 0,
                    dateCreated: now.addingTimeInterval(Double(index) / 1000)
                )
                draft.isDraft = true
                modelContext.insert(draft)
            }
            try? modelContext.save()
            importItems = []
            isImporting = false
        }
    }
}
