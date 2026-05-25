import SwiftUI
import UIKit

/// SwiftUI wrapper around a multitouch UIView that draws the piano keyboard.
struct PianoKeyboardView: UIViewRepresentable {
    /// MIDI value of the leftmost C displayed.
    var startMidi: Int
    /// Number of octaves displayed.
    var octaves: Int
    var showLabels: Bool
    /// Called when a finger presses a key (written MIDI).
    var onNoteOn: (Int) -> Void
    /// Called when a finger releases a key (written MIDI).
    var onNoteOff: (Int) -> Void

    func makeUIView(context: Context) -> PianoUIKitView {
        let view = PianoUIKitView()
        view.onNoteOn = onNoteOn
        view.onNoteOff = onNoteOff
        view.configure(startMidi: startMidi, octaves: octaves, showLabels: showLabels)
        return view
    }

    func updateUIView(_ view: PianoUIKitView, context: Context) {
        view.onNoteOn = onNoteOn
        view.onNoteOff = onNoteOff
        view.configure(startMidi: startMidi, octaves: octaves, showLabels: showLabels)
    }
}

final class PianoUIKitView: UIView {

    var onNoteOn: ((Int) -> Void)?
    var onNoteOff: ((Int) -> Void)?

    private var startMidi: Int = 48
    private var octaves: Int = 2
    private var showLabels: Bool = true

    private var layouts: [KeyLayout] = []
    /// Maps each currently-pressed key MIDI to a refcount of touches on it.
    private var pressedRefcount: [Int: Int] = [:]
    /// Tracks which key each active touch is currently bound to.
    private var touchToMidi: [ObjectIdentifier: Int] = [:]

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isMultipleTouchEnabled = true
        contentMode = .redraw
    }
    required init?(coder: NSCoder) { fatalError() }

    func configure(startMidi: Int, octaves: Int, showLabels: Bool) {
        let changed = self.startMidi != startMidi || self.octaves != octaves || self.showLabels != showLabels
        self.startMidi = startMidi
        self.octaves = octaves
        self.showLabels = showLabels
        if changed {
            releaseAllPressed()
            setNeedsLayout()
            setNeedsDisplay()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layouts = PianoKeyLayoutBuilder.build(
            in: bounds.size,
            startMidi: startMidi,
            octaves: octaves,
            showLabels: showLabels
        )
        setNeedsDisplay()
    }

    // MARK: - Drawing

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }

        // White keys.
        for key in layouts where !key.isBlack {
            let pressed = (pressedRefcount[key.midi] ?? 0) > 0
            ctx.setFillColor((pressed ? UIColor.systemBlue.withAlphaComponent(0.35) : UIColor.white).cgColor)
            ctx.fill(key.frame)
            ctx.setStrokeColor(UIColor.black.withAlphaComponent(0.4).cgColor)
            ctx.setLineWidth(1)
            ctx.stroke(key.frame)
            drawLabel(key.label, in: key.frame, isBlack: false)
        }

        // Black keys on top.
        for key in layouts where key.isBlack {
            let pressed = (pressedRefcount[key.midi] ?? 0) > 0
            ctx.setFillColor((pressed ? UIColor.systemBlue.cgColor : UIColor.black.cgColor))
            ctx.fill(key.frame)
            ctx.setStrokeColor(UIColor.black.cgColor)
            ctx.setLineWidth(1)
            ctx.stroke(key.frame)
            drawLabel(key.label, in: key.frame, isBlack: true)
        }
    }

    private func drawLabel(_ text: String, in rect: CGRect, isBlack: Bool) {
        guard !text.isEmpty else { return }
        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: isBlack ? 10 : 12, weight: .medium),
            .foregroundColor: isBlack ? UIColor.white : UIColor.darkGray
        ]
        let attributed = NSAttributedString(string: text, attributes: attrs)
        let size = attributed.size()
        let drawRect = CGRect(
            x: rect.midX - size.width / 2,
            y: rect.maxY - size.height - 6,
            width: size.width,
            height: size.height
        )
        attributed.draw(in: drawRect)
    }

    // MARK: - Hit testing

    private func keyMidi(at point: CGPoint) -> Int? {
        // Black keys first (drawn on top).
        for key in layouts.reversed() where key.isBlack {
            if key.frame.contains(point) { return key.midi }
        }
        for key in layouts where !key.isBlack {
            if key.frame.contains(point) { return key.midi }
        }
        return nil
    }

    // MARK: - Touch handling

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let p = touch.location(in: self)
            guard let midi = keyMidi(at: p) else { continue }
            touchToMidi[ObjectIdentifier(touch)] = midi
            press(midi: midi)
        }
        setNeedsDisplay()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        var changed = false
        for touch in touches {
            let p = touch.location(in: self)
            let id = ObjectIdentifier(touch)
            let newMidi = keyMidi(at: p)
            let oldMidi = touchToMidi[id]
            if newMidi != oldMidi {
                if let old = oldMidi { release(midi: old) }
                if let new = newMidi {
                    press(midi: new)
                    touchToMidi[id] = new
                } else {
                    touchToMidi.removeValue(forKey: id)
                }
                changed = true
            }
        }
        if changed { setNeedsDisplay() }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        endTouches(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        endTouches(touches)
    }

    private func endTouches(_ touches: Set<UITouch>) {
        for touch in touches {
            let id = ObjectIdentifier(touch)
            if let midi = touchToMidi.removeValue(forKey: id) {
                release(midi: midi)
            }
        }
        setNeedsDisplay()
    }

    private func press(midi: Int) {
        let prev = pressedRefcount[midi] ?? 0
        pressedRefcount[midi] = prev + 1
        if prev == 0 { onNoteOn?(midi) }
    }

    private func release(midi: Int) {
        let prev = pressedRefcount[midi] ?? 0
        if prev <= 1 {
            pressedRefcount.removeValue(forKey: midi)
            onNoteOff?(midi)
        } else {
            pressedRefcount[midi] = prev - 1
        }
    }

    private func releaseAllPressed() {
        for midi in pressedRefcount.keys { onNoteOff?(midi) }
        pressedRefcount.removeAll()
        touchToMidi.removeAll()
    }
}
