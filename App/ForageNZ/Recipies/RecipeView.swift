//
//  RecipeView.swift
//  ForageNZ
//
//  Created by Inti Albuquerque on 26/10/2026.
//

import SwiftUI
import DesignLibrary

struct RecipeView: View {
    @Environment(\.dismiss) private var dismiss
    
    private struct RecipeModel {
        
        let recipe: Recipe
        let card: RecipeCard
    }

    private let recipes: [RecipeModel]

    init(recipies: [Recipe]) {
        recipes = recipies.map { .init(recipe: $0, card: .init(method: $0.method)) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: .large) {
                ForEach(recipes.enumerated(), id: \.offset) { index, entry in
                    if index > 0 {
                        Divider()
                    }
                    RecipeSection(title: entry.recipe.title, card: entry.card, sourceURL: entry.recipe.sourceURL)
                }
            }
            .padding(.all, .medium)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("Recipes")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button {
                    dismiss()
                }
                label: {
                    Text("Close")
                }
            }
        }
    }
}

private struct RecipeSection: View {
    let title: String
    let card: RecipeCard
    let sourceURL: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: .medium) {
            header

            if card.steps.isEmpty && card.ingredients.isEmpty {
                Text("No method written yet.")
                    .font(.callout)
                    .italic()
                    .foregroundStyle(.secondary)
            }

            if !card.ingredients.isEmpty {
                ingredients
            }

            if !card.steps.isEmpty {
                method
            }

            if !card.notes.isEmpty {
                remark(image: Image(.cilLightbulb), text: card.notes.joined(separator: .space))
            }

            if let sourceURL {
                source(sourceURL)
            }
        }
    }

    private func source(_ url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: .xxSmall) {
                Image(systemName: "globe")
                    .icon(size: .small, color: .accent)
                Text("View Source Recipe")
                    .font(.callout)
                    .bold()
            }
        }
        .accessibilityHint(Text(url.host() ?? url.absoluteString))
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: .xxSmall) {
            HStack(alignment: .firstTextBaseline, spacing: .xxSmall) {
                Image(.chefHat)
                    .icon(size: .small, color: .primary)
                    .accessibilityHidden(true)
                // One step above the section headers below it (callout), as the card's title,
                // with the same small icon they use.
                Text(title)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
            }

            if !card.yield.isEmpty {
                HStack(spacing: .xxSmall) {
                    Image(.forkKnife)
                        .icon(size: .small, color: .primary)
                    Text(card.yield.joined(separator: .dotSeparator))
                        .font(.footnote)
                        .bold()
                        .foregroundStyle(.tint)
                }
            }

            if !card.lede.isEmpty {
                remark(image: Image(systemName: "info.circle"), text: card.lede.joined(separator: .space))
            }
        }
    }

    private var ingredients: some View {
        VStack(alignment: .leading, spacing: .xxSmall) {
            SectionHeader(image: Image(.basket2), title: "Ingredients")

            ForEach(Array(card.ingredients.enumerated()), id: \.offset) { _, group in
                VStack(alignment: .leading, spacing: .xxxSmall) {
                    if let name = group.name {
                        Text(name)
                            .font(.footnote)
                            .bold()
                            .foregroundStyle(.secondary)
                            .padding(.top, .xxSmall)
                    }
                    ForEach(Array(group.items.enumerated()), id: \.offset) { _, item in
                        HStack(alignment: .top, spacing: .xSmall) {
                            Text(String.bullet)
                                .foregroundStyle(.tint)
                                .accessibilityHidden(true)
                            Text(item)
                        }
                        .font(.callout)
                    }
                }
            }

            ForEach(card.ingredientNotes, id: \.self) { note in
                Text(note)
                    .font(.footnote)
                    .italic()
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var method: some View {
        VStack(alignment: .leading, spacing: .xSmall) {
            SectionHeader(image: Image(.pot), title: "Method")

            ForEach(Array(card.steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: .xSmall) {
                    Text("\(index + 1)")
                        .font(.callout.monospacedDigit())
                        .bold()
                        .foregroundStyle(.tint)
                        .accessibilityLabel("Step \(index + 1)")
                    stepText(step)
                        .font(.callout)
                }
            }
        }
    }

    private func stepText(_ step: RecipeCard.Step) -> Text {
        guard let label = step.label else {
            return Text(step.text)
        }
        return Text("\(Text("\(label):").bold()) \(step.text)")
    }

    private func remark(image: Image, text: String) -> some View {
        HStack(alignment: .top, spacing: .xxSmall) {
            image
                .icon(size: .small, color: .secondary)
            Text(text)
                .font(.footnote)
                .italic()
                .foregroundStyle(.secondary)
        }
    }
}
