#!/usr/bin/env bash
#
# Install and uninstall basheple and manage its Bash startup configuration.
# Copyright (c) 2026 Elias Riedling, MIT License
#
# Install:   curl -fsSL https://raw.githubusercontent.com/Lai-es/basheple/main/install.sh | bash
# Uninstall: curl -fsSL https://raw.githubusercontent.com/Lai-es/basheple/install.sh | bash -s -- uninstall

set -euo pipefail

REPO="Lai-es/basheple"
INSTALL_DIR="$HOME/.local/share/basheple"
LEGACY_INSTALL_DIR="$HOME/.local/share/bash-styling"
FUNCS_FILE="$INSTALL_DIR/functions.sh"
BOX_FILE="$INSTALL_DIR/success-box"
BASHRC="$HOME/.bashrc"

BACKUP_MSG="Making backup of $BASHRC"

MARKER_START="# >>> basheple >>>"
MARKER_END="# <<< basheple <<<"
LEGACY_MARKER_START="# >>> bash-styling >>>"
LEGACY_MARKER_END="# <<< bash-styling <<<"
CONDA_MARKER_START="# >>> conda initialize >>>"
CONDA_MARKER_END="# <<< conda initialize <<<"
MAMBA_MARKER_START="# >>> mamba initialize >>>"
MAMBA_MARKER_END="# <<< mamba initialize <<<"
CONDA_BACKUP="$INSTALL_DIR/conda-init.bashrc"
MAMBA_BACKUP="$INSTALL_DIR/mamba-init.bashrc"

#######################################
# Print an error message and terminate the installer.
# Globals:
#   None
# Arguments:
#   Error message.
# Outputs:
#   Writes the message to stderr.
# Returns:
#   Does not return; exits with status 1.
#######################################
err() {
  echo "Error: $*" >&2
  exit 1
}

#######################################
# Resolve the latest published basheple release tag.
# Globals:
#   REPO
# Arguments:
#   None
# Outputs:
#   Writes the release tag to stdout.
# Returns:
#   0 on success; calls err if the release cannot be resolved.
#######################################
get_latest_version() {
    local url final_url version
    url="https://github.com/${REPO}/releases/latest"
    if command -v curl >/dev/null 2>&1; then
        final_url="$(curl -sSfIL -o /dev/null -w '%{url_effective}' "$url" 2>/dev/null || true)"
    elif command -v wget >/dev/null 2>&1; then
        final_url="$(wget --max-redirect=0 --server-response -O /dev/null "$url" 2>&1 | grep -i 'location:' | head -1 || true)"
    else
        err "Neither curl nor wget is available. Please install one and retry."
    fi
    version="$(printf '%s' "$final_url" | sed 's|.*/||' | cut -d' ' -f1 | tr -d '\r\n')"
    [ -n "$version" ] || err "Could not determine latest version from GitHub Release redirect."
    echo "$version"
}

#######################################
# Remove one marker-delimited block from the user's Bash configuration.
# Globals:
#   BASHRC
# Arguments:
#   Start marker, then end marker.
# Outputs:
#   None
# Returns:
#   Status of the sed command when a block is found; otherwise 0.
#######################################
remove_block_range() {
  local start=$1 end=$2
  if grep -qF "$start" "$BASHRC" 2>/dev/null; then
    # NOTE: macOS/BSD sed wants `-i ''`, GNU sed wants `-i`.
    sed -i.bak "/$start/,/$end/d" "$BASHRC"
  fi
}

#######################################
# Remove current and legacy basheple source blocks from .bashrc.
# Globals:
#   MARKER_START, MARKER_END
#   LEGACY_MARKER_START, LEGACY_MARKER_END
# Arguments:
#   None
# Outputs:
#   None
# Returns:
#   Status of the last block-removal operation.
#######################################
remove_block() {
  remove_block_range "$MARKER_START" "$MARKER_END"
  remove_block_range "$LEGACY_MARKER_START" "$LEGACY_MARKER_END"
}

