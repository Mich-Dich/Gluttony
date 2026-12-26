# Animation

One graph, many animals: how something moves is a file (`.ganimgraph`) made in the editor; whoever plays it brings the animations.

## The parts

| Part | Where | State |
|---|---|---|
| Skeletons, clips, sampling, skinning, IK | `core/src/animation/skeleton`, `clip`, `pose`, `animator`, `ik` | done |
| Animation graphs: pose graphs, state machines, conditions, inputs, outputs, events | `graph` (the file and its nodes), `player` (what runs it) | done |
| Blend spaces in one, two and three dimensions | `blend_space` | done |
| Root motion, mirroring, inertia (smooth changes) | `motion` | done |
| Animations of one skeleton on another | `bone_map` | done |
| Clips written down from a graph | `bake`, the tool `animation_bake` | done |
| Bones laid by a mesh graph | `core/src/procmesh/rig`, nodes *Bone*, *Bones along*, *Bind to bone* | done |
| Editors | `plugin/editor/src/graph/animation_editor`, `bone_map_editor` | done |
| Script nodes *Animate*, *Fire animation trigger*, *Get animation outputs*, *On animation event* | `core/src/script/graph` | done |

## From nothing to a fish that swims

1. **The mesh and its bones.** In the mesh graph, last before the output: *Bone* (`body`), then *Bones along* from the middle to the tail (`spine_1` to `spine_6`). What follows no bone yet follows the ones it is nearest to along the line. A fin that is to beat by itself gets *Bind to bone* before it is merged into the body, and a *Bone* of its own. *Export* writes the mesh and beside it the skeleton (`.gskel`).
2. **Its animations.** Imported ones, or made: a graph with *Wave along a chain* and *Move bone* is a swim; *Bake* in the preview writes it down as a clip. Storm Keeper's `life/fish/swims.ganimgraph` makes those of all nine animals, `animations.txt` beside it has the values, and `animation_bake <content> --list <content>/life/fish/animations.txt` writes them all.
3. **The graph.** *New › Animation › Animation graph*. Its inputs are what a script gives it: numbers, truths, vectors, triggers and **animations**. Its outputs are what the script reads back while it runs.
4. **The script.** *Animate* names the graph and has a setting for each of its inputs. Every fish of Storm Keeper runs the same script (`life/fish/swim_around.gscript`) on the same graph (`fish.ganimgraph`); only `moves`, the animation file, differs.

In game code a struct of one's own does the same (`register_controls`, at the top of `player.edh`).

## What it costs

50 creatures of 61 bones with a state machine, a blend space, a layer and an added pose, skinned: 0.8 ms a pass on one worker (`edaxc test --mode=release animation_bench`, a two core virtual machine).

## Not there yet

- One graph that starts another one.
- A timeline to edit the keys and events of a clip.
- Shoals: many fish that swim together are entities each; the ones the terrain scatters stand still.
- Levels of detail made by the engine for a skinned mesh (a graph's own *lod* levels work).
