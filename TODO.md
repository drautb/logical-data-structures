# TODO

Ideas and features to add eventually.

## UI / UX

- [ ] Show controls overlay — "?" button for full-screen shortcut reference
- [ ] Add toggleable tooltips for data modeler vocabulary (explain terms like "entity", "identifier", "cardinality", "crow's foot", etc.)
- [x] Undo/redo system — DONE (snapshot-based with history panel, time-travel, keyboard shortcuts)
- [ ] Multi-select (select multiple entities to move/delete together)
- [ ] Keyboard shortcut for new entity (instead of only right-click)
- [ ] Entity snap-to-grid (optional grid alignment for cleaner manual layouts)
- [ ] Pinch-to-zoom on trackpads

## Reading / Sentences

- [ ] Handle "be" verb labels as a special case — "is/are" verbs have different sentence construction (e.g., "Each Customer is a Person" rather than "Each Customer is a one Person")
- [ ] Reading for the full diagram (all entities at once)

## Persistence

- [ ] Confirm before permanently deleting diagrams in Open dialog
- [ ] Export/import as downloadable file (not just clipboard) for desktop builds

## Diagram Features

- [ ] Sample data visualization — allow users to enter example instances for entities to help validate the data model (e.g., "Customer: John Smith, john@email.com" to verify attributes make sense)
- [ ] Diagram validation/linting — warn about entities with no identifier(s), duplicate entity names, relationships missing verb phrases, unconnected entities, etc.
- [ ] Secondary identifiers — support dashed/dotted bars and underlines to distinguish secondary identifiers from the primary identifier (for entities with legitimate alternate keys)
- [ ] Supertype/subtype (inheritance) relationships
- [ ] Curved lines for relationships that cross over other entities
- [ ] Line routing to avoid crossing other lines where possible

## Architecture

- [ ] Split main.gd further — extract PersistenceManager as child Node, LayoutEngine as RefCounted
- [ ] Move verb label management into a dedicated VerbLabelPair scene for cleaner separation

## Polish

- [ ] Entity name in the drag bar (like a window title) to save vertical space
- [ ] Animate auto-arrange (smooth transition instead of instant jump)
- [ ] Drag-to-reorder attributes as alternative to ^/v buttons
