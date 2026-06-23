# Godot Visual Iteration via Screenshots

A guide for iterating on Godot UI/visual design without a display, using Docker + Xvfb + Mesa software rendering to capture screenshots programmatically.

## Why

When developing on a headless server (e.g., Amazon Linux 2 Cloud Desktop), you can't run Godot with a real display. But you still need to see what your UI looks like to iterate on styling. This approach renders your scene in a virtual framebuffer and saves a screenshot as a PNG.

## Prerequisites

- Docker installed on the host
- Godot Linux binary (downloaded from GitHub releases)
- Host glibc may be too old for Godot — Docker handles this

## Setup (one-time)

### 1. Build the Docker image

```bash
docker build -t godot-test -f - . <<'EOF'
FROM ubuntu:22.04
RUN apt-get update -qq && apt-get install -y -qq \
  xvfb libgl1-mesa-dri libgl1-mesa-glx libegl-mesa0 \
  libglib2.0-0 libx11-6 libxcursor1 libxinerama1 \
  libxrandr2 libxi6 libxext6 libxfixes3 > /dev/null 2>&1
ENV LIBGL_ALWAYS_SOFTWARE=1
ENV MESA_GL_VERSION_OVERRIDE=3.3
EOF
```

### 2. Download Godot binary

```bash
wget -q "https://github.com/godotengine/godot/releases/download/4.7-stable/Godot_v4.7-stable_linux.x86_64.zip" -O godot.zip
unzip -o godot.zip
```

### 3. Download and install export templates (only needed for WASM export)

```bash
wget -q "https://github.com/godotengine/godot/releases/download/4.7-stable/Godot_v4.7-stable_export_templates.tpz" -O templates.tpz
mkdir -p ~/.local/share/godot/export_templates/4.7.stable
unzip -o templates.tpz "templates/web*" -d /tmp/godot_templates
cp /tmp/godot_templates/templates/web* ~/.local/share/godot/export_templates/4.7.stable/
```

## Creating a Test Scene

Create a dedicated test scene that:
1. Instantiates the UI you want to inspect
2. Populates it with sample data
3. Waits a few frames for layout to settle
4. Captures a screenshot and quits

```gdscript
# scripts/test_scene.gd
extends Control

const EntityScene = preload("res://scenes/entity.tscn")

var _frames := 0
var _setup_done := false


func _ready() -> void:
    var entity = EntityScene.instantiate()
    entity.position = Vector2(50, 30)
    add_child(entity)


func _process(_delta: float) -> void:
    _frames += 1
    # Setup on frame 2 (node is fully in tree and ready)
    if _frames == 2 and not _setup_done:
        _setup_done = true
        var entity = get_child(0)
        # Populate with test data
        entity.name_edit.text = "Customer"
        entity.entity_name = "Customer"
        entity.attributes = ["name", "email", "phone"] as Array[String]
        entity._rebuild_attrs()
    # Screenshot on frame 5 (layout fully settled)
    if _frames == 5:
        var image = get_viewport().get_texture().get_image()
        if image:
            image.save_png("/project/test_screenshot.png")
            print("Screenshot saved!")
        else:
            print("ERROR: Could not get viewport image")
        get_tree().quit()
```

Key points:
- Use `_process` with a frame counter, not `await`, for reliability
- Set data on frame 2+ (after `_ready` completes for all children)
- Capture on frame 5+ (gives layout time to settle)
- Always call `get_tree().quit()` to exit
- Save to `/project/` path (mapped volume root in Docker)

## Running the Test

```bash
rm -f test_screenshot.png && \
docker run --rm \
  -v "$(pwd)":/project \
  -w /project \
  -e LIBGL_ALWAYS_SOFTWARE=1 \
  -e MESA_GL_VERSION_OVERRIDE=3.3 \
  godot-test \
  bash -c "timeout 15 xvfb-run -a -s '-screen 0 1280x720x24' \
    ./Godot_v4.7-stable_linux.x86_64 --display-driver x11 \
    --rendering-driver opengl3 scenes/test_scene.tscn 2>&1" \
  | grep -E "Screenshot|SCRIPT ERROR"
sudo chown $(whoami) test_screenshot.png
```

