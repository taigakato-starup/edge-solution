# =============================================================================
# AI推論結果メッセージ
# =============================================================================

std_msgs/Header header

# 推論統計
float32 inference_time_ms
int32 frame_id

# 検出結果
Detection[] detections

# 追加メタデータ
string model_name
string accelerator
