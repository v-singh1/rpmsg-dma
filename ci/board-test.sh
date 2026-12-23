#!/usr/bin/env bash
# Runs on a dedicated AM62D target with the matching installation.
set -euo pipefail
work=$(mktemp -d)
cd "$work"
trap 'rm -rf "$work"' EXIT
json=/usr/share/tvm_inference/json
timeout 90 rpmsg_2dfft_example | tee fft.log
grep -Fx 'C7x 2DFFT Test PASSED' fft.log
# The FFT application selects its own firmware. Restore the image-specific
# dual-task firmware before running inference.
"${RESTORE_EDGE_AI_FW:?set the absolute path to the board firmware switch helper}"
timeout 180 rpmsg_inference_example "$json/pipeline_speech_enhancement.json" | tee speech.log
grep -Fx PASSED speech.log
python3 - "$GCRN_REFERENCE_WAV" "$GCRN_MAX_RMSE" <<'PY'
import array, math, sys, wave
def samples(path):
    with wave.open(path) as f:
        if f.getsampwidth() != 2 or f.getnchannels() != 1 or f.getframerate() != 16000:
            raise ValueError(f"Expected mono 16 kHz PCM16: {path}")
        return array.array("h", f.readframes(f.getnframes()))
actual, reference = samples("processed_output.wav"), samples(sys.argv[1])
if not reference or len(actual) != len(reference):
    raise ValueError("Output frame count differs from reference")
rmse = math.sqrt(sum((a-b)**2 for a,b in zip(actual, reference))/len(actual))
limit = float(sys.argv[2])
if not math.isfinite(limit) or limit < 0 or rmse > limit:
    raise ValueError(f"PCM16 RMSE {rmse} exceeds limit {limit}")
print(f"GCRN PCM16 RMSE: {rmse:.3f}")
PY
for model in yamnet vggish; do
    timeout 180 rpmsg_inference_example "$json/pipeline_audio_classification_$model.json" | tee "$model.log"
    grep -Fx PASSED "$model.log"
    expected=YAMNET_EXPECTED_LABEL
    if [[ "$model" == vggish ]]; then expected=VGGISH_EXPECTED_LABEL; fi
    sed -nE 's/^\[App\] +1\. +[0-9.]+ +//p' "$model.log" | grep -Fx "${!expected:?missing expected top class}"
done
