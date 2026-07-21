# LDS Diagram Tool — Project Context

## Getting Started (for new sessions)

1. Project lives at `~/GitHub/drautb/logical-data-structures`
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
3. After every export, copy favicon: `cp assets/favicon.png export/favicon.png`
4. For visual iteration: temporarily add `ScreenshotHelper="*res://scripts/screenshot_helper.gd"` as an `[autoload]` in project.godot, run with xvfb, inspect `test_screenshot.png`, then **remove the autoload before exporting** (it calls `quit()` after 10 frames).
5. Format code with `gdformat scripts/*.gd` before committing.
6. The Godot binary requires glibc 2.28+ (Amazon Linux 2 is too old) — always run via Docker.

## Overview

Interactive diagramming tool for constructing Logical Data Structure (LDS) diagrams from the Carlis & Maguire "Mastering Data Modeling" methodology. The tool auto-generates natural language "readings" of the diagram and classifies entity shapes.

## Tech Stack

- **Engine**: Godot 4.7, GDScript
- **Export target**: WASM (web page), also runs on desktop
- **Renderer**: GL Compatibility
- **Formatting**: gdtoolkit (`gdformat`, 4 spaces, config in `gdformatrc`)
- **Build/Export**: Docker container with xvfb + mesa for headless screenshot iteration
- **Fonts**: Noto Sans Regular + Noto Sans Symbols 2 + Twemoji Mozilla (FontVariation with fallbacks)

## Current State

### Implemented Features

**Entities:**
- Right-click canvas to place entities
- Drag handle bar to reposition and select (visually distinct darker color)
- Inline editing: entity name (centered), attributes (with expand-to-text)
- ID toggle per attribute (gold "ID" button + gold underline)
- Add/remove attributes with compact green +/red × buttons
- Reorder attributes with ▲/▼ buttons per row
- Select entity (blue highlight) → Delete key to remove
- Entity boxes expand to fit long attribute names (4px rounded corners)
- Editing a text field deselects entity (prevents accidental deletion)

