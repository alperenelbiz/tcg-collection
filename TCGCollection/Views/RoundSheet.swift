import SwiftUI

/// A round: whom it was against, how it went. A new one takes three presses: an opponent met before, the result, "Save round".
struct RoundSheet: View {
    let key: RoundKey
    let gameID: String
    @Environment(AppModel.self) private var model

    var body: some View { RoundForm(kept: model.openRound(key, game: gameID), eventID: key.event, gameID: gameID) }
}

/// Every change is kept on the device until the round is saved or cancelled: a sheet swiped away has it again.
///
/// The Mac: Return saves the round, but in the opponent's field it takes the legend whose name begins with the text, or
/// only leaves the field, and in the note it makes a new line.
private struct RoundForm: View {
    let eventID: String
    let gameID: String
    @Environment(AppModel.self) private var model
    @State private var kept: KeptRound
    @State private var recent: [Opponent] = []
    /// The round's number when the sheet was done with: the event has changed while the sheet goes away.
    @State private var lastNumber: Int?
    @FocusState private var field: Field?
    #if os(macOS)
    /// The opponent was typed in: the field has the keys when the sheet opens, and a name chosen before is no search.
    @State private var searches = false
    /// The sheet has given the keys to its first field.
    @State private var hasOpened = false
    #endif

    private enum Field { case opponent, note }

    init(kept: KeptRound, eventID: String, gameID: String) {
        _kept = State(initialValue: kept)
        self.eventID = eventID
        self.gameID = gameID
    }

    var body: some View {
        let library = model.library, event = library.event(game: gameID, id: eventID), draft = kept.draft
        let isStored = event?.rounds.contains { $0.id == kept.id } ?? false
        let locked = library.countsLocked(game: gameID) ?? (event == nil ? "This event was removed." : nil)
        VStack(spacing: 0) {
            EventSheetHeader(title: "Round \(lastNumber ?? number(in: event))", cancel: cancel)
            scrolls { scroll in
                VStack(alignment: .leading, spacing: Theme.roundGap) {
                    opponent.id(Field.opponent)
                    RoundChoice(label: "Result", choices: [(.won, "Won"), (.lost, "Lost"), (.draw, "Draw")], chosen: draft.result,
                                identifier: "round-result") { result in
                        field = nil
                        edit { $0.result = result }
                    }
                    if draft.result != .bye {
                        let games = RoundDraft.games(for: draft.result, bestOf: event?.bestOf)
                        if !games.isEmpty {
                            RoundChoice(label: "Games", choices: games.map { ($0, $0.text) }, chosen: draft.games,
                                        identifier: "round-games") { games in edit { $0.games = $0.games == games ? nil : games } }
                        }
                        RoundChoice(label: "You went", choices: [(true, "First"), (false, "Second")], chosen: draft.wentFirst,
                                    identifier: "round-went") { first in edit { $0.wentFirst = $0.wentFirst == first ? nil : first } }
                    }
                    note(in: scroll).id(Field.note)
                    if isStored {
                        Button("Delete round") {
                            let number = number(in: event)
                            guard model.deleteRound(kept, of: eventID, game: gameID) else { return }
                            lastNumber = number
                            close()
                        }
                        .buttonStyle(.messageLink)
                        .disabled(locked != nil)
                        .accessibilityIdentifier("round-delete")
                    }
                }
                .padding(.horizontal, Theme.eventSheetMargin)
                #if os(iOS)
                .padding(.bottom, Theme.margin)
                #endif
            }
            VStack(alignment: .leading, spacing: Theme.controlGap) {
                if let locked {
                    Text(locked)
                        .font(Theme.panelLineFont)
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("round-locked")
                }
                #if os(iOS)
                Button { save(in: event) } label: { Text("Save round").frame(maxWidth: .infinity) }
                // Return belongs to the text fields.
                .sheetDefaultButton(onReturn: false)
                .disabled(draft.result == nil || locked != nil)
                .accessibilityIdentifier("round-save")
                #endif
            }
            #if os(iOS)
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, Theme.sheetBottom)
            #else
            .padding(.horizontal, Theme.eventSheetMargin)
            .padding(.top, locked == nil ? 0 : Theme.sheetSpacing)
            #endif
            #if os(macOS)
            EventSheetFooter(cancel: cancel) {
                Button("Save round") { save(in: event) }
                    .sheetDefaultButton(onReturn: field == nil)
                    .disabled(draft.result == nil || locked != nil)
                    .accessibilityIdentifier("round-save")
            }
            #endif
        }
        #if os(macOS)
        .defaultFocus($field, .opponent)
        // AppKit gives them to the first field anyway. With an opponent in it a key would write over the name.
        .onChange(of: field) {
            if !hasOpened, field == .opponent, !kept.draft.opponent.isEmpty { field = nil }
            hasOpened = true
        }
        #endif
        .onAppear { model.forgetSavedRounds(of: eventID, game: gameID) }
        .task(id: model.catalogVersion) { await model.readLegends() }
        .onChange(of: model.legends, initial: true) {
            recent = EventStats.recentOpponents(library.events(game: gameID), legends: model.legends)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("round-sheet")
    }

