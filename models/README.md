# Models Directory

このディレクトリにAIモデルファイルを配置してください。

## 対応フォーマット

| プラットフォーム | フォーマット | 拡張子 | 例 |
|-----------------|-------------|--------|-----|
| Rock-5A (RK3588) | RKNN | `.rknn` | `yolov8n_rk3588.rknn` |
| Jetson | TensorRT Engine | `.engine` | `yolov8n.engine` |
| Generic (CPU) | ONNX | `.onnx` | `yolov8n.onnx` |

## モデル変換

### ONNX → RKNN (Rock-5A)

```bash
# rknn-toolkit2 を使用
python3 -c "
from rknn.api import RKNN
rknn = RKNN()
rknn.config(target_platform='rk3588')
rknn.load_onnx('yolov8n.onnx')
rknn.build(do_quantization=True, dataset='calibration.txt')
rknn.export_rknn('yolov8n_rk3588.rknn')
"
```

### ONNX → TensorRT (Jetson)

```bash
# trtexec を使用
/usr/src/tensorrt/bin/trtexec \
  --onnx=yolov8n.onnx \
  --saveEngine=yolov8n.engine \
  --fp16
```

## ダウンロード

YOLOv8n ONNX:
```bash
wget https://github.com/ultralytics/assets/releases/download/v0.0.0/yolov8n.onnx
```

## Note

モデルファイル（.onnx, .rknn, .engine, .pt）はGitにコミットされません。
各デバイスで個別にダウンロード・変換してください。
