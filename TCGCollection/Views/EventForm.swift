import SwiftUI

/// The sheet of `AppModel.eventSheet`.
struct EventSheetView: View {
    let sheet: EventSheet

    var body: some View {
        Group {
            switch sheet {
            case .form(let draft, let event, let game, let opened): EventForm(draft: draft, opened: opened, eventID: event, gameID: game)
            case .place(let event, let game): EventPlaceSheet(eventID: event, gameID: game)
            case .deck(let event, let game): EventDeckSheet(eventID: event, gameID: game)
            case .round(let event, let round, let game): RoundSheet(key: RoundKey(event: event, round: round), gameID: game)
            #if os(macOS)
            case .editMe(let game): ProfileEditSheet(gameID: game)
            #else
            case .editMe: EmptyView()
            #endif
            }
        }
        .tint(Theme.text)
        .presentationBackground(Theme.surface)
        #if os(macOS)
        .frame(width: Theme.eventSheetWidth)
        // Escape is Cancel's: AppKit's own would close the sheet past it, and a cancelled round would come back.
        .interactiveDismissDisabled()
        #endif
    }
}

/// A new event, or an event's "Edit…". Nothing is saved before "Add event" ("Save").
struct EventForm: View {
    /// Nil: a new event.
    let eventID: String?
    let gameID: String
    @Environment(AppModel.self) private var model
    @State private var form: EventFormModel
    /// The picker open under its row.
    @State private var picks: Pick?

    #if os(macOS)
    @FocusState private var typesLink: Bool
    #endif

    private enum Pick { case date, time }

    private var draft: EventDraft { form.draft }
    private var fields: Binding<EventDraft> { Bindable(form).draft }

    init(draft: EventDraft, opened: EventDraft?, eventID: String?, gameID: String) {
        self.eventID = eventID
        self.gameID = gameID
        _form = State(initialValue: EventFormModel(draft: draft, opened: opened, eventID: eventID, gameID: gameID))
    }

