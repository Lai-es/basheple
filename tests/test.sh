#!/usr/bin/env bash
#
# Test the basheple installer and Bash library in an isolated temporary home.
# Copyright (c) 2026 Elias Riedling, MIT License

set -u

ROOT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
INSTALLER="$ROOT_DIR/install.sh"
LIBRARY="$ROOT_DIR/lib/functions.sh"
PASS_COUNT=0
FAIL_COUNT=0

#######################################
# Record and print a successful assertion.
# Globals:
#   PASS_COUNT (increments).
# Arguments:
#   Assertion description.
# Outputs:
#   Writes a PASS line to stdout.
# Returns:
#   Status of printf.
#######################################
pass() {
    PASS_COUNT=$((PASS_COUNT + 1))
    printf 'PASS: %s\n' "$1"
}

#######################################
# Record and print a failed assertion.
# Globals:
#   FAIL_COUNT (increments).
# Arguments:
#   Failure description.
# Outputs:
#   Writes a FAIL line to stderr.
# Returns:
#   Status of printf.
#######################################
fail() {
    FAIL_COUNT=$((FAIL_COUNT + 1))
    printf 'FAIL: %s\n' "$1" >&2
}

#######################################
# Print a test-suite section heading.
# Globals:
#   None
# Arguments:
#   Section name.
# Outputs:
#   Writes the heading to stdout.
# Returns:
#   Status of printf.
#######################################
section() {
    printf '\n== %s ==\n' "$1"
}

#######################################
# Assert that the specified path is a regular file.
# Globals:
#   Updates PASS_COUNT or FAIL_COUNT through pass or fail.
# Arguments:
#   Description, then file path.
# Outputs:
#   Writes the assertion result.
# Returns:
#   Status of pass or fail.
#######################################
assert_file() {
    local description=$1 path=$2
    if [[ -f "$path" ]]; then
        pass "$description"
    else
        fail "$description: missing $path"
    fi
}

#######################################
# Assert that a file contains a literal string.
# Globals:
#   Updates PASS_COUNT or FAIL_COUNT through pass or fail.
# Arguments:
#   Description, expected literal, then file path.
# Outputs:
#   Writes the assertion result.
# Returns:
#   Status of pass or fail.
#######################################
assert_contains() {
    local description=$1 expected=$2 file=$3
    if grep -Fq "$expected" "$file"; then
        pass "$description"
    else
        fail "$description: did not find '$expected' in $file"
    fi
}

#######################################
# Assert that two strings are equal.
# Globals:
#   Updates PASS_COUNT or FAIL_COUNT through pass or fail.
# Arguments:
#   Description, expected string, then actual string.
# Outputs:
#   Writes the assertion result.
# Returns:
#   Status of pass or fail.
#######################################
assert_equal() {
    local description=$1 expected=$2 actual=$3
    if [[ "$expected" == "$actual" ]]; then
        pass "$description"
    else
        fail "$description: expected '$expected', got '$actual'"
    fi
}

TMP_DIR=$(mktemp -d)
MOCK_BIN="$TMP_DIR/bin"
MOCK_HOME="$TMP_DIR/home"
MOCK_LOG="$TMP_DIR/mock.log"
mkdir -p "$MOCK_BIN" "$MOCK_HOME"
trap 'rm -rf "$TMP_DIR"' EXIT

#######################################
# Create a command mock that logs calls and optionally prints canned output.
# Globals:
#   MOCK_BIN, MOCK_LOG.
# Arguments:
#   Command name and optional output text.
# Outputs:
#   None
# Returns:
#   Status of chmod.
#######################################
make_mock_command() {
    local name=$1 output=${2-}
    cat > "$MOCK_BIN/$name" <<EOF
#!/usr/bin/env bash
# Mock $name for the basheple test suite.
# Copyright (c) 2026 Elias Riedling
# SPDX-License-Identifier: MIT
printf '%s %s\\n' '$name' "\$*" >> "$MOCK_LOG"
${output:+printf '%s\\n' '$output'}
EOF
    chmod +x "$MOCK_BIN/$name"
}

#######################################
# Create a command mock that logs calls and passes stdin to stdout.
# Globals:
#   MOCK_BIN, MOCK_LOG.
# Arguments:
#   Command name.
# Outputs:
#   None
# Returns:
#   Status of chmod.
#######################################
make_passthrough_command() {
    local name=$1
    cat > "$MOCK_BIN/$name" <<EOF
#!/usr/bin/env bash
# Mock $name as a logging stdin-to-stdout passthrough.
# Copyright (c) 2026 Elias Riedling
# SPDX-License-Identifier: MIT
printf '%s %s\\n' '$name' "\$*" >> "$MOCK_LOG"
cat
EOF
    chmod +x "$MOCK_BIN/$name"
}

