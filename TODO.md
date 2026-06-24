# TODO

Ideas and features to add eventually.

## UI / UX

- [ ] Show controls overlay — "?" button for full-screen shortcut reference
- [ ] Add toggleable tooltips for data modeler vocabulary (explain terms like "entity", "identifier", "cardinality", "crow's foot", etc.)
- [ ] Undo/redo system
- [ ] Multi-select (select multiple entities to move/delete together)
- [ ] Keyboard shortcut for new entity (instead of only right-click)
- [ ] Entity snap-to-grid (optional grid alignment for cleaner manual layouts)
- [ ] Reading panel doesn't update live while editing attributes (only refreshes on mouse move)

## Zoom / Display

- [ ] Implement proper zoom (requires SubViewport + Camera2D approach — scaling the canvas Control breaks relationship line drawing)
- [ ] High DPI display scaling — ensure the app looks correct on Retina/HiDPI screens, may need to scale the entire viewport or use Godot's HiDPI settings
- [ ] Consider scroll-wheel zoom + pinch-to-zoom on trackpads

## Reading / Sentences

- [ ] Handle "be" verb labels as a special case — "is/are" verbs have different sentence construction (e.g., "Each Customer is a Person" rather than "Each Customer is a one Person")
- [ ] Verb phrases should contribute to the full LDS reading sentences in the reading panel (e.g., "Each Customer must place one or more Orders")
- [ ] Reading for the full diagram (all entities at once)

## Persistence

- [ ] Confirm before permanently deleting diagrams in Open dialog
- [ ] Export/import as downloadable file (not just clipboard) for desktop builds

## Diagram Features

- [ ] Diagram validation/linting — warn about entities with no identifier(s), duplicate entity names, relationships missing verb phrases, unconnected entities, etc.
- [ ] Secondary identifiers — support dashed/dotted bars and underlines to distinguish secondary identifiers from the primary identifier (for entities with legitimate alternate keys)
- [ ] Supertype/subtype (inheritance) relationships
- [ ] Curved lines for relationships that cross over other entities
- [ ] Line routing to avoid crossing other lines where possible

## Polish

- [ ] Custom HTML shell for exports (avoid post-export sed patches)
- [ ] Entity name in the drag bar (like a window title) to save vertical space
- [ ] Relationship selection hint ("press Delete to remove")
- [ ] Animate auto-arrange (smooth transition instead of instant jump)
