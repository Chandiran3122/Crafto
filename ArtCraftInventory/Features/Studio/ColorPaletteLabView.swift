import SwiftUI

struct ColorPaletteLabView: View {
    @ObservedObject var store: SupplyStore
    @State private var showingNewRecipeSheet = false
    @State private var recipeBeingEdited: ColorRecipe?
    @State private var recipeBeingShared: ColorRecipe?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                labHeaderCard

                if store.colorRecipes.isEmpty {
                    emptyStateCard
                } else {
                    ForEach(store.colorRecipes) { recipe in
                        recipeCard(recipe)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .glassScreenBackground()
        .liquidGlassScrollEdge()
        .navigationTitle("Color Palette Lab")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingNewRecipeSheet = true
                } label: {
                    Image(systemName: "plus")
                }
                .tint(Theme.purpleAccent)
                .accessibilityLabel("New Color Recipe")
            }
        }
        .sheet(isPresented: $showingNewRecipeSheet) {
            ColorRecipeFormView(store: store, existingRecipe: nil)
        }
        .sheet(item: $recipeBeingEdited) { recipe in
            ColorRecipeFormView(store: store, existingRecipe: recipe)
        }
        .sheet(item: $recipeBeingShared) { recipe in
            ActivityShareSheet(text: recipe.shareText, subject: recipe.name)
                .presentationDetents([.medium, .large])
        }
    }

    private var labHeaderCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Custom Pigment Recipes")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.86))
                    Text("\(store.colorRecipes.count) Saved Shade\(store.colorRecipes.count == 1 ? "" : "s")")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                }
                Spacer()
                Image(systemName: "paintpalette.fill")
                    .font(.title2)
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(10)
                    .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            Text("Save exact part ratios, auto-blend preview swatches, and track whether every linked pigment is in stock.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.85))
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.heroGradient, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
        .shadow(color: Theme.primary.opacity(0.24), radius: 14, x: 0, y: 7)
    }

    private var emptyStateCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "drop.halffull")
                .font(.largeTitle)
                .foregroundStyle(Theme.purpleAccent)
            Text("No Color Recipes Yet")
                .font(.headline)
            Text("Record custom paint or ink mixes with exact part ratios linked straight to your studio pigments.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button {
                showingNewRecipeSheet = true
            } label: {
                Label("Mix First Color Recipe", systemImage: "plus.circle.fill")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .cardStyle()
    }

    private func recipeCard(_ recipe: ColorRecipe) -> some View {
        let allInStock = recipe.allPigmentsInStock(using: store.supplies)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(hex: recipe.mixedHex))
                    .frame(width: 58, height: 58)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Color.white.opacity(0.45), lineWidth: 1.5)
                    )
                    .shadow(color: Color(hex: recipe.mixedHex).opacity(0.35), radius: 8, x: 0, y: 4)

                VStack(alignment: .leading, spacing: 3) {
                    Text(recipe.name)
                        .font(.headline)
                    Text("\(recipe.finish.rawValue) • #\(recipe.mixedHex)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    Label(
                        allInStock ? "All Pigments In Stock" : "Missing Linked Pigment",
                        systemImage: allInStock ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                    )
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(allInStock ? Theme.teal : Theme.amber)
                }

                Spacer()

                HStack(spacing: 8) {
                    Button {
                        recipeBeingShared = recipe
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.blueAccent)
                            .frame(width: 34, height: 34)
                            .liquidGlassCircle(interactive: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Share \(recipe.name)")

                    Menu {
                        Button {
                            recipeBeingEdited = recipe
                        } label: {
                            Label("Edit Formula", systemImage: "pencil")
                        }
                        Button {
                            recipeBeingShared = recipe
                        } label: {
                            Label("Share Color Recipe", systemImage: "square.and.arrow.up")
                        }
                        Button(role: .destructive) {
                            store.deleteColorRecipe(id: recipe.id)
                        } label: {
                            Label("Delete Recipe", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 34, height: 34)
                            .liquidGlassCircle(interactive: true)
                    }
                    .accessibilityLabel("More actions for \(recipe.name)")
                }
            }

            if !recipe.components.isEmpty {
                VStack(spacing: 6) {
                    ForEach(recipe.components) { component in
                        HStack(spacing: 8) {
                            SwatchCircle(hex: component.hexSwatch, size: 16)
                            Text(component.pigmentName)
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                            Spacer()
                            Text("\(component.parts) pt\(component.parts == 1 ? "" : "s")")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Theme.purpleAccent)
                        }
                    }
                }
                .padding(10)
                .background(Theme.lavenderSurface.opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            if !recipe.surfaceNotes.trimmed.isEmpty {
                Text(recipe.surfaceNotes)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .cardStyle()
    }
}

struct ColorRecipeFormView: View {
    @ObservedObject var store: SupplyStore
    let existingRecipe: ColorRecipe?

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var finish: ColorFinish = .matte
    @State private var surfaceNotes = ""
    @State private var components: [ColorMixComponent] = []
    @State private var autoBlend = true
    @State private var selectedColor = Color(hex: "6E4FDB")

    @State private var customPigmentName = ""
    @State private var customPigmentColor = Color(hex: "3569E6")
    @State private var showingInventoryPicker = false
    @State private var nameError: String?

    init(store: SupplyStore, existingRecipe: ColorRecipe?) {
        self.store = store
        self.existingRecipe = existingRecipe
        _name = State(initialValue: existingRecipe?.name ?? "")
        _finish = State(initialValue: existingRecipe?.finish ?? .matte)
        _surfaceNotes = State(initialValue: existingRecipe?.surfaceNotes ?? "")
        _components = State(initialValue: existingRecipe?.components ?? [])
        _selectedColor = State(initialValue: Color(hex: existingRecipe?.mixedHex ?? "6E4FDB"))
    }

    private var previewHex: String {
        if autoBlend, !components.isEmpty {
            return ColorRecipe.blendHex(from: components)
        }
        return selectedColor.hexString
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    FormCard(title: "Mixed Shade Preview", systemImage: "paintpalette.fill") {
                        HStack(spacing: 14) {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(Color(hex: previewHex))
                                .frame(width: 68, height: 68)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .stroke(Color.white.opacity(0.45), lineWidth: 1.5)
                                )
                            VStack(alignment: .leading, spacing: 4) {
                                Text(name.trimmed.isEmpty ? "Custom Color Mix" : name.trimmed)
                                    .font(.headline)
                                Text("#\(previewHex) • \(finish.rawValue)")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }

                        IconTextField(
                            placeholder: "Shade name (e.g. Sage Olive)",
                            systemImage: "eyedropper.full",
                            text: $name,
                            capitalization: .words,
                            errorMessage: nameError
                        )

                        Picker("Finish", selection: $finish) {
                            ForEach(ColorFinish.allCases) { item in
                                Text(item.rawValue).tag(item)
                            }
                        }
                        .pickerStyle(.menu)

                        Toggle("Auto-Blend Swatch from Ratios", isOn: $autoBlend)
                            .font(.subheadline)

                        if !autoBlend || components.isEmpty {
                            ColorPicker("Custom Target Swatch", selection: $selectedColor, supportsOpacity: false)
                                .font(.subheadline)
                        }
                    }

                    FormCard(title: "Pigment Ratios (\(components.count))", systemImage: "slider.horizontal.3") {
                        if !components.isEmpty {
                            ForEach($components) { $component in
                                HStack(spacing: 10) {
                                    SwatchCircle(hex: component.hexSwatch, size: 22)
                                    Text(component.pigmentName)
                                        .font(.subheadline.weight(.medium))
                                        .lineLimit(1)
                                    Spacer()
                                    Stepper("\(component.parts) pt\(component.parts == 1 ? "" : "s")", value: $component.parts, in: 1...50)
                                        .fixedSize()
                                    Button(role: .destructive) {
                                        components.removeAll { $0.id == component.id }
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
                            showingInventoryPicker = true
                        } label: {
                            Label("Add Pigment from Inventory", systemImage: "plus.circle.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.blueAccent)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .liquidGlassRoundedRect(cornerRadius: 12, interactive: true)
                        }
                        .buttonStyle(.plain)
                        .disabled(store.supplies.isEmpty)

                        Divider()

                        HStack(spacing: 8) {
                            ColorPicker("", selection: $customPigmentColor, supportsOpacity: false)
                                .labelsHidden()
                            TextField("Or type custom pigment", text: $customPigmentName)
                                .textFieldStyle(.roundedBorder)
                            Button("Add") {
                                let trimmed = customPigmentName.trimmed
                                guard !trimmed.isEmpty else { return }
                                components.append(
                                    ColorMixComponent(
                                        pigmentName: trimmed,
                                        hexSwatch: customPigmentColor.hexString,
                                        parts: 1
                                    )
                                )
                                customPigmentName = ""
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(customPigmentName.trimmed.isEmpty)
                        }
                    }

                    FormCard(title: "Surface & Medium Notes", systemImage: "note.text") {
                        TextField("Ratio notes, medium, paper/canvas surface...", text: $surfaceNotes, axis: .vertical)
                            .lineLimit(3...5)
                            .font(.subheadline)
                    }
                }
                .padding(16)
            }
            .glassScreenBackground()
            .liquidGlassScrollEdge()
            .navigationTitle(existingRecipe == nil ? "New Color Recipe" : "Edit Color Recipe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(existingRecipe == nil ? "Save" : "Update") {
                        saveRecipe()
                    }
                    .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showingInventoryPicker) {
                PigmentSupplyPickerSheet(
                    supplies: store.supplies,
                    alreadySelectedIDs: Set(components.compactMap(\.supplyID))
                ) { supply in
                    if let existingIndex = components.firstIndex(where: { $0.supplyID == supply.id }) {
                        components[existingIndex].parts = min(20, components[existingIndex].parts + 1)
                    } else {
                        components.append(
                            ColorMixComponent(
                                supplyID: supply.id,
                                pigmentName: supply.name,
                                hexSwatch: supply.swatchHex,
                                parts: 1
                            )
                        )
                    }
                }
            }
        }
    }

    private func saveRecipe() {
        let trimmed = name.trimmed
        guard !trimmed.isEmpty else {
            nameError = "Color recipe name is required."
            return
        }
        nameError = nil

        if var existingRecipe {
            existingRecipe.name = trimmed
            existingRecipe.finish = finish
            existingRecipe.components = components
            existingRecipe.mixedHex = previewHex
            existingRecipe.surfaceNotes = surfaceNotes.trimmed
            store.updateColorRecipe(existingRecipe)
        } else {
            let recipe = ColorRecipe(
                name: trimmed,
                finish: finish,
                mixedHex: previewHex,
                surfaceNotes: surfaceNotes.trimmed,
                components: components
            )
            store.addColorRecipe(recipe)
        }
        dismiss()
    }
}

private struct PigmentSupplyPickerSheet: View {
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
                        SwatchCircle(hex: supply.swatchHex, size: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(supply.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text("\(supply.brand.isEmpty ? supply.category.rawValue : supply.brand) • \(supply.quantity) pcs")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: isAlreadyAdded ? "checkmark.circle.fill" : "plus.circle.fill")
                            .foregroundStyle(isAlreadyAdded ? Theme.teal : Theme.purpleAccent)
                    }
                }
                .disabled(isAlreadyAdded)
            }
            .searchable(text: $query, prompt: "Search paints or pigments")
            .navigationTitle("Pick Inventory Pigment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}
