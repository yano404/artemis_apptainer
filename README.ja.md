# Artemis Apptainer

[![English](https://img.shields.io/badge/lang-English-lightgrey.svg)](README.md)
[![日本語](https://img.shields.io/badge/lang-日本語-blue.svg)](README.ja.md)
[![ghcr.io](https://img.shields.io/badge/ghcr.io-artemis__apptainer-2496ED?logo=github)](https://github.com/yano404/artemis_apptainer/pkgs/container/artemis_apptainer)

[Artemis](https://github.com/artemis-dev/artemis) を動かすための [Apptainer](https://apptainer.org/) コンテナ環境。

## イメージ

どのイメージもこのリポジトリからビルドし、GitHub Container Registry で配布しています。
各イメージは、表の一つ上のイメージを土台にしています。

| イメージ | 中身 | 定義ファイル |
|---|---|---|
| `ghcr.io/yano404/root_apptainer` | Ubuntu 上の ROOT | `root.def` |
| `ghcr.io/yano404/artemis_apptainer` | ROOT + Artemis（通常版） | `artemis.def` |
| `ghcr.io/yano404/artemis-acts_apptainer` | 通常版 + ACTS | `variants/acts.def` |
| `ghcr.io/yano404/artemis-g4_apptainer` | 通常版 + Geant4 | `variants/g4.def` |

`root_apptainer` は、ROOT 公式のバイナリリリースを、ROOT 公式の Docker イメージ
（[root-project/root-docker](https://github.com/root-project/root-docker)）と同じ手順で
Apptainer 用にまとめた非公式のイメージです。バイナリには手を加えていません。

## ソフトウェアバージョン

- Ubuntu 26.04
- ROOT 6.40.04（公式バイナリ `root_v6.40.04.Linux-ubuntu26.04-x86_64-gcc15.2.tar.gz`、C++23）
- Artemis: commit [`c74e24a`](https://github.com/artemis-dev/artemis/commit/c74e24adf90a83227fa3e5c38dc255ddc4aeb785) (2026-09-18)。ROOT に合わせて C++23 でビルド
- yaml-cpp 0.8.0
- ACTS 48.5.0（`artemis-acts_apptainer`）：Core と Mille アライメントプラグイン、Millepede-II の `pede`
- Geant4 11.4.3（`artemis-g4_apptainer`）：マルチスレッド、GDML、全データセット入り、可視化なし

固定した正確なバージョンはイメージのラベルにも記録されています（`apptainer inspect <イメージ>.sif`）。

以前の通常版（ROOT 6.34.00 / Ubuntu 24.04 / C++17、Artemis `966a83f`）は、
`artemis_apptainer:root6.34.00` で引き続き取得できます。

## ビルド済みイメージの取得

```bash
apptainer pull artemis.sif      oras://ghcr.io/yano404/artemis_apptainer:latest
apptainer pull artemis-acts.sif oras://ghcr.io/yano404/artemis-acts_apptainer:latest
apptainer pull artemis-g4.sif   oras://ghcr.io/yano404/artemis-g4_apptainer:latest
```

### タグ

| タグ | 意味 |
|---|---|
| `latest` | 最新のビルド |
| `root6.40.04` | ROOT 6.40.04 系列の最新ビルド |
| `root6.40.04-artemis2026.09.18-c74e24a` | 完全固定の不変ビルド（通常版） |
| `root6.40.04-artemis2026.09.18-c74e24a-acts48.5.0` | 不変ビルド（ACTS 版） |
| `root6.40.04-artemis2026.09.18-c74e24a-g4.11.4.3` | 不変ビルド（Geant4 版） |
| `root6.40.04-ubuntu26.04` | 不変ビルド（`root_apptainer`） |

タグの各部分は「名前の直後に版」の形で、`-` でつないでいます。派生版のタグは、
土台にした通常版のタグの後ろに、追加したソフトとその版を付けたものです。Geant4 は、
「Geant4」の「4」を版の先頭とみなして `g4.11.4.3` と書きます。

再現性が必要なときは不変のタグを、そうでなければ `latest` や系列のタグを使ってください。

## CMake から ACTS / Geant4 を使う

ACTS と Geant4 は `/opt/acts` と `/opt/geant4` に入っていて、どちらも
`CMAKE_PREFIX_PATH` に含まれているので、`find_package` で追加の指定なしに見つかります。
自分のコードは、ROOT と Artemis に合わせて C++23 でビルドしてください。

```cmake
set(CMAKE_CXX_STANDARD 23)

# artemis-acts_apptainer
find_package(Acts REQUIRED COMPONENTS Core PluginMille)
target_link_libraries(<target> PRIVATE Acts::Core Acts::PluginMille)

# artemis-g4_apptainer
find_package(Geant4 REQUIRED)
target_link_libraries(<target> PRIVATE ${Geant4_LIBRARIES})
```

ACTS 版では Millepede-II の `pede` に `PATH` が通っています。Geant4 は、`G4*DATA` の
環境変数がなくてもデータセットを見つけます。

## イメージのビルド

`build.sh` でどのイメージもビルドできます。既定値は各定義ファイルの `%arguments` から
読み込むので、既定値のままで固定した版のイメージが再現されます。ターゲットは
root → artemis → acts → g4 の順にビルドし、同じ実行の中で作ったものを次の土台に使います。

```bash
./build.sh all                   # root → artemis → acts → g4 をすべて手元でビルド
./build.sh artemis               # 公開済みの root_apptainer を土台にする
./build.sh acts                  # このディレクトリの artemis-<タグ>.sif を土台にする
./build.sh --root-image root6.40.04-ubuntu26.04.sif artemis
./build.sh --print-tag all       # タグを表示するだけ
./build.sh --help                # すべてのオプション（版、土台、出力先）
```

出力ファイル名はタグに合わせます：`root6.40.04-ubuntu26.04.sif`、`artemis-<タグ>.sif`、
`artemis-acts-<タグ>.sif`、`artemis-g4-<タグ>.sif`。手元のイメージを土台にするときは、
ビルドの前に土台のラベルとタグの版を照合するので、実際の土台と違う中身を名乗るタグはできません。

32 コアのマシンで、全体のビルドは約 10 分です（一番長いのは Geant4）。ROOT の
イメージがあれば、Artemis だけの作り直しは約 1 分です。

定義ファイルを直接ビルドすることもできます。土台は
`--build-arg BASE_BOOTSTRAP=localimage --build-arg BASE_IMAGE=<ファイル>.sif`
（または `oras` とレジストリの参照）で指定します。手元やレジストリのイメージを土台にするときは、
`apptainer build` に `--force` を付けてください。付けないと、Apptainer は定義ファイルの
ラベルとヘルプではなく、土台のものを残します（`build.sh` は自動で付けます）。

## 公開（メンテナー向け）

git のタグを push すると `.github/workflows/publish.yml` が動きます。git のタグがそのままイメージのタグになります。

| git のタグ | 公開されるもの |
|---|---|
| `root6.40.04-ubuntu26.04` | `root_apptainer` |
| `root6.40.04-artemis2026.09.18-c74e24a` | 通常版とすべての派生版 |
| `root6.40.04-artemis2026.09.18-c74e24a-acts48.5.0` | その派生版だけ（公開済みの通常版を土台にする） |

workflow は最初に、タグを付けたコミットの定義ファイルからちょうどそのタグが得られるかを
確かめます。定義ファイルを更新してコミットしてから、タグを付けてください。ROOT を変えたときは、
先に `root_apptainer` を公開します。通常版は公開済みの ROOT イメージを、派生版は公開済みの
通常版を土台にビルドするためです。`build.sh` は、ビルドの後に対応する `git tag` コマンドを表示します。

初めて公開したパッケージは非公開になっています。GitHub のパッケージ設定で公開に切り替えてください。

## 使い方

### インタラクティブシェル

```bash
apptainer shell artemis.sif
```

### 解析ディレクトリをマウントして使う

```bash
apptainer shell --bind /path/to/analysis artemis.sif
```

コンテナ内で通常通り artemis を起動します。

```
artemis
```

### マクロを直接実行

```bash
apptainer exec artemis.sif artemis -b -q your_macro.C
```

### X11 フォワーディングあり（SSH -X / VNC 環境）

```bash
apptainer shell --bind /tmp/.X11-unix artemis.sif
```

## 環境変数

コンテナ内では以下が自動で設定されます。

| 変数 | 値 |
|---|---|
| `ROOTSYS` | `/opt/root` |
| `ARTEMIS_HOME` | `/opt/artemis` |
| `ACTS_HOME` | `/opt/acts`（ACTS 版） |
| `GEANT4_HOME` | `/opt/geant4`（Geant4 版） |
| `PATH` | `$ROOTSYS/bin`、`$ARTEMIS_HOME/bin`（と `$ACTS_HOME/bin` / `$GEANT4_HOME/bin`）を含む |
| `LD_LIBRARY_PATH` | `/usr/local/lib`、`$ARTEMIS_HOME/lib`（と `$ACTS_HOME/lib` / `$GEANT4_HOME/lib`）を含む |
| `CMAKE_PREFIX_PATH` | `$ACTS_HOME` / `$GEANT4_HOME` を含む（派生版） |

## ユーザー設定ファイル

Artemis の動作は以下のファイルで制御します（コンテナ外で用意し、`--bind` でマウントしてください）。

| ファイル | 用途 |
|---|---|
| `artemislogon.C` | 起動時に自動実行されるマクロ |
| `.rootrc` | ROOT/Artemis の設定（`Art.MassTable` など） |

例：

```bash
apptainer shell --bind /path/to/analysis:/work artemis.sif
# コンテナ内
cd /work
artemis
```
