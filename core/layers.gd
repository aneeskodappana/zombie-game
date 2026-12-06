class_name Layers
## Physics layer bits. The names match [layer_names] in project.godot, so the
## editor shows the same names. Use these instead of bare numbers like 5 or 13.

const WORLD := 1 << 0            ## Layer 1: static level geometry, terrain, props.
const PLAYER := 1 << 1           ## Layer 2: the player body.
const ENEMY := 1 << 2            ## Layer 3: infected and creatures (and their downed hitboxes).
const VEHICLE := 1 << 3          ## Layer 4: drivable vehicles.
const VEHICLE_BLOCKER := 1 << 4  ## Layer 5: invisible walls only vehicles collide with.
const HAZARD := 1 << 5           ## Layer 6: kill zones and other trigger areas.
const DOOR := 1 << 6             ## Layer 7: moving gates and doors (solid, but left out of the navigation mesh).
const FENCE := 1 << 7            ## Layer 8: see-through grid fence (blocks bodies & carves navmesh, bullets/sight pass through).
const GATE := 1 << 8             ## Layer 9: see-through moving grid gate (blocks bodies, bullets/sight pass through, left out of navmesh).
const SMALL_TREE := 1 << 9       ## Layer 10: small saplings that block pedestrians/navmesh but yield to vehicles.
const ANIMAL := 1 << 10          ## Layer 11: companions and wildlife (protected: never targets of weapons).
const BARS := 1 << 11            ## Layer 12: steel gate/fence bars & frames (bullets collide; hollow gaps pass).

## Common masks.
const BLOCKING := WORLD | DOOR | FENCE | GATE                     ## Solid things characters can't pass.
const SOLID := WORLD | DOOR                                       ## What blocks sight lines, shots and cameras.
const SHOTS := WORLD | DOOR | ENEMY | BARS                        ## What a bullet can hit (never animals).
const WALKERS := WORLD | DOOR | FENCE | GATE | PLAYER | ENEMY | SMALL_TREE     ## What enemies bump into.
