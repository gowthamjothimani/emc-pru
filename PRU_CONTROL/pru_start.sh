#!/bin/bash

echo "=== PRU Start Script ==="

PRU0_FW="/lib/firmware/am335x-pru0-fw"
PRU1_FW="/lib/firmware/am335x-pru1-fw"

# Check current PRU status
echo "[1] Checking PRU status..."

PRU0_STATUS=$(sudo config_pru -s 0 2>&1)
PRU1_STATUS=$(sudo config_pru -s 1 2>&1)

echo "PRU0: $PRU0_STATUS"
echo "PRU1: $PRU1_STATUS"

# Stop PRU0/1 if running
if [[ "$PRU0_STATUS" == *"running"* ]]; then
    echo "Stopping PRU0..."
    sudo config_pru -d 0
else
    echo "PRU0 already offline."
fi

if [[ "$PRU1_STATUS" == *"running"* ]]; then
    echo "Stopping PRU1..."
    sudo config_pru -d 1
else
    echo "PRU1 already offline."
fi

# Remove firmware files if present
echo "[2] Cleaning firmware..."

if [[ -f "$PRU0_FW" ]]; then
    echo "Removing $PRU0_FW"
    sudo rm "$PRU0_FW"
else
    echo "$PRU0_FW not found. Skipping."
fi

if [[ -f "$PRU1_FW" ]]; then
    echo "Removing $PRU1_FW"
    sudo rm "$PRU1_FW"
else
    echo "$PRU1_FW not found. Skipping."
fi

# Build PRU0 firmware
echo "[3] Building PRU0 firmware..."

cd PRU0_C || exit

if [[ -d "gen" ]]; then
    echo "Removing PRU0_C/gen folder..."
    rm -rf gen
else
    echo "No gen folder in PRU0_C. Skipping."
fi

sudo env PRU_CGT=/usr/share/ti/cgt-pru make

if [[ -f "gen/PRU_C.out" ]]; then
    echo "Copying PRU0 firmware..."
    sudo cp gen/PRU_C.out "$PRU0_FW"
else
    echo "Error: gen/PRU_C.out not found! Build failed."
    exit 1
fi

cd ..

# Build PRU1 firmware
echo "[4] Building PRU1 firmware..."

cd PRU1_C || exit

if [[ -d "gen" ]]; then
    echo "Removing PRU1_C/gen folder..."
    rm -rf gen
else
    echo "No gen folder in PRU1_C. Skipping."
fi

sudo env PRU_CGT=/usr/share/ti/cgt-pru make

if [[ -f "gen/PRU_C.out" ]]; then
    echo "Copying PRU1 firmware..."
    sudo cp gen/PRU_C.out "$PRU1_FW"
else
    echo "Error: gen/PRU_C.out not found! Build failed."
    exit 1
fi

cd ..

# config-pin 
echo "[5] Configuring pins..."

sudo config-pin P8_15 pruin
sudo config-pin P8_16 pruin
sudo config-pin P8_39 pruin
sudo config-pin P8_40 pruin

# Start PRU0 and PRU1
echo "[6] Starting PRUs..."

sudo config_pru -e 0
sudo config_pru -e 1

sleep 0.5

# Final status check
echo "[7] Final status:"

echo "PRU0 → $(sudo config_pru -s 0)"
echo "PRU1 → $(sudo config_pru -s 1)"

echo "=== PRU Start Complete ==="
exit 0
