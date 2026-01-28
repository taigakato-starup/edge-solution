#!/bin/bash
# =============================================================================
# Rock-5A (RK3588) MIPI Camera ISP Pipeline Setup
# =============================================================================
# ISPパイプラインを設定するスクリプト
# 使用方法: ./setup-rk3588-mipi.sh [sensor] [width] [height]
#
# 例:
#   ./setup-rk3588-mipi.sh imx219 1920 1080
#   ./setup-rk3588-mipi.sh ov5647 1280 720
# =============================================================================

set -e

SENSOR=${1:-imx219}
WIDTH=${2:-1920}
HEIGHT=${3:-1080}
MEDIA_DEV=${MEDIA_DEV:-/dev/media0}

echo "=== RK3588 MIPI Camera ISP Setup ==="
echo "Sensor: $SENSOR"
echo "Resolution: ${WIDTH}x${HEIGHT}"
echo "Media device: $MEDIA_DEV"
echo ""

# センサー別のフォーマット設定
case $SENSOR in
    imx219)
        SENSOR_FMT="SRGGB10_1X10"
        ;;
    ov5647)
        SENSOR_FMT="SBGGR10_1X10"
        ;;
    imx477)
        SENSOR_FMT="SRGGB12_1X12"
        ;;
    ov9281)
        SENSOR_FMT="Y10_1X10"
        ;;
    *)
        echo "Unknown sensor: $SENSOR, using default format"
        SENSOR_FMT="SRGGB10_1X10"
        ;;
esac

echo "Sensor format: $SENSOR_FMT"
echo ""

# メディアパイプラインの確認
echo "=== Checking media pipeline ==="
if ! command -v media-ctl &> /dev/null; then
    echo "ERROR: media-ctl not found. Install v4l-utils:"
    echo "  sudo apt install v4l-utils"
    exit 1
fi

# 利用可能なエンティティを表示
echo "Available entities:"
media-ctl -d $MEDIA_DEV -p 2>/dev/null | grep "entity" | head -20 || echo "Could not list entities"
echo ""

# センサーエンティティ名を検索
SENSOR_ENTITY=$(media-ctl -d $MEDIA_DEV -p 2>/dev/null | grep -i "$SENSOR" | grep "entity" | head -1 | sed 's/.*entity [0-9]*: //' | cut -d' ' -f1)

if [ -z "$SENSOR_ENTITY" ]; then
    echo "WARNING: Sensor entity not found for $SENSOR"
    echo "Available entities:"
    media-ctl -d $MEDIA_DEV -p 2>/dev/null | grep "subdev" || true
    echo ""
    echo "Trying manual configuration..."
    SENSOR_ENTITY="m00_b_${SENSOR} 4-0010"
fi

echo "Using sensor entity: $SENSOR_ENTITY"

# ISPパイプラインの設定
echo ""
echo "=== Configuring ISP pipeline ==="

# 1. センサー出力フォーマット設定
echo "Setting sensor format..."
media-ctl -d $MEDIA_DEV --set-v4l2 "\"${SENSOR_ENTITY}\":0[fmt:${SENSOR_FMT}/${WIDTH}x${HEIGHT}]" 2>/dev/null || {
    echo "WARNING: Failed to set sensor format (may need different entity name)"
}

# 2. CSI2受信設定
echo "Setting CSI2 receiver..."
CSI_ENTITY=$(media-ctl -d $MEDIA_DEV -p 2>/dev/null | grep -i "csi2" | grep "entity" | head -1 | sed 's/.*entity [0-9]*: //' | cut -d' ' -f1)
if [ -n "$CSI_ENTITY" ]; then
    media-ctl -d $MEDIA_DEV --set-v4l2 "\"${CSI_ENTITY}\":0[fmt:${SENSOR_FMT}/${WIDTH}x${HEIGHT}]" 2>/dev/null || true
    media-ctl -d $MEDIA_DEV --set-v4l2 "\"${CSI_ENTITY}\":1[fmt:${SENSOR_FMT}/${WIDTH}x${HEIGHT}]" 2>/dev/null || true
fi

# 3. ISP入力設定
echo "Setting ISP input..."
ISP_ENTITY=$(media-ctl -d $MEDIA_DEV -p 2>/dev/null | grep -i "rkisp" | grep "entity" | head -1 | sed 's/.*entity [0-9]*: //' | cut -d' ' -f1)
if [ -n "$ISP_ENTITY" ]; then
    media-ctl -d $MEDIA_DEV --set-v4l2 "\"${ISP_ENTITY}\":0[fmt:${SENSOR_FMT}/${WIDTH}x${HEIGHT}]" 2>/dev/null || true
fi

echo ""
echo "=== Setup complete ==="
echo ""
echo "Output devices:"
echo "  Main path:   /dev/video0"
echo "  Self path:   /dev/video11"
echo "  Scale path:  /dev/video12"
echo ""
echo "Test capture:"
echo "  v4l2-ctl -d /dev/video11 --set-fmt-video=width=${WIDTH},height=${HEIGHT},pixelformat=NV12 --stream-mmap --stream-count=10"
echo ""
echo "GStreamer test:"
echo "  gst-launch-1.0 v4l2src device=/dev/video11 ! 'video/x-raw,width=${WIDTH},height=${HEIGHT},format=NV12' ! videoconvert ! autovideosink"
