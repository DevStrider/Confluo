// The Filters sheet: date range, platforms and authors. Changes are sent to the server when the user taps Apply.
import SwiftUI

struct FiltersView: View {
    let model: FeedModel

    /// A copy of the filters being edited; Cancel throws it away.
    @State private var draft: FiltersState
    @Environment(\.dismiss) private var dismiss

    init(model: FeedModel) {
        self.model = model
        _draft = State(initialValue: model.filters)
    }

    var body: some View {
        NavigationStack {
            Form {
                dateSection
                platformSection
                authorSection
                Section {
                    Button("Reset All Filters") { draft = FiltersState() }
                        .disabled(draft.activeCount == 0)
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        let chosen = draft
                        dismiss()
                        Task { await model.apply(chosen) }
                    }
                }
            }
            .task { await model.loadFilterOptions() }
        }
    }

    // MARK: - Sections

    private var dateSection: some View {
        Section("Date") {
            Picker("Show posts from", selection: presetChoice) {
                ForEach(PresetChoice.allCases) { Text($0.title).tag($0) }
            }
            if case .custom(let from, let to) = draft.preset {
                DatePicker("From", selection: Binding(get: { from }, set: { draft.preset = .custom(from: $0, to: to) }),
                           in: ...to, displayedComponents: .date)
                DatePicker("To", selection: Binding(get: { to }, set: { draft.preset = .custom(from: from, to: $0) }),
                           in: from..., displayedComponents: .date)
            }
        }
    }

    private var platformSection: some View {
        Section {
            ForEach(Platform.allCases) { platform in
                Toggle(isOn: Binding(get: { draft.includes(platform) },
                                     set: { draft.setPlatform(platform, included: $0) })) {
                    Label { Text(label(for: platform)) } icon: { PlatformLogo(platform, size: 24) }
                }
            }
        } header: {
            Text("Accounts")
        } footer: {
            Text("At least one platform stays on.")
        }
    }

    private var authorSection: some View {
        Section {
            NavigationLink {
                AuthorPickerView(authors: model.authors, selection: $draft.authors)
            } label: {
                LabeledContent("Authors", value: draft.authors.isEmpty ? "All" : "\(draft.authors.count) selected")
            }
        } footer: {
            if let error = model.filterOptionsError { Text(error) }
        }
    }

    /// "Instagram · @handle" for a connected account, "Instagram · not connected" otherwise.
    private func label(for platform: Platform) -> String {
        guard let account = model.accounts.first(where: { $0.platform == platform }) else {
            return "\(platform.displayName) · not connected"
        }
        let handle = account.handle.hasPrefix("@") ? account.handle : "@\(account.handle)"
        return "\(platform.displayName) · \(handle)"
    }

    // MARK: - Date preset picker

    /// The picker's four options. Custom carries its dates in `draft.preset`, not here.
    private enum PresetChoice: CaseIterable, Identifiable {
        case all, today, last7Days, custom

        var id: Self { self }

        var title: String {
            switch self {
            case .all: "All"
            case .today: "Today"
            case .last7Days: "Last 7 Days"
            case .custom: "Custom"
            }
        }

        init(_ preset: DatePreset) {
            switch preset {
            case .all: self = .all
            case .today: self = .today
            case .last7Days: self = .last7Days
            case .custom: self = .custom
            }
        }
    }

    private var presetChoice: Binding<PresetChoice> {
        Binding(
            get: { PresetChoice(draft.preset) },
            set: { choice in
                guard choice != PresetChoice(draft.preset) else { return }  // keep the custom dates
                switch choice {
                case .all: draft.preset = .all
                case .today: draft.preset = .today
                case .last7Days: draft.preset = .last7Days
                case .custom:
                    // Start the custom range as the last 7 days, so both pickers show sensible dates.
                    let weekAgo = Calendar.current.date(byAdding: .day, value: -6, to: .now) ?? .now
                    draft.preset = .custom(from: weekAgo, to: .now)
                }
            }
        )
    }
}
