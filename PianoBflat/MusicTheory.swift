import Foundation

enum MusicTheory {
    /// Pitch class names with sharps. Index 0 = C.
    static let sharpNames: [String] = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]

    /// True for the 5 black keys per octave (C♯ D♯ F♯ G♯ A♯).
    static func isBlackKey(midi: Int) -> Bool {
        let pc = ((midi % 12) + 12) % 12
        return [1, 3, 6, 8, 10].contains(pc)
    }

    /// Frequency in Hz for a MIDI note number. A4 (69) = 440 Hz.
    static func frequency(midi: Int) -> Double {
        440.0 * pow(2.0, (Double(midi) - 69.0) / 12.0)
    }

    /// "C4", "F♯3", etc.
    static func name(midi: Int) -> String {
        let pc = ((midi % 12) + 12) % 12
        let octave = (midi / 12) - 1
        return "\(sharpNames[pc])\(octave)"
    }

    /// White-key index within an octave for a given pitch class, or nil if black.
    /// C=0, D=1, E=2, F=3, G=4, A=5, B=6.
    static func whiteKeyIndex(pitchClass pc: Int) -> Int? {
        switch ((pc % 12) + 12) % 12 {
        case 0: return 0
        case 2: return 1
        case 4: return 2
        case 5: return 3
        case 7: return 4
        case 9: return 5
        case 11: return 6
        default: return nil
        }
    }
}
