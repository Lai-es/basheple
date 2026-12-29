# basheple Bash startup styling, helper functions, and lazy Conda/Mamba hooks.
# Copyright (c) 2026 Elias Riedling, MIT License

# If not running interactively, don't do anything
[[ $- != *i* ]] && return

# COLORS
BLUE='\033[1;34m'
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[93m'
RESET_COLOR='\033[0m'

SCRIPTNAME=$(basename "$0")

# =========================== Update packages ======================================
BASHEPLE_REPO="${BASHEPLE_REPO:-Lai-es/basheple}"
BASHEPLE_INSTALL_DIR="${BASHEPLE_INSTALL_DIR:-$HOME/.local/share/basheple}"
BASHEPLE_STARTUP_COUNT_FILE="$BASHEPLE_INSTALL_DIR/startup-count"

#######################################
# Check whether a source option appears in the supplied arguments.
# Globals:
#   None
# Arguments:
#   Option to find, followed by the arguments to inspect.
# Outputs:
#   None
# Returns:
#   0 if the option is present; 1 otherwise.
#######################################
has_source_option() {
    local option argument

    option=$1
    shift
    for argument in "$@"; do
        [[ "$argument" == "$option" ]] && return 0
    done
    return 1
}

#######################################
# Set availability flags for the optional commands used by basheple.
# Globals:
#   Sets LOLCAT_AVAILABLE, FIGLET_AVAILABLE, BOXES_AVAILABLE,
#   FORTUNE_AVAILABLE, COWSAY_AVAILABLE, EZA_AVAILABLE, TPUT_AVAILABLE,
#   and ZOXIDE_AVAILABLE.
# Arguments:
#   None
# Outputs:
#   None
# Returns:
#   0 after checking all commands.
#######################################
search_installed_packages() {
    local package command_name variable_name

    for package in lolcat figlet boxes fortune cowsay eza tput zoxide; do
        command_name="$package"
        variable_name="${package^^}_AVAILABLE"

        if command -v "$command_name" >/dev/null 2>&1; then
            printf -v "$variable_name" '%s' true
        else
            printf -v "$variable_name" '%s' false
        fi
    done
}

#######################################
# Offer to install optional commands that are not available.
# Globals:
#   Availability flags and the installed command-not-found helper state.
# Arguments:
#   Source options; -q and --quiet skip the check.
# Outputs:
#   Status banners and prompts go to stdout; command errors go to stderr.
# Returns:
#   0 if skipped, declined, or completed; 1 if installation fails.
#######################################
install_missing_packages() {
    local package variable_name missing_packages="" package_list answer command_not_found_missing=false

    if has_source_option '-q' "$@" || has_source_option '--quiet' "$@"; then
        return 0
    fi

    for package in lolcat figlet boxes fortune cowsay eza tput zoxide; do
        variable_name="${package^^}_AVAILABLE"

        if [[ ${!variable_name} != true ]]; then
            missing_packages+=" $package,"
        fi
    done

    if [[ -n "$missing_packages" ]]; then
        log_banner "Missing packages:${missing_packages}"

        if [[ ! -f /etc/bash.command-not-found ]] && command -v wget >/dev/null 2>&1; then
            command_not_found_missing=true
            read -r -p 'Would you like to install the missing packages and optional command-not-found helper? [y/N] ' answer
        else
            read -r -p 'Would you like to install the missing packages? [y/N] ' answer
        fi

        if [[ ! "$answer" =~ ^[Yy]([Ee][Ss])?$ ]]; then
            return 0
        fi

        package_list="${missing_packages%,}"
        package_list="${package_list//, / }"
        if command -v apt-get >/dev/null 2>&1; then
            sudo apt-get update || return 1
            for package in $package_list; do
                install_package apt-get "$package" || return 1
            done
        elif command -v dnf >/dev/null 2>&1; then
            for package in $package_list; do
                install_package dnf "$package" || return 1
            done
        elif command -v pacman >/dev/null 2>&1; then
            for package in $package_list; do
                install_package pacman "$package" || return 1
            done
        elif command -v brew >/dev/null 2>&1; then
            for package in $package_list; do
                install_package brew "$package" || return 1
            done
        else
            printf 'No supported package manager found.\n' >&2
            if [[ "$command_not_found_missing" != true ]]; then
                return 1
            fi
        fi

        if [[ "$command_not_found_missing" == true ]]; then
            printf 'Installing package: command-not-found\n'
            sudo wget -O /etc/bash.command-not-found https://raw.githubusercontent.com/hkbakke/bash-insulter/master/src/bash.command-not-found || return 1
            if command -v apt-get >/dev/null 2>&1 || command -v dnf >/dev/null 2>&1 || command -v pacman >/dev/null 2>&1 || command -v brew >/dev/null 2>&1; then
                success_banner 'All missing packages installed successfully'
            else
                success_banner 'Optional command-not-found helper installed successfully'
            fi
        else
            success_banner 'All missing packages installed successfully'
        fi
    fi
}

#######################################
# Install one package using the selected package manager.
# Globals:
#   None
# Arguments:
#   Package manager name, then package name.
# Outputs:
#   Prints the package being installed; package manager output is forwarded.
# Returns:
#   Status from the package manager command.
#######################################
install_package() {
    local package_manager=$1 package=$2

    printf 'Installing package: %s\n' "$package"
    case "$package_manager" in
        apt-get) sudo apt-get install -y "$package" ;;
        dnf) sudo dnf install -y "$package" ;;
        pacman) sudo pacman -S --needed --noconfirm "$package" ;;
        brew) brew install "$package" ;;
    esac
}

