#!/bin/bash

# Resolve the default destination directory without ever leaving it empty,
# otherwise a missing HOME would make the script install into "/".
if [[ ${EUID} -eq 0 ]]; then
  DEST_DIR="/usr/share/icons"
elif [[ -n "${XDG_DATA_HOME:-}" ]]; then
  DEST_DIR="${XDG_DATA_HOME}/icons"
elif [[ -n "${HOME:-}" ]]; then
  DEST_DIR="${HOME}/.local/share/icons"
else
  printf "ERROR: Neither HOME nor XDG_DATA_HOME is set; use -d DIR to choose a destination.\n" >&2
  exit 1
fi

# Preserve the filesystem root when normalizing a trailing slash.
while [[ "${DEST_DIR}" != "/" && "${DEST_DIR}" == */ ]]; do
  DEST_DIR="${DEST_DIR%/}"
done

declare SRC_DIR
SRC_DIR=$(cd "$(dirname "${0}")" && pwd)

declare -r COLOR_VARIANTS=("standard" "amber" "amethyst" "axinite" "beryl" "doder" "ruby" "jade" "black" "white")
declare -r BRIGHT_VARIANTS=("" "dark")

_CACHE_NOTE_SHOWN=""

function usage {
  printf "%s\n" "Usage: $0 [OPTIONS...] [COLOR VARIANTS...]"
  printf "\n%s\n" "OPTIONS:"
  printf "  %-25s%s\n" "-a" "Install all color folder versions"
  printf "  %-25s%s\n" "-d DIR" "Specify theme destination directory (Default: ${DEST_DIR})"
  printf "  %-25s%s\n" "-n NAME" "Specify theme name (Default: Vimix)"
  printf "  %-25s%s\n" "-h" "Show this help"
  printf "\n%s\n" "COLOR VARIANTS:"
  printf "  %-25s%s\n" "standard" "Standard color folder version"
  printf "  %-25s%s\n" "amber" "Orange color folder version"
  printf "  %-25s%s\n" "amethyst" "Purple color folder version"
  printf "  %-25s%s\n" "axinite" "Brown color folder version"
  printf "  %-25s%s\n" "beryl" "Teal color folder version"
  printf "  %-25s%s\n" "doder" "Blue color folder version"
  printf "  %-25s%s\n" "ruby" "Red color folder version"
  printf "  %-25s%s\n" "jade" "Green color folder version"
  printf "  %-25s%s\n" "black" "Black color folder version"
  printf "  %-25s%s\n" "white" "White color folder version"
  printf "\n  %s\n" "By default, only the standard one is selected."
}