#######################################
# Run Bash interactively without reading the user's startup files.
# Globals:
#   None
# Arguments:
#   Arguments forwarded to Bash.
# Outputs:
#   Forwards child stdout and suppresses child stderr.
# Returns:
#   Status of the child Bash process.
#######################################
run_interactive_bash() {
    bash --noprofile --rcfile /dev/null -i "$@" 2>/dev/null
}

# The installer mock returns a release tag and copies the local release files.
cat > "$MOCK_BIN/curl" <<EOF
#!/usr/bin/env bash
# Mock curl responses used by installer tests.
# Copyright (c) 2026 Elias Riedling
# SPDX-License-Identifier: MIT
set -u
printf 'curl %s\\n' "\$*" >> "$MOCK_LOG"
if [[ "\$*" == *"releases/latest"* ]]; then
    printf 'v-test'
    exit 0
fi
output=''
previous=''
for argument in "\$@"; do
    if [[ "\$previous" == '-o' ]]; then
        output="\$argument"
        break
    fi
    previous="\$argument"
done
case "\$*" in
    *lib/functions.sh*) cp "$LIBRARY" "\$output" ;;
    *lib/success-box*) cp "$ROOT_DIR/lib/success-box" "\$output" ;;
    *) printf 'unexpected mock curl request: %s\\n' "\$*" >&2; exit 1 ;;
esac
EOF
chmod +x "$MOCK_BIN/curl"

# Stub startup dependencies so sourcing the library is deterministic and quiet.
make_passthrough_command lolcat
make_passthrough_command figlet
make_passthrough_command boxes
make_mock_command fortune 'printf test-fortune'
make_mock_command cowsay 'printf test-cowsay'
make_mock_command eza 'printf test-eza'
make_passthrough_command zoxide
make_mock_command sudo
make_mock_command wget
cat > "$MOCK_BIN/tput" <<EOF
#!/usr/bin/env bash
# Mock tput's terminal-width query for deterministic banner tests.
# Copyright (c) 2026 Elias Riedling
# SPDX-License-Identifier: MIT
printf 'tput %s\\n' "\$*" >> "$MOCK_LOG"
printf '80'
EOF
chmod +x "$MOCK_BIN/tput"

section 'Static validation'
if bash -n "$INSTALLER" "$LIBRARY" "$0"; then
    pass 'installer, library, and test script parse successfully'
else
    fail 'shell syntax validation'
fi

section 'Installer install'
MOCK_CONDA_PREFIX="$MOCK_HOME/miniforge3"
mkdir -p "$MOCK_CONDA_PREFIX/etc/profile.d"
: > "$MOCK_CONDA_PREFIX/etc/profile.d/conda.sh"
mkdir -p "$MOCK_HOME/.local/share/bash-styling"
printf '31\n' > "$MOCK_HOME/.local/share/bash-styling/startup-count"
{
    printf '# before initialization\n'
    printf '# >>> bash-styling >>>\n'
    printf 'source "%s/.local/share/bash-styling/functions.sh"\n' "$MOCK_HOME"
    printf '# <<< bash-styling <<<\n'
    printf '# >>> conda initialize >>>\n'
    printf '__conda_setup="$(\047%s/bin/conda\047 shell.bash hook)"\n' "$MOCK_CONDA_PREFIX"
    printf 'conda-hook-body\n# <<< conda initialize <<<\n'
    printf '# >>> mamba initialize >>>\n'
    printf "export MAMBA_EXE='%s/bin/mamba';\n" "$MOCK_CONDA_PREFIX"
    printf 'mamba-hook-body\n# <<< mamba initialize <<<\n'
    printf '# after initialization\n'
} > "$MOCK_HOME/.bashrc"
HOME="$MOCK_HOME" PATH="$MOCK_BIN:$PATH" bash "$INSTALLER" install > "$TMP_DIR/install.out"
assert_file 'installer downloads functions library' "$MOCK_HOME/.local/share/basheple/functions.sh"
assert_file 'installer downloads success box design' "$MOCK_HOME/.local/share/basheple/success-box"
assert_equal 'installer migrates existing startup state' '31' "$(cat "$MOCK_HOME/.local/share/basheple/startup-count")"
assert_file 'installer saves the original Conda initialization block' "$MOCK_HOME/.local/share/basheple/conda-init.bashrc"
assert_file 'installer saves the original Mamba initialization block' "$MOCK_HOME/.local/share/basheple/mamba-init.bashrc"
assert_equal 'installer retains the custom Conda prefix' "$MOCK_CONDA_PREFIX" "$(cat "$MOCK_HOME/.local/share/basheple/conda-prefix")"
assert_contains 'installer adds managed source block' '# >>> basheple >>>' "$MOCK_HOME/.bashrc"
assert_contains 'installer uses the release version' '# GitHub-repo: Lai-es/basheple v-test' "$MOCK_HOME/.bashrc"
assert_contains 'installer points to downloaded library' 'source "/' "$MOCK_HOME/.bashrc"
if ! grep -qF '# >>> conda initialize >>>' "$MOCK_HOME/.bashrc" &&
    ! grep -qF '# >>> mamba initialize >>>' "$MOCK_HOME/.bashrc"; then
    pass 'installer replaces eager Conda and Mamba initialization'