#######################################
# Update the startup counter and run the periodic package check.
# Globals:
#   BASHEPLE_INSTALL_DIR, BASHEPLE_STARTUP_COUNT_FILE.
# Arguments:
#   Source options; -q and --quiet skip the counter and package check.
# Outputs:
#   None unless the periodic check prompts or reports an error.
# Returns:
#   0 when skipped or not due; otherwise the package check status.
#######################################
startup_package_check() {
    local startup_count

    if has_source_option '-q' "$@" || has_source_option '--quiet' "$@"; then
        return 0
    fi

    mkdir -p "$BASHEPLE_INSTALL_DIR" 2>/dev/null || return 0
    startup_count="$(cat "$BASHEPLE_STARTUP_COUNT_FILE" 2>/dev/null || printf '0')"
    [[ "$startup_count" =~ ^[0-9]+$ ]] || startup_count=0
    startup_count=$((startup_count + 1))
    printf '%s\n' "$startup_count" > "$BASHEPLE_STARTUP_COUNT_FILE" || return 0

    (( startup_count % 10 == 0 )) || return 0
    install_missing_packages
}

# ====================== Banners ==========================================
#######################################
# Print a success banner using boxes when available.
# Globals:
#   BOXES_AVAILABLE, GREEN, RESET_COLOR, BASHEPLE_INSTALL_DIR.
# Arguments:
#   Message text.
# Outputs:
#   Writes the banner to stdout.
# Returns:
#   Status of the selected banner pipeline.
#######################################
success_banner() {
    if [[ ${BOXES_AVAILABLE:-false} == true ]]; then
        printf '%s\n' "$*" | center_box | boxes_design -d success
    else
        printf '%b\n' "${GREEN}$(
            {
                banner_border "$*"
                banner_mid "$*"
                banner_border "$*"
            } | center_box
        )${RESET_COLOR}"
    fi
}

#######################################
# Print a warning banner using boxes when available.
# Globals:
#   BOXES_AVAILABLE, RED, RESET_COLOR, BASHEPLE_INSTALL_DIR.
# Arguments:
#   Message text.
# Outputs:
#   Writes the banner to stdout.
# Returns:
#   Status of the selected banner pipeline.
#######################################
warning_banner() {
    if [[ ${BOXES_AVAILABLE:-false} == true ]]; then
        printf '%s\n' "$*" | center_box | boxes_design -d warning
    else
        printf '%b\n' "${RED}$(
            {
                banner_border "$*"
                banner_mid "$*"
                banner_border "$*"
            } | center_box
        )${RESET_COLOR}"
    fi
}

