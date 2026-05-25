import UIKit

/// Geometry for a single key. Coordinates are in the keyboard view's bounds.
struct KeyLayout {
    let midi: Int
    let isBlack: Bool
    let frame: CGRect
    /// Display label (e.g., "C", "C♯", "C4"). Pre-formatted by the layout builder.
    let label: String
}

/// Pre-computes the frames for white + black keys for a given written MIDI
/// range and view size. Black keys come last in the returned array so a
/// front-to-back hit test should walk in reverse.
enum PianoKeyLayoutBuilder {

    /// Build layout from `startMidi` (must land on C) spanning `octaves` octaves.
    static func build(in size: CGSize, startMidi: Int, octaves: Int, showLabels: Bool) -> [KeyLayout] {
        precondition(startMidi % 12 == 0, "startMidi must be a C")
        precondition(octaves >= 1)

        var result: [KeyLayout] = []
        let whiteKeysPerOctave = 7
        let whiteKeyCount = whiteKeysPerOctave * octaves
        let whiteW = size.width / CGFloat(whiteKeyCount)
        let whiteH = size.height
        let blackW = whiteW * 0.62
        let blackH = whiteH * 0.62

        // White keys.
        var whiteIdx = 0
        for oct in 0..<octaves {
            for pcWhite in [0, 2, 4, 5, 7, 9, 11] {
                let midi = startMidi + oct * 12 + pcWhite
                let x = CGFloat(whiteIdx) * whiteW
                let frame = CGRect(x: x, y: 0, width: whiteW, height: whiteH)
                let pcName = MusicTheory.sharpNames[pcWhite]
                let label: String = {
                    guard showLabels else { return "" }
                    // Only annotate octave on C to keep the keyboard readable.
                    return pcWhite == 0 ? "\(pcName)\((midi / 12) - 1)" : pcName
                }()
                result.append(KeyLayout(midi: midi, isBlack: false, frame: frame, label: label))
                whiteIdx += 1
            }
        }

        // Black keys: sit at the boundary between two adjacent white keys.
        // For each octave, black key pitch classes and the white index (within
        // that octave) of the white key directly to their LEFT.
        let blackOffsets: [(pc: Int, leftWhite: Int)] = [
            (1, 0), (3, 1), (6, 3), (8, 4), (10, 5)
        ]
        for oct in 0..<octaves {
            for (pc, leftWhite) in blackOffsets {
                let midi = startMidi + oct * 12 + pc
                let centerWhiteIdx = oct * whiteKeysPerOctave + leftWhite + 1 // boundary between leftWhite and leftWhite+1
                let centerX = CGFloat(centerWhiteIdx) * whiteW
                let frame = CGRect(
                    x: centerX - blackW / 2,
                    y: 0,
                    width: blackW,
                    height: blackH
                )
                let label = showLabels ? MusicTheory.sharpNames[pc] : ""
                result.append(KeyLayout(midi: midi, isBlack: true, frame: frame, label: label))
            }
        }

        return result
    }
}
