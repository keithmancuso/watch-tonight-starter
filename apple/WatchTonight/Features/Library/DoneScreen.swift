import SwiftUI
import WatchTonightKit

/// Completed / Abandoned / Not Interested rows (UI-SPEC §6.2): a `List` with sections, uniform swipe actions,
/// oldest created first (sorted by the Kit). Tap → detail over `completed + abandoned + notInterested`.
struct DoneScreen: View {
    @Environment(ShowStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsSettings = false

    private var sequence: [Show] { store.lists.detailSequence(for: .done) }

    var body: some View {
        Group {
            switch store.phase {
            case .idle, .loadingInitial:
                if store.shows.isEmpty { placeholders } else { list }
            case .failedInitial(let error):
                if store.shows.isEmpty {
                    EmptyState(kind: .error(message: error.errorDescription ?? ""),
                               primary: { Task { await store.refresh(.manual) } },
                               secondary: { showsSettings = true })
                } else {
                    list
                }
            case .loaded:
                if sequence.isEmpty {
                    ScrollView {
                        EmptyState(kind: .nothingDone)
                            .frame(maxWidth: .infinity, minHeight: 320)
                        FooterStatus().padding(.horizontal, WTSpacing.lg)
                    }
                    .refreshable { await store.refresh(.manual) }
                } else {
                    list
                }
            }
        }
        .wtSoftEdge(.top)
        .navigationTitle(AppTab.done.title)
        .modifier(LibraryTitleMode())
        .modifier(TabSubtitle(tab: .done))
        .toolbar { PlatformToolbarItems(context: ToolbarContext(tab: .done)) }
        .sheet(isPresented: $showsSettings) {
            NavigationStack { SettingsScreen() }
                .presentationSizing(.form)
        }
    }

    private var list: some View {
        List {
            section("Completed", systemImage: "checkmark.circle", shows: store.lists.completed)
            section("Abandoned", systemImage: "hand.wave", shows: store.lists.abandoned)
            section("Not Interested", systemImage: "nosign", shows: store.lists.notInterested)
            Section {
                FooterStatus()
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
        }
        .modifier(DoneListStyle())
        .refreshable { await store.refresh(.manual) }
        .animation(WTMotion.resolved(WTMotion.layout, reduceMotion: reduceMotion), value: sequence.map(\.id))
    }

    @ViewBuilder
    private func section(_ title: LocalizedStringKey, systemImage: String, shows: [Show]) -> some View {
        if !shows.isEmpty {
            Section {
                ForEach(shows) { show in
                    DoneRow(show: show, sequence: sequence)
                        .listRowBackground(WTColor.card)
                }
            } header: {
                HStack(alignment: .firstTextBaseline, spacing: WTSpacing.sm) {
                    Label(title, systemImage: systemImage)
                    Text("\(shows.count)").monospacedDigit().foregroundStyle(.tertiary)
                }
                .font(WTFont.sectionHeader)
                .foregroundStyle(.secondary)
                .textCase(nil)
                .accessibilityAddTraits(.isHeader)
            }
        }
    }

    private var placeholders: some View {
        List {
            ForEach(0..<8, id: \.self) { _ in
                PlaceholderCard(style: .row)
                    .listRowBackground(WTColor.card)
            }
        }
        .modifier(DoneListStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Loading shows"))
    }
}
