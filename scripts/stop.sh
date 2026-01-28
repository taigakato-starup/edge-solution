#!/bin/bash
# =============================================================================
# Service Stop Script
# =============================================================================
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

cd "$PROJECT_DIR"

echo "============================================"
echo "Stopping Edge Solution Services"
echo "============================================"

# すべてのCompose設定を使用して停止
docker-compose \
    -f docker-compose.yml \
    -f docker-compose.override.yml \
    -f docker-compose.jetson.yml \
    -f docker-compose.greengrass.yml \
    down --remove-orphans 2>/dev/null || docker-compose down --remove-orphans

echo "Services stopped."

# オプション: ボリュームの削除
if [ "$1" = "--volumes" ] || [ "$1" = "-v" ]; then
    echo "Removing volumes..."
    docker volume rm edge-solution_ros2_logs edge-solution_greengrass_root 2>/dev/null || true
    echo "Volumes removed."
fi

echo "Done."
