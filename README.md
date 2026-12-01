# Artemis Apptainer

[![English](https://img.shields.io/badge/lang-English-blue.svg)](README.md)
[![日本語](https://img.shields.io/badge/lang-日本語-lightgrey.svg)](README.ja.md)
[![ghcr.io](https://img.shields.io/badge/ghcr.io-artemis__apptainer-2496ED?logo=github)](https://github.com/yano404/artemis_apptainer/pkgs/container/artemis_apptainer)

[Apptainer](https://apptainer.org/) container environment for running [Artemis](https://github.com/artemis-dev/artemis).

## Images

All images are built from this repository and published to the GitHub Container Registry.
Each image is built on top of the one above it.

| Image | Contents | Def file |
|---|---|---|
| `ghcr.io/yano404/root_apptainer` | ROOT on Ubuntu | `root.def` |
| `ghcr.io/yano404/artemis_apptainer` | ROOT + Artemis (the standard image) | `artemis.def` |
| `ghcr.io/yano404/artemis-acts_apptainer` | standard image + ACTS | `variants/acts.def` |
| `ghcr.io/yano404/artemis-g4_apptainer` | standard image + Geant4 | `variants/g4.def` |

`root_apptainer` is an unofficial Apptainer packaging of the official ROOT binary
release, built with the same recipe as ROOT's own Docker images
([root-project/root-docker](https://github.com/root-project/root-docker)), with the
binary unmodified.

## Software versions

- Ubuntu 26.04
- ROOT 6.40.04 (official binary `root_v6.40.04.Linux-ubuntu26.04-x86_64-gcc15.2.tar.gz`, C++23)
- Artemis: commit [`c74e24a`](https://github.com/artemis-dev/artemis/commit/c74e24adf90a83227fa3e5c38dc255ddc4aeb785) (2026-09-18), built as C++23 to match ROOT
- yaml-cpp 0.8.0
- ACTS 48.5.0 (`artemis-acts_apptainer`): Core and the Mille alignment plugin, with Millepede-II `pede`
- Geant4 11.4.3 (`artemis-g4_apptainer`): multithreaded, GDML, all datasets installed, no visualisation

The exact pinned versions are also recorded as image labels (`apptainer inspect <image>.sif`).

The previous standard image (ROOT 6.34.00 / Ubuntu 24.04 / C++17, Artemis `966a83f`)
stays available as `artemis_apptainer:root6.34.00`.

## Pull a pre-built image

```bash
apptainer pull artemis.sif      oras://ghcr.io/yano404/artemis_apptainer:latest
apptainer pull artemis-acts.sif oras://ghcr.io/yano404/artemis-acts_apptainer:latest
apptainer pull artemis-g4.sif   oras://ghcr.io/yano404/artemis-g4_apptainer:latest
```

### Tags

| Tag | Meaning |
|---|---|
| `latest` | Newest build |
| `root6.40.04` | Newest build on the ROOT 6.40.04 line |
| `root6.40.04-artemis2026.09.18-c74e24a` | Immutable, fully pinned build (standard image) |
| `root6.40.04-artemis2026.09.18-c74e24a-acts48.5.0` | Immutable build (ACTS image) |
| `root6.40.04-artemis2026.09.18-c74e24a-g4.11.4.3` | Immutable build (Geant4 image) |
| `root6.40.04-ubuntu26.04` | Immutable build (`root_apptainer`) |

Every part of a tag is a name directly followed by its version, joined by `-`.
A variant tag is the tag of the standard image it is built on, plus the added
software and its version. Geant4 is written `g4.11.4.3`, reading the "4" of
Geant4 as the leading part of the version.

Use an immutable tag where reproducibility matters, and `latest` or a series
tag otherwise.

## Using ACTS / Geant4 from CMake

ACTS and Geant4 are installed under `/opt/acts` and `/opt/geant4`, both on
`CMAKE_PREFIX_PATH`, so `find_package` finds them without extra hints. Build
your own code as C++23 to match ROOT and Artemis.

```cmake
set(CMAKE_CXX_STANDARD 23)

# artemis-acts_apptainer
find_package(Acts REQUIRED COMPONENTS Core PluginMille)
target_link_libraries(<target> PRIVATE Acts::Core Acts::PluginMille)

# artemis-g4_apptainer
find_package(Geant4 REQUIRED)
target_link_libraries(<target> PRIVATE ${Geant4_LIBRARIES})
```

Millepede-II's `pede` is on `PATH` in the ACTS image. Geant4 finds its datasets
without any `G4*DATA` environment variables.

## Building the images

`build.sh` builds any of the images. Its defaults come from the `%arguments`
section of each def file, so the defaults reproduce the pinned images. Targets
are built in the order root, artemis, acts, g4, and a target built in the same
run becomes the base of the next one.

```bash
./build.sh all                   # root -> artemis -> acts -> g4, all locally
./build.sh artemis               # on the published root_apptainer image
./build.sh acts                  # on artemis-<tag>.sif in this directory
./build.sh --root-image root6.40.04-ubuntu26.04.sif artemis
./build.sh --print-tag all       # show the tags only
./build.sh --help                # all options (versions, bases, output dir)
```

Outputs are named after their tags: `root6.40.04-ubuntu26.04.sif`,
`artemis-<tag>.sif`, `artemis-acts-<tag>.sif`, `artemis-g4-<tag>.sif`. Before
building on a local base image, `build.sh` checks the base's labels against the
versions in the tag, so a tag never names a base it was not built on.

On a 32-core machine, the whole chain takes about 10 minutes (Geant4 is the
longest part). Rebuilding only Artemis on an existing ROOT image takes about a
minute.

The def files can also be built directly; pass the base with
`--build-arg BASE_BOOTSTRAP=localimage --build-arg BASE_IMAGE=<file>.sif`
(or `oras` and a registry reference). Pass `--force` to `apptainer build` when
building on a local or registry base: without it Apptainer keeps the base
image's labels and help text instead of the def's (`build.sh` does this for you).

## Publishing (maintainers)

Pushing a git tag runs `.github/workflows/publish.yml`. The git tag is the image tag:

| Git tag | Publishes |
|---|---|
| `root6.40.04-ubuntu26.04` | `root_apptainer` |
| `root6.40.04-artemis2026.09.18-c74e24a` | the standard image and every variant |
| `root6.40.04-artemis2026.09.18-c74e24a-acts48.5.0` | only that variant (on the published standard image) |

The workflow first checks that the def files of the tagged commit give exactly
that tag, so update the def files, commit, and then tag. When ROOT changes,
publish `root_apptainer` first: the standard image is built on the published
ROOT image, and the variants on the published standard image. `build.sh`
prints the matching `git tag` commands after a build.

A package published for the first time is private; make it public in the
package settings on GitHub.

## Usage

### Interactive shell

```bash
apptainer shell artemis.sif
```

### Mount your analysis directory

```bash
apptainer shell --bind /path/to/analysis artemis.sif
```

Then start artemis inside the container as usual.

```
artemis
```

### Run a macro directly

```bash
apptainer exec artemis.sif artemis -b -q your_macro.C
```

### With X11 forwarding (SSH -X / VNC)

```bash
apptainer shell --bind /tmp/.X11-unix artemis.sif
```

## Environment variables

The following are set automatically inside the container.

| Variable | Value |
|---|---|
| `ROOTSYS` | `/opt/root` |
| `ARTEMIS_HOME` | `/opt/artemis` |
| `ACTS_HOME` | `/opt/acts` (ACTS image) |
| `GEANT4_HOME` | `/opt/geant4` (Geant4 image) |
| `PATH` | includes `$ROOTSYS/bin`, `$ARTEMIS_HOME/bin` (and `$ACTS_HOME/bin` / `$GEANT4_HOME/bin`) |
| `LD_LIBRARY_PATH` | includes `/usr/local/lib`, `$ARTEMIS_HOME/lib` (and `$ACTS_HOME/lib` / `$GEANT4_HOME/lib`) |
| `CMAKE_PREFIX_PATH` | includes `$ACTS_HOME` / `$GEANT4_HOME` (variant images) |

## User configuration files

Artemis behaviour is controlled by the following files. Prepare them outside the container and mount them with `--bind`.

| File | Purpose |
|---|---|
| `artemislogon.C` | Macro executed automatically at startup |
| `.rootrc` | ROOT/Artemis settings (e.g. `Art.MassTable`) |

Example:

```bash
apptainer shell --bind /path/to/analysis:/work artemis.sif
# inside the container
cd /work
artemis
```
