import Foundation

/// A transposing instrument. The display key on the on-screen piano is the
/// *written* pitch (what the player reads). Audio is produced at concert
/// pitch by applying `semitoneOffset`.
///
/// Example: B♭ tenor sax reads C, sounds B♭ — offset is −2 semitones.
enum Instrument: String, CaseIterable, Identifiable {
    case concertC = "C"
    case bFlat = "B♭"
    case eFlat = "E♭"
    case fHorn = "F"
    case aClarinet = "A"
    case dClarinet = "D"
    case gAlto = "G"

    var id: String { rawValue }

    /// Written → concert offset, in semitones.
    var semitoneOffset: Int {
        switch self {
        case .concertC: return 0
        case .bFlat: return -2
        case .eFlat: return -9
        case .fHorn: return -7
        case .aClarinet: return -3
        case .dClarinet: return 2
        case .gAlto: return -5
        }
    }

    var displayDescription: String {
        switch self {
        case .concertC: return "C (concert)"
        case .bFlat: return "B♭ (tenor sax / clarinet / trumpet)"
        case .eFlat: return "E♭ (alto sax / bari sax)"
        case .fHorn: return "F (French horn)"
        case .aClarinet: return "A (clarinet in A)"
        case .dClarinet: return "D (clarinet in D)"
        case .gAlto: return "G (alto flute)"
        }
    }
}

/// Maps a written MIDI note (what the user pressed) to the concert MIDI
/// note that should be sounded for the given instrument.
func concertMidi(written: Int, instrument: Instrument) -> Int {
    written + instrument.semitoneOffset
}
