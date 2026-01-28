#!/bin/bash
# =============================================================================
# AWS IoT Greengrass v2 Entrypoint Script
# =============================================================================
set -e

GGC_ROOT_PATH=${GGC_ROOT_PATH:-/greengrass/v2}
PROVISION=${PROVISION:-false}

echo "============================================"
echo "AWS IoT Greengrass v2 Startup"
echo "============================================"
echo "GGC_ROOT_PATH: $GGC_ROOT_PATH"
echo "AWS_REGION: $AWS_REGION"
echo "THING_NAME: $THING_NAME"
echo "PROVISION: $PROVISION"
echo "============================================"

# 設定ディレクトリの準備
mkdir -p $GGC_ROOT_PATH/config
mkdir -p $GGC_ROOT_PATH/logs
mkdir -p $GGC_ROOT_PATH/packages

# 初回プロビジョニング
if [ "$PROVISION" = "true" ]; then
    echo "Starting Greengrass provisioning..."
    
    # 設定テンプレートから設定ファイルを生成
    if [ -f /opt/greengrass/config.yaml.template ]; then
        envsubst < /opt/greengrass/config.yaml.template > $GGC_ROOT_PATH/config/config.yaml
    fi
    
    # プロビジョニング実行
    java -Droot=$GGC_ROOT_PATH \
         -Dlog.store=FILE \
         -jar /opt/greengrass/lib/Greengrass.jar \
         --aws-region $AWS_REGION \
         --thing-name $THING_NAME \
         --thing-group-name $THING_GROUP_NAME \
         --tes-role-name $TES_ROLE_NAME \
         --tes-role-alias-name $TES_ROLE_ALIAS_NAME \
         --component-default-user $COMPONENT_DEFAULT_USER \
         --provision true \
         --setup-system-service false
    
    echo "Provisioning completed."
fi

# 設定ファイルの確認
if [ ! -f "$GGC_ROOT_PATH/config/config.yaml" ] && [ ! -f "$GGC_ROOT_PATH/config/effectiveConfig.yaml" ]; then
    echo "Warning: No configuration file found."
    echo "Please provision the device or provide configuration."
    
    # 設定テンプレートをコピー
    if [ -f /opt/greengrass/config.yaml.template ]; then
        echo "Copying configuration template..."
        envsubst < /opt/greengrass/config.yaml.template > $GGC_ROOT_PATH/config/config.yaml
    fi
fi

# ヘルスチェック用のファイル作成
touch $GGC_ROOT_PATH/greengrass-started

echo "Starting Greengrass Nucleus..."
exec "$@"
