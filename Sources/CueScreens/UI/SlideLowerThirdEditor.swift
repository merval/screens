import SwiftUI

struct SlideLowerThirdButton: View {
    @Binding var assignment: SlideLowerThird?
    var slideID: UUID
    var allowsAutomaticTake: Bool
    @State private var open = false

    var body: some View {
        Button {
            open.toggle()
        } label: {
            Label(assignment == nil ? "Lower third…" : "Lower third assigned", systemImage: "rectangle.bottomthird.inset.filled")
        }
        .screensPopover(isPresented: $open, arrowEdge: .bottom) {
            SlideLowerThirdSettings(assignment: $assignment, slideID: slideID, allowsAutomaticTake: allowsAutomaticTake)
        }
    }
}

struct SlideLowerThirdLiveControls: View {
    var assignment: SlideLowerThird
    var slideID: UUID
    private let live = Live.shared
    private let ui = UIState.shared

    var body: some View {
        let activeScreen = live.lowerThirds.first { $0.value.slideID == slideID }?.key
        HStack(spacing: 8) {
            Button(activeScreen == nil ? "Take" : "Retake") {
                guard ui.allows(.fireSlides) else { return }
                if let activeScreen, activeScreen != assignment.screenID { live.clearLowerThird(on: activeScreen) }
                live.takeLowerThird(assignment, slideID: slideID)
            }
            .help("Play the lower third on its assigned screen")
            .disabled(!live.canTakeLowerThird(assignment))
            Button("Clear") {
                guard ui.allows(.fireSlides), let activeScreen,
                      live.lowerThirds[activeScreen]?.slideID == slideID else { return }
                live.clearLowerThird(on: activeScreen)
            }
            .help("Play the lower third’s exit animation")
            .disabled(activeScreen == nil)
        }
        .disabled(!ui.allows(.fireSlides))
    }
}

struct SlideLowerThirdSettings: View {
    var standalone = false
    @Binding var assignment: SlideLowerThird?
    var slideID: UUID
    var allowsAutomaticTake: Bool
    @State private var previewStart: Date?
    @GestureState private var textDrag: CGSize = .zero
    private let store = Store.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !standalone { Text("Slide lower third").font(.headline) }
            if assignment == nil {
                Button("Add lower third") { assignment = SlideLowerThird() }
            } else {
                Picker("Design", selection: field(\.designID)) {
                    Text("Choose a design").tag(UUID?.none)
                    ForEach(store.show.lowerThirds) { Text($0.name).tag(Optional($0.id)) }
                    if let id = assignment?.designID, !store.show.lowerThirds.contains(where: { $0.id == id }) {
                        Text("Missing design").tag(Optional(id))
                    }
                }
                Picker("Output screen", selection: field(\.screenID)) {
                    Text("Choose a screen").tag(UUID?.none)
                    ForEach(store.show.screens) { Text($0.name).tag(Optional($0.id)) }
                    if let id = assignment?.screenID, !store.show.screens.contains(where: { $0.id == id }) {
                        Text("Missing screen").tag(Optional(id))
                    }
                }
                if store.show.lowerThirds.isEmpty {
                    Text("Create a design in Edit looks, themes and stage → Lower thirds.")
                        .foregroundStyle(.secondary)
                }
                Text("Lower-third text").font(.subheadline)
                TextEditor(text: field(\.words))
                    .accessibilityLabel("Lower-third text")
                    .font(.body)
                    .frame(height: 64)
                    .border(Signal.line)
                Text("For a two-line design, put the name on the first line and the title on the second.")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    offsetField("Text X", field(\.textX))
                    offsetField("Text Y", field(\.textY))
                    Button("Reset position") {
                        assignment?.textX = 0
                        assignment?.textY = 0
                    }
                }
                if let value = assignment, let design = store.show.lowerThirds.first(where: { $0.id == value.designID }) {
                    preview(design: design, value: value)
                    HStack {
                        Button("Play preview") { previewStart = Date() }
                        Text("Drag in the preview to position the text.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if allowsAutomaticTake {
                    Toggle("Take automatically with slide", isOn: Binding(
                        get: { assignment?.manualOnly != true },
                        set: { assignment?.manualOnly = $0 ? nil : true }))
                } else if !standalone {
                    Text("Use Take to show a lower third for an announcement.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                HStack {
                    Toggle("Auto-clear after", isOn: Binding(
                        get: { assignment?.autoClear != nil },
                        set: { assignment?.autoClear = $0 ? 5 : nil }))
                    if assignment?.autoClear != nil {
                        TextField("Seconds", value: Binding(
                            get: { assignment?.autoClear ?? 5 },
                            set: { if $0.isFinite { assignment?.autoClear = max(0.1, $0) } }),
                            format: .number)
                            .labelsHidden().frame(width: 55)
                        Text("seconds").foregroundStyle(.secondary)
                    }
                }
                if !standalone {
                    HStack {
                        if let assignment { SlideLowerThirdLiveControls(assignment: assignment, slideID: slideID) }
                        Spacer()
                        Button("Remove lower third", role: .destructive) {
                            let live = Live.shared
                            for screenID in live.lowerThirds.keys where live.lowerThirds[screenID]?.slideID == slideID {
                                live.clearLowerThird(on: screenID)
                            }
                            assignment = nil
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 410)
    }

    private func preview(design: LowerThird, value: SlideLowerThird) -> some View {
        GeometryReader { geo in
            let scale = max(1, geo.size.width) / canvasSize.width
            CanvasFit(background: .black) {
                LowerThirdView(design: design, words: value.words,
                              textX: value.textX + textDrag.width / scale,
                              textY: value.textY + textDrag.height / scale)
                    .environment(\.buildStart, previewStart)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture()
                .updating($textDrag) { drag, offset, _ in offset = drag.translation }
                .onEnded { drag in
                    guard var edited = assignment else { return }
                    edited.textX += drag.translation.width / scale
                    edited.textY += drag.translation.height / scale
                    assignment = edited
                })
        }
        .aspectRatio(16 / 9, contentMode: .fit)
    }

    private func offsetField(_ title: String, _ value: Binding<Double>) -> some View {
        TextField(title, value: value, format: .number)
            .help("Offset from the design’s text position, in canvas pixels")
    }

    private func field<Value>(_ key: WritableKeyPath<SlideLowerThird, Value>) -> Binding<Value> {
        Binding(get: { (assignment ?? SlideLowerThird())[keyPath: key] },
                set: { assignment?[keyPath: key] = $0 })
    }
}
