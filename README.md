# Edge Solution

エッジデバイス向けAI推論ソリューション。ROS2 + YOLO + AWS Greengrassを統合した3層パイプラインアーキテクチャ。

## 特徴

- 🏗️ **3層パイプライン**: カメラ → AI推論 → ビジネスロジック
- 🚀 **Zero Copy通信**: 共有メモリによる高速画像転送
- 🔄 **Greengrass統合**: 障害自動復旧、OTA更新、クラウド連携
- 🎯 **マルチプラットフォーム**: Rock-5A / Jetson / x86対応
- 📷 **マルチカメラ**: USB / MIPI (CSI) 対応

## 対応プラットフォーム

| プラットフォーム | アクセラレータ | カメラ | 状態 |
|-----------------|---------------|--------|------|
| Rock-5A (RK3588) | NPU (RKNN) | USB, MIPI | ✅ |
| NVIDIA Jetson | CUDA/TensorRT | USB, CSI | ✅ |
| x86_64 | CPU/CUDA | USB | ✅ |

## アーキテクチャ

```
┌─────────────────────────────────────────────────────────────────────────┐
│                   3層パイプラインアーキテクチャ                          │
├─────────────────────────────────────────────────────────────────────────┤
│                                                                         │
│  [Camera] ──▶ ┌─────────────────┐                                      │
│               │   camera-node   │  Layer 1: 入力層                     │
│               │  (カメラドライバ) │  USB / MIPI (CSI)                   │
│               └────────┬────────┘                                      │
│                        │                                                │
│                        │ /camera/image_raw (Zero Copy: 27MB/s)         │
│                        ▼                                                │
│               ┌─────────────────┐                                      │
│               │     ai-node     │  Layer 2: 推論層                     │
│               │   (YOLO/NPU)    │  NPU / CUDA / CPU                    │
│               └────────┬────────┘                                      │
│                        │                                                │
│                        │ /detection/result (軽量: ~1KB)                │
│                        ▼                                                │
│               ┌─────────────────┐                                      │
│               │    app-node     │  Layer 3: ロジック層                 │
│               │  (ビジネス処理)  │  完全移植可能                        │
│               └────────┬────────┘                                      │
│                        │                                                │
│                        ▼                                                │
│               ┌─────────────────┐                                      │
│               │  AWS IoT Core   │  Greengrass V2                       │
│               └─────────────────┘                                      │
│                                                                         │
└─────────────────────────────────────────────────────────────────────────┘
```

## クイックスタート

### 1. セットアップ

```bash
# リポジトリをクローン
git clone https://github.com/YOUR_USERNAME/edge-solution.git
cd edge-solution

# セットアップ（Docker, 依存関係）
make setup
```

### 2. 環境設定

```bash
# USBカメラ（デフォルト）
cp config/env.usb.example .env

# MIPIカメラ (Rock-5A)
cp config/env.mipi-rock5a.example .env

# MIPIカメラ (Jetson)
cp config/env.mipi-jetson.example .env
```

### 3. ビルド & 起動

```bash
# Docker イメージをビルド
make build

# 開発モード（インタラクティブ）
make start
docker compose exec camera-node bash

# 本番モード（自動起動）
make start-full
```

### 4. 動作確認

```bash
# 別ターミナルで
docker compose exec camera-node bash
source /opt/ros/humble/setup.bash
ros2 topic list
ros2 topic hz /camera/image_raw
```

## ディレクトリ構造

