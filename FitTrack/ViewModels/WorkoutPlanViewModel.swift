import Foundation
import Observation
import SwiftData

/// Generating, regenerating and weekly-adjusting plans.
@MainActor
@Observable
final class WorkoutPlanViewModel {
    private(set) var isWorking = false
    private(set) var statusText = ""
    var errorMessage: String?
    /// An adjusted plan waiting for the user to accept or discard.
    var proposal: WeeklyPlan?

    private let claude: ClaudeService

    init(claude: ClaudeService = .shared) {
        self.claude = claude
    }

    var hasAPIKey: Bool { KeychainService.hasAPIKey }

    func generate(context: ModelContext, profile: UserProfile, weightTrend: String? = nil) async {
        let repo = WorkoutRepository(context: context)
        let snapshot = PlanProfileSnapshot(profile: profile)
        let history = repo.historySummary(profile: profile, weightTrend: weightTrend)
        await run("Building your plan…") {
            let plan = try await self.claude.generatePlan(
                prompt: PlanPromptBuilder.generationPrompt(profile: snapshot, history: history),
                profile: snapshot)
            repo.activate(plan, source: "generated")
        }
    }

    /// Weekly check-in: asks Claude for an adjusted plan and holds it for review.
    func proposeAdjustment(context: ModelContext, profile: UserProfile, weightTrend: String? = nil) async {
        let repo = WorkoutRepository(context: context)
        guard let current = repo.activePlan()?.plan else {
            await generate(context: context, profile: profile, weightTrend: weightTrend)
            return
        }
        let snapshot = PlanProfileSnapshot(profile: profile)
        let history = repo.historySummary(profile: profile, weightTrend: weightTrend)
        await run("Reviewing your week…") {
            self.proposal = try await self.claude.generatePlan(
                prompt: PlanPromptBuilder.adjustmentPrompt(profile: snapshot, currentPlan: current, history: history),
                profile: snapshot)
        }
    }

    func acceptProposal(context: ModelContext) {
        guard let proposal else { return }
        WorkoutRepository(context: context).activate(proposal, source: "adjusted")
        self.proposal = nil
    }

    private func run(_ status: String, _ work: @escaping @MainActor () async throws -> Void) async {
        guard !isWorking else { return }
        isWorking = true
        statusText = status
        errorMessage = nil
        defer { isWorking = false }
        do {
            try await work()
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}
