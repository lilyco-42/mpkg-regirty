#!/bin/bash
# 控制手机投屏(OBS scrcpy)开关
# 用法:
#   phone-mirror-ctl stop    # 关闭并阻止自动重启
#   phone-mirror-ctl start   # 开启（恢复自动重启）
#   phone-mirror-ctl status  # 查看状态

STOP_FILE="$HOME/.local/state/phone-mirror.stop"
DAEMON="$HOME/.local/bin/phone-mirror-daemon.sh"

case "${1:-status}" in
  stop)
    touch "$STOP_FILE"
    pkill -f 'scrcpy -s 192.168.10.127:5555' 2>/dev/null
    echo "已停止手机投屏（守护脚本不会再重启）。"
    ;;
  start)
    rm -f "$STOP_FILE"
    if ! pgrep -f 'phone-mirror-daemon.sh' >/dev/null 2>&1; then
      setsid "$DAEMON" >/dev/null 2>&1 < /dev/null &
    fi
    echo "已开启手机投屏。"
    ;;
  status)
    if [ -e "$STOP_FILE" ]; then
      echo "状态：已关闭（stop 标记存在）"
    else
      echo "状态：开启"
    fi
    pgrep -a -f 'scrcpy -s 192.168.10.127:5555' | grep -v zsh || echo "scrcpy 未运行"
    ;;
  *)
    echo "用法: $0 {stop|start|status}"
    ;;
esac
