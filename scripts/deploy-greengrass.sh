#!/bin/bash
# =============================================================================
# Greengrass コンポーネント デプロイスクリプト
# =============================================================================
# Dockerイメージをビルドし、Greengrassコンポーネントとしてデプロイします
#
# 使用方法:
#   ./scripts/deploy-greengrass.sh [full|camera|ai|app]
# =============================================================================

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
GGC_ROOT="/greengrass/v2"
RECIPE_DIR="$PROJECT_DIR/greengrass/recipes"
ARTIFACT_DIR="$PROJECT_DIR/greengrass/components"

# カラー出力
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }

# Greengrass インストール確認
check_greengrass() {
    if [[ ! -d "$GGC_ROOT" ]]; then
        echo "Error: Greengrass is not installed at $GGC_ROOT"
        echo "Run: sudo ./scripts/setup-greengrass.sh"
        exit 1
    fi
    
    if ! systemctl is-active --quiet greengrass.service; then
        echo "Warning: Greengrass service is not running"
        echo "Run: sudo systemctl start greengrass"
    fi
}

# Dockerイメージビルド
build_images() {
    log_info "Dockerイメージをビルド中..."
    cd "$PROJECT_DIR"
    ./scripts/build.sh all
}

# コンポーネントデプロイ
deploy_component() {
    local component=$1
    local version=$2
    
    log_info "デプロイ中: $component=$version"
    
    sudo "$GGC_ROOT/bin/greengrass-cli" deployment create \
        --recipeDir "$RECIPE_DIR" \
        --artifactDir "$ARTIFACT_DIR" \
        --merge "$component=$version"
}

# デプロイターゲット
DEPLOY_TARGET="${1:-full}"

log_info "============================================"
log_info "Greengrass コンポーネント デプロイ"
log_info "============================================"
log_info "Target: $DEPLOY_TARGET"
log_info "============================================"

check_greengrass

case $DEPLOY_TARGET in
    full|pipeline)
        build_images
        log_info "フルパイプラインをデプロイ中..."
        deploy_component "com.example.EdgePipeline" "1.0.0"
        ;;
    camera)
        build_images
        deploy_component "com.example.CameraNode" "1.0.0"
        ;;
    ai)
        build_images
        deploy_component "com.example.AiNode" "1.0.0"
        ;;
    app)
        build_images
        deploy_component "com.example.AppNode" "1.0.0"
        ;;
    status)
        log_info "デプロイ状態を確認中..."
        sudo "$GGC_ROOT/bin/greengrass-cli" component list
        ;;
    *)
        echo "Usage: $0 [full|camera|ai|app|status]"
        exit 1
        ;;
esac

log_info "============================================"
log_info "デプロイ完了"
log_info "============================================"
log_info ""
log_info "確認コマンド:"
log_info "  sudo $GGC_ROOT/bin/greengrass-cli component list"
log_info "  docker ps"
log_info ""
log_info "ログ確認:"
log_info "  sudo tail -f $GGC_ROOT/logs/greengrass.log"
