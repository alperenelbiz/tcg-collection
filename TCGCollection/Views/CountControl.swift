import SwiftUI

/// `−`, the count, `+` on one `raised` field: how many copies of one printing in one finish the user owns, or has for sale.
/// Tabular digits, no accent. `−` is disabled at 0, `+` at `maximum` (For Sale: the owned count). A nil count (not known:
/// the game's file is refused or not read yet) shows `—` and turns both buttons off. `set` gets the new count (the shown
/// count ± 1); a parent's `.disabled` turns both off too.
/// Identifiers: `<prefix>-minus-<key>`, `<prefix>-value-<key>`, `<prefix>-plus-<key>`; by default `count-…-<label>` (a
/// label with spaces, such as `1st Edition`, keeps them); an empty key gives `<prefix>-minus` (the card page's Wanted
/// control: `wanted-minus`). `−` and `+` repeat while they are held; a press on the number types it (`CountNumber`).
/// VoiceOver reads "Remove one <label>" and "Add one <label>", or `spoken` when given (Wanted:
/// "Want one fewer", "Want one more").
struct CountControl: View {
    let count: Int?
    let label: String
    let maximum: Int?
    let prefix: String
    let key: String
    /// What VoiceOver reads for `−` and `+`; nil: "Remove one <label>", "Add one <label>".
    let spoken: (remove: String, add: String)?
    let font: Font
    /// The card panel: `−` and `+` apart, each on its own field, the number between them on the ground.
    let isApart: Bool
    let set: (Int) -> Void

    /// What the control shows now. A held button calls the action it had when it was pressed, over and over: with the count of
    /// that moment in it, it would set the same number each time.
    private final class Live {
        var count: Int?
        var maximum: Int?
        var set: (Int) -> Void = { _ in }

        func step(by delta: Int) {
            guard let count, count + delta >= 0, delta < 0 || count < maximum ?? .max else { return }
            set(count + delta)
        }
    }
    @State private var live = Live()

    /// The field's height; a text button beside it (`FieldButtonStyle`) has the same. The iPhone: 44 pt, a touch target
    /// (its `−` and `+` are 44 × 44 pt there).
    #if os(iOS)
    static let height: CGFloat = 44
    #else
    static let height: CGFloat = 22
    #endif
    /// The width of a `−` or `+`: 44 pt on the iPhone, a square touch target.
    #if os(iOS)
    static let stepWidth: CGFloat = 44
    #else
    static let stepWidth: CGFloat = 24
    #endif
    /// The width of the number, so the field keeps its size from 0 to 99.
    private static let numberWidth: CGFloat = 28
    /// Of the whole field, up to 99.
    static let width = stepWidth * 2 + numberWidth
    /// Between the number and a `−` or `+` that has its own field.
    private static let apartGap: CGFloat = 2

    init(count: Int?, label: String, maximum: Int? = nil, prefix: String = "count", key: String? = nil,
         spoken: (remove: String, add: String)? = nil, font: Font = Theme.bodyFont, isApart: Bool = false, set: @escaping (Int) -> Void) {
        self.count = count
        self.label = label
        self.maximum = maximum
        self.prefix = prefix
        self.key = key ?? label
        self.spoken = spoken
        self.font = font
        self.isApart = isApart
        self.set = set
    }

    var body: some View {
        let _ = (live.count = count, live.maximum = maximum, live.set = set)
        let suffix = key.isEmpty ? "" : "-\(key)"
        HStack(spacing: 0) {
            step("−", name: spoken?.remove ?? "Remove one \(label)", identifier: "\(prefix)-minus\(suffix)", by: -1)
                .disabled((count ?? 0) == 0)
            CountNumber(count: count, label: label, maximum: maximum, identifier: "\(prefix)-value\(suffix)", width: Self.numberWidth - (isApart ? Self.apartGap * 2 : 0),
                        set: set)
                .fontWeight(isApart ? .semibold : nil)
                .padding(.horizontal, isApart ? Self.apartGap : 0)
            step("+", name: spoken?.add ?? "Add one \(label)", identifier: "\(prefix)-plus\(suffix)", by: 1)
                .disabled(count == nil || maximum.map { (count ?? 0) >= $0 } == true)
        }
        .font(font)
        .monospacedDigit()
        .background(isApart ? .clear : Theme.raised, in: RoundedRectangle(cornerRadius: Theme.pictureRadius))
        .fixedSize()
    }

