#!/bin/bash
# =============================================================================
# Edge Solution Setup Script
# =============================================================================
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
CONFIG_DIR="$PROJECT_DIR/config"

echo "============================================"
echo "Edge Solution Setup"
echo "============================================"

# プラットフォーム検出
detect_platform() {
    local arch=$(uname -m)
    local platform="unknown"
    
    if [ "$arch" = "aarch64" ] || [ "$arch" = "arm64" ]; then
        # ARM64 プラットフォーム
        if [ -f /proc/device-tree/model ]; then
            local model=$(cat /proc/device-tree/model 2>/dev/null || echo "")
            
            if echo "$model" | grep -qi "rock"; then
                platform="rock5a"
                echo "Detected: Rock-5A (RK3588)"
            elif echo "$model" | grep -qi "jetson"; then
                platform="jetson"
                echo "Detected: NVIDIA Jetson"
            else
                # RK3588 NPUデバイスをチェック
                if [ -d "/dev/dma_heap" ]; then
                    platform="rock5a"
                    echo "Detected: RK3588-based device (NPU available)"
                # NVIDIA GPUをチェック
                elif command -v nvidia-smi &> /dev/null; then
                    platform="jetson"
                    echo "Detected: NVIDIA GPU device"
                else
                    platform="arm64"
                    echo "Detected: Generic ARM64 device"
                fi
            fi
        fi
    else
        platform="amd64"
        echo "Detected: x86_64 platform"
    fi
    
    echo "$platform"
}

# 環境設定ファイルのセットアップ
setup_env() {
    local platform=$1
    local env_file="$PROJECT_DIR/.env"
    
    echo "Setting up environment for: $platform"
    
    case $platform in
        rock5a)
            if [ -f "$CONFIG_DIR/env.rock5a" ]; then
                cp "$CONFIG_DIR/env.rock5a" "$env_file"
                echo "Copied Rock-5A environment configuration."
            fi
            ;;
        jetson)
            if [ -f "$CONFIG_DIR/env.jetson" ]; then
                cp "$CONFIG_DIR/env.jetson" "$env_file"
                echo "Copied Jetson environment configuration."
            fi
            ;;
        *)
            if [ -f "$CONFIG_DIR/env.example" ]; then
                cp "$CONFIG_DIR/env.example" "$env_file"
                echo "Copied default environment configuration."
            fi
            ;;
    esac
}

# 必要なディレクトリの作成
setup_directories() {
    echo "Creating necessary directories..."
    
    mkdir -p "$PROJECT_DIR/models"
    mkdir -p "$PROJECT_DIR/ros2_ws/src"
    mkdir -p "$PROJECT_DIR/yolo"
    mkdir -p "$PROJECT_DIR/greengrass/certs"
    
    echo "Directories created."
}

# Dockerの確認
check_docker() {
    echo "Checking Docker installation..."
    
    if ! command -v docker &> /dev/null; then
        echo "Error: Docker is not installed."
        echo "Please install Docker first: https://docs.docker.com/engine/install/"
        exit 1
    fi
    
    if ! command -v docker-compose &> /dev/null && ! docker compose version &> /dev/null; then
        echo "Error: Docker Compose is not installed."
        echo "Please install Docker Compose: https://docs.docker.com/compose/install/"
        exit 1
    fi
    
    echo "Docker is ready."
}

# スクリプトに実行権限を付与
setup_scripts() {
    echo "Setting up script permissions..."
    chmod +x "$SCRIPT_DIR"/*.sh 2>/dev/null || true
    echo "Script permissions set."
}

# メイン処理
main() {
    cd "$PROJECT_DIR"
    
    check_docker
    setup_directories
    setup_scripts
    
    local platform=$(detect_platform)
    setup_env "$platform"
    
    echo ""
    echo "============================================"
    echo "Setup Complete!"
    echo "============================================"
    echo ""
    echo "Next steps:"
    echo "  1. Review and edit .env file if needed"
    echo "  2. Place your YOLO model in ./models/"
    echo "  3. Build containers: ./scripts/build.sh"
    echo "  4. Start services: ./scripts/start.sh"
    echo ""
    echo "For Greengrass deployment:"
    echo "  1. Configure AWS credentials"
    echo "  2. Run: ./scripts/greengrass-setup.sh"
    echo ""
}

main "$@"