    /// A round that is not in the event is saved as the last one.
    private func number(in event: GameEvent?) -> Int {
        let rounds = event?.rounds ?? []
        return (rounds.firstIndex { $0.id == kept.id } ?? rounds.count) + 1
    }

    private func edit(_ change: (inout RoundDraft) -> Void) {
        var new = kept
        change(&new.draft)
        // A field writes its own text back, also while the sheet goes away.
        guard new != kept, lastNumber == nil else { return }
        kept = new
        model.typed(new, roundOf: eventID)
    }

    private func scrolls(@ViewBuilder _ content: @escaping (ScrollViewProxy) -> some View) -> some View {
        ScrollViewReader { scroll in
            #if os(iOS)
            ScrollView { content(scroll) }.scrollDismissesKeyboard(.interactively)
            #else
            ScrollView { content(scroll) }
                .scrollBounceBehavior(.basedOnSize)
                // As high as the round, up to a limit: the buttons stay on a small screen.
                .frame(maxHeight: Theme.roundMaxHeight)
                .fixedSize(horizontal: false, vertical: true)
                .onChange(of: field) { if let field { scroll.scrollTo(field) } }
            #endif
        }
    }

    private func cancel() {
        model.cancelRound(kept, of: eventID)
        close()
    }

    private func save(in event: GameEvent?) {
        let number = number(in: event)
        guard lastNumber == nil, model.saveRound(kept, of: eventID, game: gameID) != nil else { return }
        lastNumber = number
        close()
    }

    private func close() {
        if lastNumber == nil { lastNumber = number(in: model.library.event(game: gameID, id: eventID)) }
        model.eventSheet = nil
    }

    // MARK: The opponent

