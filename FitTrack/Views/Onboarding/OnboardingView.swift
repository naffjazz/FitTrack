import SwiftUI
import SwiftData

/// First-run setup. Saving creates the profile, and RootView switches to the tabs.
struct OnboardingView: View {
    @Environment(\.modelContext) private var context
    @State private var vm = ProfileFormViewModel()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Welcome to FitTrack")
                            .font(.title2.bold())
                        Text("Tell me about yourself and your goal. I'll set safe daily calorie and macro targets. You can change any of this later in Settings.")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
                ProfileFormView(vm: vm)
                Section {
                    Button {
                        vm.save(into: context, existing: nil)
                    } label: {
                        Text("Start tracking").font(.headline).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!vm.isValid)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Set up")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

#Preview {
    OnboardingView()
        .modelContainer(for: AppSchema.models, inMemory: true)
}
