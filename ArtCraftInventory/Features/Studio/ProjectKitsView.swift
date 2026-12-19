import SwiftUI

struct ProjectKitsView: View {
    @ObservedObject var store: SupplyStore
    @State private var showingNewKitSheet = false
    @State private var kitBeingEdited: ProjectKit?
    @State private var kitBeingShared: ProjectKit?
    @State private var craftFeedbackMessage: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                summaryHeaderCard

                if store.projectKits.isEmpty {
                    emptyStateCard
                } else {
                    ForEach(store.projectKits) { kit in
                        kitCard(kit)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .glassScreenBackground()
        .liquidGlassScrollEdge()
        .navigationTitle("Project Kits")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingNewKitSheet = true
                } label: {
                    Image(systemName: "plus")
                }
                .tint(Theme.blueAccent)
                .accessibilityLabel("Create Project Kit")
            }
        }
        .sheet(isPresented: $showingNewKitSheet) {
            ProjectKitFormView(store: store, existingKit: nil)
        }
        .sheet(item: $kitBeingEdited) { kit in
            ProjectKitFormView(store: store, existingKit: kit)
        }
        .sheet(item: $kitBeingShared) { kit in
            ActivityShareSheet(
                text: kit.shareText(using: store.supplies),
                subject: kit.name
            )
            .presentationDetents([.medium, .large])
        }
        .alert("Project Crafted", isPresented: Binding(
            get: { craftFeedbackMessage != nil },
            set: { if !$0 { craftFeedbackMessage = nil } }
        )) {
            Button("OK", role: .cancel) { craftFeedbackMessage = nil }
        } message: {
            Text(craftFeedbackMessage ?? "")
        }
    }

    private var readyKitCount: Int {
        store.projectKits.filter { $0.canCraft(count: 1, using: store.supplies) }.count
    }

    private var totalCraftedCount: Int {
        store.projectKits.reduce(0) { $0 + $1.timesCrafted }
    }

    private var summaryHeaderCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Recipe & Kit Studio")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.86))
                    Text("\(store.projectKits.count) Saved Kit\(store.projectKits.count == 1 ? "" : "s")")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                }
                Spacer()
                Image(systemName: "tray.full.fill")
                    .font(.title2)
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(10)
                    .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            HStack(spacing: 10) {
                Label("\(readyKitCount) Ready Now", systemImage: "checkmark.seal.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.16), in: Capsule())

                Label("\(totalCraftedCount) Crafted Total", systemImage: "sparkles")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.16), in: Capsule())
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.heroGradient, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
        .shadow(color: Theme.primary.opacity(0.24), radius: 14, x: 0, y: 7)
    }

    private var emptyStateCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "square.stack.3d.up.fill")
                .font(.largeTitle)
                .foregroundStyle(Theme.blueAccent)
            Text("No Project Kits Yet")
                .font(.headline)
            Text("Bundle paints, brushes, canvases, or paper into a reusable kit recipe. Crafto checks availability and deducts all materials in one tap.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button {
                showingNewKitSheet = true
            } label: {
                Label("Create Your First Kit", systemImage: "plus.circle.fill")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .cardStyle()
    }

    private func kitCard(_ kit: ProjectKit) -> some View {
        let craftable = kit.craftableCount(using: store.supplies)
        let missing = kit.missingIngredients(using: store.supplies)
        let cost = kit.materialCost(using: store.supplies)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                CategoryIconView(category: kit.category, size: 42)

                VStack(alignment: .leading, spacing: 3) {
                    Text(kit.name)
                        .font(.headline)
                    Text("\(kit.category.rawValue) • ~\(kit.estimatedCraftMinutes) min • \(String(format: "$%.2f", cost))/kit")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                HStack(spacing: 8) {
                    Button {
                        kitBeingShared = kit
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.blueAccent)
                            .frame(width: 34, height: 34)
                            .liquidGlassCircle(interactive: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Share \(kit.name)")

                    Menu {
                        Button {
                            kitBeingEdited = kit
                        } label: {
                            Label("Edit Kit", systemImage: "pencil")
                        }
                        Button {
                            kitBeingShared = kit
                        } label: {
                            Label("Share Recipe", systemImage: "square.and.arrow.up")
                        }
                        Button(role: .destructive) {
                            store.deleteProjectKit(id: kit.id)
                        } label: {
                            Label("Delete Kit", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 34, height: 34)
                            .liquidGlassCircle(interactive: true)
                    }
                    .accessibilityLabel("More actions for \(kit.name)")
                }
            }

            HStack(spacing: 8) {
                if craftable > 0 {
                    Label("Can make \(craftable)", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.teal)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Theme.teal.opacity(0.14), in: Capsule())
                } else {
                    Label("Missing \(missing.count) item\(missing.count == 1 ? "" : "s")", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.amber)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Theme.amber.opacity(0.15), in: Capsule())
                }

                if kit.timesCrafted > 0 {
                    Text("Crafted \(kit.timesCrafted)×")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }

            if !kit.ingredients.isEmpty {
                VStack(spacing: 6) {
                    ForEach(kit.ingredients) { ingredient in
                        let available = kit.availableQuantity(for: ingredient, in: store.supplies)
                        let hasEnough = available >= ingredient.quantityRequired
                        let linkedSupply = store.supply(withID: ingredient.supplyID)

                        if let linkedSupply {
                            NavigationLink {
                                SupplyDetailView(store: store, supplyID: linkedSupply.id)
                            } label: {
                                ingredientRowContent(
                                    name: linkedSupply.name,
                                    required: ingredient.quantityRequired,
                                    available: available,
                                    hasEnough: hasEnough,
                                    showChevron: true
                                )
                            }
                            .buttonStyle(.plain)
                        } else {
                            ingredientRowContent(
                                name: kit.displayName(for: ingredient, in: store.supplies),
                                required: ingredient.quantityRequired,
                                available: available,
                                hasEnough: hasEnough,
                                showChevron: false
                            )
                        }
                    }
                }
                .padding(10)
                .background(Theme.lavenderSurface.opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            if !kit.notes.trimmed.isEmpty {
                Text(kit.notes)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                Button {
                    if store.craftProjectKit(id: kit.id, count: 1) {
                        craftFeedbackMessage = "Deducted materials for 1 × \(kit.name) from inventory."
                    }
                } label: {
                    Label("Craft 1 Kit (-Materials)", systemImage: "hammer.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            craftable > 0 ? AnyShapeStyle(Theme.primaryGradient) : AnyShapeStyle(Color.secondary.opacity(0.3)),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                }
                .buttonStyle(.plain)
                .disabled(craftable == 0)
            }
        }
        .cardStyle()
    }

    private func ingredientRowContent(
        name: String,
        required: Int,
        available: Int,
        hasEnough: Bool,
        showChevron: Bool
    ) -> some View {
        HStack(spacing: 8) {
            Image(systemName: hasEnough ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.caption)
                .foregroundStyle(hasEnough ? Theme.teal : Theme.coral)
            Text(name)
                .font(.caption.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
            Spacer()
            Text("Need \(required) • Have \(available)")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(hasEnough ? .secondary : Theme.coral)
            if showChevron {
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .contentShape(Rectangle())
    }
}

struct ProjectKitFormView: View {
    @ObservedObject var store: SupplyStore
    let existingKit: ProjectKit?

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var category: SupplyCategory = .painting
    @State private var estimatedMinutes = 45
    @State private var notes = ""
    @State private var ingredients: [ProjectKitIngredient] = []
    @State private var showingSupplyPicker = false
    @State private var nameError: String?

    init(store: SupplyStore, existingKit: ProjectKit?) {
        self.store = store
        self.existingKit = existingKit
        _name = State(initialValue: existingKit?.name ?? "")
        _category = State(initialValue: existingKit?.category ?? .painting)
        _estimatedMinutes = State(initialValue: existingKit?.estimatedCraftMinutes ?? 45)
        _notes = State(initialValue: existingKit?.notes ?? "")
        _ingredients = State(initialValue: existingKit?.ingredients ?? [])
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    FormCard(title: "Project Details", systemImage: "tray.full.fill") {
                        IconTextField(
                            placeholder: "Kit or project name",
                            systemImage: "sparkles",
                            text: $name,
                            capitalization: .words,
                            errorMessage: nameError
                        )

                        Text("Category")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(SupplyCategory.allCases) { item in
                                    FilterChip(
                                        title: item.rawValue,
                                        systemImage: item.icon,
                                        isSelected: category == item
                                    ) {
                                        category = item
                                    }
                                }
                            }
                        }

                        Stepper(value: $estimatedMinutes, in: 10...600, step: 15) {
                            HStack {
                                Text("Estimated Craft Time")
                                    .font(.subheadline)
                                Spacer()
                                Text("\(estimatedMinutes) min")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.blueAccent)
                            }
                        }
                    }

                    FormCard(title: "Required Supplies (\(ingredients.count))", systemImage: "shippingbox.fill") {
                        if ingredients.isEmpty {
                            Text("Select supplies from your inventory and set how many units each project consumes.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach($ingredients) { $ingredient in
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(ingredient.supplyNameSnapshot)
                                            .font(.subheadline.weight(.semibold))
                                            .lineLimit(1)
                                        let available = store.supply(withID: ingredient.supplyID)?.quantity ?? 0
                                        Text("Available: \(available) pcs")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Stepper("\(ingredient.quantityRequired)x", value: $ingredient.quantityRequired, in: 1...99)
                                        .fixedSize()
                                    Button(role: .destructive) {
                                        ingredients.removeAll { $0.id == ingredient.id }
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.caption)
                                    }
                                    .buttonStyle(.plain)
                                }
                                Divider()
                            }
                        }

                        Button {
                            showingSupplyPicker = true
                        } label: {
                            Label("Add Supply to Recipe", systemImage: "plus.circle.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.blueAccent)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .liquidGlassRoundedRect(cornerRadius: 12, interactive: true)
                        }
                        .buttonStyle(.plain)
                        .disabled(store.supplies.isEmpty)
                    }

                    FormCard(title: "Studio Notes", systemImage: "note.text") {
                        TextField("Prep steps, drying notes, canvas size...", text: $notes, axis: .vertical)
                            .lineLimit(3...6)
                            .font(.subheadline)
                    }
                }
                .padding(16)
            }
            .glassScreenBackground()
            .liquidGlassScrollEdge()
            .navigationTitle(existingKit == nil ? "New Project Kit" : "Edit Project Kit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(existingKit == nil ? "Create" : "Save") {
                        saveKit()
                    }
                    .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showingSupplyPicker) {
                KitSupplyPickerSheet(
                    supplies: store.supplies,
                    alreadySelectedIDs: Set(ingredients.map(\.supplyID))
                ) { selected in
                    if !ingredients.contains(where: { $0.supplyID == selected.id }) {
                        ingredients.append(
                            ProjectKitIngredient(
                                supplyID: selected.id,
                                supplyNameSnapshot: selected.name,
                                quantityRequired: 1
                            )
                        )
                    }
                }
            }
        }
    }

    private func saveKit() {
        let trimmedName = name.trimmed
        guard !trimmedName.isEmpty else {
            nameError = "Project kit name is required."
            return
        }
        nameError = nil

        if var existingKit {
            existingKit.name = trimmedName
            existingKit.category = category
            existingKit.estimatedCraftMinutes = estimatedMinutes
            existingKit.notes = notes.trimmed
            existingKit.ingredients = ingredients
            store.updateProjectKit(existingKit)
        } else {
            let newKit = ProjectKit(
                name: trimmedName,
                category: category,
                notes: notes.trimmed,
                estimatedCraftMinutes: estimatedMinutes,
                ingredients: ingredients
            )
            store.addProjectKit(newKit)
        }
        dismiss()
    }
}

private struct KitSupplyPickerSheet: View {
    let supplies: [Supply]
    let alreadySelectedIDs: Set<UUID>
    let onSelect: (Supply) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var filtered: [Supply] {
        guard !query.trimmed.isEmpty else { return supplies }
        return supplies.filter { $0.matches(searchQuery: query) }
    }

    var body: some View {
        NavigationStack {
            List(filtered) { supply in
                let isAlreadyAdded = alreadySelectedIDs.contains(supply.id)
                Button {
                    onSelect(supply)
                    dismiss()
                } label: {
                    HStack(spacing: 12) {
                        ProductThumbnailView(supply: supply, size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(supply.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text("\(supply.category.rawValue) • \(supply.quantity) pcs • \(supply.storageLocation)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: isAlreadyAdded ? "checkmark.circle.fill" : "plus.circle.fill")
                            .foregroundStyle(isAlreadyAdded ? Theme.teal : Theme.blueAccent)
                    }
                }
                .disabled(isAlreadyAdded)
            }
            .searchable(text: $query, prompt: "Search inventory supplies")
            .navigationTitle("Select Supply")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}
