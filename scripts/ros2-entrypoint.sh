#!/bin/bash
# =============================================================================
# ROS2 Base Entrypoint Script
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

# ROS2ドメインID設定
export ROS_DOMAIN_ID=${ROS_DOMAIN_ID:-0}
echo "ROS_DOMAIN_ID: $ROS_DOMAIN_ID"

# RMW実装設定
export RMW_IMPLEMENTATION=${RMW_IMPLEMENTATION:-rmw_fastrtps_cpp}
echo "RMW_IMPLEMENTATION: $RMW_IMPLEMENTATION"

# デバッグ情報
echo "============================================"
echo "ROS2 Environment"
echo "============================================"
echo "ROS_DISTRO: $ROS_DISTRO"
echo "ROS_DOMAIN_ID: $ROS_DOMAIN_ID"
echo "RMW_IMPLEMENTATION: $RMW_IMPLEMENTATION"
echo "============================================"

# コマンド実行
exec "$@"
