# Pulseline

A lightweight, native macOS menu bar system monitor for CPU, GPU, RAM, network, disk, battery, and top resource-hungry apps — with zero permissions, zero background helpers, and zero telemetry.

## Features

- **Single compact menu bar item** with three display styles: compact text, two lines, or mini sparkline charts.
- **Expandable popover** with 2-minute (60-point) sparklines for CPU, GPU, RAM, and network throughput.
- **CPU**: total %, user/system/idle breakdown, Apple Silicon Performance & Efficiency core breakdown, load averages, uptime.
- **GPU**: utilization % and in-use memory (automatically hidden if unavailable).
- **RAM**: used/total, Activity Monitor memory pressure (Normal / Warning / Critical), App / Wired / Compressed / Cached breakdown, and swap usage.
- **Network**: 64-bit interface byte counters (`NET_RT_IFLIST2`), primary interface & local IPv4, session totals, Bytes/s or Bits/s.
- **Disk**: mounted volume capacities and internal read/write throughput (`IOBlockStorageDriver`).
- **Battery**: charge %, charging/discharging state, time remaining, watts, health %, cycle count, adapter watts (automatically hidden on desktop Macs).
- **Top Apps**: top 5 CPU and top 5 RAM apps grouped by app bundle, with safe Quit (and Option-click Force Quit with confirmation). Only sampled while the popover is open.
- **7 languages**: English, Tiếng Việt, Español, Français, Deutsch, 日本語, 简体中文.

> Looking for temperatures and fan control? Check out [**Fanline**](https://github.com/tikacrazy/fanline).

## Comparison

| | Pulseline | Stats | iStat Menus |
|---|---|---|---|
| **Price** | Free & open source | Free & open source | Paid |
| **Permissions required** | None | None for basic metrics | None for basic metrics |
| **Root helper / daemon** | No | Optional | Yes (for full sensors) |
| **Per-app Quit / Force Quit** | Yes (in popover) | No | No |
| **Temperatures & Fan control** | No (see Fanline) | Yes | Yes |
| **Languages** | 7 | 20+ | 15+ |

## Privacy

- **Zero permissions required**: no Accessibility, no Screen Recording, no Location, no password, no root helper.
- **Zero network connections** except optional daily update checks to `api.github.com`.
- No public IP lookup (avoids external requests) and no Wi-Fi SSID lookup (avoids Location permission).

## Tested Hardware

- **Mac mini M4 (`Mac16,10`), macOS 26.2**: CPU, GPU, RAM, Network, Disk, Top Apps, and desktop battery-hide behavior verified.
- **Battery metrics**: *not yet tested on a real MacBook*; verified against unit-test fixtures modeled on MacBook Air and MacBook Pro IORegistry dictionaries.

## Build from Source

Requires macOS 14.0+ and Xcode Command Line Tools (`clang`).

```bash
make build
make test
make install
```
