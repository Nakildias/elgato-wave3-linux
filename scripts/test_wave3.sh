#!/usr/bin/env bash

ITERATIONS=30

echo "=== Searching for Elgato Wave:3 Card ==="
CARD_NAME=$(pactl list cards short | grep -i "Elgato" | awk '{print $2}' | head -n 1)

if [ -z "$CARD_NAME" ]; then
    echo "Error: Elgato Wave:3 card not found in pactl."
    exit 1
fi

echo "Found card: $CARD_NAME"

# Detect exact profile name
PRO_PROFILE=$(pactl list cards | grep -A 30 "$CARD_NAME" | grep -i "pro-audio" | head -n 1 | awk '{print $1}' | tr -d ':')

if [ -z "$PRO_PROFILE" ]; then
    PRO_PROFILE="output:analog-stereo+input:mono-fallback"
fi

echo "Target Profile: $PRO_PROFILE"

# Cache sudo authentication upfront for dmesg checks
sudo -v || exit 1

echo "Starting stress test ($ITERATIONS iterations)..."
echo "------------------------------------------------"

for ((i=1; i<=ITERATIONS; i++)); do
    echo -n "Iteration $i/$ITERATIONS: Switching profiles... "

    # 1. Disable interface (runs as regular user)
    pactl set-card-profile "$CARD_NAME" off
    sleep 0.2

    # 2. Re-enable target profile (runs as regular user)
    pactl set-card-profile "$CARD_NAME" "$PRO_PROFILE"
    sleep 0.3

    # 3. Check kernel log for errors (elevated)
    if sudo dmesg | tail -n 25 | grep -E -q "(usb_set_interface failed|-110)"; then
        echo -e "\n[FAIL] Kernel timeout (-110) detected in recent dmesg logs!"
        exit 1
    fi

    # 4. Check card presence (runs as regular user)
    if ! pactl list cards short | grep -q "$CARD_NAME"; then
        echo -e "\n[FAIL] Card dropped off PipeWire!"
        exit 1
    fi

    echo "OK"
done

echo "------------------------------------------------"
echo "=== TEST PASSED ==="
echo "Completed $ITERATIONS flips with zero hardware locks or dropped nodes."
