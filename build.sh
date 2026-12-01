#!/usr/bin/env bash
#
# Build the version-pinned images of this repository:
#
#   root     root.def          ROOT on Ubuntu          (published as root_apptainer)
#   artemis  artemis.def       Artemis on the ROOT image (artemis_apptainer)
#   acts     variants/acts.def ACTS on the Artemis image (artemis-acts_apptainer)
#   g4       variants/g4.def   Geant4 on the Artemis image (artemis-g4_apptainer)
#
# Defaults are read from the %arguments section of each def file, so there is a
# single source of truth for the pinned versions. Override any of them with a
# flag (or an environment variable of the same name).
#
# Targets are built in the order root, artemis, acts, g4. A target built in the
# same run is used as the base of the next one (localimage). Otherwise:
#   artemis is built on --root-image (default: the published ROOT image,
#           oras://ghcr.io/yano404/root_apptainer:root<ROOT_VERSION>-ubuntu<UBUNTU_VERSION>)
#   acts/g4 are built on --base (default: artemis-<tag>.sif in the output dir)
# A local base image is checked against the versions the tag claims before
# building, so a tag never names a base it was not built on.
#
# Tags follow the project convention: every part is <name><version>, joined by
# '-'. Geant4 is written g4.<version> (its "4" read as the leading version).
#   root     root6.40.04-ubuntu26.04
#   artemis  root6.40.04-artemis2026.09.18-c74e24a
#   acts     root6.40.04-artemis2026.09.18-c74e24a-acts48.5.0
#   g4       root6.40.04-artemis2026.09.18-c74e24a-g4.11.4.3
#
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DEF="${SCRIPT_DIR}/root.def"
ARTEMIS_DEF="${SCRIPT_DIR}/artemis.def"
ACTS_DEF="${SCRIPT_DIR}/variants/acts.def"
G4_DEF="${SCRIPT_DIR}/variants/g4.def"

usage() {
  cat <<'EOF'
Usage: build.sh [options] TARGET...

Targets (built in this order whatever order they are given in):
  root, artemis, acts, g4, all (= root artemis acts g4)

Version options (defaults: from the def files):
  --ubuntu VER          Ubuntu version                      [root, artemis]
  --root-version VER    ROOT version                        [root, artemis]
  --root-bin FILE       ROOT binary tarball (required with a non-default
                        --root-version or --ubuntu)         [root]
  --yaml-cpp VER        yaml-cpp version                    [artemis]
  --artemis-ref SHA     Artemis commit to pin               [artemis]
  --artemis-date DATE   Artemis commit date (yyyy-mm-dd)    [artemis]
  --acts-version VER    ACTS version                        [acts]
  --g4-version VER      Geant4 version                      [g4]

Base options:
  --root-image IMG      Base of artemis: a local .sif or oras://... reference
                        (default: root built in this run, else the published
                        root_apptainer image for --root-version/--ubuntu)
  --base FILE           Base of acts/g4: a local Artemis .sif
                        (default: artemis built in this run, else
                        artemis-<tag>.sif in the output dir)

Other options:
  -d, --outdir DIR      Output directory (default: the repository)
      --force           Overwrite existing .sif files
      --sudo            Build with sudo instead of --fakeroot (e.g. in CI)
      --print-tag       Print each target's tag and exit (no build)
  -n, --dry-run         Print the build commands, do not build
  -h, --help            Show this help

Each version option may also be set via an environment variable, e.g.
ARTEMIS_REF=<sha> build.sh artemis
EOF
}

# Read a KEY=VALUE default from the %arguments block of a def file.
def_default() {
  awk -v key="$2" '
    /^%arguments/ { inblk=1; next }
    /^%/ && inblk { inblk=0 }
    inblk {
      sub(/^[[:space:]]+/, "")
      if ($0 ~ "^" key "=") { sub("^" key "=", ""); print; exit }
    }' "$1"
}

die() { echo "build.sh: $*" >&2; exit 1; }