else
    fail 'installer replaces eager Conda and Mamba initialization'
fi
if ! grep -qF '# >>> bash-styling >>>' "$MOCK_HOME/.bashrc" &&
    [[ ! -e "$MOCK_HOME/.local/share/bash-styling" ]]; then
    pass 'installer migrates the old source block and install directory'
else
    fail 'installer migrates the old source block and install directory'
fi

section 'Installer update'
cat >> "$MOCK_HOME/.bashrc" <<EOF
# >>> conda initialize >>>
__conda_setup="\$('${MOCK_CONDA_PREFIX}/bin/conda' shell.bash hook)"
updated-conda-hook-body
# <<< conda initialize <<<
# >>> mamba initialize >>>
export MAMBA_EXE='${MOCK_CONDA_PREFIX}/bin/mamba';
updated-mamba-hook-body
# <<< mamba initialize <<<
EOF
HOME="$MOCK_HOME" PATH="$MOCK_BIN:$PATH" bash "$INSTALLER" install > "$TMP_DIR/update.out"
block_count=$(grep -cF '# >>> basheple >>>' "$MOCK_HOME/.bashrc")
assert_equal 'reinstall keeps one managed source block' '1' "$block_count"
assert_contains 'reinstall saves newly added Conda initialization' 'updated-conda-hook-body' "$MOCK_HOME/.local/share/basheple/conda-init.bashrc"
assert_contains 'reinstall saves newly added Mamba initialization' 'updated-mamba-hook-body' "$MOCK_HOME/.local/share/basheple/mamba-init.bashrc"
backup_count=$(find "$MOCK_HOME" -maxdepth 1 -name '.bashrc.bak.*' | wc -l)
if (( backup_count >= 1 )); then
    pass 'reinstall creates a bashrc backup'
else
    fail 'reinstall creates a bashrc backup'
fi

section 'Installer uninstall'
HOME="$MOCK_HOME" PATH="$MOCK_BIN:$PATH" bash "$INSTALLER" uninstall > "$TMP_DIR/uninstall.out"
if [[ ! -e "$MOCK_HOME/.local/share/basheple" ]]; then
    pass 'uninstall removes installed files'
else
    fail 'uninstall removes installed files'
fi
if ! grep -qF '# >>> basheple >>>' "$MOCK_HOME/.bashrc"; then
    pass 'uninstall removes the managed bashrc block'
else
    fail 'uninstall removes the managed bashrc block'
fi
assert_contains 'uninstall restores the latest Conda initialization block' 'updated-conda-hook-body' "$MOCK_HOME/.bashrc"
assert_contains 'uninstall restores the latest Mamba initialization block' 'updated-mamba-hook-body' "$MOCK_HOME/.bashrc"
assert_contains 'uninstall preserves lines around restored blocks' '# before initialization' "$MOCK_HOME/.bashrc"
assert_contains 'uninstall preserves lines after restored blocks' '# after initialization' "$MOCK_HOME/.bashrc"

section 'Library startup and package detection'
LIB_OUTPUT="$TMP_DIR/library.out"
mkdir -p "$MOCK_HOME/.local/share/basheple"
printf '8\n' > "$MOCK_HOME/.local/share/basheple/startup-count"
HOME="$MOCK_HOME" PATH="$MOCK_BIN:$PATH" run_interactive_bash -c 'source "$1"' bash "$LIBRARY" > "$LIB_OUTPUT" 2>&1
if ! grep -qE 'Missing packages:|All required packages are available|lolcat   true' "$LIB_OUTPUT"; then
    pass 'startup stays silent before the tenth startup'