**Relationships:**
- Shift+click two entities to connect (or same entity twice for reflexive)
- Lines drawn edge-to-edge (ray-box intersection)
- Click a line to select (cyan) → Delete to remove
- Three-state cardinality: left-click endpoint cycles unknown (?), one (plain), many (crow's foot)
- Right-click endpoint toggles identifier bar
- Gold color for mandatory/identifier bars (consistent with attribute ID)
- New relationships default to unknown/unknown cardinality
- Reflexive relationships: orthogonal 3-segment loop, auto-selects side with fewest connections
- Multiple relationships between same entities: parallel offset lines with proportional spacing
- Verb phrases: inline editable labels on each line (at 20%/80% positions)
- Labels positioned on opposite sides using trigonometric clearance calculation
- Verb labels toggle (checkbox in toolbar)
- Endpoint zones toggle (checkbox in toolbar, shows clickable radius)
- Auto-remove relationships when entities are deleted (immediate free, not queue_free)

**Reading Panel (left side):**
- Shows entity reading on hover with BBCode colored text (cyan=entities, green=attributes)
- Shows relationship reading on hover (memory phrases + verb phrases)
- Bullet 1: "About each X, we can remember its A, its B, and its C."
- Bullet 2: "Each X is identified by its A." (or "combination of...")
- "Or:" alternate section with uniqueness/combination rules
- Entity shape classification displayed in purple at bottom (8 shapes from Chapter 8)
- Pluralization engine (handles -s, -es, -ies)
- Controls reference always visible at bottom (separate panel section)
- Resizable horizontally (drag right edge), toggle button follows resize
- Collapsible with ◀/▶ toggle

**Entity Shape Classification:**
- Detects all 8 shapes from Chapter 8 based on identifier composition:
  1. Common Independent Entity
  2. Lonely-Attribute Independent Entity
  3. Aggregate Independent Entity
  4. Dependent Entity
  5. Intersection Entity
  6. Subordinate Entity
  7. One-Many Collection Entity
  8. Many-Many Collection Entity
- Degree of a link = whether this entity connects to ONE or MANY of the other (determined by OTHER end's crow's foot)

**Diagram Validation:**
- Entity names and attribute names must be unique across the entire diagram (case-insensitive)
- Duplicate names highlighted with red background tint on the conflicting LineEdit fields
- Tooltip on highlighted fields: "Duplicate name: 'X' is used elsewhere in the diagram"
- Validation runs after every edit, undo/redo, and tab load

**Notes (sticky notes):**
- Ctrl+right-click canvas to place a note anywhere
- Distinct amber/gold color scheme (different from dark gray entities)
- Drag handle bar (with 📝 icon in left corner) to reposition and select
- Multiline text editing with word wrap, auto-grows vertically to fit content
- Resizable via bottom-right corner drag handle
- Select via handle click, then Delete key to remove
- Blue border on selection (keeps amber background, unlike entities)
- Single undo entry per edit session (on focus out, not per keystroke)
- Text trimmed on save (leading/trailing whitespace stripped)
- No relationships or links to other diagram elements
- Fully persisted in diagram JSON, survives undo/redo and page reload

**Sample Data Panel (bottom):**
- Bottom drawer panel with Tree-based spreadsheet (starts collapsed)
- Auto-switches when entity is selected (click handle)
- Columns = selected entity's attributes + all related entities' attributes (grouped)
- Color-coded column groups using golden-angle hue distribution (deterministic per entity name)
- Collapsible related entity columns with colored toggle buttons (▼/▶)
- Custom overlay LineEdit for cell editing (bypasses Tree's built-in editor for full control)
- Tab key advances to next cell, Shift+Tab goes back (browser Tab prevented via JS)
- Enter moves to same column next row, Escape cancels edit
- Enter on highlighted (non-editing) cell starts editing
- "cp" button duplicates a row (inserts copy after source)
- "×" button deletes a row (can't delete last empty row)
- Only one empty row at bottom at any time
- Data persisted as keyed dictionaries (`entity_name.attr_name` → value) for stability
- Data survives column collapse/expand (full data stored in `_full_row_data`)
- Data keys updated automatically on entity/attribute rename (via EventBus signals)
- Resizable height (drag top edge), other panels shrink to accommodate
- Panel toggle button centered at top of panel ("▼ Data" / "▲ Data")

**Tab System:**
- Native Godot TabBar with close buttons on all tabs
- + button to add new tabs
- Double-click tab name to rename (prevents duplicates)
- Close tab saves but doesn't delete file
- Open dialog to re-open saved diagrams (with delete button)
- First launch creates "Sample" tab with order management example
- Sample tab resets to default diagram on every page load (for testing)

**Persistence:**
- Auto-save every 30 seconds
- Manual Save button (enabled when dirty, disabled after save)
- Saves to `user://diagrams/<title>.json` (IndexedDB on web)
- workspace.json saves open tabs, active tab, and toggle states
- Clipboard Export/Import buttons (cross-platform)
- Sample data saved per-entity using keyed dictionary format

**Layout:**
- Force-directed auto-arrange via `LayoutEngine` class (1000 iterations, centers at origin)
- Canvas panning (left-drag empty space)
- Scroll-wheel zoom (centered on cursor, 0.25x–3.0x)
- Middle-click resets zoom and centers origin
- Faint x/y axis lines through origin
- Canvas clipping (diagram doesn't bleed into toolbar/reading panel)

**UI/Chrome:**
- Dark theme with 4px rounded corners (buttons and entity boxes)
- Toolbar with emoji icons: 📂 Open, 💾 Save, 📋 Import, 📤 Export, ↩ Undo, ↪ Redo, ⬡ Arrange
- Reading panel (left): collapsible with ◀/▶ toggle, resizable
- History panel (right): collapsible with ◀/▶ toggle, resizable, colored entries
- Sample data panel (bottom): collapsible with ▲/▼ toggle, resizable
- All panels respect each other's space (no overlap)
- Tab row below toolbar (indented to match reading panel width)
- Custom HTML shell with page title "Logical Data Structures"
- Custom favicon (ER diagram icon, set as project icon to survive engine load)
- Stretch mode disabled (larger screens get more space)
- UI scale via content_scale_factor (persisted in workspace.json)
- Zoom/pan state saved per tab
- Undo/redo with history panel, time-travel mode, keyboard shortcuts

**Undo History Panel (right side):**
- Extracted to own scene (`history_entry.tscn` + `history_entry.gd`)
- Semantic color tags: `{e}...{/e}` → cyan (#5bc0de), `{a}...{/a}` → green (#8cd790)
- "identity" keyword highlighted in gold (#ffd700)
- Current entry: amber background, future entries dimmed gray
- Alternating row backgrounds for visual separation
- No text wrapping (horizontal scroll for long entries)
- Click any entry to jump (time-travel), ▸ marker on current entry
- Entity names always cyan, attributes/verbs always green, regardless of context

### Not Yet Implemented
- See TODO.md

## Undo/Redo Design (Implemented)

**Architecture:**
- `UndoManager` RefCounted class — one instance per tab, stored in-memory only (not persisted)
- Snapshot-based: each checkpoint stores a full serialized diagram state + description string
- Max 50 entries per tab; oldest dropped when exceeded
- New edit after undo truncates the future (standard diverge behavior)
- Duplicate state check prevents no-op checkpoints
- Entity/relationship deletion uses immediate `remove_child`+`free` (not `queue_free`) so state is correct when checkpoint serializes

**Checkpointing:**
- `_checkpoint(description)` called AFTER mutations via `call_deferred` (ensures scene tree settled)
- `_restoring` flag prevents spurious checkpoints during undo/redo restore
- Descriptions use `{e}` and `{a}` tags for colored rendering in history panel

**Shortcuts:**
- Ctrl+Z = undo, Ctrl+Y / Ctrl+Shift+Z = redo
- Undo/Redo buttons in toolbar (disabled when unavailable)

**Tracked actions:**
- Place/delete entity, create/delete relationship
- Place/delete/move/resize/edit note
- Move entity, arrange layout
- Edit entity name, edit attribute text, edit verb phrases
- Add/remove/reorder attributes
- Toggle cardinality, toggle identity

## File Structure

```
project.godot              # Godot project config (name, icon, autoloads)
export_presets.cfg         # WASM export configuration
gdformatrc                 # gdformat config (4 spaces, line length 100)
chapter-8-entity-shapes    # Reference: 8 entity shape definitions from the book
scenes/
  main.tscn                # Main scene: toolbar, tabs, canvas, panels, dialogs
  entity.tscn              # Entity node (instanced per entity)
  attribute_row.tscn       # Attribute row (▲/▼ + LineEdit + ID button + × button)
  relationship.tscn        # Relationship line node
  note.tscn                # Sticky note node (drag handle + TextEdit + resize corner)
  history_entry.tscn       # Single history panel entry (PanelContainer + RichTextLabel)
  sample_data_panel.tscn   # Bottom drawer sample data panel (Tree-based spreadsheet)
  test_scene.tscn          # Visual test scene for screenshot iteration
scripts/
  main.gd                  # App controller: tabs, persistence, zoom/pan, panel management
  input_handler.gd         # Input routing (mouse, keyboard, zoom) — RefCounted
  undo_manager.gd          # Undo/redo history management — RefCounted, one per tab
  entity.gd                # Entity data, inline editing, drag, selection, serialize/deserialize
  attribute_row.gd         # Attribute row: ID toggle, underline, reorder, compact buttons
  relationship.gd          # Line drawing, cardinality markers, verb labels, hit testing, serialize
  note.gd                  # Sticky note: drag, resize, edit, serialize/deserialize
  diagram_serializer.gd    # JSON serialization/deserialization of diagrams
  reading_generator.gd     # LDS reading text generation + entity shape classification
  layout_engine.gd         # Force-directed layout algorithm — static class
  history_entry.gd         # History panel entry: setup, colorization, click handling
  sample_data_panel.gd     # Sample data: Tree editing, column management, persistence
  event_bus.gd             # Global event bus autoload (signals + shared state)
  screenshot_helper.gd     # Autoload for headless screenshot capture (not in export)
  test_scene.gd            # Test scene script
styles/
  lineedit_flat.tres       # Invisible LineEdit style (no border)
  entity_selected.tres     # Entity selected state (blue border, 4px corners)
theme/
  minimal.tres             # Project-wide dark theme (FontVariation with fallbacks)
assets/
  custom_shell.html        # Custom HTML template (title, favicon, Tab key prevention)
  favicon.png              # Custom ER diagram favicon
  fonts/
    NotoSans-Regular.ttf         # Primary font (Latin, Greek, Cyrillic)
    NotoSansSymbols2-Regular.ttf # Geometric shapes, arrows, math symbols
    TwemojiMozilla.ttf           # Emoji support (toolbar icons)
export/                    # WASM build output (ephemeral, not committed)
CONTEXT.md                 # This file
TODO.md                    # Feature backlog
GODOT_SCREENSHOT_GUIDE.md  # How to iterate visually via Docker+Xvfb
Godot_v4.7-stable_linux.x86_64  # Godot binary (don't commit)
```

## Key Design Decisions

- Entities are PanelContainers with VBox layout (drag handle + content margin + attributes)
- Notes are PanelContainers with VBox layout (drag handle + TextEdit), distinguished by `"note_text" in child`
- Relationships are Node2D children of DiagramWorld using `_draw()` for lines/markers
- Verb labels are LineEdit children of the relationship Node2D, repositioned on entity move
- DiagramWorld is a scaled/positioned Control inside Canvas for zoom/pan isolation
- Tab switching uses `tab_clicked` signal only (no `tab_changed` to avoid signal loops)
- Auto-save timer in `_process`, delayed 5s on startup to avoid overwriting loaded data
- `_mark_dirty()` enables Save button; auto-save and manual save both clear dirty state
- Entity owns serialize()/deserialize() — DiagramSerializer delegates to them
- Relationship owns serialize()/deserialize() — same pattern as entity
- ReadingGenerator is a standalone RefCounted class with all LDS reading logic + shape detection
- LayoutEngine is a standalone static class (pure algorithm, no dependencies)
- InputHandler is a RefCounted class that routes input (keys via `_unhandled_input`, mouse via `_input`)
- EventBus autoload for decoupled communication (editing_started, diagram_changed, entity_renamed, attribute_renamed)
- Selection model: only drag handle selects; any text focus deselects via EventBus.editing_started
- Relationship verb labels synced from variable to label with `set_block_signals` to prevent loops
- Label positioning uses trigonometric clearance: `(w/2)*|sin θ| + (h/2)*|cos θ|`
- Sample data uses keyed dictionaries (entity_name.attr_name) for positional stability
- Sample data panel uses custom overlay LineEdit instead of Tree's built-in editor (for Tab key control)
- History entries extracted to own scene for reusability and clean separation
- Font rendering: FontVariation with fallback chain (Noto Sans → Symbols 2 → Twemoji)

## Performance Design

- Canvas redraws only during pan/zoom (not every frame)
- Relationships only redraw when entity positions actually change (tracked via `_last_pos_a/b`)
- Hover detection runs only on mouse motion events (not per-frame polling)
- Hover state cached — reading text only regenerated when hovered element changes
- Sample data overlay redraws only on column rebuild or tree resize (not per-frame)
- Entity deletion uses immediate `remove_child`+`free` (deterministic state for undo snapshots)

## LDS Reading Rules

Each entity reading has two sections:

**Section 1 (bullets):**
- "About each X, we can remember its A, its B, and its C." (attributes + related entities)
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

## Entity Shape Classification (Chapter 8)

Shapes are determined by the composition of an entity's identifier:
- **ID attributes**: attributes with the gold ID toggle enabled
- **ID links**: relationships where this entity's end has an identifier bar
- **Link degree**: degree-one = other end has no crow's foot (this entity links to ONE); degree-many = other end has crow's foot (this entity links to MANY)

| Shape | ID Links | ID Attrs | Conditions |
|-------|----------|----------|-----------|
| Common Independent | 0 | 1+ | has non-ID attrs too |
| Lonely-Attribute Independent | 0 | 1 | only attr IS the ID |
| Aggregate Independent | 0 | 2+ | ALL attrs are ID |
| Dependent | 1 (degree-one) | 1+ | — |
| Intersection | 2+ (degree-one) | 0+ | — |
| Subordinate | 1 (degree-one) | 0 | one-one relationship (neither end has crow's foot) |
| One-Many Collection | 1 (degree-many) | 0 | other end is one (no crow's foot) |
| Many-Many Collection | 1 (degree-many) | 0 | other end is many (has crow's foot) |

## Build/Export Commands

```bash
# Export to WASM (custom HTML shell, then copy favicon to output)
docker run --rm -v "$(pwd)":/project -v "$HOME/.local/share/godot/export_templates":/root/.local/share/godot/export_templates -w /project godot-test bash -c "./Godot_v4.7-stable_linux.x86_64 --headless --export-release 'Web' export/index.html"
cp assets/favicon.png export/favicon.png

# Screenshot iteration (add ScreenshotHelper autoload to project.godot first)
docker run --rm -v "$(pwd)":/project -w /project -e LIBGL_ALWAYS_SOFTWARE=1 -e MESA_GL_VERSION_OVERRIDE=3.3 godot-test bash -c "timeout 15 xvfb-run -a -s '-screen 0 1280x720x24' ./Godot_v4.7-stable_linux.x86_64 --display-driver x11 --rendering-driver opengl3 2>&1"

# Format
gdformat scripts/*.gd

# Zip for distribution
zip -r lds-diagram-tool.zip . -x "./Godot_v4.7*" -x "./export/*" -x "./.godot/*" -x "./test_screenshot.*" -x "./test_frame.*" -x "./core.*" -x "./.gitignore"
```

## Deploy to GitHub Pages

Only do this when explicitly asked. Copies the WASM export into the sibling `drautb.github.io` repo, commits, and pushes.

```bash
# 1. Copy export files to the GitHub Pages repo
cp -r export/* /local/home/drautb/GitHub/drautb/drautb.github.io/random/logical-data-structures/

# 2. Commit and push from the GitHub Pages repo
cd /local/home/drautb/GitHub/drautb/drautb.github.io
git add random/logical-data-structures/
git commit -m "Update logical data structures diagram tool"
git push
```
