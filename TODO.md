# TODO

Ideas and features to add eventually.

## UI / UX

- [ ] Show controls overlay — "?" button for full-screen shortcut reference
- [ ] Add toggleable tooltips for data modeler vocabulary (explain terms like "entity", "identifier", "cardinality", "crow's foot", etc.)
- [x] Undo/redo system — DONE (snapshot-based with history panel, time-travel, keyboard shortcuts)
- [x] Sticky notes — DONE (Ctrl+right-click, amber color, resizable, auto-grow, persisted)
- [ ] Multi-select (select multiple entities to move/delete together)
- [ ] Keyboard shortcut for new entity (instead of only right-click)
- [ ] Entity snap-to-grid (optional grid alignment for cleaner manual layouts)
- [ ] Pinch-to-zoom on trackpads
- [ ] Note color picker (allow choosing from a few preset colors per note)
- [x] History panel colors — DONE (semantic {e}/{a} tags, saturated colors, gold "identity" highlight)
- [x] History panel resizable — DONE (drag left edge)
- [x] Unicode symbols for buttons — DONE (▲▼◀▶ + emoji toolbar icons)
- [x] Rounded corners on buttons and entity boxes — DONE (4px)
- [x] Emoji toolbar icons — DONE (📂💾📋📤↩↪⬡)

## Reading / Sentences

- [ ] Handle "be" verb labels as a special case — "is/are" verbs have different sentence construction (e.g., "Each Customer is a Person" rather than "Each Customer is a one Person")
- [ ] Reading for the full diagram (all entities at once)
- [x] Entity shape classification — DONE (8 shapes from Chapter 8, displayed in purple)

## Sample Data

- [x] Sample data panel — DONE (bottom drawer with Tree-based spreadsheet)
- [x] Color-coded entity columns — DONE (golden-angle hue distribution)
- [x] Collapsible entity column groups — DONE (toggle buttons)
- [x] Tab key navigation — DONE (custom overlay LineEdit, browser Tab prevention)
- [x] Row duplicate/delete — DONE (cp/× buttons)
- [x] Data persistence with keyed dictionaries — DONE (survives column changes, renames)
- [ ] Vertical column separators — partially working, inconsistent rendering
- [ ] Sort rows by column (click column header to sort)
- [ ] Copy/paste tabular data from external spreadsheets
- [ ] Pre-populate column headers with placeholder examples based on attribute names

## Persistence

- [ ] Confirm before permanently deleting diagrams in Open dialog
- [ ] Export/import as downloadable file (not just clipboard) for desktop builds
- [x] Sample data persisted in diagram JSON — DONE
- [x] Data keys updated on entity/attribute rename — DONE

## Diagram Features

- [x] Sample data visualization — DONE (bottom panel spreadsheet)
- [x] Reflexive relationships — DONE (orthogonal 3-segment loop, auto-side selection)
- [x] Multiple relationships between same entities — DONE (parallel offset lines, proportional spacing)
- [ ] Diagram validation/linting — warn about entities with no identifier(s), relationships missing verb phrases, unconnected entities, etc.
- [x] Duplicate name detection — DONE (case-insensitive, red background tint + tooltip)
- [x] Three-state cardinality — DONE (unknown/?  → one/plain → many/crow's foot, click cycles)
- [ ] Secondary identifiers — support dashed/dotted bars and underlines to distinguish secondary identifiers from the primary identifier (for entities with legitimate alternate keys)
- [ ] Supertype/subtype (inheritance) relationships
- [ ] Curved lines for relationships that cross over other entities
- [ ] Line routing to avoid crossing other lines where possible

## Architecture

- [x] Extract LayoutEngine as RefCounted — DONE
- [x] Extract HistoryEntry as own scene — DONE
- [x] Split _ready into setup helpers — DONE (_setup_toolbar, _setup_tabs, _setup_open_dialog)
- [ ] Extract PersistenceManager — save/load/workspace functions (~130 lines in main.gd)
- [ ] Move verb label management into a dedicated VerbLabelPair scene for cleaner separation
- [ ] Consider extracting panel management (toggle/resize for 3 panels is repeated pattern)

## Performance

- [x] Canvas redraws only during pan/zoom — DONE
- [x] Relationships only redraw on entity position change — DONE
- [x] Hover detection only on mouse motion — DONE
- [x] Hover state cached — DONE
- [x] Sample data overlay not per-frame — DONE
- [ ] For very large diagrams (100+ entities): spatial indexing for hover detection instead of linear scan
- [ ] Lazy rendering of offscreen entities during pan

## Polish

- [ ] Entity name in the drag bar (like a window title) to save vertical space
- [ ] Animate auto-arrange (smooth transition instead of instant jump)
- [ ] Drag-to-reorder attributes as alternative to ▲/▼ buttons
- [x] Page title set to "Logical Data Structures" — DONE
- [x] Favicon working through page load — DONE (set as project icon)
- [ ] Remove "Sample" tab auto-reset behavior once shape bugs are fully resolved