# Defaults: environment variable, else the def's %arguments value.
DEF_UBUNTU_VERSION="$(def_default "$ROOT_DEF" UBUNTU_VERSION)"
DEF_ROOT_VERSION="$(def_default "$ROOT_DEF" ROOT_VERSION)"
UBUNTU_VERSION="${UBUNTU_VERSION:-$DEF_UBUNTU_VERSION}"
ROOT_VERSION="${ROOT_VERSION:-$DEF_ROOT_VERSION}"
ROOT_BIN="${ROOT_BIN:-}"
YAML_CPP_VERSION="${YAML_CPP_VERSION:-$(def_default "$ARTEMIS_DEF" YAML_CPP_VERSION)}"
ARTEMIS_REF="${ARTEMIS_REF:-$(def_default "$ARTEMIS_DEF" ARTEMIS_REF)}"
ARTEMIS_DATE="${ARTEMIS_DATE:-$(def_default "$ARTEMIS_DEF" ARTEMIS_DATE)}"
ACTS_VERSION="${ACTS_VERSION:-$(def_default "$ACTS_DEF" ACTS_VERSION)}"
GEANT4_VERSION="${GEANT4_VERSION:-$(def_default "$G4_DEF" GEANT4_VERSION)}"

# The published ROOT image, without its tag.
ROOT_REPO="$(def_default "$ARTEMIS_DEF" BASE_IMAGE)"
ROOT_REPO="${ROOT_REPO%:*}"

ROOT_IMAGE=""
BASE=""
OUTDIR="$SCRIPT_DIR"
FORCE=0
DRY_RUN=0
PRINT_TAG=0
USE_SUDO=0
WANT_ROOT=0 WANT_ARTEMIS=0 WANT_ACTS=0 WANT_G4=0

while [ $# -gt 0 ]; do
  case "$1" in
    --ubuntu)        UBUNTU_VERSION="$2"; shift 2 ;;
    --root-version)  ROOT_VERSION="$2"; shift 2 ;;
    --root-bin)      ROOT_BIN="$2"; shift 2 ;;
    --yaml-cpp)      YAML_CPP_VERSION="$2"; shift 2 ;;
    --artemis-ref)   ARTEMIS_REF="$2"; shift 2 ;;
    --artemis-date)  ARTEMIS_DATE="$2"; shift 2 ;;
    --acts-version)  ACTS_VERSION="$2"; shift 2 ;;
    --g4-version)    GEANT4_VERSION="$2"; shift 2 ;;
    --root-image)    ROOT_IMAGE="$2"; shift 2 ;;
    --base)          BASE="$2"; shift 2 ;;
    -d|--outdir)     OUTDIR="$2"; shift 2 ;;
    --force)         FORCE=1; shift ;;
    --print-tag)     PRINT_TAG=1; shift ;;
    -n|--dry-run)    DRY_RUN=1; shift ;;
    --sudo)          USE_SUDO=1; shift ;;
    -h|--help)       usage; exit 0 ;;
    root)            WANT_ROOT=1; shift ;;
    artemis)         WANT_ARTEMIS=1; shift ;;
    acts)            WANT_ACTS=1; shift ;;
    g4)              WANT_G4=1; shift ;;
    all)             WANT_ROOT=1 WANT_ARTEMIS=1 WANT_ACTS=1 WANT_G4=1; shift ;;
    *) echo "Unknown option or target: $1" >&2; usage >&2; exit 2 ;;
  esac
done

[ $((WANT_ROOT + WANT_ARTEMIS + WANT_ACTS + WANT_G4)) -gt 0 ] \
  || { usage >&2; exit 2; }

# The ROOT tarball name encodes the ROOT and Ubuntu versions (and the compiler),
# so it cannot be derived; a non-default version needs it spelled out.
if [ -z "$ROOT_BIN" ]; then
  if [ "$ROOT_VERSION" = "$DEF_ROOT_VERSION" ] && [ "$UBUNTU_VERSION" = "$DEF_UBUNTU_VERSION" ]; then
    ROOT_BIN="$(def_default "$ROOT_DEF" ROOT_BIN)"
  elif [ "$WANT_ROOT" -eq 1 ]; then
    die "--root-bin is required with a non-default --root-version or --ubuntu"
  fi
