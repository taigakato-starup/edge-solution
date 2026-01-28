# =============================================================================
# 単一検出結果メッセージ
# =============================================================================

# クラス情報
string class_name
int32 class_id
float32 confidence

# バウンディングボックス (normalized 0.0-1.0)
float32 x_center
float32 y_center
float32 width
float32 height

# ピクセル座標
int32 x_min
int32 y_min
int32 x_max
int32 y_max
