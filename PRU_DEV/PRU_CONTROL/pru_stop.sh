#!/bin/bash

echo "=== PRU Stop Script ==="

PRU0_STATUS=$(sudo config_pru -s 0 2>&1)
PRU1_STATUS=$(sudo config_pru -s 1 2>&1)

echo "PRU0: $PRU0_STATUS"
echo "PRU1: $PRU1_STATUS"

# Stop if running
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

echo "=== PRU Stop Complete ==="
exit 0
