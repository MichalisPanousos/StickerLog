import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            Tab("Inventory", systemImage: "square.grid.2x2") {
                InventoryView()
            }
            Tab("Events", systemImage: "bag") {
                EventsListView()
            }
        }
        .tint(Color.mintAccent)
        .preferredColorScheme(.light)  // light only, no dark mode support
    }
}
