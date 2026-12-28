import SwiftUI

/// What the profile's "Edit" holds.
nonisolated struct MeDraft: Sendable, Equatable {
    static let longest = 30

    var name: String
    var picture: Int?
    var playerID: String

    init(_ me: Me) {
        name = me.name ?? ""
        picture = me.picture
        playerID = me.playerID ?? ""
    }

    static func limited(_ typed: String) -> String { String(typed.prefix(longest)) }

    /// `me` with what was changed since `opened`; the rest stays as it is by now. A blank text is none.
    func changing(_ me: Me, from opened: MeDraft) -> Me {
        var me = me
        if name != opened.name { me.name = EventDraft.text(name) }
        if picture != opened.picture { me.picture = picture }
        if playerID != opened.playerID { me.playerID = EventDraft.text(playerID) }
        return me
    }
}

/// What is typed and chosen in "Edit profile". An object, so that a view follows only the field it reads: the cards are not
/// sorted again at every keystroke of the name.
@Observable
private final class MeForm {
    /// As it was when the form opened.
    @ObservationIgnored let opened: MeDraft
    var name: String
    var picture: Int?
    var playerID: String

    init(_ me: Me) {
        opened = MeDraft(me)
        name = opened.name
        picture = opened.picture
        playerID = opened.playerID
    }

    var draft: MeDraft {
        var draft = opened
        draft.name = name
        draft.picture = picture
        draft.playerID = playerID
        return draft
    }
}

/// "Edit profile", over the profile (the Mac's `EventSheet.editMe`): name, player ID and the picture, a card he owns in this
/// game. Nothing is saved before "Save"; once something is changed only "Cancel" (Escape) drops it, no swipe.
struct ProfileEdit: View {
    let gameID: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// State: the view is made again with every change of the library, and a reload of the game's file leaves this alone.
    @State private var form: MeForm
    @State private var product: ProductRecord?
    /// The keys are in the cards' search.
    @FocusState private var searches: Bool

    init(me: Me, gameID: String) {
        self.gameID = gameID
        _form = State(initialValue: MeForm(me))
    }

    var body: some View {
        let locked = model.meLocked(game: gameID)
        VStack(spacing: 0) {
            EventSheetHeader(title: "Edit profile", save: save, canSave: locked == nil) { dismiss() }
            scrolls {
                VStack(alignment: .leading, spacing: 0) {
                    AvatarPicture(product: product?.productID == form.picture ? product : nil, size: Theme.profileEditPicture)
                        .productRead(form.picture, game: gameID, into: $product)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Theme.sheetSpacing)
                    if let locked {
                        Text(locked)
                            .font(Theme.panelLineFont)
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("profile-edit-note")
                    }
                    // Another game's name is what shows until he gives one here.
                    let name = field("Name", $form.name, prompt: model.library.otherName(game: gameID) ?? "", id: "name")
                    let id = field(ProfileFacts.idLabel(game: gameID, inForm: true), $form.playerID, prompt: "", id: "id")
                    #if os(iOS)
                    name.textContentType(.name)
                    id.textInputAutocapitalization(.never).autocorrectionDisabled()
                    #else
                    name
                    id.autocorrectionDisabled()
                    #endif
                    ProfilePictures(form: form, gameID: gameID, searches: $searches)
                }
                .padding(.horizontal, Theme.eventSheetMargin)
                #if os(iOS)
                .padding(.bottom, Theme.margin)
                #endif
            }
            #if os(macOS)
            EventSheetFooter { dismiss() } confirm: {
                Button("Save", action: save)
                    .sheetDefaultButton()
                    .disabled(locked != nil)
                    .accessibilityIdentifier("event-sheet-save")
            }
            #endif
        }
        #if os(iOS)
        .interactiveDismissDisabled(form.draft != form.opened)
        .presentationDetents([.large])
        .presentationBackground(Theme.ground)
        #endif
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("profile-edit-sheet")
    }

    @ViewBuilder private func scrolls(@ViewBuilder _ content: () -> some View) -> some View {
        #if os(iOS)
        ScrollView(content: content).scrollDismissesKeyboard(.interactively)
        #else
        content()
        #endif
    }

    private func save() {
        if model.saveMe(form.draft, from: form.opened, game: gameID) { dismiss() }
    }

    private func field(_ label: String, _ text: Binding<String>, prompt: String, id: String) -> some View {
        LabelledRow(label: label) {
            TextField(label, text: text, prompt: Text(prompt).foregroundStyle(Theme.faint))
                .textFieldStyle(.plain)
                // Not in the binding: the field goes on showing a text that its binding refuses. A longer one from the file
                // stays until it is changed.
                .onChange(of: text.wrappedValue) { _, new in text.wrappedValue = MeDraft.limited(new) }
                .foregroundStyle(Theme.text)
                .frame(minHeight: Theme.formRowHeight)
                .contentShape(Rectangle())
                .accessibilityIdentifier("profile-edit-\(id)")
        }
    }
}