    private var opponent: some View {
        let isBye = kept.draft.result == .bye, text = kept.draft.opponent
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Theme.controlGap) {
                RoundLabel("Opponent")
                Spacer(minLength: 0)
                Button {
                    field = nil
                    edit { $0.toggleBye() }
                } label: {
                    Text("Bye")
                        .font(Theme.panelLineFont.weight(.semibold))
                        .foregroundStyle(isBye ? Theme.ground : Theme.text)
                        .padding(.horizontal, isBye ? Theme.controlPadding : 0)
                        .padding(.vertical, Theme.choiceInset)
                        .background(isBye ? Theme.text : .clear, in: RoundedRectangle(cornerRadius: Theme.controlRadius))
                        .frame(minWidth: Theme.controlHeight, minHeight: Theme.controlHeight, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isBye ? .isSelected : [])
                .accessibilityIdentifier("round-bye")
            }
            if !isBye {
                HStack(spacing: 0) {
                    // Not `text`, which is of the last drawing: the field would take back what was typed fast since.
                    TextField("Opponent", text: Binding(get: { kept.draft.opponent }, set: type),
                              prompt: Text("Search legends or type a name").foregroundStyle(Theme.faint))
                        .textFieldStyle(.plain)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .submitLabel(.done)
                        #else
                        .onSubmit {
                            if searches, let legend = RoundDraft.taken(kept.draft.opponent, in: model.legends) {
                                choose(Opponent(cardKey: legend.id, name: legend.name))
                            } else {
                                field = nil
                            }
                        }
                        #endif
                        .font(Theme.panelFont)
                        .foregroundStyle(Theme.text)
                        .focused($field, equals: .opponent)
                        .frame(minHeight: Theme.controlHeight)
                        .accessibilityIdentifier("round-opponent")
                    if !text.isEmpty {
                        Button { edit { $0.type("", legends: []) } } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(Theme.panelFont)
                                .foregroundStyle(Theme.muted)
                                .frame(minWidth: Theme.controlHeight, minHeight: Theme.controlHeight, alignment: .trailing)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear opponent")
                        .accessibilityIdentifier("round-opponent-clear")
                    }
                }
                .padding(.horizontal, Theme.controlPadding)
                .textBox(focused: field == .opponent) { field = .opponent }
                #if os(iOS)
                let isSearching = field == .opponent
                #else
                let isSearching = field == .opponent && searches
                #endif
                if isSearching, EventDraft.text(text) != nil { found } else { met }
            }
        }
    }

    private func type(_ new: String) {
        #if os(macOS)
        // The field also writes its own text back.
        if new != kept.draft.opponent { searches = true }
        #endif
        edit { $0.type(new, legends: model.legends) }
    }

    /// The legends the text finds.
    private var found: some View {
        #if os(iOS)
        let taken: String? = nil
        #else
        let taken = RoundDraft.taken(kept.draft.opponent, in: model.legends)?.id
        #endif
        return VStack(spacing: 0) {
            ForEach(RoundDraft.found(kept.draft.opponent, in: model.legends)) { legend in
                Button { choose(Opponent(cardKey: legend.id, name: legend.name)) } label: {
                    HStack(spacing: Theme.deckRowSpacing) {
                        DomainDots(domains: legend.domains)
                        Text(legend.name).multilineTextAlignment(.leading)
                    }
                    .font(Theme.panelFont)
                    .foregroundStyle(Theme.text)
                    .padding(.vertical, Theme.choiceInset)
                    .frame(maxWidth: .infinity, minHeight: Theme.controlHeight, alignment: .leading)
                    .overlay(alignment: .bottom) { Theme.rule.frame(height: 1) }
                    #if os(macOS)
                    .background {
                        if legend.id == taken {
                            RoundedRectangle(cornerRadius: Theme.controlRadius).fill(Theme.raised).padding(.horizontal, -Theme.choiceInset * 2)
                        }
                    }
                    #endif
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(legend.id == taken ? .isSelected : [])
                .accessibilityIdentifier("round-found-\(legend.id)")
            }
        }
    }

    /// The opponents met last, as buttons.
    @ViewBuilder private var met: some View {
        if !recent.isEmpty {
            FlowLayout(spacing: Theme.controlGap, lineSpacing: Theme.controlGap) {
                ForEach(Array(recent.enumerated()), id: \.offset) { index, opponent in
                    let legend = opponent.cardKey.flatMap { key in model.legends.first { $0.id == key } }
                    let isChosen = isChosen(opponent)
                    Button { choose(opponent) } label: {
                        HStack(spacing: Theme.deckRowSpacing) {
                            if let legend, !legend.domains.isEmpty { DomainDots(domains: legend.domains) }
                            Text(legend.map { Legends.shortName($0, among: model.legends) } ?? RoundDraft(opponent).opponent)
                                .multilineTextAlignment(.leading)
                        }
                        .font(Theme.panelFont.weight(isChosen ? .semibold : .regular))
                        .foregroundStyle(isChosen ? Theme.ground : Theme.text)
                        .padding(.horizontal, Theme.controlPadding)
                        .frame(minHeight: Theme.controlHeight)
                        .background(isChosen ? Theme.text : Theme.raised, in: RoundedRectangle(cornerRadius: Theme.controlRadius))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isChosen ? .isSelected : [])
                    .accessibilityIdentifier("round-met-\(index + 1)")
                }
            }
            .padding(.top, Theme.controlGap)
        }
    }

    private func isChosen(_ opponent: Opponent) -> Bool {
        let choice = RoundDraft(opponent)
        return kept.draft.cardKey == choice.cardKey && (choice.cardKey != nil || kept.draft.opponent == choice.opponent)
    }

    private func choose(_ opponent: Opponent) {
        field = nil
        #if os(macOS)
        searches = false
        #endif
        edit { $0.choose(opponent) }
    }

    // MARK: The note

    private func note(in scroll: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: Theme.roundLabelGap) {
            RoundLabel("Note")
            let text = Binding(get: { kept.draft.note }, set: { new in edit { $0.note = new } })
            #if os(macOS)
            ScrollView {
                NoteEditor(label: "Note", text: text)
                    .font(Theme.panelFont)
                    .foregroundStyle(Theme.text)
                    .focused($field, equals: .note)
                    .accessibilityIdentifier("round-note")
                    .padding(.horizontal, Theme.controlPadding)
                    .padding(.vertical, Theme.textBoxPadding)
            }
            .defaultScrollAnchor(.bottom, for: .sizeChanges)
            .frame(maxHeight: Theme.roundNoteMaxHeight)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: Theme.roundNoteHeight, alignment: .top)
            .textBox(focused: field == .note) { field = .note }
            #else
            TextField("Note", text: text, prompt: Text(verbatim: ""), axis: .vertical)
                .textFieldStyle(.plain)
                .font(Theme.panelFont)
                .foregroundStyle(Theme.text)
                .focused($field, equals: .note)
                // A new line stays above the button and the keyboard.
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { old, new in
                    if field == .note, new > old { scroll.scrollTo(Field.note, anchor: .bottom) }
                }
                .padding(.horizontal, Theme.controlPadding)
                .padding(.vertical, Theme.textBoxPadding)
                .frame(minHeight: Theme.roundNoteHeight, alignment: .top)
                .textBox(focused: field == .note) { field = .note }
                .accessibilityIdentifier("round-note")
            #endif
        }
    }
}

