# 4x4 Trails

Explore a mountain valley in a small 4x4, or race round it. There is a 2.8 km trail, two lakes, steep ground to climb and 12 places to find.

**[Play it in your browser](https://kushagraathale.github.io/4x4-Trails/)**

![The car on the trail](docs_img/1_trail.jpg)

You need a keyboard or a gamepad. The download is about 32 MB. The first visit can take up to half a minute to prepare the graphics; later visits are quick.

## Controls

| Key | Does |
| --- | --- |
| W S or ↑ ↓ | drive, brake, reverse |
| A D or ← → | steer |
| Space | handbrake |
| G | race, or pause a race |
| M or Tab | map |
| C | change camera (drag the mouse to look around) |
| T | 2H, 4H or 4L; use 4L for steep climbs |
| L | headlights |
| R | back to the trail |
| F | full screen |
| H | show the controls |

A gamepad works too: triggers to drive and brake, left stick to steer.

## How to play

Places you have not found yet show as **?** on the compass and the map. Lookouts and high ground reveal where others are. The map fills in as you drive, and your progress is saved on your own device.

| | |
| --- | --- |
| ![Old Chorten](docs_img/3_old_chorten.jpg) | ![The map](docs_img/4_map.jpg) |

## Racing

Press **G** or click **Race**. Both races are one lap of the trail, and leaving one puts you back where you were exploring.

- **Race the clock:** gold is 2:30, silver is 2:45 and bronze is 3:20. After your first lap you also see how far ahead or behind your best you are.
- **Race 3 drivers:** you start last, behind Tara, Kabir and Meher. Tara is the quickest. They slow down a little when they are far ahead of you.

Short cuts do not count. If you leave the trail, drive back or press **R**.

![Racing three other drivers](docs_img/6_race.jpg)

## Run it on your computer

Open the folder in [Godot 4.8](https://godotengine.org) and press Play. The desktop version has better lighting, shadows and textures than the browser version.

## Change it and publish again

1. If you changed anything in `assets/car` or `assets/world`, remake the light browser files:
   `godot --headless --path . -s res://tools/web_assets.gd`
2. Export the **Web** preset to `build/web/index.html`. This needs Godot's web export template.
3. Copy `docs_img/2_jimny.jpg` to `build/web/cover.jpg`.
4. Push the contents of `build/web` to the `gh-pages` branch.

| Folder | What is in it |
| --- | --- |
| `scripts` | the car, the world, places to find, racing and the other drivers, the dials and map, sound |
| `shaders` | ground, grass, trees, paint, water, sky |
| `assets/car`, `assets/world`, `assets/audio` | desktop models, textures, land and sounds |
| `assets/web` | lighter copies for the browser version |
| `tests` | automatic checks, including ones that drive to every place and run whole races |

This is a fan-made project. It is not connected with or endorsed by Suzuki or Maruti Suzuki.
