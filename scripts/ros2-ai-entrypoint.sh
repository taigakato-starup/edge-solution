#!/bin/bash
# =============================================================================
# ROS2 AI Node Entrypoint Script
# =============================================================================
set -e

# ROS2環境のセットアップ
source /opt/ros/${ROS_DISTRO}/setup.bash

# ワークスペースがビルドされている場合はセットアップ
if [ -f /opt/ros2_ws/install/setup.bash ]; then
    source /opt/ros2_ws/install/setup.bash
    echo "ROS2 workspace sourced."
fi

# FastDDS設定
if [ -f /opt/ros2_ws/fastdds.xml ]; then
    export FASTRTPS_DEFAULT_PROFILES_FILE=/opt/ros2_ws/fastdds.xml
fi

# アクセラレータ別の初期化
ACCELERATOR=${ACCELERATOR:-cpu}
echo "Initializing AI node with accelerator: $ACCELERATOR"

case $ACCELERATOR in
    npu)
        # RK3588 NPU (RKNN) 初期化
        echo "Configuring RKNN NPU for AI inference..."
        export LD_LIBRARY_PATH=/opt/rknn/lib:${LD_LIBRARY_PATH}
        
        if [ -d "/dev/dma_heap" ]; then
            echo "NPU device found."
        else
            echo "Warning: NPU device not found, falling back to CPU."
            export ACCELERATOR=cpu
        fi
        ;;
    cuda)
        # Jetson CUDA/TensorRT 初期化
        echo "Configuring CUDA/TensorRT for AI inference..."
        export LD_LIBRARY_PATH=/usr/local/cuda/lib64:${LD_LIBRARY_PATH}
        
        if command -v nvidia-smi &> /dev/null; then
            nvidia-smi
        else
            echo "Warning: CUDA not available, falling back to CPU."
            export ACCELERATOR=cpu
        fi
        ;;
    cpu)
        echo "Using CPU inference."
        ;;
    *)
        echo "Unknown accelerator: $ACCELERATOR, using CPU."
        export ACCELERATOR=cpu
        ;;
esac

# 環境変数確認
echo "============================================"
echo "ROS2 AI Node Configuration"
echo "============================================"
echo "ACCELERATOR: $ACCELERATOR"
echo "MODEL_PATH: ${MODEL_PATH:-Not set}"
echo "INPUT_TOPIC: ${INPUT_TOPIC:-/camera/image_raw}"
echo "OUTPUT_TOPIC: ${OUTPUT_TOPIC:-/detection/result}"
echo "ROS_DOMAIN_ID: ${ROS_DOMAIN_ID:-0}"
echo "RMW_IMPLEMENTATION: ${RMW_IMPLEMENTATION:-rmw_fastrtps_cpp}"
echo "============================================"

# コマンド実行
exec "$@"