fi
if [ "$WANT_ROOT" -eq 1 ]; then
  case "$ROOT_BIN" in
    "root_v${ROOT_VERSION}.Linux-ubuntu${UBUNTU_VERSION}-"*) ;;
    *) die "ROOT_BIN '${ROOT_BIN}' is not the ROOT ${ROOT_VERSION} binary for Ubuntu ${UBUNTU_VERSION}" ;;
  esac
fi

# ---- tags ----
ROOT_TAG="root${ROOT_VERSION}-ubuntu${UBUNTU_VERSION}"
ARTEMIS_TAG="root${ROOT_VERSION}-artemis${ARTEMIS_DATE//-/.}-${ARTEMIS_REF:0:7}"
ACTS_TAG="${ARTEMIS_TAG}-acts${ACTS_VERSION}"
G4_TAG="${ARTEMIS_TAG}-g4.${GEANT4_VERSION}"

if [ "$PRINT_TAG" -eq 1 ]; then
  [ "$WANT_ROOT" -eq 1 ]    && echo "root     ${ROOT_TAG}"
  [ "$WANT_ARTEMIS" -eq 1 ] && echo "artemis  ${ARTEMIS_TAG}"
  [ "$WANT_ACTS" -eq 1 ]    && echo "acts     ${ACTS_TAG}"
  [ "$WANT_G4" -eq 1 ]      && echo "g4       ${G4_TAG}"
  exit 0
fi

OUTDIR="$(realpath -m -- "$OUTDIR")"
[ "$DRY_RUN" -eq 1 ] || mkdir -p "$OUTDIR"
ROOT_SIF="${OUTDIR}/${ROOT_TAG}.sif"
ARTEMIS_SIF="${OUTDIR}/artemis-${ARTEMIS_TAG}.sif"
ACTS_SIF="${OUTDIR}/artemis-acts-${ACTS_TAG}.sif"
G4_SIF="${OUTDIR}/artemis-g4-${G4_TAG}.sif"

# ---- bases ----
if [ "$WANT_ROOT" -eq 1 ]; then
  [ -z "$ROOT_IMAGE" ] || die "--root-image conflicts with building root in this run"
  ROOT_IMAGE="$ROOT_SIF"
fi
ROOT_IMAGE="${ROOT_IMAGE:-oras://${ROOT_REPO}:${ROOT_TAG}}"
case "$ROOT_IMAGE" in
  oras://*) ROOT_BOOTSTRAP=oras;       ROOT_FROM="${ROOT_IMAGE#oras://}" ;;
  *)        ROOT_BOOTSTRAP=localimage; ROOT_FROM="$(realpath -m -- "$ROOT_IMAGE")" ;;
esac

if [ "$WANT_ARTEMIS" -eq 1 ]; then
  [ -z "$BASE" ] || die "--base conflicts with building artemis in this run"
  BASE="$ARTEMIS_SIF"
fi
BASE="$(realpath -m -- "${BASE:-$ARTEMIS_SIF}")"

# Fail unless a local image's label KEY equals WANT.
check_label() {
  local image="$1" key="$2" want="$3" got
  got="$(apptainer inspect --labels "$image" | awk -v k="$key" -F': ' '$1 == k { print $2; exit }')"
  [ "$got" = "$want" ] \
    || die "$(basename -- "$image"): label ${key} is '${got}', expected '${want}'"
}

check_root_base() {
  [ "$ROOT_BOOTSTRAP" = localimage ] || return 0
  [ -f "$ROOT_FROM" ] || die "ROOT image not found: ${ROOT_FROM}"
  check_label "$ROOT_FROM" ROOT_Version   "$ROOT_VERSION"
  check_label "$ROOT_FROM" Ubuntu_Version "$UBUNTU_VERSION"
}

check_artemis_base() {
  [ -f "$BASE" ] || die "Artemis base image not found: ${BASE} (build it with: build.sh artemis)"
  check_label "$BASE" ROOT_Version   "$ROOT_VERSION"
  check_label "$BASE" Artemis_Commit "$ARTEMIS_REF"
  check_label "$BASE" Artemis_Date   "$ARTEMIS_DATE"
}