Key flags:
- `timeout 15` — inside the container, kills if scene hangs
- `xvfb-run -a -s '-screen 0 1280x720x24'` — virtual display at 1280×720
- `--display-driver x11` — forces X11 (not Wayland)
- `--rendering-driver opengl3` — uses Mesa software GL
- Save path is `/project/...` which maps to your project directory

## Iteration Loop

1. Make style/layout changes to `.tres` files or `.tscn` scenes
2. Run the docker command above
3. Inspect `test_screenshot.png`
4. Repeat until satisfied

The cycle takes ~3-5 seconds per iteration.

## Exporting to WASM

Once visual iteration is complete, export for the browser:

```bash
docker run --rm \
  -v "$(pwd)":/project \
  -v "$HOME/.local/share/godot/export_templates":/root/.local/share/godot/export_templates \
  -w /project \
  godot-test \
  bash -c "./Godot_v4.7-stable_linux.x86_64 --headless --export-release 'Web' export/index.html"
sudo chown -R $(whoami) export/
```

Then serve locally:
```bash
cd export && python3 -m http.server 8080
```

## Troubleshooting

| Problem | Solution |
|---------|----------|
| "Display driver x11 failed" | Install libx11-6, libxcursor1, libxinerama1, libxrandr2, libxi6 |
| "GLIBC not found" | Run inside Docker (Ubuntu 22.04+) |
| Scene hangs (timeout) | Ensure `get_tree().quit()` runs unconditionally after screenshot |
| Black screenshot | Wait more frames before capture (increase frame counter) |
| "Could not get viewport image" | Don't use `--headless` flag, use `--display-driver x11` with xvfb |
| Typed array assignment error | Use `as Array[Type]` cast: `["a", "b"] as Array[String]` |
| Fontconfig warnings | Harmless — Mesa doesn't need system fonts |
| Audio driver warnings | Harmless — no audio needed for screenshots |

## Notes

- `--headless` mode cannot render visuals (no viewport texture). Always use xvfb + x11.
- The `timeout` MUST be inside the Docker container. Host-side `timeout` doesn't reliably kill Docker processes.
- Screenshots are saved as the container user (root). Use `sudo chown` after.
- For complex multi-scene tests, create separate test scenes per component.


## Formatting and Linting

Uses `gdtoolkit` (pip package) since Godot's CLI has no built-in formatter.

### Setup

```bash
pip3 install gdtoolkit
```

### Usage

```bash
gdformat scripts/*.gd      # auto-format all scripts
gdformat --check scripts/   # check without modifying (CI-friendly)
gdformat --diff scripts/    # show what would change
gdlint scripts/*.gd         # lint for style issues
```

### Configuration

gdformat is intentionally "uncompromising" — only two settings are configurable.
Create a `gdformatrc` in the project root:

```bash
gdformat --dump-default-config
```

Config options (`gdformatrc`):
```yaml
line_length: 100          # max characters per line
use_spaces: null          # null=tabs, integer=number of spaces
excluded_directories:
  .git:
```

Everything else (spacing, blank lines, brace style) follows the official GDScript style guide automatically.

## Packaging the Project

To create a portable zip of the project source (excluding binaries, cache, and build output):

```bash
zip -r project-name.zip . \
  -x "./Godot_v4.7-stable_linux.x86_64" \
  -x "./export/*" \
  -x "./.godot/*" \
  -x "./test_screenshot.png" \
  -x "./core.*" \
  -x "./test_frame.wav" \
  -x "./test_frame.wav.import" \
  -x "./test_screenshot.png.import"
```

This includes:
- All source code (scripts/, scenes/, styles/, theme/)
- Project config (project.godot, export_presets.cfg)
- Documentation (CONTEXT.md, GODOT_SCREENSHOT_GUIDE.md)

This excludes:
- Godot binary (download separately for your platform)
- Export output (regenerate with the export command above)
- `.godot/` cache (regenerated on first open)
- Core dumps and temp files

To restore on another machine: unzip, download the Godot binary, and open the folder in Godot 4.7.
