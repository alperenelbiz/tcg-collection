#if os(iOS)
import SwiftUI

/// The sheet of `AppModel.eventSheet`.
struct EventSheetView: View {
    let sheet: EventSheet

    var body: some View {
        Group {
            switch sheet {
            case .form(let draft, let event, let game): EventForm(draft: draft, eventID: event, gameID: game)
            case .place(let event, let game): EventPlaceSheet(eventID: event, gameID: game)
            case .deck(let event, let game): EventDeckSheet(eventID: event, gameID: game)
            case .round, .editMe: EmptyView()
            }
        }
        .tint(Theme.text)
        .presentationBackground(Theme.surface)
    }
}

/// "Cancel", and the sheet's title in the middle.
private struct EventSheetHeader: View {
    let title: String
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let cancel = Button("Cancel") { model.eventSheet = nil }
            .buttonStyle(.messageLink)
            .accessibilityIdentifier("event-sheet-cancel")
        let name = Text(title).font(Theme.panelTitleFont).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) {
                    cancel
                    name
                }
            } else {
                name.frame(maxWidth: .infinity).overlay(alignment: .leading) { cancel }
            }
        }
        .frame(maxWidth: .infinity, minHeight: Theme.controlHeight, alignment: .leading)
        .padding(.horizontal, Theme.margin)
        .padding(.top, Theme.sheetTop)
        .padding(.bottom, Theme.controlGap)
    }
}

/// A new event, or an event's "Edit…". Nothing is saved before "Add event" ("Save").
struct EventForm: View {
    /// Nil: a new event.
    let eventID: String?
    let gameID: String
    @Environment(AppModel.self) private var model
    @State private var draft: EventDraft
    /// The draft the form began with: "Save" writes what differs from it.
    @State private var opened: EventDraft
    /// The picker open under its row.
    @State private var picks: Pick?
    @State private var done = false

    private enum Pick { case date, time }

    init(draft: EventDraft, eventID: String?, gameID: String) {
        self.eventID = eventID
        self.gameID = gameID
        _draft = State(initialValue: draft)
        _opened = State(initialValue: draft)
    }