#######################################
# Move a previous install into the new path while keeping old sources usable.
# Globals:
#   LEGACY_INSTALL_DIR, INSTALL_DIR
# Arguments:
#   None
# Outputs:
#   None
# Returns:
#   0 if migration is unnecessary or succeeds; err exits on a path collision.
#######################################
migrate_legacy_install_dir() {
  if [[ -L "$LEGACY_INSTALL_DIR" && "$(readlink "$LEGACY_INSTALL_DIR")" == "$INSTALL_DIR" ]]; then
    return 0
  fi
  if [[ -e "$LEGACY_INSTALL_DIR" ]]; then
    [[ ! -e "$INSTALL_DIR" ]] || err "Both $LEGACY_INSTALL_DIR and $INSTALL_DIR exist; refusing to merge them."
    mv "$LEGACY_INSTALL_DIR" "$INSTALL_DIR"
    ln -s "$INSTALL_DIR" "$LEGACY_INSTALL_DIR"
  fi
}

#######################################
# Save and remove a Conda or Mamba initialization block.
# Globals:
#   BASHRC
# Arguments:
#   Start marker, end marker, backup path, and optional save flag.
# Outputs:
#   None
# Returns:
#   0 on success; err exits if the markers are malformed or editing fails.
#######################################
manage_init_block() {
  local start=$1 end=$2 backup=$3 save_block=${4:-true}
  local tmp backup_tmp=""

  [[ -f "$BASHRC" ]] || return 0
  if ! grep -Fqx "$start" "$BASHRC"; then
    grep -Fqx "$end" "$BASHRC" && err "Found an unmatched $end marker in $BASHRC."
    return 0
  fi
  grep -Fqx "$end" "$BASHRC" || err "Found an unmatched $start marker in $BASHRC."

  tmp="$(mktemp "${BASHRC}.tmp.XXXXXX")"
  cp -p "$BASHRC" "$tmp"
  if [[ "$save_block" == true ]]; then
    backup_tmp="$(mktemp "$INSTALL_DIR/.init-backup.XXXXXX")"
  fi

  if ! awk -v start="$start" -v end="$end" -v save="$([[ -n "$backup_tmp" ]] && echo true || echo false)" -v backup="$backup_tmp" '
    $0 == start {
      if (inside) invalid = 1
      inside = 1
      if (save == "true") print >> backup
      next
    }
    inside {
      if (save == "true") print >> backup
      if ($0 == end) inside = 0
      next
    }
    $0 == end { invalid = 1; next }
    { print }
    END { if (inside || invalid) exit 1 }
  ' "$BASHRC" > "$tmp"; then
    rm -f "$tmp" "$backup_tmp"
    err "Could not safely process the $start block in $BASHRC."
  fi

  if [[ -n "$backup_tmp" ]]; then
    if [[ -s "$backup_tmp" ]]; then
      mv "$backup_tmp" "$backup"
    else
      rm -f "$backup_tmp"
    fi
  fi
  mv "$tmp" "$BASHRC"
}

#######################################
# Restore a saved Conda or Mamba block before the basheple source block.
# Globals:
#   BASHRC, MARKER_START
# Arguments:
#   Start marker, end marker, and backup path.
# Outputs:
#   None
# Returns:
#   0 on success; err exits if restoring the block fails.
#######################################
restore_init_block() {
  local start=$1 end=$2 backup=$3 tmp

  [[ -f "$backup" ]] || return 0
  manage_init_block "$start" "$end" "$backup" false
  tmp="$(mktemp "${BASHRC}.tmp.XXXXXX")"
  cp -p "$BASHRC" "$tmp"
  if ! awk -v backup="$backup" -v marker="$MARKER_START" '
    function restore_block(    line) {
      while ((getline line < backup) > 0) print line
      close(backup)
      print ""
      inserted = 1
    }
    !inserted && $0 == marker { restore_block() }
    { print }
    END { if (!inserted) restore_block() }
  ' "$BASHRC" > "$tmp"; then
    rm -f "$tmp"
    err "Could not restore the saved $start block to $BASHRC."
  fi
  mv "$tmp" "$BASHRC"
}

