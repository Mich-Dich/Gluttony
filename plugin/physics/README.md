# Physics plugin

Rigid bodies and colliders on [Jolt Physics](https://github.com/jrouwe/JoltPhysics), through Edax's `jolt` package
(`edax/packages/jolt`, built with f64 positions). One Jolt world per session, in world space, so entities of
different regions collide and a body a million meters from the origin is as precise as one at it.

## Using it

An entity collides when it has a `GLT::physics::collider` and a `GLT::render::transform`
(`core/src/physics/body.edh`; both show in the editor's Inspector and are saved with the region):

```edax
ctx.world.spawn(GLT::render::transform{ .world = std::math::mat4x3::translation(std::math::vec3::make(0.0, 5.0, 0.0)) },
    GLT::physics::collider{ .shape = GLT::physics::shape_kind::sphere, .radius = 0.5 },
    GLT::physics::rigid_body{});                                      // dynamic; without it: still
```

- **Colliders:** box, sphere, capsule, cylinder, the triangles of the entity's geometry (`mesh`, always still), the
  convex hull around its points (`convex_hull`, can move: a boat's hull) or the heights of its
  `GLT::physics::height_field` component (`height_field`, always still: terrain, a sea floor; `side` x `side` heights,
  `spacing` meters apart, made by code), or the pieces of its `GLT::physics::collider_parts` component (`compound`:
  boxes, convex hulls and triangle meshes as one shape, made by code such as a procedural mesh's collider nodes; it can
  move unless a piece is a mesh; pieces Jolt can't make, a hull of points on one plane, are left out with a warning).
  The transform's scale scales the shape; `offset` moves it. Friction,
  restitution, a layer (below 16; all layers collide) and `sensor` for trigger volumes.
- **Big shapes off the session's thread:** a `mesh` or `convex_hull` collider of 2048 points or more gets its shape
  on the plugin's shape thread (Jolt takes about 80 ms for a terrain tile of 130 000 triangles); its body comes a pass
  or more later, and a body whose geometry changed keeps its old shape until the new one is there. So do smaller ones
  once a pass has made shapes of 512 points itself: a region with many boulders is no long pass. The broad phase is
  optimized only after many bodies came at once (a world loading), not for each body streamed in.
- **Shapes shared by sessions:** the shapes of compounds and height fields are kept by what they are made from
  (`physics_plugin::made_shapes`), so Play starts with those the editor's world has. What no session asked for in the last
  four is forgotten.
- **Rigid bodies:** `dynamic` (moved by the simulation; its transform is written each step, in its region's frame),
  `kinematic` (follows its transform and pushes what is in the way) or `still`. Mass (0: from the volume),
  damping, gravity factor, continuous collision for fast bodies, `center_of_mass_offset` (low and back keeps a boat
  upright) and `inertia_scale` per axis (below 1: turns more easily around it).
- **Joints:** a `GLT::physics::joint` holds the entity to `other`, or without one to the world: `fixed`, `point`,
  `hinge` (around `axis`, optional limits in degrees), `slider` (along `axis`, optional limits) or `distance` (the
  `anchor` and the `target` stay `min` to `max` apart; a spring frequency makes it soft: a buoy on its line). Points are
  in the entity's own space; `target` is in `other`'s, or in the entity's region. Made again when the component or
  either body changes; none while a body is missing.
- **Changes:** a changed collider or rigid body rebuilds the body (keeping its velocity); a transform moved by
  something else (the editor, game code, a teleport) puts the body there; a destroyed entity, an unloaded region or a
  removed collider removes it and wakes what rested on it.
- **Contacts:** `GLT::physics::contact_began` and `contact_ended` on the session's router. A body that falls asleep
  keeps its contacts (Jolt drops them; the plugin doesn't report that as an end).
- **Queries and pushes:** the session's `GLT::physics::scene` resource holds the simulation:

  ```edax
  match (GLT::physics::find_mut(mut ctx.world)) {
      std::some(sim) => {
          sim.add_impulse(ball, std::math::vec3::make(0.0, 4.0, 0.0));
          std::option<GLT::physics::hit> below = sim.cast_ray(GLT::physics::ray{ .origin = feet,
              .direction = std::math::vec3::make(0.0, -2.0, 0.0), .ignore = player });
      },
      std::none => {},                                                // no physics plugin
  }
  ```

  Rays and sphere overlaps, the body's state now (`state_of`: place, center of mass, velocities, mass) and the velocity
  of one of its points (`velocity_at`), impulses, forces and torques (at the center of mass or at a world point),
  waking, and the shapes as debug lines.
- **Many small things at once** (`cast_points`): where each of a list of points on its way (`moving_point`: from, and
  how far it goes this pass) first meets a collider, with the surface's normal and how fast the body moves there.
  Sensors don't stop a point. One that starts inside a solid shape (a box, a ball, a hull: the body moved over it)
  meets it at once and is told where it gets out by the shortest way and how far that is; a triangle mesh or a height
  field has no inside and stops a point only from its front. Core's particles use it
  (`GLT::render::particle_emitter.collide`): 0.1 millionth of a second for a point that meets nothing, 0.5 for one
  that hits, 1 for one that starts inside (the cloud's core). More than 256 points are spread over six threads of the
  simulation's own.
- **Step hooks:** forces that depend on where a body is (buoyancy, thrusters, springs) go into a
  `GLT::physics::step_hook`, which runs before every fixed step with the bodies where they are then:

  ```edax
  class buoyancy : GLT::physics::step_hook {

      void before_step(mut std::ecs::world& world, mut GLT::physics::simulation& sim, f32 seconds) mut override {

          GLT::physics::body_state s = match (sim.state_of(boat)) { std::some(v) => v, std::none => return, };
          // per sample point under water: sim.add_force_at(boat, lift - drag, point)
      }
      std::ecs::entity boat = std::ecs::entity::null();
  }

  GLT::physics::add_step_hook(mut ctx.world, "boat buoyancy", std::unique_ptr<buoyancy>::make(buoyancy{ .boat = boat }));
  ```

  Hooks run in the order they were added; one of the same name replaces it; `remove_step_hook` by name. A plugin
  removes its hooks before it is deactivated.
- **Stepping:** fixed steps (`GLT::physics::settings` resource: 60 Hz, at most 4 per pass, gravity), only while the
  session runs. An editor's world has bodies (queries work) but doesn't step. With `interpolate` (on by default) the
  transforms are drawn between the last two steps, so motion is smooth whatever the frame rate (one step behind); a
  body that falls asleep or is moved by hand is drawn exactly where it is. Another physics plugin implements the
  `simulation` interface's pass (`begin_pass`, `step_due`, `step`, `end_pass`) and calls `GLT::physics::run_pass`.

`GLT_PHYSICS_VERBOSE=1` prints each session's bodies once a second.

## Layout

| File | Content |
|---|---|
| `core/src/physics/body.edh` | The contract (in core, so another physics plugin can replace this one): components, settings, events, the `simulation` interface |
| `src/simulation.edh/.ed` | `jolt_simulation`: matches bodies to components, steps, writes transforms back, contacts, queries |
| `src/plugin.ed` | The plugin: a simulation per session, set as its `GLT::physics::scene` |
| `test/physics_test.ed` | Without a window: falling and resting, contacts, queries, moved and changed entities, a far region, a floating hull pushed by a step hook, center of mass and inertia, hull and height field colliders, joints, interpolation |

`edaxc test` here runs the test. The first build compiles Jolt (about two minutes), then it is cached.

## Not done yet

- Drawing the debug lines in the editor's viewport (`simulation.debug_lines` gives them).
- Characters, vehicles and ragdolls as components (the `jolt` package has them).
- More than one joint per entity (a second joint needs a child entity).
- Running Jolt's jobs on the engine's worker pool (each session's world has its own threads now).