private struct RoundLabel: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View { Text(text).font(Theme.panelLineFont).foregroundStyle(Theme.muted).accessibilityAddTraits(.isHeader) }
}

/// A label over two or three choices in one box, the chosen one white; under each other where the text is too large for a line.
private struct RoundChoice<Value: Hashable>: View {
    let label: String
    let choices: [(value: Value, title: String)]
    let chosen: Value?
    let identifier: String
    let choose: (Value) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.roundLabelGap) {
            RoundLabel(label)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 0) { buttons }
                VStack(spacing: 0) { buttons }
            }
            .textBox()
        }
    }

    private var buttons: some View {
        ForEach(choices, id: \.value) { choice in
            let isChosen = choice.value == chosen
            Button { choose(choice.value) } label: {
                Text(choice.title)
                    .font(Theme.panelFont.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(isChosen ? Theme.ground : Theme.muted)
                    .fixedSize()
                    .padding(.horizontal, Theme.controlPadding)
                    .frame(maxWidth: .infinity, minHeight: Theme.controlHeight)
                    .background {
                        RoundedRectangle(cornerRadius: Theme.controlRadius - Theme.choiceInset / 2)
                            .fill(isChosen ? Theme.text : .clear)
                            .padding(Theme.choiceInset)
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(label): \(choice.title)")
            .accessibilityAddTraits(isChosen ? .isSelected : [])
            .accessibilityIdentifier("\(identifier)-\(choice.title)")
        }
    }
}
