#! /bin/bash
#
# Package the theme into release tarballs under the release directory.
#
# Usage: ./make-release.sh [-o DIR] [-n NAME] [COLOR...]
#
# With no COLOR arguments every variant is packaged. Colors can also be chosen
# with the THEME_VARIANTS environment variable (comma or space separated), e.g.
#   THEME_VARIANTS="ruby,jade" ./make-release.sh
#
# The theme directories are only staged inside the release directory while the
# tarballs are built; they are removed again on exit, whether packaging
# succeeds or fails, so a failed run never leaves a half-finished release.

set -o pipefail

THEME_DIR=$(cd "$(dirname "${0}")" && pwd)
REPO_DIR=$(cd "${THEME_DIR}/.." && pwd)

RELEASE_DIR="${RELEASE_DIR:-${THEME_DIR}}"
THEME_NAME="${THEME_NAME:-Vimix}"

COLOR_VARIANTS=("standard" "amber" "amethyst" "axinite" "beryl" "doder" "ruby" "jade" "black" "white")

function usage {
  printf "%s\n" "Usage: $0 [OPTIONS...] [COLOR VARIANTS...]"
  printf "\n%s\n" "OPTIONS:"
  printf "  %-12s%s\n" "-o DIR" "Write the tarballs to DIR (Default: ${THEME_DIR})"
  printf "  %-12s%s\n" "-n NAME" "Theme name (Default: ${THEME_NAME})"
  printf "  %-12s%s\n" "-h" "Show this help"
  printf "\n%s\n" "COLOR VARIANTS:"
  printf "  %s\n" "${COLOR_VARIANTS[*]}"
  printf "\n  %s\n" "By default, all color variants are packaged."
}

function die {
  printf "ERROR: %s\n" "${*}" >&2
  exit 1
}

# Directory name of a theme variant, matching install.sh.
function theme_dir {
  if [[ "${1}" == "standard" ]]; then
    printf "%s" "${THEME_NAME}"
  else
    printf "%s-%s" "${THEME_NAME}" "${1}"
  fi
}

colors=("${COLOR_VARIANTS[@]}")
if [[ -n "${THEME_VARIANTS:-}" ]]; then
  read -r -a colors <<< "${THEME_VARIANTS//,/ }"
fi

declare -a cli_colors=()
while [[ $# -gt 0 ]]; do
  case "${1}" in
    -o)
      [[ -n "${2:-}" ]] || die "Option '-o' requires a directory."
      RELEASE_DIR="${2%/}"
      shift
      ;;
    -n)
      [[ -n "${2:-}" ]] || die "Option '-n' requires a name."
      THEME_NAME="${2}"
      shift
      ;;
    -h)
      usage
      exit 0
      ;;
    --)
      shift
      cli_colors+=("$@")
      break
      ;;
    -*)
      die "Unrecognized option '${1}'. Try '$0 -h' for more information."
      ;;
    *)
      cli_colors+=("${1}")
      ;;
  esac

  shift
done

if [[ ${#cli_colors[@]} -gt 0 ]]; then
  colors=("${cli_colors[@]}")
fi

# Normalize the selection (case-insensitive, no duplicates) and reject typos
# up front instead of packaging a partial set.
declare -a selected=()
for color in "${colors[@]}"; do
  color="${color,,}"
  [[ -n "${color}" ]] || continue
  if [[ " ${COLOR_VARIANTS[*]} " != *" ${color} "* ]]; then
    die "Unrecognized color variant '${color}'."
  fi
  if [[ " ${selected[*]:-} " == *" ${color} "* ]]; then
    continue
  fi
  selected+=("${color}")
done

[[ ${#selected[@]} -gt 0 ]] || die "No color variants selected."

[[ -f "${REPO_DIR}/install.sh" ]] || die "install.sh not found in '${REPO_DIR}'."

if [[ ! -d "${RELEASE_DIR}" ]]; then
  mkdir -p "${RELEASE_DIR}" || die "Cannot create release directory '${RELEASE_DIR}'."
fi
[[ -w "${RELEASE_DIR}" ]] || die "Release directory '${RELEASE_DIR}' is not writable."

STAGE=$(mktemp -d "${RELEASE_DIR}/.make-release.XXXXXX") ||
  die "Cannot create a staging directory in '${RELEASE_DIR}'."

# Remove the staged tarballs and the installed theme directories on every exit
# path, so an aborted run leaves neither partial artifacts nor stray themes.
function cleanup {
  local color dir

  for color in "${selected[@]}"; do
    dir="$(theme_dir "${color}")"
    if [[ -n "${RELEASE_DIR}" && -n "${dir}" ]]; then
      rm -rf "${RELEASE_DIR}/${dir}" "${RELEASE_DIR}/${dir}-dark"
    fi
  done

  if [[ -n "${STAGE:-}" ]]; then
    rm -rf -- "${STAGE}"
  fi
}
trap cleanup EXIT

printf "Installing '%s' (%s) into '%s'...\n" "${THEME_NAME}" "${selected[*]}" "${RELEASE_DIR}"

bash "${REPO_DIR}/install.sh" -d "${RELEASE_DIR}" -n "${THEME_NAME}" "${selected[@]}" ||
  die "install.sh failed; no release was produced."

# Build every tarball in the staging directory first: a failure here discards
# the whole run instead of publishing a subset of the release.
declare -a packaged=()
for color in "${selected[@]}"; do
  dir="$(theme_dir "${color}")"

  if [[ ! -d "${RELEASE_DIR}/${dir}" || ! -d "${RELEASE_DIR}/${dir}-dark" ]]; then
    die "install.sh did not create '${RELEASE_DIR}/${dir}' and '${dir}-dark'."
  fi

  printf "Packaging '%s.tar.xz'...\n" "${dir}"
  tar -Jcf "${STAGE}/${dir}.tar.xz" -C "${RELEASE_DIR}" "${dir}" "${dir}-dark" ||
    die "Failed to package '${dir}'."

  packaged+=("${dir}")
done

# Everything was packaged, so publish the tarballs in one go.
for dir in "${packaged[@]}"; do
  mv -f "${STAGE}/${dir}.tar.xz" "${RELEASE_DIR}/${dir}.tar.xz" ||
    die "Cannot write '${RELEASE_DIR}/${dir}.tar.xz'."
done

# The doder variant is published with a leading '01-' so it sorts first. Skip
# the rename cleanly when doder was not part of this run rather than failing
# with a missing-file error.
if [[ " ${selected[*]} " == *" doder "* ]]; then
  mv -f "${RELEASE_DIR}/${THEME_NAME}-doder.tar.xz" "${RELEASE_DIR}/01-${THEME_NAME}-doder.tar.xz" ||
    die "Cannot rename '${THEME_NAME}-doder.tar.xz' to '01-${THEME_NAME}-doder.tar.xz'."
else
  printf "Skipping '01-%s-doder.tar.xz': doder was not selected.\n" "${THEME_NAME}"
fi

printf "Release written to '%s':\n" "${RELEASE_DIR}"
for dir in "${packaged[@]}"; do
  if [[ "${dir}" == "${THEME_NAME}-doder" ]]; then
    printf "  %s\n" "01-${dir}.tar.xz"
  else
    printf "  %s\n" "${dir}.tar.xz"
  fi
done