    var body: some View {
        let library = model.library
        let isGone = eventID.map { library.event(game: gameID, id: $0) == nil } ?? false
        let canSave = !done && !isGone && library.canChange(game: gameID) && model.eventsWritable(game: gameID)
            && draft.event(id: "", deck: nil) != nil
        VStack(spacing: 0) {
            EventSheetHeader(title: eventID == nil ? "New event" : "Edit event")
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if eventID == nil { link }
                    if let note = isGone ? "This event was removed." : library.countsLocked(game: gameID) ?? draft.note {
                        Text(note)
                            .font(Theme.panelLineFont)
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, Theme.controlGap)
                            .accessibilityIdentifier("event-form-note")
                    }
                    rows
                }
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, Theme.margin)
            }
            .scrollDismissesKeyboard(.interactively)
            Button(action: save) { Text(eventID == nil ? "Add event" : "Save").frame(maxWidth: .infinity) }
                .sheetDefaultButton()
                .disabled(!canSave)
                .accessibilityIdentifier("event-form-add")
                .padding(.horizontal, Theme.margin)
                .padding(.vertical, Theme.sheetBottom)
        }
        .presentationDetents([.large])
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("event-form")
    }

    private func save() {
        guard !done else { return }
        let saved = eventID.map { model.saveEvent(draft, from: opened, id: $0, game: gameID) }
            ?? model.addEvent(draft, from: opened, game: gameID)
        guard saved else { return }
        done = true
        model.eventSheet = nil
    }

    private var link: some View {
        HStack(spacing: Theme.controlGap) {
            Image(systemName: "link").font(Theme.panelLineFont).foregroundStyle(Theme.muted).accessibilityHidden(true)
            TextField("Event link", text: $draft.link, prompt: Text("Paste an event link").foregroundStyle(Theme.faint))
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(Theme.panelFont)
                .foregroundStyle(Theme.text)
                .frame(minHeight: Theme.controlHeight)
                .accessibilityIdentifier("event-form-link")
        }
        .padding(.horizontal, Theme.controlPadding)
        .textBox()
    }

    @ViewBuilder private var rows: some View {
        let zone = model.library.timeZone
        text("Name", $draft.name, id: "name")
        moment("Date", .date, draft.date.map { EventTexts.fullDay($0, in: zone) })
        moment("Time", .time, draft.date.map { EventTexts.time($0, in: zone) })
        text("Store", $draft.store, id: "store")
        text("Address", $draft.address, id: "address")
        text("Format", $draft.format, id: "format")
        LabelledRow(label: "Best of") {
            Menu {
                ForEach([1, 3], id: \.self) { number in choice("\(number)", isOn: draft.bestOf == number) { draft.bestOf = number } }
                choice("Not set", isOn: draft.bestOf == nil) { draft.bestOf = nil }
            } label: {
                menuLabel { value(draft.bestOf.map { "\($0)" }) }
            }
            .accessibilityLabel("Best of")
            .accessibilityValue(draft.bestOf.map { "\($0)" } ?? "Not set")
            .accessibilityIdentifier("event-form-bestof")
        }
        LabelledRow(label: "Rounds") {
            NumberField(label: "Rounds", number: $draft.plannedRounds, most: EventDraft.mostRounds, identifier: "event-form-rounds")
                .frame(minHeight: Theme.formRowHeight)
        }
        text("Fee", $draft.fee, id: "fee")
        deck
    }

    private func text(_ label: String, _ text: Binding<String>, id: String) -> some View {
        LabelledRow(label: label) {
            TextField(label, text: text, prompt: Text(verbatim: ""))
                .foregroundStyle(Theme.text)
                .frame(minHeight: Theme.formRowHeight)
                .contentShape(Rectangle())
                .accessibilityIdentifier("event-form-\(id)")
        }
    }

    /// The date or the time; a press opens its picker under the row, and gives an event without a date one.
    @ViewBuilder private func moment(_ label: String, _ pick: Pick, _ shown: String?) -> some View {
        let isOpen = picks == pick, id = pick == .date ? "date" : "time", library = model.library
        LabelledRow(label: label) {
            Button {
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                if draft.date == nil { draft.date = EventDraft.nextHour(model.now(), in: library.timeZone) }
                picks = isOpen ? nil : pick
            } label: {
                value(shown).frame(maxWidth: .infinity, minHeight: Theme.formRowHeight, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
            .accessibilityValue(shown ?? "Not set")
            .accessibilityIdentifier("event-form-\(id)")
        }
        if isOpen, let date = draft.date {
            let binding = Binding(get: { date }, set: { draft.date = $0 })
            Group {
                if pick == .date {
                    DatePicker(label, selection: binding, displayedComponents: .date).datePickerStyle(.graphical)
                        .tint(Theme.accent)
                } else {
                    DatePicker(label, selection: binding, displayedComponents: .hourAndMinute).datePickerStyle(.wheel)
                        .frame(maxWidth: .infinity)
                }
            }
            .labelsHidden()
            // As the row shows them: English, 24 hours.
            .environment(\.locale, Locale(identifier: "en_GB"))
            .environment(\.calendar, Calendar(identifier: .gregorian))
            .environment(\.timeZone, library.timeZone)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityIdentifier("event-form-\(id)-picker")
        }
    }

    // MARK: The deck

    private var deck: some View {
        let library = model.library, decks = library.decks(game: gameID)
        let event = eventID.flatMap { library.event(game: gameID, id: $0) }, copy = event?.deck
        // A copy that still follows its deck is that deck: it stands there once.
        let follows = event.map { EventRules.followsDeck($0, today: library.today, in: library.timeZone) } ?? false
        let others = decks.filter { !(follows && copy?.id == $0.id) }
        let chosen: Deck? = switch draft.deck {
        case .none: nil
        case .kept: EventDeckShown(event, model: model, gameID: gameID)?.deck
        case .deck(let id): decks.first { $0.id == id }
        }
        return LabelledRow(label: "Deck") {
            Menu {
                if let copy { choice(follows ? copy.name : "\(copy.name), as played", isOn: draft.deck == .kept) { draft.deck = .kept } }
                ForEach(others) { deck in choice(deck.name, isOn: draft.deck == .deck(deck.id)) { draft.deck = .deck(deck.id) } }
                Divider()
                choice("No deck", isOn: chosen == nil) { draft.deck = .none }
            } label: {
                menuLabel {
                    if let chosen {
                        // Its join does not see that another deck was chosen.
                        DeckPicture(deck: chosen, gameID: gameID).id(chosen.id)
                        value(chosen.name)
                    } else {
                        value("No deck")
                    }
                }
                .padding(.vertical, chosen == nil ? 0 : Theme.controlGap)
            }
            .accessibilityLabel("Deck")
            .accessibilityValue(chosen?.name ?? "No deck")
            .accessibilityIdentifier("event-form-deck")
        }
    }

    private func choice(_ title: String, isOn: Bool, choose: @escaping () -> Void) -> some View {
        Toggle(title, isOn: Binding(get: { isOn }, set: { if $0 { choose() } }))
    }

    private func value(_ text: String?) -> some View {
        Text(text ?? "Not set").foregroundStyle(text == nil ? Theme.faint : Theme.text).multilineTextAlignment(.leading)
    }

    private func menuLabel(@ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: Theme.deckRowGap) {
            content()
            Spacer(minLength: 0)
            Image(systemName: "chevron.down").font(Theme.panelLineFont).foregroundStyle(Theme.muted)
        }
        .font(Theme.panelFont)
        .frame(maxWidth: .infinity, minHeight: Theme.formRowHeight, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// A whole number up to `most`; empty is none.
private struct NumberField: View {
    let label: String
    @Binding var number: Int?
    let most: Int
    let identifier: String
    /// What the field shows. Not made from `number` alone: a refused text leaves that as it was, and the field would keep
    /// showing the text.
    @State private var typed = ""

    var body: some View {
        // Both are set in one go: a number that came a moment later would write over the next digit.
        let text = Binding(get: { typed }, set: { new in
            typed = new
            number = EventDraft.number(new, most: most, else: number)
        })
        TextField(label, text: text, prompt: Text(verbatim: ""))
            .onChange(of: typed) { takeNumber() }
            .onChange(of: number, initial: true) { takeNumber() }
            .keyboardType(.numberPad)
            .foregroundStyle(Theme.text)
            .accessibilityIdentifier(identifier)
    }

    private func takeNumber() {
        let text = number.map { "\($0)" } ?? ""
        if typed != text { typed = text }
    }
}

/// The card a deck's cover is made of, small.
private struct DeckPicture: View {
    let deck: Deck
    let gameID: String
    @Environment(AppModel.self) private var model
    @State private var join = DeckJoin()

    var body: some View {
        let game = Games.game(gameID) ?? Games.all[0]
        let content = join.content(deck, game: game, decks: [], sharing: [:]) {
            model.prices.cheapest(game: gameID, productIDs: $0.map(\.productID))
        }
        CardImage(product: content.flatMap { DeckCover.product($0.sections) }, size: .tile)
            .frame(width: Theme.quickAddPictureWidth)
            .accessibilityHidden(true)
            .task(id: DeckJoin.deckKey(game: gameID, model: model)) { await read() }
    }

    private func read() async {
        await join.run(DeckJoin.deckKey(game: gameID, model: model), cardKeys: Set(deck.cards.map(\.cardKey)), model: model)
    }
}

// MARK: Place and deck

/// "Add place": the place and the number of players. Both empty: none.
private struct EventPlaceSheet: View {
    let eventID: String
    let gameID: String
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    /// What is typed; nil until the first keystroke.
    @State private var typed: PlaceDraft?

    var body: some View {
        let event = model.library.event(game: gameID, id: eventID)
        let shown = typed ?? PlaceDraft(place: event?.place, players: event?.players)
        let draft = Binding(get: { typed ?? shown }, set: { typed = $0 })
        VStack(spacing: 0) {
            EventSheetHeader(title: "Place")
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.sheetSpacing) {
                    SheetButtons {
                        field("Place", draft.place, id: "event-place-number")
                        field("of", draft.players, id: "event-place-players")
                    }
                    if !shown.isValid {
                        Text("The place is over the number of players.")
                            .font(Theme.panelLineFont)
                            .foregroundStyle(Theme.muted)
                            .accessibilityIdentifier("event-place-note")
                    }
                    Button {
                        model.setPlace(shown, of: eventID, game: gameID)
                        model.eventSheet = nil
                    } label: {
                        Text("Save").frame(maxWidth: .infinity)
                    }
                    .sheetDefaultButton()
                    .disabled(!shown.isValid || event == nil || !model.library.canChange(game: gameID))
                    .accessibilityIdentifier("event-place-save")
                }
                .padding(.horizontal, Theme.margin)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .presentationDetents([typeSize.isAccessibilitySize ? .large : .medium])
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("event-place-sheet")
    }

    private func field(_ label: String, _ number: Binding<Int?>, id: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(Theme.sheetLabelFont).foregroundStyle(Theme.muted).accessibilityHidden(true)
            NumberField(label: label, number: number, most: PlaceDraft.most, identifier: id).plainField()
        }
        .frame(minWidth: 120)
    }
}

/// "Change deck…": a press copies that deck into the event.
private struct EventDeckSheet: View {
    let eventID: String
    let gameID: String
    @Environment(AppModel.self) private var model

    var body: some View {
        let library = model.library, event = library.event(game: gameID, id: eventID)
        let isPlayed = event.map { !EventRules.followsDeck($0, today: library.today, in: library.timeZone) } ?? false
        VStack(spacing: 0) {
            EventSheetHeader(title: event?.deck == nil ? "Choose a deck" : "Change deck")
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if isPlayed {
                        Text("The deck as it is today replaces the one played.")
                            .font(Theme.panelLineFont)
                            .foregroundStyle(Theme.muted)
                            .padding(.bottom, Theme.controlGap)
                    }
                    ForEach(library.decks(game: gameID)) { deck in
                        row(deck.name, EventTexts.cards(deck.cards.reduce(0) { $0 + $1.count }), isOn: event?.deck == EventDeck(deck),
                            id: deck.id) { model.setEventDeck(deck.id, of: eventID, game: gameID) }
                    }
                    row("No deck", nil, isOn: event != nil && event?.deck == nil, id: "none") {
                        model.setEventDeck(nil, of: eventID, game: gameID)
                    }
                }
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, Theme.margin)
            }
            .disabled(event == nil || !library.canChange(game: gameID))
        }
        .presentationDetents([.medium, .large])
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("event-deck-sheet")
    }

    private func row(_ name: String, _ count: String?, isOn: Bool, id: String, choose: @escaping () -> Void) -> some View {
        Button {
            choose()
            model.eventSheet = nil
        } label: {
            HStack(spacing: Theme.deckRowGap) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(Theme.panelFont).foregroundStyle(Theme.text)
                    if let count { Text(count).font(Theme.panelLineFont).foregroundStyle(Theme.muted) }
                }
                Spacer(minLength: 0)
                if isOn { Image(systemName: "checkmark").font(Theme.panelFont.weight(.semibold)).foregroundStyle(Theme.text) }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: Theme.formRowHeight, alignment: .leading)
            .padding(.vertical, 4)
            .overlay(alignment: .bottom) { Theme.rule.frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("event-deck-choice-\(id)")
    }
}
#endif
