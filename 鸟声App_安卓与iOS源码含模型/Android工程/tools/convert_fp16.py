import argparse
import json
from pathlib import Path

import numpy as np
import onnx
import onnxruntime as ort
from onnxconverter_common import float16


def main():
    p = argparse.ArgumentParser()
    p.add_argument("input", type=Path)
    p.add_argument("output", type=Path)
    args = p.parse_args()
    original = onnx.load(str(args.input))
    converted = float16.convert_float_to_float16(original, keep_io_types=True, disable_shape_infer=True)
    onnx.save_model(converted, str(args.output), save_as_external_data=False)
    onnx.checker.check_model(onnx.load(str(args.output)))
    x = np.zeros((1, 626, 256), dtype=np.float32)
    fp32 = ort.InferenceSession(str(args.input), providers=["CPUExecutionProvider"]).run(None, {"features": x})[0]
    fp16 = ort.InferenceSession(str(args.output), providers=["CPUExecutionProvider"]).run(None, {"features": x})[0]
    report = {
        "fp32_bytes": args.input.stat().st_size,
        "fp16_bytes": args.output.stat().st_size,
        "max_abs_logit_error_fp32_vs_fp16": float(np.max(np.abs(fp32-fp16))),
        "mean_abs_logit_error_fp32_vs_fp16": float(np.mean(np.abs(fp32-fp16))),
    }
    args.output.with_suffix(".validation.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
