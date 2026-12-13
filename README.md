# Android 手机投屏到 OBS（视频 + 声音）实修笔记

> 把 Android 手机作为 OBS 的一个「源」——画面画中画 + 声音同步录入，同时电脑耳机也能听到手机声音。
>
> 实测环境：CachyOS / Linux 内核 7.3.8 / KDE Wayland / OBS Studio 33.0.3 / scrcpy 5.0.1 / Android 16（一加 PJD110）。

这是一篇**踩坑后总结的可复现指南**。如果你只想把手机画面投到 OBS，往上搜到的 `scrcpy --window-title` + 窗口捕获在 Wayland 下经常失效；本文用 **v4l2loopback 虚拟摄像头** 方案，绕开 Wayland 窗口捕获，画面和声音都稳。

---

## 0. 效果与原理

```
Android 手机 (WiFi)
   │  scrcpy (ADB classic TCP :5555)
   ├──视频──> v4l2loopback /dev/video9 ──> OBS「视频输入设备(V4L2)」源
   └──音频──> 虚拟 sink PhoneAudio
                    ├──> OBS「音频输入(PulseAudio)」源  → 直播/录像有声
                    └──> module-loopback → 电脑耳机     → 你能听到声音
```

为什么不用 Wi-Fi ADB 默认的 TLS 连接？

- Android 11+ 的「无线调试」走 `_adb-tls-connect._tcp`，TLS socket 会被系统周期性回收，**每 10~13 秒断一次**。
- 解决：用 `adb tcpip 5555` 切到**经典非 TLS TCP**，连接稳定不再掉线。

---

## 1. 前置依赖

```bash
# Arch / CachyOS
sudo pacman -S scrcpy android-tools obs-studio v4l2loopback-dkms v4l2-utils

# 手机：设置 → 开发者选项 → 开启「USB 调试」+「无线调试」
```

首次需要 USB 数据线连一次电脑（授权调试 + 下发 `adb tcpip 5555`）；之后可纯 WiFi。

---

## 2. 建立稳定的 ADB 连接

```bash
# USB 连着时下发 TCP 模式（只需一次，或手机重启后再做）
adb devices                 # 确认看到设备
adb tcpip 5555

# 之后用经典 TCP 连接（不是 mDNS 的 TLS 地址）
adb connect 192.168.x.x:5555
adb devices -l
```

> 关键：scrcpy 一定要 `-s 192.168.x.x:5555` 指定这个地址，别用 mDNS 的 `adb-xxxx._adb-tls-connect._tcp`。

---

## 3. 创建虚拟摄像头与音频设备

```bash
# 虚拟摄像头（注意：不要加 exclusive_caps=1，否则 OBS 和 scrcpy 抢设备导致 select timed out 刷屏）
sudo modprobe v4l2loopback devices=1 video_nr=9 card_label=PhoneMirror
sudo chmod 666 /dev/video9

# 专用音频 sink（让手机声音和电脑其他声音隔离，OBS 只录这个）
pactl load-module module-null-sink sink_name=PhoneAudio \
  sink_properties=device.description=PhoneAudio

# 把 PhoneAudio 的声音镜像到电脑耳机（这样你本地也能听到）
pactl load-module module-loopback \
  source=PhoneAudio.monitor \
  sink=<你的耳机sink> \
  latency_msec=100

# 查耳机 sink 名
pactl list short sinks
```

---

## 4. 启动 scrcpy（视频 + 声音）

```bash
PULSE_SINK=PhoneAudio scrcpy \
  -s 192.168.x.x:5555 \
  --v4l2-sink=/dev/video9 \
  --video-bit-rate=3M \
  --max-size=1280 \
  --hwdec=disabled \
  --video-codec=h264 \
  --audio-source=playback \
  --audio-codec=opus \
  --audio-buffer=50 \
  --stay-awake \
  --v4l2-buffer=100
```

参数说明：

| 参数 | 作用 |
|---|---|
| `--v4l2-sink=/dev/video9` | 输出到虚拟摄像头，而不是开一个窗口 |
| `--hwdec=disabled` | 禁用 VA-API 硬解，避免初始化断连 |
| `--audio-source=playback` | 抓手机播放声音，**手机扬声器保持有声**（`output` 源会让手机静音） |
| `--stay-awake` | 投屏时手机不休眠 |
| `--v4l2-buffer=100` | 加 100ms 缓冲抗抖动 |
| `--video-bit-rate=3M` | WiFi 下 1280 分辨率够用，太高会因丢包花屏 |

> `PULSE_SINK=PhoneAudio` 想让音频进虚拟 sink，但 PipeWire 的 stream-restore 可能记住旧设备。用下面的脚本强制搬运。

---

## 5. 修正音频路由（关键坑）

PipeWire 会记住 scrcpy 上次的音频输出设备，`PULSE_SINK` 不一定生效。需要主动把 scrcpy 的 sink-input 搬到 `PhoneAudio`：

```bash
# 找到 scrcpy 的 sink-input 编号
pactl list short sink-inputs
pactl list sink-inputs | grep -A25 'Sink Input #<编号>' | grep application.name

# 搬运
pactl move-sink-input <编号> PhoneAudio
```

脚本化见文末 `phone-mirror-daemon.sh` 配套的 `phone-audio-router.sh`。

---

## 6. OBS 添加源（用 WebSocket API 自动化）

