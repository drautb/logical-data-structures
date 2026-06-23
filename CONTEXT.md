# LDS Diagram Tool — Project Context

## Overview

Interactive diagramming tool for constructing Logical Data Structure (LDS) diagrams from the Carlis & Maguire "Mastering Data Modeling" methodology. The tool auto-generates natural language "readings" of the diagram.

## Tech Stack

- **Engine**: Godot 4.7, GDScript
- **Export target**: WASM (web page)
- **Renderer**: GL Compatibility

## Current State (v1)

Entities only — no relationships yet.

### Implemented
- Right-click canvas to place entities
- Drag entities to reposition
- Left-click to select (cyan highlight)
- Left-click empty space to deselect
- Edit panel (right side): rename entity, add/remove/edit attributes
- "View Full Diagram" button shows a popup with entity readings
- Entity drawn as classic ER-style box (header + attribute list)

### Not Yet Implemented
- Relationships (lines between entities with cardinality/optionality)
- Sentence generation using LDS reading pattern: "Each <A> <cardinality> <verb> <B>"
- Marking attributes as identifiers (keys)
- Supertype/subtype hierarchies
- JSON save/load persistence
- Delete entity

## LDS Reading Rules (for future relationship implementation)

Each relationship produces two sentences (one per direction):
```
Each <Entity A> <must|may> <verb phrase> <exactly one|at most one|one or more|zero or more> <Entity B>
```

Cardinality notation mapping:
| Symbol | Reading |
|--------|---------|
| Mandatory one (bar) | "must … exactly one" |
| Optional one (circle) | "may … at most one" |
| Mandatory many (bar + fork) | "must … one or more" |
| Optional many (circle + fork) | "may … zero or more" |

## File Structure

```
project.godot          # Godot project config
export_presets.cfg     # WASM export configuration
scenes/
  main.tscn            # Main scene: canvas + diagram popup
  entity.tscn          # Entity node (instanced per entity)
  test_scene.tscn      # Visual test scene for screenshot iteration
scripts/
  main.gd              # Canvas management, placement, selection
  entity.gd            # Entity data, inline editing, drag, close
  test_scene.gd        # Screenshot capture test script
styles/
  entity_normal.tres   # Entity box default style
  entity_selected.tres # Entity box selected (cyan border)
  drag_handle.tres     # Drag bar background
  lineedit_flat.tres   # Invisible LineEdit style (no border)
  button_small.tres    # Compact button with zero padding
export/                # WASM build output (serve with http server)
GODOT_SCREENSHOT_GUIDE.md  # How to iterate visually via Docker+Xvfb
Godot_v4.7-stable_linux.x86_64  # Godot binary (don't commit)
```

## Design Decisions

- Entity is a PanelContainer with a VBox containing: drag handle (PanelContainer), then a MarginContainer for content (name, separator, attrs, add button)
- Close button is inside the drag handle's HBox (spacer + button), right-aligned
- Edit panel removed — all editing is inline on the entity box (LineEdits)
- LineEdits look like plain text when unfocused (flat style), show input styling on focus
- Enter/Return releases focus from LineEdits
- Clicking empty canvas releases focus from any active LineEdit
- Styles are all StyleBoxFlat .tres resources for easy tuning
- Outer panel has content_margin_top=3 to prevent child overflow past the border
- Outer panel has no corner rounding (avoids overflow issues with internal elements)
- Uses Docker + Xvfb + Mesa for headless screenshot iteration (see GODOT_SCREENSHOT_GUIDE.md)

## Next Steps

1. Create tab bar UI (editable names, + new, × close, Open button)
2. Implement tab switching (serialize current, clear canvas, deserialize target)
3. Implement auto-save (on tab switch + 30s timer) to user://diagrams/<title>.json
4. Implement Open dialog (list saved files, click to open as tab)
5. Implement workspace.json (save/restore open tabs + active tab across sessions)
6. Handle tab rename (prevent duplicates, rename file)
7. First launch: create Sample tab with seed data if no workspace exists
8. Add clipboard Export button (serialize current tab to clipboard)
9. Add clipboard Import button (parse clipboard JSON, open as new tab)