else
    fail 'startup stays silent before the tenth startup'
fi
assert_contains 'startup counter advances' '9' "$MOCK_HOME/.local/share/basheple/startup-count"

printf '9\n' > "$MOCK_HOME/.local/share/basheple/startup-count"
HOME="$MOCK_HOME" PATH="$MOCK_BIN:$PATH" run_interactive_bash -c 'source "$1"' bash "$LIBRARY" > "$LIB_OUTPUT" 2>&1
if ! grep -qE 'Missing packages:|All required packages are available|lolcat   true' "$LIB_OUTPUT"; then
    pass 'tenth startup package detection remains quiet when packages are available'
else
    fail 'tenth startup package detection remains quiet when packages are available'
fi
assert_contains 'tenth startup is recorded' '10' "$MOCK_HOME/.local/share/basheple/startup-count"

section 'Lazy Conda and Mamba hooks'
: > "$MOCK_LOG"
MOCK_CONDA_PREFIX="$MOCK_HOME/miniforge3"
mkdir -p "$MOCK_CONDA_PREFIX/etc/profile.d" "$MOCK_CONDA_PREFIX/bin"
printf '%s\n' "$MOCK_CONDA_PREFIX" > "$MOCK_HOME/.local/share/basheple/conda-prefix"
cat > "$MOCK_CONDA_PREFIX/etc/profile.d/conda.sh" <<EOF
# Mock Conda shell hook for lazy-loading tests.
# Copyright (c) 2026 Elias Riedling
# SPDX-License-Identifier: MIT
printf 'conda-source\\n' >> "\$BASHEPLE_MOCK_LOG"
# Mock the Conda shell function for lazy-loading assertions.
# Globals:
#   None
# Arguments:
#   Simulated Conda command and its arguments.
# Outputs:
#   Writes the call to stdout.
# Returns:
#   Status of printf.
conda() { printf 'conda:%s\\n' "\$*"; }
EOF
cat > "$MOCK_CONDA_PREFIX/bin/mamba" <<'EOF'
#!/usr/bin/env bash
# Mock Mamba hook command for lazy-loading tests.
# Copyright (c) 2026 Elias Riedling
# SPDX-License-Identifier: MIT
printf 'mamba-hook\n' >> "$BASHEPLE_MOCK_LOG"
cat <<'HOOK'
# Mock the Mamba shell function returned by its hook.
# Globals:
#   None
# Arguments:
#   Simulated Mamba command and its arguments.
# Outputs:
#   Writes the call to stdout.
# Returns:
#   Status of printf.
mamba() { printf 'mamba:%s\n' "$*"; }
HOOK
EOF
chmod +x "$MOCK_CONDA_PREFIX/bin/mamba"
LAZY_OUTPUT=$(HOME="$MOCK_HOME" PATH="$MOCK_BIN:$PATH" \
    BASHEPLE_INSTALL_DIR="$MOCK_HOME/.local/share/basheple" \
    BASHEPLE_CONDA_PREFIX="" \
    CONDA_EXE="" \
    BASHEPLE_MOCK_LOG="$MOCK_LOG" \
    MAMBA_EXE="$MOCK_CONDA_PREFIX/bin/mamba" \
    MAMBA_ROOT_PREFIX="$MOCK_CONDA_PREFIX" \
    run_interactive_bash -c '
        source "$1" --quiet --no-cow
        if [[ -s "$BASHEPLE_MOCK_LOG" ]]; then
            printf "before: loaded\n"
        else
            printf "before: not-loaded\n"
        fi
        conda activate dev
        conda info
        mamba activate dev
        mamba list
    ' bash "$LIBRARY" 2>/dev/null)
printf '%s\n' "$LAZY_OUTPUT" > "$TMP_DIR/lazy-hooks.out"
assert_contains 'Conda and Mamba hooks are deferred until used' 'before: not-loaded' "$TMP_DIR/lazy-hooks.out"
assert_contains 'Conda commands work through the lazy hook' 'conda:activate dev' "$TMP_DIR/lazy-hooks.out"
assert_contains 'Mamba commands work through the lazy hook' 'mamba:activate dev' "$TMP_DIR/lazy-hooks.out"
conda_source_count=$(grep -c '^conda-source$' "$MOCK_LOG")
mamba_hook_count=$(grep -c '^mamba-hook$' "$MOCK_LOG")
assert_equal 'Conda hook loads once on first use' '1' "$conda_source_count"
assert_equal 'Mamba hook loads once on first use' '1' "$mamba_hook_count"

MISSING_OUTPUT="$TMP_DIR/missing-packages.out"
HOME="$MOCK_HOME" PATH="$MOCK_BIN:$PATH" run_interactive_bash -c '
    source "$1" >/dev/null 2>&1
    FIGLET_AVAILABLE=false
    FORTUNE_AVAILABLE=false
    COWSAY_AVAILABLE=false
    EZA_AVAILABLE=false
    ZOXIDE_AVAILABLE=false
    # Treat lolcat, boxes, and tput as available in this test case.
    # Globals:
    #   None
    # Arguments:
    #   Command options; the command name is in $2.
    # Outputs:
    #   None
    # Returns:
    #   0 for an available command; 1 otherwise.
    command() {
        [[ "$2" == lolcat || "$2" == boxes || "$2" == tput ]]
    }
    # Capture the missing-package banner for the assertion.
    # Globals:
    #   None
    # Arguments:
    #   Banner text.
    # Outputs:
    #   Writes a mock banner to stdout.
    # Returns:
    #   Status of printf.
    log_banner() { printf "banner:%s\\n" "$*"; }
    install_missing_packages
' bash "$LIBRARY" <<< n > "$MISSING_OUTPUT"
assert_contains 'missing package banner is displayed' 'banner:Missing packages: figlet, fortune, cowsay, eza,' "$MISSING_OUTPUT"
if ! grep -qF 'wget -O /etc/bash.command-not-found' "$MOCK_LOG"; then
    pass 'declining missing packages also declines the optional helper download'
else
    fail 'declining missing packages also declines the optional helper download'
fi
if ! grep -qE 'lolcat|boxes|tput' "$MISSING_OUTPUT"; then
    pass 'missing package banner excludes available packages'
else
    fail 'missing package banner excludes available packages'
fi

HOME="$MOCK_HOME" PATH="$MOCK_BIN:$PATH" run_interactive_bash -c '
    source "$1" >/dev/null 2>&1
    FIGLET_AVAILABLE=false
    FORTUNE_AVAILABLE=false
    COWSAY_AVAILABLE=false
    EZA_AVAILABLE=false
    ZOXIDE_AVAILABLE=false
    # Treat wget as installed while withholding all package managers.
    # Globals:
    #   None
    # Arguments:
    #   Command options; the command name is in $2.
    # Outputs:
    #   None
    # Returns:
    #   0 for an available command; 1 otherwise.
    command() {
        [[ "$2" == lolcat || "$2" == boxes || "$2" == tput || "$2" == wget ]]
    }
    # Capture the missing-package banner for the assertion.
    # Globals:
    #   None
    # Arguments:
    #   Banner text.
    # Outputs:
    #   Writes a mock banner to stdout.
    # Returns:
    #   Status of printf.
    log_banner() { printf "banner:%s\\n" "$*"; }
    install_missing_packages
' bash "$LIBRARY" <<< y > /dev/null
assert_contains 'accepting missing packages offers the optional helper download' 'wget -O /etc/bash.command-not-found' "$MOCK_LOG"

INSTALL_OUTPUT="$TMP_DIR/package-install.out"
HOME="$MOCK_HOME" PATH="$MOCK_BIN:$PATH" run_interactive_bash -c '
    source "$1" >/dev/null 2>&1
    FIGLET_AVAILABLE=false
    FORTUNE_AVAILABLE=false
    COWSAY_AVAILABLE=false
    EZA_AVAILABLE=false
    ZOXIDE_AVAILABLE=false
    # Pretend apt-get is available so package installation can be asserted.
    # Globals:
    #   None
    # Arguments:
    #   Command options; the command name is in $2.
    # Outputs:
    #   None
    # Returns:
    #   0 for an available command; 1 otherwise.
    command() {
        [[ "$2" == lolcat || "$2" == boxes || "$2" == tput || "$2" == wget || "$2" == apt-get ]]
    }
    # Capture success-banner output for the assertion.
    # Globals:
    #   None
    # Arguments:
    #   Banner text.
    # Outputs:
    #   Writes a mock banner to stdout.
    # Returns:
    #   Status of printf.
    success_banner() { printf "success:%s\\n" "$*"; }
    install_missing_packages
' bash "$LIBRARY" <<< y > "$INSTALL_OUTPUT"
assert_contains 'package installation reports each package' 'Installing package: figlet' "$INSTALL_OUTPUT"
assert_contains 'successful package installation shows a success banner' 'success:All missing packages installed successfully' "$INSTALL_OUTPUT"

NO_MANAGER_OUTPUT="$TMP_DIR/no-package-manager.out"
HOME="$MOCK_HOME" PATH="$MOCK_BIN:$PATH" run_interactive_bash -c '
    source "$1" >/dev/null 2>&1
    FIGLET_AVAILABLE=false
    FORTUNE_AVAILABLE=false
    COWSAY_AVAILABLE=false
    EZA_AVAILABLE=false
    ZOXIDE_AVAILABLE=false
    # Pretend wget exists but no package manager is available.
    # Globals:
    #   None
    # Arguments:
    #   Command options; the command name is in $2.
    # Outputs:
    #   None
    # Returns:
    #   0 for an available command; 1 otherwise.
    command() {
        [[ "$2" == lolcat || "$2" == boxes || "$2" == tput || "$2" == wget ]]
    }
    # Capture the missing-package banner for the assertion.
    # Globals:
    #   None
    # Arguments:
    #   Banner text.
    # Outputs:
    #   Writes a mock banner to stdout.
    # Returns:
    #   Status of printf.
    log_banner() { printf "banner:%s\n" "$*"; }
    # Capture success-banner output for the assertion.
    # Globals:
    #   None
    # Arguments:
    #   Banner text.
    # Outputs:
    #   Writes a mock banner to stdout.
    # Returns:
    #   Status of printf.
    success_banner() { printf "success:%s\n" "$*"; }
    install_missing_packages
' bash "$LIBRARY" <<< y > "$NO_MANAGER_OUTPUT" 2>&1
assert_contains 'optional helper installs without a package manager' 'Installing package: command-not-found' "$NO_MANAGER_OUTPUT"
assert_contains 'helper-only installation shows a distinct success banner' 'success:Optional command-not-found helper installed successfully' "$NO_MANAGER_OUTPUT"

QUIET_OUTPUT="$TMP_DIR/quiet-package-check.out"
HOME="$MOCK_HOME" PATH="$MOCK_BIN:$PATH" run_interactive_bash -c '
    source "$1" --quiet
    # Simulate unavailable commands to confirm --quiet bypasses checks.
    # Globals:
    #   None
    # Arguments:
    #   Any command arguments.
    # Outputs:
    #   None
    # Returns:
    #   1 to report every command unavailable.
    command() { return 1; }
    # Capture unexpected package-check banners.
    # Globals:
    #   None
    # Arguments:
    #   Banner text.
    # Outputs:
    #   Writes a mock banner to stdout.
    # Returns:
    #   Status of printf.
    log_banner() { printf "banner:%s\\n" "$*"; }
' bash "$LIBRARY" > "$QUIET_OUTPUT"
if [[ ! -s "$QUIET_OUTPUT" ]]; then
    pass 'quiet startup skips package detection and output'
else
    fail 'quiet startup skips package detection and output'
fi

HOME="$MOCK_HOME" PATH="$MOCK_BIN:$PATH" run_interactive_bash -c '
    source "$1" >/dev/null 2>&1
    # Simulate unavailable commands to confirm a quiet explicit check is skipped.
    # Globals:
    #   None
    # Arguments:
    #   Any command arguments.
    # Outputs:
    #   None
    # Returns:
    #   1 to report every command unavailable.
    command() { return 1; }
    # Capture unexpected package-check banners.
    # Globals:
    #   None
    # Arguments:
    #   Banner text.
    # Outputs:
    #   Writes a mock banner to stdout.
    # Returns:
    #   Status of printf.
    log_banner() { printf "banner:%s\\n" "$*"; }
    install_missing_packages --quiet
' bash "$LIBRARY" > "$QUIET_OUTPUT"
if [[ ! -s "$QUIET_OUTPUT" ]]; then
    pass 'quiet package check skips detection and output'
else
    fail 'quiet package check skips detection and output'
fi

section 'Banner functions'
BANNER_OUTPUT="$TMP_DIR/banners.out"
HOME="$MOCK_HOME" PATH="$MOCK_BIN:$PATH" run_interactive_bash -c '
    source "$1" >/dev/null 2>&1
    BOXES_AVAILABLE=false
    success_banner success-message
    fail_banner failure-message
    log_banner log-message
' bash "$LIBRARY" > "$BANNER_OUTPUT"
assert_contains 'success banner fallback renders text' '* success-message *' "$BANNER_OUTPUT"
assert_contains 'failure banner fallback renders text' '* failure-message *' "$BANNER_OUTPUT"
assert_contains 'log banner fallback renders text' '* log-message *' "$BANNER_OUTPUT"

section 'Banner helpers and boxes path'
BOX_OUTPUT="$TMP_DIR/boxes.out"
HOME="$MOCK_HOME" PATH="$MOCK_BIN:$PATH" run_interactive_bash -c '
    source "$1" >/dev/null 2>&1
    # Mock center_box by tagging its standard input.
    # Globals:
    #   None
    # Arguments:
    #   None; reads the banner text from stdin.
    # Outputs:
    #   Writes tagged input to stdout.
    # Returns:
    #   Status of printf.
    center_box() { printf "centered=%s\\n" "$(cat)"; }
    # Mock boxes output with the selected design and centered input.
    # Globals:
    #   None
    # Arguments:
    #   Decoration options and the design name.
    # Outputs:
    #   Writes the simulated rendered box to stdout.
    # Returns:
    #   Status of printf.
    boxes_design() { printf "style=%s input=%s\\n" "$2" "$(cat)"; }
    BOXES_AVAILABLE=true
    success_banner success-message
    fail_banner failure-message
    log_banner log-message
' bash "$LIBRARY" > "$BOX_OUTPUT"
assert_contains 'success banner passes centered text to success style' 'style=success input=centered=success-message' "$BOX_OUTPUT"
assert_contains 'failure banner passes centered text to warning style' 'style=warning input=centered=failure-message' "$BOX_OUTPUT"
assert_contains 'log banner passes centered text to info style' 'style=info input=centered=log-message' "$BOX_OUTPUT"

section 'Timer functions'
TIMER_OUTPUT="$TMP_DIR/timers.out"
HOME="$MOCK_HOME" PATH="$MOCK_BIN:$PATH" run_interactive_bash -c '
    source "$1" >/dev/null 2>&1
    printf "duration_seconds="; print_duration 5; printf "\\n"
    printf "duration_minutes="; print_duration 65; printf "\\n"
    printf "duration_hours="; print_duration 3665; printf "\\n"
    STEP_COUNT=0
    STEP_START=$(date +%s)
    step_start
    print_step_time
    STEP_START=$(( $(date +%s) - 65 ))
    step_start
    print_step_time
' bash "$LIBRARY" > "$TIMER_OUTPUT"
assert_contains 'duration formatter handles seconds' 'duration_seconds=5s' "$TIMER_OUTPUT"
assert_contains 'duration formatter handles minutes' 'duration_minutes=1m 5s' "$TIMER_OUTPUT"
assert_contains 'duration formatter handles hours' 'duration_hours=1h 1m 5s' "$TIMER_OUTPUT"
assert_contains 'first step has no previous duration' '[Step 1]' "$TIMER_OUTPUT"
assert_contains 'later step reports previous duration' '[Step 1 took 1m 5s' "$TIMER_OUTPUT"

SCRIPT_TIMER_OUTPUT="$TMP_DIR/script-timer.out"
HOME="$MOCK_HOME" PATH="$MOCK_BIN:$PATH" run_interactive_bash -c '
    source "$1" >/dev/null 2>&1
    # Capture warning-banner output for the timer assertion.
    # Globals:
    #   None
    # Arguments:
    #   Warning text.
    # Outputs:
    #   Writes a mock banner to stdout.
    # Returns:
    #   Status of printf.
    warning_banner() { printf "warning:%s\\n" "$*"; }
    # Capture log-banner output for the timer assertion.
    # Globals:
    #   None
    # Arguments:
    #   Banner text.
    # Outputs:
    #   Writes a mock banner to stdout.
    # Returns:
    #   Status of printf.
    log_banner() { printf "log:%s\\n" "$*"; }
    print_script_time
    script_start
    print_script_time
    printf "\\n"
' bash "$LIBRARY" > "$SCRIPT_TIMER_OUTPUT"
assert_contains 'script timer warns when script_start was not called' 'warning:Warning: script_start was not called;' "$SCRIPT_TIMER_OUTPUT"
assert_contains 'script timer puts the warning before elapsed time' $'warning:Warning: script_start was not called; timing began when the library was loaded.\nScript bash took' "$SCRIPT_TIMER_OUTPUT"
assert_contains 'script timer uses a log banner after script_start' 'log:Script bash took' "$SCRIPT_TIMER_OUTPUT"

HOME="$MOCK_HOME" PATH="$MOCK_BIN:$PATH" run_interactive_bash -c '
    source "$1" >/dev/null 2>&1
    script_start
    print_script_time
    printf "\\n"
' bash "$LIBRARY" > "$SCRIPT_TIMER_OUTPUT"
if grep -Eq '^[[:space:]]*Script bash took [0-9]+s$|^[[:space:]]*Script bash took [0-9]+m [0-9]+s$|^[[:space:]]*Script bash took [0-9]+h [0-9]+m [0-9]+s$' "$SCRIPT_TIMER_OUTPUT"; then
    pass 'script timer prints formatted elapsed time'
else
    fail 'script timer prints formatted elapsed time'
fi

section 'Aliases and text helpers'
HELPER_OUTPUT="$TMP_DIR/helpers.out"
HOME="$MOCK_HOME" PATH="$MOCK_BIN:$PATH" run_interactive_bash -c '
    source "$1" >/dev/null 2>&1
    banner_mid hello
    banner_border hello
    center_text hello
' bash "$LIBRARY" > "$HELPER_OUTPUT"
assert_contains 'banner_mid formats text' '* hello *' "$HELPER_OUTPUT"
assert_contains 'banner_border formats text' '*********' "$HELPER_OUTPUT"
assert_contains 'center_text emits text' 'hello' "$HELPER_OUTPUT"

ALIAS_OUTPUT="$TMP_DIR/aliases.out"
HOME="$MOCK_HOME" PATH="$MOCK_BIN:$PATH" run_interactive_bash -c '
    shopt -s expand_aliases
    source "$1" >/dev/null 2>&1
    alias .. ... ls sl clear cl lsa
' bash "$LIBRARY" > "$ALIAS_OUTPUT"
assert_contains 'navigation aliases are defined' "alias ..='cdl ..'" "$ALIAS_OUTPUT"
assert_contains 'ls prefers eza when available' "alias ls='eza -l --no-quotes --group-directories-first --icons --sort ext --git'" "$ALIAS_OUTPUT"
assert_contains 'clear uses styling when its dependencies are available' "alias clear='clear; figlet Clear! | lolcat'" "$ALIAS_OUTPUT"

FALLBACK_ALIAS_OUTPUT="$TMP_DIR/fallback-aliases.out"
HOME="$MOCK_HOME" PATH="$MOCK_BIN:$PATH" run_interactive_bash -c '
    # Mark eza, figlet, and lolcat unavailable for fallback alias checks.
    # Globals:
    #   None
    # Arguments:
    #   Command options; the command name is in $2.
    # Outputs:
    #   None
    # Returns:
    #   0 for other commands; 1 for the unavailable commands.
    command() {
        [[ ${2:-} != eza && ${2:-} != figlet && ${2:-} != lolcat ]]
    }
    shopt -s expand_aliases
    source "$1" --quiet >/dev/null 2>&1
    alias ls clear
' bash "$LIBRARY" > "$FALLBACK_ALIAS_OUTPUT"
assert_contains 'ls falls back to GNU ls when eza is unavailable' "alias ls='ls -lhX --group-directories-first --color=auto'" "$FALLBACK_ALIAS_OUTPUT"
if ! grep -q '^alias clear=' "$FALLBACK_ALIAS_OUTPUT"; then
    pass 'clear remains the system command when its dependencies are unavailable'
else
    fail 'clear remains the system command when its dependencies are unavailable'
fi

CENTER_BOX_OUTPUT="$TMP_DIR/center-box.out"
HOME="$MOCK_HOME" PATH="$MOCK_BIN:$PATH" run_interactive_bash -c '
    source "$1" >/dev/null 2>&1
    center_box <<EOF
one
two
EOF
' bash "$LIBRARY" > "$CENTER_BOX_OUTPUT"
assert_contains 'center_box preserves input lines' 'one' "$CENTER_BOX_OUTPUT"
assert_contains 'center_box preserves multiple input lines' 'two' "$CENTER_BOX_OUTPUT"

BOXES_DESIGN_OUTPUT="$TMP_DIR/boxes-design.out"
HOME="$MOCK_HOME" PATH="$MOCK_BIN:$PATH" run_interactive_bash -c '
    source "$1" >/dev/null 2>&1
    boxes_design -d success <<EOF
boxed
EOF
' bash "$LIBRARY" > "$BOXES_DESIGN_OUTPUT"
assert_contains 'boxes_design forwards the requested style' 'boxed' "$BOXES_DESIGN_OUTPUT"

printf '\nTest summary: %d passed, %d failed\n' "$PASS_COUNT" "$FAIL_COUNT"
if (( FAIL_COUNT > 0 )); then
    exit 1
fi
