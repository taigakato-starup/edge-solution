# =============================================================================
# Edge Solution Makefile
# =============================================================================
# 3層パイプラインアーキテクチャ:
#   Layer 1: camera-node (入力)
#   Layer 2: ai-node (推論)
#   Layer 3: app-node (ロジック)
# =============================================================================

.PHONY: help setup build start stop logs shell clean greengrass

# デフォルトターゲット
help:
	@echo "Edge Solution - 3層パイプラインアーキテクチャ"
	@echo "============================================"
	@echo ""
	@echo "Setup:"
	@echo "  make setup         - 初期セットアップ（プラットフォーム自動検出）"
	@echo "  make setup-rock5a  - Rock-5A用セットアップ"
	@echo "  make setup-jetson  - Jetson用セットアップ"
	@echo ""
	@echo "Build:"
	@echo "  make build         - 全イメージをビルド"
	@echo "  make build-camera  - camera-node イメージをビルド"
	@echo "  make build-ai      - ai-node イメージをビルド"
	@echo "  make build-app     - app-node イメージをビルド"
	@echo ""
	@echo "Run (3層パイプライン):"
	@echo "  make start         - 全レイヤー起動（開発モード）"
	@echo "  make start-prod    - 本番モードで起動"
	@echo "  make start-camera  - Layer 1 のみ起動"
	@echo "  make start-ai      - Layer 2 のみ起動"
	@echo "  make start-app     - Layer 3 のみ起動"
	@echo "  make start-jetson  - Jetsonモードで起動"
	@echo "  make stop          - 全サービス停止"
	@echo ""
	@echo "Greengrass (本番):"
	@echo "  make gg-setup      - Greengrassをネイティブインストール"
	@echo "  make gg-deploy     - Greengrassコンポーネントをデプロイ"
	@echo "  make gg-status     - Greengrass状態確認"
	@echo "  make gg-logs       - Greengrassログ表示"
	@echo ""
	@echo "Development:"
	@echo "  make logs          - 全ログ表示"
	@echo "  make logs-camera   - camera-node ログ"
	@echo "  make logs-ai       - ai-node ログ"
	@echo "  make logs-app      - app-node ログ"
	@echo "  make shell-camera  - camera-node シェル"
	@echo "  make shell-ai      - ai-node シェル"
	@echo "  make shell-app     - app-node シェル"
	@echo "  make ps            - コンテナ状態表示"
	@echo ""
	@echo "Maintenance:"
	@echo "  make clean         - コンテナ停止・削除"
	@echo "  make clean-all     - ボリューム・イメージも削除"

# =============================================================================
# Setup
# =============================================================================
setup:
	@chmod +x scripts/*.sh
	@./scripts/setup.sh

setup-rock5a:
	@cp config/env.rock5a .env
	@echo "Rock-5A environment configured."

setup-jetson:
	@cp config/env.jetson .env
	@echo "Jetson environment configured."

# =============================================================================
# Build
# =============================================================================
build:
	@./scripts/build.sh all

build-camera:
	@./scripts/build.sh camera

build-ai:
	@./scripts/build.sh ai

build-app:
	@./scripts/build.sh app

# =============================================================================
# Run (3層パイプライン)
# =============================================================================
start:
	@./scripts/start.sh dev

start-prod:
	@docker compose -f docker-compose.yml --profile full up -d

start-camera:
	@./scripts/start.sh camera

start-ai:
	@./scripts/start.sh ai

start-app:
	@./scripts/start.sh app

start-jetson:
	@./scripts/start.sh jetson

stop:
	@./scripts/stop.sh

# =============================================================================
# Greengrass (ネイティブインストール)
# =============================================================================
gg-setup:
	@echo "Greengrassをネイティブインストールします（sudo権限が必要）"
	@echo "Usage: sudo ./scripts/setup-greengrass.sh --thing-name <NAME>"
	@echo ""
	@echo "例:"
	@echo "  sudo ./scripts/setup-greengrass.sh --thing-name edge-device-001"

gg-deploy:
	@./scripts/deploy-greengrass.sh full

gg-deploy-camera:
	@./scripts/deploy-greengrass.sh camera

gg-deploy-ai:
	@./scripts/deploy-greengrass.sh ai

gg-deploy-app:
	@./scripts/deploy-greengrass.sh app

gg-status:
	@echo "=== Greengrass Service Status ==="
	@sudo systemctl status greengrass --no-pager || true
	@echo ""
	@echo "=== Greengrass Components ==="
	@sudo /greengrass/v2/bin/greengrass-cli component list 2>/dev/null || echo "Greengrass not installed"
	@echo ""
	@echo "=== Docker Containers ==="
	@docker ps --filter name=camera-node --filter name=ai-node --filter name=app-node

gg-logs:
	@sudo tail -f /greengrass/v2/logs/greengrass.log

# =============================================================================
# Development
# =============================================================================
logs:
	@docker compose logs -f

logs-camera:
	@docker compose logs -f camera-node

logs-ai:
	@docker compose logs -f ai-node

logs-app:
	@docker compose logs -f app-node

shell-camera:
	@docker compose exec camera-node bash

shell-ai:
	@docker compose exec ai-node bash

shell-app:
	@docker compose exec app-node bash

ps:
	@docker compose ps

# =============================================================================
# ROS2 Development
# =============================================================================
ros2-build:
	@docker compose exec ai-node bash -c "source /opt/ros/humble/setup.bash && cd /opt/ros2_ws && colcon build"

ros2-test:
	@docker compose exec camera-node bash -c "source /opt/ros/humble/setup.bash && ros2 topic list"

# =============================================================================
# Maintenance
# =============================================================================
clean:
	@./scripts/stop.sh
	@docker compose down --remove-orphans

clean-all:
	@./scripts/stop.sh --volumes
	@docker compose down --remove-orphans --volumes --rmi local
	@echo "Cleaned all containers, volumes, and local images."