#######################################
# Print a failure banner using the warning style.
# Globals:
#   Globals used by warning_banner.
# Arguments:
#   Message text.
# Outputs:
#   Writes the banner to stdout.
# Returns:
#   Status returned by warning_banner.
#######################################
fail_banner() {
    warning_banner "$@"
}

#######################################
# Print a neutral log banner using boxes when available.
# Globals:
#   BOXES_AVAILABLE, BASHEPLE_INSTALL_DIR.
# Arguments:
#   Message text.
# Outputs:
#   Writes the banner to stdout.
# Returns:
#   Status of the selected banner pipeline.
#######################################
log_banner() {
    if [[ ${BOXES_AVAILABLE:-false} == true ]]; then
        printf '%s\n' "$*" | center_box | boxes_design -d info
    else
        {
            banner_border "$*"
            banner_mid "$*"
            banner_border "$*"
        } | center_box
    fi
}

# -------------------- banner helpers ------------------------------
#######################################
# Center each input line within the current terminal width.
# Globals:
#   BW, COLS (set by the helper calls).
# Arguments:
#   None; reads lines from stdin.
# Outputs:
#   Writes centered lines to stdout.
# Returns:
#   Status of the final center_text call.
#######################################
center_box() {
  local data="$(</dev/stdin)"  # Read from standard input
  # Banner Width
  BW=$(cat <<< ${data} | awk '{print length}' | sort -nr | head -1)

  while IFS= read -r line; do
    line=$(echo "${line}" | sed -n -e 's/^  / /g;p')
    line=$(printf "%-${BW}s" "${line}")
    center_text "${line}"
  done <<< "${data}"
}

#######################################
# Render a border the same width as the supplied banner text.
# Globals:
#   None
# Arguments:
#   Banner text.
# Outputs:
#   Writes the border to stdout.
# Returns:
#   Status of the sed pipeline.
#######################################
banner_border() {
    banner_mid "$*" | sed 's/./*/g'
}

#######################################
# Render one centered-banner content line.
# Globals:
#   None
# Arguments:
#   Banner text.
# Outputs:
#   Writes the formatted line to stdout.
# Returns:
#   Status of echo.
#######################################
banner_mid() {
    echo "* $* *"
}

#######################################
# Invoke boxes with basheple's bundled design file.
# Globals:
#   BASHEPLE_INSTALL_DIR.
# Arguments:
#   Arguments forwarded to boxes.
# Outputs:
#   Writes the rendered box to stdout.
# Returns:
#   Status of boxes.
#######################################
boxes_design() {
    boxes -a hcvcjc -f "$BASHEPLE_INSTALL_DIR/success-box" "$@"
}

#######################################
# Center one text string relative to the terminal column count.
# Globals:
#   COLS.
# Arguments:
#   Text string.
# Outputs:
#   Writes the centered string to stdout.
# Returns:
#   Status of printf.
#######################################
center_text() {
    COLS=$(tput cols)  # use the current width of the terminal.
    printf "%*s\n" "$(((${#1}+${COLS})/2))" "$1"
}

# ========================== Timers =================================
SCRIPT_START=$(date +%s)
SCRIPT_STARTED=false
STEP_START=$SCRIPT_START
STEP_COUNT=0
PREVIOUS_STEP_DURATION=""

#######################################
# Format a duration in seconds as hours, minutes, and seconds.
# Globals:
#   None
# Arguments:
#   Duration in seconds.
# Outputs:
#   Writes the formatted duration to stdout.
# Returns:
#   Status of printf.
#######################################
print_duration() {
    local delta=$1 h m s
    h=$(( delta / 3600 ))
    m=$(( (delta % 3600) / 60 ))
    s=$(( delta % 60 ))
    if   (( h > 0 )); then printf "%dh %dm %ds" "$h" "$m" "$s"
    elif (( m > 0 )); then printf "%dm %ds"      "$m" "$s"
    else                   printf "%ds"           "$s"
    fi
}

