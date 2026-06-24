# LDS Diagram Tool — Project Context

## Getting Started (for new sessions)

1. Project lives at `/local/home/drautb/scratch/2026-06-18-data-modeling-tool`
2. If `godot-test` Docker image doesn't exist, rebuild it:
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
3. After every export, apply HTML patches (loading screen, favicon) — see Build/Export Commands below.
4. For visual iteration: temporarily add `ScreenshotHelper="*res://scripts/screenshot_helper.gd"` as an `[autoload]` in project.godot, run with xvfb, inspect `test_screenshot.png`, then **remove the autoload before exporting** (it calls `quit()` after 10 frames).
5. Format code with `gdformat scripts/*.gd` before committing.
6. The Godot binary requires glibc 2.28+ (Amazon Linux 2 is too old) — always run via Docker.

## Overview

Interactive diagramming tool for constructing Logical Data Structure (LDS) diagrams from the Carlis & Maguire "Mastering Data Modeling" methodology. The tool auto-generates natural language "readings" of the diagram.

## Tech Stack

- **Engine**: Godot 4.7, GDScript
- **Export target**: WASM (web page), also runs on desktop
- **Renderer**: GL Compatibility
- **Formatting**: gdtoolkit (`gdformat`, 4 spaces, config in `gdformatrc`)
- **Build/Export**: Docker container with xvfb + mesa for headless screenshot iteration

## Current State

### Implemented Features

**Entities:**
- Right-click canvas to place entities
- Drag handle bar to reposition (visually distinct darker color)
- Inline editing: entity name (centered), attributes (with expand-to-text)
- ID toggle per attribute (gold "ID" button + gold underline)
- Add/remove attributes with compact green +/red × buttons
- Select entity (blue highlight) → Delete key to remove
- Entity boxes expand to fit long attribute names

**Relationships:**
- Shift+click two entities to connect
- Lines drawn edge-to-edge (ray-box intersection)
- Click a line to select (cyan) → Delete to remove
- Cardinality: left-click line end toggles crow's foot (many), right-click toggles identifier bar
- Gold color for mandatory/identifier bars (consistent with attribute ID)
- Verb phrases: inline editable labels on each line (at 20%/80% positions)
- Labels positioned on opposite sides using trigonometric clearance calculation
- Verb labels toggle (checkbox in toolbar)
- Endpoint zones toggle (checkbox in toolbar, shows clickable radius)
- Auto-remove relationships when entities are deleted

**Reading Panel (left side):**
- Shows entity reading on hover with BBCode colored text (cyan=entities, green=attributes)
- Bullet 1: "About each X, we remember its A, its B, and its C."
- Bullet 2: "Each X is identified by its A." (or "combination of...")
- "Or:" alternate section with uniqueness/combination rules
- Pluralization engine (handles -s, -es, -ies)
- Controls reference always visible at bottom (separate panel section)
- Resizable horizontally (drag right edge)

**Tab System:**
- Native Godot TabBar with close buttons on all tabs
- + button to add new tabs
- Double-click tab name to rename (prevents duplicates)
- Close tab saves but doesn't delete file
- Open dialog to re-open saved diagrams (with delete button)
- First launch creates "Sample" tab with order management example

**Persistence:**
- Auto-save every 30 seconds
- Manual Save button (enabled when dirty, disabled after save)
- Saves to `user://diagrams/<title>.json` (IndexedDB on web)
- workspace.json saves open tabs, active tab, and toggle states
- Clipboard Export/Import buttons (cross-platform)

**Layout:**
- Force-directed auto-arrange (box-aware repulsion, respects verb label widths)
- Canvas panning (left-drag empty space)
- Entity drag clamping (stays mostly within canvas)

**UI/Chrome:**
- Dark theme (custom minimal theme resource)
- Toolbar: Open, Save, Import, Export, Arrange, Endpoint zones, Verb labels
- Tab row below toolbar (indented to match reading panel width)
- Custom loading screen (no Godot logo, dark background)
- Custom favicon (ER diagram icon)
- Stretch mode disabled (larger screens get more space)

### Not Yet Implemented
- See TODO.md

## File Structure