# --force is always passed to apptainer: without it, labels (Description,
# ROOT_Version, ...) and %help already present in a localimage/oras base are
# kept instead of being replaced by this def's. Overwriting an existing output
# is guarded here instead, by build.sh's own --force.
if [ "$USE_SUDO" -eq 1 ]; then
  BUILD_CMD=(sudo "$(command -v apptainer)" build --force)
else
  BUILD_CMD=(apptainer build --fakeroot --force)
fi

# run_build NAME OUTPUT DEF BUILD-ARG...
run_build() {
  local name="$1" output="$2" def="$3"; shift 3
  if [ -e "$output" ] && [ "$FORCE" -eq 0 ] && [ "$DRY_RUN" -eq 0 ]; then
    die "${output} exists (use --force to overwrite)"
  fi
  local cmd=("${BUILD_CMD[@]}")
  local arg
  for arg in "$@"; do cmd+=(--build-arg "$arg"); done
  cmd+=("$output" "$def")

  printf '\n==== %s -> %s\n' "$name" "$output"
  printf '  %s\n' "$@"
  if [ "$DRY_RUN" -eq 1 ]; then
    printf 'Would execute:\n '
    printf ' %q' "${cmd[@]}"
    printf '\n'
    return 0
  fi
  "${cmd[@]}"
  [ "$USE_SUDO" -eq 0 ] || sudo chown "$(id -u):$(id -g)" "$output"
  echo "Built ${output}"
}

if [ "$WANT_ROOT" -eq 1 ]; then
  run_build root "$ROOT_SIF" "$ROOT_DEF" \
    "UBUNTU_VERSION=${UBUNTU_VERSION}" \
    "ROOT_VERSION=${ROOT_VERSION}" \
    "ROOT_BIN=${ROOT_BIN}"
fi

if [ "$WANT_ARTEMIS" -eq 1 ]; then
  [ "$DRY_RUN" -eq 1 ] || check_root_base
  run_build artemis "$ARTEMIS_SIF" "$ARTEMIS_DEF" \
    "BASE_BOOTSTRAP=${ROOT_BOOTSTRAP}" \
    "BASE_IMAGE=${ROOT_FROM}" \
    "UBUNTU_VERSION=${UBUNTU_VERSION}" \
    "ROOT_VERSION=${ROOT_VERSION}" \
    "YAML_CPP_VERSION=${YAML_CPP_VERSION}" \
    "ARTEMIS_REF=${ARTEMIS_REF}" \
    "ARTEMIS_DATE=${ARTEMIS_DATE}"
fi

if [ "$WANT_ACTS" -eq 1 ]; then
  [ "$DRY_RUN" -eq 1 ] || check_artemis_base
  run_build acts "$ACTS_SIF" "$ACTS_DEF" \
    "BASE_BOOTSTRAP=localimage" \
    "BASE_IMAGE=${BASE}" \
    "ACTS_VERSION=${ACTS_VERSION}"
fi

if [ "$WANT_G4" -eq 1 ]; then
  [ "$DRY_RUN" -eq 1 ] || check_artemis_base
  run_build g4 "$G4_SIF" "$G4_DEF" \
    "BASE_BOOTSTRAP=localimage" \
    "BASE_IMAGE=${BASE}" \
    "GEANT4_VERSION=${GEANT4_VERSION}"
fi

# The git tag is the image tag; publish.yml builds and pushes on it.
if [ "$DRY_RUN" -eq 0 ]; then
  echo
  echo "To publish, tag the repo and push (see .github/workflows/publish.yml):"
  if [ "$WANT_ROOT" -eq 1 ]; then
    echo "  root_apptainer:         git tag ${ROOT_TAG} && git push origin ${ROOT_TAG}"
  fi
  if [ "$WANT_ARTEMIS" -eq 1 ]; then
    echo "  artemis + all variants: git tag ${ARTEMIS_TAG} && git push origin ${ARTEMIS_TAG}"
  else
    [ "$WANT_ACTS" -eq 0 ] || echo "  acts only:              git tag ${ACTS_TAG} && git push origin ${ACTS_TAG}"
    [ "$WANT_G4" -eq 0 ]   || echo "  g4 only:                git tag ${G4_TAG} && git push origin ${G4_TAG}"
  fi
fi
