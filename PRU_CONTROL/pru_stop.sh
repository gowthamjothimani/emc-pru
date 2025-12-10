#!/bin/bash

echo "=== PRU Stop Script ==="

PRU0_STATE="/sys/class/remoteproc/remoteproc1/state"
PRU1_STATE="/sys/class/remoteproc/remoteproc2/state"

PRU0_STATUS=$(cat $PRU0_STATE 2>/dev/null)
PRU1_STATUS=$(cat $PRU1_STATE 2>/dev/null)

echo "PRU0: $PRU0_STATUS"
echo "PRU1: $PRU1_STATUS"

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

echo "=== PRU Stop Complete ==="
exit 0