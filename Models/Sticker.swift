import Foundation
import SwiftData

@Model
final class Sticker {
    var id: UUID
    var name: String
    @Attribute(.externalStorage) var photoData: Data?
    var unitPrice: Decimal
    var currentUnits: Int
    var dateCreated: Date
    /// An imported photo still waiting for name, price and quantity. A draft has name "",
    /// unitPrice 0, currentUnits 0 and no log entries. Added later, so it must keep its default.
    var isDraft: Bool = false

    @Relationship(deleteRule: .cascade, inverse: \LogEntry.sticker)
    var logEntries: [LogEntry] = []

    init(
        id: UUID = UUID(),
        name: String,
        photoData: Data? = nil,
        unitPrice: Decimal,
        currentUnits: Int = 0,
        dateCreated: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.photoData = photoData
        self.unitPrice = unitPrice
        self.currentUnits = currentUnits
        self.dateCreated = dateCreated
    }
}

extension Sticker {
    /// The only place that changes `currentUnits`. Keeps it equal to the sum of
    /// `logEntries.quantityChange`, snapshots `unitPrice` on sales, and never attaches
    /// a correction to an event. The sticker must already be inserted into a context.
    func record(_ change: Int, type: LogEntryType, event: Event? = nil) {
        guard let context = modelContext else {
            assertionFailure("record() called on a sticker that is not in a ModelContext")
            return
        }
        guard currentUnits + change >= 0 else {
            assertionFailure("record() would make currentUnits negative")
            return
        }

        let entry = LogEntry(
            quantityChange: change,
            type: type,
            priceAtTime: type == .sale ? unitPrice : nil
        )
        context.insert(entry)
        logEntries.append(entry)
        entry.event = type == .correction ? nil : event
        currentUnits += change

        try? context.save()
    }

    /// Turns a draft into a normal sticker. The initial quantity goes through `record()`,
    /// so the "+N added" entry exists and `currentUnits` stays equal to the sum of entries.
    /// 0 units creates no entry, like a new sticker created with 0 units.
    func completeDraft(name: String, unitPrice: Decimal, initialUnits: Int) {
        self.name = name
        self.unitPrice = unitPrice
        isDraft = false
        if initialUnits > 0 {
            record(initialUnits, type: .added)
        } else {
            try? modelContext?.save()
        }
    }
}

extension Sticker {
    var totalValue: Decimal {
        Decimal(currentUnits) * unitPrice
    }

    /// Most recent of `dateCreated` and the dates of its log entries. Computed, not stored.
    var lastUpdated: Date {
        max(dateCreated, logEntries.map(\.date).max() ?? dateCreated)
    }
}