#if os(macOS)
/// The sheet of `EventSheet.editMe`.
struct ProfileEditSheet: View {
    let gameID: String
    @Environment(AppModel.self) private var model

    var body: some View { ProfileEdit(me: model.library.me(game: gameID), gameID: gameID) }
}
#endif

/// His cards to choose from. It reads the search text and the cards; which one is chosen only the cells know.
private struct ProfilePictures: View {
    let form: MeForm
    let gameID: String
    let searches: FocusState<Bool>.Binding
    @Environment(AppModel.self) private var model
    @State private var search = ""
    @State private var join = RowsJoin()

    var body: some View {
        let key = RowsJoin.key(game: gameID, model: model)
        let owned = CollectionList.sorted(join.entries ?? [], by: .name).filter { $0.product != nil }
        let found = CollectionList.filtered(owned, text: search, groupID: nil, rarity: nil, price: .any, playset: .any, playsetSize: 1)
        // One picture for all finishes of a printing.
        var seen: Set<Int> = []
        let products = found.compactMap(\.product).filter { seen.insert($0.productID).inserted }
        return VStack(alignment: .leading, spacing: Theme.controlGap) {
            HStack(spacing: Theme.controlGap) {
                Text("Picture").font(Theme.panelLineFont).foregroundStyle(Theme.muted)
                Spacer(minLength: 0)
                NoPictureButton(form: form)
            }
            #if os(iOS)
            .frame(minHeight: Theme.toolHeight)
            #endif
            TextField("Search your cards", text: $search, prompt: Text("Search your cards").foregroundStyle(Theme.faint))
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused(searches)
                #if os(macOS)
                // Return only leaves the field: it takes the key from "Save".
                .onSubmit { searches.wrappedValue = false }
                #endif
                .plainField()
                .accessibilityIdentifier("profile-edit-search")
            let sentence = sentence(isEmpty: owned.isEmpty, found: products.count).map {
                Text($0).font(Theme.panelLineFont).foregroundStyle(Theme.muted).accessibilityIdentifier("profile-edit-no-cards")
            }
            let cards = ForEach(products, id: \.productID) { PictureChoice(form: form, product: $0) }
            #if os(iOS)
            if let sentence { sentence.padding(.top, Theme.controlGap) }
            GalleryGrid(padded: false) { cards }.padding(.top, Theme.controlGap)
            #else
            // As high as all his cards need, up to a limit: the sheet keeps its height while he searches.
            if owned.isEmpty {
                if let sentence { sentence.padding(.top, Theme.controlGap) }
            } else {
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Theme.profileCardGap), count: Theme.profileCardColumns),
                              spacing: Theme.profileCardGap) { cards }
                        .padding(Theme.selectionRing)
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: Self.height(cards: Set(owned.map(\.row.productID)).count))
                .padding(-Theme.selectionRing)
                .overlay(alignment: .topLeading) { sentence }
                .padding(.top, Theme.controlGap)
            }
            #endif
        }
        .padding(.top, Theme.sectionHeadingGap)
        .task(id: key) { await join.run(key, model: model) }
    }

    #if os(macOS)
    private static func height(cards: Int) -> CGFloat {
        let columns = CGFloat(Theme.profileCardColumns), gap = Theme.profileCardGap
        let width = (Theme.eventSheetWidth - 2 * Theme.eventSheetMargin - gap * (columns - 1)) / columns
        let rows = (CGFloat(cards) / columns).rounded(.up)
        return min(rows * (width / PictureSize.cell.aspectRatio + gap) - gap + 2 * Theme.selectionRing, Theme.profileCardsMaxHeight)
    }
    #endif

    private func sentence(isEmpty: Bool, found: Int) -> String? {
        // Nothing before the first read.
        guard join.joined != nil else { return nil }
        if isEmpty { return "The cards you own in this game are shown here." }
        return found == 0 ? "No card matches \"\(search)\"." : nil
    }
}

private struct NoPictureButton: View {
    let form: MeForm

    var body: some View {
        Button("No picture") { form.picture = nil }
            .buttonStyle(.messageLink)
            .disabled(form.picture == nil)
            .accessibilityIdentifier("profile-edit-no-picture")
    }
}

private struct PictureChoice: View {
    let form: MeForm
    let product: ProductRecord

    var body: some View {
        let isChosen = form.picture == product.productID
        Button { form.picture = product.productID } label: {
            CardImage(product: product, size: .cell).selectionRing(isChosen)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(product.name)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier("profile-edit-card-\(product.productID)")
    }
}
