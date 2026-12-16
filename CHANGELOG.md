# Changelog

## [1.0.1]

- Update popover labels and sparklines in place instead of rebuilding views every 2 seconds, eliminating scroll jitter and keeping RAM under 50 MB.
- Cache 16×16 app icons in ProcessMetrics and add Top Apps tabs (`CPU`, `RAM`, and `Energy (est.)` on battery Macs) with instant `⌥` Force Quit toggle.
- Hide Battery toggles in Settings and hide the Energy tab on desktop Macs without a battery.
- Replace cryptic header icon buttons with clear rounded footer buttons and show a helpful status alert when Fanline is already running.

## [1.0.0]

- Initial release of Pulseline.
- Menu bar system monitor (CPU, GPU, RAM, Network, Disk, Battery) in a single compact status item with Compact Text, Two Lines, and Mini Chart styles.
- Expandable popover with 60-point sparklines and Top Apps (Top 5 CPU / Top 5 RAM) with safe Quit and Option-click Force Quit.
- Settings window via SettingsKit with Launch at Login, 7-language switcher, refresh interval (1s/2s/5s), network units (Bytes/Bits), and color thresholds.
- Zero permissions, zero root helpers, zero telemetry.
