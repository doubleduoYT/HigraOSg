# HigraOSg

**From block coding to a real operating system — now on Godot.**

HigraOSg is the Godot edition of HigraOS, the open-source operating system simulator by HGSoft (DoubDu). It continues HigraOSe, the Entry-based edition, and the HG OS series started in 2024. It is a simulation, not a bootable OS.

![Home screen](docs/img/home.png)

## Status

Development build **0.5.0g**, ported from HigraOSe v0.5.0e. Working today: floating windows (open/close animations, drag, double-click maximize, minimize to the dock), the terminal with its virtual filesystem, the compact dock, the HG quarter-circle launcher, the tray clock, home widgets (clock and Seoul weather via [Open-Meteo](https://open-meteo.com/)) and the charging animation. Music, Phone, Messages, HGAI, Settings, Calculator, Clock, Notes, Files and Weather apps open as "coming soon" windows and are being ported one by one. See [CHANGELOG.md](CHANGELOG.md).

## Running

Open `project.godot` in [Godot 4.3](https://godotengine.org/download) or newer (standard edition) and press ▶ (F5). Tests:

```bash
godot --headless --import
godot --headless --path . res://tests/run_tests.tscn
```

## Roadmap

1. ~~Finish HigraOSe on Entry.~~ (v0.5.0e)
2. Port HigraOS to Godot as HigraOSg. ← now
3. Explore Ubuntu-based HigraOSu and Arch-based HigraOSa.
4. Explore modified Linux and eventually an independent kernel.

## Development

DoubDu is project lead. Development happens in a private working repository with Claude; this repository receives the public builds.

## License

Open-source development is intended; the license has not been chosen yet. Until then, code and artwork remain © DoubDu. The art and sounds in `assets/entry/` and `assets/icons/` were made for HigraOS by DoubDu. Fonts (Comfortaa, Noto Sans KR, Noto Sans Mono) are under the SIL Open Font License 1.1 — see `assets/fonts/OFL-*.txt`.
