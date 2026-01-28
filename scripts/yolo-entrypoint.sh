#!/bin/bash
# =============================================================================
# YOLO Inference Entrypoint Script
# =============================================================================
set -e

# ROS2環境のセットアップ
source /opt/ros/${ROS_DISTRO}/setup.bash

# アクセラレータ別の初期化
ACCELERATOR=${ACCELERATOR:-cpu}
echo "Initializing with accelerator: $ACCELERATOR"

case $ACCELERATOR in
    npu)
        # RK3588 NPU (RKNN) 初期化
        echo "Configuring RKNN NPU..."
        export LD_LIBRARY_PATH=/opt/rknn/lib:${LD_LIBRARY_PATH}
        
        # NPUデバイスの確認
        if [ -d "/dev/dma_heap" ]; then
            echo "NPU device found."
        else
            echo "Warning: NPU device not found, falling back to CPU."
            export ACCELERATOR=cpu
        fi
        ;;
    cuda)
        # Jetson CUDA/TensorRT 初期化
        echo "Configuring CUDA/TensorRT..."
        export LD_LIBRARY_PATH=/usr/local/cuda/lib64:${LD_LIBRARY_PATH}
        
        # CUDA デバイスの確認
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
echo "YOLO Inference Configuration"
echo "============================================"
echo "ACCELERATOR: $ACCELERATOR"
echo "MODEL_PATH: ${MODEL_PATH:-Not set}"
echo "CONFIDENCE_THRESHOLD: ${CONFIDENCE_THRESHOLD:-0.5}"
echo "ROS_DOMAIN_ID: ${ROS_DOMAIN_ID:-0}"
echo "============================================"

# コマンド実行
exec "$@"
