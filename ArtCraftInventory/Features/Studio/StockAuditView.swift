import SwiftUI

struct StockAuditView: View {
    @ObservedObject var store: SupplyStore
    let initialLocation: String?

    @Environment(\.dismiss) private var dismiss
    @State private var selectedLocation: String
    @State private var searchText = ""
    @State private var countedQuantities: [UUID: Int] = [:]
    @State private var appliedSummary: String?

    init(store: SupplyStore, initialLocation: String? = nil) {
        self.store = store
        self.initialLocation = initialLocation
        _selectedLocation = State(initialValue: initialLocation ?? "All Locations")
    }

    private var locationOptions: [String] {
        let locations = Set(
            store.supplies
                .map { $0.storageLocation.trimmed.isEmpty ? "Unassigned Shelf" : $0.storageLocation.trimmed }
        )
        return ["All Locations"] + locations.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    private var visibleSupplies: [Supply] {
        store.supplies.filter { supply in
            let loc = supply.storageLocation.trimmed.isEmpty ? "Unassigned Shelf" : supply.storageLocation.trimmed
            let matchesLocation = selectedLocation == "All Locations" || loc == selectedLocation
            let matchesSearch = searchText.trimmed.isEmpty || supply.matches(searchQuery: searchText)
            return matchesLocation && matchesSearch
        }
    }

    private var pendingChangesCount: Int {
        store.supplies.reduce(0) { count, supply in
            let counted = countedQuantities[supply.id] ?? supply.quantity
            return count + (counted != supply.quantity ? 1 : 0)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                locationFilterStrip

                List {
                    if visibleSupplies.isEmpty {
                        ContentUnavailableView(
                            "No Supplies to Audit",
                            systemImage: "checklist.checked",
                            description: Text("Try selecting another shelf or clearing your search filter.")
                        )
                    } else {
                        ForEach(visibleSupplies) { supply in
                            auditRow(for: supply)
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            }
            .glassScreenBackground()
            .searchable(text: $searchText, prompt: "Filter shelf items")
            .navigationTitle("Physical Stock Audit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply (\(pendingChangesCount))") {
                        let adjusted = store.applyStockAudit(countedQuantities)
                        appliedSummary = "Reconciled \(adjusted) supply record\(adjusted == 1 ? "" : "s")."
                    }
                    .fontWeight(.semibold)
                    .disabled(pendingChangesCount == 0)
                }
            }
            .onAppear {
                seedInitialCounts()
            }
            .alert("Stock Audit Applied", isPresented: Binding(
                get: { appliedSummary != nil },
                set: { if !$0 { appliedSummary = nil } }
            )) {
                Button("Done") {
                    appliedSummary = nil
                    dismiss()
                }
            } message: {
                Text(appliedSummary ?? "")
            }
        }
    }

    private var locationFilterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(locationOptions, id: \.self) { location in
                    FilterChip(
                        title: location,
                        systemImage: location == "All Locations" ? "square.grid.2x2" : "archivebox.fill",
                        isSelected: selectedLocation == location
                    ) {
                        selectedLocation = location
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
    }

    private func auditRow(for supply: Supply) -> some View {
        let binding = Binding<Int>(
            get: { countedQuantities[supply.id] ?? supply.quantity },
            set: { countedQuantities[supply.id] = max(0, $0) }
        )
        let delta = binding.wrappedValue - supply.quantity

        return HStack(spacing: 12) {
            ProductThumbnailView(supply: supply, size: 42)

            VStack(alignment: .leading, spacing: 3) {
                Text(supply.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text("\(supply.storageLocation) • Recorded: \(supply.quantity)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if delta != 0 {
                    Text(delta > 0 ? "Variance: +\(delta)" : "Variance: \(delta)")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(delta > 0 ? Theme.teal : Theme.coral)
                } else {
                    Text("Matches recorded count")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            HStack(spacing: 6) {
                Button {
                    binding.wrappedValue = max(0, binding.wrappedValue - 1)
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(binding.wrappedValue > 0 ? Theme.purpleAccent : .secondary.opacity(0.4))
                }
                .buttonStyle(.plain)
                .disabled(binding.wrappedValue <= 0)

                Text("\(binding.wrappedValue)")
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .frame(minWidth: 28)
                    .contentTransition(.numericText())

                Button {
                    binding.wrappedValue += 1
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(Theme.blueAccent)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 4)
    }

    private func seedInitialCounts() {
        for supply in store.supplies where countedQuantities[supply.id] == nil {
            countedQuantities[supply.id] = supply.quantity
        }
    }
}