    private func step(_ symbol: String, name: String, identifier: String, by delta: Int) -> some View {
        Group {
            #if os(macOS)
            if isApart {
                Button { live.step(by: delta) } label: { Text(symbol).frame(width: Theme.quickAddStepWidth) }
                    .buttonStyle(FieldButtonStyle.quickAdd(padding: 0, height: Theme.quickAddStepHeight))
            } else {
                joined(symbol, by: delta)
            }
            #else
            Button { live.step(by: delta) } label: { Text(symbol) }
                .buttonStyle(StepStyle(isApart: isApart))
            #endif
        }
        // Held down it goes on; `disabled` ends it at 0 and at the maximum.
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(name)
        .accessibilityIdentifier(identifier)
    }

    #if os(macOS)
    private func joined(_ symbol: String, by delta: Int) -> some View {
        Button { live.step(by: delta) } label: { Text(symbol) }
            .buttonStyle(StepStyle())
    }
    #endif
}

#if os(iOS)
extension EnvironmentValues {
    /// The side of a touch target. The card sheet sets a larger one: iOS draws a half-height sheet a little smaller than
    /// it is (386 of 402 pt on the iPhone 17), and its controls with it.
    @Entry var touchTarget: CGFloat = CountControl.height
}
#endif

/// A `−` or `+` of `CountControl`: the symbol in `text` on the field, `faint` when disabled, dimmed while pressed. No fill
/// of its own and no accent: the field is the control. The iPhone's card sheet (`isApart`): a field in each touch target.
private struct StepStyle: ButtonStyle {
    #if os(iOS)
    var isApart = false
    #endif
    @Environment(\.isEnabled) private var isEnabled
    #if os(iOS)
    @Environment(\.touchTarget) private var target
    #endif

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isEnabled ? Theme.text : Theme.faint)
            .opacity(configuration.isPressed ? 0.6 : 1)
            #if os(iOS)
            .frame(width: target, height: target)
            .background {
                if isApart {
                    RoundedRectangle(cornerRadius: Theme.sheetButtonRadius)
                        .fill(Theme.raised)
                        .frame(width: Theme.sheetStepWidth, height: Theme.sheetStepHeight)
                }
            }
            #else
            .frame(width: CountControl.stepWidth, height: CountControl.height)
            #endif
            .contentShape(Rectangle())
    }
}

/// A text button beside a `CountControl` (For Sale's "Sold"): its label in `text` on a `raised` field as high as the
/// control, `faint` when disabled, dimmed while pressed. No border, no badge, no accent.
struct FieldButtonStyle: ButtonStyle {
    var font = Theme.bodyFont
    /// The field takes the width it is given (the card panel's two buttons share a row).
    var fills = false
    var fill = Theme.raised
    var radius = Theme.pictureRadius
    var padding: CGFloat = 10
    /// The Mac's height; the iPhone's is the touch target.
    var height = CountControl.height
    @Environment(\.isEnabled) private var isEnabled
    #if os(iOS)
    @Environment(\.touchTarget) private var target
    #endif

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(font)
            .foregroundStyle(isEnabled ? Theme.text : Theme.faint)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .padding(.horizontal, padding)
            .frame(maxWidth: fills ? .infinity : nil)
            #if os(iOS)
            // At least a touch target; a label that wraps makes it taller.
            .frame(minHeight: target)
            #else
            .frame(height: height)
            #endif
            .background(fill, in: RoundedRectangle(cornerRadius: radius))
            .contentShape(RoundedRectangle(cornerRadius: radius))
    }
}
