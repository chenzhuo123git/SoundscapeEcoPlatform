import argparse
import json
from pathlib import Path

import numpy as np
import onnx
import onnxruntime as ort
import torch
from transformers import ConvNextConfig, ConvNextForImageClassification


class WeBird(torch.nn.Module):
    def __init__(self, config_path: Path):
        super().__init__()
        cfg = ConvNextConfig.from_json_file(str(config_path))
        cfg.num_labels = 481
        cfg.num_channels = 1
        cfg.id2label = {i: str(i) for i in range(481)}
        cfg.label2id = {str(i): i for i in range(481)}
        self.model = ConvNextForImageClassification(cfg)

    def forward(self, features):
        pixels = features.transpose(1, 2).unsqueeze(1)
        return self.model(pixel_values=pixels).logits


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    model = WeBird(args.source / "convnext_config.json")
    state = torch.load(args.source / "model_best.pt", map_location="cpu", weights_only=True)
    missing, unexpected = model.load_state_dict(state, strict=False)
    if missing or unexpected:
        raise RuntimeError(f"checkpoint mismatch: missing={missing[:5]}, unexpected={unexpected[:5]}")
    model.eval()
    sample = torch.zeros(1, 626, 256, dtype=torch.float32)
    with torch.inference_mode():
        reference = model(sample).numpy()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    torch.onnx.export(
        model,
        (sample,),
        str(args.output),
        input_names=["features"],
        output_names=["logits"],
        opset_version=18,
        do_constant_folding=True,
        dynamo=False,
        external_data=False,
    )
    graph = onnx.load(str(args.output))
    onnx.checker.check_model(graph)
    session = ort.InferenceSession(str(args.output), providers=["CPUExecutionProvider"])
    actual = session.run(["logits"], {"features": sample.numpy()})[0]
    report = {
        "input_shape": list(sample.shape),
        "output_shape": list(actual.shape),
        "max_abs_logit_error_torch_vs_onnx": float(np.max(np.abs(reference - actual))),
        "mean_abs_logit_error_torch_vs_onnx": float(np.mean(np.abs(reference - actual))),
        "onnx_bytes": args.output.stat().st_size,
    }
    report_path = args.output.with_suffix(".validation.json")
    report_path.write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
