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

/// "Edit profile", over the profile: name, player ID and the picture, a card he owns in this game. Nothing is saved before
/// "Save"; once something is changed only "Cancel" drops it, no swipe.
struct ProfileEdit: View {
    let gameID: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// State: the view is made again with every change of the library, and a reload of the game's file leaves this alone.
    @State private var form: MeForm
    @State private var product: ProductRecord?

    init(me: Me, gameID: String) {
        self.gameID = gameID
        _form = State(initialValue: MeForm(me))
    }

    var body: some View {
        let locked = model.meLocked(game: gameID)
        VStack(spacing: 0) {
            EventSheetHeader(title: "Edit profile", save: save, canSave: locked == nil) { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    AvatarPicture(product: product?.productID == form.picture ? product : nil, size: Theme.profileEditPicture)
                        .productRead(form.picture, game: gameID, into: $product)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Theme.sheetSpacing)
                    if let locked {
                        Text(locked)
                            .font(Theme.panelLineFont)
                            .foregroundStyle(Theme.muted)
                            .accessibilityIdentifier("profile-edit-note")
                    }
                    // Another game's name is what shows until he gives one here.
                    field("Name", $form.name, prompt: model.library.otherName(game: gameID) ?? "", id: "name")
                        .textContentType(.name)
                    field(ProfileFacts.idLabel(game: gameID, inForm: true), $form.playerID, prompt: "", id: "id")
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    ProfilePictures(form: form, gameID: gameID)
                }
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, Theme.margin)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .interactiveDismissDisabled(form.draft != form.opened)
        .presentationDetents([.large])
        .presentationBackground(Theme.ground)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("profile-edit-sheet")
    }

    private func save() {
        if model.saveMe(form.draft, from: form.opened, game: gameID) { dismiss() }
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
}

/// His cards to choose from. It reads the search text and the cards; which one is chosen only the cells know.
private struct ProfilePictures: View {
    let form: MeForm
    let gameID: String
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
                    PictureChoice(form: form, product: product)
                }
            }
            .padding(.top, Theme.controlGap)
        }
        .padding(.top, Theme.phoneHeadingGap)
        .task(id: key) { await join.run(key, model: model) }
    }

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
#endif