#######################################
# Print the elapsed time since the supplied epoch timestamp.
# Globals:
#   None
# Arguments:
#   Start time as epoch seconds.
# Outputs:
#   Writes the formatted duration to stdout.
# Returns:
#   Status of print_duration.
#######################################
print_elapsed_time() {
    local start_time=$1
    print_duration "$(( $(date +%s) - start_time ))"
}

#######################################
# Reset the script timer and mark it as explicitly started.
# Globals:
#   Sets SCRIPT_START and SCRIPT_STARTED.
# Arguments:
#   None
# Outputs:
#   None
# Returns:
#   Status of the final assignment.
#######################################
script_start() {
    SCRIPT_START=$(date +%s)
    SCRIPT_STARTED=true
}

#######################################
# Start a step timer and record the previous step's duration.
# Globals:
#   Reads and sets STEP_COUNT, STEP_START, PREVIOUS_STEP_DURATION.
# Arguments:
#   None
# Outputs:
#   None
# Returns:
#   Status of the final assignment.
#######################################
step_start() {
    local now
    now=$(date +%s)
    if (( STEP_COUNT > 0 )); then
        PREVIOUS_STEP_DURATION="$(print_duration "$(( now - STEP_START ))")"
    fi
    STEP_START=$now
    STEP_COUNT=$(( STEP_COUNT + 1 ))
}

#######################################
# Print elapsed script time using a log banner or a missing-start warning.
# Globals:
#   SCRIPTNAME, SCRIPT_START, SCRIPT_STARTED.
# Arguments:
#   None
# Outputs:
#   Writes a banner to stdout.
# Returns:
#   Status of the selected banner function.
#######################################
print_script_time() {
    local script_time
    script_time="$(printf 'Script %s took %s' "$SCRIPTNAME" "$(print_elapsed_time "$SCRIPT_START")")"

    if [[ $SCRIPT_STARTED == true ]]; then
        log_banner "$script_time"
    else
        warning_banner "Warning: script_start was not called; timing began when the library was loaded. $script_time"
    fi
}

#######################################
# Print the current step and the previous step's duration when available.
# Globals:
#   STEP_COUNT, PREVIOUS_STEP_DURATION.
# Arguments:
#   None
# Outputs:
#   Writes step information to stdout.
# Returns:
#   0 after printing step information.
#######################################
print_step_time() {
    if (( STEP_COUNT <= 1 )); then
        printf "[Step 1]\n"
        return
    fi

    printf "[Step %d took %s]\n" "$(( STEP_COUNT - 1 ))" "$PREVIOUS_STEP_DURATION"
    printf "[Step %d]" "$STEP_COUNT"
}

# ========================== Aliases ================================
# Check package availability before selecting optional-command aliases.
search_installed_packages

if [[ ${EZA_AVAILABLE:-false} == true ]]; then
    alias ls='eza -l --no-quotes --group-directories-first --icons --sort ext --git'
else
    alias ls='ls -lhX --group-directories-first --color=auto'
fi
cdl() {
    cd "$@"
    ls
}
alias pwd='echo $PWD'
alias ..='cdl ..'
alias ...='cdl ../..'
alias sl='ls'
if [[ ${FIGLET_AVAILABLE:-false} == true && ${LOLCAT_AVAILABLE:-false} == true ]]; then
    alias clear="clear; figlet Clear! | lolcat"
fi
alias cl='clear; echo; ls'
alias lsa='ls -A'
alias lc='wc -l' #Line Count
alias fc='ls | lc' #file count
alias c='clear'
alias mv='mv -vi' #verbose move, prompt to overwrite
alias cp='cp -vi' #verbose copy, prompt to overwrite
alias gls='git status' #mixture of git+ls