    var body: some View {
        let library = model.library
        let isGone = eventID.map { library.event(game: gameID, id: $0) == nil } ?? false
        let canSave = !form.isClosed && !isGone && library.canChange(game: gameID) && model.eventsWritable(game: gameID)
            && draft.event(id: "", deck: nil) != nil
        VStack(spacing: 0) {
            EventSheetHeader(title: eventID == nil ? "New event" : "Edit event", cancel: cancel)
            scrolls {
                VStack(alignment: .leading, spacing: 0) {
                    if eventID == nil { link }
                    let note = isGone ? "This event was removed." : library.countsLocked(game: gameID)
                        ?? (form.isReading ? "Reading the page…" : draft.note)
                    if let note {
                        Text(note)
                            .font(Theme.panelLineFont)
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, Theme.controlGap)
                            .accessibilityIdentifier("event-form-note")
                    }
                    if eventID == nil || note != nil { Color.clear.frame(height: Theme.controlGap) }
                    rows
                }
                .padding(.horizontal, Theme.eventSheetMargin)
                #if os(iOS)
                .padding(.bottom, Theme.margin)
                #endif
            }
            #if os(iOS)
            Button(action: save) { Text(eventID == nil ? "Add event" : "Save").frame(maxWidth: .infinity) }
                .sheetDefaultButton()
                .disabled(!canSave)
                .accessibilityIdentifier("event-form-add")
                .padding(.horizontal, Theme.margin)
                .padding(.vertical, Theme.sheetBottom)
            #else
            EventSheetFooter(cancel: cancel) {
                Button(eventID == nil ? "Add event" : "Save", action: save)
                    // In the link's field Return is the field's (`onSubmit`).
                    .sheetDefaultButton(onReturn: !typesLink || EventDraft.text(draft.link) == nil)
                    .disabled(!canSave)
                    .accessibilityIdentifier("event-form-add")
            }
            #endif
        }
        .onAppear { form.begin(model) }
        .onDisappear { form.stop() }
        #if os(iOS)
        .presentationDetents([.large])
        .interactiveDismissDisabled(form.isChanged)
        #endif
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("event-form")
    }

    @ViewBuilder private func scrolls(@ViewBuilder _ content: () -> some View) -> some View {
        #if os(iOS)
        ScrollView(content: content).scrollDismissesKeyboard(.interactively)
        #else
        content()
        #endif
    }

    private func cancel() {
        form.close()
        model.eventSheet = nil
    }

    private func save() {
        guard form.save(model) else { return }
        model.eventSheet = nil
    }

    private var link: some View {
        HStack(spacing: Theme.controlGap) {
            Image(systemName: "link").font(Theme.panelLineFont).foregroundStyle(Theme.muted).accessibilityHidden(true)
            TextField("Event link", text: Binding(get: { form.draft.link }, set: { form.setLink($0, model: model) }),
                      prompt: Text("Paste an event link").foregroundStyle(Theme.faint))
                #if os(iOS)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .submitLabel(.go)
                #else
                .textFieldStyle(.plain)
                .focused($typesLink)
                #endif
                .autocorrectionDisabled()
                .onSubmit {
                    #if os(macOS)
                    // Its page is in the form: Return is the white button's.
                    if form.hasPage { return save() }
                    #endif
                    form.read(model)
                }
                .font(Theme.panelFont)
                .foregroundStyle(Theme.text)
                .frame(minHeight: Theme.controlHeight)
                .accessibilityIdentifier("event-form-link")
        }
        .padding(.horizontal, Theme.controlPadding)
        #if os(iOS)
        .textBox()
        #else
        .textBox(focused: typesLink) { typesLink = true }
        #endif
    }

    @ViewBuilder private var rows: some View {
        let zone = model.library.timeZone
        text("Name", fields.name, id: "name")
        moment("Date", .date, draft.date.map { EventTexts.fullDay($0, in: zone) })
        moment("Time", .time, draft.date.map { EventTexts.time($0, in: zone) })
        text("Store", fields.store, id: "store")
        text("Address", fields.address, id: "address")
        text("Format", fields.format, id: "format")
        LabelledRow(label: "Best of") {
            Menu {
                ForEach([1, 3], id: \.self) { number in choice("\(number)", isOn: draft.bestOf == number) { form.draft.bestOf = number } }
                choice("Not set", isOn: draft.bestOf == nil) { form.draft.bestOf = nil }
            } label: {
                menuLabel { value(draft.bestOf.map { "\($0)" }) }
            }
            .formMenu()
            .accessibilityLabel("Best of")
            .accessibilityValue(draft.bestOf.map { "\($0)" } ?? "Not set")
            .accessibilityIdentifier("event-form-bestof")
        }
        LabelledRow(label: "Rounds") {
            NumberField(label: "Rounds", number: fields.plannedRounds, most: EventDraft.mostRounds, identifier: "event-form-rounds")
                .frame(minHeight: Theme.formRowHeight)
        }
        text("Fee", fields.fee, id: "fee")
        deck
    }

    private func text(_ label: String, _ text: Binding<String>, id: String) -> some View {
        LabelledRow(label: label) {
            TextField(label, text: text, prompt: Text(verbatim: ""))
                #if os(macOS)
                .textFieldStyle(.plain)
                #endif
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
                #if os(iOS)
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                #endif
                form.offerDate(EventDraft.nextHour(model.now(), in: library.timeZone))
                picks = isOpen ? nil : pick
            } label: {
                value(shown).frame(maxWidth: .infinity, minHeight: Theme.formRowHeight, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
            .accessibilityValue(shown ?? "Not set")
            .accessibilityIdentifier("event-form-\(id)")
            #if os(macOS)
            .popover(isPresented: Binding(get: { isOpen }, set: { if !$0, picks == pick { picks = nil } }), arrowEdge: .bottom) {
                picker(label, pick, id: id).padding(Theme.controlPadding)
            }
            #endif
        }
        #if os(iOS)
        if isOpen { picker(label, pick, id: id) }
        #endif
    }

    @ViewBuilder private func picker(_ label: String, _ pick: Pick, id: String) -> some View {
        let library = model.library
        if let date = draft.date {
            let binding = Binding(get: { date }, set: { form.draft.date = $0 })
            Group {
                if pick == .date {
                    DatePicker(label, selection: binding, displayedComponents: .date).datePickerStyle(.graphical)
                        .tint(Theme.accent)
                } else {
                    #if os(iOS)
                    DatePicker(label, selection: binding, displayedComponents: .hourAndMinute).datePickerStyle(.wheel)
                        .frame(maxWidth: .infinity)
                    #else
                    DatePicker(label, selection: binding, displayedComponents: .hourAndMinute).datePickerStyle(.stepperField)
                    #endif
                }
            }
            .labelsHidden()
            // As the row shows them: English, 24 hours.
            .environment(\.locale, Locale(identifier: "en_GB"))
            .environment(\.calendar, Calendar(identifier: .gregorian))
            .environment(\.timeZone, library.timeZone)
            #if os(iOS)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            #endif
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
                if let copy { choice(follows ? copy.name : "\(copy.name), as played", isOn: draft.deck == .kept) { form.draft.deck = .kept } }
                ForEach(others) { deck in choice(deck.name, isOn: draft.deck == .deck(deck.id)) { form.draft.deck = .deck(deck.id) } }
                Divider()
                choice("No deck", isOn: chosen == nil) { form.draft.deck = .none }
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
            .formMenu()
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

private extension View {
    /// A menu drawn as its label, over the row's width.
    @ViewBuilder func formMenu() -> some View {
        #if os(iOS)
        self
        #else
        menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        #endif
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
            #if os(iOS)
            .keyboardType(.numberPad)
            #else
            .textFieldStyle(.plain)
            #endif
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

    var body: some View {
        DeckCoverRead(deck: deck, gameID: gameID) { product in
            CardImage(product: product, size: .tile)
                .frame(width: Theme.quickAddPictureWidth)
                .accessibilityHidden(true)
        }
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
            EventSheetHeader(title: "Place") { model.eventSheet = nil }
            #if os(iOS)
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.sheetSpacing) {
                    numbers(draft)
                    save(shown, event: event)
                }
                .padding(.horizontal, Theme.margin)
            }
            .scrollBounceBehavior(.basedOnSize)
            #else
            VStack(alignment: .leading, spacing: Theme.sheetSpacing) { numbers(draft) }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Theme.eventSheetMargin)
            EventSheetFooter { model.eventSheet = nil } confirm: { save(shown, event: event) }
            #endif
        }
        #if os(iOS)
        .presentationDetents([typeSize.isAccessibilitySize ? .large : .medium])
        .interactiveDismissDisabled(shown != PlaceDraft(place: event?.place, players: event?.players))
        #endif
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("event-place-sheet")
    }

    @ViewBuilder private func numbers(_ draft: Binding<PlaceDraft>) -> some View {
        SheetButtons {
            field("Place", draft.place, id: "event-place-number")
            field("of", draft.players, id: "event-place-players")
        }
        if !draft.wrappedValue.isValid {
            Text("The place is over the number of players.")
                .font(Theme.panelLineFont)
                .foregroundStyle(Theme.muted)
                .accessibilityIdentifier("event-place-note")
        }
    }

    private func save(_ shown: PlaceDraft, event: GameEvent?) -> some View {
        Button {
            // Not `shown`: Return can come before this button is drawn again with the last digit.
            model.setPlace(typed ?? shown, of: eventID, game: gameID)
            model.eventSheet = nil
        } label: {
            #if os(iOS)
            Text("Save").frame(maxWidth: .infinity)
            #else
            Text("Save")
            #endif
        }
        .sheetDefaultButton()
        .disabled(!shown.isValid || event == nil || !model.library.canChange(game: gameID))
        .accessibilityIdentifier("event-place-save")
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
        let decks = ScrollView {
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
            .padding(.horizontal, Theme.eventSheetMargin)
            #if os(iOS)
            .padding(.bottom, Theme.margin)
            #endif
        }
        .disabled(event == nil || !library.canChange(game: gameID))
        VStack(spacing: 0) {
            EventSheetHeader(title: event?.deck == nil ? "Choose a deck" : "Change deck") { model.eventSheet = nil }
            #if os(macOS)
            // As high as its decks, up to a limit.
            decks
                .frame(maxHeight: Theme.eventDecksMaxHeight)
                .fixedSize(horizontal: false, vertical: true)
                .scrollBounceBehavior(.basedOnSize)
            EventSheetFooter { model.eventSheet = nil } confirm: { EmptyView() }
            #else
            decks
            #endif
        }
        #if os(iOS)
        .presentationDetents([.medium, .large])
        #endif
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