```
project.godot              # Godot project config
export_presets.cfg         # WASM export configuration
gdformatrc                 # gdformat config (4 spaces, line length 100)
scenes/
  main.tscn                # Main scene: toolbar, tabs, canvas, reading panel, open dialog
  entity.tscn              # Entity node (instanced per entity)
  attribute_row.tscn       # Attribute row (LineEdit + ID button + × button)
  relationship.tscn        # Relationship line node
  test_scene.tscn          # Visual test scene for screenshot iteration
scripts/
  main.gd                  # App controller: tabs, input, layout, persistence
  entity.gd                # Entity data, inline editing, drag, selection, reading generation
  attribute_row.gd         # Attribute row: ID toggle, underline, compact buttons
  relationship.gd          # Line drawing, cardinality markers, verb labels, hit testing
  diagram_serializer.gd    # JSON serialization/deserialization of diagrams
  screenshot_helper.gd     # Autoload for headless screenshot capture (not in export)
  test_scene.gd            # Test scene script
styles/
  lineedit_flat.tres       # Invisible LineEdit style (no border)
  entity_selected.tres     # Entity selected state (blue border)
theme/
  minimal.tres             # Project-wide dark theme
export/                    # WASM build output (serve with http server)
  favicon.png              # Custom ER diagram favicon
CONTEXT.md                 # This file
TODO.md                    # Feature backlog
GODOT_SCREENSHOT_GUIDE.md  # How to iterate visually via Docker+Xvfb
Godot_v4.7-stable_linux.x86_64  # Godot binary (don't commit)
```

## Key Design Decisions

- Entities are PanelContainers with VBox layout (drag handle + content margin + attributes)
- Relationships are Node2D children of canvas using `_draw()` for lines/markers
- Verb labels are LineEdit children of the relationship Node2D, repositioned every frame
- Tab switching uses `tab_clicked` signal only (no `tab_changed` to avoid signal loops)
- Auto-save timer in `_process`, delayed 5s on startup to avoid overwriting loaded data
- `_mark_dirty()` enables Save button; auto-save and manual save both clear dirty state
- Serialize/deserialize via static `DiagramSerializer` class (RefCounted)
- Relationship verb labels synced from variable to label with `set_block_signals` to prevent loops
- Label positioning uses trigonometric clearance: `(w/2)*|sin θ| + (h/2)*|cos θ|`
- Entity selection serves as connection-start indicator for Shift+click workflow

## LDS Reading Rules

Each entity reading has two sections:

**Section 1 (bullets):**
- "About each X, we remember its A, its B, and its C." (attributes + related entities)
- "Each X is identified by its A." or "...combination of its A and its B."

**Section 2 ("Or:" alternate):**
- Repeats bullet 1
- "About each X, we must remember its A."
- "No two Xs can have the same A." (single ID)
- Or for multiple IDs:
  - "No two Xs can have the same values for A and B."
  - "Any two Xs can have the same values for any (n-1) of A and B."

**Identity composition:** ID-marked attributes + relationships where this entity's end has an identifier bar.

**Pluralization rules:** -s default, -es for s/sh/ch/x/z endings, -ies for consonant+y.

## Build/Export Commands

```bash
# Export to WASM
docker run --rm -v "$(pwd)":/project -v "$HOME/.local/share/godot/export_templates":/root/.local/share/godot/export_templates -w /project godot-test bash -c "./Godot_v4.7-stable_linux.x86_64 --headless --export-release 'Web' export/index.html"

# Post-export HTML patches
sed -i 's|show-image--true fullsize--true use-filter--true" src="index.png"|show-image--false" src=""|' export/index.html
sed -i 's|background-color: #242424;|background-color: #2b2b30;|' export/index.html
sed -i 's|width: 50%;|width: 30%;|' export/index.html
sed -i 's|href="index.icon.png"|href="favicon.png"|' export/index.html

# Screenshot iteration (add ScreenshotHelper autoload to project.godot first)
docker run --rm -v "$(pwd)":/project -w /project -e LIBGL_ALWAYS_SOFTWARE=1 -e MESA_GL_VERSION_OVERRIDE=3.3 godot-test bash -c "timeout 15 xvfb-run -a -s '-screen 0 1280x720x24' ./Godot_v4.7-stable_linux.x86_64 --display-driver x11 --rendering-driver opengl3 2>&1"

# Format
gdformat scripts/*.gd

# Zip for distribution
zip -r lds-diagram-tool.zip . -x "./Godot_v4.7*" -x "./export/*" -x "./.godot/*" -x "./test_screenshot.png" -x "./core.*"
```