# In-place substitution that works with both GNU sed (Linux) and BSD sed
# (macOS), where "sed -i" requires a backup suffix argument. Non-existent
# files are skipped so an unmatched glob cannot make sed fail.
function replace_in_files {
  local -r expression="${1}"
  shift

  local -a targets=()
  local file tmp
  for file in "$@"; do
    [[ -f "${file}" ]] && targets+=("${file}")
  done

  [[ ${#targets[@]} -gt 0 ]] || return 0

  if sed --version >/dev/null 2>&1; then
    sed -i "${expression}" "${targets[@]}"
    return
  fi

  for file in "${targets[@]}"; do
    tmp=$(mktemp) || return 1
    if sed "${expression}" "${file}" > "${tmp}"; then
      cat "${tmp}" > "${file}"
    else
      rm -f "${tmp}"
      return 1
    fi
    rm -f "${tmp}"
  done
}

# Create a relative symlink, falling back to an absolute one on platforms
# whose ln does not implement -r (for example macOS).
function link_relative {
  local -r target="${1}"
  local -r linkname="${2}"

  if ln -sr "${target}" "${linkname}" 2>/dev/null; then
    return 0
  fi

  if [[ ! -e "${target}" ]]; then
    printf "  -> Warning: cannot link '%s': '%s' is missing.\n" "${linkname}" "${target}" >&2
    return 1
  fi

  ln -s "${target}" "${linkname}"
}

function update_icon_cache {
  local -r THEME_DIR="${1}"

  if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    # A missing cache is not fatal: some icon themes have no index.theme
    # entries to cache, and gtk-update-icon-cache may refuse on old dirs.
    gtk-update-icon-cache "${THEME_DIR}" >/dev/null 2>&1 ||
      printf "  -> Warning: could not update the icon cache for '%s'.\n" "${THEME_DIR}" >&2
  elif [[ -z "${_CACHE_NOTE_SHOWN}" ]]; then
    _CACHE_NOTE_SHOWN="1"
    printf "  -> Note: gtk-update-icon-cache not found; skipping the icon cache update.\n"
  fi
}

function install_folder_colors {
    echo "Copying available folder color variants..."
    local THEME_DIR="${1}"

    declare -A COLOR_MAP
    COLOR_MAP=(
        ["amber"]="orange"
        ["amethyst"]="violet"
        ["axinite"]="brown"
        ["beryl"]="cyan"
        ["doder"]="blue"
        ["jade"]="green"
        ["ruby"]="red"
        ["black"]="grey"
        ["white"]="white"
    )

    for color_variant in "${!COLOR_MAP[@]}"; do
        local src_file="${SRC_DIR}/src/colors/color-${color_variant}/default-folder.svg"

        if [[ -f "${src_file}" ]]; then
            for dolphin_color_name in ${COLOR_MAP[${color_variant}]}; do
                local dest_file="${THEME_DIR}/scalable/places/folder-${dolphin_color_name}.svg"
                cp -f "${src_file}" "${dest_file}"
            done
        else
            echo "  -> Warning: Source file not found for ${color_variant}: ${src_file}"
        fi
    done
}

# Build the directory name of a theme variant.
#   theme_name COLOR BRIGHT [COLOR_CASE]
# COLOR_CASE is "lower" (default) or "capital"; released versions of this
# theme used capitalized directory names such as Vimix-Amber-dark.
function theme_name {
  local -r color="${1}"
  local -r bright="${2}"
  local -r color_case="${3:-lower}"

  local colorprefix=""
  if [[ "${color}" != "standard" ]]; then
    local variant="${color}"
    if [[ "${color_case}" == "capital" ]]; then
      variant="${color^}"
    fi
    colorprefix="-${variant}"
  fi

  printf "%s%s%s" "${NAME}" "${colorprefix}" "${bright:+-$bright}"
}

function install_theme {
  case "$1" in
    standard)
      local -r theme_color='#f4be70'
      ;;
    amber)
      local -r theme_color='#f89406'
      ;;
    amethyst)
      local -r theme_color='#ab47bc'
      ;;
    axinite)
      local -r theme_color='#8b6039'
      ;;
    beryl)
      local -r theme_color='#2eb398'
      ;;
    black)
      local -r theme_color='#686868'
      ;;
    doder)
      local -r theme_color='#4285f4'
      ;;
    jade)
      local -r theme_color='#86be43'
      ;;
    ruby)
      local -r theme_color='#f0544c'
      ;;
    white)
      local -r theme_color='#808080'
      ;;
    *)
      printf "ERROR: Unknown color variant '%s'.\n" "$1" >&2
      return 1
      ;;
  esac

  local -r brightprefix="${2:+-$2}"

  local -r THEME_NAME="$(theme_name "${1}" "${2}")"
  local -r THEME_DIR="${DEST_DIR}/${THEME_NAME}"

  if [[ -d "${THEME_DIR}" ]]; then
    rm -rf "${THEME_DIR}"
  fi

  echo "Installing '${THEME_NAME}'..."

  install -d "${THEME_DIR}"

  install -m644 "${SRC_DIR}/src/index.theme" "${THEME_DIR}"

  # Update the name in index.theme
  replace_in_files "s|%NAME%|${THEME_NAME}|g" "${THEME_DIR}/index.theme"

  if [[ -z "${brightprefix}" ]]; then
    cp -r "${SRC_DIR}"/src/{16,22,24,32,scalable,symbolic} "${THEME_DIR}"
    replace_in_files "s|#5294e2|${theme_color}|g" "${THEME_DIR}"/16/places/*
    replace_in_files "s|#f4be70|${theme_color}|g" "${THEME_DIR}"/scalable/{apps,places}/*
    if [[ "${1}" == 'white' ]]; then
      cp -r "${SRC_DIR}"/src/colors/color-"${1}"/*.svg "${THEME_DIR}"/scalable/places
    fi
    cp -r "${SRC_DIR}"/links/{16,22,24,32,scalable,symbolic} "${THEME_DIR}"
  else
    local -r STD_THEME_DIR="${THEME_DIR%-dark}"

    install -d "${THEME_DIR}"/{16,22,24}

    cp -r "${SRC_DIR}"/src/16/{actions,devices,places} "${THEME_DIR}/16"
    cp -r "${SRC_DIR}"/src/22/{actions,devices,places} "${THEME_DIR}/22"
    cp -r "${SRC_DIR}"/src/24/{actions,devices,places} "${THEME_DIR}/24"

    # Change icon color for dark theme
    replace_in_files "s|#565656|#aaaaaa|g" "${THEME_DIR}"/{16,22,24}/actions/*
    replace_in_files "s|#727272|#aaaaaa|g" "${THEME_DIR}"/{16,22,24}/{places,devices}/*
    replace_in_files "s|#5294e2|${theme_color}|g" "${THEME_DIR}"/16/places/*

    cp -r "${SRC_DIR}"/links/16/{actions,devices,places} "${THEME_DIR}/16"
    cp -r "${SRC_DIR}"/links/22/{actions,devices,places} "${THEME_DIR}/22"
    cp -r "${SRC_DIR}"/links/24/{actions,devices,places} "${THEME_DIR}/24"

    # Link the common icons
    if [[ ! -d "${STD_THEME_DIR}" ]]; then
      printf "  -> Warning: '%s' is missing; the dark theme will only have its own icons.\n" "${STD_THEME_DIR}" >&2
    else
      link_relative "${STD_THEME_DIR}/scalable" "${THEME_DIR}/scalable"
      link_relative "${STD_THEME_DIR}/symbolic" "${THEME_DIR}/symbolic"
      link_relative "${STD_THEME_DIR}/32" "${THEME_DIR}/32"
      link_relative "${STD_THEME_DIR}/16/mimetypes" "${THEME_DIR}/16/mimetypes"
      link_relative "${STD_THEME_DIR}/16/panel" "${THEME_DIR}/16/panel"
      link_relative "${STD_THEME_DIR}/16/status" "${THEME_DIR}/16/status"
      link_relative "${STD_THEME_DIR}/22/categories" "${THEME_DIR}/22/categories"
      link_relative "${STD_THEME_DIR}/22/emblems" "${THEME_DIR}/22/emblems"
      link_relative "${STD_THEME_DIR}/22/mimetypes" "${THEME_DIR}/22/mimetypes"
      link_relative "${STD_THEME_DIR}/22/panel" "${THEME_DIR}/22/panel"
      link_relative "${STD_THEME_DIR}/24/animations" "${THEME_DIR}/24/animations"
      link_relative "${STD_THEME_DIR}/24/panel" "${THEME_DIR}/24/panel"
    fi
  fi

  link_relative "${THEME_DIR}/16" "${THEME_DIR}/16@2x"
  link_relative "${THEME_DIR}/22" "${THEME_DIR}/22@2x"
  link_relative "${THEME_DIR}/24" "${THEME_DIR}/24@2x"
  link_relative "${THEME_DIR}/32" "${THEME_DIR}/32@2x"
  link_relative "${THEME_DIR}/scalable" "${THEME_DIR}/scalable@2x"

#  install_folder_colors "${THEME_DIR}"

  local -r CURSORS_SRC="${SRC_DIR}/src/cursors/dist${brightprefix}"
  if [[ -d "${CURSORS_SRC}" ]]; then
    cp -r "${CURSORS_SRC}" "${THEME_DIR}/cursors"
  else
    printf "  -> Warning: no cursor theme at '%s'; run src/cursors/build.sh to generate it. Skipping cursors.\n" "${CURSORS_SRC}" >&2
  fi

  update_icon_cache "${THEME_DIR}"
}

# Remove the theme directories this run is about to create, including their
# legacy capitalized spellings. Only the selected variants are touched, so
# installing a single color never removes the user's other installed variants.
function clean_old_theme {
  local color bright theme_dir

  for color in "${colors[@]:-standard}"; do
    for bright in "${BRIGHT_VARIANTS[@]}"; do
      for theme_dir in \
        "${DEST_DIR}/$(theme_name "${color}" "${bright}")" \
        "${DEST_DIR}/$(theme_name "${color}" "${bright}" capital)"; do
        if [[ -n "${theme_dir}" && "${theme_dir}" != "${DEST_DIR}/" ]]; then
          rm -rf "${theme_dir}"
        fi
      done
    done
  done
}

# Extract the value of an option that takes an argument, refusing empty values
# so that "-d" alone cannot fall back to "/" as the destination.
function option_value {
  local -r option="${1}"

  if [[ $# -lt 2 || -z "${2}" ]]; then
    printf "ERROR: Option '%s' requires an argument.\n" "${option}" >&2
    printf "Try '%s -h' for more information.\n" "${0}" >&2
    exit 1
  fi
}

while [[ $# -gt 0 ]]; do
  if [[ "${1}" = "-a" ]]; then
    colors=("${COLOR_VARIANTS[@]}")
  elif [[ "${1}" = "-d" ]]; then
    option_value "$@"
    DEST_DIR="${2}"
    while [[ "${DEST_DIR}" != "/" && "${DEST_DIR}" == */ ]]; do
      DEST_DIR="${DEST_DIR%/}"
    done
    shift
  elif [[ "${1}" = "-n" ]]; then
    option_value "$@"
    NAME="${2}"
    shift
  elif [[ "${1}" = "-h" ]]; then
    usage
    exit 0
  else
    # Color variants are matched case-insensitively, since the README used to
    # document them with a leading capital (Amber, Ruby, ...).
    color_arg="${1,,}"
    # If the argument is a color variant, append it to the colors to be
    # installed, without installing the same variant twice.
    if [[ " ${COLOR_VARIANTS[*]} " = *" ${color_arg} "* ]]; then
      if [[ " ${colors[*]:-} " != *" ${color_arg} "* ]]; then
        colors+=("${color_arg}")
      fi
    else
      echo "ERROR: Unrecognized installation option '${1}'."
      echo "Try '$0 -h' for more information."
      exit 1
    fi
  fi

  shift
done

# Default name is 'Vimix'
: "${NAME:=Vimix}"

# Fail early with a clear message instead of emitting a cascade of install/cp
# errors when the destination cannot be created or written to.
if [[ ! -d "${DEST_DIR}" ]]; then
  if ! mkdir -p "${DEST_DIR}" 2>/dev/null; then
    printf "ERROR: Cannot create destination directory '%s'. Re-run with sudo or use -d DIR.\n" "${DEST_DIR}" >&2
    exit 1
  fi
fi

if [[ ! -w "${DEST_DIR}" ]]; then
  printf "ERROR: Destination directory '%s' is not writable. Re-run with sudo or use -d DIR.\n" "${DEST_DIR}" >&2
  exit 1
fi

clean_old_theme

# By default, only the standard color variant is selected
for color in "${colors[@]:-standard}"; do
  for bright in "${BRIGHT_VARIANTS[@]}"; do
    install_theme "${color}" "${bright}"
  done
done

# EOF
