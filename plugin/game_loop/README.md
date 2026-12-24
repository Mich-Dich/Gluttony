# Game loop plugin

The engine's loop, a plugin like any other. It owns the pass: it calls the engine's systems itself, decides their order
and how often a pass runs. It fills the target `game_loop`: a project runs one such plugin, this one unless its
`project.edp` names another.

## What a pass is here

1. **Events:** window events (`windows().poll_events()`), the engine router's delivery (`events().deliver()`), the
   requests to the engine (`handle_requests()`: quit, renderer and view changes, plugin reloads), the main thread's jobs,
   the assets changed on disk.
2. **Sessions ending and starting:** `GLT::plugin_manager::change_sessions`.
3. **Plugins:** `GLT::plugin_manager::update_plugins`, every ticking plugin's `on_update`.
4. **Sessions:** `sessions().begin_pass` (clock, input, events, spectators), `GLT::plugin_manager::update_sessions` (the
   plugins' `on_session_update`: physics steps here), `sessions().update` (animation, scripts, prefabs, procedural
   meshes, hierarchy, poses, particles, mesh geometries).
5. **Drawing:** `renderer().frame`, the shown session handed to the renderer (the render thread draws while the next
   pass runs). Nothing without a main window.
6. **The window:** `present_window(seconds)`, the engine's compositor draws the main window (the renderer's image, the
   loading screen while something loads). Nothing when a plugin draws the window (the editor).
7. **End of the pass for the worlds:** `sessions().end_pass`, this pass's input and change marks end.
8. **The wait** for the next pass, by the pass limit, then `finish_pass(seconds, total)`: the engine counts the pass.

Everything named without a namespace is a function of `GLT::application`. The loop runs while
`GLT::application::keeps_running()`.

The plugin owns the time: the limiter, the seconds a pass took (the delta time the plugins and sessions get), the main
thread's timing lane ("Main" in the editor's statistics) and the trace's frame marks.

## Settings

Game settings, page **Engine**: `pass_limit`, the most passes a second (default 60; 0 for no limit).

## Writing another loop

A plugin whose entry class implements `GLT::api::game_loop` (`core/src/plugin_system/i_game_loop.edh`) and whose
`info` says `.target = "game_loop"`, `.load_phase = GLT::api::phase::pre_application_run` and `.hot_reload = false`. It
links the engine (`graph.link(my_loop, graph.target_of(core, "engine"))`), whose systems and state it calls by name:

```edax
@std::plugin_entry
class my_loop : GLT::api::game_loop {

    void run() mut override {

        while (GLT::application::keeps_running()) {
            GLT::application::windows().poll_events();
            GLT::application::events().deliver();
            GLT::application::handle_requests();
            // ... the systems it wants, in its order: src/plugin.ed here is the full list
            GLT::application::finish_pass(seconds, total_seconds);
        }
    }
}
```

A system may be left out or called more than once a pass: a server leaves the renderer out, a loop with a fixed
simulation step calls the sessions as often as the time asks for. The plugins get their contexts from
`GLT::application::update_context` and `lifecycle_context`. Name the plugin in the project's `plugins` line to run it
in place of this one.

## Where it lives

`plugin/game_loop/` in the engine: `build.ed`, `src/plugin.ed`. It builds with the engine into
`build/engine/<mode>/plugin/game_loop.so`. The plugin manager activates it in its phase; `GLT::application::run` asks
the manager for the active plugin that is a `GLT::api::game_loop` and runs it. Without one the engine starts, says so in
the log and ends. Another loop is used after a restart: a loop can't be replaced while it runs.
