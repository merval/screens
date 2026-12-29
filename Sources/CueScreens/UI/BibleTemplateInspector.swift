import SwiftUI

struct BibleTemplateInspector: View {
    @Binding var template: ScriptureTemplate
    var cancel: () -> Void
    var save: () -> Void
    @State private var citation = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Template editor").font(Signal.heading)
            TextField("Template name", text: $template.name).textFieldStyle(.roundedBorder)
            ColorPicker("Background", selection: Binding(
                get: { template.theme.background.color },
                set: { template.theme.background = RGBA($0) }
            ))
            Picker("Text box", selection: $citation) {
                Text("Verses").tag(false)
                Text("Reference").tag(true)
            }.pickerStyle(.segmented).help("Choose which text box to edit")
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ScriptureBoxControls(box: citation ? $template.citationBox : $template.theme.textBox)
                    Divider()
                    ThemeTextInspector(style: citation ? $template.citation : $template.theme.text)
                }.padding(.trailing, 8)
            }
            HStack {
                Button("Cancel", action: cancel).help("Discard template edits")
                Spacer()
                Button("Save template", action: save)
                    .disabled(template.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .help("Save this layout in the current library")
            }
        }.padding(14)
    }
}

private struct ScriptureBoxControls: View {
    @Binding var box: Box

    var body: some View {
        VStack(spacing: 8) {
            control("Left", $box.x, 0...max(0, canvasSize.width - box.w))
            control("Top", $box.y, 0...max(0, canvasSize.height - box.h))
            control("Width", $box.w, 80...max(80, canvasSize.width - box.x))
            control("Height", $box.h, 40...max(40, canvasSize.height - box.y))
        }
    }

    private func control(_ name: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        HStack {
            Text(name).frame(width: 52, alignment: .leading)
            Slider(value: value, in: range, step: 1).accessibilityLabel(name)
            Text(String(Int(value.wrappedValue))).monospacedDigit().frame(width: 40)
        }
    }
}
