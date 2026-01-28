#!/bin/bash
# =============================================================================
# Service Start Script - 3層パイプライン対応
# =============================================================================
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

cd "$PROJECT_DIR"

# 環境変数の読み込み
if [ -f .env ]; then
    export $(cat .env | grep -v '^#' | xargs)
fi

ACCELERATOR=${ACCELERATOR:-npu}
MODE=${1:-dev}

echo "============================================"
echo "Edge Solution - 3層パイプライン起動"
echo "============================================"
echo "Mode: $MODE"
echo "Accelerator: $ACCELERATOR"
echo "============================================"

case $MODE in
    dev)
        # 開発モード: 全レイヤーを起動
        echo "Starting all layers (dev mode)..."
        docker-compose -f docker-compose.yml -f docker-compose.override.yml up -d camera-node ai-node app-node
        ;;
    
    camera)
        # Layer 1: カメラノードのみ起動
        echo "Starting Layer 1: camera-node..."
        docker-compose -f docker-compose.yml -f docker-compose.override.yml up -d camera-node
        ;;
    
    ai)
        # Layer 2: AI推論ノードのみ起動
        echo "Starting Layer 2: ai-node..."
        docker-compose -f docker-compose.yml -f docker-compose.override.yml up -d ai-node
        ;;
    
    app)
        # Layer 3: アプリロジックノードのみ起動
        echo "Starting Layer 3: app-node..."
        docker-compose -f docker-compose.yml -f docker-compose.override.yml up -d app-node
        ;;
    
    greengrass)
        # Greengrassモード
        echo "Starting in Greengrass mode..."
        docker-compose -f docker-compose.yml -f docker-compose.greengrass.yml up -d
        ;;
    
    jetson)
        # Jetsonモード
        echo "Starting in Jetson mode..."
        docker-compose -f docker-compose.yml -f docker-compose.jetson.yml up -d camera-node ai-node app-node
        ;;
    
    full)
        # すべてのサービスを起動（profileなし）
        echo "Starting all services..."
        docker-compose -f docker-compose.yml up -d --profile full
        ;;
    
    *)
        echo "Unknown mode: $MODE"
        echo "Usage: $0 [dev|camera|ai|app|greengrass|jetson|full]"
        exit 1
        ;;
esac

echo ""
echo "Services started. Checking status..."
sleep 2
docker-compose ps

echo ""
echo "Pipeline:"
echo "  camera-node → ai-node → app-node"
echo ""
echo "To view logs: docker-compose logs -f"
echo "To stop: ./scripts/stop.sh"
