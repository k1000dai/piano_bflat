import SwiftUI

/// Owns synth + UI state. SwiftUI re-renders the keyboard wrapper when any
/// of the published properties change.
@MainActor
final class AppState: ObservableObject {
    @Published var instrument: Instrument = .bFlat {
        didSet { synth.allNotesOff() }
    }
    @Published var octave: Int = 4 // The octave of the leftmost C on screen.
    @Published var visibleOctaves: Int = 2
    @Published var showLabels: Bool = true

    let synth = PianoSynth()

    init() { synth.start() }

    var startMidi: Int { 12 * (octave + 1) } // MIDI for Cn

    func writtenNoteOn(_ written: Int) {
        synth.noteOn(midi: concertMidi(written: written, instrument: instrument))
    }
    func writtenNoteOff(_ written: Int) {
        synth.noteOff(midi: concertMidi(written: written, instrument: instrument))
    }
}

struct ContentView: View {
    @StateObject private var state = AppState()

    var body: some View {
        VStack(spacing: 0) {
            topBar
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color(.systemBackground))

            Divider()

            PianoKeyboardView(
                startMidi: state.startMidi,
                octaves: state.visibleOctaves,
                showLabels: state.showLabels,
                onNoteOn: { state.writtenNoteOn($0) },
                onNoteOff: { state.writtenNoteOff($0) }
            )
            .background(Color(.systemGray6))
        }
        .ignoresSafeArea(.container, edges: .bottom)
    }

    private var topBar: some View {
        HStack(spacing: 16) {
            Picker("Key", selection: $state.instrument) {
                ForEach(Instrument.allCases) { inst in
                    Text(inst.rawValue).tag(inst)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 360)

            Spacer()

            HStack(spacing: 4) {
                Text("Oct").font(.caption).foregroundStyle(.secondary)
                Button {
                    state.octave = max(0, state.octave - 1)
                } label: {
                    Image(systemName: "minus.circle.fill")
                }
                Text("\(state.octave)")
                    .font(.system(.body, design: .monospaced))
                    .frame(minWidth: 18)
                Button {
                    state.octave = min(8, state.octave + 1)
                } label: {
                    Image(systemName: "plus.circle.fill")
                }
            }
            .font(.title3)

            Toggle("Labels", isOn: $state.showLabels)
                .toggleStyle(.button)
                .font(.caption)
        }
    }
}

#Preview {
    ContentView()
}
