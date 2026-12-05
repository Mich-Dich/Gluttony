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

- **Colliders:** box, sphere, capsule, cylinder, or the triangles of the entity's geometry (`mesh`, always still).
  The transform's scale scales the shape; `offset` moves it. Friction, restitution, a layer (below 16; all layers
  collide) and `sensor` for trigger volumes.
- **Rigid bodies:** `dynamic` (moved by the simulation; its transform is written each step, in its region's frame),
  `kinematic` (follows its transform and pushes what is in the way) or `still`. Mass (0: from the volume),
  damping, gravity factor, continuous collision for fast bodies.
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

  Rays and sphere overlaps, velocities, impulses and forces, waking, and the shapes as debug lines.
- **Stepping:** fixed steps (`GLT::physics::settings` resource: 60 Hz, at most 4 per pass, gravity), only while the
  session runs. An editor's world has bodies (queries work) but doesn't step.

`GLT_PHYSICS_VERBOSE=1` prints each session's bodies once a second.

## Layout

| File | Content |
|---|---|
| `core/src/physics/body.edh` | The contract (in core, so another physics plugin can replace this one): components, settings, events, the `simulation` interface |
| `src/simulation.edh/.ed` | `jolt_simulation`: matches bodies to components, steps, writes transforms back, contacts, queries |
| `src/plugin.ed` | The plugin: a simulation per session, set as its `GLT::physics::scene` |
| `test/physics_test.ed` | Without a window: falling and resting, contacts, queries, moved and changed entities, a far region |

`edaxc test` here runs the test. The first build compiles Jolt (about two minutes), then it is cached.

## Not done yet

- Drawing the debug lines in the editor's viewport (`simulation.debug_lines` gives them).
- Interpolating transforms between steps (bodies move in 60 Hz steps).
- Characters, joints, vehicles and ragdolls as components (the `jolt` package has them).
- Running Jolt's jobs on the engine's worker pool (each session's world has its own threads now).
