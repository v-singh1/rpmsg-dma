"""Validate the shipped pipeline contracts without requiring a DSP."""
import json
from pathlib import Path

root = Path("example/edge-ai")
sequences = {
    "audio_classification": ["stft_analysis", "tvm_inference"],
    "tvm_only": ["tvm_inference"],
    "speech_enhancement": ["stft_analysis", "deinterleave", "tvm_inference", "interleave", "stft_synthesis"],
    "stft_istft": ["stft_analysis", "deinterleave", "interleave", "stft_synthesis"],
}
configs = sorted((root / "json_files").glob("pipeline_*.json"))
if not configs:
    raise ValueError("No pipeline JSON files found")
for path in configs:
    cfg = json.loads(path.read_text())
    stages = cfg["stages"]
    if [s["stage_id"] for s in stages] != sequences[cfg["pipeline_type"]]:
        raise ValueError(f"{path}: unexpected stage order")
    for stage in stages:
        tvm = stage["stage_id"] == "tvm_inference"
        if stage["service"] != ("tvm" if tvm else "dsp"):
            raise ValueError(f"{path}: wrong service for {stage['stage_id']}")
        if tvm and min(map(int, stage["parameters"]["input_shape"].split(","))) < 1:
            raise ValueError(f"{path}: invalid tensor dimension")
    if cfg["pipeline_type"] == "audio_classification":
        labels = (root / "labels" / Path(cfg["labels_path"]).name).read_text().splitlines()
        if len(labels) != cfg["num_classes"] or not all(labels):
            raise ValueError(f"{path}: class count or empty label")
    print(f"PASS {path.name}")
