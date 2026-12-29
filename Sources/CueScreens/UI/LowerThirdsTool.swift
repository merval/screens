import SwiftUI

/// Reusable operator cues. Editing a draft never changes the graphic already on air.
struct LowerThirdsTool: View {
    private let store = Store.shared
    private let live = Live.shared
    private let ui = UIState.shared
    @State private var editing: LowerThirdCue?

    private var canEdit: Bool { ui.gate(.editLibrary) == .open }
    private var canFire: Bool { ui.gate(.fireSlides) == .open }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Lower Thirds").font(Signal.heading)
                Spacer()
                Button("Quick take…") {
                    let screen = store.show.screens.first { $0.id == Defaults.streamID && $0.role == .audience }
                        ?? store.show.screens.first { $0.role == .audience && $0.name.caseInsensitiveCompare("Stream") == .orderedSame }
                    editing = LowerThirdCue(name: "", assignment: SlideLowerThird(
                        designID: store.show.lowerThirds.first?.id, screenID: screen?.id))
                }.help("Prepare a one-off graphic or save a reusable button")
            }
            if canEdit {
                Button("Edit designs…") { DesignWindow.open(.lowerThird(nil)) }
                    .help("Create and edit lower-third artwork and animations")
            }
            ForEach(store.show.screens) { screen in
                if let run = live.lowerThirds[screen.id] {
                    HStack {
                        VStack(alignment: .leading) {
                            Text("LIVE · \(screen.name)").foregroundStyle(Signal.program)
                            Text(run.assignment.words).lineLimit(2)
                        }
                        Spacer()
                        Button("Clear") {
                            guard canFire, live.lowerThirds[screen.id]?.slideID == run.slideID else { return }
                            live.clearLowerThird(on: screen.id)
                        }.disabled(!canFire).help("Clear only the lower third on \(screen.name)")
                    }.padding(8).background(Signal.surfaceRaised, in: RoundedRectangle(cornerRadius: 6))
                }
            }
            if store.show.lowerThirdCues.isEmpty {
                Text("Use Quick take to enter text and choose a design. Save a button to reuse it here.")
                    .foregroundStyle(Signal.inkMuted)
            }
            ForEach(store.show.lowerThirdCues) { cue in
                tile(cue)
            }
        }
        .screensPopover(item: $editing) { cue in
            LowerThirdCueEditor(cue: cue)
        }
    }

    private func tile(_ cue: LowerThirdCue) -> some View {
        let value = cue.assignment
        let screen = store.show.screens.first { $0.id == value.screenID }
        let design = store.show.lowerThirds.first { $0.id == value.designID }
        let active = live.lowerThirds.values.contains { $0.slideID == cue.id }
        return HStack {
            Button {
                guard canFire else { return }
                live.fireLowerThird(cue)
            } label: {
                HStack {
                    if let design {
                        CanvasFit(background: .black) {
                            LowerThirdView(design: design, words: value.words, textX: value.textX, textY: value.textY)
                        }.frame(width: 88, height: 50)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(cue.name).font(.headline).lineLimit(1)
                        Text(screen?.name ?? "Missing screen").font(.caption)
                        Text(design?.name ?? "Missing design").font(.caption).foregroundStyle(Signal.inkMuted)
                    }
                    Spacer()
                }.padding(6).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canFire || !live.canTakeLowerThird(value))
            .help("Play \(cue.name) on \(screen?.name ?? "the assigned screen")")
            if canEdit {
                Menu {
                    Button("Edit…") { editing = cue }
                    Button("Duplicate") {
                        var copy = cue
                        copy.id = UUID()
                        copy.name += " copy"
                        store.editShow { $0.lowerThirdCues.append(copy) }
                    }
                    Button("Delete", role: .destructive) {
                        store.editShow { $0.lowerThirdCues.removeAll { $0.id == cue.id } }
                    }.disabled(active)
                } label: { Image(systemName: "ellipsis.circle") }
                .menuIndicator(.hidden).menuStyle(.borderlessButton).fixedSize().help("Manage \(cue.name)")
            }
        }
        .background(active ? Signal.program.opacity(0.2) : Signal.surfaceRaised, in: RoundedRectangle(cornerRadius: 6))
    }
}

private struct LowerThirdCueEditor: View {
    @State var cue: LowerThirdCue
    @Environment(\.dismiss) private var dismiss
    private let store = Store.shared
    private let live = Live.shared
    private let ui = UIState.shared

    var body: some View {
        VStack(spacing: 0) {
            TextField("Button name (optional)", text: $cue.name).textFieldStyle(.roundedBorder).padding(12)
            SlideLowerThirdSettings(standalone: true, assignment: Binding(
                get: { cue.assignment }, set: { if let value = $0 { cue.assignment = value } }
            ), slideID: cue.id, allowsAutomaticTake: false)

            if !live.canTakeLowerThird(cue.assignment) {
                Text("Choose a design and screen, then enter text.").foregroundStyle(Signal.warning)
            }
            HStack {

                Button("Cancel") { dismiss() }.help("Discard edits")
                Spacer()
                if ui.gate(.editLibrary) == .open {
                    Button("Save button") {
                        cue.name = cue.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        if cue.name.isEmpty { cue.name = String(cue.assignment.words.split(whereSeparator: { $0.isNewline }).first ?? "") }
                        store.editShow { show in
                            if let i = show.lowerThirdCues.firstIndex(where: { $0.id == cue.id }) {
                                show.lowerThirdCues[i] = cue
                            } else { show.lowerThirdCues.append(cue) }
                        }
                        dismiss()
                    }.disabled(!live.canTakeLowerThird(cue.assignment)).help("Store this cue without putting it live")
                }
                Button("Take live") {
                    guard ui.allows(.fireSlides) else { return }
                    live.fireLowerThird(cue)
                    dismiss()
                }.disabled(ui.gate(.fireSlides) != .open || !live.canTakeLowerThird(cue.assignment)).help("Play this graphic immediately without saving edits")
            }
            .padding(12)
        }.frame(width: 420)
    }
}