Wayland 下 xdotool 点不动 OBS 窗口，直接改配置又会被运行中的 OBS 覆盖。最稳的方式是启用 OBS 内置 WebSocket（OBS 28+），用 API 加源。

### 6.1 启用 WebSocket

编辑 `~/.config/obs-studio/plugin_config/obs-websocket/config.json`：

```json
{
  "auth_required": false,
  "server_enabled": true,
  "server_port": 4455
}
```

重启 OBS。

### 6.2 视频源（V4L2）

> **巨坑**：OBS 33 的 v4l2 插件设置字段是 **`device_id`**，不是 `device`/`input`。写错会导致 `Start capture from `（空）→ 黑屏。

```json
{
  "op": 6,
  "d": {
    "requestType": "CreateInput",
    "requestId": 1,
    "requestData": {
      "sceneName": "场景 3",
      "inputName": "手机投屏",
      "inputKind": "v4l2_input",
      "inputSettings": {
        "device_id": "/dev/video9",
        "resolution": "1280x720",
        "framerate": 30,
        "auto_reset": false,
        "buffering": true,
        "timeout_frames": 30
      },
      "sourceEnabled": true
    }
  }
}
```

WebSocket 5.x 协议要点（自己写客户端时）：

- 握手：收 Hello(op=0) → 发 Identify(op=1, `{"rpcVersion":1}`) → 收 Identified(op=2)
- 请求：发 op=**6**（不是 0！），响应 op=**7**
- 请求体：`{"op":6,"d":{"requestType":...,"requestId":N,"requestData":{...}}}`

### 6.3 音频源

```json
{
  "requestType": "CreateInput",
  "requestData": {
    "sceneName": "场景 3",
    "inputName": "手机音频",
    "inputKind": "pulse_input_capture",
    "inputSettings": { "device_id": "PhoneAudio.monitor" }
  }
}
```

### 6.4 画中画布局

用 `SetSceneItemTransform`：

```json
{
  "sceneName": "场景 3",
  "sceneItemId": <id>,
  "sceneItemTransform": {
    "positionX": 1240, "positionY": 750,
    "scaleX": 0.5, "scaleY": 0.5
  }
}
```

1920×1080 画布 → 手机画面 1280×580 缩放到 640×290，放右下角。用 `SetSceneItemIndex` 置顶。

---

## 7. 守护脚本（断线自恢复 + 开机自启）

完整脚本见 [`phone-mirror-daemon.sh`](./phone-mirror-daemon.sh)。功能：

- scrcpy 退出自动重启
- ADB 掉线自动重连（TCP 5555 失效则重新 `adb tcpip 5555`）
- 自动创建 v4l2loopback / PhoneAudio sink / loopback
- 自动搬运 scrcpy 音频流

### 开 / 关（重要）

因为守护脚本会自动重启 scrcpy，直接 `kill scrcpy` 是关不掉的。用开关脚本 [`phone-mirror-ctl.sh`](./phone-mirror-ctl.sh)：

```bash
phone-mirror-ctl.sh stop     # 关闭：建 stop 标记 + kill scrcpy，守护脚本不再重启
phone-mirror-ctl.sh start    # 开启：删标记 + 拉起守护脚本
phone-mirror-ctl.sh status   # 查看状态
```

原理：守护脚本每轮检查 `~/.local/state/phone-mirror.stop`，存在就暂停，不启动 scrcpy。

开机自启（KDE）：`~/.config/autostart/phone-mirror.desktop`

```ini
[Desktop Entry]
Type=Application
Name=Phone Mirror (OBS)
Exec=/bin/bash -c 'while true; do /home/<user>/.local/bin/phone-mirror-daemon.sh; sleep 5; done'
Terminal=false
NoDisplay=true
```

---

## 8. 排错速查

| 现象 | 原因 | 解决 |
|---|---|---|
| 每 10~13 秒掉线 | Android 16 TLS 无线调试被回收 | `adb tcpip 5555` 走经典 TCP |
| OBS 源黑屏，日志 `Start capture from `（空） | v4l2 字段写成了 `device` | 用 `device_id` |
| `select timed out` 刷屏 | v4l2loopback 用了 `exclusive_caps=1` | 去掉该参数重建模块 |
| 花屏 `error while decoding MB` | WiFi 丢包 / 码率太高 | 降到 3M，或靠近路由器 |
| OBS 能录到声音但耳机听不到 | 音频只进了虚拟 sink | 加 `module-loopback` 到耳机 |
| `PULSE_SINK` 不生效 | PipeWire stream-restore 记忆设备 | `pactl move-sink-input` 强制搬运 |
| xdotool 点不动 OBS | KDE Wayland 输入隔离 | 用 OBS WebSocket API |

---

## 9. 验证命令

```bash
# 看手机画面是否进虚拟摄像头
ffmpeg -f v4l2 -i /dev/video9 -frames:v 1 -update 1 /tmp/frame.jpg

# 看音频是否在 PhoneAudio
timeout 2 parec --device=PhoneAudio.monitor --format=s16le --rate=48000 --channels=2 --latency-msec=100 | wc -c
# 非 0 且有信号即有声音

# 看 OBS 是否采集到
pactl list short source-outputs | grep PhoneAudio
```

---

## 其他条目

- **[tg-search/](tg-search/)** — TG 镜像全文搜索选型：24 个方案在 ARM 板子上的实测对比
  （Tantivy vs Turso，中文召回 100% 的配置陷阱）。
  独立仓库：https://github.com/lilyco-42/tg-search-research

---

## License

MIT
