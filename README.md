# AudioPolishKit

Headless, deterministic audio post-processing for broadcast-quality output on Apple platforms —
the audio-mastering half of the MLXEngine optimization service. Pure Swift + Accelerate/AVFoundation
(**no ML, no GPU, no weights**).

A configurable 6-stage chain (fixed order): DC-offset removal → de-click → crossfade → **EBU R128
loudness normalization** → high-pass → soft limiter (+ trailing-trim). Used for per-segment polish
and whole-track mastering of synthesized/processed audio.

## Usage

```swift
import AudioPolishKit

let polisher = AudioPolisher(config: .broadcast)        // -23 LUFS (EBU R128); .streaming = -16 LUFS
let result = polisher.polish(buffer: samples, sampleRate: 48_000)
// result.buffer  -> mastered [Float] PCM
// result.diagnostics -> before/after LUFS, peak, DC offset, gain applied
```

Presets: `.broadcast` (-23 LUFS), `.streaming` (-16 LUFS), `.transparent`, `.disabled`.

## Pipeline position

Post-synthesis / post-mix mastering — polishes the **output** of TTS / dubbing / mixing stages.
Deterministic and O(N); thread-safe.

## Platforms

macOS 14+, iOS 17+. No external or local package dependencies (Accelerate + AVFoundation only).

## License

MIT — see `LICENSE`.
