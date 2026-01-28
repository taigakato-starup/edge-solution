# Edge Solution セットアップガイド

このドキュメントは、Rock-5A、Jetson等のエッジデバイスでEdge Solutionをセットアップする手順を記載しています。

## 目次

1. [前提条件](#前提条件)
2. [自動アップデートの無効化](#自動アップデートの無効化)
3. [必要なパッケージのインストール](#必要なパッケージのインストール)
4. [Dockerのインストール](#dockerのインストール)
5. [プロジェクトのセットアップ](#プロジェクトのセットアップ)
6. [プラットフォーム別の設定](#プラットフォーム別の設定)

---

## 前提条件

- Ubuntu 22.04 (Jammy) 以上
- sudo権限を持つユーザー
- インターネット接続

---

## 自動アップデートの無効化

エッジデバイスでは自動アップデートを無効化することを推奨します。

```bash
# unattended-upgradesサービスの停止・無効化
sudo systemctl stop unattended-upgrades
sudo systemctl disable unattended-upgrades
sudo systemctl mask unattended-upgrades

# プロセスが残っている場合は強制終了
sudo pkill -9 unattended-upgr

# APT自動更新タイマーの停止・無効化
sudo systemctl stop apt-daily.timer apt-daily-upgrade.timer
sudo systemctl disable apt-daily.timer apt-daily-upgrade.timer
sudo systemctl mask apt-daily.timer apt-daily-upgrade.timer
```

### 確認コマンド

```bash
# サービスの状態確認
systemctl status unattended-upgrades
systemctl status apt-daily.timer
systemctl status apt-daily-upgrade.timer
```

---

## 必要なパッケージのインストール

```bash
# パッケージリストの更新
sudo apt update

# 基本的なビルドツール
sudo apt install -y make git curl wget

# オプション: 便利なツール
sudo apt install -y vim htop tree
```

---

## Dockerのインストール

### 公式スクリプトを使用したインストール

```bash
# Docker公式インストールスクリプトのダウンロードと実行
curl -fsSL https://get.docker.com -o get-docker.sh
sudo sh get-docker.sh

# インストールスクリプトの削除
rm get-docker.sh
```

### ユーザー設定

```bash
# 現在のユーザーをdockerグループに追加（sudo無しでdocker実行可能に）
sudo usermod -aG docker $USER

# グループ変更を反映（再ログインするか、以下を実行）
newgrp docker
```

### Docker Composeの確認

```bash
# Docker Composeプラグインの確認
docker compose version

# インストールされていない場合
sudo apt install -y docker-compose-plugin
```

### Dockerサービスの有効化

```bash
# 自動起動の有効化
sudo systemctl enable docker

# サービスの起動
sudo systemctl start docker

# 状態確認
sudo systemctl status docker
```

### インストール確認

```bash
# Dockerバージョン確認
docker --version

# Docker Composeバージョン確認
docker compose version

# 動作テスト
docker run --rm hello-world
```

---

## プロジェクトのセットアップ

### リポジトリのクローン（必要な場合）

```bash
cd ~
git clone <repository-url> edge-solution
cd edge-solution
```

### セットアップスクリプトの実行

```bash
# Makefileを使用
make setup

# または直接スクリプトを実行
./scripts/setup.sh
```

### 手動セットアップ（スクリプトが使えない場合）

```bash
cd ~/edge-solution

# スクリプトに実行権限を付与
chmod +x scripts/*.sh

# 必要なディレクトリの作成
mkdir -p models
mkdir -p greengrass/certs

# 環境設定ファイルのコピー
# Rock-5Aの場合
cp config/env.rock5a .env

# Jetsonの場合
cp config/env.jetson .env
```

---

## プラットフォーム別の設定

### Rock-5A (RK3588)

```bash
# 環境設定
cp config/env.rock5a .env

# NPUデバイスの確認
ls -la /dev/dma_heap/

# RKNNドライバの確認
lsmod | grep rknpu
```

**主要な環境変数:**
```
PLATFORM=arm64
ACCELERATOR=npu
RKNN_PERF_MODE=3  # High performance
```

### NVIDIA Jetson (Orin/Xavier)

```bash
# 環境設定
cp config/env.jetson .env

# NVIDIA Container Toolkitのインストール
distribution=$(. /etc/os-release;echo $ID$VERSION_ID)
curl -s -L https://nvidia.github.io/nvidia-docker/gpgkey | sudo apt-key add -
curl -s -L https://nvidia.github.io/nvidia-docker/$distribution/nvidia-docker.list | \
    sudo tee /etc/apt/sources.list.d/nvidia-docker.list

sudo apt update
sudo apt install -y nvidia-container-toolkit

# Docker再起動
sudo systemctl restart docker

# GPU確認
nvidia-smi
```

**主要な環境変数:**
```
PLATFORM=arm64
ACCELERATOR=cuda
TENSORRT_PRECISION=fp16
```

### x86_64 (開発用PC)

```bash
# 環境設定
cp config/env.example .env

# 環境変数を編集
# ACCELERATOR=cpu または cuda（NVIDIA GPU搭載時）
```

---

## Dockerイメージのビルド

```bash
# 全イメージをビルド
make build

# または個別にビルド
make build-ros2    # ROS2ベースイメージ
make build-yolo    # YOLO推論イメージ
make build-ai      # ROS2 AIノード
make build-gg      # Greengrass
```

---

## サービスの起動

```bash
# 開発モード
make start

# 特定モード
make start-ros2    # ROS2のみ
make start-ai      # AI推論
make start-yolo    # YOLO検出
make start-jetson  # Jetson専用
make start-gg      # Greengrass本番

# ログ確認
make logs

# 停止
make stop
```

---

## トラブルシューティング

### APTロックエラー

```bash
# ロックを保持しているプロセスの確認
sudo lsof /var/lib/dpkg/lock-frontend

# unattended-upgradesが原因の場合
sudo pkill -9 unattended-upgr
sudo rm /var/lib/dpkg/lock-frontend
sudo rm /var/lib/dpkg/lock
sudo dpkg --configure -a
```

### Dockerパーミッションエラー

```bash
# "permission denied" エラーの場合
sudo usermod -aG docker $USER
newgrp docker

# または再ログイン
exit
# 再度ログイン
```

### NPUが認識されない (Rock-5A)

```bash
# カーネルモジュールの確認
lsmod | grep rknpu

# デバイスの確認
ls -la /dev/dma_heap/

# ドライバの再ロード
sudo modprobe rknpu
```

### CUDAが認識されない (Jetson)

```bash
# nvidia-container-toolkitの確認
docker info | grep -i runtime

# 再インストール
sudo apt install --reinstall nvidia-container-toolkit
sudo systemctl restart docker
```

---

## クイックリファレンス

### 全コマンド一覧

```bash
# === 初回セットアップ ===
# 自動アップデート無効化
sudo systemctl stop unattended-upgrades apt-daily.timer apt-daily-upgrade.timer
sudo systemctl disable unattended-upgrades apt-daily.timer apt-daily-upgrade.timer
sudo systemctl mask unattended-upgrades apt-daily.timer apt-daily-upgrade.timer

# 必要パッケージ
sudo apt update && sudo apt install -y make git curl wget

# Docker
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker $USER
sudo systemctl enable docker && sudo systemctl start docker
newgrp docker

# プロジェクトセットアップ
cd ~/edge-solution
make setup

# === 日常運用 ===
make build          # ビルド
make start          # 起動
make logs           # ログ
make stop           # 停止
make ps             # 状態確認
```

---

## 更新履歴

| 日付 | 内容 |
|------|------|
| 2026-01-27 | 初版作成 (Rock-5A) |
