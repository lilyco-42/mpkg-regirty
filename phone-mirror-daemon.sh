#!/bin/bash
# Keep scrcpy V4L2 sink alive for OBS phone mirroring.
# Uses stable classic TCP ADB (non-TLS) to avoid Android 16 TLS dropouts.
DEV=/dev/video9
IP=192.168.10.127
ADB_TARGET=$IP:5555
LOG="$HOME/.local/state/phone-mirror.log"
STOP_FILE="$HOME/.local/state/phone-mirror.stop"

mkdir -p "$(dirname "$LOG")"
echo "[$(date)] daemon started" >> "$LOG"

# Ensure dedicated audio sink exists for clean OBS capture
if ! pactl list short sinks 2>/dev/null | grep -q 'PhoneAudio'; then
  pactl load-module module-null-sink sink_name=PhoneAudio \
    sink_properties=device.description=PhoneAudio >/dev/null 2>&1
fi

# Route scrcpy audio -> PhoneAudio sink (survives PipeWire stream-restore)
if ! pgrep -f 'phone-audio-router.sh' >/dev/null 2>&1; then
  setsid /home/lilyco/.local/bin/phone-audio-router.sh >/dev/null 2>&1 < /dev/null &
fi

# If stop file already exists at startup, kill any running scrcpy and wait
if [ -e "$STOP_FILE" ]; then
  pkill -f "scrcpy -s $ADB_TARGET" 2>/dev/null
  echo "[$(date)] stop file present, not starting scrcpy" >> "$LOG"
fi

# Mirror PhoneAudio.monitor to the THI headset so you can hear phone sound locally
if ! pactl list short modules 2>/dev/null | grep -q 'module-loopback.*source=PhoneAudio.monitor'; then
  HEADSET=$(pactl list short sinks 2>/dev/null | awk '/THI_Headphone/{print $2; exit}')
  if [ -n "$HEADSET" ]; then
    pactl load-module module-loopback source=PhoneAudio.monitor sink="$HEADSET" \
      latency_msec=100 >/dev/null 2>&1
  fi
fi

while true; do
  # STOP SWITCH: if the stop file exists, do NOT (re)start scrcpy.
  if [ -e "$STOP_FILE" ]; then
    sleep 2
    continue
  fi

  # 1. v4l2loopback device (no exclusive_caps: allow scrcpy writer + OBS reader)
  if [ ! -e "$DEV" ]; then
    sudo modprobe v4l2loopback devices=1 video_nr=9 card_label=PhoneMirror 2>/dev/null
    sudo chmod 666 "$DEV" 2>/dev/null
  fi

  # 2. ensure ADB server running
  adb start-server >/dev/null 2>&1

  # 3. connect via stable TCP; if that fails, enable TCP mode over mDNS/TLS first
  if ! adb devices 2>/dev/null | grep -q "^$ADB_TARGET.*device"; then
    adb connect "$ADB_TARGET" >/dev/null 2>&1
    sleep 1
  fi
  if ! adb devices 2>/dev/null | grep -q "^$ADB_TARGET.*device"; then
    # mDNS TLS endpoint as fallback to issue `adb tcpip 5555`
    TLS=$(adb mdns services 2>/dev/null | awk '/_adb-tls-connect/ {print $NF; exit}')
    if [ -n "$TLS" ]; then
      adb connect "$TLS" >/dev/null 2>&1
      sleep 1
      adb -s "$TLS" tcpip 5555 >/dev/null 2>&1
      sleep 2
      adb disconnect "$TLS" >/dev/null 2>&1
    fi
    adb connect "$ADB_TARGET" >/dev/null 2>&1
    sleep 1
  fi

  # 4. run scrcpy (restarts automatically if it exits)
  #    Audio: playback source keeps phone speaker active, forwarded to the
  #    dedicated PhoneAudio null sink so OBS can capture it cleanly.
  PULSE_SINK=PhoneAudio scrcpy \
    -s "$ADB_TARGET" \
    --v4l2-sink="$DEV" \
    --video-bit-rate=3M \
    --max-size=1280 \
    --hwdec=disabled \
    --video-codec=h264 \
    --audio-source=playback \
    --audio-codec=opus \
    --audio-buffer=50 \
    --stay-awake \
    --v4l2-buffer=100 \
    >> "$LOG" 2>&1

  echo "[$(date)] scrcpy exited, restarting in 2s..." >> "$LOG"
  sleep 2
done
