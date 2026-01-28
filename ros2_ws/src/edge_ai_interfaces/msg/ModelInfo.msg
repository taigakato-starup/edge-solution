# =============================================================================
# モデル情報メッセージ
# =============================================================================

string model_name
string model_path
string model_type  # yolov8, yolov5, custom
string accelerator  # npu, cuda, cpu

# 入力仕様
int32[] input_shape
string input_dtype

# クラス情報
int32 num_classes
string[] class_names

# パフォーマンス情報
float32 avg_inference_time_ms
float32 max_fps