# ============================ Shell prompt =========================
PROMPT_DIRTRIM=2
PS1='\u@\h:\w\$ ' # Output: user@host:~/.../current/dir $

# ------------- save bash commands entered in tmux sessions
export HISTCONTROL=ignoredups:erasedups # avoid duplicates..
shopt -s histappend # append history entries..
export PROMPT_COMMAND="history -a; history -c; history -r; $PROMPT_COMMAND" # After each command, save and reload history

# ============================ Colored Cow-fortune ===================
#######################################
# Display a random fortune in a randomly selected, colorized cow.
# Globals:
#   None
# Arguments:
#   None
# Outputs:
#   Writes the fortune and cow to stdout.
# Returns:
#   0 on success; 1 if the generated cow output has no valid body.
#######################################
fortune_cow_colored() {
    local cow output bottom=-1 colored line left right
    local -a lines colored_lines

    cow="$(cowsay -l | sed '1d' | sort -R | head -1)"
    output="$(fortune -nsa | cowsay -n -f "$cow")"

  mapfile -t lines <<< "$output"

  for i in "${!lines[@]}"; do
    if [[ "${lines[$i]}" =~ ^[[:space:]]*-+[[:space:]]*$ ]]; then
      bottom=$i
      break
    fi
  done

    (( bottom > 1 )) || return 1

    # Color the message as one stream so lolcat does not restart its palette per line.
    mapfile -t colored_lines < <(
        for ((i = 1; i < bottom; i++)); do
            line=${lines[$i]}
            printf '%s\n' "${line:2:${#line}-4}"
        done | lolcat -f
    )

    printf '%s\n' "${lines[0]}"
    for ((i = 1; i < bottom; i++)); do
        line=${lines[$i]}
        left=${line:0:2}
        right=${line: -2}
        colored=${colored_lines[$((i - 1))]}
        printf '%s%s\033[0m%s\n' "$left" "$colored" "$right"
    done
  printf '%s\n' "${lines[$bottom]}"
  for ((i = bottom + 1; i < ${#lines[@]}; i++)); do
    printf '%s\n' "${lines[$i]}"
  done
}

#######################################
# Locate a Conda installation supported by the lazy shell wrappers.
# Globals:
#   BASHEPLE_CONDA_PREFIX, BASHEPLE_INSTALL_DIR, CONDA_EXE, HOME.
# Arguments:
#   None
# Outputs:
#   Writes the selected prefix to stdout.
# Returns:
#   0 if a prefix is found; 1 otherwise.
#######################################
find_conda_prefix() {
    local candidate

    if [[ -n "${BASHEPLE_CONDA_PREFIX:-}" && -f "$BASHEPLE_CONDA_PREFIX/etc/profile.d/conda.sh" ]]; then
        printf '%s\n' "$BASHEPLE_CONDA_PREFIX"
        return 0
    fi

    if [[ -n "${CONDA_EXE:-}" ]]; then
        candidate=${CONDA_EXE%/bin/conda}
        candidate=${candidate%/condabin/conda}
        if [[ -f "$candidate/etc/profile.d/conda.sh" ]]; then
            printf '%s\n' "$candidate"
            return 0
        fi
    fi

    if [[ -f "$BASHEPLE_INSTALL_DIR/conda-prefix" ]]; then
        candidate="$(<"$BASHEPLE_INSTALL_DIR/conda-prefix")"
        if [[ -f "$candidate/etc/profile.d/conda.sh" ]]; then
            printf '%s\n' "$candidate"
            return 0
        fi
    fi

    for candidate in "$HOME/miniforge3" "$HOME/miniconda3" "$HOME/anaconda3"; do
        if [[ -f "$candidate/etc/profile.d/conda.sh" ]]; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done

    return 1
}

#######################################
# Load the Conda shell hook once on the first Conda command.
# Globals:
#   BASHEPLE_CONDA_PREFIX; sets __BASHEPLE_CONDA_LOADED.
# Arguments:
#   None
# Outputs:
#   The sourced Conda hook may write output.
# Returns:
#   0 if loaded or already loaded; 1 if sourcing fails.
#######################################
load_conda_hook() {
    [[ ${__BASHEPLE_CONDA_LOADED:-false} == true ]] && return 0
    source "$BASHEPLE_CONDA_PREFIX/etc/profile.d/conda.sh" || return 1
    __BASHEPLE_CONDA_LOADED=true
}

#######################################
# Load the Mamba shell hook once on the first Mamba command.
# Globals:
#   BASHEPLE_CONDA_PREFIX, MAMBA_EXE, MAMBA_ROOT_PREFIX;
#   sets __BASHEPLE_MAMBA_LOADED.
# Arguments:
#   None
# Outputs:
#   Errors locating Mamba go to stderr; hook output is evaluated.
# Returns:
#   0 if loaded or already loaded; 127 if Mamba is missing; 1 on hook failure.
#######################################
load_mamba_hook() {
    [[ ${__BASHEPLE_MAMBA_LOADED:-false} == true ]] && return 0
    load_conda_hook || return 1

    MAMBA_EXE="${MAMBA_EXE:-$BASHEPLE_CONDA_PREFIX/bin/mamba}"
    MAMBA_ROOT_PREFIX="${MAMBA_ROOT_PREFIX:-$BASHEPLE_CONDA_PREFIX}"
    if [[ ! -x "$MAMBA_EXE" ]]; then
        printf 'basheple: mamba executable not found at %s\n' "$MAMBA_EXE" >&2
        return 127
    fi

    local mamba_setup
    mamba_setup="$("$MAMBA_EXE" shell hook --shell bash --root-prefix "$MAMBA_ROOT_PREFIX")" || return 1
    eval "$mamba_setup" || return 1
    __BASHEPLE_MAMBA_LOADED=true
}

#######################################
# Define lazy Conda and Mamba wrappers when neither hook is loaded.
# Globals:
#   Sets BASHEPLE_CONDA_PREFIX and defines conda and mamba functions.
# Arguments:
#   None
# Outputs:
#   None
# Returns:
#   0 whether or not a Conda installation is detected.
#######################################
setup_lazy_conda_loading() {
    local prefix

    if declare -F conda >/dev/null || declare -F mamba >/dev/null; then
        return 0
    fi

    prefix="$(find_conda_prefix)" || return 0
    BASHEPLE_CONDA_PREFIX=$prefix

    #######################################
    # Load Conda on first use, then forward arguments to its shell function.
    # Globals:
    #   Uses BASHEPLE_CONDA_PREFIX and Conda hook state.
    # Arguments:
    #   Arguments forwarded to conda.
    # Outputs:
    #   Conda command output.
    # Returns:
    #   Status of the Conda command or hook initialization.
    #######################################
    conda() {
        load_conda_hook || return
        conda "$@"
    }

    #######################################
    # Load Mamba on first use, then forward arguments to its shell function.
    # Globals:
    #   Uses BASHEPLE_CONDA_PREFIX, MAMBA_EXE, and Mamba hook state.
    # Arguments:
    #   Arguments forwarded to mamba.
    # Outputs:
    #   Mamba command output.
    # Returns:
    #   Status of the Mamba command or hook initialization.
    #######################################
    mamba() {
        load_mamba_hook || return
        mamba "$@"
    }
}

# ========================= Shell startup ==========================
# ------------- enable hashing
set -h

setup_lazy_conda_loading
startup_package_check "$@"

if ! has_source_option '--no-cow' "$@" &&
    [[ ${FORTUNE_AVAILABLE:-false} == true && ${COWSAY_AVAILABLE:-false} == true ]]; then
    if [[ ${LOLCAT_AVAILABLE:-false} == true ]]; then
        fortune_cow_colored
    else
        fortune -nsa | cowsay -f "$(cowsay -l | sort -R | head -1)" -n
    fi
fi

#activate user mocking
if [[ -f /etc/bash.command-not-found ]]; then
    . /etc/bash.command-not-found
fi
