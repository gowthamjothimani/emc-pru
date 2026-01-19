#!/bin/bash

echo "=== PRU Start Script ==="

PRU0_FW="/lib/firmware/am335x-pru0-fw"
PRU1_FW="/lib/firmware/am335x-pru1-fw"

PRU0_STATE="/sys/class/remoteproc/remoteproc1/state"
PRU1_STATE="/sys/class/remoteproc/remoteproc2/state"

# -----------------------
# Check PRU current state
# -----------------------
echo "[1] Checking PRU status..."

PRU0_STATUS=$(cat $PRU0_STATE 2>/dev/null)
PRU1_STATUS=$(cat $PRU1_STATE 2>/dev/null)

echo "PRU0: $PRU0_STATUS"
echo "PRU1: $PRU1_STATUS"

# -----------------------
# Stop running PRUs
# -----------------------
if [[ "$PRU0_STATUS" == "running" ]]; then
    echo "Stopping PRU0..."
    echo 'stop' | sudo tee $PRU0_STATE
else
    echo "PRU0 already offline."
fi

if [[ "$PRU1_STATUS" == "running" ]]; then
    echo "Stopping PRU1..."
    echo 'stop' | sudo tee $PRU1_STATE
else
    echo "PRU1 already offline."
fi

# -----------------------
# Remove firmware files
# -----------------------
echo "[2] Cleaning firmware..."

if [[ -f "$PRU0_FW" ]]; then
    echo "Removing $PRU0_FW"
    sudo rm "$PRU0_FW"
else
    echo "No PRU0 FW file. Skipping."
fi

if [[ -f "$PRU1_FW" ]]; then
    echo "Removing $PRU1_FW"
    sudo rm "$PRU1_FW"
else
    echo "No PRU1 FW file. Skipping."
fi

# -----------------------
# Build PRU0 (IN reader)
# -----------------------
echo "[3] Building PRU_C_IN..."

cd PRU_C_IN || { echo "ERROR: Folder PRU_C_IN not found!"; exit 1; }

if [[ -d "gen" ]]; then
    echo "Removing gen folder..."
    rm -rf gen
fi

sudo env PRU_CGT=/usr/share/ti/cgt-pru make

if [[ -f "gen/PRU_C_IN.out" ]]; then
    echo "Copying firmware to PRU0..."
    sudo cp gen/PRU_C_IN.out "$PRU0_FW"
else
    echo "ERROR: PRU_C_IN.out not found. Build failed!"
    exit 1
fi

cd ..

# -----------------------
# Build PRU1 (OUT reader)
# -----------------------
echo "[4] Building PRU_C_OUT..."

cd PRU_C_OUT || { echo "ERROR: Folder PRU_C_OUT not found!"; exit 1; }

if [[ -d "gen" ]]; then
    echo "Removing gen folder..."
    rm -rf gen
fi

sudo env PRU_CGT=/usr/share/ti/cgt-pru make

if [[ -f "gen/PRU_C_OUT.out" ]]; then
    echo "Copying firmware to PRU1..."
    sudo cp gen/PRU_C_OUT.out "$PRU1_FW"
else
    echo "ERROR: PRU_C_OUT.out not found. Build failed!"
    exit 1
fi

cd ..

# -----------------------
# Start PRUs
# -----------------------
echo "[5] Starting PRUs..."

echo 'start' | sudo tee $PRU0_STATE
echo 'start' | sudo tee $PRU1_STATE

sleep 0.4

# -----------------------
# Final status
# -----------------------
echo "[6] Final PRU Status:"
echo "PRU0 → $(cat $PRU0_STATE)"
echo "PRU1 → $(cat $PRU1_STATE)"

# -----------------------
# Configure PRU pins
# -----------------------
echo "[7] Configuring PRU pins..."

config_pin P8_15 pruin
config_pin P8_16 pruin
config_pin P8_39 pruin
config_pin P8_40 pruin

echo "PRU pins configured."

echo "=== PRU Start Complete ==="
exit 0