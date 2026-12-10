# Roadmap: skeletal animation, then procedural animation

> **Status:** A0 to A5 done (2026-12-10); A6 (procedural motion) next. See [Progress](#progress).
> **Goal:** the engine understands skeletons and clips first, so procedural animation (and later procedural behaviour)
> can sit on top of the same pose data. The first game to use it is *Echo*, a cave explorer where enemies hunt by sound.

---

## 0. How the work is cut

- **Milestones, not dates.** Each one ends with something an entity can do in a running game.
- **The language only gets the basics.** `std::math` gets what any program would want (springs, swing-twist, quaternion
  integration, a seeded random generator); skeletons, clips, poses and everything procedural live in the engine.
- **One pose type for everything.** Clips, blending, IK and procedural layers all read and write
  `GLT::animation::pose` (local transforms, parents first). A procedural system is just another writer between
  `sample_animations` and `finish_poses`.
- **Sizes** are rough estimates of focused work for one person: **S** under a week, **M** 1-3 weeks, **L** 3-6 weeks.

```mermaid
flowchart LR
    A0[A0 std math basics] --> A2
    A1[A1 Skeleton, clip and skinned mesh data] --> A2[A2 Pose runtime]
    A2 --> A3[A3 GPU skinning]
    A2 --> A4[A4 Blending and state machines]
    A2 --> A5[A5 Inverse kinematics]
    A4 --> A6[A6 Procedural motion]
    A5 --> A6
    A6 --> A7[A7 Physics: ragdolls and active ragdolls]
    A3 --> A8[A8 Editor tools]
    A4 --> A8
```

---

## 1. Milestones

| Milestone | Size | What it gives |
|---|---|---|
| **A0** std math basics | S | `std::math::spring` (closed form, frame-rate independent), axis-angle, swing-twist, `integrate` / `angular_velocity` for quaternions, `std::math::random` (PCG32, streams, splitting by name, ranges, gaussian, points on spheres and discs) |
| **A1** data and import | M | `glt.skeleton` (`.gskel`), `glt.animation` (`.ganim`), skinned `glt.mesh` (a `skin` stream of four joints and weights per vertex, joints with inverse binds); assimp imports all three |
| **A2** pose runtime | M | Components `skeleton` and `animator`; per pass: rest pose, clip sampled, events, model space, skin matrices (previous ones kept for motion vectors); bones drawn in the debug layer; game code can change a pose between the two steps |
| **A3** GPU skinning | M | `forward_plus` skins in its vertex shader (joints and weights as vertex inputs, the skins in a per-frame buffer), the culling's sphere grown by the pose; the path tracer skins its moved copy (`deform.comp`) and refits its structures, so traced light, shadows and the history follow the pose |
| **A4** blending and state machines | M | `glt.animgraph` (`.ganimgraph`): parameters (numbers, flags, triggers), layers with bone masks (replace or additive), states playing a clip or a 1-D / 2-D blend space in step, transitions on conditions, exit time or clip events, inertialized; root motion (move and turn) from a root bone; typed parameters, events and states |
| **A5** inverse kinematics | M | Two-bone IK, look-at with limits, FABRIK chains, foot placement on the ground with physics rays |
| **A6** procedural motion | L | Spring bones and secondary motion, procedural gait (step planning, foot arcs, body bob from speed), breathing and idle noise, creatures with any number of legs, all seeded by `std::math::random` |
| **A7** physics | L | Ragdolls from a skeleton, blending into and out of them, active ragdolls driven by motors toward a target pose |
| **A8** editor tools | M | Skeleton and clip preview, timeline with events, the state machine editor, the procedural rig editor |

### Echo track

| Milestone | Needs | What it gives |
|---|---|---|
| **E1** a creature walks | A2, A3 | An imported creature plays its clips in the cave |
| **E2** sound as a game signal | audio S-milestones | Footsteps and noises emit loudness the enemies can hear |
| **E3** procedural legs | A5, A6 | Enemies walk on uneven rock with procedural gait |
| **E4** hunting | E2, E3 | Enemies move toward what they hear, search, give up |
| **E5** the player body | A4 | First-person arms and a body that reacts to the ground and to hits |
| **E6** procedural behaviour | A6, E4 | Creatures whose motion and habits come from a seed |

---

## 2. Decisions

- **Every node is a bone.** Imports keep the whole node tree; a rigid mesh hanging off a node becomes a skinned mesh
  whose vertices follow that node fully. One path for rigged and node-animated files.
- **The import's placement is a bone.** `glt.import_root` sits above the file's root and holds scale and up axis, so a
  clip that animates the file's root never undoes them. Skinned vertices are stored as `U·v`, inverse binds as
  `IBM·U⁻¹` (rigid meshes: `U·G·v` and `inverse(U·G)`).
- **Joints bind by name.** A mesh's joints are matched to the skeleton's bones by name at run time, cached per mesh, so a
  mesh can be used with any skeleton that has its bones.
- **Four weights per vertex,** the heaviest four, adding up to one.
- **Skinned meshes skip optimizing, LODs and clusters** for now; they would drop the weights.
- **Run-time state is transient.** `skeleton_pose` and `animator_state` are not saved; only `skeleton` and `animator`
  are.

---

## Progress

- **2026-12-10: A0, A1, A2.**
  - Edax std: `math.edh/.ed` (springs, axis-angle, swing-twist, integrate, angular velocity, `random`); test
    `tests/action/run/std_math_random`; design page `docs/design/stdlib/math/math.md` sections 9 and 12.
  - core: `src/animation/` (skeleton, clip, pose, animator), `render/mesh` skin data, wiring in services, the session
    manager and the application loop; test `core/test/animation_test.ed`.
  - assimp_factory: skeleton, animation and skinned mesh import (`skinned` option), test with a rigged glTF strip.
- **2026-12-10: A3.**
  - core: `skin_vertex.joints` is one GPU attribute of four u16 (`@std::graphics::layout::as`), not four of one.
  - forward_plus: vertex inputs `joints` (location 5) and `weights` (6), variant `HAS_SKIN`; `gpu_instance` 96 bytes
    with `skin` (also in culling.glsl's `culled_instance`); skins per frame slot; `posed_sphere`; skinned draws use level
    0 only. Test `test/skinned_test.ed` (lavapipe).
  - path_tracer: `gpu_mesh.skin` (24 bytes a vertex), `deform_constants` with `skin_vertices` / `skin_matrices`
    (128 bytes), the shared skinning pipeline for materials without `vertex()`, skins per frame slot.
  - Not done: forward_plus has no motion vectors yet (no TAA), so `previous_skin` is only kept for later; the path
    tracer's history already follows the pose through its moved copies.
- **2026-12-10: A4.**
  - pose: `bone_mask`, `mask_of` (named bones and their children), `blend_masked`, `add_pose` (additive against a
    reference pose).
  - `src/animation/graph`: the `glt.animgraph` asset (validated on load and save), components `animation_graph`
    (graph, clips, `root_motion`) and transient `graph_state`; `play_graphs` runs after `sample_animations` and
    replaces the animator's pose; `set_number`, `set_flag`, `fire`, `current_state`; events per layer in
    `graph_state.events`; root motion as `graph_state.root_delta`, applied to the transform when asked.
  - Blend spaces share one phase (clips of different lengths stay in step); 2-D weights by inverse squared distance.
  - A transition is decided after the pass's sampling, so the new state plays from the next pass.
  - Test `core/test/graph_test.ed`.
  - Not done: an editor for graphs (A8; for now they are made in code or by a tool and saved), root rotation (only
    the horizontal move is root motion), sync groups across layers, blend trees nested in blend trees.
- **2026-12-10: A4 reworked (typed, shared, parallel).**
  - Edax std: new `std::fsm` (fsm.edh/.ed): `machine` (from data, by index: conditions, exit times, events,
    consumed triggers, `choose_now` / `choose` / `take`), `tracker<S>` (over an enum), `bind_names<S>`,
    `indices_of<S>`; design page `docs/design/stdlib/fsm/fsm.md`; test `tests/action/run/std_fsm`. `std::ecs::world`
    gains `par_each_rows(pool, rows, fn)` (small tasks for heavy work per entity; par_each's tasks are 4096 rows).
  - Typed graph API: the game's parameter struct is a component (`register_parameters<T>`, fields f32 / bool /
    `GLT::animation::trigger`, `@GLT::animation::parameter{ .name }` to rename), bound by name once per graph and type
    (mismatches told once); `events_of<E>`, `state_of<S>`; `animator::play_clip<E>`; `bone_ref`. The name-based
    calls moved to `GLT::animation::by_name` for tools.
  - Shared and allocation-free: `prepared_graph` (machines, masks, bindings, references, event ids, cursors' layout)
    shared by every entity playing a graph with the same clips and skeleton (`graph_cache`); one copy per skeleton,
    animation asset and mesh joints (`animation_cache`, dropped when an asset changes); poses blended in place; key
    cursors; setup only on change; the animator skips poses a graph drives; skins made once as GPU rows and shared with
    both renderers (`skeleton_pose.skin` is a `shared_ptr` of rows).
  - Quality: transitions are taken in the pass they become true and inertialized (Bollo's quintic, from the shown
    pose's motion; interruptions don't pop, one state is played); additive layers measure against each clip's first
    frame or the rest (`motion_state.base`); root motion includes the turn around the vertical and keeps the bone as
    in the clip's first frame; 2-D blend spaces weigh by gradient bands.
  - Parallel: animators, graphs and poses run on the application's workers (`par_each_rows`, 4 entities a task).
  - Measured (`core/test/animation_bench.ed`, release, 2-core container): 50 creatures of 61 bones, 3 layers, skinned:
    A4 0.70 ms a pass, now 0.30 ms.
- **2026-12-10: A5.**
  - core: `src/animation/ik.edh/.ed`. Solvers on a pose (entity space): `solve_two_bone` (law of cosines, keeps the
    bend plane or turns it towards a pole, keeps the end bone's turn, weighted), `solve_look_at` (an axis of a bone
    towards a point, no further than a limit), `solve_chain` (FABRIK, lengths kept, root first).
  - Components: `ik` (goals: `ik_goal::limb`, `look_at`, `chain_to`; targets in the entity's frame, moved by game
    code), `foot_placement` (feet, hips, reach, max drop, ray layers, align to slope, weight, smoothing in Hz) and
    transient `ik_state`.
  - `solve_ik` runs after the graphs and before `finish_poses`: the feet where animated, a ray down per foot through
    `GLT::physics::find` (the entity itself ignored), springs on each foot's lift and slope and on the hips' drop (the
    lowest foot, at most `max_drop`), the legs to the ground, then the goals. The heavy parts run on the workers.
  - A pose nothing rewrote since the last pass (no animation playing) is put back to how it was before that pass's
    IK, so passes don't build on each other.
  - Inspectors for both components; test `core/test/ik_test.ed` (a stand-in simulation with a step and a dip).
  - Not done: foot locking (feet stuck to the ground while planted), toes, the hips' tilt, IK per layer or masked.
