#!/bin/bash
# Route scrcpy's audio stream to the dedicated PhoneAudio null sink
# so OBS can capture phone audio cleanly via PhoneAudio.monitor.
LOG="$HOME/.local/state/phone-mirror.log"

while true; do
  # Find scrcpy sink-input(s) not already on PhoneAudio
  PHONE_ID=$(pactl list short sinks 2>/dev/null | awk '$2=="PhoneAudio"{print $1}')
  if [ -n "$PHONE_ID" ]; then
    pactl list short sink-inputs 2>/dev/null | while read idx sink rest; do
      if [ "$sink" != "$PHONE_ID" ]; then
        app=$(pactl list sink-inputs 2>/dev/null | grep -A25 "Sink Input #$idx" | grep 'application.name' | head -1)
        case "$app" in
          *'"scrcpy"'*)
            pactl move-sink-input "$idx" PhoneAudio >/dev/null 2>&1
            echo "[$(date)] moved scrcpy audio stream $idx -> PhoneAudio" >> "$LOG"
            ;;
        esac
      fi
    done
  fi
  sleep 2
done
