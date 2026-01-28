#!/bin/bash
# =============================================================================
# AWS IoT Greengrass v2 ネイティブインストールスクリプト
# =============================================================================
# このスクリプトはホストOSにGreengrassをネイティブインストールします。
# Greengrassは Docker コンポーネントを管理する側として動作します。
#
# 前提条件:
#   - AWS CLI がインストール済み
#   - AWS 認証情報が設定済み (~/.aws/credentials)
#   - Java 11+ がインストール済み
#   - Docker がインストール済み
#
# 使用方法:
#   sudo ./scripts/setup-greengrass.sh --thing-name <THING_NAME> --thing-group <GROUP_NAME>
# =============================================================================

set -e

# デフォルト値
AWS_REGION="${AWS_REGION:-ap-northeast-1}"
THING_NAME="${THING_NAME:-edge-device-$(hostname)}"
THING_GROUP="${THING_GROUP:-edge-devices}"
GGC_ROOT="/greengrass/v2"
GGC_USER="ggc_user"
GGC_GROUP="ggc_group"

# カラー出力
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

# 引数解析
while [[ $# -gt 0 ]]; do
    case $1 in
        --thing-name)
            THING_NAME="$2"
            shift 2
            ;;
        --thing-group)
            THING_GROUP="$2"
            shift 2
            ;;
        --region)
            AWS_REGION="$2"
            shift 2
            ;;
        --help)
            echo "Usage: $0 [OPTIONS]"
            echo ""
            echo "Options:"
            echo "  --thing-name NAME    AWS IoT Thing名 (default: edge-device-\$(hostname))"
            echo "  --thing-group GROUP  Thing Group名 (default: edge-devices)"
            echo "  --region REGION      AWSリージョン (default: ap-northeast-1)"
            echo "  --help               このヘルプを表示"
            exit 0
            ;;
        *)
            log_error "Unknown option: $1"
            exit 1
            ;;
    esac
done

# Root権限チェック
if [[ $EUID -ne 0 ]]; then
    log_error "このスクリプトはroot権限で実行してください: sudo $0"
    exit 1
fi

log_info "============================================"
log_info "AWS IoT Greengrass v2 セットアップ"
log_info "============================================"
log_info "Thing Name: $THING_NAME"
log_info "Thing Group: $THING_GROUP"
log_info "Region: $AWS_REGION"
log_info "============================================"

# =============================================================================
# 1. 前提条件チェック
# =============================================================================
log_info "前提条件をチェック中..."

# Java チェック
if ! command -v java &> /dev/null; then
    log_info "Java をインストール中..."
    apt-get update
    apt-get install -y default-jdk
fi
JAVA_VERSION=$(java -version 2>&1 | head -n 1)
log_info "Java: $JAVA_VERSION"

# AWS CLI チェック
if ! command -v aws &> /dev/null; then
    log_error "AWS CLI がインストールされていません"
    log_info "インストール: curl 'https://awscli.amazonaws.com/awscli-exe-linux-aarch64.zip' -o 'awscliv2.zip' && unzip awscliv2.zip && sudo ./aws/install"
    exit 1
fi
log_info "AWS CLI: $(aws --version)"

# Docker チェック
if ! command -v docker &> /dev/null; then
    log_error "Docker がインストールされていません"
    exit 1
fi
log_info "Docker: $(docker --version)"

# =============================================================================
# 2. Greengrass ユーザー/グループ作成
# =============================================================================
log_info "Greengrass ユーザー/グループを作成中..."

if ! getent group $GGC_GROUP > /dev/null 2>&1; then
    groupadd --system $GGC_GROUP
    log_info "グループ '$GGC_GROUP' を作成しました"
fi

if ! id $GGC_USER > /dev/null 2>&1; then
    useradd --system --gid $GGC_GROUP --create-home --home-dir /home/$GGC_USER $GGC_USER
    log_info "ユーザー '$GGC_USER' を作成しました"
fi

# Docker グループに追加
usermod -aG docker $GGC_USER 2>/dev/null || true

# =============================================================================
# 3. Greengrass Nucleus ダウンロード
# =============================================================================
log_info "Greengrass Nucleus をダウンロード中..."

INSTALLER_DIR="/tmp/greengrass-installer"
mkdir -p $INSTALLER_DIR
cd $INSTALLER_DIR

if [[ ! -f "GreengrassInstaller.zip" ]]; then
    curl -s "https://d2s8p88vber2z3.cloudfront.net/releases/greengrass-nucleus-latest.zip" -o "GreengrassInstaller.zip"
fi
unzip -o GreengrassInstaller.zip

# =============================================================================
# 4. Greengrass インストール
# =============================================================================
log_info "Greengrass をインストール中..."

# インストールディレクトリ作成
mkdir -p $GGC_ROOT

# 自動プロビジョニングでインストール
java -Droot="$GGC_ROOT" -Dlog.store=FILE \
    -jar ./lib/Greengrass.jar \
    --aws-region $AWS_REGION \
    --thing-name $THING_NAME \
    --thing-group-name $THING_GROUP \
    --thing-policy-name GreengrassV2IoTThingPolicy \
    --tes-role-name GreengrassV2TokenExchangeRole \
    --tes-role-alias-name GreengrassV2TokenExchangeRoleAlias \
    --component-default-user $GGC_USER:$GGC_GROUP \
    --provision true \
    --setup-system-service true \
    --deploy-dev-tools true

# =============================================================================
# 5. systemd サービス確認
# =============================================================================
log_info "Greengrass サービスを確認中..."

systemctl daemon-reload
systemctl enable greengrass.service
systemctl start greengrass.service

sleep 5

if systemctl is-active --quiet greengrass.service; then
    log_info "✅ Greengrass サービスが正常に起動しました"
else
    log_error "❌ Greengrass サービスの起動に失敗しました"
    journalctl -u greengrass.service --no-pager -n 50
    exit 1
fi

# =============================================================================
# 6. 完了メッセージ
# =============================================================================
log_info "============================================"
log_info "✅ Greengrass v2 セットアップ完了！"
log_info "============================================"
log_info ""
log_info "Thing Name: $THING_NAME"
log_info "Install Path: $GGC_ROOT"
log_info ""
log_info "確認コマンド:"
log_info "  sudo systemctl status greengrass"
log_info "  sudo $GGC_ROOT/bin/greengrass-cli component list"
log_info ""
log_info "ログ確認:"
log_info "  sudo tail -f $GGC_ROOT/logs/greengrass.log"
log_info ""
log_info "次のステップ:"
log_info "  1. AWS Console で Thing を確認"
log_info "  2. Dockerコンポーネントをデプロイ"
log_info "     sudo $GGC_ROOT/bin/greengrass-cli deployment create \\"
log_info "       --recipeDir greengrass/recipes \\"
log_info "       --artifactDir greengrass/components \\"
log_info "       --merge 'com.example.EdgePipeline=1.0.0'"
log_info "============================================"