```
edge-solution/
├── docker-compose.yml          # メイン構成
├── docker-compose.override.yml # 開発用オーバーライド
├── docker-compose.jetson.yml   # Jetson専用
├── Makefile                    # 便利コマンド
│
├── docker/                     # Dockerfiles
│   ├── Dockerfile.ros2-base    # ROS2ベース
│   └── Dockerfile.ros2-ai      # AI推論ノード
│
├── config/                     # 設定ファイル
│   ├── env.usb.example         # USBカメラ設定例
│   ├── env.mipi-rock5a.example # Rock-5A MIPI設定例
│   ├── env.mipi-jetson.example # Jetson CSI設定例
│   ├── fastdds.xml             # FastDDS (Zero Copy)
│   └── isp/                    # ISP設定 (MIPI)
│
├── scripts/                    # スクリプト
│   ├── setup.sh                # 初期セットアップ
│   ├── build.sh                # ビルド
│   ├── start.sh                # 起動
│   ├── setup-greengrass.sh     # Greengrass設定
│   └── deploy-greengrass.sh    # Greengrassデプロイ
│
├── ros2_ws/                    # ROS2ワークスペース
│   └── src/
│       ├── edge_ai_interfaces/ # カスタムメッセージ
│       └── edge_ai_nodes/      # AIノード実装
│
├── models/                     # AIモデル（要配置）
│   └── README.md
│
├── greengrass/                 # Greengrass
│   └── recipes/                # コンポーネントレシピ
│
└── docs/                       # ドキュメント
    ├── ARCHITECTURE.md         # アーキテクチャ詳細
    └── SETUP_GUIDE.md          # セットアップガイド
```

## 環境別起動

| 環境 | コマンド | 用途 |
|------|---------|------|
| 開発 | `make start` | デバッグ、開発 |
| 本番 | `make start-full` | Docker Compose本番 |
| Jetson | `make start-jetson` | Jetson専用 |
| Greengrass | `make gg-deploy` | AWS Greengrass本番 |

## Greengrass デプロイ

### 1. Greengrass Core インストール

```bash
# AWSクレデンシャル設定
aws configure

# Greengrass Coreをインストール
sudo ./scripts/setup-greengrass.sh --thing-name my-edge-device --region ap-northeast-1
```

### 2. コンポーネントデプロイ

```bash
# パイプライン全体をデプロイ
./scripts/deploy-greengrass.sh full

# ステータス確認
make gg-status

# ログ確認
make gg-logs
```

### 障害復旧

Greengrassは以下を自動管理：
- ✅ コンテナクラッシュ時の再起動
- ✅ マシン再起動後の自動起動
- ✅ ヘルスチェック監視

## カメラ設定

### USBカメラ

```bash
# .env
CAMERA_TYPE=usb
CAMERA_DEVICE=/dev/video0
```

### MIPIカメラ (Rock-5A)

```bash
# .env
CAMERA_TYPE=mipi_rock
MIPI_SENSOR=imx219
MIPI_ISP_OUTPUT=/dev/video11

# ISPパイプライン設定（初回のみ）
./config/isp/setup-rk3588-mipi.sh imx219 1920 1080
```

### MIPIカメラ (Jetson)

```bash
# .env
CAMERA_TYPE=mipi_jetson
JETSON_SENSOR_ID=0
```

## トラブルシューティング

### ROS2トピックが見えない

```bash
# FastDDS Discovery再起動
ros2 daemon stop && ros2 daemon start

# ドメインID確認（全ノードで同一であること）
echo $ROS_DOMAIN_ID
```

### NPUが認識されない (Rock-5A)

```bash
# デバイス確認
ls -la /dev/dma_heap/
lsmod | grep rknpu
```

### CUDAが認識されない (Jetson)

```bash
# NVIDIA Container Runtime確認
docker info | grep -i nvidia
sudo apt install nvidia-container-toolkit
```

### MIPIカメラが映らない

```bash
# センサー認識確認
dmesg | grep imx219
media-ctl -d /dev/media0 -p

# ISPパイプライン再設定
./config/isp/setup-rk3588-mipi.sh imx219 1920 1080
```

## ドキュメント

- [アーキテクチャ詳細](docs/ARCHITECTURE.md) - 3層パイプライン、データフロー、Zero Copy
- [セットアップガイド](docs/SETUP_GUIDE.md) - プラットフォーム別セットアップ手順

## ライセンス

Apache-2.0
