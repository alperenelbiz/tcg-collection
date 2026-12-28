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

#if os(iOS)
/// "Edit profile", over the profile: name, player ID and the picture, a card he owns in this game. Nothing is saved before "Save".
struct ProfileEdit: View {
    let gameID: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// As it was when this opened. State, as the draft: the view is made again with every change of the library.
    @State private var opened: MeDraft
    /// What is typed: a reload of the game's file leaves it alone.
    @State private var draft: MeDraft
    @State private var search = ""
    @State private var product: ProductRecord?
    @State private var join = RowsJoin()

    init(me: Me, gameID: String) {
        self.gameID = gameID
        _opened = State(initialValue: MeDraft(me))
        _draft = State(initialValue: MeDraft(me))
    }

    var body: some View {
        let library = model.library, locked = library.countsLocked(game: gameID)
        let key = RowsJoin.key(game: gameID, model: model)
        VStack(spacing: 0) {
            EventSheetHeader(title: "Edit profile", save: save, canSave: library.canChange(game: gameID)) { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    AvatarPicture(product: product?.productID == draft.picture ? product : nil, size: Theme.profileEditPicture)
                        .productRead(draft.picture, game: gameID, into: $product)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Theme.sheetSpacing)
                    if let locked {
                        Text(locked)
                            .font(Theme.panelLineFont)
                            .foregroundStyle(Theme.muted)
                            .accessibilityIdentifier("profile-edit-note")
                    }
                    // Another game's name is what shows until he gives one here.
                    field("Name", $draft.name, prompt: library.shownName(game: gameID) ?? "", id: "name")
                        .textContentType(.name)
                    field(ProfileFacts.idLabel(game: gameID, inForm: true), $draft.playerID, prompt: "", id: "id")
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    pictures
                }
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, Theme.margin)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .task(id: key) { await join.run(key, model: model) }
        .presentationDetents([.large])
        .presentationBackground(Theme.ground)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("profile-edit-sheet")
    }

    private func save() {
        if model.saveMe(draft, from: opened, game: gameID) { dismiss() }
    }

    private func field(_ label: String, _ text: Binding<String>, prompt: String, id: String) -> some View {
        LabelledRow(label: label) {
            TextField(label, text: text, prompt: Text(prompt).foregroundStyle(Theme.faint))
                // Not in the binding: the field goes on showing a text that its binding refuses. A longer one from the file
                // stays until it is changed.
                .onChange(of: text.wrappedValue) { _, new in text.wrappedValue = MeDraft.limited(new) }
                .foregroundStyle(Theme.text)
                .frame(minHeight: Theme.formRowHeight)
                .contentShape(Rectangle())
                .accessibilityIdentifier("profile-edit-\(id)")
        }
    }

    private var pictures: some View {
        let owned = CollectionList.sorted(join.entries ?? [], by: .name).filter { $0.product != nil }
        let found = CollectionList.filtered(owned, text: search, groupID: nil, rarity: nil, price: .any, playset: .any, playsetSize: 1)
        // One picture for all finishes of a printing.
        var seen: Set<Int> = []
        let products = found.compactMap(\.product).filter { seen.insert($0.productID).inserted }
        return VStack(alignment: .leading, spacing: Theme.controlGap) {
            HStack(spacing: Theme.controlGap) {
                Text("Picture").font(Theme.panelLineFont).foregroundStyle(Theme.muted)
                Spacer(minLength: 0)
                Button("No picture") { draft.picture = nil }
                    .buttonStyle(.messageLink)
                    .disabled(draft.picture == nil)
                    .accessibilityIdentifier("profile-edit-no-picture")
            }
            .frame(minHeight: Theme.toolHeight)
            TextField("Search your cards", text: $search, prompt: Text("Search your cards").foregroundStyle(Theme.faint))
                .autocorrectionDisabled()
                .submitLabel(.search)
                .plainField()
                .accessibilityIdentifier("profile-edit-search")
            if let sentence = sentence(isEmpty: owned.isEmpty, found: products.count) {
                Text(sentence)
                    .font(Theme.panelLineFont)
                    .foregroundStyle(Theme.muted)
                    .padding(.top, Theme.controlGap)
                    .accessibilityIdentifier("profile-edit-no-cards")
            }
            GalleryGrid(padded: false) {
                ForEach(products, id: \.productID) { product in
                    let isChosen = draft.picture == product.productID
                    Button { draft.picture = product.productID } label: {
                        CardImage(product: product, size: .cell).selectionRing(isChosen)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(product.name)
                    .accessibilityAddTraits(isChosen ? .isSelected : [])
                    .accessibilityIdentifier("profile-edit-card-\(product.productID)")
                }
            }
            .padding(.top, Theme.controlGap)
        }
        .padding(.top, Theme.phoneHeadingGap)
    }

    private func sentence(isEmpty: Bool, found: Int) -> String? {
        // Nothing before the first read.
        guard join.joined != nil else { return nil }
        if isEmpty { return "The cards you own in this game are shown here." }
        return found == 0 ? "No card matches \"\(search)\"." : nil
    }
}
#endif
