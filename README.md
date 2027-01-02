# HigraOSg

**From block coding to a real operating system — now on Godot.**

HigraOSg is the Godot edition of HigraOS, the open-source operating system simulator by HGSoft (DoubDu). It continues HigraOSe, the Entry-based edition, and the HG OS series started in 2024. It is a simulation, not a bootable OS.

![Home screen](docs/img/home.png)

## Status

**v1.6.0g.** 23 apps (shell, music, phone, messages, HGAI, settings, calculator, clock, notes, files, weather, paint, calendar, photos, to-do, recorder, budget, contacts, diary and more), floating windows with split screen and virtual desktops, a command bar, notifications (also as real Android notifications), multiple users, and HGAI with the on-device HGAIM model. Korean, English, Japanese and Chinese. See [CHANGELOG.md](CHANGELOG.md).

Builds (Android APK and web) are attached to the [releases](../../releases).

## Running

Open `project.godot` in [Godot 4.3](https://godotengine.org/download) (standard edition) and press ▶ (F5). Tests:

```bash
godot --headless --import
godot --headless --path . res://tests/run_tests.tscn
```

## Roadmap

1. ~~Finish HigraOSe on Entry.~~ (v0.5.0e)
2. ~~Port HigraOS to Godot as HigraOSg.~~ (v1.5.0g)
3. A HigraOS launcher for Android, then a Linux-based HigraOS.
4. Explore modified Linux and eventually an independent kernel.

## Development

DoubDu is project lead. Development happens in a private working repository with Claude; this repository receives the public source and builds.

## License

Open-source development is intended; the license has not been chosen yet. Until then, code and artwork remain © DoubDu. The art and sounds in `assets/` were made for HigraOS by DoubDu, except:

- Music: *Luminous* by Roa (`assets/music/`)
- Fonts: Comfortaa, Noto Sans KR · SC · Mono — SIL Open Font License 1.1 (`assets/fonts/OFL-*.txt`)
- HGAIM model: DoubDu's [HGAIMeow](https://github.com/doubleduoYT/HGAIMeow)
- Weather data: [Open-Meteo](https://open-meteo.com/)
