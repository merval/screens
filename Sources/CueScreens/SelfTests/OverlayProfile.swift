#if DEBUG
import AppKit
import QuartzCore

/// Run through Tools/dev/run_selftests.sh with CUESCREENS_PROFILE_OVERLAY=1.
/// Only the in-memory compositors run. No hardware or network sinks.
@MainActor
enum OverlayProfile {
    static func verify(_ check: (String, Bool) -> Void) async {
        let store = Store.shared
        guard let screen = store.show.screens.first(where: { $0.role == .audience }) else {
            check("overlay.audience", false)
            return
        }
        let p = presentation(moving: true)
        store.update(p)
        Live.shared.perform(.triggerSlide(presentation: p.id, index: 0))
        let outputs = [360, 360, 720].map {
            FrameCompositor(screenID: screen.id, width: $0 * 16 / 9, height: $0, frameRate: 30, keying: false)
        }
        var latest = [CGImage?](repeating: nil, count: outputs.count)
        for (index, output) in outputs.enumerated() {
            output.overlaySample = { _, image in latest[index] = image }
            output.start()
        }
        defer {
            for output in outputs { output.stop() }
            store.delete(p.id)
        }
        try? await Task.sleep(for: .milliseconds(350))
        let first = latest[0]
        check("overlay.shared", first != nil && first === latest[1])
        check("overlay.scale", first?.width == 640 && latest[2]?.width == 1280)
        outputs[1].stop()
        try? await Task.sleep(for: .milliseconds(200))
        check("overlay.continues", latest[0] != nil && latest[0] !== first && latest[1] === first)
        Live.shared.perform(.clearAll)
        try? await Task.sleep(for: .seconds(1))
        check("overlay.clears", latest[0] == nil && latest[2] == nil)
    }

    private static func presentation(moving: Bool) -> Presentation {
        var style = TextStyle()
        if moving { style.animation = TextAnimation(unit: .word, effect: .rise, motion: .wave) }
        var element = SlideElement(text: "Welcome to the community gathering\nPlease find a seat near the front")
        element.style = style
        return Presentation(name: "Overlay profile", kind: .message,
                            groups: [SlideGroup(name: "Test", color: .white, slides: [Slide(elements: [element])])])
    }

    static func run(_ path: String) async {
        let store = Store.shared
        guard store.show.screens.allSatisfy({ $0.output == .none }),
              let screen = store.show.screens.first(where: { $0.role == .audience }) else { return }
        var rows = [[String: Any]]()
        for moving in [false, true] {
            let p = presentation(moving: moving)
            store.update(p)
            Live.shared.perform(.triggerSlide(presentation: p.id, index: 0))
            try? await Task.sleep(for: .seconds(2))
            for height in [720, 1080] {
                for count in [1, 2, 3] {
                    let outputs = (0..<count).map { _ in
                        FrameCompositor(screenID: screen.id, width: height * 16 / 9, height: height,
                                        frameRate: 30, keying: false)
                    }
                    var times = [Double]()
                    var delays = [Double]()
                    var last: CGImage?
                    for output in outputs {
                        output.overlaySample = { seconds, image in
                            times.append(seconds * 1000)
                            last = image
                        }
                        output.start()
                    }
                    try? await Task.sleep(for: .milliseconds(300))
                    times.removeAll()
                    let start = CACurrentMediaTime()
                    // One outstanding probe at a time so a stall cannot flood the queue.
                    let probe = Task.detached {
                        while !Task.isCancelled {
                            try? await Task.sleep(for: .milliseconds(10))
                            let sent = CACurrentMediaTime()
                            await MainActor.run { delays.append((CACurrentMediaTime() - sent) * 1000) }
                        }
                    }
                    try? await Task.sleep(for: .seconds(2))
                    probe.cancel()
                    await probe.value
                    let duration = CACurrentMediaTime() - start
                    for output in outputs { output.stop() }
                    let sorted = delays.sorted()
                    let row: [String: Any] = ["moving": moving, "height": height, "outputs": count,
                        "renders": times.count, "mainPercent": times.reduce(0,+) / (10 * duration),
                        "p95ms": sorted.isEmpty ? -1 : sorted[sorted.count * 95 / 100],
                        "maxMs": sorted.last ?? -1, "samples": sorted.count,
                        "bitmapWidth": last?.width ?? 0]
                    rows.append(row)
                    try? JSONSerialization.data(withJSONObject: rows).write(to: URL(fileURLWithPath: path + ".profile"))
                }
            }
            Live.shared.perform(.clearAll)
            store.delete(p.id)
        }
        try? JSONSerialization.data(withJSONObject: ["profile": rows.count == 12]).write(to: URL(fileURLWithPath: path))
    }
}
#endif
