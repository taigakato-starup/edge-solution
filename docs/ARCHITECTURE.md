# Edge Solution アーキテクチャドキュメント

このドキュメントでは、3層パイプラインアーキテクチャ、各環境ごとのシステム構成、データフローについて詳細に説明します。

---

## 目次

1. [全体概要](#全体概要)
2. [3層パイプラインアーキテクチャ](#3層パイプラインアーキテクチャ)
3. [ROS2アーキテクチャの基本](#ros2アーキテクチャの基本)
4. [サービス一覧](#サービス一覧)
5. [環境別構成](#環境別構成)
6. [Greengrass本番環境](#greengrass本番環境)
7. [データフロー](#データフロー)
8. [Zero Copy通信](#zero-copy通信)
9. [ROS2トピック・サービス](#ros2トピックサービス)
10. [ハードウェアアクセス](#ハードウェアアクセス)

---

## 全体概要

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                    Edge Solution - 3層パイプラインアーキテクチャ             │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  [Camera]                                                                    │
│     │                                                                        │
│     │ (Hardware)                                                             │
│     ▼                                                                        │
│  ┌─────────────────┐                                                        │
│  │   camera-node   │  Layer 1: 入力層                                       │
│  │   (USB Driver)  │  HW依存: カメラ (/dev/video0)                          │
│  └────────┬────────┘                                                        │
│           │                                                                  │
│           │ /camera/image_raw (Zero Copy via /dev/shm)                      │
│           │ 重いデータ: 640x480 RGB @ 30fps ≈ 27.6 MB/s                     │
│           ▼                                                                  │
│  ┌─────────────────┐                                                        │
│  │     ai-node     │  Layer 2: 推論層                                       │
│  │   (YOLO/NPU)    │  HW依存: NPU (Rock-5A) / CUDA (Jetson)                 │
│  └────────┬────────┘                                                        │
│           │                                                                  │
│           │ /detection/result (軽量データ)                                   │
│           │ 軽いデータ: JSON-like ~1 KB/frame                               │
│           ▼                                                                  │
│  ┌─────────────────┐                                                        │
│  │    app-node     │  Layer 3: ロジック層                                   │
│  │  (App Logic)    │  HW依存: なし（完全移植可能）                           │
│  └────────┬────────┘                                                        │
│           │                                                                  │
│           │ MQTT / HTTPS                                                     │
│           ▼                                                                  │
│  ┌─────────────────┐                                                        │
│  │   AWS Cloud     │  Greengrass / IoT Core                                 │
│  └─────────────────┘                                                        │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘
```

---

## 3層パイプラインアーキテクチャ

### 設計原則

| 原則 | 説明 |
|------|------|
| **責務の分離** | 各レイヤーは単一の責務のみを持つ |
| **HW依存の局所化** | ハードウェア依存はLayer 1, 2に限定 |
| **軽量データの伝播** | 重いデータ転送は1回のみ（camera → ai） |
| **移植性の確保** | Layer 3は完全にHW非依存 |

### 各レイヤーの詳細

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                           Layer Definition                                   │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  ┌─────────────────────────────────────────────────────────────────────┐   │
│  │ Layer 1: 入力層 (camera-node)                                        │   │
│  ├─────────────────────────────────────────────────────────────────────┤   │
│  │ 役割      : カメラデバイスから画像を取得してPublish                   │   │
│  │ 入力      : /dev/video0 (USB Camera)                                 │   │
│  │ 出力      : /camera/image_raw (sensor_msgs/Image)                    │   │
│  │ HW依存    : カメラデバイス（排他制御）                                │   │
│  │ CPU負荷   : 低（デバイスドライバのみ）                                │   │
│  │ 移植性    : デバイスパスの変更のみで移植可能                          │   │
│  └─────────────────────────────────────────────────────────────────────┘   │
│                              │                                               │
│                              │ Zero Copy (27.6 MB/s)                         │
│                              ▼                                               │
│  ┌─────────────────────────────────────────────────────────────────────┐   │
│  │ Layer 2: 推論層 (ai-node)                                            │   │
│  ├─────────────────────────────────────────────────────────────────────┤   │
│  │ 役割      : 画像を受け取り、AI推論を実行して結果をPublish             │   │
│  │ 入力      : /camera/image_raw (sensor_msgs/Image)                    │   │
│  │ 出力      : /detection/result (vision_msgs/Detection2DArray)         │   │
│  │ HW依存    : NPU (Rock-5A) / CUDA (Jetson) / CPU (fallback)           │   │
│  │ CPU負荷   : 中〜高（前処理・後処理）                                  │   │
│  │ 移植性    : アクセラレータ設定の変更で移植可能                        │   │
│  └─────────────────────────────────────────────────────────────────────┘   │
│                              │                                               │
│                              │ 軽量データ (~1 KB/frame)                      │
│                              ▼                                               │
│  ┌─────────────────────────────────────────────────────────────────────┐   │
│  │ Layer 3: ロジック層 (app-node)                                       │   │
│  ├─────────────────────────────────────────────────────────────────────┤   │
│  │ 役割      : 検出結果を受け取り、ビジネスロジックを実行                │   │
│  │ 入力      : /detection/result (vision_msgs/Detection2DArray)         │   │
│  │ 出力      : AWS IoT, ログ, アラート, 制御信号                         │   │
│  │ HW依存    : なし（CPUのみ）                                          │   │
│  │ CPU負荷   : 低（軽量データの処理のみ）                                │   │
│  │ 移植性    : 完全移植可能（コード変更なし）                            │   │
│  └─────────────────────────────────────────────────────────────────────┘   │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘
```

---

## ROS2アーキテクチャの基本

### ROS1との重要な違い

> ⚠️ **重要**: ROS2にはROS1の`roscore`（マスター）が存在しません。

| 項目 | ROS1 | ROS2 |
|------|------|------|
| 通信方式 | TCPROS + Master | DDS (P2P) |
| 中央管理 | roscore必須 | 不要（分散型） |
| ノード発見 | Master経由 | DDS自動発見 |
| 常駐プロセス | roscore | なし |

```
ROS2 アーキテクチャ（P2P通信）:
┌──────────────┐                      ┌──────────────┐
│ camera-node  │◀────── DDS ────────▶│   ai-node    │
└──────────────┘    (Auto Discovery)  └──────────────┘
        │                                    │
        │              DDS                   │
        └──────────────┬─────────────────────┘
                       ▼
               ┌──────────────┐
               │   app-node   │
               └──────────────┘
```

---

## サービス一覧

| サービス名 | レイヤー | 役割 | HW依存 | イメージ |
|-----------|---------|------|--------|---------|
| `camera-node` | 1 (入力) | カメラ画像取得 | カメラ | `camera-node:latest` |
| `ai-node` | 2 (推論) | AI推論 | NPU/GPU | `ai-node:latest` |
| `app-node` | 3 (ロジック) | ビジネスロジック | なし | `app-node:latest` |

---

## 環境別構成

### 1. 開発環境 (`docker-compose.override.yml`)

```
┌─────────────────────────────────────────────────────────────────┐
│                      開発環境構成                                │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│  Host Machine (Rock-5A / Jetson / PC)                           │
│  ┌────────────────────────────────────────────────────────────┐ │
│  │                    Docker Engine                            │ │
│  │                                                             │ │
│  │  ┌────────────┐  ┌────────────┐  ┌────────────┐           │ │
│  │  │camera-node │  │  ai-node   │  │  app-node  │           │ │
│  │  │            │  │            │  │            │           │ │
│  │  │ Layer 1    │  │ Layer 2    │  │ Layer 3    │           │ │
│  │  │ (待機状態) │  │ (待機状態) │  │ (待機状態) │           │ │
│  │  └──────┬─────┘  └──────┬─────┘  └──────┬─────┘           │ │
│  │         │               │               │                  │ │
│  │         └───────────────┼───────────────┘                  │ │
│  │                         │                                   │ │
│  │  ┌──────────────────────┼──────────────────────────────┐   │ │
│  │  │         /dev/shm (Shared Memory)                    │   │ │
│  │  │         Zero Copy通信でオーバーヘッド最小化         │   │ │
│  │  └──────────────────────┼──────────────────────────────┘   │ │
│  └─────────────────────────┼───────────────────────────────────┘ │
│                            │                                      │
│  ボリュームマウント:                                              │
│  ./ros2_ws/src  →  /opt/ros2_ws/src  (ソースコード)              │
│  ./models       →  /opt/models       (AIモデル)                   │
│  /dev/shm       →  /dev/shm          (共有メモリ)                 │
│                                                                   │
└───────────────────────────────────────────────────────────────────┘
```

**起動コマンド:**
```bash
# 全レイヤー起動（開発モード）
docker compose up -d

# 個別レイヤー操作
docker compose exec camera-node bash  # カメラ操作
docker compose exec ai-node bash      # AI推論テスト
docker compose exec app-node bash     # ロジックテスト
```

---

### 2. 本番環境（Docker Compose）

```
┌─────────────────────────────────────────────────────────────────┐
│                      本番環境構成                                │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│  Host Machine                                                    │
│  ┌────────────────────────────────────────────────────────────┐ │
│  │                    Docker Engine                            │ │
│  │                                                             │ │
│  │  ┌────────────┐  ┌────────────┐  ┌────────────┐           │ │
│  │  │camera-node │─▶│  ai-node   │─▶│  app-node  │           │ │
│  │  │ (自動起動) │  │ (自動起動) │  │ (自動起動) │           │ │
│  │  └────────────┘  └────────────┘  └────────────┘           │ │
│  │                                                             │ │
│  │  restart: unless-stopped (自動再起動有効)                   │ │
│  └────────────────────────────────────────────────────────────┘ │
│                                                                  │
└──────────────────────────────────────────────────────────────────┘
```

**起動コマンド:**
```bash
# 本番モード（override無効）
docker compose -f docker-compose.yml --profile full up -d
```

---

### 3. Jetson環境 (`docker-compose.jetson.yml`)

```
┌─────────────────────────────────────────────────────────────────┐
│                      Jetson環境構成                              │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│  NVIDIA Jetson (Orin / Xavier)                                  │
│  ┌────────────────────────────────────────────────────────────┐ │
│  │               Docker Engine + NVIDIA Runtime               │ │
│  │                                                             │ │
│  │  ┌────────────┐  ┌────────────┐  ┌────────────┐           │ │
│  │  │camera-node │  │  ai-node   │  │  app-node  │           │ │
│  │  │            │  │            │  │            │           │ │
│  │  │ nvidia     │  │ nvidia     │  │ (CPU only) │           │ │
│  │  │ runtime    │  │ TensorRT   │  │ HW非依存   │           │ │
│  │  └────────────┘  └────────────┘  └────────────┘           │ │
│  │                                                             │ │
│  │  デバイス:                                                  │ │
│  │  • /dev/video0 (カメラ)                                    │ │
│  │  • /dev/nvhost-* (GPU)                                     │ │
│  │  • /dev/nvmap (NVIDIA Memory)                              │ │
│  └────────────────────────────────────────────────────────────┘ │
│                                                                  │
└──────────────────────────────────────────────────────────────────┘
```

**起動コマンド:**
```bash
docker compose -f docker-compose.yml -f docker-compose.jetson.yml up -d
```

---

## Greengrass本番環境

### ⚠️ 重要: Greengrassはネイティブインストール

> **Greengrassはホストにネイティブインストールし、Dockerコンテナを管理する側として動作させます。**
> Greengrass自体をDockerコンテナ内で動かすのは非推奨です。

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                    Greengrass本番環境構成（推奨）                            │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  Edge Device (Host OS)                                                       │
│  ┌────────────────────────────────────────────────────────────────────────┐ │
│  │                                                                         │ │
│  │   Greengrass Core (ネイティブ / systemd)                               │ │
│  │   ├── /greengrass/v2/                                                  │ │
│  │   └── systemctl status greengrass                                      │ │
│  │                                                                         │ │
│  │   ┌──────────────────────────────────────────────────────────────────┐│ │
│  │   │              Greengrass Components (Docker)                      ││ │
│  │   │                                                                  ││ │
│  │   │  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐          ││ │
│  │   │  │ camera-node  │  │   ai-node    │  │   app-node   │          ││ │
│  │   │  │  (Docker)    │─▶│  (Docker)    │─▶│  (Docker)    │          ││ │
│  │   │  │              │  │              │  │              │          ││ │
│  │   │  │ Component:   │  │ Component:   │  │ Component:   │          ││ │
│  │   │  │ CameraNode   │  │ AiNode       │  │ AppNode      │          ││ │
│  │   │  └──────────────┘  └──────────────┘  └──────────────┘          ││ │
│  │   └──────────────────────────────────────────────────────────────────┘│ │
│  │                                                                         │ │
│  └─────────────────────────────────────────────────────────────────────────┘ │
│                                         │                                     │
│                                         │ MQTT (TLS)                          │
│                                         ▼                                     │
│  ┌─────────────────────────────────────────────────────────────────────────┐ │
│  │                           AWS Cloud                                      │ │
│  │  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐   │ │
│  │  │  IoT Core   │  │     S3      │  │ CloudWatch  │  │  Greengrass │   │ │
│  │  │ (Messages)  │  │  (Models)   │  │   (Logs)    │  │  (Deploy)   │   │ │
│  │  └─────────────┘  └─────────────┘  └─────────────┘  └─────────────┘   │ │
│  └─────────────────────────────────────────────────────────────────────────┘ │
│                                                                               │
└───────────────────────────────────────────────────────────────────────────────┘
```

### Greengrassセットアップ手順

```bash
# 1. Greengrassをネイティブインストール
sudo ./scripts/setup-greengrass.sh \
  --thing-name edge-device-001 \
  --thing-group edge-devices \
  --region ap-northeast-1

# 2. Dockerイメージをビルド
./scripts/build.sh all

# 3. Greengrassコンポーネントとしてデプロイ
./scripts/deploy-greengrass.sh full

# 4. 状態確認
sudo /greengrass/v2/bin/greengrass-cli component list
docker ps
```

### Greengrassコンポーネント構成

| コンポーネント | バージョン | 説明 |
|---------------|-----------|------|
| `com.example.CameraNode` | 1.0.0 | Layer 1: カメラ画像取得 |
| `com.example.AiNode` | 1.0.0 | Layer 2: AI推論 |
| `com.example.AppNode` | 1.0.0 | Layer 3: ビジネスロジック |
| `com.example.EdgePipeline` | 1.0.0 | オーケストレーター（全体管理） |

### なぜネイティブインストールか

| 項目 | ネイティブGreengrass | DockerizedGreengrass |
|------|---------------------|---------------------|
| ハードウェアアクセス | ✅ 直接アクセス | ⚠️ 制限あり |
| Dockerコンテナ管理 | ✅ 管理する側 | ❌ DinD問題 |
| OTAデプロイ | ✅ フル機能 | ⚠️ 制限あり |
| systemd統合 | ✅ 自動起動 | ❌ 別途設定必要 |
| AWS推奨 | ✅ 本番環境 | ⚠️ 開発/テスト用 |

---

## データフロー

### トピック通信フロー

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                     ROS2 Topic Communication Flow                            │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  ┌──────────────┐                                                           │
│  │ camera-node  │                                                           │
│  │  [v4l2_node] │ ────┐                                                    │
│  └──────────────┘     │                                                    │
│                       │ /camera/image_raw                                  │
│                       │ (sensor_msgs/Image)                                │
│                       │ [Zero Copy - 27.6 MB/s]                            │
│                       ▼                                                    │
│  ┌──────────────┐                                                           │
│  │   ai-node    │                                                           │
│  │ [yolo_node]  │ ────┐                                                    │
│  └──────────────┘     │                                                    │
│                       │ /detection/result                                  │
│                       │ (vision_msgs/Detection2DArray)                     │
│                       │ [軽量 - ~1 KB/frame]                               │
│                       ▼                                                    │
│  ┌──────────────┐                                                           │
│  │   app-node   │                                                           │
│  │ [logic_node] │ ────▶ AWS IoT / Local Action                             │
│  └──────────────┘                                                           │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘
```

### データサイズ比較

| トピック | データ型 | サイズ/フレーム | 帯域幅 @30fps |
|---------|---------|----------------|---------------|
| `/camera/image_raw` | Image (640x480 RGB) | 921 KB | 27.6 MB/s |
| `/detection/result` | Detection2DArray | ~1 KB | ~30 KB/s |

> **ポイント**: 重いデータ転送は camera → ai の1回のみ。Zero Copy で効率化。

---

## Zero Copy通信

### 必須設定

**1. docker-compose.yml:**
```yaml
volumes:
  - /dev/shm:/dev/shm  # 必須
ipc: host              # ホストのIPCネームスペースを共有
```

**2. FastDDS設定 (config/fastdds.xml):**
```xml
<useBuiltinTransports>true</useBuiltinTransports>
<!-- SHM + UDP 自動選択 -->
```

---

## ROS2トピック・サービス

### トピック一覧

| トピック名 | 発行者 | 購読者 | メッセージ型 | QoS |
|-----------|--------|--------|-------------|-----|
| `/camera/image_raw` | camera-node | ai-node | `sensor_msgs/Image` | BEST_EFFORT |
| `/detection/result` | ai-node | app-node | `vision_msgs/Detection2DArray` | RELIABLE |
| `/detection/visualization` | ai-node | (optional) | `sensor_msgs/Image` | BEST_EFFORT |

### カスタムメッセージ

**Detection.msg:**
```
string class_name
int32 class_id
float32 confidence
float32 x_center, y_center, width, height
int32 x_min, y_min, x_max, y_max
```

**InferenceResult.msg:**
```
std_msgs/Header header
float32 inference_time_ms
Detection[] detections
string model_name
string accelerator
```

---

## ハードウェアアクセス

### レイヤー別ハードウェア依存

| レイヤー | サービス | デバイス | 排他性 | 移植時の変更 |
|---------|---------|---------|--------|-------------|
| Layer 1 | camera-node | `/dev/video0` | **排他** | デバイスパス |
| Layer 2 | ai-node | `/dev/dma_heap` (NPU) | 共有可 | ACCELERATOR変数 |
| Layer 2 | ai-node | `/dev/nvhost-*` (Jetson) | 共有可 | ACCELERATOR変数 |
| Layer 3 | app-node | なし | - | 変更不要 |

### プラットフォーム別設定

| 項目 | Rock-5A | Jetson | x86_64 |
|------|---------|--------|--------|
| ACCELERATOR | `npu` | `cuda` | `cpu` |
| 推論時間 (YOLOv8n) | ~30ms | ~15ms | ~100ms |
| 設定ファイル | `env.rock5a` | `env.jetson` | `env.example` |

### カメラ接続タイプ

```
┌──────────────────────────────────────────────────────────────────────────┐
│                      カメラ接続タイプの比較                               │
├──────────────────────────────────────────────────────────────────────────┤
│                                                                          │
│  ┌─────────────────────────────────────────────────────────────────────┐│
│  │ USB Camera (V4L2)                                                   ││
│  │ ───────────────────────────────────────────────────────────────── ││
│  │ CAMERA_TYPE=usb                                                    ││
│  │ デバイス: /dev/video0                                               ││
│  │ 処理: USB → UVCドライバ → V4L2 → ROS2                              ││
│  │ 利点: 接続が簡単、汎用性が高い                                       ││
│  │ 欠点: 帯域制限、CPU負荷高め                                         ││
│  └─────────────────────────────────────────────────────────────────────┘│
│                                                                          │
│  ┌─────────────────────────────────────────────────────────────────────┐│
│  │ MIPI Camera (Rock-5A / RK3588)                                      ││
│  │ ───────────────────────────────────────────────────────────────── ││
│  │ CAMERA_TYPE=mipi_rock                                              ││
│  │ デバイス: /dev/video11 (ISP出力)                                    ││
│  │ 処理: MIPI CSI → rkisp (ISP) → V4L2 → ROS2                         ││
│  │ 利点: 高帯域、低レイテンシ、ISP処理                                  ││
│  │ 設定: media-ctl でパイプライン設定が必要                             ││
│  │                                                                     ││
│  │ ISPパイプライン:                                                    ││
│  │   センサー → CSI2受信 → rkisp → 出力                               ││
│  │   imx219:0 → csi2_dphy → rkisp → /dev/video11                      ││
│  └─────────────────────────────────────────────────────────────────────┘│
│                                                                          │
│  ┌─────────────────────────────────────────────────────────────────────┐│
│  │ MIPI Camera (Jetson / CSI)                                          ││
│  │ ───────────────────────────────────────────────────────────────── ││
│  │ CAMERA_TYPE=mipi_jetson                                            ││
│  │ デバイス: CSI (nvarguscamerasrc)                                    ││
│  │ 処理: MIPI CSI → ISP (VI) → GStreamer → ROS2                       ││
│  │ 利点: ハードウェアアクセラレーション、最高性能                        ││
│  │ 設定: sensor_id, sensor_mode で選択                                 ││
│  └─────────────────────────────────────────────────────────────────────┘│
│                                                                          │
└──────────────────────────────────────────────────────────────────────────┘
```

#### カメラタイプ比較表

| 項目 | USB (V4L2) | MIPI (Rock-5A) | MIPI (Jetson) |
|------|-----------|----------------|---------------|
| **接続** | USB 3.0 | 15pin CSI | 15pin CSI |
| **帯域** | ~400MB/s | ~4Gbps | ~4Gbps |
| **レイテンシ** | 中 | 低 | 低 |
| **ISP処理** | ソフトウェア | ハードウェア (rkisp) | ハードウェア (VI) |
| **デバイス** | `/dev/video0` | `/dev/video11` | nvarguscamerasrc |
| **設定難易度** | 低 | 中 | 低 |
| **1080p@30fps** | ✅ | ✅ | ✅ |
| **4K@30fps** | △ | ✅ | ✅ |

#### 環境設定ファイル

```bash
# USB カメラ
cp config/env.usb.example .env

# MIPI カメラ (Rock-5A)
cp config/env.mipi-rock5a.example .env

# MIPI カメラ (Jetson)
cp config/env.mipi-jetson.example .env
```

#### MIPI カメラセットアップ (Rock-5A)

```bash
# 1. カメラ認識確認
dmesg | grep rkisp
dmesg | grep imx219

# 2. メディアパイプライン確認
media-ctl -d /dev/media0 -p

# 3. ISPパイプライン設定
./config/isp/setup-rk3588-mipi.sh imx219 1920 1080

# 4. 動作確認
v4l2-ctl -d /dev/video11 --stream-mmap --stream-count=10
```

---

## クイックリファレンス

### 環境別起動コマンド

```bash
# 開発環境
docker compose up -d
docker compose exec camera-node bash

# 本番環境（Docker Compose）
docker compose -f docker-compose.yml --profile full up -d

# Jetson環境
docker compose -f docker-compose.yml -f docker-compose.jetson.yml up -d

# Greengrass本番環境
sudo ./scripts/setup-greengrass.sh --thing-name my-device
./scripts/deploy-greengrass.sh full
```

### Greengrass管理コマンド

```bash
# サービス管理
sudo systemctl status greengrass
sudo systemctl restart greengrass

# コンポーネント管理
sudo /greengrass/v2/bin/greengrass-cli component list
sudo /greengrass/v2/bin/greengrass-cli component restart \
  --names com.example.AiNode

# ログ確認
sudo tail -f /greengrass/v2/logs/greengrass.log
sudo tail -f /greengrass/v2/logs/com.example.AiNode.log
```

---

## 更新履歴

| 日付 | バージョン | 内容 |
|------|-----------|------|
| 2026-01-28 | 2.1.0 | Greengrassネイティブインストール方式に変更 |
| 2026-01-28 | 2.0.0 | 3層パイプラインアーキテクチャに全面改訂 |
| 2026-01-28 | 1.1.0 | Zero Copy設定追加、ros2-base→camera-node変更 |
| 2026-01-28 | 1.0.0 | 初版作成 |
