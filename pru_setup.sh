#!/bin/bash

set -e

echo "=============================="
echo " PRU Deployment Setup Script "
echo "=============================="

# ---------- CONFIG ----------
TI_DIR="/opt/ti"
CGT_INSTALLER="ti_cgt_pru_2.3.3_armlinuxa8hf_busybox_installer.sh"
CGT_URL="https://software-dl.ti.com/codegen/esd/cgt_public_sw/PRU/2.3.3/${CGT_INSTALLER}"
CGT_PATH="/usr/share/ti/cgt-pru"
PRU_SUPPORT_DIR="/usr/lib/ti/pru-software-support-package"

# 👉 SET YOUR REPO HERE
GIT_REPO_URL="https://github.com/yourname/your-pru-repo.git"
GIT_CLONE_DIR="$HOME/$(basename ${GIT_REPO_URL%.git})"

# ---------- FUNCTIONS ----------
status_ok()   { echo -e "[ OK ] $1"; }
status_fail() { echo -e "[MISS] $1"; }

append_if_missing() {
    local LINE="$1"
    local FILE="$2"
    grep -qxF "$LINE" "$FILE" || echo "$LINE" >> "$FILE"
}

# ---------- STEP 1: PREREQUISITES ----------
echo
echo "Checking PRU prerequisites..."

command -v gcc >/dev/null && status_ok "gcc" || status_fail "gcc"
command -v make >/dev/null && status_ok "make" || status_fail "make"
command -v git  >/dev/null && status_ok "git"  || status_fail "git"

if [ -d /sys/class/remoteproc ]; then
    status_ok "remoteproc framework"
else
    status_fail "remoteproc framework"
fi

if lsmod | grep -q pru_rproc; then
    status_ok "PRU kernel driver (pru_rproc)"
else
    status_fail "PRU kernel driver (pru_rproc)"
fi

# ---------- STEP 2: TI PRU C COMPILER ----------
echo
echo "Checking TI PRU C Compiler (clpru)..."

if [ -x "${CGT_PATH}/bin/clpru" ]; then
    status_ok "TI PRU C Compiler already installed"
else
    echo "Installing TI PRU C Compiler..."
    sudo mkdir -p "$TI_DIR"
    cd "$TI_DIR"

    if [ ! -f "$CGT_INSTALLER" ]; then
        sudo wget "$CGT_URL"
    fi

    sudo chmod +x "$CGT_INSTALLER"
    sudo ./"$CGT_INSTALLER"

    status_ok "TI PRU C Compiler installed"
fi

# ---------- STEP 3: PRU SOFTWARE SUPPORT PACKAGE ----------
echo
echo "Checking PRU Software Support Package..."

if [ -d "$PRU_SUPPORT_DIR" ]; then
    status_ok "PRU Software Support Package already present"
else
    echo "Installing PRU Software Support Package..."
    sudo mkdir -p /usr/lib/ti
    cd /usr/lib/ti
    sudo git clone https://git.ti.com/git/pru-software-support-package/pru-software-support-package.git
    status_ok "PRU Software Support Package installed"
fi

# ---------- STEP 4: ENVIRONMENT VARIABLES ----------
echo
echo "Setting environment variables..."

BASHRC="$HOME/.bashrc"

append_if_missing 'export PRU_CGT=/usr/share/ti/cgt-pru' "$BASHRC"
append_if_missing 'export PRU_SUPPORT=/usr/lib/ti/pru-software-support-package' "$BASHRC"
append_if_missing 'export PATH=$PATH:$PRU_CGT/bin' "$BASHRC"

source "$BASHRC"

status_ok "Environment variables configured"

# ---------- STEP 5: CLONE YOUR REPO ----------
echo
echo "Cloning PRU project repository..."

if [ -d "$GIT_CLONE_DIR" ]; then
    status_ok "Git repo already cloned: $GIT_CLONE_DIR"
else
    git clone "https://github.com/gowthamjothimani/emc-pru.git"
    status_ok "Git repo cloned"
fi

echo
echo "=============================="
echo " PRU SETUP COMPLETE ✅"
echo " Reopen terminal or run:"
echo "   source ~/.bashrc"
echo "=============================="
exit 0
