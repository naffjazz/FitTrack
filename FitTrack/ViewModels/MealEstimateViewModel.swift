import Foundation
import Observation

/// "Describe your meal" → Claude estimate → fills the Add Food form for review.
@MainActor
@Observable
final class MealEstimateViewModel {
    var mealText = ""
    private(set) var isEstimating = false
    private(set) var estimate: MealEstimate?
    var errorMessage: String?

    private let claude: ClaudeService

    init(claude: ClaudeService = .shared) {
        self.claude = claude
    }

    var canEstimate: Bool {
        !isEstimating && mealText.trimmingCharacters(in: .whitespacesAndNewlines).count >= 3
    }

    func estimate(into form: AddFoodViewModel) async {
        guard canEstimate else { return }
        isEstimating = true
        errorMessage = nil
        defer { isEstimating = false }
        do {
            let result = try await claude.estimateMeal(mealText)
            estimate = result
            form.name = result.mealName
            form.caloriesText = Units.editable(result.calories, decimals: 0)
            form.proteinText = Units.editable(result.proteinG)
            form.carbsText = Units.editable(result.carbsG)
            form.fatText = Units.editable(result.fatG)
            form.source = "claude"
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    func clear() {
        mealText = ""
        estimate = nil
        errorMessage = nil
    }
}
