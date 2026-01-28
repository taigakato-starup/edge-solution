#!/bin/bash
# =============================================================================
# Docker Image Build Script - 3層パイプライン対応
# =============================================================================
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

cd "$PROJECT_DIR"

# 環境変数の読み込み
if [ -f .env ]; then
    export $(cat .env | grep -v '^#' | xargs)
fi

PLATFORM=${PLATFORM:-arm64}
ACCELERATOR=${ACCELERATOR:-npu}
VERSION=${VERSION:-latest}
REGISTRY=${REGISTRY:-local}

echo "============================================"
echo "Building Edge Solution Docker Images"
echo "============================================"
echo "Platform: $PLATFORM"
echo "Accelerator: $ACCELERATOR"
echo "Version: $VERSION"
echo "============================================"

# ビルドターゲットの選択
BUILD_TARGET=${1:-all}

build_camera() {
    echo "Building Layer 1: camera-node image..."
    docker build \
        -f docker/Dockerfile.ros2-base \
        --build-arg PLATFORM=$PLATFORM \
        --build-arg ROS_DISTRO=${ROS_DISTRO:-humble} \
        -t ${REGISTRY}/edge-solution/camera-node:${VERSION} \
        .
    echo "camera-node image built."
}

build_ai() {
    echo "Building Layer 2: ai-node image..."
    docker build \
        -f docker/Dockerfile.ros2-ai \
        --build-arg PLATFORM=$PLATFORM \
        --build-arg ACCELERATOR=$ACCELERATOR \
        --build-arg ROS_DISTRO=${ROS_DISTRO:-humble} \
        -t ${REGISTRY}/edge-solution/ai-node:${VERSION} \
        .
    echo "ai-node image built."
}

build_app() {
    echo "Building Layer 3: app-node image..."
    docker build \
        -f docker/Dockerfile.ros2-base \
        --build-arg PLATFORM=$PLATFORM \
        --build-arg ROS_DISTRO=${ROS_DISTRO:-humble} \
        -t ${REGISTRY}/edge-solution/app-node:${VERSION} \
        .
    echo "app-node image built."
}

build_greengrass() {
    echo "Building Greengrass image..."
    docker build \
        -f docker/Dockerfile.greengrass \
        --build-arg PLATFORM=$PLATFORM \
        -t ${REGISTRY}/edge-solution/greengrass:${VERSION} \
        .
    echo "Greengrass image built."
}

# レガシー互換性のためのエイリアス
build_ros2_base() {
    build_camera
}

build_ros2_ai() {
    build_ai
}

case $BUILD_TARGET in
    camera|ros2-base)
        build_camera
        ;;
    ai|ros2-ai)
        build_ai
        ;;
    app)
        build_app
        ;;
    greengrass)
        build_greengrass
        ;;
    all)
        build_camera
        build_ai
        build_app
        # Greengrassは本番環境のみ
        # build_greengrass
        ;;
    all-with-gg)
        build_camera
        build_ai
        build_app
        build_greengrass
        ;;
    *)
        echo "Unknown target: $BUILD_TARGET"
        echo "Usage: $0 [camera|ai|app|greengrass|all|all-with-gg]"
        exit 1
        ;;
esac

echo ""
echo "============================================"
echo "Build Complete!"
echo "============================================"
docker images | grep edge-solution