#######################################
# Record the Conda prefix referenced by saved initialization blocks.
# Globals:
#   MAMBA_BACKUP, CONDA_BACKUP, INSTALL_DIR
# Arguments:
#   None
# Outputs:
#   None
# Returns:
#   0 whether or not a usable prefix is found.
#######################################
save_conda_prefix() {
  local executable prefix

  if [[ -f "$MAMBA_BACKUP" ]]; then
    executable="$(sed -nE "s/.*MAMBA_EXE=['\"]([^'\"]+)['\"].*/\1/p" "$MAMBA_BACKUP" | head -n1)"
  fi
  if [[ -z "${executable:-}" && -f "$CONDA_BACKUP" ]]; then
    executable="$(sed -nE "s/.*['\"]([^'\"]+\/bin\/conda)['\"].*/\1/p" "$CONDA_BACKUP" | head -n1)"
  fi

  case "${executable:-}" in
    */bin/mamba) prefix=${executable%/bin/mamba} ;;
    */bin/conda) prefix=${executable%/bin/conda} ;;
    *) return 0 ;;
  esac

  if [[ -f "$prefix/etc/profile.d/conda.sh" ]]; then
    printf '%s\n' "$prefix" > "$INSTALL_DIR/conda-prefix"
  fi
}

#######################################
# Download basheple and install its managed .bashrc source block.
# Globals:
#   REPO, INSTALL_DIR, FUNCS_FILE, BOX_FILE, BASHRC
#   BACKUP_MSG, marker constants, and Conda/Mamba backup paths.
# Arguments:
#   None
# Outputs:
#   Prints installation status; download and shell commands may emit errors.
# Returns:
#   0 on success; exits on a failed download or configuration update.
#######################################
do_install() {
  local version repo_raw funcs_url box_url
  version="$(get_latest_version)"
  repo_raw="https://raw.githubusercontent.com/${REPO}/${version}"
  funcs_url="${repo_raw}/lib/functions.sh"
  box_url="${repo_raw}/lib/success-box"

  migrate_legacy_install_dir
  mkdir -p "$INSTALL_DIR"
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL "$funcs_url" -o "$FUNCS_FILE"
    curl -fsSL "$box_url" -o "$BOX_FILE"
  elif command -v wget >/dev/null 2>&1; then
    wget -qO "$FUNCS_FILE" "$funcs_url"
    wget -qO "$BOX_FILE" "$box_url"
  else
    err "Neither curl nor wget is available. Please install one and retry."
  fi
  echo "$BACKUP_MSG"
  if [[ -f "$BASHRC" ]]; then
    cp "$BASHRC" "$BASHRC.bak.$(date +%s)"
  else
    touch "$BASHRC" #make bashrc if not yet existing
  fi
  remove_block
  manage_init_block "$CONDA_MARKER_START" "$CONDA_MARKER_END" "$CONDA_BACKUP"
  manage_init_block "$MAMBA_MARKER_START" "$MAMBA_MARKER_END" "$MAMBA_BACKUP"
  save_conda_prefix

  {
    echo ""
    echo "$MARKER_START"
    echo "# GitHub-repo: $REPO $version"
    echo "# To skip the startup package check, source the library with -q or --quit"
    echo "# To skip the startup fortune-cow, source the library with --no-cow"
    echo "source \"$FUNCS_FILE\""
    echo "$MARKER_END"
  } >> "$BASHRC"

  if [[ -L "$LEGACY_INSTALL_DIR" && "$(readlink "$LEGACY_INSTALL_DIR")" == "$INSTALL_DIR" ]]; then
    rm "$LEGACY_INSTALL_DIR"
  fi
  echo "Installed $version. Source $BASHRC for changes to take effect"
}

#######################################
# Restore saved initialization blocks and remove basheple's installed files.
# Globals:
#   BASHRC, BACKUP_MSG, marker constants, backup paths, INSTALL_DIR
# Arguments:
#   None
# Outputs:
#   Prints uninstall status.
# Returns:
#   0 on success; exits if restoring or removing files fails.
#######################################
do_uninstall() {
  echo "$BACKUP_MSG"
  cp "$BASHRC" "$BASHRC.bak.$(date +%s)"
  restore_init_block "$CONDA_MARKER_START" "$CONDA_MARKER_END" "$CONDA_BACKUP"
  restore_init_block "$MAMBA_MARKER_START" "$MAMBA_MARKER_END" "$MAMBA_BACKUP"
  remove_block
  rm -rf "$INSTALL_DIR"
  echo "Uninstalled. Restart your shell to fully clear it."
}

case "${1:-install}" in
  install)   do_install ;;
  uninstall) do_uninstall ;;
  *) err "Usage: install.sh [install|uninstall]" ;;
esac
